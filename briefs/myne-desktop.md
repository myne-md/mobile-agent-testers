# Brief: Myne desktop (Linux)

Read `AGENT_BRIEF_DESKTOP.md` first: its tools, rules and final report all apply.
Only the goal changes, because Myne is a local-first encrypted notes app.

## What this build is

The app is a test build. Myne's screen-capture protection is off (the AppImage
was started with `--disable-screen-capture-protection`, and on Linux the native
protection call is a no-op), so screenshots are readable. Ignore that setting.

Myne has no account and no server in this test: the vault lives on this machine.
Do not enable sync, backup/restore, import, PDF export or AI. Those are out of
scope. Native file dialogs are out of scope.

## Mission

1. Create a vault named `Test Vault` with the password `myne-test-1234`
   (enter it twice if asked). If an identity phrase or recovery kit appears,
   save the words in `results/<persona>/recovery.txt` and complete the
   type-back challenge; if the app skips it, continue.
2. Write three short notes in the editor, for example:
   - `Shopping` with three list items,
   - `Ideas` with a heading and a paragraph,
   - `Bug hunt` with a checkbox list.
   Use ASCII test text if the keyboard layout makes accents difficult.
3. Create a folder named `Tests`, move one note into it, add the tag `qa` to
   one note, and use search to find `Shopping`.
4. Open the note list, the graph/backlinks view if the app shows it, and the
   Settings sheet. Change the theme once, change the editor text size once,
   then put both back. Lock the vault and unlock it again with the same
   password.
5. If your persona is `lin-narrow`, keep the window at 900x1000 and check the
   sidebar, editor, folder tree and Settings at that width.
   If your persona is `lin-keyboard`, do the whole mission with the keyboard
   only and report focus traps, missing focus rings and controls that need a
   mouse.
6. Look for: untranslated or mixed-language labels, clipped or overlapping
   text, controls outside the window, a window that cannot be resized, focus
   that disappears, and RTL problems if your locale is Arabic.

## Rules for this app

- Never use real personal data. The notes are test text only.
- The app may auto-lock after a few minutes; unlock with the same password.
- Budget: about 40 actions, then write the report. If a step blocks you after
  four different attempts, record it as a finding and move on.
- **Hard limit: by screenshot 70, stop taking screenshots and write both report
  files**, even if the mission is incomplete; say what remains in the report.
- Final report: follow `AGENT_BRIEF_DESKTOP.md` exactly (`report.md` and
  `findings.json` under `results/<persona>/`).
