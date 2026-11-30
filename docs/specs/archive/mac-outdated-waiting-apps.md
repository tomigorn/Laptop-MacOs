# mac-outdated: "waiting for …" for apps a managed channel updates

## Goal
Apps whose update comes from Microsoft AutoUpdate or Jamf are still listed when the cask is newer, but with an honest hint and their own `waiting` count, not in `to open`. Today Docker, Teams and OneDrive show "open the app, it updates itself", although opening them does nothing.

## Detection (apps that would be listed as open-to-update: self-updating, managed, Sparkle)
| Order | Channel | Test | Hint |
|---|---|---|---|
| 1 | Microsoft AutoUpdate | the app's path is a key in `Applications` of `com.microsoft.autoupdate2` (user prefs) | `waiting for Microsoft AutoUpdate` |
| 2 | Jamf | `/var/log/jamf.log` has `Installing <PackageFileName>` of the app's receipt (`/var/db/receipts/<bundle id>.plist`), or `Executing Policy Auto-update <app name>` | `waiting for Jamf` |
| – | none | | as today: `open the app, it updates itself` |

Unreadable prefs, log or receipt: no channel, as today. Paths overridable for tests (`MAC_OUTDATED_MAU_PREFS`, `MAC_OUTDATED_JAMF_LOG`, `MAC_OUTDATED_RECEIPTS`).

## Output
| Place | Today | New |
|---|---|---|
| check mode, progress line (Self-updating apps, Sparkle apps) | `4 to open` | `1 to open · 3 waiting`; only waiting: `3 waiting` (dim) |
| check mode, `Open to update` block | rows with versions | waiting rows after the others, each with its dim hint |
| `--install`, `Apps to open` step and its result | `4 to open` | `1 to open · 3 waiting`; only waiting: `3 waiting` (dim, not a badge) |
| Summary row, `total` | `4 TO OPEN`, `· 4 to open` | `1 TO OPEN` + dim `3 waiting`; `total … · 1 to open · 3 waiting` |
| By hand | 4 app rows | all 4 rows; waiting apps with their dim `waiting for …` hint |

Exit code: waiting apps never change it.

## Done-list
- [x] MAU-registered app with a newer cask: hint `waiting for Microsoft AutoUpdate`, counted as waiting (test, fixture prefs)
- [x] Jamf-installed app (receipt + jamf.log `Installing`): `waiting for Jamf` (test)
- [x] Jamf auto-update policy only: `waiting for Jamf` (test)
- [x] both: Microsoft AutoUpdate wins (test)
- [x] no channel: unchanged `open the app, it updates itself` (existing tests)
- [x] counts in progress line, summary, total, By hand as in the table, check and `--install` (tests)
- [x] real check mode on this Mac: Docker `waiting for Jamf`, Teams and OneDrive `waiting for Microsoft AutoUpdate`, iStat Menus `open the app` (verifier)
- [ ] real `--install` (owner, needs admin: roadmap By hand)
- [x] `software-updates.md` updated; version bump (minor, 1.9.0)

## Untouched
- brew, App Store, Microsoft AutoUpdate step, Adobe and every other source; no-updater apps with a `brew install --cask --force` command; exit codes

## Decisions
- 2026-11-30: keep listing them with a different hint (not skip, not as today)
- 2026-11-30: Teams is in both channels: Microsoft AutoUpdate wins
- 2026-11-30: own `waiting` count, not in `to open`, exit code unaffected
- 2026-11-30: waiting apps stay in By hand with their hint (everything in one place)
