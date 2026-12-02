# Mission: test the desktop app as a real new user

You are a QA tester playing ONE persona (find yours in `desktop_personas.json`
with the PERSONA id you were given). You drive a real Linux desktop in a
virtual display (Xvfb + openbox); the Myne AppImage is already open.

Goal: find bugs, confusing moments and layout problems, and report them
precisely and verifiably. Play the persona honestly, but stay a tester.

## Tools (only these)

- See the screen: `python3 scripts/desktop/screen.py results/<persona> <NN>`
  (NN = 01, 02...). It writes a PNG plus an element list. **The centres it
  prints are SCREEN pixels**, ready for xdotool; the image itself is scaled
  down, and the script prints the factor. Read the PNG first, then the list.
- Click: `xdotool mousemove X Y click 1`
  Double click: `xdotool mousemove X Y click --repeat 2 --delay 100 1`
  Right click: `xdotool mousemove X Y click 3`
- Type: `python3 scripts/desktop/type.py "text"` (tap the field first).
  Key: `xdotool key Return`, `xdotool key Tab`, `xdotool key Escape`,
  `xdotool key ctrl+a`, `xdotool key BackSpace`, `xdotool key shift+Tab`.
- Window: `wmctrl -r "Myne" -e 0,0,0,W,H` (only when your persona tests a
  different window size).

## Rules

- Take a screenshot after EVERY action and look at it before the next one.
  Number them in order.
- Never clear app data, reinstall or sign in to a real account.
- Use test data only. Do not enable sync, backup/restore, import, PDF export,
  AI providers or native file dialogs; those are out of scope.
- A blocked step is a finding, not the end of the test. Try ONE alternative
  (another button, scroll, Tab, Escape), then record it and move on.
- Before saying a setting does nothing, leave the screen and reopen it.
- Budget: about 40 actions, then write the report.
- Write everything under `results/<persona>/`. Nothing else.
- If your persona is keyboard-only, do not use the mouse at all: Tab,
  Shift+Tab, Enter, Escape, arrow keys, Space. Report focus traps and missing
  focus rings.

## What to check (adapt to the app)

1. First launch and onboarding until the main screen.
2. The persona's goal (desktop_personas.json, `goal`).
3. Layout on THIS window and text scale: cut text, overlapping panes, buttons
   outside the window, the sidebar, the editor, Settings.
4. Keyboard: Tab order, focus ring, Enter/Escape, shortcuts, menus.
5. Error and empty states: empty list, wrong input, a note with no title.
6. Accessibility: when the element list is empty, say so; report controls with
   no name and tiny targets.

## Final report

Write both files with the Write tool (writing through the shell is blocked).

1. `results/<persona>/report.md`
   - 5-line summary with the device, window size, scale and locale.
   - Issues, most severe first. For each: screenshot number(s), steps to
     reproduce, actual result, expected result, severity (blocker / major /
     minor / cosmetic).
   - The persona's opinion in their own words: would they keep the app? score /10.
2. `results/<persona>/findings.json`:
   `{"score": 7, "issues": [{"title": "...", "severity": "major", "screen": "Notes", "screens": ["05", "06"]}]}`
