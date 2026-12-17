# mac-outdated: clear Microsoft AutoUpdate progress in --install

## Goal
The `Microsoft AutoUpdate` step of `--install` shows by app name what it updates, a live percentage for the app that is installing, a line for each finished app, and a clear instruction when an open app blocks its update. No more raw `Update Assistant: … [OPIM2019, …]` lines. Built in 1.12.0.

## Done-list
- [x] First line of the step: `updating: Microsoft OneNote, Microsoft PowerPoint, …`, names from `msupdate --list` (IDs mapped as in check mode). Verify: test.
- [x] Per app, once: `✓ <name>` when msupdate reports it completed; `⚠ <name> is open: quit it now, its update installs then` (yellow) when it reports `App is Open`. An open app that completes later still gets its `✓`. Verify: test with real-format stub output.
- [x] On a terminal: one live row `↻ <name>  45%` (the app with a percentage), rewritten in place, never wraps, cleared before a fixed line and at the end. Without a terminal no live row. Verify: test (forced live mode), then the owner's real run.
- [x] No raw `Update Assistant:` lines and no app IDs on the terminal; the log keeps the raw lines. Verify: test.
- [x] Still open at the end: step result `partly installed: Microsoft Outlook open` (yellow), By hand `Microsoft AutoUpdate: quit Microsoft Outlook, then mac-outdated --install`, listed under failed in the summary, exit 1. Verify: test.
- [x] Works with msupdate's real format: each status starts with `\n\r\e[2K\r` and has no newline at the end. Verify: test stub uses that format.
- [x] Docs: `software-updates/software-updates.md`. Verify: read through.
- [x] Version 1.12.0, tag `mac-outdated-1.12.0`; `mac-outdated --version` shows it. Verify: real command.

## Untouched
- Check mode, the `msupdate --list` parsing, `--wait 600`, the order of steps.
- Folding of other tools' output.

## Decisions
- 2026-12-17: one live row (msupdate installs one app at a time), not one live row per app.
- 2026-12-17: an app still open at the end makes the step `partly installed`, exit 1, By hand line; same as Adobe exit 2.
- 2026-12-17: full app names as in check mode, never IDs.
- 2026-12-17: an app quit after its `⚠` goes back into the live row when msupdate installs it again.
