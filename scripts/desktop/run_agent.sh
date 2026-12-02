#!/usr/bin/env bash
# One Linux desktop persona inside an Xvfb display: start the display, the
# window manager and the Myne AppImage, then hand the desktop to the agent.
# Results go to results/ (encrypted later), never to the public log.
set -uo pipefail

PERSONA=${PERSONA:?PERSONA missing}
SCREEN=${SCREEN:-1920x1080}
SCALE=${SCALE:-1.0}
LOCALE=${LOCALE:-en-US}
THEME=${THEME:-dark}
KEYBOARD_ONLY=${KEYBOARD_ONLY:-false}
DEVICE=${DEVICE:-Linux desktop}
BRIEF=${BRIEF:-briefs/myne-desktop.md}
MODEL=${MODEL:-deepseek-v4.1-flash}
APP_IMAGE=${APP_IMAGE:-${RUNNER_TEMP:-/tmp}/Myne.AppImage}

ROOT=$(pwd)
RESULTS="$ROOT/results"
mkdir -p "$RESULTS/$PERSONA"
LOG="$RESULTS/$PERSONA"

export DISPLAY=:99
export HOME="${RUNNER_TEMP:-/tmp}/myne-home-$PERSONA"
mkdir -p "$HOME/.config" "$HOME/.local/share" "$HOME/.cache"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_CACHE_HOME="$HOME/.cache"

# Locale: the workflow generated these with locale-gen.
case "$LOCALE" in
  *-*) L=${LOCALE/-/_}; export LANG="$L.UTF-8" LC_ALL="$L.UTF-8" LANGUAGE="${LOCALE%%-*}" ;;
  *)   export LANG=C.UTF-8 LC_ALL=C.UTF-8 ;;
esac

# 150% text without changing the screen resolution: keep GDK_SCALE at 1 and
# scale the font DPI; the app's own text-size setting is exercised by the brief.
export GDK_SCALE=1
if [ "$SCALE" != "1.0" ]; then export GDK_DPI_SCALE="$SCALE"; fi
if [ "$THEME" = "dark" ]; then export GTK_THEME=Adwaita:dark; else export GTK_THEME=Adwaita; fi
export GTK_BACKEND=x11 GDK_BACKEND=x11
export WEBKIT_DISABLE_COMPOSITING_MODE=1 WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 LIBGL_ALWAYS_SOFTWARE=1
export GTK_MODULES="${GTK_MODULES:+$GTK_MODULES:}gail:atk-bridge" NO_AT_BRIDGE=0

# 1. Display + window manager
Xvfb :99 -screen 0 "${SCREEN}x24" -ac +extension GLX +render -noreset >"$LOG/xvfb.log" 2>&1 &
XVFB_PID=$!
sleep 1
openbox >"$LOG/openbox.log" 2>&1 &
WM_PID=$!
sleep 1

# 2. Myne. The flag is Myne's own device-local escape hatch; on Linux the
# content-protection call is a no-op anyway, but passing it keeps macOS/Windows
# builds testable with the same command.
if [ ! -x "$APP_IMAGE" ]; then
  echo "::error::AppImage not executable: $APP_IMAGE"
  exit 1
fi
APPIMAGE_EXTRACT_AND_RUN=1 "$APP_IMAGE" --disable-screen-capture-protection >"$LOG/app.log" 2>&1 &
APP_PID=$!

WID=""
for _ in $(seq 1 60); do
  WID=$(xdotool search --name "Myne" 2>/dev/null | head -1)
  [ -n "$WID" ] && break
  sleep 1
done
WMCTRL_ID=0
if [ -z "$WID" ]; then
  # Some AppImage builds only expose the window through wmctrl; take the first
  # non-desktop window rather than failing on a title mismatch.
  WID=$(wmctrl -l 2>/dev/null | awk 'NF>=4 && $4 !~ /^(Openbox|xmessage)$/ {print $1; exit}')
  WMCTRL_ID=1
fi
if [ -z "$WID" ]; then
  echo "::error::Myne window did not appear; app.log follows"
  wmctrl -l 2>/dev/null || true
  tail -80 "$LOG/app.log" 2>/dev/null || true
  exit 1
fi
if [ "$WMCTRL_ID" = "1" ]; then
  wmctrl -i -r "$WID" -b add,maximized_vert,maximized_horz 2>/dev/null || true
  wmctrl -i -a "$WID" 2>/dev/null || true
else
  xdotool windowactivate "$WID" 2>/dev/null || true
  xdotool windowfocus "$WID" 2>/dev/null || true
  SW=$(echo "$SCREEN" | cut -dx -f1)
  SH=$(echo "$SCREEN" | cut -dx -f2)
  xdotool windowsize "$WID" "$SW" "$SH" 2>/dev/null || true
  xdotool windowmove "$WID" 0 0 2>/dev/null || true
fi
sleep 3

# 3. The agent
SETTINGS="Device: ${DEVICE}; screen ${SCREEN}; text scale ${SCALE}; locale ${LOCALE}; theme ${THEME}."
if [ "$KEYBOARD_ONLY" = "true" ]; then
  SETTINGS="$SETTINGS Keyboard only: do not use the mouse; use Tab, Shift+Tab, Enter, Escape and arrow keys."
fi
ALLOWED="Bash(xdotool:*),Bash(python3 scripts/desktop/screen.py:*),Bash(python3 scripts/desktop/type.py:*),Bash(wmctrl:*),Bash(sleep:*),Bash(ls:*),Bash(mkdir:*),Read(AGENT_BRIEF_DESKTOP.md),Read(briefs/**),Read(desktop_personas.json),Read(results/**),Write(./results/**),Edit(./results/**)"

source scripts/llm_env.sh || exit 1
claude -p "Read $BRIEF and desktop_personas.json, then do the mission until the final report. PERSONA=$PERSONA PLATFORM=linux. $SETTINGS Report anything that does not fit this window (cut text, off-screen buttons, broken layout, focus traps). Hard limit: by screenshot 70, stop and write report.md and findings.json even if the mission is incomplete." \
  --model "${MODEL:-deepseek-v4.1-flash}" --max-turns 300 --output-format json --tools "Bash,Read,Write,Edit" --allowedTools "$ALLOWED" \
  > results/agent-output.json 2> results/agent-errors.txt
CODE=$?
python3 scripts/agent_status.py results/agent-output.json results/agent-errors.txt "$PERSONA" || true

kill "$APP_PID" 2>/dev/null || true
kill "$WM_PID" "$XVFB_PID" 2>/dev/null || true
echo "Desktop agent finished (exit $CODE), $(find "$RESULTS/$PERSONA" -type f | wc -l) files"
