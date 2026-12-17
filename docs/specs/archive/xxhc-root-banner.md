# xxhc root banner

## Goal
On an `xxhc` connect to a host whose alias contains `root`, the remote greeting opens with a big "I AM ROOT" banner on a green background with a small tree, so a root server is unmistakable.

## Done-list
- [x] `XXH_SSH_ALIAS` contains `root` (case ignored) → banner above fastfetch. Verify: `terminal/tests/xxhc.fish` with stubbed fastfetch.
- [x] Other aliases (e.g. `itet-ifa-comp01`, `id-s4d-s09.ethz.ch`) → no banner. Verify: same test.
- [x] Banner: block letters "I AM ROOT" (~6 lines, ~60 columns) and a small tree (~6 lines) to its right; white/light text on a fixed hex green background (theme-proof, like the version badge). Verify: test checks content and colour code; look at a real connect.
- [x] Window narrower than ~80 columns (`$COLUMNS`) → one-line `🌳 I AM ROOT` green badge instead, nothing wraps. Verify: test with `COLUMNS=60` and `COLUMNS=120`.
- [x] Shows at connect and in `clear-greet`; not in the re-greet after an inner `ssh`. Verify: test calls each of the three.
- [ ] ✋ Live: `xxhc root6` in Ghostty shows the banner; `xxhc itet-ifa-comp01` doesn't. Verify: by hand (needs the ETH key in the agent); roadmap By hand. Offline tests and verifier passed 2026-12-17.
- [x] `terminal/SETUP_VERSION` 3.3.0, tag `terminal-3.3.0`; `terminal/terminal.md` mentions the banner.

## Untouched
- The Mac's own `fish_greeting` (local shell).
- fastfetch output, version badge, "Connected in" line, re-greet after `ssh`.
- Hosts without `root` in the alias: greeting exactly as before.

## Decisions
- 2026-12-17: match on the alias typed (`XXH_SSH_ALIAS`), not the remote hostname (root hosts' real names are `id-s4d-sNN`).
- 2026-12-17: green background (tree theme), not red.
- 2026-12-17: at connect and in `clear-greet`, not after an inner `ssh`.
- 2026-12-17: big banner with tree; under ~80 columns a one-line badge.
