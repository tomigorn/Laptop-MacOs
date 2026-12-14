#!/opt/homebrew/bin/bash
# vpn/fastpi-vpn.sh with stubbed scutil, sleep, afplay and date; no real VPN.
#   vpn/tests/fastpi-vpn.sh
set -uo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/fastpi-vpn.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/fastpi-vpn.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin"
export PATH="$WORK/bin:$PATH" STATES="$WORK/states" LOG="$WORK/log"

# status pops the next line of $STATES (the last one repeats); "none" = service missing
cat > "$WORK/bin/scutil" <<'STUB'
#!/bin/sh
echo "scutil $*" >> "$LOG"
case "$2" in
  status)
    s="$(head -n 1 "$STATES")"
    [ "$(wc -l < "$STATES")" -gt 1 ] && { tail -n +2 "$STATES" > "$STATES.tmp"; mv "$STATES.tmp" "$STATES"; }
    [ "$s" = none ] && { echo "No service"; exit 1; }
    echo "$s"; echo "Extended Status <dictionary> {"; echo "}" ;;
  start|stop) [ "$3" = fastpi ] || exit 1 ;;
esac
STUB
cat > "$WORK/bin/sleep" <<'STUB'
#!/bin/sh
echo "sleep $*" >> "$LOG"
STUB
cat > "$WORK/bin/afplay" <<'STUB'
#!/bin/sh
echo "afplay $*" >> "$LOG"
STUB
cat > "$WORK/bin/date" <<'STUB'
#!/bin/sh
case "$1" in +%H:%M:%S) echo "09:16:42" ;; +%H:%M) echo "09:16" ;; *) echo "bad format $1" ;; esac
STUB
chmod +x "$WORK/bin/"*

fails=0
check() {  # check <name> <condition...>
  local name="$1"; shift
  if "$@"; then echo "PASS  $name"; else echo "FAIL  $name"; fails=$((fails + 1)); fi
}
contains() { [[ "$1" == *"$2"* ]]; }
eq() { [ "$1" = "$2" ]; }
run() {  # run <states...> -- <args...>
  : > "$LOG"; : > "$STATES"
  while [ "$1" != -- ]; do echo "$1" >> "$STATES"; shift; done; shift
  out="$(/bin/zsh "$SCRIPT" "$@" 2>&1)"; rc=$?
  log="$(cat "$LOG")"
}

# 1. toggle from off: start, wait out Connecting, report ON
run Disconnected Connecting Connecting Connected --
check "off: starts" contains "$log" "scutil --nc start fastpi"
check "off: no stop" eval '! contains "$log" "--nc stop"'
check "off: Connecting not reported" eq "$out" "ON · 09:16:42"
check "off: exit 0" test "$rc" -eq 0
check "off: beeps" contains "$log" "afplay /System/Library/Sounds/Tink.aiff"

# 2. toggle from on: stop, wait out Disconnecting, report OFF
run Connected Disconnecting Disconnected --
check "on: stops" contains "$log" "scutil --nc stop fastpi"
check "on: no start" eval '! contains "$log" "--nc start"'
check "on: OFF" eq "$out" "OFF · 09:16:42"
check "on: exit 0" test "$rc" -eq 0

# 3. toggle explicitly named
run Connected Disconnected -- toggle
check "toggle arg: OFF" eq "$out" "OFF · 09:16:42"

# 4. connect fails: falls back to Disconnected, reported as OFF, not ON
run Disconnected Connecting Disconnected --
check "failed connect: OFF" eq "$out" "OFF · 09:16:42"

# 5. never settles: FAILED after the wait, exit 1
FASTPI_VPN_WAIT=2 run Disconnected Connecting --
check "stuck: FAILED" eq "$out" "FAILED: still Connecting · 09:16:42"
check "stuck: exit 1" test "$rc" -eq 1
check "stuck: polls bounded (2 s / 0.5 s)" eq "$(grep -c '^sleep' <<< "$log")" 4

# 6. mid-transition when toggled: Connecting counts as not connected, so it stops nothing and starts
run Disconnecting Disconnected Connecting Connected --
check "toggle while Disconnecting: waits, then starts" contains "$log" "scutil --nc start fastpi"
check "toggle while Disconnecting: ON" eq "$out" "ON · 09:16:42"

# 7. status: reads only, no start/stop, no beep
run Connected -- status
check "status on: ON" eq "$out" "ON · 09:16:42"
check "status: no start/stop" eval '! contains "$log" "--nc start" && ! contains "$log" "--nc stop"'
check "status: no beep" eval '! contains "$log" afplay'
run Disconnected -- status
check "status off: OFF" eq "$out" "OFF · 09:16:42"
run Connecting Connected -- status
check "status Connecting: waits for Connected" eq "$out" "ON · 09:16:42"

# 8. missing service
run none --
check "missing: message" eq "$out" "FAILED: no VPN service fastpi · 09:16:42"
check "missing: exit 1" test "$rc" -eq 1
check "missing: no start" eval '! contains "$log" "--nc start"'

# 9. --version, --help, unknown argument
run Disconnected -- --version
check "--version" eq "$out" "fastpi-vpn $(cat "$(dirname "$SCRIPT")/VERSION")"
check "--version: no scutil" eq "$log" ""
run Disconnected -- --help
check "--help: usage" contains "$out" "Usage: fastpi-vpn.sh [toggle|status]"
check "--help: exit 0" test "$rc" -eq 0
run Disconnected -- bogus
check "unknown arg: exit 2" test "$rc" -eq 2
check "unknown arg: usage" contains "$out" "Usage:"

# 10. --version through a symlink, as the Shortcut runs it from ~/bin
ln -s "$SCRIPT" "$WORK/linked.sh"
check "--version via symlink" eq "$(/bin/zsh "$WORK/linked.sh" --version)" "fastpi-vpn $(cat "$(dirname "$SCRIPT")/VERSION")"

echo
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
