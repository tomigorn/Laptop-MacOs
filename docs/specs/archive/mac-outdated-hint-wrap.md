# mac-outdated: app hint on its own line when too wide

## Goal
App rows in `Apps to open` and `By hand` (`app_lines`) no longer wrap mid-word. A row that fits the terminal stays one line; otherwise the hint moves to its own indented line below the versions.

## Behaviour
| Case | Output |
|---|---|
| colour, every row of the block fits | unchanged: `name  old → new  hint` |
| colour, a row is wider than the terminal | all rows of that block: `name  old → new`, then the hint on the next line, indented 4 more than the name |
| plain (no colour, piped) | unchanged: `name old → new: hint` |
| width unknown (no `COLUMNS`, no terminal) | unchanged, one line |

Width: `COLUMNS` when numeric, else `stty size` of `/dev/tty`, minus the indent the row gets (the 4 spaces the install step's `indent` adds in `Apps to open`).

## Done-list
- [x] wide terminal (`COLUMNS=200`): rows as today, one line each (test)
- [x] narrow terminal (`COLUMNS=80`, rows from the screenshot: Docker, iStat Menus, Microsoft Teams, OneDrive): every hint on its own line, no word split (test)
- [x] `Apps to open` accounts for the 4-space step indent (test)
- [x] plain output unchanged (existing tests stay green)
- [ ] real command: `mac-outdated --install` in a narrow and a wide Ghostty window, `Apps to open` and `By hand` read cleanly (owner, by hand: needs admin)
- [x] `software-updates.md` colour table and By hand example updated; version bump (minor, 1.8.0)

## Untouched
- plain/piped output format, other sections, the summary table, colours

## Decisions
- 2026-11-30: wrap only when too wide (not always, not grouped by hint)
- 2026-11-30: decided per block, not per row, so a block's rows stay aligned
- 2026-11-30: `stty size` instead of `tput cols`: `tput` reports a default of 80 without a terminal, which would wrap in tests and pipes
