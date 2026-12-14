#!/bin/zsh
# Toggles the WireGuard tunnel "fastpi" and prints its settled state; run by the "fastpi VPN" Shortcut.

SERVICE="fastpi"
WAIT="${FASTPI_VPN_WAIT:-15}"

usage() {
    echo "Usage: fastpi-vpn.sh [toggle|status]"
    echo "  toggle   connect if off, disconnect if on, then print the state (default)"
    echo "  status   print the state only"
    echo "  Prints ON, OFF or FAILED with the time, e.g. ON · 09:16:42."
}

state() { scutil --nc status "$SERVICE" 2>/dev/null | head -n 1; }

report() {  # report <text> <exit code>
    echo "$1 · $(date +%H:%M:%S)"
    exit "$2"
}

settle() {
    local s i
    for (( i = 0; i < WAIT * 2; i++ )); do
        s="$(state)"
        case "$s" in Connected|Disconnected|"No service") echo "$s"; return ;; esac
        sleep 0.5
    done
    state
}

finish() {  # finish <settled state>
    case "$1" in
        Connected) report ON 0 ;;
        Disconnected) report OFF 0 ;;
        "No service"|"") report "FAILED: no VPN service $SERVICE" 1 ;;
        *) report "FAILED: still $1" 1 ;;
    esac
}

case "${1:-toggle}" in
    --version) echo "fastpi-vpn $(cat "${0:A:h}/VERSION" 2>/dev/null || echo '?')"; exit 0 ;;
    -h|--help) usage; exit 0 ;;
    status) finish "$(settle)" ;;
    toggle) ;;
    *) usage >&2; exit 2 ;;
esac

current="$(settle)"
case "$current" in
    Connected) scutil --nc stop "$SERVICE" ;;
    Disconnected) scutil --nc start "$SERVICE" ;;
    *) finish "$current" ;;
esac
result="$(settle)"
afplay /System/Library/Sounds/Tink.aiff
finish "$result"
