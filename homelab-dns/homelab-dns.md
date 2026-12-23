# homelab-dns — per-network DNS on macOS

Use the homelab DNS server (`192.168.1.2`) as the resolver on **every** network
interface (Wi-Fi, Ethernet, USB / Thunderbolt adapters) **when the homelab is
reachable**, and fall back to DHCP everywhere else — automatically, on every
network change.

## The problem

- The homelab runs its own DNS (`192.168.1.2`) serving local domains like
  `*.homelab`. Over the **VPN** this works because the VPN pushes that DNS down
  the tunnel.
- At **home** the Mac doesn't use it: the ISP router's DHCP advertises its own
  DNS, and the ISP router is locked down so its DHCP can't be changed.
- macOS has **no per-SSID / per-network DNS setting** — DNS is global per
  interface. A static DNS on an interface would also break every *other* network
  you join on it (and macOS can't mix "static primary + DHCP fallback" on one
  interface).
- Reading the current SSID from scripts is blocked behind Location Services on
  recent macOS, so SSID-based detection is unreliable.

## The approach

Three parts, run by two `LaunchDaemon`s (a third handles [stop and start](#stop-and-start)):

- **[`homelab-dns-watch.sh`](homelab-dns-watch.sh)** — a long-running watcher
  that blocks on `route -n monitor` and only reacts when the network *path*
  changes (Wi-Fi join/leave, VPN up/down, gateway change). It does **not** poll
  and is idle (zero CPU) on a stable network. On each change it debounces, waits
  a few seconds for things to settle, then calls the actor.
  At startup: snapshot the network, run `boot`, and if the network changed meanwhile (Wi-Fi joined during the ~16 s boot probe), settle and run `change` at once; only then start the monitor. Without that recheck, a join during the boot run was missed until the timer (route events from before the monitor started are lost).
- **[`homelab-dns.sh`](homelab-dns.sh)** — the actor: probes the homelab DNS for
  a dedicated name (`probe.homelab`) **over TCP, up to 3 times**, and checks it
  returns an exact **sentinel**
  answer (`198.51.100.53`), then updates the DNS on the network services (Wi-Fi,
  Ethernet, USB / Thunderbolt adapters — discovered at runtime, so docking or
  swapping adapters needs no config change). It's deliberately asymmetric: when
  reachable it takes over **enabled** services only; when away it reverts **every**
  service it owns, **including disabled/parked ones** — see *Set enabled, revert
  everything* below.
- A **5-minute timer** ([`com.tomigorn.homelab-dns-timer.plist`](com.tomigorn.homelab-dns-timer.plist))
  re-runs the actor every 300s as a safety net (see *Why a timer too?* below). It's
  silent unless it actually changes the DNS, so a stable network stays quiet.

| Probe result                       | Meaning            | Action                              |
| ---------------------------------- | ------------------ | ----------------------------------- |
| returns the sentinel IP            | home or on VPN     | every interface's DNS → `192.168.1.2` |
| 3 tries all fail / wrong answer    | away               | revert our interfaces → DHCP (`empty`) |

This is self-validating (no SSID / IP guessing), there's no per-lookup timeout
penalty (one probe per network change, not per query — and the retries only cost
time when the homelab really is unreachable), and on the way *out*
it only ever reverts DNS it set itself — a resolver something else configured on
an interface is left untouched. (When the homelab *is* reachable it does take
over each interface's DNS — that's the whole point.)

**Why a sentinel, not just "an IP came back"?** The probe queries
`@192.168.1.2` directly, and `192.168.1.0/24` is the most common home subnet —
so on a *foreign* network you may well hit some other device at `.2`. A resolver
that hijacks NXDOMAIN or wildcards every name would hand back an IP-shaped answer
and fool a naive "did it answer?" check, pointing your DNS at a stranger's box.
Requiring the **exact** RFC 5737 TEST-NET value (`198.51.100.53`) — which is
never a real host and which only *your* AdGuard rewrite produces — turns the
probe into "did the homelab answer?" rather than "did something answer?".

> **Setup:** add a DNS rewrite in AdGuard Home: `probe.homelab → 198.51.100.53`.
> The two `fastpi.homelab` rewrites stay as-is; the probe gets its own name so the
> real records keep their real meaning and the secret can change independently.

### Why the probe uses TCP and retries (the rate-limit oscillation)

AdGuard Home rate-limits plain **UDP** DNS per client (`ratelimit`, default
**20 qps**) and silently **drops** whatever exceeds it — no error, no response,
indistinguishable from "the server isn't there".

That turned an earlier single-shot UDP probe (`dig +time=1 +tries=1`) into a
self-sustaining oscillation:

1. The probe succeeds, so the actor points **all** of the Mac's DNS at `192.168.1.2`.
2. The Mac's own DNS traffic now goes to AdGuard and bursts past 20 qps.
3. AdGuard drops the excess — including the next probe packet.
4. The actor reads that one dropped packet as "away" and strips DNS off every
   interface.
5. The Mac's load moves back to the ISP router, AdGuard goes quiet, the next probe
   succeeds → back to step 1.

The net effect: `*.homelab` names resolved only about half the time, because the
setup spent half its life in the reverted state. **Success caused the load that
caused the failure.**

Measured on the affected network:

| Probe                       | Idle    | Under ~25 qps load |
| --------------------------- | ------- | ------------------ |
| UDP, single try (old)       | 0 / 15  | **9 / 15 fail**    |
| TCP, 3 tries (current)      | 0 / 15  | **0 / 12 fail**    |

TCP is not subject to AdGuard's UDP rate limiter, so the probe stays truthful no
matter how much the Mac is querying. The 3 tries (`PROBE_TRIES`, 2s apart) cover
genuine blips such as the Pi rebooting, and only cost time when the homelab really
is unreachable — an away verdict takes ~10s instead of 1s, which is well inside the
watcher's reaction window.

> **Worth doing on the server too:** 20 qps is low for a full client machine, so the
> rate limit also drops *real* lookups (slow/failed page loads) once the Mac points
> at AdGuard. Raise it in AdGuard Home under *Settings → DNS settings → Rate limit*
> (`0` disables it), or add the Mac to `ratelimit_whitelist`. The TCP probe makes
> the switcher immune regardless, but it does not fix ordinary UDP lookups.

### Set enabled, revert everything (the parked-dock landmine)

macOS stores DNS **per network service and keeps it even when the service is
disabled or its adapter is unplugged**. That cuts two ways, so the actor is
deliberately asymmetric:

- **Setting** `192.168.1.2` only ever touches **enabled** services. Writing it
  onto a *disabled* adapter (a dock you've unplugged) would lie dormant and then
  blackhole all DNS the instant that adapter is re-enabled on a network that
  can't reach the homelab — e.g. plugging the dock in at the office and making it
  the primary service.
- **Reverting** to DHCP touches **every** service still set to our DNS,
  **including disabled ones**, precisely to defuse any such stale entry before
  the adapter is reactivated away from home.

> An earlier version skipped disabled services in *both* directions. A dock that
> picked up `192.168.1.2` while docked at home then kept it after undocking, and
> killed internet when later activated on a foreign network (DNS pointed at an
> unreachable `192.168.1.2`). The revert path now sweeps disabled services too,
> so the stale entry is cleared on the next away-from-home run.

### Why a timer too?

The watcher reacts only to *route changes* — its one blind spot is the homelab
being unreachable *at the moment of a change*. If you join Wi-Fi while the Pi is
mid-reboot, the probe fails once, DNS reverts to DHCP, and (without a timer) you'd
stay on DHCP until the **next** route change, which on a stable network could be
hours. The 5-minute timer re-probes regardless of route events, so recovery is
bounded to ≤5 min. It's a **separate** daemon (not folded into the watcher) so it
keeps re-evaluating even if the watcher ever wedges, and so the watcher keeps its
zero-CPU, event-only purity. Timer runs that change nothing are not logged.

### Why not `WatchPaths`?

The first version watched `/etc/resolv.conf` and the SystemConfiguration
directory. VPN/DNS daemons rewrite those files *constantly* even when the
network hasn't changed, so the job fired every few seconds. `route -n monitor`
is a true network-change event source — verified to emit **0 events in 25 s** on
a network where file-watching fired every 5 s.

## Network priority

macOS keeps Ethernet above Wi-Fi even behind a login page. [`net-priority.sh`](net-priority.sh) fixes the order, run by the watcher at boot and on real network changes. No timer.

| Ethernet | Wi-Fi | Action |
|---|---|---|
| fails | works | Ethernet directly below Wi-Fi |
| fails | fails | nothing, a login page stays usable |
| works | not checked | Ethernet directly above Wi-Fi |
| no address | not checked | nothing, no log line |

- **Test:** the reply must contain `NetworkManager is online`.
- **Sites, in order:** `nmcheck.gnome.org`, `ping.archlinux.org`, `network-test.debian.org`. One answer is enough.
- **Failed:** all sites fail in 2 rounds, 2s apart.
- **Plain HTTP on purpose:** a login page must be able to intercept it.
- **DNS:** each connection resolves through its own DHCP server, because a captive network can hijack DNS.
- **Coming back:** only on the next network change, for example replugging the cable.
- **Real change:** a route event counts only if the default routes or addresses differ. Some networks send route events non-stop.
- **Not covered:** the 5-minute timer runs only the DNS check.

```
2026-11-05 09:17:12  change  priority  [USB 10/100/1000 LAN]=fail wifi=ok  changed=[USB 10/100/1000 LAN]below-wifi
```

## Spotlight apps

| App | Does |
|---|---|
| **Network Log** | opens this folder in a new VS Code window, with the log as a tab |
| **Network Stop** | stops the switcher |
| **Network Start** | starts it again, checks the network right away |

```sh
homelab-dns/build-launchers.sh   # no sudo, builds them into ~/Applications
homelab-dns/make-icons.sh        # only to regenerate the icons, then build again
```

- `homelab-dns.log` here is a local, gitignored link to `/var/log/homelab-dns.log`.
- Spotlight only searches the app's file name, and learns from what you pick. It has no ranking setting.
- Remove: delete the three apps from `~/Applications`.

### Stop and start

The apps need no sudo: they set or remove `/usr/local/var/homelab-dns/stopped`, a flag in a folder you own. The third daemon, `com.tomigorn.homelab-dns-control`, watches the folder and runs both scripts with reason `control`. A notification is the apps' only feedback, the log shows the result.

| State | Run | Does |
|---|---|---|
| stopped | Network Stop's own run | services on `192.168.1.2` back to DHCP, every `en*` adapter directly above Wi-Fi, no probes, logged |
| stopped | boot, change, timer, manual | nothing, no log line |
| running | Network Start's own run | normal check of order and DNS, logged |

- Stays stopped through reboots.
- launchd can miss a folder change (`man launchd.plist`). No log line after Stop: run Start, then Stop again.

```
2026-11-06 09:00:01  control  priority  stopped  changed=[USB 10/100/1000 LAN]above-wifi
2026-11-06 09:00:01  control  iface=en0 gw=192.0.2.1  homelab=stopped tries=0  changed=[Wi-Fi]revert->dhcp
```

## Install

```sh
sudo ./install.sh
```

Installs the four scripts to `/usr/local/sbin/` and three daemons to `/Library/LaunchDaemons/` (`com.tomigorn.homelab-dns.plist`, the watcher, `com.tomigorn.homelab-dns-timer.plist`, the 5-min safety net, and `com.tomigorn.homelab-dns-control.plist`, for stop and start), creates the flag folder, then loads all three. Runs at boot, on every network change, and every 5 minutes. Safe to re-run. Run it from your own account, the flag folder gets your user as owner.

Version: `VERSION` here; the install copies it to `/usr/local/share/homelab-dns/VERSION` and logs `installed <v>`.

| Command | Shows |
|---|---|
| `homelab-dns/homelab-dns.sh --version` (repo) | `homelab-dns 1.0.0`, or `homelab-dns 0.9.0 (repo 1.0.0)`: installed copy is stale, re-run the install |
| `/usr/local/sbin/homelab-dns.sh --version` | the installed version (`?`: installed before versions existed) |

Tests: `homelab-dns/tests/homelab-dns.sh`, `net-priority.sh`, `log-launcher.sh`, `control-launcher.sh` and `build-launchers.sh` in the same folder (stubbed, no system changes), or all via `tests/test-all.sh`.

## Verify / operate

```sh
# what's active now, per enabled service:
networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | while IFS= read -r s; do
    printf '%-28s %s\n' "$s" "$(networksetup -getdnsservers "$s" | paste -sd, -)"
done

tail -f /var/log/homelab-dns.log           # one line per network change
sudo launchctl kickstart -k system/com.tomigorn.homelab-dns   # force a run
```

### Debug log

Every evaluation writes one line, e.g.:

```
2026-05-29 15:01:44  change  iface=en0 gw=192.0.2.1  homelab=reachable tries=1  changed=[Wi-Fi]set->192.168.1.2 [Thunderbolt Ethernet Slot 1]set->192.168.1.2
```

- first field — why it ran: `boot` (daemon start), `change` (network change), `timer` (5-min safety net — only logs when it changed DNS), `manual`, `control` (Network Stop or Start)
- `iface` / `gw` — interface + gateway of the default route (which network you're on)
- `homelab`      — probe result: `reachable` / `unreachable`; `stopped` when Network Stop reverted without a probe
- `tries`        — probe attempts used (`1` = answered first shot; `2`/`3` = a retry
  saved it; `3` on an `unreachable` line = all attempts failed). A creeping `tries`
  count is the early warning that the homelab DNS is getting flaky
- `changed`      — the services actually modified this run, each `[service]set->…` or
  `[service]revert->dhcp`; `none` if nothing needed changing (services already in
  the right state, or carrying a DNS that isn't ours, are not listed)

The log self-rotates at 64 KB to `homelab-dns.log.1` (capped ~128 KB total),
so it never grows unbounded — no `newsyslog`/logrotate needed.

### DNS right, but a site still acts as if you're outside

Seen 2026-12-23: DNS already `192.168.1.2`, yet Authentik on `sso.holy-grail.ch` still showed the VPN-only apps as out of network. Brave kept reusing connections it opened while the name still resolved to the public IP, so requests went out and back in and Authentik saw an outside address.

| Check | Command / step |
|---|---|
| What the Mac resolves | `dscacheutil -q host -a name sso.holy-grail.ch` → `192.168.1.2` |
| Where Brave is connected | `lsof -nP -iTCP:443 -sTCP:ESTABLISHED \| grep -i brave` → any connection to the home's public IP (`dig +short holy-grail.ch`) on `:443` = old path |
| Fix | `brave://net-internals/#dns` → Clear host cache, `brave://net-internals/#sockets` → Flush socket pools, reload (or quit Brave with ⌘Q) |

## Uninstall

```sh
sudo ./uninstall.sh
```

Unloads + deletes **all three** daemons and the four scripts, removes the flag folder (the service order stays as it is), then
reverts every interface's DNS to DHCP — but **only the ones still set to the
`192.168.1.2` we set**. Any interface that's already DHCP, or that something else
has since pointed at a custom resolver, is left untouched. Safe to re-run. (Leaves
`/var/log/homelab-dns.log` in place.)

## Tunables (top of `homelab-dns.sh`)

- `DNS_SERVER`   — homelab DNS IP (`192.168.1.2`)
- `PROBE_NAME`   — dedicated probe name resolved by the homelab DNS (`probe.homelab`)
- `PROBE_EXPECT` — exact sentinel A record the probe must return (`198.51.100.53`)
- `PROBE_TRIES`  — probe attempts before believing "away" (`3`)
- `PROBE_GAP`    — seconds between attempts (`2`)

(The interfaces to manage are no longer a tunable — every enabled network service
is discovered at runtime via `networksetup -listallnetworkservices`.)
