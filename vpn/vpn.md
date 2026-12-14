# VPN (fastpi)

The "fastpi VPN" Shortcut (Control Center, widget) toggles the WireGuard tunnel `fastpi` and shows the real state. All logic is in `fastpi-vpn.sh`; the Shortcut only runs it.

| File | What |
|---|---|
| `fastpi-vpn.sh` | zsh: toggles or reads the tunnel via `scutil --nc`, waits until it settles, prints the state |
| `install.sh` | symlinks `fastpi-vpn.sh` to `~/bin/fastpi-vpn.sh` for the Shortcut |
| `fastpi-VPN.shortcut` | the exported Shortcut (2 actions), double-click to import |
| `VERSION` | version, printed by `fastpi-vpn.sh --version` |
| `tests/fastpi-vpn.sh` | offline test (stubbed `scutil`, `sleep`, `afplay`, `date`) |

Needs: the WireGuard app with a tunnel named `fastpi` (`scutil --nc list` shows it).

## Install

```sh
vpn/install.sh
```

Then import `vpn/fastpi-VPN.shortcut`, or build the Shortcut by hand:
1. Run Shell Script, shell `zsh`, input none: `~/bin/fastpi-vpn.sh`
2. Show notification: Shell Script Result

Add it to Control Center or as a widget from Shortcuts.app.

## Behaviour

| Command | Does | Output |
|---|---|---|
| `fastpi-vpn.sh` / `toggle` | Connected → disconnect, else connect; waits up to 15 s for the state to settle; beeps | `ON · 09:16:42` or `OFF · 09:16:42` |
| `fastpi-vpn.sh status` | reads only, no beep | same |
| state not settled after 15 s | | `FAILED: still Connecting · 09:16:42`, exit 1 |
| no tunnel `fastpi` | | `FAILED: no VPN service fastpi · 09:16:42`, exit 1 |
| `--version`, `--help` | | `fastpi-vpn 1.1.0`, usage |

- ON only when `Connected`; `Connecting`/`Disconnecting` are waited out. A connect that fails ends as `OFF`.
- The time shows when the notification was made: Notification Center keeps old ones across reboots, so an old `ON` there is not the current state. Current state: `~/bin/fastpi-vpn.sh status`.
- `FASTPI_VPN_WAIT=<s>` changes the 15 s wait.

## Tests

```sh
vpn/tests/fastpi-vpn.sh
```
