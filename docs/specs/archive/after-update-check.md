# After-update check

## Goal
One read-only command run on the real Mac right after a macOS update: per setting and tool ✓ / ✗ / ➖, so it is clear at once what still works and what the update broke.

## What it does
- `after-update` (`after-update/after-update.sh`, bash 5; checks in `after-update/checks.conf`), read-only: no `defaults write`, no `launchctl` load/submit/bootstrap, no sudo, no network toggles, no remote connects.
- Sections in order, each line `✓ / ✗ / ➖ <topic>: <what>` with the reason on ✗ and ➖; summary `ok N  broken M  skipped K` at the end, exit 1 on any ✗.
  1. **Offline tests**: runs `tests/test-all.sh`, one line with its passed/failed count, failed names listed.
  2. **Shell and tools**: Homebrew bash 5, fish, starship, atuin, xxh, ghostty, shellcheck, gitleaks run (`--version`); fish config, starship, greeting and xxhc symlinks point into the repo; a new `fish -c fish_greeting` shows the setup version.
  3. **Own tools**: each installed link points into the repo and `--version` matches its `VERSION` file: `mac-outdated`, `ssh-why`, `~/bin/backdrop-sync.sh`, `~/bin/backdrop-wallpaper` (runs), `~/bin/fastpi-vpn.sh`, `homelab-dns` installed copy vs repo, `Virt-Manager.app` and the homelab-dns Spotlight apps exist.
  4. **Background jobs**: homelab-dns watcher, timer and control daemons loaded (`launchctl print`, read only), log recently written; libvirt service; DNS currently set as homelab-dns expects for the network it is on.
  5. **Window manager**: yabai and skhd running; `yabai -m query --displays` answers (Accessibility kept); skhd not blocked by secure input; `~/.config/yabai` and skhd links point into the repo; `zones.conf` parses.
  6. **Git**: identity and signing per folder (`~/development/work/`, `~/development/private/`) via `git config` in a test folder; signing key readable; global hooks path set.
  7. **ssh**: `ssh -G` resolves the configured hosts (beefy, tower, root6, …) without errors; agent reachable. No connect.
  8. **Network checks**: anything needing home LAN, VPN or the ETH key → ➖ with the reason.
  9. **Apps**: iStat Menus, ForkLift, Logi Options+, Obsidian, Ghostty installed; those that autostart are running; Obsidian `no-strikethrough.css` still in the vault's snippets.
  10. **Settings vs baseline**: curated `defaults` keys (Finder, scrolling, Dock incl. spacer, menu bar / Control Center items, appearance, accent, wallpaper source, …) (list: `after-update/settings-keys.conf`) compared with `after-update/baseline.conf`; a changed key is ✗ with `old → new`.
  11. **By hand**: short checklist of what a script can't read (Finder sidebar items, battery charge limit 80%, Spotlight result sources, Logi scroll direction, menu bar look).
- `--snapshot` writes the current values of the curated keys to `after-update/baseline.conf` (only the listed keys, no whole domains); the owner reviews it before commit.
- `--help`, fish completion, hint at the end (`--snapshot` after an intended change).

## Done-list
- [x] offline tests for `after-update.sh` with stubbed tools: every check kind and custom check, summary, exit code, baseline diff `old → new`, `--snapshot` writes only listed keys → `after-update/tests/after-update.sh`, run by `test-all.sh`
- [x] sections 1–11 as above; each line names what it checked
- [x] real run on this Mac: all ✓ or ➖ with a reason, any ✗ explained (real command, output shown to the owner)
- [x] `--snapshot` on this Mac; owner reviews `baseline.conf` before commit
- [x] runs without sudo and without any action from the MDE list (only read-only `launchctl print`)
- [x] `tests/tests.md` and `README.md` document it; `macos-settings.md` points to the baseline

## Untouched
The tools themselves, their install scripts, the existing offline tests, all system settings.

## Decisions
- 2026-12-18: one script, `test-all.sh` first, then live checks, then settings (⭐ 1a)
- 2026-12-18: `defaults read` where possible, the rest as a by-hand checklist (⭐ 2a)
- 2026-12-18: network-dependent checks ➖ with reason; no remote connect, no VPN toggle (⭐ 3a)
- 2026-12-18: background jobs via read-only `launchctl print`, `pgrep`, logs (⭐ 4a)
- 2026-12-18: apps we only installed: installed + running where autostart, Obsidian snippet (⭐ 5a)
- 2026-12-18: yabai / skhd / window-manager included (owner, bugs fixed)
- 2026-12-18: looks and menu bar via a baseline snapshot of curated keys, `--snapshot` (⭐ a)
- 2026-12-18: no own version; own folder `after-update/` (test-all only runs `*/tests/*`), checks as lines in `checks.conf`
- 2026-12-18: net-diag.sh left to test-all's syntax check (no `--help`, nothing installed)
- 2026-12-18: ConnectMeNow not installed: its app line dropped from checks.conf (owner, ⭐ 1a)
- 2026-12-18: baseline.conf committed to the repo (owner, ⭐ 2a)
- 2026-12-18: offline tests also cover every custom check (owner: full tests)
