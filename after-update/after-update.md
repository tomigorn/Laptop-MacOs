# after-update

Read-only check of every tool and setting of this repo. Run it right after a macOS update: ✓ works, ✗ broken, ➖ skipped (with the reason). Exit 1 when anything is broken.

## Install

`after-update/install.sh`: links `after-update` into `~/.local/bin` and its fish completion.

## Use

| Command | What |
|---|---|
| `after-update` | everything, ~7 min (`tests/test-all.sh` is most of it) |
| `after-update --only shell,tools,settings` | only these sections, seconds |
| `after-update --sections` | list the sections |
| `after-update --snapshot` | save today's settings as the baseline; review `git diff after-update/baseline.conf`, then commit |
| `after-update --lint` | check that the config files parse |

Sections: `tests`, `shell`, `tools`, `jobs`, `window-manager`, `git`, `ssh`, `network`, `apps`, `settings`, `by-hand` (a checklist of what a script can't read).

## Files

| File | What |
|---|---|
| `checks.conf` | every check, one line: `section \| kind \| arguments`; kinds in its header |
| `settings-keys.conf` | which settings (`defaults` keys, Dock, menu bar) are compared |
| `baseline.conf` | their known-good values, written by `--snapshot` |

A new tool or setting: add a line to `checks.conf` or `settings-keys.conf` (then `--snapshot`).

## A ✗ after an update

- setting changed on purpose: `after-update --snapshot`
- link or tool missing: rerun that folder's `install.sh`
- `yabai has Accessibility` ✗: System Settings → Privacy & Security → Accessibility, re-enable yabai

## Rules

Read only: no `defaults write`, no sudo, `launchctl print` only, no remote connect, no VPN toggle.

## Tests

`after-update/tests/after-update.sh` (offline, stubbed tools, temp `HOME`), part of `tests/test-all.sh`.
