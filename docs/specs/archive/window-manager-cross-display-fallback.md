# window-manager: cross-display move fallback

## Goal
⌥⌘←/→ moves a window to the next screen again on macOS 27.3, where `yabai -m window --display west|east` reports success but leaves the window where it is.

## Behaviour
- `cross()` in `yabai-snap.sh`: when the window is still on the same display after `--display`, it moves the window onto the target display with `--move abs:<x>:<y>` (target display's top-left from `yabai -m query --displays --display west|east`), then snaps it into the first/last zone there and focuses it, like a working `--display`.
- Log line in `snap.log`: `window <id> (<app>) moved by --move abs after --display <dir> did nothing`.
- If the window is still on the old display after `--move abs` too: old behaviour (log, snap into the edge zone).

## Done-list
- [x] Test: `--display` does nothing (stub `STAYS=1`), `--move abs` works → window ends in the first/last zone of the other display, focused. Verify: `window-manager/tests/walk.sh`, `tests/test-all.sh` green.
- [x] Test: both do nothing → old behaviour (edge zone, log line). Verify: same test.
- [x] Live: ⌥⌘← from the HP's left zone puts VS Code on the laptop's right half, ⌥⌘→ brings it back to the HP's left zone. Verify: real key presses by the owner, `snap.log`.
- [x] Docs: one line in `window-manager/window-manager.md` (macOS 27.3 fallback).
- [x] window-manager 1.5.1, tag `window-manager-1.5.1`.
- [x] Commit only these lines (`git add -p`): the uncommitted `keys-check` work in the same files stays out.

## Decisions
- 2026-12-18: fallback in the script rather than waiting for a yabai release; `--move abs` checked live on this Mac (works, `--display` doesn't).
