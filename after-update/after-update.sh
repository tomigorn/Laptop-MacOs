#!/opt/homebrew/bin/bash
# Read-only check of every tool and setting of this repo, for right after a macOS update. Checks come from checks.conf, settings from settings-keys.conf vs baseline.conf.
set -uo pipefail

SELF="$(readlink -f "$0" 2>/dev/null || echo "$0")"
DIR="$(cd "$(dirname "$SELF")" && pwd)"
REPO="${AU_REPO:-$(cd "$DIR/.." && pwd)}"
CHECKS="${AU_CHECKS:-$DIR/checks.conf}"
KEYS="${AU_KEYS:-$DIR/settings-keys.conf}"
BASELINE="${AU_BASELINE:-$DIR/baseline.conf}"
TEST_ALL="${AU_TEST_ALL:-$REPO/tests/test-all.sh}"
APP_DIRS="${AU_APP_DIRS:-/Applications:$HOME/Applications}"
HOMELAB_LOG="${AU_HOMELAB_LOG:-/var/log/homelab-dns.log}"
HOMELAB_STOP="${AU_HOMELAB_STOP:-/usr/local/var/homelab-dns/stopped}"
HOMELAB_DNS="192.168.1.2"
ZONES="${AU_ZONES:-$HOME/.config/yabai/zones.conf}"

usage() {
  cat <<'EOF'
usage: after-update [--only SECTION[,SECTION…]]
       after-update --snapshot
       after-update --lint
       after-update --sections
       after-update -h|--help

Read-only check of every tool and setting of this repo, for right after a macOS update.
Prints ✓ works, ✗ broken, ➖ skipped (with the reason); exit 1 when anything is broken.

  --only S,…   run only these sections (tab completion lists them)
  --snapshot   save the current settings (settings-keys.conf) as the baseline (baseline.conf)
  --lint       check that checks.conf and settings-keys.conf parse
  --sections   list the sections, one per line
  -h, --help   this help

Files: after-update/checks.conf (what is checked), settings-keys.conf (which settings), baseline.conf (their known-good values).
EOF
}

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; B=$'\e[1m'; D=$'\e[2m'; N=$'\e[0m'
else
  G=; R=; Y=; B=; D=; N=
fi

n_ok=0; n_bad=0; n_skip=0
line() {  # line <mark> <colour> <label> [detail]
  if [ -n "${4:-}" ]; then printf '  %s%s%s %s  %s%s%s\n' "$2" "$1" "$N" "$3" "$D" "$4" "$N"
  else printf '  %s%s%s %s\n' "$2" "$1" "$N" "$3"; fi
}
ok()   { n_ok=$((n_ok + 1));     line ✓ "$G" "$@"; }
bad()  { n_bad=$((n_bad + 1));   line ✗ "$R" "$@"; }
skip() { n_skip=$((n_skip + 1)); line ➖ "$Y" "$@"; }

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }
tilde() { case "$1" in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }
expand_home() { case "$1" in "~") printf '%s' "$HOME" ;; "~/"*) printf '%s' "$HOME/${1#\~/}" ;; *) printf '%s' "$1" ;; esac; }
strip_ansi() { sed -E $'s/\e\\[[0-9;]*[A-Za-z]//g'; }
first_line() { strip_ansi | sed -n '/[^[:space:]]/{s/^[[:space:]]*//;s/[[:space:]]*$//;p;q;}'; }
shell_run() { bash -c "set -o pipefail; $1" 2>&1; }

# ── kinds ────────────────────────────────────────────────────────────────────
k_link() {  # link <path> <repo-relative target>
  local path want got; path="$(expand_home "$1")"; want="$REPO/$2"
  if [ ! -L "$path" ]; then
    if [ -e "$path" ]; then bad "$1" "not a link"; else bad "$1" "missing"; fi
    return
  fi
  got="$(readlink "$path")"
  [ "$got" = "$want" ] && ok "$1" || bad "$1" "points to $got, not $want"
}
k_run() {  # run <label> <command>
  local out rc; out="$(shell_run "$2")"; rc=$?
  if [ "$rc" -eq 0 ]; then ok "$1" "$(printf '%s\n' "$out" | first_line)"
  else bad "$1" "exit $rc: $(printf '%s\n' "$out" | first_line)"; fi
}
k_match() {  # match <label> <regex> <command>
  local out hit; out="$(shell_run "$3" | strip_ansi)"
  hit="$(printf '%s\n' "$out" | grep -E -m 1 -- "$2")"
  if [ -n "$hit" ]; then ok "$1" "$(trim "$hit")"
  else bad "$1" "no line matches /$2/: $(printf '%s\n' "$out" | first_line)"; fi
}
k_version() {  # version <label> <repo-relative VERSION file> <command>
  local want out; want="$(tr -d '[:space:]' < "$REPO/$2" 2>/dev/null)"
  [ -n "$want" ] || { bad "$1" "no $2 in the repo"; return; }
  out="$(shell_run "$3" | strip_ansi)"
  if grep -qF -- "$want" <<< "$out"; then ok "$1" "$want"
  else bad "$1" "repo $want, got: $(printf '%s\n' "$out" | first_line)"; fi
}
k_file() {  # file <label> <path>
  [ -e "$(expand_home "$2")" ] && ok "$1" || bad "$1" "missing: $2"
}
k_app() {  # app <App name> [autostart | <process pattern>]
  local d found=""; local IFS=:
  for d in $APP_DIRS; do [ -d "$d/$1.app" ] && { found="$d/$1.app"; break; }; done
  unset IFS
  [ -n "$found" ] || { bad "$1" "not installed"; return; }
  local pattern="${2:-}"; [ "$pattern" = autostart ] && pattern="/$1.app/"
  if [ -z "$pattern" ]; then ok "$1" "installed"
  elif pgrep -f "$pattern" >/dev/null 2>&1; then ok "$1" "installed, running"
  else bad "$1" "installed, not running"; fi
}
k_launchd() {  # launchd <domain/label>, @uid = your user id
  local target out state; target="${1//@uid/$(id -u)}"
  if out="$(launchctl print "$target" 2>/dev/null)"; then
    state="$(sed -n 's/^[[:space:]]*state = //p' <<< "$out" | head -n 1)"
    ok "$target" "loaded${state:+, $state}"
  else bad "$target" "not loaded"; fi
}
k_skip() { skip "$1" "$2"; }      # skip <label> <reason>
k_manual() { printf '  [ ] %s\n' "$1"; }   # manual <text>
k_custom() { "c_$1"; }            # custom <function>

KINDS="link:2 run:2 match:3 version:3 file:2 app:1 launchd:1 skip:2 manual:1 custom:1"
min_fields() { local k; for k in $KINDS; do [ "${k%%:*}" = "$1" ] && { echo "${k#*:}"; return; }; done; echo -1; }

# ── custom checks ────────────────────────────────────────────────────────────
c_test_all() {
  local out rc summary
  [ -t 1 ] && printf '  %s… tests/test-all.sh, about 7 min (skip it: --only with the other sections)%s\r' "$D" "$N"
  out="$("$TEST_ALL" 2>&1)"; rc=$?
  [ -t 1 ] && printf '\e[2K'
  summary="$(sed -n -E 's/^passed: ([0-9]+)  failed: ([0-9]+).*/passed \1, failed \2/p' <<< "$out" | tail -n 1)"
  if [ "$rc" -eq 0 ]; then ok "offline tests" "${summary:-passed}"
  else
    bad "offline tests" "${summary:-exit $rc}"
    sed -n 's/^failed: //p' <<< "$out" | grep -v '^[0-9]' | sed 's/^/      /'
  fi
}

probe() {  # probe <probe words…>: one-line value of a setting
  local v
  case "$1" in
    defaults) v="$(defaults read "$2" "$3" 2>/dev/null)" || v="<unset>" ;;
    dock-apps|dock-others)
      local key=persistent-apps; [ "$1" = dock-others ] && key=persistent-others
      v="$(defaults read com.apple.dock "$key" 2>/dev/null | awk '
        /"file-label" =/ { s=$0; sub(/.*"file-label" = /, "", s); sub(/;[[:space:]]*$/, "", s); gsub(/"/, "", s); if (s != "") { out = out sep s; sep=", " } }
        /"tile-type" = "(small-)?spacer-tile"/ { out = out sep "spacer"; sep=", " }
        END { print out }')" ;;
    menubar)
      v="$(defaults read com.apple.controlcenter 2>/dev/null | sed -n -E 's/^[[:space:]]*"NSStatusItem Visible(CC )?([^"]*)" = 1;.*/\2/p' | sort | paste -sd, - | sed 's/,/, /g')" ;;
    *) v="<unknown probe $1>" ;;
  esac
  printf '%s' "$v" | tr '\n\t' '  ' | tr -s ' ' | sed 's/^ //; s/ $//'
}
PROBES="defaults dock-apps dock-others menubar"

keys_lines() { grep -vE '^[[:space:]]*(#|$)' "$KEYS"; }
baseline_value() { awk -v k="$1" 'index($0, k " = ") == 1 { print substr($0, length(k) + 4); f=1; exit } END { exit !f }' "$BASELINE"; }

c_settings() {
  [ -f "$BASELINE" ] || { skip "baseline" "missing: after-update --snapshot"; return; }
  local name spec now was
  while IFS='|' read -r name spec; do
    name="$(trim "$name")"; spec="$(trim "$spec")"
    # shellcheck disable=SC2086
    now="$(probe $spec)"
    if ! was="$(baseline_value "$name")"; then skip "$name" "not in baseline: after-update --snapshot"; continue; fi
    if [ "$now" = "$was" ]; then ok "$name" "${now:0:70}"; else bad "$name" "$was → $now"; fi
  done < <(keys_lines)
}

c_homelab_dns() {
  if [ -e "$HOMELAB_STOP" ]; then skip "DNS as homelab-dns set it" "homelab-dns stopped by hand"; return; fi
  local last want got
  last="$(grep -E ' homelab=(reachable|unreachable)' "$HOMELAB_LOG" 2>/dev/null | tail -n 1)"
  [ -n "$last" ] || { skip "DNS as homelab-dns set it" "no decision in $HOMELAB_LOG yet"; return; }
  case "$last" in *homelab=reachable*) want="$HOMELAB_DNS" ;; *) want="dhcp" ;; esac
  got="$(networksetup -getdnsservers Wi-Fi 2>/dev/null)"
  case "$got" in *"aren't any"*) got=dhcp ;; esac
  got="$(printf '%s' "$got" | tr '\n' ' ' | sed 's/ $//')"
  [ "$got" = "$want" ] && ok "DNS as homelab-dns set it" "Wi-Fi: $got" || bad "DNS as homelab-dns set it" "last decision $want, Wi-Fi has $got"
}

c_secure_input() {
  local pid app
  pid="$(ioreg -n Root -d1 -w 0 2>/dev/null | grep -o '"kCGSSessionSecureInputPID"=[0-9]*' | head -n 1 | grep -o '[0-9]*$' || true)"
  if [ -z "$pid" ] || [ "$pid" = 0 ]; then ok "secure input off" "skhd gets keys"; return; fi
  app="$(ps -p "$pid" -o comm= 2>/dev/null | sed 's#.*/##')"
  bad "secure input off" "held by ${app:-pid $pid}: skhd gets no keys (close its password field)"
}

c_zones() {
  [ -f "$ZONES" ] || { bad "zones.conf parses" "missing: $ZONES"; return; }
  local errs
  errs="$(awk '
    { sub(/#.*/, ""); sub(/^[*[:space:]]+/, "") }
    $1 == "layout" { s = 0; for (i = 3; i <= NF; i++) s += $i; if (s != 100) print "layout " $2 " sums to " s }
    $1 == "monitor" && NF < 4 { print "monitor line with " NF " fields" }
  ' "$ZONES")"
  [ -z "$errs" ] && ok "zones.conf parses" || bad "zones.conf parses" "$(head -n 1 <<< "$errs")"
}

c_git() {
  local base repo email sign key
  for base in "$HOME/development/work" "$HOME/development/private"; do
    repo="$(find "$base" -mindepth 2 -maxdepth 2 -name .git -print -quit 2>/dev/null)"
    [ -n "$repo" ] || { skip "git ${base##*/}" "no repo in $base"; continue; }
    repo="${repo%/.git}"
    email="$(git -C "$repo" config user.email)"; sign="$(git -C "$repo" config commit.gpgsign)"
    key="$(expand_home "$(git -C "$repo" config user.signingkey)")"
    if [ -z "$email" ]; then bad "git ${base##*/}" "no identity in $(tilde "$repo")"
    elif [ "$sign" != true ]; then bad "git ${base##*/}" "commit.gpgsign is '${sign}' in $(tilde "$repo")"
    elif [ ! -f "$key" ]; then bad "git ${base##*/}" "signing key missing: $key"
    else ok "git ${base##*/}" "identity and signing set"; fi
  done
  local hooks; hooks="$(expand_home "$(git config --global core.hooksPath)")"
  [ -n "$hooks" ] && [ -d "$hooks" ] && ok "git hooks path" "$(tilde "$hooks")" || bad "git hooks path" "unset or missing: '$hooks'"
}

c_ssh_hosts() {
  local hosts h n=0 failed=()
  hosts="$(cat "$HOME/.ssh/config" "$HOME"/.ssh/config.d/* 2>/dev/null | awk 'tolower($1) == "host" { for (i = 2; i <= NF; i++) if ($i !~ /[*?!]/) print $i }' | sort -u)"
  for h in $hosts; do n=$((n + 1)); ssh -G "$h" >/dev/null 2>&1 || failed+=("$h"); done
  if [ "$n" -eq 0 ]; then bad "ssh config resolves" "no hosts found"
  elif [ "${#failed[@]}" -eq 0 ]; then ok "ssh config resolves" "$n hosts"
  else bad "ssh config resolves" "${#failed[@]} of $n fail: ${failed[*]:0:5}"; fi
}

c_ssh_agent() {
  local out rc; out="$(ssh-add -l 2>&1)"; rc=$?
  case "$rc" in
    0) ok "ssh agent" "$(wc -l <<< "$out" | tr -d ' ') key(s) loaded" ;;
    1) ok "ssh agent" "reachable, no key(s) loaded" ;;
    *) bad "ssh agent" "$(first_line <<< "$out")" ;;
  esac
}

# ── manifest ─────────────────────────────────────────────────────────────────
manifest() { grep -vE '^[[:space:]]*(#|$)' "$CHECKS"; }
sections() { manifest | cut -d'|' -f1 | while read -r s; do trim "$s"; echo; done | awk '!seen[$0]++'; }

lint() {
  local errs=0 n=0 l f k want rest
  [ -f "$CHECKS" ] || { echo "missing: $CHECKS"; return 1; }
  [ -f "$KEYS" ] || { echo "missing: $KEYS"; return 1; }
  while IFS= read -r l; do
    n=$((n + 1)); IFS='|' read -r -a f <<< "$l"
    k="$(trim "${f[1]:-}")"; want="$(min_fields "$k")"
    if [ "$want" -lt 0 ]; then echo "checks.conf: unknown kind '$k': $l"; errs=$((errs + 1)); continue; fi
    if [ $(( ${#f[@]} - 2 )) -lt "$want" ]; then echo "checks.conf: '$k' needs $want fields: $l"; errs=$((errs + 1)); continue; fi
    if [ "$k" = custom ]; then rest="$(trim "${f[2]}")"; declare -F "c_$rest" >/dev/null || { echo "checks.conf: no custom check '$rest'"; errs=$((errs + 1)); }; fi
  done < <(manifest)
  local name spec
  while IFS='|' read -r name spec; do
    spec="$(trim "$spec")"
    case " $PROBES " in *" ${spec%% *} "*) ;; *) echo "settings-keys.conf: unknown probe: $name|$spec"; errs=$((errs + 1)) ;; esac
    [ "${spec%% *}" = defaults ] && [ "$(wc -w <<< "$spec")" -ne 3 ] && { echo "settings-keys.conf: defaults needs <domain> <key>: $name"; errs=$((errs + 1)); }
  done < <(keys_lines)
  [ "$errs" -eq 0 ] && echo "ok: $n checks, $(keys_lines | wc -l | tr -d ' ') settings" || return 1
}

snapshot() {
  local name spec
  {
    echo "# Known-good settings, written by: after-update --snapshot ($(date '+%Y-%m-%d'), macOS $(sw_vers -productVersion 2>/dev/null || echo '?'))"
    echo "# name = value; which settings: settings-keys.conf"
    while IFS='|' read -r name spec; do
      name="$(trim "$name")"; spec="$(trim "$spec")"
      # shellcheck disable=SC2086
      printf '%s = %s\n' "$name" "$(probe $spec)"
    done < <(keys_lines)
  } > "$BASELINE.tmp" && mv "$BASELINE.tmp" "$BASELINE"
  echo "saved $(grep -cv '^#' "$BASELINE") settings to $BASELINE"
  echo "→ review before commit: git -C \"$REPO\" diff -- \"$BASELINE\""
}

run_checks() {  # run_checks [section,…]
  local only=",${1:-}," cur="" l f sec k
  while IFS= read -r l; do
    IFS='|' read -r -a f <<< "$l"
    sec="$(trim "${f[0]}")"; k="$(trim "${f[1]}")"
    [ "$only" = ",," ] || [[ "$only" == *",$sec,"* ]] || continue
    [ "$sec" = "$cur" ] || { cur="$sec"; printf '\n%s== %s%s\n' "$B" "$sec" "$N"; }
    # the last field takes the rest of the line, so commands may contain |
    local args=() i last=$(( $(min_fields "$k") + 1 ))
    for ((i = 2; i < ${#f[@]}; i++)); do
      if [ "$i" -eq "$last" ] && [ "$k" != app ]; then
        args+=("$(trim "$(IFS='|'; echo "${f[*]:i}")")"); break
      fi
      args+=("$(trim "${f[$i]}")")
    done
    "k_$k" "${args[@]}"
  done < <(manifest)

  printf '\n%sok %d  broken %d  skipped %d%s\n' "$B" "$n_ok" "$n_bad" "$n_skip" "$N"
  if [ "$n_bad" -gt 0 ]; then
    echo "→ a setting you changed on purpose: after-update --snapshot; a broken link or tool: rerun that folder's install.sh"
    return 1
  fi
  return 0
}

only=""
case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --snapshot) snapshot; exit $? ;;
  --lint) lint; exit $? ;;
  --sections) sections; exit 0 ;;
  --only)
    only="${2:-}"
    [ -n "$only" ] || { echo "--only needs a section: $(sections | paste -sd, - | sed 's/,/, /g')" >&2; exit 2; }
    for s in ${only//,/ }; do
      sections | grep -qxF -- "$s" || { echo "unknown section: $s; sections: $(sections | paste -sd, - | sed 's/,/, /g')" >&2; exit 2; }
    done ;;
  "") ;;
  *) echo "unknown option: $1" >&2; echo "→ after-update --help" >&2; exit 2 ;;
esac
run_checks "$only"
