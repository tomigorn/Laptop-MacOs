# homelab-dns: network change during the boot check

## Goal
When the network comes up while the watcher's boot check is still running (e.g. Wi-Fi joins right after boot), the watcher runs a `change` check right away, instead of leaving DNS on DHCP until the 5-minute timer.

## Cause
`homelab-dns-watch.sh` runs `run boot` (up to 3 probe tries, ~16 s without network), then takes `state=$(fingerprint)` and only then starts `route -n monitor`. A network that comes up during the boot check is already in `state`, and its route events happened before the monitor started, so no `change` run follows. Seen 2026-12-23: boot 11:49:17 `iface=none` → revert to DHCP, timer 11:54:02 sets 192.168.1.2; same on 2026-12-23 00:09 → 00:13.

## Done-list
- [x] Test (offline, `homelab-dns/tests/homelab-dns.sh`): the fingerprint changes during the boot check → the watcher runs `change` once right after `boot`, before any route event. Fails before the fix.
- [x] Test: the fingerprint is the same before and after the boot check → no extra `change` run.
- [x] `tests/test-all.sh` passes.
- [x] `homelab-dns.md` describes the startup order (snapshot, boot, recheck, monitor).
- [x] VERSION 1.0.1 → 1.0.2, tag `homelab-dns-1.0.2`; `homelab-dns/homelab-dns.sh --version` in the repo shows `1.0.2`.
- [ ] By hand (owner, needs sudo): `sudo homelab-dns/install.sh`, then `--version` shows `homelab-dns 1.0.2`.
- [ ] By hand (owner): reboot at home on Wi-Fi; `/var/log/homelab-dns.log` shows a `change … homelab=reachable … set->192.168.1.2` line within seconds of the `boot` line, not a `timer` line ~5 min later.

## Untouched
- `homelab-dns.sh` decisions, probe tries, log format.
- The 5-minute timer daemon (stays as the safety net), the control daemon, Stop/Start apps.
- Event filtering, `SETTLE` and `MIN_GAP` in the monitor loop.

## Decisions
- 2026-12-23: Take the fingerprint before `run boot`; after it, if the fingerprint differs, `run change` and take it again. Only moving the snapshot earlier is not enough: the route events from during the boot check are lost, because the monitor isn't running yet.
- 2026-12-23: Timer interval stays at 300 s; the fix removes the cause.
- 2026-12-23: Patch bump (1.0.2): a bug fix, no new behaviour.
