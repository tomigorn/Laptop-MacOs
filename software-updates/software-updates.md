# Software updates — `mac-outdated`

One command for every outdated piece of software on this Mac. Install: `software-updates/install.sh` (links it into `~/.local/bin`, the fish completion into `~/.config/fish/completions`).

| Command | Admin | Does |
|---|---|---|
| `mac-outdated` | no | check all sources, print progress, details and a summary, write the last-check stamp (not when a check failed) |
| `mac-outdated --install` | yes, >= 15 min left | `sudo -v`, install every available update except third-party tap formulae (held for review); sudo asks again before a step when the last sudo was over a minute ago; the macOS step asks for your sudo password and then the owner password (both your login password); then checks brew taps, brew vulnerabilities, install scripts and xxh remote binaries; writes the last-check stamp when nothing failed |
| `mac-outdated --help`, `-h` | no | usage and examples |
| `mac-outdated --version` | no | print the version (from `software-updates/VERSION`) |

Exit: `0` nothing outdated / all installed, `1` something outdated / a check or step failed, `2` usage error or admin precondition not met, `130` interrupted.

## Output

```
mac-outdated v1.0.0 · 2026-11-03 11:20

  brew ......................... 33 outdated
  brew taps .................... 1 by hand
  brew vulnerabilities ......... none known
  Install scripts .............. up to date
  Microsoft AutoUpdate ......... up to date
  Adobe ........................ checked during --install
  App Store .................... skipped (mas not installed)
  uv tools ..................... none installed
  VS Code extensions ........... 3 extensions, updated during --install
  xxh remote binaries .......... 1 outdated
  Sparkle apps ................. 1 to open
  Self-updating apps ........... 1 to open

══════════════════════════════════════════════════════════
 brew · 33 outdated
══════════════════════════════════════════════════════════
  formulae
    openssl@3                3.6.3     →  3.5.9  (older version: brew moved to the 3.5 line)

══════════════════════════════════════════════════════════
 brew taps · 1 by hand
══════════════════════════════════════════════════════════
  arthurk/virt-manager: nothing installed from it, no commit since 2021-05-11: brew untap arthurk/virt-manager

══════════════════════════════════════════════════════════
 VS Code extensions · 3 installed
══════════════════════════════════════════════════════════
    catppuccin.catppuccin-vsc  3.19.0

══════════════════════════════════════════════════════════
 xxh remote binaries · 1 outdated
══════════════════════════════════════════════════════════
    starship                 1.27.0  →  1.28.0
  bump the pin in ~/development/private/Laptop-MacOs/terminal/remote-binaries.conf, then ~/development/private/Laptop-MacOs/terminal/install.sh --refresh-remote

══════════════════════════════════════════════════════════
 Open to update · 3
══════════════════════════════════════════════════════════
  These apps update themselves on start: open them by hand.
    Discord                  0.0.420  →  0.0.421
    Fork                     2.70.2   →  2.71.0
    Signal                   8.35.0   →  8.36.0
  not checkable (no upstream source): ETH Self Service, Microsoft Defender, …

══════════════════════════════════════════════════════════
 Summary
══════════════════════════════════════════════════════════
  brew                          33   mac-outdated --install
  brew taps by hand              1   brew untap arthurk/virt-manager
  xxh remote binaries            1   ~/development/private/Laptop-MacOs/terminal/install.sh --refresh-remote
  open to update                 3   open the app (updates on start)
  ────────────────────────────────
  total                         38   33 via --install · 5 by hand

  next: mac-outdated --install
```

- One line per source while checking, then a detail section only for sources with outdated items or notes; the summary lists sources with something to report (`?` unknown, `–` skipped, `!` check failed). Adobe is only listed with admin, so check mode shows `checked during --install`.
- A source that could not be checked (`brew outdated`, `brew tap`, `msupdate --list`, `mas outdated`, `softwareupdate --list`, `pipx list`, `uv tool list`, GitHub for xxh, `RemoteUpdateManager` failing, e.g. offline; xxh: only when every GitHub lookup fails, one failing tool is a note) shows `check failed` in red, counts as `N checks failed` in the total, exits 1 and leaves the last-check stamp alone, so the greeting keeps reminding.
- Text from tools, apps and feeds: control characters (escape codes) dropped, `|` shown as `/`.
- `(older version: brew moved to the X.Y line)`: brew deliberately moved to an older (LTS) line; `--install` still installs it and it counts as outdated.
- Third-party tap formulae (yabai, skhd) are held for review, counted by hand: `yabai 7.1.25 → 7.1.26, third-party tap, held for review: released 3 days ago, wait 11 more days · changes: <compare link> · then: brew upgrade yabai`. Read the changes, wait until the release is 14 days old, then run the command. Limits: yabai ships a prebuilt binary the source can't vouch for, and `brew outdated` already loads the tap's formula file, so a compromised tap runs code at the check.
- `brew vulnerabilities`: one note per package with known issues, `libsndfile 1.2.2: 2 high, 3 medium, 1 unknown · no fix released yet`, without those fixed by a formula patch; the tag says whether a fixed version is out (`brew vulns --fix-available`): `no fix released yet`, `1 has a fix released` / `N have a fix released`, `fix released`; that call failing drops the tags and adds `· fix status unknown` to the details line; never counted as outdated, `brew vulns` shows the details. No result (offline, no `brew vulns`): `could not check`, the stamp is still written.
- brew warns `The following taps are not trusted:` (in `brew update`/`brew outdated` stderr) -> yellow note `brew ignores untrusted tap <tap> (its formulae get no updates): brew trust --formula <tap>/<formula> …` with the installed formulae of that tap (also those installed under the tap's old name), counted by hand (`brew by hand` row).
- xxh remote binaries are outdated items counted by hand (`N outdated` on the progress line, not via `--install`): the pins are bumped deliberately.
- "Open to update" (sorted by name, counted by hand, not under their source):
  - outdated Sparkle apps (progress line `N to open`)
  - outdated casks with `auto_updates` (not counted on the brew line)
  - outdated apps from the self-updating list, from any source
  - outdated self-updating and managed apps found by the `Self-updating apps` check (see below)
- Waiting apps: an app that would be listed there, but Microsoft AutoUpdate or Jamf updates it, gets a dim `waiting for Microsoft AutoUpdate` / `waiting for Jamf` after its row, below the others. Counted apart: progress `N to open · M waiting` (only waiting: dim `M waiting`), header `Open to update · N to open · M waiting`, summary row `waiting M  Microsoft AutoUpdate or Jamf updates them`; not in `total`, exit code unchanged.

  | Channel (first match) | Test |
  |---|---|
  | Microsoft AutoUpdate | the app's path is in `Applications` of `~/Library/Preferences/com.microsoft.autoupdate2.plist` |
  | Jamf | `/var/log/jamf.log` has `Installing <PackageFileName>...` of the app's receipt (`/var/db/receipts/<bundle id>.plist`), or `Executing Policy Auto-update <app name>` |
- `not checkable (no upstream source): …` (dim) names the self-updating and managed apps without a cask; current ones are not named; shown also when nothing is outdated (then without the "Open to update" header).
- Outdated casks are checked against the real app (`CFBundleShortVersionString` in `/Applications` or `~/Applications`):

| Real app | Shown | Counts |
|---|---|---|
| at or above brew's latest | dim `<token>: app already at <ver> (brew's record is stale)`, in the brew section, else under "Open to update" | no |
| older (or no app, e.g. a pkg cask), cask `auto_updates` | "Open to update" | by hand |
| older (or unknown), no `auto_updates` | casks row | via `--install` |

- brew can't replace an app ("Operation not permitted"): give the terminal App Management permission (System Settings > Privacy & Security > App Management), or let the app update itself.
- `--install` prints a `── <source>` block per step with the tool output indented as it arrives (macOS runs through `script(1)` straight on the terminal, not indented: both password prompts stay hidden; stdin not a terminal: plain `sudo softwareupdate`; Ctrl-C there, also at the sudo prompt -> `interrupted`), a result line (`installed` / `up to date` / `failed (exit N)` / `skipped (<tool> not installed)` / `skipped (admin expired: …)` / `skipped (admin expires in N min: …)`) and a summary. The last four steps only check (brew taps, brew vulnerabilities after the brew upgrade, install scripts, xxh remote binaries): same result text and details as the check, counted as `N checked` in the total; a finding is no failure, a failed check is (`check failed`, exit 1). After the `total` row: `✓ nothing failed` (yellow `✓ nothing failed (N skipped: see By hand)` when admin ran out for N steps; still exit 1), or `✗ failed: <step> (<why>), …` with the log path and `rerun: mac-outdated --install`; then a `By hand` block.
- Inside a block, mac-outdated's own lines are coloured (green done, yellow you act, dim info, red error), tool output stays plain. The brew block ends with one line per formula and cask it upgraded: a second `brew outdated` still lists it -> red `✗`, else green `✓` (held, self-updating and stale casks get none; that `brew outdated` failing -> red `brew outdated failed, results unknown`). Example:

  ```
  ── brew
      ==> Upgrading 2 outdated packages
      …
      discord 0.0.420 → 0.0.421: updates itself on start, open the app
      gpgme 2.2.0  →  2.3.1 ✓
      utm   5.0.9  →  5.0.9-2 ✗
    brew ......................... installed
  ```

  | By hand lists | Example |
  |---|---|
  | self-updating apps, one line each (version of the real app, else brew's record) | `discord 0.0.420 → 0.0.421: open the app, it updates itself` |
  | apps to open (Sparkle, self-updating, no updater; sorted by name) | `Fork 2.71.1 → 2.72.0: open the app, it updates itself`, `KeePassXC 2.7.9 → 2.8.0: brew install --cask --force keepassxc` (shown, never run) |
  | downloaded, waiting for a restart (labels marked `Action: restart`) | `<title>: downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)` |
  | restart cancelled (`Failed to queue update and restart`) | `<title>: restart cancelled, restart the Mac to install it (System Settings → General → Software Update → Restart Now)` |
  | skipped (admin expired) | `App Store: skipped, admin expired: click Privileges, then mac-outdated --install` |
  | skipped (admin nearly out) | `App Store: skipped, admin expires in 1 min: click Privileges, then mac-outdated --install` |
  | mas not from Homebrew | `App Store: skipped, mas is not from Homebrew (<path>): brew install mas` |
  | ETH offers an update | `Xcode: ETH Self Service offers 27.3, open ETH Self Service` |
  | brew blocked by macOS | `utm: macOS blocked replacing /Applications/UTM.app (owned by root): allow ghostty in System Settings › Privacy & Security › App Management, then mac-outdated --install` |
  | pipx link conflict | `pipx example-tool: ~/.local/bin/example-tool links elsewhere: rm it, then pipx reinstall example-tool` |
  | held third-party formulae | `yabai: third-party tap, held for review (mac-outdated lists it)` |
  | check-only step with findings (not vulnerabilities) | `xxh remote binaries: 2 outdated: ~/development/private/Laptop-MacOs/terminal/install.sh --refresh-remote`, `brew taps: 1 by hand: brew untap nogit/tap` |

  Nothing to list: `nothing to do by hand`. Both also print after Ctrl-C. Exit code unchanged.
- `up to date` instead of `installed` when nothing was updated:

| Source | Signal |
|---|---|
| Adobe | `No new applicable Updates` |
| App Store | `mas outdated` lists nothing, or only ETH-licensed apps (then no `mas upgrade`, no admin check); `mas outdated` failing -> `failed`, no `mas upgrade` |
| brew | `brew outdated` lists no formula and no cask to upgrade (third-party held, self-updating and stale casks don't count); `brew update` failing -> `failed` (still upgrades); no `jq` -> `failed`, `jq not found: brew install jq`, no upgrade |
| pipx | `No packages upgraded` |
| uv tools | `Nothing to upgrade` |
| VS Code extensions | `No extension to update` |
| Microsoft AutoUpdate, macOS | `--list` finds nothing |

- Repetitive tool output folds on the terminal (blank lines dropped), the log keeps all:

| More than 5 lines in a row with | Shows | Example |
|---|---|---|
| the same first word and ending | the first 3, `… N more similar lines (full output in log)` | 300 × `chown: …: Operation not permitted` |
| the same text before the first `:` | the first, `… N progress lines (full output in log)`, the last | `Progress: 45%` |

- Adobe exit 2 (an update could not be installed, often because an Adobe app is open; details in Adobe's RUM log) shows yellow `some updates failed (Adobe exit 2: …)`, still exit 1; exit 1 is `failed (exit 1)`.
- Microsoft AutoUpdate shows app names, never `Update Assistant: …` lines or app IDs (those go to the log):

  | Line | When |
  |---|---|
  | `updating: Microsoft Word, Microsoft Outlook` | first, from `msupdate --list` |
  | `↻ Microsoft Word  45%` | terminal only: one live row, rewritten in place, cut to the window width |
  | `✓ Microsoft Word` | msupdate reports it completed |
  | `⚠ Microsoft Outlook is open: quit it now, its update installs then` (yellow) | msupdate reports `App is Open`; quit it and the update still finishes in this run |

  Still open when msupdate ends: yellow `partly installed: Microsoft Outlook open`, By hand `quit Microsoft Outlook, then mac-outdated --install`, exit 1.
- Ctrl-C during `--install` stops the whole run: the current step ends (brew: no cask upgrade after it; no sudo starts after a Ctrl-C), then `interrupted — remaining steps not run`, the summary so far (`interrupted` / `not run`), exit 130. A step ending with 130 counts the same.
- Every run (check and `--install`) writes its full output without colour codes to `~/.local/state/mac-outdated/logs/<YYYY-MM-DD-HHMMSS>-<check|install>.log` (private: file 0600, dir 0700; a second run in the same second gets `-2`, `-3`, … before the mode); the newest 20 are kept. Temp files live in a private dir under `$TMPDIR`, removed on exit, also after Ctrl-C. Last line on the terminal: `log: <path>`. Log only: first line `mac-outdated <version> · <mode> · <date time>`, per `--install` step `step <src>: start <time>` and `step <src>: end <time>, <N>s, exit <rc>, <result>`, last line `end <time>, <N>s total`. sudo prompts go to the terminal only; `softwareupdate --list` before/after and the known lines of `softwareupdate --install` go to the log, only whole lines of these forms: `Software Update Tool`, `Finding available software`, `Done.`, `No new software available.`, `Downloading <name>`, `Downloading[ <name>]: N%`, `Downloaded: <title>`, `Installing[ <name>]: N%`, `Restart is required to complete installation.`, `Please restart immediately.`, `Restarting…`, `Downloaded|Installing|Done with <name>`, `Failed to queue update and restart.`, `Error downloading <label>: …`, `Failed to download|install …`; `Password:` without what follows. Other echoed text (typed ahead) never; only these lines decide `restart cancelled`.
- Colours only on a terminal; `NO_COLOR=1` turns them off, `MAC_OUTDATED_COLOR=always` forces them.
- Colours: badges only for what changed or needs you; without colour (pipe, `NO_COLOR`) the output keeps `═══` boxes, `── <step>` headers and plain words. The log has no colour codes: badges in lower case, bars as `── <title>`.

| Element | Look |
|---|---|
| badge, green | ` INSTALLED ` (`--install` result) |
| badge, yellow | ` 4 OUTDATED `, ` 1 TO OPEN `, ` 2 BY HAND ` |
| badge, red | ` CHECK FAILED `, ` FAILED ` (reason after it in red), ` INTERRUPTED `, ` NOT RUN `, ` ✗ FAILED ` line after the Summary |
| grey bar | section titles (`brew · 4 outdated`, `Open to update`) and `--install` step headers |
| `Summary` bar | green: nothing failed (check: everything up to date); yellow: something outdated (check); red: a check or step failed |
| `By hand` bar | yellow |
| version rows | name bold, old version dim, new version bold yellow (brew result: bold green `✓` / bold red `✗`); app lines in `Apps to open` and By hand aligned, hint dim; a row wider than the terminal puts every hint of that block on its own line, indented 4 under the name (plain output: always one line) |
| dim | `up to date`, notes, informational lines; `--install`: stale cask record, ETH-licensed app left to Jamf |
| green text | `none installed`, `N checked, all current`, `staged, restart required`, `downloaded, restart to install`, `everything up to date`, `✓ nothing failed`; `--install`: leftover backup removed |
| yellow text | `skipped (…)`, `some updates failed (…)`, `partly installed: …`, `(older version …)`, by-hand hints, summary counts; `--install`: held formula, self-updating cask, ETH Self Service offers |
| red text | `!` rows; `--install`: tool errors (`brew update failed`, `jq not found`, `sudo failed`, …) |

## Sources

| Source | Check | Install |
|---|---|---|
| brew (formulae + casks) | `brew outdated --greedy --json=v2` (after `brew update`), casks checked against the real app | `brew upgrade --formula <names>` from `brew outdated --formula` (third-party tap formulae held), then `brew upgrade --cask <tokens>` only for non-auto-updating casks whose app is older; never `--greedy`, never under sudo |
| brew taps | `brew tap` minus core/cask: by hand when nothing installed comes from the tap (`brew list --full-name`; installed under the tap's old owner counts, e.g. `koekeishiya/formulae/yabai` for `asmvik/formulae`) or its last commit is over 2 years old (`git log` in `brew --repo <tap>`); loads no formula from the tap | none: `brew untap <tap>` |
| brew vulnerabilities | `brew vulns --json` and, in parallel, `brew vulns --fix-available --json` (OSV.dev; formulae only, some skipped), info only | none |
| Install scripts | `*.sh` and `install*` files of this repo (found from the script's real path; `.git`, `tests`, `fixtures` skipped) naming `brew install <owner>/<tap>/<name>` or `brew tap <owner>/<tap>` for a tap that is not tapped (comments and `homebrew/*` skipped) | none: fix the script |
| Microsoft AutoUpdate | `msupdate --list`, lines `<app ID>  <title> Update <version> (<build>)`: app ID -> app (`MSWD2019` Word, `XCEL2019` Excel, `PPT32019` PowerPoint, `OPIM2019` Outlook, `ONMC2019` OneNote, `ONDR18` OneDrive, `MSau04` AutoUpdate, Teams, Defender, Edge, …; unknown ID: the title), installed = the app's `CFBundleShortVersionString`, latest = the title's version (the build only without one) | `msupdate --list` first: no updates -> `up to date`; else `msupdate --install --wait 600` (without a wait it can hang until the MAU window is clicked), shown per app (see `--install`) |
| Adobe | `RemoteUpdateManager --action=list` (needs admin, else a note) | `sudo RemoteUpdateManager --action=install` |
| App Store | `/opt/homebrew/bin/mas outdated --json` (note if it is missing); ETH-licensed apps: see below | `mas outdated` first: none of your own -> `up to date`; mas not resolving into `/opt/homebrew/Cellar/mas/` -> `skipped (mas not from Homebrew)`, no sudo; else `sudo mas upgrade <ids>`, only apps of your own Apple account (mas needs root to update apps) |
| macOS | `softwareupdate --list` (labels in `macos-staged`: by hand, `<title>: downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)`) | `softwareupdate --list` first; labels marked `Action: restart`: `sudo softwareupdate --download <labels>` (installing one makes macOS quit every app and restart); the rest: `sudo softwareupdate --install <labels>`; both through `script -q`, never `--all` or `--restart`; `--list` again for the installed ones: results below |
| pipx | `pipx list --json` + `pip index versions` (packages installed from a local path are skipped; non-zero exit with valid JSON -> note `pipx reports a broken package: run pipx reinstall-all`) | `pipx upgrade-all` |
| uv tools | `uv tool list --outdated` (`none installed` without tools; skipped when uv is missing) | `uv tool upgrade --all` |
| VS Code extensions | count on the progress line, then a section with every extension and its version (`code --list-extensions --show-versions`), shown also when nothing is outdated; no outdated check | `code --update-extensions` (all) |
| xxh remote binaries | `~/.xxh/arch/<arch>/VERSIONS` (`tool version` per line, written by `terminal/install.sh`) vs GitHub's latest release (API, then the `releases/latest` page redirect when the API is rate limited); one row per tool, `tool (<arch>)` when the stores differ; no `VERSIONS` -> by hand `run <repo>/terminal/install.sh --refresh-remote` (`<repo>` with `~` for HOME); no store -> `none stored` | none: bump the pin in `<repo>/terminal/remote-binaries.conf`, then `<repo>/terminal/install.sh --refresh-remote` |
| Sparkle apps | appcast from `SUFeedURL`, only `http(s)` (beta channel skipped; other schemes: a note, not fetched); no `SUFeedURL` (VLC, TeamViewer): the cask that installs the app, as for apps without an updater | none: "Open to update"; no feed and cask without `auto_updates`: `brew install --cask --force <token>` |
| Apps without an updater | cask that installs the app (see below) | none: `brew install --cask --force <token>` (replaces the older app, settings stay; `--adopt` only takes an identical version); `auto_updates` cask -> "Open to update" |
| Self-updating apps | apps not from brew, without Sparkle or App Store receipt, on the self-updating list (Chrome, Brave, Firefox, Discord, Signal, Obsidian, Docker, Steam, Zoom, Element, Autodesk Fusion, iStat Menus) or with a managed ID (`com.microsoft.*`, Jamf, ETH, …; not `com.apple.*`); skipped when another source already lists the app. Installed `CFBundleShortVersionString` (else `CFBundleVersion`) vs the cask: by app name, else by a cask whose only package ID is the app's bundle ID (Windows App); a suite cask deleting several apps (Office) only for apps of the same major version. Compared loosely: cut at `,` and ` (`, build stamps (6+ digits) and trailing `.0` dropped, a Chromium major (≥ 100) in front skipped, then only the parts both have. Progress: `N checked, all current` (green), `N to open`, or `check failed` without brew | none: "Open to update", open the app |

macOS results (`--install`):

| Result | When |
|---|---|
| `up to date` | `--list` finds nothing new (no admin, no sudo) |
| `installed` | nothing offered after the install |
| `downloaded, restart to install` (`installed · …` when others installed too) | the `Action: restart` labels downloaded and written to `macos-staged`; not failed, counts as up to date; By hand: `<title>: downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)` |
| `restart cancelled` (yellow) | `softwareupdate --install` printed `Failed to queue update and restart` (macOS wanted to restart and an app refused to quit); not failed; By hand: `<title>: restart cancelled, …` |
| `staged, restart required` | every offered label is in `macos-staged` (downloaded in this boot): nothing runs, counts as up to date; By hand: as for `downloaded` |
| `failed (still offered after install: <labels>)` | other labels still offered (Command Line Tools, …); `; owner password empty or wrong?` when nothing was downloaded |
| `not verified (still offered, no terminal: …)` | stdin not a terminal and still offered; counts as failed |
| `installed (not verified: softwareupdate --list failed)` | the second `--list` fails |
| `interrupted` | Ctrl-C in `script`, also at the sudo prompt |
| `failed (exit N)` | the first `--list` or the install fails |

App -> cask lookup (no network, no `brew info` per app):

| Step | Source |
|---|---|
| 1 | Homebrew's API cache, `$(brew --cache)/api/internal/packages.*.jws.json` (older brew: `api/cask.jws.json`) |
| 2 | the cask's `app` artifact (`BambuStudio.app` -> `bambu-studio`), else `/Applications/<x>.app` in its `uninstall delete` (`logioptionsplus.app` -> `logi-options+`) |
| 3 | several casks for one app: the token named like the app, then one without `@` (`firefox` before `firefox@beta`); disabled casks skipped |
| no cache | the cask named like the app (`brew info --cask <name>`) |

Run it as your own user, never with sudo: `--install` asks for the password itself. Install order: Adobe, App Store (sudo, short), brew, Microsoft, pipx, uv tools, VS Code, macOS (sudo, longest), then `Apps to open`. A failing source does not stop the others; a summary follows.

`Apps to open` (`--install` only, last step, no admin): the Sparkle, no-updater and self-updating checks of check mode, after brew so freshly upgraded casks are not listed; brew's own casks stay in the brew step. Installs nothing; the "not checkable" note stays in check mode.

| Result | When | Summary |
|---|---|---|
| `N to open` (yellow) | N apps listed under By hand | `total … · N to open`, exit unchanged |
| `N to open · M waiting`, `M waiting` (dim) | M apps Microsoft AutoUpdate or Jamf updates, listed last with `waiting for …` (also under By hand) | `total … · M waiting`, exit unchanged |
| `up to date` | nothing to open | counts as up to date |
| `check failed (brew not installed)`, `check failed (jq not found: brew install jq)` | no brew or jq | counts as failed, exit 1 |

`brew upgrade --cask` runs each cask's own uninstall/quit steps: it may quit running apps and show macOS Automation/App Management prompts, and pkg casks (e.g. XQuartz) call sudo themselves. Quit Discord, BetterDisplay, Hiddenbar, UTM, XQuartz and apps launched from Ghostty before running.

| brew error | Cause | Fix |
|---|---|---|
| `chown: /Applications/X.app/…: Operation not permitted`, `Permission denied @ apply2files` | the app updated itself and is now owned by root; App Management blocks even `sudo chown` from the terminal | allow the terminal under System Settings › Privacy & Security › App Management, then `mac-outdated --install` (it already removed brew's leftover backup and lists this under By hand); without that permission: `open -R /Applications/X.app`, ⌘⌫ in Finder, then `brew reinstall --cask <token>` |
| `It seems there is already an App at '…/Caskroom/<token>/<old>/X.app'` | a leftover backup from an earlier failed upgrade | `mac-outdated --install` removes it and upgrades that cask once more, when `X.app` is still in `/Applications`; otherwise By hand: move it back to `/Applications`. By hand without `mac-outdated`: `rm -rf /opt/homebrew/Caskroom/<token>/<old>/X.app`, then `brew upgrade --cask <token>` |

Check owners: `stat -f '%Su %N' /Applications/*.app`. Update such apps through `mac-outdated`, not their own "Check for Updates".

ETH-licensed App Store apps (installed from ETH Self Service, receipt `ProductionVPP`, e.g. Bitwarden, Xcode): `mas` can't update them ("Redownload Unavailable with This Apple Account"), so they never go to `mas upgrade`. The version ETH offers comes from Self Service's cache (`~/Library/Application Support/com.jamfsoftware.selfservice.mac/CocoaAppCD.storedata`, refreshed when Self Service opens):

| ETH offers | check | `--install` |
|---|---|---|
| newer than installed | outdated, `open ETH Self Service` | By hand: open ETH Self Service |
| not yet | note `App Store has <v>, ETH Self Service not yet`, not counted | left alone |
| cache unreadable | note `ETH-licensed, App Store has <v>: Jamf / ETH Self Service updates it`, not counted | left alone |

## Admin rules

- Never asks for or changes admin rights itself: elevation is your click in Privileges (menu bar lock icon).
- No sudo keep-alive, no `sudo -S`, no stored password, no restart.
- `sudo`, `softwareupdate` and `mas` run by absolute path (`/usr/bin/sudo`, `/usr/sbin/softwareupdate`, `/opt/homebrew/bin/mas`), never from `PATH`.
- The tests' path overrides (`MAC_OUTDATED_RUM`, `…_MSUPDATE`, `…_PRIVILEGESCLI`, `…_APP_DIRS`, `…_BOOTTIME`, …) count only with `MAC_OUTDATED_TEST=1`; those for what runs under sudo (`…_RUM`, `…_SOFTWAREUPDATE`, `…_SCRIPT`, `…_MAS`, `…_MAS_CELLAR`) only with a stub `MAC_OUTDATED_SUDO`, so nothing from the environment picks what runs under sudo.
- Residual risk: `mas` is Homebrew's, owned by your user, and `sudo mas upgrade` runs it as root; whoever can write it as you gets root at the next `--install` (`/opt/homebrew` is user-writable).
- Before each sudo step (Adobe, App Store, macOS) `PrivilegesCLI --status` is checked again, the others go on, exit 1:
  - admin gone -> `skipped (admin expired: click Privileges and rerun)`
  - under 2 min left -> `skipped (admin expires in N min: click Privileges and rerun)`
  - time unknown -> runs (the start already checked it)
- Admin means `PrivilegesCLI --status` says `has administrator privileges` (or `Administrator privileges have been assigned`); any other text, e.g. `Standard user privileges have been assigned by your administrator`, is not admin.
- Not admin -> exit 2. Less than 15 min left (`expire in N minutes` from `PrivilegesCLI --status`) -> exit 2. Time unknown -> asks `Continue anyway? [y/N]`.

## Greeting

New fish shells show `software not checked for N days: mac-outdated` when the last check (a plain run without a failed check, or an `--install` where nothing failed) is older than 7 days (`software not checked yet` without a stamp). Mac only, the greeting never runs the check.

## Files

| Path | What |
|---|---|
| `software-updates/mac-outdated` | the script (bash 5) |
| `software-updates/VERSION` | the version, shown in the header, `--help` and `--version` |
| `software-updates/install.sh` | symlinks into `~/.local/bin` and `~/.config/fish/completions` |
| `software-updates/completions/mac-outdated.fish` | fish tab completion: `--install`, `--version`, `--help` |
| `software-updates/tests/mac-outdated.sh` | offline tests, every tool stubbed |
| `~/.local/state/mac-outdated/last-check` | epoch of the last check without a failed source, or of the last `--install` where nothing failed |
| `~/.local/state/mac-outdated/macos-staged` | first line `boot <kern.boottime sec>`, then the macOS labels downloaded and waiting for a restart (0600); from another boot: deleted, the labels count as usual; the check shows them by hand (`<title>: downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)`), `--install` skips them (`staged, restart required`, counted as up to date); removed once `softwareupdate --list` no longer offers any |
| `~/.local/state/mac-outdated/logs/` | one log per run (0600, dir 0700), newest 20 kept |
