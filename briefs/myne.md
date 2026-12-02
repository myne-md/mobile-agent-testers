# Brief: Myne (encrypted notes, mobile)

Read `AGENT_BRIEF.md` first: its tools, rules and final report all apply.
Only the goal changes, because Myne is a local-first encrypted notes app.

## What this build is

This is a **test build**: the app's screen-capture protection is disabled so
your screenshots are readable. Ignore the Settings row about screen capture;
it may still say it is on, but in this build it does nothing.

Myne has no account and no server in this test: the vault lives on the phone.
Do not enable sync, backup/restore, import or AI. Those are out of scope.

## Mission

1. Create a vault named `Test Vault` with the password `myne-test-1234`
   (enter it twice if asked). If a recovery phrase or kit appears, save the
   words in `results/<persona>/recovery.txt` and complete the type-back
   challenge; if the app skips it, continue.
2. Write three short notes in the editor, for example:
   - "Shopping" with three list items,
   - "Ideas" with a heading and a paragraph,
   - "Bug hunt" with a checkbox list.
3. Create a folder named `Tests`, move one note into it, add the tag `qa` to
   one note, and use search to find `Shopping`.
4. Open the note list, the graph/backlinks view if the app shows it, and the
   Settings sheet. Change the theme once, change the editor text size once,
   then put both back. Lock the vault and unlock it again with the same
   password.
5. Look for: untranslated or mixed-language labels, clipped or overlapping
   text, buttons hidden by the keyboard, controls under the notch/home bar,
   broken RTL layout (if your locale is Arabic), and tablet layout problems
   (if your device is a tablet). Report each once, with the screen name and
   screenshot number.

## Rules for this app

- Never use real personal data. The notes are test text only.
- Do not sign up, sync, import, export or open external links.
- The app may auto-lock after a few minutes; unlock with the same password.
- Budget: about 40 actions, then write the report. If a step blocks you after
  four different attempts, record it as a finding and move on.
- Final report: follow `AGENT_BRIEF.md` exactly (`report.md` and
  `findings.json` under `results/<persona>/`).
