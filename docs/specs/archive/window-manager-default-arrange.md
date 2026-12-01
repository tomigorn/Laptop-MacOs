# window-manager: default arrangement for unmatched screens

## Goal
When no `arrange` line matches the connected screens, `yabai-snap.sh arrange` still places them: in their current left→right order, aligned as an `arrange default <top|bottom|center>` line says (bottom as shipped). Without that line, nothing changes from today.

## Done-list
- [x] `arrange default <align>` in zones.conf: used only when no specific `arrange` line matches; never matched as a location named `default` → test (`tests/arrange.sh`)
- [x] Order: connected screens sorted by their current x position, left→right → test: three stubbed screens, out-of-order list, displayplacer gets origins in x order
- [x] Alignment: `bottom`, `top`, `center` give the same y offsets as a regular line → test
- [x] No `default` line and no match: no displayplacer call, as today → test (existing case stays green)
- [x] Marks: the `default` line gets the `* ` when it is used; `none` keeps it only when neither a specific line nor `default` applies → test on the rewritten zones.conf
- [x] Log: the `no arrange line … (names: …; locations: …)` hint is still written when `default` is used → test
- [x] A single screen, or screens already in place: no displayplacer call ("already arranged") → test
- [x] Shipped `zones.conf` has `arrange default bottom` (after the specific lines) and its header explains it → read the file
- [x] `window-manager.md`: arrangement table and troubleshooting mention `default` → read the doc
- [x] Real run: `window-manager/config/yabai-snap.sh arrange` on this Mac with the current screens still picks `arrange Home`, says "already arranged" → real command
- [x] `tests/test-all.sh` green; window-manager 1.5.0, tag `window-manager-1.5.0`

## Untouched
- Matching and output of the specific `arrange` lines
- Snapping, layouts, models, monitor registration, the `bottom <pt>` Dock gap
- The skip rules (displayplacer missing, disabled screen, lists differ)

## Decisions
- 2026-12-01: order of unmatched screens = current macOS x order (a screen placed above another moves into the row)
- 2026-12-01: configurable via an `arrange default <align>` line, shipped as `bottom`; delete it to get the old behaviour
- 2026-12-01: keep the `none` mark (when neither applies) and the log hint; `*` moves to the `default` line when it is used
