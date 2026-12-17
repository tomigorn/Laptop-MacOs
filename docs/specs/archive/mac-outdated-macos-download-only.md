# mac-outdated: macOS updates that need a restart are only downloaded

## Goal
`--install` never triggers a restart. Updates marked `Action: restart` are only downloaded; you install them through System Settings when it suits you. Other macOS updates (Command Line Tools, …) install as before. No Ghostty quit popup, and no `failed (exit 1)` for something that only needs a restart. Built in 1.13.0.

## Done-list
- [x] Labels with `Action: restart` in `softwareupdate --list`: `sudo softwareupdate --download <labels>`; the rest: `sudo softwareupdate --install <labels>` (no `--all`, never `--restart`). Verify: test (call log).
- [x] Result: `installed · downloaded, restart to install` (only download: `downloaded, restart to install`), green, not failed, exit 0, stamp written. Verify: test.
- [x] By hand (bottom of the run) per downloaded update: `macOS 27.3: downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)`; the check shows the same while it stays downloaded. Verify: test.
- [x] The downloaded labels go into `macos-staged`; a later run in the same boot skips them (no sudo, no download), result as for staged today, same By hand line. Verify: test.
- [x] `Failed to queue update and restart` is a known line (logged); when it shows: yellow `restart cancelled`, same By hand line, not `failed (exit 1)`. Verify: test.
- [x] A failing download or install still shows `failed (…)` and exits 1. Verify: test.
- [x] Docs: `software-updates/software-updates.md` (macOS row, results table, known lines). Verify: read through.
- [x] Version 1.13.0, tag `mac-outdated-1.13.0`; `mac-outdated --version` shows it. Verify: real command.
- [x] Real run (2026-12-17, macOS 27.3: downloaded, no popup, By hand line shown; `--download` also asks for the owner password): the owner's next `--install` with a macOS update offered: no Ghostty popup, By hand line shown. Verify: owner (needs admin and an offered update).

## Untouched
- Check mode (only the text of a downloaded update changes), the admin-time check before the step, the `script -q` pty and its log filter, the other steps.
- `mac-outdated` never restarts the Mac.

## Decisions
- 2026-12-17: restart updates only download (`softwareupdate --download`, Apple's documented route), installed later through System Settings.
- 2026-12-17: `downloaded, restart to install` is not a failure: exit 0, stamp written, By hand line (like `installed, restart required`).
- 2026-12-17: the downloaded labels reuse `macos-staged`, so a second run in the same boot does nothing for them.
- 2026-12-17: the By hand line says the update is downloaded and needs a restart to take effect.
- 2026-12-17: a `Failed to queue update and restart` gets `restart cancelled` (yellow) and the By hand line.
