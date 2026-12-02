#!/usr/bin/env bash
# One Linux desktop persona inside an Xvfb display. Two stages, both on the
# fixed model: an exploration agent drives the real AppImage and leaves a
# screenshot + action log; a report agent then reads that evidence and writes
# report.md / findings.json. The second stage exists because the explorer tends
# to spend every turn driving the app and never writes the report.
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
: > "$LOG/actions.log"
export DESKTOP_ACTION_LOG="$LOG/actions.log"

export DISPLAY=:99
export HOME="${RUNNER_TEMP:-/tmp}/myne-home-$PERSONA"
mkdir -p "$HOME/.config" "$HOME/.local/share" "$HOME/.cache"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_CACHE_HOME="$HOME/.cache"

# Locale: the workflow generated these with locale-gen.
case "$LOCALE" in
  *-*) L=${LOCALE/-/_}; export LANG="$L.UTF-8" LC_ALL="$L.UTF-8" LANGUAGE="${LOCALE%%-*}" ;;
  *)   export LANG=C.UTF-8 LC_ALL=C.UTF-8 ;;
esac
case "$LOCALE" in
  de-*) TESSERACT_LANG=deu ;;
  tr-*) TESSERACT_LANG=tur ;;
  ar-*) TESSERACT_LANG=ara ;;
  *)    TESSERACT_LANG=eng ;;
esac
export TESSERACT_LANG

export GDK_SCALE=1
if [ "$SCALE" != "1.0" ]; then export GDK_DPI_SCALE="$SCALE"; fi
if [ "$THEME" = "dark" ]; then export GTK_THEME=Adwaita:dark; else export GTK_THEME=Adwaita; fi
export GTK_BACKEND=x11 GDK_BACKEND=x11
export WEBKIT_DISABLE_COMPOSITING_MODE=1 WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 LIBGL_ALWAYS_SOFTWARE=1
export WEBKIT_FORCE_ACCESSIBILITY=1
export GTK_MODULES="${GTK_MODULES:+$GTK_MODULES:}gail:atk-bridge" NO_AT_BRIDGE=0

# The agent's xdotool calls go through a logging shim; the real binary must be
# captured before the shim dir is prepended to PATH.
REAL_XDOTOOL=$(command -v xdotool)
export REAL_XDOTOOL
export PATH="$ROOT/scripts/desktop/shim:$PATH"

# 1. Display + window manager
Xvfb :99 -screen 0 "${SCREEN}x24" -ac +extension GLX +render -noreset >"$LOG/xvfb.log" 2>&1 &
XVFB_PID=$!
sleep 1
openbox >"$LOG/openbox.log" 2>&1 &
WM_PID=$!
sleep 1

# 2. Myne with its own device-local screen-capture override; Linux has no
# native protection anyway.
if [ ! -x "$APP_IMAGE" ]; then
  echo "::error::AppImage not executable: $APP_IMAGE"
  exit 1
fi
APPIMAGE_EXTRACT_AND_RUN=1 "$APP_IMAGE" --disable-screen-capture-protection >"$LOG/app.log" 2>&1 &
APP_PID=$!

WID=""
for _ in $(seq 1 90); do
  WID=$(xdotool search --name "Myne" 2>/dev/null | head -1)
  [ -n "$WID" ] && break
  sleep 1
done
WMCTRL_ID=0
if [ -z "$WID" ]; then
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

SETTINGS="Device: ${DEVICE}; screen ${SCREEN}; text scale ${SCALE}; locale ${LOCALE}; theme ${THEME}."
if [ "$KEYBOARD_ONLY" = "true" ]; then
  SETTINGS="$SETTINGS Keyboard only: do not use the mouse; use Tab, Shift+Tab, Enter, Escape and arrow keys."
fi
ALLOWED="Bash(xdotool:*),Bash(python3 scripts/desktop/screen.py:*),Bash(python3 scripts/desktop/type.py:*),Bash(wmctrl:*),Bash(sleep:*),Bash(ls:*),Bash(mkdir:*),Read(AGENT_BRIEF_DESKTOP.md),Read(briefs/**),Read(desktop_personas.json),Read(results/**),Write(./results/**),Edit(./results/**)"

source scripts/llm_env.sh || exit 1

# Stage 1 — explore. No report responsibility: the reviewer below owns it.
claude -p "Read $BRIEF and desktop_personas.json, then do the mission on the app. PERSONA=$PERSONA PLATFORM=linux. $SETTINGS Take a screenshot after every action. Do NOT write report.md or findings.json; a separate reviewer will read your screenshots and actions.log. Stop by screenshot 70 even if the mission is incomplete. Report anything that does not fit this window (cut text, off-screen buttons, broken layout, focus traps) in a short note at results/$PERSONA/notes.md as you go." \
  --model "${MODEL:-deepseek-v4.1-flash}" --max-turns 190 --permission-mode acceptEdits --output-format json --tools "Bash,Read,Write,Edit" --allowedTools "$ALLOWED" \
  > results/agent-output.json 2> results/agent-errors.txt
CODE=$?
python3 scripts/agent_status.py results/agent-output.json results/agent-errors.txt "$PERSONA" || true

# The screenshots and actions.log are the evidence; the app is no longer needed.
kill "$APP_PID" 2>/dev/null || true
sleep 1

# Stage 2 — review the evidence and write the report. Same model, no app.
REPORT_ALLOWED="Bash(ls:*),Read(AGENT_BRIEF_DESKTOP.md),Read(briefs/**),Read(desktop_personas.json),Read(results/**),Write(./results/**),Edit(./results/**)"
claude -p "You are the reviewer for a desktop usability test. Read results/$PERSONA/actions.log, then look at the numbered screenshots results/$PERSONA/*.png in order (ls the directory first; if there are more than 60, read every screenshot that follows an action with a visible state change and say which numbers you skipped). Read AGENT_BRIEF_DESKTOP.md for the report format. The \\"elements\\" array in the NN.json files is empty by design (AT-SPI does not expose this WebKit window); the \\"ocr\\" array is the text list, so do not report the empty AT-SPI array as an app issue. Write results/$PERSONA/report.md and results/$PERSONA/findings.json now. For each issue give: the screenshot number(s), steps from actions.log, actual result, expected result, severity (blocker / major / minor / cosmetic). Do not invent an issue you cannot see in a screenshot; if notes.md and a screenshot disagree, trust the screenshot. Do not launch or drive the app. PERSONA=$PERSONA. Finish within 40 turns." \
  --model "${MODEL:-deepseek-v4.1-flash}" --max-turns 100 --permission-mode acceptEdits --output-format json --tools "Bash,Read,Write,Edit" --allowedTools "$REPORT_ALLOWED" \
  > results/report-output.json 2> results/report-errors.txt
RCODE=$?
python3 scripts/agent_status.py results/report-output.json results/report-errors.txt "$PERSONA report" || true

kill "$WM_PID" "$XVFB_PID" 2>/dev/null || true
echo "Desktop agent finished (explore $CODE, report $RCODE), $(find "$RESULTS/$PERSONA" -type f | wc -l) files, report=$(test -f "$LOG/report.md" && echo yes || echo no)"
