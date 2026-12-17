# Terminal setup

Fish shell on the Mac, plus a portable environment that SSH-connects to any remote host with the same shell, prompt, and history — without installing anything on the remote and without leaving any trace when you disconnect.

---

## What this is

The setup has two parts:

**Local (Mac):** fish shell with starship prompt, fastfetch system info greeting, and atuin for searchable shell history.

**Remote (via xxh):** when you run `xxhc hostname`, the tool [xxh](https://github.com/xxh/xxh) uploads a self-contained bundle to the remote over SCP — portable fish binary, starship, fastfetch, atuin, bat, and all config — starts a fish session inside it, and on disconnect removes everything. The remote host never gets a modified `.bashrc`, no binaries persist in `PATH`, and the session's home (`~/.xxh-<sid>`) is deleted the moment you exit. Remote shell history is merged back into your local atuin database before cleanup, tagged with the remote hostname so you can tell where each command ran.

---

## Architecture: why it works this way

**Why xxh instead of `ssh host bash`?**
Plain SSH gives you whatever shell the remote has, with none of your config. xxh carries the entire shell as a self-contained bundle, so you get the same experience everywhere regardless of what the host has installed.

**Why fish?**
Fish has excellent interactive features (completions, syntax highlighting, history) and a clean config model. We upload a portable static fish binary (official fish 4.x `linux-<arch>` build — a single self-contained executable with functions/completions embedded), so it runs on any Linux host without being installed.

**Why SCP instead of rsync?**
SSH ControlMaster multiplexing (used for fast repeated connections) conflicts with how xxh calls rsync internally. Using SCP avoids this entirely.

**Why wipe on disconnect?**
The remotes are shared admin accounts used by multiple people. Nothing should be left behind — no history, no binaries, no config. The cost is re-uploading the bundle on every connect — ~71 MB on disk, ~26 MB on the wire. SSH-level compression is refused on the ETH fleet, so the upload goes through `scp-wrapper.sh`, which compresses it locally and unpacks it remotely.

**Why symlinks for config files?**
All config lives in this git directory (`terminal/`). The real paths (`~/.config/starship.toml`, etc.) are symlinks pointing here. This means editing a file in the repo takes effect immediately with no copy step, and git is always the source of truth. Without symlinks you'd have two copies that drift apart.

**Why per-architecture binary stores?**
The bundled binaries are native Linux ELF executables. An x86_64 binary cannot run on an ARM host (Raspberry Pi) and vice versa — it fails at exec time with `Exec format error`, even though the scp upload itself succeeds. So we keep one store per architecture under `~/.xxh/arch/<arch>/` (`x86_64`, `aarch64`), each holding fish plus starship/atuin/bat/fastfetch built for that arch. `install.sh` stages those into a dedicated xxh home per arch (`~/.xxh-homes/<arch>`); on connect, `xxhc` runs `uname -m` on the remote and points xxh at the matching home (`+lh`). See "Multi-architecture support" below.

**Why are binaries plain copies instead of symlinks?**
Each arch home's build dir (`~/.xxh-homes/<arch>/.xxh/shells/xxh-shell-fish/build/`) holds plain copies of the arch-specific sources in `~/.xxh/arch/<arch>/` — the same Linux ELF files. `install.sh` stages them once per home; a plain copy (not a symlink) is what xxh expects to upload.

---

## Local setup (Mac)

**Tools** (all via Homebrew):
- `fish` — shell
- `starship` — prompt (macOS binary, local only)
- `fastfetch` — system info on every new shell (macOS binary locally, Linux binary on remote)
- `atuin` — shell history with fuzzy search; up arrow and Ctrl-R open the TUI
- `bat` — syntax-highlighting file viewer (`cat` replacement); macOS binary locally, Linux binary on remote

**`~/.config/fish/config.fish`:**
```fish
starship init fish | source
atuin init fish | source
```

**`~/.config/fish/functions/fish_greeting.fish`:**
```fish
function fish_greeting
    fastfetch
end
```
(Simplified; the real one also shows the setup version and, on the Mac, `software not checked for N days: mac-outdated` when the last [software check](../software-updates/software-updates.md) is older than 7 days.)
fastfetch shows OS, CPU, memory, uptime. It auto-detects the system and shows the correct distro name and logo whether running on macOS or any Linux distro.

**`~/.config/starship.toml`:**
Configures the prompt. Key design decisions:
- `custom.local` shows a bold yellow label (currently `!! local MacOS !!`) only when `$SSH_CONNECTION` is unset — appears on the Mac, invisible on every remote host, making it immediately clear where you are; checked with `sh`, not fish, so a busy Mac never drops it
- `hostname` is `ssh_only = true` — the `@ hostname` part only appears on SSH sessions, not locally
- `env_var.XXH_SSH_ALIAS` only renders when `$XXH_SSH_ALIAS` is set, which only happens via `xxhc` — so `(myserver)` never clutters the local prompt
- `git_status` uses full-word labels (`!modified`, `?untracked`, etc.) instead of symbols alone for clarity

### Tab-completion for your own scripts

Fish autoloads a command's completions from `~/.config/fish/completions/<cmd>.fish` — but **only when `<cmd>` is resolvable on `$PATH`**. A script you only ever run as `./tool.py` from its own folder never triggers autoload (fish just offers filenames, which looks like completion is "broken"). There's no rescan to trigger — the fix is to get the command on `$PATH`. So for a custom tool, two symlinks:

```fish
# 1. put the script on PATH (also lets you run it from any directory)
ln -sf /path/to/tool.py ~/.local/bin/tool.py
# 2. symlink its completion into fish's completions dir
ln -sf /path/to/tool.py.fish ~/.config/fish/completions/tool.py.fish
```

Open a new shell (or `source` the completion file) and `<Tab>` works, for both `tool.py` and `./tool.py`.

Concrete example: the `sync-from-gitlab.py` mirror tool (in `~/development/work/search-repos`) ships its own completion under `completions/`, and those two symlinks wire it in. The completion lives **with the tool**, not in this repo — these are just machine-local symlinks, so `install.sh` doesn't manage them (it doesn't touch `~/.config/fish/completions/` at all today).

---

## Remote setup via xxh

### Multi-architecture support

The uploaded binaries are native Linux executables, so they must match the remote CPU. `xxhc` handles this automatically:

1. After establishing the ControlMaster tunnel, it runs `date +%s.%N; uname -m` on the remote (reuses the tunnel, effectively instant). The `date` half is not about architecture — it rides along so the clock-skew measurement costs no extra round trip (see "Connect timer").
2. It maps the result to a supported architecture — `x86_64`/`amd64` → `x86_64`, `aarch64`/`arm64` → `aarch64`.
3. It points xxh (`+lh ~/.xxh-homes/<arch>`) at the **dedicated, pre-built home for that arch** — built once by `install.sh` (step 8) with that arch's binaries already staged and the config symlinks in place. No per-connect copying.
4. xxh then uploads that home's build dir and runs as usual.

An unknown or undetectable architecture aborts with a clear message and **no upload** — better than shipping binaries that die with `Exec format error` on the remote.

**Why a home per arch (not one shared build dir):** earlier, `xxhc` copied the matching store into a *single* shared upload dir on every connect. That had a race — two `xxhc` sessions to different-arch hosts started simultaneously could interleave the copy with the other's upload and ship the wrong binaries. Giving each arch its own home removes the shared mutable dir entirely (no race, no lock needed) and also drops the ~71 MB per-connect copy, so connects are a touch faster.

**Binary vs config:** every *binary* (`fish`, `starship`, `atuin`, `bat`, `fastfetch`) is architecture-specific and lives in that arch's home (staged from the per-arch store under `~/.xxh/arch/<arch>/`). Every *config file* (`starship.toml`, `xxh-config.fish`, atuin config) is shared — each home symlinks them from the repo.

**fish source:** fish is the official `fish-shell` 4.x `linux-<arch>` release — a single self-contained binary (functions/completions embedded, no `share/` tree), available for both `x86_64` and `aarch64`. This replaced `xxh/fish-portable`, which only ever published x86_64.

**fastfetch source:** fastfetch is the official `linux-<arch>-polyfilled` release asset, **not** the plain `linux-<arch>` one. The two are the same build with the same `GLIBC_2.34` floor; the polyfilled variant is simply stripped of DWARF debug info, which takes it from 11.1 MB to 3.1 MB. Dropping the `-polyfilled` suffix silently re-adds ~8 MB to every connect.

### What gets uploaded on connect (~71 MB on disk, ~26 MB on the wire)

| File | Size | Purpose |
|---|---|---|
| `fish-portable/bin/fish` | ~15 MB | Single self-contained fish 4.x binary, runs on any Linux |
| `atuin` | ~35 MB | Shell history with search |
| `starship` | ~12 MB | Prompt binary |
| `fastfetch` | ~3 MB | System info greeting (stripped `-polyfilled` build) |
| `bat` | ~7 MB | Syntax-highlighting file viewer |
| `xxh-config.fish`, `starship.toml`, entrypoint | <1 MB | Config and session bootstrap |

The upload goes through `scp-wrapper.sh`, which tar-pipes it through `zstd`, so the ~71 MB on disk crosses the wire as roughly 26 MB. On a remote without `zstd` it uses `gzip` (~27 MB); on one without `tar` it falls back to plain `scp`, where SSH-level `Compression=yes` applies if the server allows it. The tar runs with `--no-xattrs`: macOS keeps re-tagging files with `com.apple.provenance`, and GNU tar on the remote warned `Ignoring unknown extended header keyword` once per tagged file.

The upload happens on every connect because the remote is always wiped on disconnect — there's nothing to reuse.

### What the remote session looks like

On connect the greeting prints:
```
[root hosts only: green "I AM ROOT" banner with a tree]
[fastfetch output — OS, CPU, memory, uptime, hostname, distro logo]

    Tomigorn's xxhc Terminal Setup — v1.4.2
  Connected in 15.3s

tomigorn @ remote-host (myserver) ~
›
```

**Root banner**: when the alias given to `xxhc` contains `root` (case ignored, e.g. `root6`, `root-itet`), a green "I AM ROOT" block banner with a tree sits above fastfetch; under 80 columns a one-line `🌳 I AM ROOT` badge. It matches the alias, not the hostname (root hosts are named `id-s4d-sNN`). Shown at connect and in `clear-greet`, not after an inner `ssh` hop.

The connect time is measured end to end: the clock starts on the *first line* of
`xxhc` (before the ControlMaster dial, arch probe, staging-dir probe and history
pre-seed) and is read at the *end* of the greeting (after fastfetch has rendered),
so the figure matches the wait you actually experience — from pressing enter to
getting the prompt back. It is shown to a tenth of a second.

Those two ends sit on **two different clocks** — start on the Mac, stop on the
remote — so the remote's clock error used to land straight in the figure (a host
running 7 minutes fast reported `Connected in 422.3s` for a two-second connect).
`xxhc` now measures that offset and rebases the start onto the remote's clock; see
"Connect timer" below.

| Prompt part | Meaning | Colour | When shown |
|---|---|---|---|
| `!! local MacOS !!` | local machine indicator | bold yellow | local only (hidden on SSH) |
| `tomigorn` | username | green | always |
| `@ remote-host` | real hostname of the remote | yellow | SSH sessions only |
| `(myserver)` | SSH alias you typed | blue | via `xxhc` only |
| `~` | current directory | cyan | always |

### Tests

Offline (greeting, xxhc, xxhc-bench, wrappers, starship, remote-binaries, install): `tests/test-all.sh`. Live:

`terminal/tests/concurrent-sessions.fish <host>` is a live integration test — it
needs a reachable host and takes about 90 seconds. It runs two overlapping
sessions and asserts that the first keeps its binaries while the second connects
and exits, that both merge their history, that no home is left on the remote, and
that a home whose owner is dead is swept on the next connect.

```
terminal/tests/concurrent-sessions.fish root6
```

### What gets cleaned up on disconnect

- `fish/generated_completions/` — removed by the `fish_exit` handler to avoid NFS stub file issues
- `~/.xxh-<sid>/` — this session's remote home, deleted by the `_xxhc_cleanup_home` `fish_exit` handler on the remote (see below); `xxhc` also runs an explicit `rm -rf ~/.xxh-<sid>` via SSH after the session as a backup. Only ever *this* session's home — see "Concurrent sessions to one host"
- history-transfer files — written to a **per-user private staging dir** (`$XDG_RUNTIME_DIR`, mode `0700`, or a `0700` fallback dir in `/tmp`), removed by `xxhc` after the history merge; `$XDG_RUNTIME_DIR` is also auto-cleared by systemd on logout, so nothing leaks even if the connection drops. They are never written to world-readable shared `/tmp`.
- `.bashrc`, `.bash_profile`, `.profile` — never touched
- No binaries left in `PATH`. No background processes are started by xxhc itself — the one exception is the ssh-agent attach (see the "ssh-agent attach" step under `xxh/xxh-config.fish` below): it reuses an existing agent when one is running, and only *starts* a persistent `ssh-agent` if none exists, matching what the host's own `/etc/profile.d` login handler does for a normal `ssh` login

**Why two cleanup paths for the session home?** The `_xxhc_cleanup_home` fish handler is the primary cleanup: it runs on both clean exit and SIGHUP (VPN drop, terminal crash, lost connection), because the remote sshd sends SIGHUP to the fish process as soon as it detects the connection is dead. It removes `$XXH_HOME` and nothing else, guarded against `/`, `$HOME`, `$USER_HOME` and any path not shaped like an xxh home. `xxhc` also runs an explicit `ssh … "rm -rf ~/.xxh-<sid>"` after the session returns as a fallback for the rare case where fish is SIGKILL'd without firing `fish_exit`; a SIGKILL that defeats both is caught by the stale-home sweep on the next connect. Note: previously xxh's `+hhr` flag was used for a second pass, but it ran its own `chmod -R u+w ~/.xxh && rm -rf` *after* the fish handler had already deleted the directory, producing a spurious `chmod: cannot access … No such file or directory` error on every exit.

If the session home cannot be removed (permissions, filesystem issue), `xxhc` detects this by SSH-ing back after the session and shows a red warning box with the manual fix command.

### Concurrent sessions to one host

Several `xxhc` sessions to the same host can run at once. Each is fully
independent: its own binaries, its own atuin database, its own cleanup.

**Each session gets its own remote home.** `xxhc` passes `+hh ~/.xxh-<sid>`,
where `<sid>` is `<local fish pid>-<epoch>`. This matters because `+hhh: "~"`
puts `HOME` at the real remote home but leaves `XDG_*` resolving *inside* the xxh
home, so `XDG_DATA_HOME/atuin/history.db` — and the whole binary bundle on
`PATH` — live there. A single shared `~/.xxh` therefore made every session's
environment and history one shared mutable path.

It cost nothing to split. `+if` already forces a full re-upload on every connect,
so a fresh per-session directory transfers exactly what a shared one did.

**What a second session used to do to the first**, before v1.5:

| | effect on the live session |
|---|---|
| `+if` wipe at connect (`rm -rf ~/.xxh/.xxh`) | deleted the binaries it was running — `atuin: command not found` |
| `rm -rf ~/.xxh` at exit | deleted its environment *and* its unexported history |
| `cp <preseed> history.db` at startup | overwrote the SQLite file it had open, leaving mismatched `-wal`/`-shm` — atuin then printed errors instead of history |

**Stale homes.** A fixed `~/.xxh` was self-cleaning: the next session removed
whatever the last one left. Per-session names give that up, so every session
writes its own remote fish PID to `$XXH_HOME/.owner-pid` and, at startup, removes
the other `~/.xxh*` homes whose owner is no longer alive (`kill -0`). A home with
no `.owner-pid` is removed only when it is more than a day old, which leaves a
peer that is still uploading alone and clears out any `~/.xxh` left by the
pre-1.5 scheme.

**Shared tunnel, unshared teardown.** The ControlMaster stays shared — one
multiplexed tunnel per host is the point of it — but each session claims it with
a file at `~/.ssh/cm/xxh-<alias>.users/<sid>`, and only the session that removes
the last claim runs `-O stop`. The master is created only when `-O check` finds
none, since with a socket already present `-fN` would attach as a background
slave that lingers for the life of the master.

**History between concurrent sessions** is not shared live, by design. Each
session pre-seeds from `~/.xxh/history/<alias>.db` as it stood at connect time,
and merges back on disconnect. Two sessions that ran at once therefore see each
other's commands only after both have ended.

### Remote atuin history sync

History flows in both directions so each host accumulates its own history across sessions:

All transfer files live in a **per-user private staging dir** on the remote — `$XDG_RUNTIME_DIR` (mode `0700`, auto-cleaned by systemd on logout) or a `0700` fallback in `/tmp` — never world-readable shared `/tmp`. `xxhc` resolves that dir once over the ControlMaster tunnel and passes it to the session via `XXH_STAGE_DIR`. Every transfer file — pre-seed and export alike — carries the per-session id `XXH_STAGE_ID` (see "Concurrent sessions to one host").

**On connect:**
`xxhc` checks for a per-host history file at `~/.xxh/history/<alias>.db` on the Mac. If it exists (from a previous session), it SCPs it into the remote staging dir before calling xxh. The remote fish startup (`xxh-config.fish`) picks this up and uses it to seed the atuin database — so you immediately have history from all previous sessions on that host.

**On disconnect:**
Before the remote fish session exits it copies its atuin database to the staging dir. atuin uses SQLite WAL mode, so recent writes live in the `-wal` file rather than the main `.db`. The remote folds the WAL into the main file with `PRAGMA wal_checkpoint(TRUNCATE)` *when the host has the `sqlite3` CLI*; it also copies any `-wal`/`-shm` sidecars regardless, so **no history is lost on hosts without `sqlite3`**. After `xxhc` returns, the file(s) are SCP'd back to the Mac (which always has `sqlite3`), checkpointed again to consolidate, then merged into your local atuin database with `INSERT OR IGNORE` over an **explicit column list** (not `SELECT *`, so a schema column-order difference between atuin versions can't misalign data). A clean single-file copy is saved as `~/.xxh/history/<alias>.db` for the next connect's preseed.

**Keep atuin sync disabled.** This merge writes directly into atuin's `history.db`. That's stable as long as you don't enable atuin's server sync (`auto_sync` stays `false`, which the remote config enforces) — a sync/store rebuild reconstructs `history.db` from atuin's record store and would drop directly-inserted rows.

The per-host files at `~/.xxh/history/` are not in git (personal history data). They grow over time and are the only persistent state on the Mac side of this system.

Each merged command is tagged with the remote hostname (e.g. `tomigorn@remote-host`), so locally you can distinguish them:

```fish
atuin search --format "{host} {command}" | grep remote-host
# or query the DB directly:
sqlite3 ~/.local/share/atuin/history.db \
  "SELECT command FROM history WHERE hostname LIKE '%remote-host%' ORDER BY timestamp DESC LIMIT 50"
```

The atuin TUI (Ctrl-R / up arrow) shows all history including remote commands; the host column identifies where each ran.

---

## File layout

All config lives in this directory and is **symlinked** from its real home path. Editing any file here takes effect immediately everywhere — no copy step needed.

```
terminal/
  terminal.md                             this file
  install.sh                                automated setup for a new Mac
  remote-binaries.sh                      downloads the pinned remote binaries, sha256-checked
  remote-binaries.conf                    pin file: version, asset, sha256 per tool and arch

  .config/
    xxh/config.xxhc                       xxh connection settings (all hosts)
    starship.toml                         prompt config — local and remote
    fish/
      config.fish                         local Mac fish startup
      functions/
        fish_greeting.fish                fastfetch greeting
        xxhc.fish                         xxh connect wrapper + history sync
        clear-greet.fish                  clear the screen, then greet
        xxhc-bench.fish                   connect-time benchmark
      completions/
        xxhc-bench.fish                   tab completion for xxhc-bench

  .xxh/
    ssh-wrapper.sh                        forces ControlMaster=no + Compression=yes for the (dormant) rsync path
    scp-wrapper.sh                        tar-pipes the upload through zstd/gzip; falls back to scp
    xxh-config.fish                       fish session init on the remote

  SETUP_VERSION                           terminal setup version (shown in the greeting)
  benchmarks.md                           xxhc-bench results, one row per host and run
  tests/                                  greeting, xxhc, wrapper, remote-binaries, install tests; concurrent-sessions.fish is live
  ghostty.icns                            Ghostty custom icon (referenced from ~/.config/ghostty/config)
```

### Symlinks

Set up once by `install.sh` (or manually), then completely transparent:

```
~/.config/xxh/config.xxhc                              → terminal/.config/xxh/config.xxhc
~/.config/starship.toml                                 → terminal/.config/starship.toml
~/.config/fish/config.fish                              → terminal/.config/fish/config.fish
~/.config/fish/functions/fish_greeting.fish             → terminal/.config/fish/functions/fish_greeting.fish
~/.config/fish/functions/xxhc.fish                      → terminal/.config/fish/functions/xxhc.fish
~/.config/fish/functions/clear-greet.fish               → terminal/.config/fish/functions/clear-greet.fish
~/.config/fish/functions/xxhc-bench.fish                → terminal/.config/fish/functions/xxhc-bench.fish
~/.config/fish/completions/xxhc-bench.fish              → terminal/.config/fish/completions/xxhc-bench.fish
~/.xxh/ssh-wrapper.sh                                   → terminal/.xxh/ssh-wrapper.sh
~/.xxh/scp-wrapper.sh                                   → terminal/.xxh/scp-wrapper.sh
~/.xxh/.xxh/shells/xxh-shell-fish/build/xxh-config.fish → terminal/.xxh/xxh-config.fish
~/.xxh/.xxh/shells/xxh-shell-fish/build/starship.toml   → terminal/.config/starship.toml
```

The last two symlinks point into the xxh build directory — the directory xxh uploads on every connect. This means editing `starship.toml` or `xxh-config.fish` in the repo is enough; the next `xxhc` connect picks up the change automatically.

### Not in git

```
# per-architecture binary stores (sources) — one set per remote arch
~/.xxh/arch/x86_64/fish-portable/bin/{fish,fish.sh}      official fish 4.x, x86_64
~/.xxh/arch/x86_64/bin/{starship,atuin,bat,fastfetch}    x86_64 static binaries
~/.xxh/arch/aarch64/fish-portable/bin/{fish,fish.sh}     official fish 4.x, aarch64
~/.xxh/arch/aarch64/bin/{starship,atuin,bat,fastfetch}   aarch64 static binaries
~/.xxh/arch/<arch>/VERSIONS                               installed version per tool (tool version)

~/.xxh/history/<alias>.db    per-host atuin history, grows across sessions

# per-arch xxh homes — built once by install.sh, selected per connect via +lh.
# Each home's build dir holds plain copies of that arch's store above.
~/.xxh-homes/x86_64/.xxh/shells/xxh-shell-fish/build/{bin,fish-portable}
~/.xxh-homes/aarch64/.xxh/shells/xxh-shell-fish/build/{bin,fish-portable}

# default xxh build dir — only for a bare `xxh <host>` (without xxhc), staged x86_64
~/.xxh/.xxh/shells/xxh-shell-fish/build/{bin,fish-portable}
```

---

## Config files explained

### `xxh/config.xxhc`

```yaml
hosts:
  ".*":
    +s: xxh-shell-fish
    ++pexpect-timeout: "30"
    ++copy-method: scp
    ++scp-command: ~/.xxh/scp-wrapper.sh
    +if:
    +hhh: "~"
    -o:
      - ControlMaster=auto
      - ControlPath=~/.ssh/cm/xxh-%n
      - Compression=yes
      - ServerAliveInterval=15
      - ServerAliveCountMax=3
```

| Option | Effect | Why |
|---|---|---|
| `+s: xxh-shell-fish` | Use the portable fish plugin | Carries fish to any Linux host |
| `++pexpect-timeout: "30"` | Wait up to 30 s during handshake | Some hosts are slow to respond |
| `++copy-method: scp` | Use SCP for uploads | rsync conflicts with ControlMaster |
| `+if:` | Always upload without prompting | `xxhc` wipes the session home on disconnect and each session gets a fresh one, so xxh would ask "Install? [Y/n]" every time without this |
| `+hhh: "~"` | Set `HOME` to real remote home | Without this, `HOME` is set to the session home and `cd ~` lands in the wrong place. `XDG_*` still resolves inside the session home, which is what keeps each session's atuin DB separate |
| `-o ControlMaster=auto` | Reuse existing ControlMaster socket | `xxhc` pre-creates the socket before xxh runs, so xxh's internal SCP reuses the already-established tunnel — critical for hosts behind ProxyJump |
| `-o ControlPath=~/.ssh/cm/xxh-%n` | Dedicated socket path for xxh connections | Uses a separate path from regular SSH sockets (which use `%r@%h:%p`) to avoid conflicts |
| `-o Compression=yes` | zlib-compress the transfer | The bundle upload is handled by `scp-wrapper.sh` now, so this covers the rest: the atuin history transfers in `xxhc`, and the upload itself whenever the wrapper falls back to plain `scp`. Also set on all ten transport-creating ssh/scp calls in `xxhc` — `Host *` in `~/.ssh/config` sets `ControlMaster auto`, so any of them can become the master, and a master created without the flag would carry everything uncompressed. Has no effect on the ETH fleet, which refuses compression |
| `++scp-command: ~/.xxh/scp-wrapper.sh` | Use the tar-pipe wrapper instead of plain scp | The ETH fleet sets `Compression no` in `/etc/ssh/sshd_config.d/90-eth.conf`, so SSH-level compression is refused and the full payload crosses the wire. The wrapper compresses locally and unpacks remotely. Measured on root6: connect 6.7 s → 2.8 s. Falls back to the real scp on any unmodelled argv, a remote without `tar`, or any pipeline error |
| `-o ServerAliveInterval=15` | Local SSH client probes server every 15 s | Detects dead connections on flaky networks; causes the local client to exit within 45 s rather than hanging indefinitely |
| `-o ServerAliveCountMax=3` | Give up after 3 unanswered probes (45 s) | Works with `ServerAliveInterval` to bound how long a broken session idles before the local side gives up |

### `fish/functions/xxhc.fish`

The connect wrapper. The authoritative source is [`fish/functions/xxhc.fish`](.config/fish/functions/xxhc.fish) — what follows is the behavioral walkthrough (kept here so the design stays documented without duplicating the full source, which only drifts).

- **Connect timer**: the very first statement of the function stamps `$start` (`date +%s.%N`), so everything below — including the ControlMaster dial through the jump host and the history pre-seed — counts toward the connect time reported by the remote greeting.
- **Clock-skew correction** (`_xxhc_clock_skew`): the timer starts on the Mac but stops on the remote, so a remote clock that is off by N seconds shifts the reported figure by N — that is what produced `Connected in 422.3s` for a two-second connect to a host whose clock ran ~7 min fast. The arch probe therefore carries the remote's `date` back, bracketed by local timestamps; the local midpoint dates the remote reading and the difference is the offset, NTP-style. `$start` is rebased by it before being sent as `XXH_CONNECT_START`, so the greeting subtracts two readings of the *same* clock. Two deliberate limits: the residual error is half the probe round trip (a fraction of a second through a jump host, biased slightly low since the remote's shell spawn sits on the outbound leg), and a measured offset **smaller** than that uncertainty is reported as zero — a well-synced host, the common case, keeps exactly the accuracy it had before instead of having round-trip noise injected. An offset of 2 s or more also prints a dim one-line notice naming the host and direction, since a clock that far out breaks more than this banner.
- **ControlMaster pre-setup**: before anything else *that touches the network*, `xxhc` claims the shared master at `~/.ssh/cm/xxh-<alias>` (a file at `~/.ssh/cm/xxh-<alias>.users/<sid>`) and, only if `-O check` finds no master already, creates the tunnel with `ssh -fN`. The check is not an optimisation: with a socket already present, `-fN` attaches as a background *slave* that lingers for the life of the master, leaking one ssh process per concurrent session. This handles ProxyJump (and any SSH config) once upfront. All subsequent SSH/SCP calls — including xxh's bundle upload (~71 MB on disk, ~26 MB compressed on the wire) — reuse this socket. Without this, each operation creates a fresh jump-host connection, which is slow and can fail silently for hosts behind ProxyJump. A non-fatal `ssh -O check` right after warns (yellow) if the pre-setup didn't come up — the next call with `ControlMaster=auto` adopts the master role and `ControlPersist` keeps it alive, so reuse still happens, just one connection setup later.
- **Per-session remote home**: `xxhc` passes `+hh ~/.xxh-<sid>` so each session owns its whole remote tree — binaries, `XDG_*`, atuin DB. Every cleanup and every transfer filename is keyed to the same `<sid>`. See "Concurrent sessions to one host" for why a shared `~/.xxh` broke concurrent sessions
- **Private staging dir**: `xxhc` asks the remote (over the master) for `${XDG_RUNTIME_DIR:-/tmp/.xxh-$(id -u)}`, creating it `0700`, and uses it for all history-transfer files — keeping your command history out of world-readable shared `/tmp`. It's passed to the session as `XXH_STAGE_DIR`; a per-session `XXH_STAGE_ID` (`<fish pid>-<epoch>`) namespaces the pre-seed *and* the export so concurrent sessions to one host don't collide.
- `TERM=xterm-256color` — set via `+e` so the remote fish process sees the correct terminal type *before it starts*, preventing the "unknown terminal type" warning. Ghostty (and other modern terminals) export a `$TERM` value the remote has no terminfo for; fish checks this at startup, before any config file runs, so setting it inside `xxh-config.fish` is too late.
- `RSYNC_RSH` — would make rsync bypass ControlMaster if xxh ever called it. Currently dormant twice over: `++copy-method: scp` means the rsync branch is never taken, and xxh builds rsync with an explicit `-e`, which takes precedence over `RSYNC_RSH` anyway
- `XXH_SSH_ALIAS` — the alias you typed; forwarded to the remote so the prompt shows `(myserver)`
- `XXH_CONNECT_START` — Unix timestamp with sub-second precision (`date +%s.%N`), stamped on the **first line of `xxhc`** so every pre-connect step above is inside the measurement, then **rebased onto the remote's clock** by the skew correction above; the remote greeting subtracts it after fastfetch renders to show the true end-to-end connection time. If the correction itself fails the subtraction can come out negative, and the greeting prints nothing rather than a negative number
- `XXH_TERM_PROGRAM`, `XXH_TERM_PROGRAM_VERSION` — the Mac's `$TERM_PROGRAM`/`$TERM_PROGRAM_VERSION` (e.g. `ghostty 1.4.0`), sent only when set. Over SSH the remote fastfetch finds `sshd` as the parent process and reports the tty and the sshd version as the terminal (`/dev/pts/4 8.9p1 Ubuntu-3ubuntu0.18`); environment variables can't override that
- `+q` — xxh's quiet mode: drops its progress lines (`Install xxh-shell-fish to …`, `First time upload using scp …`, `First run …`), which are misleading with a fresh home per session and the tar-pipe wrapper. xxh's errors still print, and so does the wrapper's `transfer:` line
- **Pre-seed**: before xxh runs, if `~/.xxh/history/<alias>.db` exists and has a history table, a clean copy (via `VACUUM INTO`, with the destination `rm -f`'d first since `VACUUM INTO` errors on an existing file) is SCP'd into the remote staging dir for atuin to load at startup
- **WAL handling**: atuin uses SQLite WAL mode so recent writes are in `-wal`. The remote checkpoints (`TRUNCATE`) when it has `sqlite3`, and copies any `-wal`/`-shm` sidecars regardless; the Mac (which always has `sqlite3`) fetches them and checkpoints again before reading — so nothing is lost on hosts without `sqlite3`
- **Merge**: into local atuin with `INSERT OR IGNORE` over an **explicit column list** (`id,timestamp,duration,exit,command,cwd,session,hostname,deleted_at`) so a schema column-order change between atuin versions can't misalign data; sqlite errors on the merge are deliberately *not* hidden so a failed merge is visible. Both merges wait up to 5 s for the lock (`sqlite3 -cmd '.timeout 5000'`), so two sessions disconnecting at once wait for each other instead of failing. Not `PRAGMA busy_timeout`: that prints its value as a result row, which showed up as a `timeout │ 5000` box on every exit. If the export can't be retrieved at all, `xxhc` prints a yellow warning — that path used to fall through silently, which is how a clobbered concurrent session lost its history without saying so
- **Host DB**: per-host history is accumulated in `~/.xxh/history/<alias>.db` and grows across sessions
- **Cleanup check**: after everything, SSHs back and has the remote echo `PRESENT`/`ABSENT` for `~/.xxh-<sid>`, so a *failed* verification SSH can't be misread as "verified clean" — it reports green (gone), red (still there, with the manual fix), or yellow (couldn't verify)
- **ControlMaster teardown**: at the very end, `xxhc` drops its claim and runs `ssh -O stop` **only if no other session still holds one**. Stopping unconditionally used to close the socket a live concurrent session was still using
- **Local greeting on return**: after teardown, `fish_greeting` (local fastfetch) is printed so it's unmistakable you're back on the Mac — the remote session shows the remote's banner, this shows the local one

### `xxh/xxh-config.fish`

The fish session init that runs on the remote. In order:

1. **TERM override** — sets `TERM=xterm-256color` as a fallback for direct `xxh` use. When connecting via `xxhc`, `TERM` is already set correctly via `+e` before fish starts (see `xxhc.fish`), so this line is a no-op in normal usage.
2. **Home bookkeeping** — writes this session's fish PID to `$XXH_HOME/.owner-pid`, then sweeps the other `~/.xxh*` homes whose owner process is gone (`kill -0`), plus any home with no owner recorded that is more than a day old. See "Concurrent sessions to one host".
3. **ssh-agent attach** — finds an `ssh-agent` socket already running for the user under `/tmp/ssh-*/agent.*` and attaches to it (`SSH_AUTH_SOCK`); loads the keys if the agent is empty; starts a fresh agent only if none exists. xxh's portable fish never sources `/etc/profile.d`, so without this it would miss the host's system ssh-key-handler (`/etc/profile.d/03-ssh-key-handler.sh` on ETH s4d hosts) — and every onward hop (e.g. `ssh opennebula`) and key-dependent command would re-prompt for the key passphrase. This replicates that handler's find/attach logic so `xxhc` sessions reuse the same already-unlocked key as a normal `ssh` login. (`ssh-add -l` exit codes: 0 = has keys, 1 = reachable but empty, 2 = stale socket.)
4. **PATH** — adds the uploaded `bin/` dir so starship, fastfetch, atuin, and bat are all in PATH
5. **Starship** — sets `STARSHIP_CONFIG` and initialises the prompt
6. **Greeting** — defines `fish_greeting` to run the root banner (`_xxhc_root_banner`, alias contains `root`), then fastfetch (through `_xxhc_fastfetch`: when `XXH_TERM_PROGRAM*` came in, it writes `$XDG_CONFIG_HOME/fastfetch/xxhc.jsonc` — fastfetch's default modules, only the terminal line's text replaced — and runs `fastfetch -c` on it, so the Terminal line names the Mac's terminal; values outside `[A-Za-z0-9._ -]` fall back to plain fastfetch), then the version badge, then the connect-time line (from `XXH_CONNECT_START`, already expressed on this host's clock by `xxhc`, so the subtraction compares like with like). The timer is read *last*, so fastfetch's own render cost is inside the reported figure rather than outside it. `clear-greet` and the post-`ssh`-hop re-greet reuse the same pieces minus the timer, which is only meaningful at connect time.
7. **Atuin** — if a preseed file exists in the private staging dir (`_xxhc_stage_dir`, i.e. `$XXH_STAGE_DIR`/`$XDG_RUNTIME_DIR`, not shared `/tmp`), copies it into `$XDG_DATA_HOME/atuin/history.db` before atuin starts so previous session history is available immediately. Then writes a minimal config (`auto_sync = false`, which keeps the direct-SQL merge safe — see "Remote atuin history sync") and initialises atuin.
8. **`fish_exit` handlers** — two handlers registered in definition order:
   - `_xxhc_export_history`: checkpoints the atuin DB's WAL into the main file (`PRAGMA wal_checkpoint(TRUNCATE)`, when the host has `sqlite3`) and copies it — plus any `-wal`/`-shm` sidecars as a fallback — into the private staging dir (`chmod 600`), under a per-session filename (`$XXH_STAGE_ID`) so `xxhc` can retrieve it after the session ends without concurrent sessions colliding; also removes `fish/generated_completions` to prevent NFS stub files from interfering with `_xxhc_cleanup_home`
   - `_xxhc_cleanup_home`: removes `$XXH_HOME` — this session's home, and only that — immediately so other users on the shared host cannot see it even if the local machine is completely gone (VPN drop, terminal crash, etc.). Safe to delete while running: open file descriptors hold the inodes alive until fish actually exits, so no binary is interrupted mid-execution.

The atuin config written on each connect:
```toml
auto_sync = false
search_mode = "fuzzy"
```
`auto_sync = false` prevents atuin from contacting any external server — important on shared hosts where network behaviour is unpredictable.

**NFS cleanup note:** On NFS-mounted home directories (common in university/enterprise environments), fish generates shell completions asynchronously. When those files are open, deleting them creates invisible `.nfsXXXX` stub files that leave the directory non-empty, which would cause the `rm -rf` of the session home to fail. The `_xxhc_export_history` handler pre-emptively removes `$XDG_DATA_HOME/fish/` while fish is still running (so the stubs are created and immediately owned by the same process) before `_xxhc_cleanup_home` removes `$XXH_HOME`.

---

## Performance

A cold connect is dominated by the upload. One-off measurement on root6 over office ethernet (~17 MB/s link), ControlMaster socket removed beforehand: **~6.7 s with plain scp, ~2.8 s through the wrapper**. Current, comparable numbers: [benchmarks.md](benchmarks.md) (see "Benchmark"). For historical reference, before any of this work the same payload took ~6 s on a fast campus link and ~15 s on slower ones.

Breakdown (x86_64): fish 14.7 + atuin 35.1 + starship 11.9 + fastfetch 3.2 + bat 6.6 = ~71.5 MB on disk, going over the wire as ~26 MB via the wrapper, on every connect. The aarch64 store is smaller — ~62 MB on disk, ~24 MB on the wire. The session itself starts in under a second once files are in place. Every connect is a cold upload (the remote is wiped on disconnect).

**Why fish 4.x sped this up beyond the size drop:** the old `xxh/fish-portable` was a *directory tree of hundreds of small files* (`share/fish/completions/*`, `functions/*`, …). SCP transfers those one at a time, and the per-file round-trips dominated the upload. The official fish 4.x build is a **single self-contained binary**, so fish now uploads as one ~15 MB transfer instead of hundreds of tiny ones — fewer bytes *and* far fewer round-trips.

### Benchmark

`xxhc-bench` connects N times per host with `xxhc <host> +hc fish_greeting` (a full real connect without an interactive session) and appends one row per host to [benchmarks.md](benchmarks.md).

```
xxhc-bench [-n N] [--net LABEL] [host…]
xxhc-bench --net office                 # 5 runs each to root6 and itet-ifa-comp01
xxhc-bench -n 3 --net vpn root6
```

| Column | Meaning |
|---|---|
| Version | `SETUP_VERSION` at the time of the run |
| Route | `jump` (`ssh -G` has a `proxyjump`) or `direct` |
| Net | `--net` label (default `-`) |
| Runs | successful / total; a run without a `Connected in` line failed |
| Connect avg/min/max | the greeting's `Connected in`, successful runs only |
| Total avg | wall time of the whole `xxhc` call (connect + teardown), successful runs only |

Run it before and after a change that may affect latency, on the same network.

### Which transfer path a connect used

Every connect prints one line naming the path it took, so a silent downgrade is
visible rather than something you discover from the clock:

```
  transfer: tar-pipe + zstd  (fastest)
  transfer: tar-pipe + gzip  (remote has no zstd)
  transfer: scp + SSH compression  (wrapper fell back)
  transfer: scp, UNCOMPRESSED  (wrapper fell back; server refuses compression)
```

Best first. The first two are `scp-wrapper.sh` doing the work. The last two mean
the wrapper handed off to real `scp` — an argv shape it does not model, a remote
without `tar`, or a pipeline error — and are worth investigating: the bottom one
is the pre-v1.2.0 behaviour and ships the full ~71 MB. The wrapper distinguishes
the last two by probing what the transport actually negotiated, forcing its own
connection to do it, since a ControlMaster slave performs no key exchange and so
reports no compression at all.

**Why there are two compression mechanisms.** SSH-level `Compression=yes` handles
hosts that allow it. The ETH fleet refuses it via a managed sshd drop-in
(`/etc/ssh/sshd_config.d/90-eth.conf`), so `scp-wrapper.sh` compresses the payload
itself instead. Both are needed: the wrapper covers only xxh's bundle upload, while
`Compression=yes` still applies to the atuin history transfers in `xxhc`.

Measured on root6 over office ethernet (~17 MB/s link). Full `xxhc` connect, with
the ControlMaster socket removed beforehand so tunnel setup is included:

| | connect |
|---|---|
| plain scp | ~6.7 s |
| tar-pipe wrapper | ~2.8 s |

Transfer alone, piped to `/dev/null` so remote disk is excluded: 4.14 s raw,
2.06 s via gzip, 1.58 s via zstd. Remote disk writes at 633 MB/s, so it is not a
factor — the wire is.

---

## Setup on a new machine

**Automated (recommended):**
```sh
git clone <repo> ~/development/private/Laptop-MacOs
cd ~/development/private/Laptop-MacOs/terminal
./install.sh
```

The script handles everything: Homebrew, local tools, xxh, all symlinks, downloading Linux static binaries, and staging them in the xxh build dir. Safe to re-run — already-done steps are skipped.

---

**Manual steps** (if you prefer to understand and run each step yourself):

### 1. Clone

```sh
git clone <repo> ~/development/private/Laptop-MacOs
```

### 2. Install local tools

```sh
brew install fish starship fastfetch atuin bat pipx zstd
pipx ensurepath
# open a new shell or: export PATH="$HOME/.local/bin:$PATH"
```

### 3. Install xxh and the fish plugin

```sh
pipx install xxh-xxh
```

The plugin is pinned: `install.sh` clones `xxh/xxh-shell-fish` at `XXH_SHELL_FISH_COMMIT` into `~/.xxh/.xxh/shells/xxh-shell-fish/` and each `~/.xxh-homes/<arch>`, then copies `entrypoint.sh` and `xxh-config.fish` into `build/`. Not `xxh +I`: it can only clone a branch head, and its `build.sh` downloads an unverified fish-portable 3.4.1 we never use. A home at another commit is reinstalled. This must happen before the build-dir symlinks in step 5.

### 4. Create symlinks for local config

```sh
BASE=~/development/private/Laptop-MacOs/terminal

mkdir -p ~/.config/xxh ~/.config/fish/functions ~/.xxh

ln -sf $BASE/.config/xxh/config.xxhc                    ~/.config/xxh/config.xxhc
ln -sf $BASE/.config/starship.toml                       ~/.config/starship.toml
ln -sf $BASE/.config/fish/config.fish                    ~/.config/fish/config.fish
ln -sf $BASE/.config/fish/functions/fish_greeting.fish   ~/.config/fish/functions/fish_greeting.fish
ln -sf $BASE/.config/fish/functions/xxhc.fish            ~/.config/fish/functions/xxhc.fish
ln -sf $BASE/.xxh/ssh-wrapper.sh                         ~/.xxh/ssh-wrapper.sh
chmod +x ~/.xxh/ssh-wrapper.sh
ln -sf $BASE/.xxh/scp-wrapper.sh                         ~/.xxh/scp-wrapper.sh
chmod +x ~/.xxh/scp-wrapper.sh
```

### 5. Create symlinks into the xxh build dir

These two symlinks mean changes to `starship.toml` and `xxh-config.fish` in the repo are picked up automatically on the next connect — no manual copy needed.

```sh
ln -sf $BASE/.xxh/xxh-config.fish  ~/.xxh/.xxh/shells/xxh-shell-fish/build/xxh-config.fish
ln -sf $BASE/.config/starship.toml ~/.xxh/.xxh/shells/xxh-shell-fish/build/starship.toml
```

### 6. Download Linux static binaries (per architecture)

`install.sh` runs `remote-binaries.sh`, which downloads fish, starship, atuin, bat and fastfetch for `x86_64` and `aarch64` into `~/.xxh/arch/<arch>/`. Not in git (too large).

| File | Role |
|---|---|
| `remote-binaries.conf` | pin file: one row per tool and arch: `tool repo tag arch asset binary sha256` |
| `remote-binaries.sh` | downloads `releases/download/<tag>/<asset>`, checks `shasum -a 256`, extracts `binary`; mismatch → download deleted, exit 1, old binary kept |
| `~/.xxh/arch/<arch>/VERSIONS` | installed version per tool, one `tool version` per line (tag without `v`, e.g. `starship 1.27.0`) |

| Run | Fetches |
|---|---|
| `./install.sh` | tools whose `VERSIONS` entry differs from the pin, or is missing |
| `./install.sh --refresh-remote` | every tool again |

Update a pin (new release): take the sha256 from the API, cross-check with the upstream `.sha256` file where one exists (starship, atuin):

```
curl -fsSL https://api.github.com/repos/<repo>/releases/tags/<tag> | jq -r '.assets[] | "\(.name) \(.digest)"'
```

Layout per arch:

```
~/.xxh/arch/<arch>/fish-portable/bin/fish        # fish-shell, single binary
~/.xxh/arch/<arch>/fish-portable/bin/fish.sh     # TERMINFO wrapper the entrypoint launches
~/.xxh/arch/<arch>/bin/{starship,atuin,bat,fastfetch}
~/.xxh/arch/<arch>/VERSIONS                      # tool version, one per line
```

### 7. Stage a default arch in the xxh build dir

`xxhc` uses the per-arch homes from step 8, but staging one arch into the default `~/.xxh` build dir keeps a bare `xxh <host>` (without `xxhc`) working:

```sh
build=~/.xxh/.xxh/shells/xxh-shell-fish/build
rm -rf "$build/fish-portable" "$build/bin"
cp -R ~/.xxh/arch/x86_64/fish-portable "$build/fish-portable"
cp -R ~/.xxh/arch/x86_64/bin "$build/bin"
```

### 8. Build a dedicated xxh home per arch

`xxhc` points `+lh` at `~/.xxh-homes/<arch>` so each architecture has its own pre-staged build dir — no shared upload dir to race on, and no per-connect copy. `install.sh` does this for both arches; by hand it's, per arch:

```sh
home=~/.xxh-homes/<arch>
build="$home/.xxh/shells/xxh-shell-fish/build"
install_shell_fish "$home"                                # one-time: pinned plugin clone (install.sh)
ln -sf $BASE/.xxh/xxh-config.fish  "$build/xxh-config.fish"
ln -sf $BASE/.config/starship.toml "$build/starship.toml"
rm -rf "$build/fish-portable" "$build/bin"
cp -R ~/.xxh/arch/<arch>/fish-portable "$build/fish-portable"
cp -R ~/.xxh/arch/<arch>/bin           "$build/bin"
```

---

## Versioning

`terminal/SETUP_VERSION` holds the terminal-setup version (semver). It's shown in the fish greeting **both** locally on the Mac (under fastfetch) and on every `xxhc` connect (forwarded to the remote greeting via `XXH_SETUP_VERSION`) — so you can tell at a glance which version is live. The local greeting reads `SETUP_VERSION` live, so a bump shows up in any new shell without reloading anything. (The file/var are named `SETUP_VERSION`, not `VERSION` — a bare `version` variable is reserved in fish.)

**Bump it on every change** under `terminal/`, as its own last commit (patch = fix, minor = feature, major = breaking), see `CLAUDE.md`.

## Updating

**Config files** (`starship.toml`, `xxh-config.fish`, `config.xxhc`, `xxhc.fish`, etc.) — edit the file in this repo. Symlinks make the change live immediately. The remote picks it up on the next connect.

**Binaries** — bump the pin in `remote-binaries.conf` (tag, asset, sha256; see step 6), then re-run `install.sh`: it fetches every tool whose `VERSIONS` entry differs and restages the per-arch homes (`~/.xxh-homes/<arch>`), which is what `xxhc` uploads. `install.sh --refresh-remote` fetches all of them again. Clean home rebuild: `rm -rf ~/.xxh-homes`, then `install.sh`.

**xxh-shell-fish** — set `XXH_SHELL_FISH_COMMIT` in `install.sh` to the new commit, re-run `install.sh`.

---

## Connecting

```sh
xxhc myserver
```

Uploads ~26 MB (compressed), drops into fish. On exit, merges remote history into local atuin.

Pass extra xxh flags after the host name as normal:
```sh
xxhc myserver +vv    # verbose upload
```

---

## Uninstall

**Remote** — just disconnect. `xxhc` deletes the session home `~/.xxh-<sid>` automatically (via the remote fish handler and an explicit SSH cleanup), and the next connect sweeps any home an earlier session left behind. If cleanup fails for any reason: `ssh <host> "rm -rf ~/.xxh ~/.xxh-*"` (the bare `~/.xxh` catches homes left by the pre-1.5 scheme).

**Local:**
```sh
pipx uninstall xxh-xxh
rm -rf ~/.xxh ~/.config/xxh
rm ~/.config/fish/functions/xxhc.fish ~/.config/fish/functions/fish_greeting.fish
# The remaining symlinks (starship.toml, config.fish) point into this repo —
# replace them with plain files if you want to keep those configs independently.
```
