# fastpi-vpn: VPN toggle Shortcut, logic in the repo

## Goal
The "fastpi VPN" Shortcut (Control Center / widget) toggles the WireGuard tunnel `fastpi` and shows the real state. All logic lives in `vpn/fastpi-vpn.sh`; the Shortcut only runs `~/bin/fastpi-vpn.sh` and shows its output.

## Why the state was sometimes wrong
- The old script read the state right after the async toggle and counted `Connecting` as ON: a connect that then fails (e.g. right after boot, no network yet) still said ON.
- The notification stays in Notification Center across reboots: after boot an old "ON" is still listed although the tunnel is off.

## Behaviour
| Command | Does | Output |
|---|---|---|
| `fastpi-vpn.sh` (= `toggle`) | Connected → stop, else start; waits until the state settles (max 15 s) | `ON · 09:16`, `OFF · 09:16`, or `FAILED: still Connecting · 09:16` (exit 1) |
| `fastpi-vpn.sh status` | reads the state only | same format |
| `fastpi-vpn.sh --version`, `--help` | as every repo tool | |

- State from `scutil --nc status fastpi` (first line), not `scutil --nc list | grep`.
- ON only for `Connected`; `Connecting`/`Disconnecting` are waited out, never reported as a result.
- The time in the output makes a stale notification recognisable.
- Beep: `afplay /System/Library/Sounds/Tink.aiff` after the toggle (not on `status`).
- Unknown service (`fastpi` missing): `FAILED: no VPN service fastpi`, exit 1.
- A connect that fails falls back to `Disconnected` and ends as `OFF`; a state still moving after the wait before the toggle: `FAILED`, no start/stop, no beep.

## Shortcut (rebuilt by hand once)
1. Run Shell Script, shell `/bin/zsh`: `~/bin/fastpi-vpn.sh`
2. Show notification: Shell Script Result

## Done-list
- [x] `vpn/fastpi-vpn.sh`, `vpn/install.sh` (symlink to `~/bin`, like backdrop-carousel), `vpn/VERSION` 1.0.0, `vpn/vpn.md` → verify: files exist, `install.sh` run, `~/bin/fastpi-vpn.sh --version` shows `fastpi-vpn 1.0.0`
- [x] Offline tests `vpn/tests/fastpi-vpn.sh` with a fake `scutil` (settle wait, ON/OFF/FAILED, Connecting not ON, timeout, missing service, status beeps not), wired into `tests/test-all.sh` → verify: `tests/test-all.sh` passes
- [x] Real run: `~/bin/fastpi-vpn.sh` twice from the terminal turns the tunnel on, then off; `scutil --nc status fastpi` agrees each time → verify: real command
- [x] ✋ Shortcut rebuilt to the 2 actions above, run from Control Center shows the correct state → ✋ by hand (owner), Claude can't drive Shortcuts.app
- [x] README row, `CLAUDE.md` `## Version (fastpi-vpn)` block and install step, roadmap → verify: read
- [x] Tag `fastpi-vpn-1.0.0`

## Untouched
- The WireGuard app and its `fastpi` tunnel config.
- The Backdrop Shortcut and every other tool folder.

## Decisions (2026-12-14)
- Toggle in the script via `scutil --nc start/stop` (tested: Connecting → Connected in ~1 s, Disconnecting → Disconnected), not the native Toggle action.
- Notification stays a Shortcut action (osascript notifications are off-limits outside restart-launcher); beep moves into the script as `afplay`.
- Versioned like the other tools: `vpn/VERSION`, tag `fastpi-vpn-X.Y.Z`.
- Exported `.shortcut` file: dropped (2026-12-14), export needs an iCloud signature that fails on this Mac; vpn.md has the 2 rebuild steps.
- Shortcut rebuilt and run from Control Center by the owner 2026-12-14: ON, then OFF, matching scutil.
- Output time with seconds, 1.1.0.
- Folder `vpn/`.
- Beep after the state settled, in the foreground (a background `afplay` may be cut off when the Shortcut's shell exits).
- Real run 2026-12-14 under the Shortcut's minimal PATH: ON/OFF matched `scutil` both times (also checked by the verifier).
