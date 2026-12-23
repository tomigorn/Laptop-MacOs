#!/opt/homebrew/bin/bash
# after-update/after-update.sh with a test manifest, stubbed tools and a temp HOME; nothing on the Mac is read or changed.
#   after-update/tests/after-update.sh
set -uo pipefail

DIR="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$DIR/after-update.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/after-update.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin" "$WORK/home" "$WORK/repo/tool" "$WORK/Applications/Running.app" "$WORK/Applications/Idle.app"
echo "1.2.3" > "$WORK/repo/tool/VERSION"
echo "x" > "$WORK/repo/tool/target"
ln -s "$WORK/repo/tool/target" "$WORK/home/good-link"
ln -s "$WORK/elsewhere" "$WORK/home/wrong-link"

export PATH="$WORK/bin:$PATH" HOME="$WORK/home" AU_REPO="$WORK/repo" AU_APP_DIRS="$WORK/Applications" \
  AU_BASELINE="$WORK/baseline.conf" AU_KEYS="$WORK/keys.conf" AU_TEST_ALL="$WORK/bin/test-all" \
  DEFAULTS_DIR="$WORK/defaults" NO_COLOR=1
mkdir -p "$DEFAULTS_DIR"

cat > "$WORK/bin/pgrep" <<'STUB'
#!/bin/sh
case "$*" in *Running.app*|*"Helper Proc"*) echo 123; exit 0 ;; *) exit 1 ;; esac
STUB
cat > "$WORK/bin/launchctl" <<'STUB'
#!/bin/sh
[ "$1" = print ] || { echo "only print allowed" >&2; exit 99; }
case "$2" in system/loaded|gui/*/loaded) echo "state = running"; exit 0 ;; *) echo "Could not find service" >&2; exit 113 ;; esac
STUB
# defaults read <domain> [key]: file $DEFAULTS_DIR/<domain> holds the whole-domain output, <domain>.<key> one value
cat > "$WORK/bin/defaults" <<'STUB'
#!/bin/sh
[ "$1" = read ] || { echo "only read allowed" >&2; exit 99; }
if [ -n "${3:-}" ]; then f="$DEFAULTS_DIR/$2.$3"; else f="$DEFAULTS_DIR/$2"; fi
[ -f "$f" ] || { echo "does not exist" >&2; exit 1; }
cat "$f"
STUB
cat > "$WORK/bin/test-all" <<'STUB'
#!/bin/sh
if [ -n "${TEST_ALL_FAIL:-}" ]; then
  printf 'ok    a\nFAIL  x/tests/one.sh\n\npassed: 4  failed: 1\nfailed: x/tests/one.sh\n'; exit 1
fi
printf 'ok    a\n\npassed: 5  failed: 0  (shellcheck skipped for zsh scripts: 0)\n'
STUB
chmod +x "$WORK/bin/"*

fails=0
check() {  # check <name> <condition...>
  local name="$1"; shift
  if "$@"; then echo "PASS  $name"; else echo "FAIL  $name"; fails=$((fails + 1)); fi
}
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
eq() { [ "$1" = "$2" ]; }
run() {  # run <args...>; manifest from $WORK/checks.conf
  out="$(AU_CHECKS="$WORK/checks.conf" "$SCRIPT" "$@" 2>&1)"; rc=$?
}

# 1. kinds: link, run, match, version, file, app, launchd, skip, manual
cat > "$WORK/checks.conf" <<'CONF'
# comment lines and blanks are ignored

alpha | link    | ~/good-link | tool/target
alpha | link    | ~/wrong-link | tool/target
alpha | link    | ~/missing-link | tool/target
alpha | run     | true runs | echo hello world
alpha | run     | false fails | echo boom; exit 3
alpha | match   | greeting version | ^v[0-9] | echo v9 ready
alpha | match   | greeting other | ^v[0-9] | echo nope
alpha | version | tool ok | tool/VERSION | echo tool 1.2.3
alpha | version | tool old | tool/VERSION | echo tool 1.2.0
beta  | file    | file there | ~/good-link
beta  | file    | file gone | ~/nothing
beta  | app     | Running | autostart
beta  | app     | Idle | autostart
beta  | app     | Idle
beta  | app     | Missing
beta  | app     | Idle | Helper Proc
beta  | launchd | system/loaded
beta  | launchd | gui/@uid/loaded
beta  | launchd | system/absent
beta  | skip    | beefy wake | needs home LAN
by-hand | manual | Battery charge limit 80%
CONF
run
check "sections get a header" contains "$out" "== alpha"
check "second section header" contains "$out" "== beta"
check "link ok" contains "$out" "✓ ~/good-link"
check "link wrong target" contains "$out" "✗ ~/wrong-link"
check "link wrong names the target" contains "$out" "$WORK/elsewhere"
check "link missing" contains "$out" "✗ ~/missing-link"
check "run ok shows first output line" contains "$out" "✓ true runs  hello world"
check "run failure shows rc and output" contains "$out" "✗ false fails  exit 3: boom"
check "match ok" contains "$out" "✓ greeting version  v9 ready"
check "match miss" contains "$out" "✗ greeting other"
check "version ok" contains "$out" "✓ tool ok  1.2.3"
check "version mismatch says both" contains "$out" "✗ tool old  repo 1.2.3, got: tool 1.2.0"
check "file ok" contains "$out" "✓ file there"
check "file gone" contains "$out" "✗ file gone"
check "app running" contains "$out" "✓ Running  installed, running"
check "app autostart not running" contains "$out" "✗ Idle  installed, not running"
check "app without autostart" contains "$out" "✓ Idle  installed"
check "app missing" contains "$out" "✗ Missing  not installed"
check "app with process pattern" contains "$out" "✓ Idle  installed, running"
check "launchd loaded" contains "$out" "✓ system/loaded"
check "launchd uid filled in" contains "$out" "✓ gui/$(id -u)/loaded"
check "launchd absent" contains "$out" "✗ system/absent"
check "skip" contains "$out" "➖ beefy wake  needs home LAN"
check "manual listed as checkbox" contains "$out" "[ ] Battery charge limit 80%"
check "summary" contains "$out" "ok 10  broken 9  skipped 1"
check "exit 1 on broken" eq "$rc" 1
check "hint names snapshot" contains "$out" "after-update --snapshot"

# 2. --only and exit 0
run --only beta
check "--only drops other sections" lacks "$out" "== alpha"
check "--only keeps beta" contains "$out" "== beta"
cat > "$WORK/checks.conf" <<'CONF'
one | run | fine | true
one | skip | later | needs VPN
CONF
run
check "all fine: exit 0" eq "$rc" 0
check "all fine: summary" contains "$out" "ok 1  broken 0  skipped 1"

# 3. offline tests
cat > "$WORK/checks.conf" <<'CONF'
tests | custom | test_all
CONF
run
check "test-all pass" contains "$out" "✓ offline tests  passed 5, failed 0"
TEST_ALL_FAIL=1 run
check "test-all fail" contains "$out" "✗ offline tests  passed 4, failed 1"
check "test-all fail lists names" contains "$out" "x/tests/one.sh"

# 4. settings baseline
cat > "$WORK/checks.conf" <<'CONF'
settings | custom | settings
CONF
cat > "$WORK/keys.conf" <<'CONF'
# name | probe
finder.tabs   | defaults com.apple.finder FinderSpawnTab
dark          | defaults -g AppleInterfaceStyle
dock.autohide | defaults com.apple.dock autohide
dock.apps     | dock-apps
menubar       | menubar
CONF
echo 1 > "$DEFAULTS_DIR/com.apple.finder.FinderSpawnTab"
echo Dark > "$DEFAULTS_DIR/-g.AppleInterfaceStyle"
cat > "$DEFAULTS_DIR/com.apple.dock.persistent-apps" <<'CONF'
(
        {
        "tile-data" =         {
            "file-label" = Ghostty;
        };
        "tile-type" = "file-tile";
    },
        {
        "tile-data" =         {
            "file-label" = "";
        };
        "tile-type" = "spacer-tile";
    },
        {
        "tile-data" =         {
            "file-label" = "Brave Browser";
        };
        "tile-type" = "file-tile";
    }
)
CONF
cat > "$DEFAULTS_DIR/com.apple.controlcenter" <<'CONF'
{
    "NSStatusItem Preferred Position Clock" = 120;
    "NSStatusItem VisibleCC WiFi" = 1;
    "NSStatusItem VisibleCC Bluetooth" = 0;
    "NSStatusItem VisibleCC Battery" = 1;
}
CONF
run
check "no baseline: skipped with hint" contains "$out" "➖ baseline  missing: after-update --snapshot"

out="$("$SCRIPT" --snapshot 2>&1)"; rc=$?
base="$(cat "$AU_BASELINE" 2>/dev/null)"
check "snapshot exit 0" eq "$rc" 0
check "snapshot scalar" contains "$base" "finder.tabs = 1"
check "snapshot -g domain" contains "$base" "dark = Dark"
check "snapshot unset key" contains "$base" "dock.autohide = <unset>"
check "snapshot dock apps with spacer" contains "$base" "dock.apps = Ghostty, spacer, Brave Browser"
check "snapshot menu bar visible items only" contains "$base" "menubar = Battery, WiFi"
check "snapshot only listed keys" eq "$(grep -cv '^#' "$AU_BASELINE")" 5
check "snapshot hint to review" contains "$out" " diff -- "

run
check "baseline match" contains "$out" "✓ finder.tabs  1"
check "baseline all ok" eq "$rc" 0
echo 0 > "$DEFAULTS_DIR/com.apple.finder.FinderSpawnTab"
echo "lost = x" >> "$AU_BASELINE"
echo "new.key | defaults com.apple.finder NewKey" >> "$AU_KEYS"
run
check "baseline changed: old → new" contains "$out" "✗ finder.tabs  1 → 0"
check "key not in baseline: skipped" contains "$out" "➖ new.key  not in baseline: after-update --snapshot"
check "changed setting: exit 1" eq "$rc" 1

# 5. custom checks with stubbed system tools
cat > "$WORK/bin/networksetup" <<'STUB'
#!/bin/sh
cat "$DEFAULTS_DIR/dns"
STUB
cat > "$WORK/bin/ioreg" <<'STUB'
#!/bin/sh
[ -f "$DEFAULTS_DIR/secure-pid" ] && echo "  \"IOConsoleUsers\" = ({\"kCGSSessionSecureInputPID\"=$(cat "$DEFAULTS_DIR/secure-pid"),\"kCGSSessionUserIDKey\"=502})"
exit 0
STUB
cat > "$WORK/bin/ps" <<'STUB'
#!/bin/sh
echo "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"
STUB
cat > "$WORK/bin/ssh" <<'STUB'
#!/bin/sh
[ "$1" = -G ] || { echo "only -G allowed" >&2; exit 99; }
case "$2" in broken*) echo "bad config" >&2; exit 255 ;; *) echo "hostname $2" ;; esac
STUB
cat > "$WORK/bin/ssh-add" <<'STUB'
#!/bin/sh
case "$AGENT" in
  keys) printf '256 SHA256:aaa key1 (ED25519)\n256 SHA256:bbb key2 (ED25519)\n' ;;
  empty) echo "The agent has no identities."; exit 1 ;;
  *) echo "Could not open a connection to your authentication agent."; exit 2 ;;
esac
STUB
chmod +x "$WORK/bin/"*
export AU_HOMELAB_LOG="$WORK/homelab.log" AU_HOMELAB_STOP="$WORK/stopped" AU_ZONES="$WORK/zones.conf"

custom() {  # custom <name>: run just that custom check
  printf 'c | custom | %s\n' "$1" > "$WORK/checks.conf"; run
}

custom homelab_dns
check "dns: no log yet" contains "$out" "➖ DNS as homelab-dns set it  no decision in"
printf '2026-12-18 09:25:26  change  iface=utun5 gw=none  homelab=reachable tries=1  changed=x\n2026-12-18 09:30:00  installed 1.0.1\n' > "$AU_HOMELAB_LOG"
echo "192.168.1.2" > "$DEFAULTS_DIR/dns"
custom homelab_dns
check "dns: home, set" contains "$out" "✓ DNS as homelab-dns set it  Wi-Fi: 192.168.1.2"
echo "There aren't any DNS Servers set on Wi-Fi." > "$DEFAULTS_DIR/dns"
custom homelab_dns
check "dns: home, not set" contains "$out" "✗ DNS as homelab-dns set it  last decision 192.168.1.2, Wi-Fi has dhcp"
echo '2026-12-18 09:40:00  change  iface=en0 gw=10.0.0.1  homelab=unreachable tries=3  changed=x' >> "$AU_HOMELAB_LOG"
custom homelab_dns
check "dns: away, dhcp" contains "$out" "✓ DNS as homelab-dns set it  Wi-Fi: dhcp"
touch "$AU_HOMELAB_STOP"
custom homelab_dns
check "dns: stopped by hand" contains "$out" "➖ DNS as homelab-dns set it  homelab-dns stopped by hand"
rm -f "$AU_HOMELAB_STOP"

custom secure_input
check "secure input off" contains "$out" "✓ secure input off"
echo 0 > "$DEFAULTS_DIR/secure-pid"
custom secure_input
check "secure input pid 0 = off" contains "$out" "✓ secure input off"
echo 4242 > "$DEFAULTS_DIR/secure-pid"
custom secure_input
check "secure input on names the app" contains "$out" "✗ secure input off  held by Brave Browser"
rm -f "$DEFAULTS_DIR/secure-pid"

custom zones
check "zones: missing file" contains "$out" "✗ zones.conf parses  missing:"
cat > "$AU_ZONES" <<'CONF'
* monitor 37D8832A  MacBook  laptop   # 1470pt
layout MacBook   50 50
layout Wide      65 35   # comment 10
CONF
custom zones
check "zones: valid" contains "$out" "✓ zones.conf parses"
echo "layout Broken 60 30" >> "$AU_ZONES"
custom zones
check "zones: layout not 100" contains "$out" "✗ zones.conf parses  layout Broken sums to 90"
echo "layout Broken 60 40" > "$AU_ZONES"; echo "  monitor ABC MacBook" >> "$AU_ZONES"
custom zones
check "zones: short monitor line" contains "$out" "✗ zones.conf parses  monitor line with 3 fields"

mkdir -p "$HOME/development/work/w1" "$HOME/development/private/p1" "$WORK/hooks"
git init -q "$HOME/development/work/w1"; git init -q "$HOME/development/private/p1"
touch "$WORK/key.pub"
cat > "$HOME/.gitconfig" <<CONF
[core]
	hooksPath = $WORK/hooks
[includeIf "gitdir:~/development/work/"]
	path = ~/.gitconfig-work
CONF
printf '[user]\n\temail = w@example.org\n\tsigningkey = %s\n[commit]\n\tgpgsign = true\n' "$WORK/key.pub" > "$HOME/.gitconfig-work"
export GIT_CONFIG_NOSYSTEM=1
custom git
check "git work ok" contains "$out" "✓ git work  identity and signing set"
check "git private without identity" contains "$out" "✗ git private  no identity in ~/development/private/p1"
check "git hooks path ok, shortened" contains "$out" "✓ git hooks path  $WORK/hooks"
printf '[user]\n\temail = p@example.org\n\tsigningkey = ~/missing.pub\n[commit]\n\tgpgsign = true\n' > "$HOME/.gitconfig-private"
printf '[includeIf "gitdir:~/development/private/"]\n\tpath = ~/.gitconfig-private\n' >> "$HOME/.gitconfig"
custom git
check "git private key missing" contains "$out" "✗ git private  signing key missing: $HOME/missing.pub"
printf '[user]\n\temail = p@example.org\n[commit]\n\tgpgsign = false\n' > "$HOME/.gitconfig-private"
custom git
check "git private unsigned" contains "$out" "✗ git private  commit.gpgsign is 'false'"
rm -rf "$WORK/hooks"
custom git
check "git hooks path missing" contains "$out" "✗ git hooks path"
rm -rf "$HOME/development/private/p1"
custom git
check "git: no repo in folder" contains "$out" "➖ git private  no repo in"

custom ssh_hosts
check "ssh: no config" contains "$out" "✗ ssh config resolves  no hosts found"
mkdir -p "$HOME/.ssh/config.d"
printf 'Include config.d/*\nHost *\n  ServerAliveInterval 30\n' > "$HOME/.ssh/config"
printf 'Host beefy tower\n  HostName x\nhost root6 !nope j*\n' > "$HOME/.ssh/config.d/a.config"
custom ssh_hosts
check "ssh: hosts resolve, wildcards left out" contains "$out" "✓ ssh config resolves  3 hosts"
printf 'Host broken1\n' >> "$HOME/.ssh/config.d/a.config"
custom ssh_hosts
check "ssh: failing host named" contains "$out" "✗ ssh config resolves  1 of 4 fail: broken1"

AGENT=keys custom ssh_agent
check "agent with keys" contains "$out" "✓ ssh agent  2 key(s) loaded"
AGENT=empty custom ssh_agent
check "agent empty" contains "$out" "✓ ssh agent  reachable, no key(s) loaded"
AGENT=none custom ssh_agent
check "agent unreachable" contains "$out" "✗ ssh agent  Could not open a connection"

# 6. flags
cat > "$WORK/checks.conf" <<'CONF'
settings | custom | settings
CONF
out="$("$SCRIPT" --help 2>&1)"; rc=$?
check "--help exit 0" eq "$rc" 0
check "--help names --snapshot" contains "$out" "--snapshot"
out="$("$SCRIPT" -h 2>&1)"; rc=$?
check "-h exit 0" eq "$rc" 0
out="$("$SCRIPT" --bogus 2>&1)"; rc=$?
check "unknown flag exit 2" eq "$rc" 2
check "unknown flag hint" contains "$out" "after-update --help"
out="$(AU_CHECKS="$WORK/checks.conf" "$SCRIPT" --only nosuch 2>&1)"; rc=$?
check "unknown section exit 2" eq "$rc" 2
check "unknown section lists sections" contains "$out" "settings"
out="$(AU_CHECKS="$WORK/checks.conf" "$SCRIPT" --sections 2>&1)"
check "--sections lists one per line" eq "$out" "settings"

# 7. the real manifest and key list parse: every line has a known kind / probe
out="$(env -u AU_KEYS -u AU_CHECKS "$SCRIPT" --lint 2>&1)"; rc=$?
check "real manifest lints" eq "$rc" 0
[ "$rc" -eq 0 ] || echo "$out"

echo
[ "$fails" -eq 0 ] && echo "all passed" || echo "$fails failed"
[ "$fails" -eq 0 ]
