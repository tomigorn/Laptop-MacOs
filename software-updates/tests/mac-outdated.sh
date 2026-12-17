#!/opt/homebrew/bin/bash
# mac-outdated check and --install against stubbed brew, msupdate, softwareupdate, sudo, PrivilegesCLI, ... with a temp HOME.
#   software-updates/tests/mac-outdated.sh
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../mac-outdated"
FIXTURES="$HERE/fixtures"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/mac-outdated.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
BIN="$WORK/bin" FIX="$WORK/fix" APPS="$WORK/apps"
CALLS="$WORK/calls" ALLCALLS="$WORK/allcalls"
mkdir -p "$BIN" "$WORK/home" "$WORK/tmp"
export TMPDIR="$WORK/tmp"
touch "$ALLCALLS"

export HOME="$WORK/home"
export PATH="$BIN:/usr/bin:/bin"
export FIX CALLS ALLCALLS APPS
export MAC_OUTDATED_SELFSERVICE_CACHE="$FIX/selfservice-cache.storedata"
export MAC_OUTDATED_TEST=1
export MAC_OUTDATED_PRIVILEGESCLI="$BIN/PrivilegesCLI"
export MAC_OUTDATED_MSUPDATE="$BIN/msupdate"
export MAC_OUTDATED_RUM="$BIN/RemoteUpdateManager"
export MAC_OUTDATED_SUDO="$BIN/sudo"
export MAC_OUTDATED_SOFTWAREUPDATE="$BIN/softwareupdate"
export MAC_OUTDATED_APP_DIRS="$APPS"
export MAC_OUTDATED_BOOTTIME=1700000000
export COLUMNS=500
export MAC_OUTDATED_MAU_PREFS="$WORK/mau.plist" MAC_OUTDATED_JAMF_LOG="$WORK/jamf.log" MAC_OUTDATED_RECEIPTS="$WORK/receipts"
export REPO="$WORK/repo"
export MAC_OUTDATED_REPO="$REPO"
mkdir -p "$REPO"

# stub <name> <body>: every call is logged as "<name> <args>"; a file $FIX/fail-<name> makes install actions fail
stub() {
  printf '#!/bin/sh\necho "%s $*" | tee -a "$CALLS" >> "$ALLCALLS"\n%s\n' "$1" "$2" > "$BIN/$1"
  chmod +x "$BIN/$1"
}
stub brew '
case "$1" in
  --cache) echo "$FIX/brew-cache" ;;
  --caskroom) echo "$FIX/caskroom" ;;
  --repo) echo "$FIX/taps/$2" ;;
  tap) [ -f "$FIX/fail-brew-tap" ] && exit 1; cat "$FIX/brew-tap.txt" 2>/dev/null; exit 0 ;;
  update) [ -f "$FIX/brew-update-stderr.txt" ] && cat "$FIX/brew-update-stderr.txt" >&2; [ -f "$FIX/fail-brew-update" ] && exit 1
    [ -f "$FIX/brew-update-cache.json" ] && cp "$FIX/brew-update-cache.json" "$FIX/brew-cache/api/internal/packages.arm64_test.jws.json"; exit 0 ;;
  outdated) [ -f "$FIX/brew-outdated-stderr.txt" ] && cat "$FIX/brew-outdated-stderr.txt" >&2; [ -f "$FIX/fail-brew-outdated" ] && { echo "Error: brew outdated failed" >&2; exit 1; }
    if [ "$2" = --json=v2 ]; then [ -f "$FIX/fail-brew-outdated-after" ] && exit 1; cat "$FIX/brew-outdated-after.json" 2>/dev/null || cat "$FIX/brew-outdated-none.json"; else cat "$FIX/brew-outdated.json"; fi ;;
  list) cat "$FIX/brew-list-full.txt" 2>/dev/null ;;
  vulns)
    k=all; [ "$2" = --fix-available ] && k=fix
    if [ -f "$FIX/vulns-parallel-check" ]; then
      touch "$FIX/vulns-started-$k"; o=all; [ $k = all ] && o=fix; i=0
      while [ ! -f "$FIX/vulns-started-$o" ] && [ "$i" -lt 30 ]; do sleep 0.1; i=$((i + 1)); done
      [ -f "$FIX/vulns-started-$o" ] || touch "$FIX/vulns-sequential"
    fi
    [ -f "$FIX/fail-brew-vulns" ] && { echo "Error: Unknown command: vulns" >&2; exit 1; }
    [ $k = fix ] && [ -f "$FIX/fail-brew-vulns-fix" ] && { echo "Error: OSV.dev unreachable" >&2; exit 1; }
    [ $k = fix ] && [ -f "$FIX/brew-vulns-fix.json" ] && { cat "$FIX/brew-vulns-fix.json"; exit 1; }
    [ $k = all ] && [ -f "$FIX/brew-vulns.json" ] && { cat "$FIX/brew-vulns.json"; exit 1; }
    echo "{\"findings\": [], \"skipped_formulae\": [], \"unscanned_formulae\": []}" ;;
  tap-info) [ -f "$FIX/brew-tap-info.json" ] || exit 1; cat "$FIX/brew-tap-info.json" ;;
  info)
    if [ "$4" = --installed ]; then cat "$FIX/brew-info-installed.json"; exit 0; fi
    [ -f "$FIX/brew-info-${4##*/}.json" ] || { echo "Error: Cask $4 is unavailable" >&2; exit 1; }
    cat "$FIX/brew-info-${4##*/}.json" ;;
  upgrade)
    if [ -f "$FIX/prompt-brew" ]; then
      printf "Proceed? "; i=0
      while [ ! -f "$FIX/go" ] && [ "$i" -lt 60 ]; do sleep 0.1; i=$((i + 1)); done; echo
    fi
    [ -f "$FIX/leftover-brew" ] && [ "$2" = --cask ] && [ -d "$FIX/caskroom/utm/5.0.9/UTM.app" ] && { echo "==> Upgrading utm"; echo "Error: utm: It seems there is already an App at '\''$FIX/caskroom/utm/5.0.9/UTM.app'\''."; exit 1; }
    [ -f "$FIX/rootowned-brew" ] && [ "$2" = --cask ] && { sed "s#CASKROOM#$FIX/caskroom#; s#APPS#$APPS#g" "$FIX/brew-upgrade-rootowned.txt"; exit 1; }
    [ -f "$FIX/chown-brew" ] && for i in $(seq 300); do echo "chown: /Applications/Example.app/Contents/f$i: Operation not permitted"; done
    [ -f "$FIX/five-brew" ] && for i in 1 2 3 4 5; do echo "Warning: cask c$i: not upgraded"; done
    printf "==> Upgrading 1 outdated package\n50%%\r100%%\n"
    [ -f "$FIX/progress-brew" ] && for i in $(seq "$(cat "$FIX/progress-brew")"); do echo "Progress: $i%"; done
    [ -f "$FIX/exit-brew" ] && exit "$(cat "$FIX/exit-brew")"; [ -f "$FIX/fail-brew" ] && exit 1; exit 0 ;;
esac'
stub git '[ "$1" = -C ] && [ -f "$2/.ct" ] || exit 128; cat "$2/.ct"'
stub msupdate '
case "$1" in
  --list) cat "$FIX/msupdate-list.txt" ;;
  --install)
    st() { printf "\n\r\033[2K\r%s" "$1"; }  # the real format: each status starts the line, no newline after it
    if [ -f "$FIX/progress-msupdate" ]; then
      st "Detecting and downloading updates..."
      for i in $(seq "$(cat "$FIX/progress-msupdate")"); do st "Update Assistant: Updating, Installing: [MSWD2019: $i%]"; done
      st "Update Assistant: Idle, Completed: [MSWD2019]"
    fi
    [ ! -f "$FIX/script-msupdate" ] || while IFS= read -r l; do st "$l"; done < "$FIX/script-msupdate"
    [ -f "$FIX/exit-msupdate" ] && exit "$(cat "$FIX/exit-msupdate")"; [ -f "$FIX/fail-msupdate" ] && exit 1; exit 0 ;;
esac'
stub RemoteUpdateManager '
case "$1" in
  --action=list) cat "$FIX/rum-list.txt" ;;
  --action=install)
    if [ -f "$FIX/prompt-rum" ]; then
      printf "Proceed? "; i=0
      while [ ! -f "$FIX/go" ] && [ "$i" -lt 60 ]; do sleep 0.1; i=$((i + 1)); done; echo
    fi
    if [ -f "$FIX/rum-install.txt" ]; then cat "$FIX/rum-install.txt"; else echo "Successfully installed (AdobeAcrobatDC)"; fi; [ -f "$FIX/exit-rum" ] && exit "$(cat "$FIX/exit-rum")"; [ -f "$FIX/fail-rum" ] && exit 1; exit 0 ;;
esac'
stub mas '
case "$1" in
  outdated) [ "$2" = --json ] || exit 9; [ -f "$FIX/fail-mas-outdated" ] && { echo "Error: offline" >&2; exit 1; }; echo "Warning: Found a likely App Store app that is not indexed in Spotlight" >&2; cat "$FIX/mas-outdated.json" ;;
  upgrade) [ -f "$FIX/fail-mas" ] && exit 1; exit 0 ;;
esac'
# mas runs from a Homebrew-like layout: <prefix>/bin/mas -> <prefix>/Cellar/mas/<v>/bin/mas
HB="$WORK/hb"
mkdir -p "$HB/Cellar/mas/9.9.9/bin" "$HB/bin"
cp "$BIN/mas" "$HB/Cellar/mas/9.9.9/bin/mas"
ln -s ../Cellar/mas/9.9.9/bin/mas "$HB/bin/mas"
export MAC_OUTDATED_MAS="$HB/bin/mas"
MAC_OUTDATED_MAS_CELLAR="$(cd "$HB/Cellar/mas" && pwd -P)/"
export MAC_OUTDATED_MAS_CELLAR
stub softwareupdate '
case "$1" in
  --list) [ -f "$FIX/fail-softwareupdate-list" ] && { echo "Cannot connect to the Apple Software Update server." >&2; exit 1; }; if [ -f "$FIX/softwareupdate-list.now" ]; then cat "$FIX/softwareupdate-list.now" >&2; else cat "$FIX/softwareupdate-list.txt" >&2; fi ;;
  --download) [ -f "$FIX/softwareupdate-download-output.txt" ] && cat "$FIX/softwareupdate-download-output.txt"; [ -f "$FIX/fail-softwareupdate-download" ] && exit 1; exit 0 ;;
  --install) if [ -f "$FIX/softwareupdate-install-output.txt" ]; then cat "$FIX/softwareupdate-install-output.txt"; elif [ ! -f "$FIX/su-norestart" ]; then echo "Restart is required to complete installation"; fi; [ -f "$FIX/softwareupdate-after.txt" ] && cp "$FIX/softwareupdate-after.txt" "$FIX/softwareupdate-list.now"; [ -f "$FIX/fail-softwareupdate-list-after" ] && touch "$FIX/fail-softwareupdate-list"; [ -f "$FIX/fail-softwareupdate" ] && exit 1; exit 0 ;;
esac'
stub sw_vers 'echo 27.2'
stub pipx '
case "$1" in
  list) cat "$FIX/pipx-list.json"; [ -f "$FIX/fail-pipx-list" ] && exit 1; exit 0 ;;
  runpip) f="$FIX/pip-index-$2.txt"; [ -f "$f" ] || exit 1; cat "$f"; grep -q ERROR "$f" && exit 1; exit 0 ;;
  upgrade-all) [ -f "$FIX/pipx-upgrade.txt" ] && cat "$FIX/pipx-upgrade.txt"; [ -f "$FIX/fail-pipx" ] && exit 1; exit 0 ;;
esac'
stub uv '
case "$1 $2" in
  "tool list") [ -f "$FIX/fail-uv" ] && { echo "error: Failed to fetch" >&2; exit 2; }; [ -f "$FIX/uv-tool-list.txt" ] && cat "$FIX/uv-tool-list.txt" || echo "No tools installed" >&2; exit 0 ;;
  "tool upgrade") [ -f "$FIX/uv-upgrade.txt" ] && cat "$FIX/uv-upgrade.txt"; [ -f "$FIX/fail-uv-upgrade" ] && exit 1; exit 0 ;;
esac'
stub code '
case "$1" in
  --list-extensions) cat "$FIX/code-extensions.txt" ;;
  --update-extensions) [ -f "$FIX/code-update.txt" ] && cat "$FIX/code-update.txt"; [ -f "$FIX/fail-code" ] && exit 1; exit 0 ;;
esac'
stub curl '
for a; do url=$a; done
case "$url" in
  https://api.github.com/repos/*/releases/latest)
    [ -f "$FIX/fail-github" ] && { echo "curl: (22) The requested URL returned error: 403" >&2; exit 22; }
    r=${url#https://api.github.com/repos/}; f="$FIX/gh/$(echo "${r%/releases/latest}" | tr / _).json"
    [ -f "$f" ] || exit 22; cat "$f" ;;
  https://github.com/*/releases/latest)
    [ -f "$FIX/fail-github-web" ] && exit 22
    r=${url#https://github.com/}; r=${r%/releases/latest}; f="$FIX/gh/$(echo "$r" | tr / _).json"
    [ -f "$f" ] || exit 22; printf "https://github.com/%s/releases/tag/%s" "$r" "$(sed -E "s/.*\"tag_name\": \"([^\"]*)\".*/\\1/" "$f")" ;;
  https://example.com/*) cat "$FIX/appcast.xml" ;;
  https://api.github.com/repos/*/commits/*)
    [ -f "$FIX/gh-commit-date" ] || exit 22
    echo "{\"commit\": {\"committer\": {\"date\": \"$(cat "$FIX/gh-commit-date")\"}}}" ;;
  *) exit 6 ;;
esac'
cat > "$BIN/sudo" <<'EOF'
#!/bin/sh
if [ "$1" = -v ]; then echo "sudo -v" | tee -a "$CALLS" >> "$ALLCALLS"; [ -f "$FIX/fail-sudo-v" ] && exit 1; exit 0; fi
n=$(basename "$1"); shift
echo "sudo $n $*" | tee -a "$CALLS" >> "$ALLCALLS"
exec "$(dirname "$0")/$n" "$@"
EOF
chmod +x "$BIN/sudo"
# $FIX/interrupt-script: Ctrl-C typed into the pty, script echoes ^C and exits 2 (or the code in the file)
stub script '[ "$1" = -q ] || exit 9; f=$2; shift 2; if [ -f "$FIX/interrupt-script" ]; then printf "^C\n" | tee "$f"; r=$(cat "$FIX/interrupt-script"); exit "${r:-2}"; fi; "$@" > "$f" 2>&1; rc=$?; [ -f "$FIX/script-eof" ] && printf "^D\\010\\010\\004\\n" >> "$f"; cat "$f"; exit $rc'
export MAC_OUTDATED_SCRIPT="$BIN/script"
export MAC_OUTDATED_STDIN_TTY=1
# $FIX/privileges-expire-after N: admin for the first N --status calls, afterwards $FIX/privileges-status-later.txt or standard
# $FIX/int-on-status N: the Nth --status call sends Ctrl-C to the pid in $FIX/script-pid
stub PrivilegesCLI '
[ "$1" = --status ] || exit 0
n=$(($(cat "$FIX/privileges-count" 2>/dev/null || echo 0) + 1)); echo "$n" > "$FIX/privileges-count"
[ -f "$FIX/int-on-status" ] && [ "$n" -eq "$(cat "$FIX/int-on-status")" ] && kill -INT "$(cat "$FIX/script-pid")"
if [ -f "$FIX/privileges-expire-after" ] && [ "$n" -gt "$(cat "$FIX/privileges-expire-after")" ]; then
  cat "$FIX/privileges-status-later.txt" 2>/dev/null || cat "$FIX/privileges-status-standard.txt"
else
  cat "$FIX/privileges-status.txt"
fi'

# make_app <name> <bundle id> <version> [feed] [sparkle|mas]
make_app() {
  local app="$APPS/$1.app"
  mkdir -p "$app/Contents"
  {
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict>\n'
    printf '<key>CFBundleIdentifier</key><string>%s</string>\n<key>CFBundleShortVersionString</key><string>%s</string>\n' "$2" "$3"
    [ -n "${4:-}" ] && printf '<key>SUFeedURL</key><string>%s</string>\n' "$4"
    printf '</dict></plist>\n'
  } > "$app/Contents/Info.plist"
  case "${5:-}" in
    sparkle) mkdir -p "$app/Contents/Frameworks/Sparkle.framework" ;;
    mas) mkdir -p "$app/Contents/_MASReceipt" ;;
  esac
}
# cask_like <token> <app name> <version>: a brew info fixture for a cask that installs <app name>.app
cask_like() {
  jq --arg a "$2.app" --arg v "$3" \
    '.casks[0].version = $v | .casks[0].artifacts = [{app: [$a]}]' \
    "$FIXTURES/brew-info-keepassxc.json" > "$FIX/brew-info-$1.json"
}

# fixtures_outdated / fixtures_current: a fresh $FIX and app folder for each run
fixtures_outdated() {
  rm -rf "$FIX" "$APPS"; mkdir -p "$FIX" "$APPS"
  cp "$FIXTURES"/* "$FIX/"
  jq --arg k token '.casks |= map({($k): (.name[0] | ascii_downcase | gsub(" "; "-")), auto_updates: (.name[0] == "Discord")} + .)' \
    "$FIXTURES/brew-info-installed.json" > "$FIX/brew-info-installed.json"
  cp "$FIX/pip-index-fail.txt" "$FIX/pip-index-example-tool.txt"
  head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-after.txt"
  cp "$FIX/pip-index-xxh.txt" "$FIX/pip-index-xxh-xxh.txt"
  make_app Fork com.example.fork 2.70.2 https://example.com/fork/appcast.xml sparkle
  make_app Current com.example.current 2.71.1 https://example.com/current/appcast.xml sparkle
  make_app Broken com.example.broken 1.0 https://unreachable.example.org/appcast.xml sparkle
  make_app Ghostty com.mitchellh.ghostty 1.0 https://example.com/ghostty/appcast.xml sparkle
  make_app KeePassXC org.keepassxc.keepassxc 2.7.9
  make_app "Microsoft Word" com.microsoft.Word 16.114.3
  make_app "Google Chrome" com.google.Chrome 150.0
  make_app Telegram ru.keepcoder.Telegram 13.1.0 "" mas
  make_app "ETH Self Service" com.jamfsoftware.selfservice.mac 11.0
  make_app NoCask com.example.nocask 1.0
  make_app Discord com.hammerandchisel.discord 0.0.389
  make_app "iStat Menus" com.bjango.istatmenus 7.0
  cask_like microsoft-word "Microsoft Word" 16.114.3
  cask_like google-chrome "Google Chrome" 150.0
  cask_like telegram Telegram 99.0
}
fixtures_current() {
  fixtures_outdated
  rm -rf "$APPS"; mkdir -p "$APPS"
  cp "$FIX/brew-outdated-none.json" "$FIX/brew-outdated.json"
  cp "$FIX/msupdate-none.txt" "$FIX/msupdate-list.txt"
  cp "$FIX/rum-none.txt" "$FIX/rum-list.txt"
  : > "$FIX/mas-outdated.json"
  cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-list.txt"
  printf 'xxh-xxh (0.8.14)\n' > "$FIX/pip-index-xxh-xxh.txt"
  printf 'example-tool (0.1.0)\n' > "$FIX/pip-index-example-tool.txt"
}
# admin_setup <status: admin|standard> <minutes left, "none" = no expiry line>
admin_setup() {
  cp "$FIX/privileges-status-$1.txt" "$FIX/privileges-status.txt"
  if [ "$1" = admin ]; then
    case $2 in
      none) sed -i '' '/expire in/d' "$FIX/privileges-status.txt" ;;
      1) sed -i '' 's/expire in 19 minutes/expire in 1 minute/' "$FIX/privileges-status.txt" ;;
      *) sed -i '' "s/expire in 19 minutes/expire in $2 minutes/" "$FIX/privileges-status.txt" ;;
    esac
  fi
}

out="" rc=0
STAGED="$HOME/.local/state/mac-outdated/macos-staged"
stage() { printf 'boot %s\nmacOS Golden Gate 27.2.1-27C123\n' "${1:-$MAC_OUTDATED_BOOTTIME}" > "$STAGED"; }  # stage [boot time]
# every run starts without a staged macOS update: stage right before a run that needs one
run() { : > "$CALLS"; rm -f "$FIX/privileges-count" "$STAGED" "$FIX/softwareupdate-list.now"; "$SCRIPT" "$@" > "$WORK/out" 2>&1 < /dev/null; rc=$?; out="$(tr -s ' ' < "$WORK/out")"; }
run_input() { local input="$1"; shift; : > "$CALLS"; rm -f "$FIX/privileges-count" "$STAGED" "$FIX/softwareupdate-list.now"; "$SCRIPT" "$@" > "$WORK/out" 2>&1 <<< "$input"; rc=$?; out="$(tr -s ' ' < "$WORK/out")"; }
calls() { cat "$CALLS"; }
install_calls() { grep -E '^(sudo|softwareupdate --(install|download)|RemoteUpdateManager --action=install|brew (update|upgrade)|msupdate --install|mas upgrade|pipx upgrade-all|uv tool upgrade|code --update-extensions)' "$CALLS"; }

fails=0
check() {  # check <name> <condition...>
  local name="$1"; shift
  if "$@"; then echo "PASS  $name"; else echo "FAIL  $name"; fails=$((fails + 1)); fi
}
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
equals() { [ "$1" = "$2" ]; }
has() { grep -qE "$2" <<< "$1"; }
no_match() { ! grep -qE "$2" <<< "$1"; }
tmp_left() { find "$WORK/tmp" -name 'mac-outdated.*' | grep -q .; }
no_tmp_left() { ! tmp_left; }
only_allowed_sudo() {
  local bad
  bad=$(grep '^sudo ' <<< "$1" | grep -vE '^sudo (-v|softwareupdate --(install|download) [^-].*|RemoteUpdateManager --action=install|mas upgrade( [0-9]+)*)$')
  [ -z "$bad" ]
}

HAND="downloaded, restart the Mac to install it (System Settings → General → Software Update → Restart Now)"

# ── check mode: parsers ──────────────────────────────────────────────────────
fixtures_outdated
run
check "check: header with version" has "$out" "^mac-outdated v$(cat "$HERE/../VERSION") · "
check "check: something outdated -> exit 1" equals "$rc" 1
check "brew: formula, last installed version" contains "$out" "aom 3.15.2 → 3.15.3"
check "brew: formula" contains "$out" "bash 5.3.15 → 5.3.20"
check "brew: cask" contains "$out" "ghostty 1.3.1 → 1.4.0"
check "brew: pinned formula skipped" lacks "$out" "node@20"
check "brew: update first" equals "$(grep -E '^brew (update|outdated)' "$CALLS" | head -1 | cut -d' ' -f1-2)" "brew update"
check "msupdate: Word with installed app version" contains "$out" "Microsoft Word 16.114.3 → 16.115.0"
check "msupdate: Excel without app" contains "$out" "Microsoft Excel ? → 16.115.0"
check "msupdate: no app ID in the name" lacks "$out" "MSWD2019"
check "msupdate: no update title in the name" lacks "$out" "Word Update"
check "msupdate: build number not shown" lacks "$out" "26110212"
check "adobe: product update" contains "$out" "PHSP ? → 27.1"
check "adobe: second product" contains "$out" "AEFT ? → 26.0.1"
check "adobe: Acrobat update" contains "$out" "AcrobatDC ? → update"
check "mas: app update" contains "$out" "Xcode 27.2 → 27.3"
check "mas: second app, 10-digit id" contains "$out" "Telegram 13.1.0 → 13.2.0"
check "mas: no stray empty entry" no_match "$out" "^ +\? → |^ + ? →"
check "mas: stderr warning not parsed" lacks "$out" "Spotlight"
check "progress: mas outdated count" has "$out" "App Store \.+ 2 outdated"
check "macOS: update with restart note" contains "$out" "macOS Golden Gate 27.2.1 27.2 → 27.2.1 (restart required)"
check "macOS: other update" contains "$out" "Command Line Tools for Xcode ? → 27.2"
check "pipx: outdated package" contains "$out" "xxh-xxh 0.8.14 → 0.8.15"
check "pipx: lookup failure is a note" contains "$out" "example-tool: latest version lookup failed"
check "pipx: local path install not looked up" no_match "$out" "local-tool"
check "vscode: extension count on the progress line" has "$out" "VS Code extensions \.+ 3 extensions, updated during --install"
check "uv: no tools" has "$out" "^ uv tools \.+ none installed$"
check "vscode: section with the extensions" contains "$out" "VS Code extensions · 3 installed"
check "vscode: name and version" has "$out" "^ catppuccin.catppuccin-vsc 3.19.0$"
check "vscode: every extension" has "$out" "^ mechatroner.rainbow-csv 3.24.1$"
check "vscode: not counted as outdated" has "$out" "total 16 14 via --install · 2 by hand"
check "sparkle: outdated app, newest non-beta" contains "$out" "Fork 2.70.2 → 2.71.1"
check "sparkle: current app not listed" lacks "$out" "Current "
check "sparkle: unreachable appcast is a note" contains "$out" "Broken: appcast not reachable"
check "sparkle: brew-managed app skipped" lacks "$out" "open Ghostty"
check "unmanaged: cask with same app" contains "$out" "KeePassXC 2.7.9 → 2.8.0"
check "unmanaged: Microsoft app excluded" lacks "$out" "--cask --force microsoft-word"
check "unmanaged: self-updater excluded" lacks "$out" "--cask --force google-chrome"
check "unmanaged: App Store app excluded" lacks "$out" "--cask --force telegram"
check "unmanaged: Jamf app excluded" lacks "$out" "--cask --force eth-self-service"
check "unmanaged: no cask, no line" lacks "$out" "NoCask"
check "self-updating: old catch-all line gone" lacks "$out" "also update themselves on start"
check "self-updating: not checkable listed once" equals "$(grep -c 'not checkable (no upstream source)' <<< "$out")" 1
check "self-updating: current app not named" no_match "$out" "Google Chrome"
check "self-updating: iStat Menus not checkable" has "$out" "not checkable \\(no upstream source\\):.*iStat Menus"
check "self-updating: Jamf app not checkable" has "$out" "not checkable \\(no upstream source\\):.*ETH Self Service"
check "self-updating: iStat Menus has no updater warning" lacks "$out" "iStat Menus 7.0"
check "self-updating: brew-managed Discord left out" lacks "$(grep 'not checkable' <<< "$out")" "Discord"
check "self-updating: old wording gone" lacks "$out" "updates itself on launch"
check "open to update: section" contains "$out" "Open to update · 1"
check "open to update: says why" contains "$out" "These apps update themselves on start: open them by hand."
check "open to update: sparkle app in it" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "Fork 2.70.2 → 2.71.1"
check "open to update: no per-item hint" lacks "$out" "open Fork to update"
check "open to update: Fork listed once" equals "$(grep -c "Fork 2.70.2" <<< "$out")" 1
check "open to update: Sparkle section only for its note" contains "$out" "Sparkle apps · 1 note"
check "open to update: not-checkable line after the rows" has "$(sed -n '/Fork 2.70.2/,/Summary/p' <<< "$out")" "not checkable \\(no upstream source\\)"
check "unmanaged: install hint under the item replaces the older app" contains "$out" "brew install --cask --force keepassxc"
check "brew: formulae group" has "$out" "^ formulae$"
check "brew: casks group" has "$out" "^ casks$"
check "brew: cask listed after casks header" has "$(sed -n '/^ casks$/,$p' <<< "$out")" "ghostty 1.3.1"
check "progress: one line per source" equals "$(grep -cE '^ (brew|brew taps|brew vulnerabilities|Install scripts|Microsoft AutoUpdate|Adobe|App Store|macOS|pipx|uv tools|VS Code extensions|xxh remote binaries|Sparkle apps|Apps without an updater) \.+ ' <<< "$out")" 14
check "progress: brew outdated count" has "$out" "brew \.+ 4 outdated"
check "progress: msupdate outdated count" has "$out" "Microsoft AutoUpdate \.+ 2 outdated"
check "progress: sparkle count" has "$out" "Sparkle apps \.+ 1 to open$"
check "progress: no carriage returns" no_match "$(cat "$WORK/out")" $'\r'
check "progress: no escape sequences without colour" no_match "$(cat "$WORK/out")" $'\033'
check "sections: brew" contains "$out" "brew · 4 outdated"
check "sections: up-to-date source has none" lacks "$out" "Sparkle apps · 2"
check "summary: header" contains "$out" "Summary"
check "summary: total split" has "$out" "total 16 14 via --install · 2 by hand"
check "summary: brew row" has "$out" "brew 4 mac-outdated --install"
check "summary: open to update row" has "$out" "^ open to update 1 open the app \\(updates on start\\)$"
check "summary: no Sparkle apps row" no_match "$out" "^ Sparkle apps [0-9]"
check "summary: install hint" contains "$out" "next: mac-outdated --install"
check "check runs no install command" equals "$(install_calls | grep -v '^brew update')" ""
check "stamp written" grep -qE '^[0-9]{10}$' "$HOME/.local/state/mac-outdated/last-check"
stamp_age=$(( $(date +%s) - $(cat "$HOME/.local/state/mac-outdated/last-check" 2>/dev/null || echo 0) ))
check "stamp is now" test "$stamp_age" -le 5

# log file: full output without colour, newest 20 kept
LOGS="$HOME/.local/state/mac-outdated/logs"
logpath() { tail -n 1 "$WORK/out" | sed -n 's/^log: //p'; }
MAC_OUTDATED_COLOR=always run
log=$(logpath)
check "log: last line names it" has "$(tail -n 1 "$WORK/out")" "^log: $LOGS/[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}(-[0-9]+)?-check\\.log$"
check "log: created" test -s "$log"
check "log: terminal keeps colours" grep -q $'\033\\[' "$WORK/out"
check "log: no colour codes" no_match "$(cat "$log" 2>/dev/null)" $'\033'
check "log: has the summary" contains "$(cat "$log" 2>/dev/null)" "next: mac-outdated --install"
check "log: has the progress" has "$(cat "$log" 2>/dev/null)" "brew \\.+ 4 outdated"
mkdir -p "$LOGS"; for i in $(seq -w 1 25); do : > "$LOGS/2000-01-01-0000$i-check.log"; done
run
check "log: pruned to 20" equals "$(find "$LOGS" -name '*.log' | wc -l | tr -d ' ')" 20
check "log: oldest deleted" test ! -e "$LOGS/2000-01-01-000001-check.log"
check "log: newest kept" test -s "$(logpath)"
check "log: file private (600)" equals "$(stat -f %Lp "$(logpath)")" 600
check "log: dir private (700)" equals "$(stat -f %Lp "$LOGS")" 700
chmod 755 "$LOGS"; run
check "log: wider dir tightened to 700" equals "$(stat -f %Lp "$LOGS")" 700
check "check: no temp files left" no_tmp_left
mkdir -p "$WORK/fixdate"
printf '#!/bin/sh\n[ "$1" = +%%Y-%%m-%%d-%%H%%M%%S ] && { echo 2099-01-01-000000; exit 0; }\nexec /bin/date "$@"\n' > "$WORK/fixdate/date"
chmod +x "$WORK/fixdate/date"
PATH="$WORK/fixdate:$PATH" run; first=$(logpath)
PATH="$WORK/fixdate:$PATH" run; second=$(logpath)
PATH="$WORK/fixdate:$PATH" run; third=$(logpath)
check "log: same second -> first name kept" equals "$first" "$LOGS/2099-01-01-000000-check.log"
check "log: same second -> -2" equals "$second" "$LOGS/2099-01-01-000000-2-check.log"
check "log: same second -> -3" equals "$third" "$LOGS/2099-01-01-000000-3-check.log"
check "log: same second -> first not overwritten" contains "$(cat "$first")" "next: mac-outdated --install"
check "log: suffixed one private (600)" equals "$(stat -f %Lp "$second")" 600
rm -rf "$WORK/fixdate" "$LOGS"/2099-*.log

# msupdate "Name" + "Version:" lines layout
printf 'Updates available:\nMicrosoft Word\n\t Version: 16.115.26110212\n\t Application ID: MSWD2019\n\t Size: 1.32 GB\n' > "$FIX/msupdate-list.txt"
run
check "msupdate: Version: line layout" contains "$out" "Microsoft Word 16.114.3 → 16.115.26110212"

# msupdate "<app ID>  <title> Update <version> (<build>)" layout: app found by its ID
make_app "Microsoft PowerPoint" com.microsoft.Powerpoint 16.113.2
make_app OneDrive com.microsoft.OneDrive 26.180.0914
printf 'Updates available:\n\tPPT32019  Microsoft PowerPoint Update 16.114.4 (26110224)\n\tONDR18  OneDrive Update 26.190.1001 (26100104)\n\tZZZZ01  Contoso Widget Update 2.1.0 (26110224)\n\tYYYY02  Contoso Helper (26110224)\n' > "$FIX/msupdate-list.txt"
run
check "msupdate: app ID mapped, version from the app" contains "$out" "Microsoft PowerPoint 16.113.2 → 16.114.4"
check "msupdate: OneDrive by its ID" contains "$out" "OneDrive 26.180.0914 → 26.190.1001"
check "msupdate: unknown ID keeps a readable name" contains "$out" "Contoso Widget ? → 2.1.0"
check "msupdate: no version in the title, build number" contains "$out" "Contoso Helper ? → 26110224"
check "msupdate: unknown ID not shown" lacks "$out" "ZZZZ01"
check "msupdate: count" has "$out" "Microsoft AutoUpdate \\.+ 4 outdated"
rm -rf "$APPS/Microsoft PowerPoint.app" "$APPS/OneDrive.app"
cp "$FIXTURES/msupdate-list.txt" "$FIX/msupdate-list.txt"

# msupdate "Name (version)" layout
printf 'Updates available:\n\tMicrosoft Outlook (16.115.26110212)\n' > "$FIX/msupdate-list.txt"
run
check "msupdate: name (version) layout" contains "$out" "Microsoft Outlook ? → 16.115.26110212"

# Adobe without admin
cp "$FIX/rum-noadmin.txt" "$FIX/rum-list.txt"
run
check "adobe: checked during install on the progress line" has "$out" "Adobe \.+ checked during --install"
check "adobe: no admin text left" lacks "$out" "needs admin"
check "adobe: no summary row" lacks "$out" "listing needs admin"
check "adobe: no unknown count" lacks "$out" "Adobe ?"

# pipx list exits non-zero but still prints JSON (a broken venv)
touch "$FIX/fail-pipx-list"
run
check "pipx broken venv: still lists outdated" contains "$out" "xxh-xxh 0.8.14 → 0.8.15"
check "pipx broken venv: note" contains "$out" "pipx reports a broken package: run pipx reinstall-all"
check "pipx broken venv: not a failed check" no_match "$out" "pipx \\.+ check failed"
echo "Error: something broke" > "$FIX/pipx-list.json"
run
check "pipx no JSON: check failed" has "$out" "^ pipx \\.+ check failed$"
rm -f "$FIX/fail-pipx-list"
run
check "pipx no JSON, exit 0: check failed" has "$out" "^ pipx \\.+ check failed$"
cp "$FIXTURES/pipx-list.json" "$FIX/pipx-list.json"

# brew update failing
touch "$FIX/fail-brew-update"
run
check "brew: update failure is a note" contains "$out" "brew update failed"
check "brew: still lists outdated" contains "$out" "bash 5.3.15 → 5.3.20"

# untrusted tap: brew ignores its formulae, a by-hand item
printf 'Warning: The following taps are not trusted:\n  asmvik/formulae\nRun brew trust to trust them.\n' > "$FIX/brew-outdated-stderr.txt"
printf 'aom\nbash\nkoekeishiya/formulae/skhd\nkoekeishiya/formulae/yabai\nother/tap/foo\n' > "$FIX/brew-list-full.txt"
printf '[{"name":"asmvik/formulae","formula_names":["asmvik/formulae/krp","asmvik/formulae/skhd","asmvik/formulae/yabai"]}]\n' > "$FIX/brew-tap-info.json"
run
check "untrusted tap: note with trust command" contains "$out" "brew ignores untrusted tap asmvik/formulae (its formulae get no updates): brew trust --formula asmvik/formulae/skhd asmvik/formulae/yabai"
check "untrusted tap: not-installed formula left out" lacks "$out" "asmvik/formulae/krp"
check "untrusted tap: other taps left out" lacks "$out" "other/tap/foo"
check "untrusted tap: counted by hand" has "$out" "total 13 10 via --install · 3 by hand"
check "untrusted tap: summary row" has "$out" "brew by hand 1 brew trust"
check "untrusted tap: progress" has "$out" "brew \\.+ 4 outdated · 1 by hand"
MAC_OUTDATED_COLOR=always run
check "untrusted tap: note yellow" grep -q $'\033\\[33mbrew ignores untrusted tap' "$WORK/out"
rm -f "$FIX/brew-tap-info.json"
printf 'asmvik/formulae/yabai\nbash\n' > "$FIX/brew-list-full.txt"
mv "$FIX/brew-outdated-stderr.txt" "$FIX/brew-update-stderr.txt"
run
check "untrusted tap from brew update, no tap-info: full-name prefix" contains "$out" "brew trust --formula asmvik/formulae/yabai"
rm -f "$FIX/brew-update-stderr.txt" "$FIX/brew-list-full.txt"
run
check "no untrusted tap: no note" lacks "$out" "untrusted tap"
printf 'Warning: The following taps are not trusted:\n  jane/tools\n' > "$FIX/brew-update-stderr.txt"
printf 'oldjane/tools/gtk+3\nlibsigc++\nbash\n' > "$FIX/brew-list-full.txt"
printf '[{"name":"jane/tools","formula_names":["jane/tools/gtk+3","jane/tools/libsigc++","jane/tools/krp"]}]\n' > "$FIX/brew-tap-info.json"
run
check "untrusted tap: names with + matched literally" contains "$out" "brew trust --formula jane/tools/gtk+3 jane/tools/libsigc++"
rm -f "$FIX/brew-update-stderr.txt" "$FIX/brew-list-full.txt" "$FIX/brew-tap-info.json"

# casks: the real app version decides; auto-updating casks are updated by the app itself
jq '.casks += [
  {name: "utm", installed_versions: ["4.7.5"], current_version: "5.0.8", pinned: false},
  {name: "discord", installed_versions: ["0.0.389"], current_version: "0.0.421", pinned: false},
  {name: "betterdisplay", installed_versions: ["4.2.3"], current_version: "5.2.1", pinned: false}]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
make_app UTM com.utmapp.UTM 5.0.8
make_app Discord com.hammerandchisel.discord 0.0.420
make_app BetterDisplay pro.betterdisplay.BetterDisplay 4.2.3
run
check "stale cask: dim note" contains "$out" "utm: app already at 5.0.8 (brew's record is stale)"
check "stale cask: no row" lacks "$out" "utm 4.7.5"
check "auto-updating cask: not in the casks group" lacks "$(sed -n '/^ casks$/,/updates itself/p' <<< "$out")" "discord"
check "auto-updating cask: under Open to update" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "Discord 0.0.420 → 0.0.421"
check "auto-updating cask: no per-item hint" lacks "$out" "open Discord to update"
check "open to update: Sparkle and cask together" contains "$out" "Open to update · 2"
check "open to update: sorted by name" equals "$(sed -n '/Open to update/,/Summary/p' <<< "$out" | grep -oE '^ +(Discord|Fork) ' | tr -d ' ' | tr '\n' ' ')" "Discord Fork "
check "older non-auto cask: row" contains "$out" "betterdisplay 4.2.3 → 5.2.1"
check "casks: brew progress without the auto-updating cask" has "$out" "brew \\.+ 5 outdated$"
check "casks: brew section without by hand" contains "$out" "brew · 5 outdated"
check "casks: no brew by hand row" lacks "$out" "brew by hand"
check "stale cask: in the brew section" has "$(sed -n '/brew · 5 outdated/,/Open to update/p' <<< "$out")" "utm: app already at 5.0.8"
check "casks: total" has "$out" "total 14 11 via --install · 3 by hand"
check "casks: open to update row" has "$out" "^ open to update 2 open the app"
MAC_OUTDATED_COLOR=always run
check "stale cask: note dim" grep -q $'\033\\[2mutm: app already at' "$WORK/out"
admin_setup admin 20
run --install
check "casks install: formulae without --greedy" contains "$(calls)" "brew upgrade --formula"
check "casks install: only older non-auto casks" contains "$(calls)" "brew upgrade --cask ghostty betterdisplay"
check "casks install: no greedy upgrade" lacks "$(calls)" "--greedy"
jq '.casks = [{name: "utm", installed_versions: ["4.7.5"], current_version: "5.0.8", pinned: false}]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
run --install
check "casks install: nothing to upgrade, no cask call" lacks "$(calls)" "brew upgrade --cask"
cp "$FIX/brew-info-installed.json" "$FIX/brew-info-installed.bak"
jq '(.casks[] | select(.token == "xquartz")) |= . + {auto_updates: true, artifacts: [{pkg: ["XQuartz.pkg"]}]}' "$FIX/brew-info-installed.bak" > "$FIX/brew-info-installed.json"
jq '.casks = [{name: "xquartz", installed_versions: ["2.8.5"], current_version: "2.8.6", pinned: false}]' "$FIXTURES/brew-outdated-none.json" > "$FIX/brew-outdated.json"
run
check "cask without app, self-updating: under Open to update" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "xquartz 2.8.5 → 2.8.6"
check "cask without app, self-updating: not installable" lacks "$(sed -n "/^ casks$/,/Open to update/p" <<< "$out")" "xquartz"
run --install
check "cask without app, self-updating: not upgraded" lacks "$(calls)" "brew upgrade --cask"
check "cask without app, self-updating: by hand" contains "$out" "xquartz 2.8.5 → 2.8.6: open the app, it updates itself"
mv "$FIX/brew-info-installed.bak" "$FIX/brew-info-installed.json"
rm -rf "$APPS/UTM.app" "$APPS/BetterDisplay.app"
make_app Discord com.hammerandchisel.discord 0.0.389
cp "$FIXTURES/brew-outdated.json" "$FIX/brew-outdated.json"

# downgrade marker
jq '.formulae[0].current_version = "3.0.0" | .formulae[0].installed_versions = ["3.15.2_1"]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
run
check "downgrade: marked" has "$out" "aom 3.15.2_1 → 3.0.0 \\(older version: brew moved to the 3.0 line\\)"
check "downgrade: upgrade not marked" lacks "$out" "bash 5.3.15 → 5.3.20 (older version"
jq '.formulae[0].current_version = "3.15.2" | .formulae[0].installed_versions = ["3.15.2_1"]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
run
check "downgrade: revision only is not one" lacks "$out" "(older version"
jq '.formulae[0].current_version = "1.9.3b" | .formulae[0].installed_versions = ["1.9.3"]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
run
check "downgrade: 1.9.3 -> 1.9.3b is not one" lacks "$out" "(older version"
cp "$FIXTURES/brew-outdated.json" "$FIX/brew-outdated.json"

# colours
colored() { grep -qF "$(printf '\033[%sm%s\033[0m' "$1" "$2")" "$WORK/out"; }  # colored <sgr code> <text>
stripped() { sed $'s/\033\\[[0-9;]*m//g' "$WORK/out"; }  # the coloured output without its codes
MAC_OUTDATED_COLOR=always run
check "colour: forced escape sequence" grep -q $'\033\\[' "$WORK/out"
check "colour: outdated count yellow badge" colored "1;30;43" " 4 OUTDATED "
check "colour: outdated name bold" grep -q $'\033\\[1mghostty' "$WORK/out"
check "colour: new version bold yellow" grep -q $'\033\\[1;33m1\\.4\\.0' "$WORK/out"
check "colour: section bar" colored "1;97;48;5;237" "$(printf ' %-57s' 'brew · 4 outdated')"
check "colour: summary bar yellow when outdated" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;43m %-57s\033[0m' Summary)" "$WORK/out"
check "colour: no rule lines with colour" no_match "$(cat "$WORK/out")" "═══"
check "colour: new version not green" no_match "$(cat "$WORK/out")" $'\033\\[32m[0-9.]+\033'
check "colour: old version dim" grep -q $'\033\\[2m1\\.3\\.1' "$WORK/out"
check "colour: informational dim" grep -q $'\033\\[2mchecked during --install' "$WORK/out"
check "colour: open to update line yellow" grep -q $'\033\\[33mThese apps update themselves on start' "$WORK/out"
check "colour: to open yellow badge" colored "1;30;43" " 1 TO OPEN "
check "colour: install hint yellow" grep -q $'\033\\[33mbrew install --cask --force keepassxc' "$WORK/out"
check "colour: note dim" grep -q $'\033\\[2mbrew update failed' "$WORK/out"
check "colour: summary count yellow" grep -qE $'brew +\033\\[33m4\033' "$WORK/out"
check "colour: uv none installed green" grep -q $'\033\\[32mnone installed' "$WORK/out"
check "colour: extension version dim" grep -q $'\033\\[2m3\\.19\\.0' "$WORK/out"
NO_COLOR=1 run
check "colour: NO_COLOR none" no_match "$(cat "$WORK/out")" $'\033'
check "colour: NO_COLOR rule lines as before" grep -qxF "$(printf '═%.0s' {1..58})" "$WORK/out"
check "colour: NO_COLOR rows as before" has "$(cat "$WORK/out")" "^    ghostty +1\\.3\\.1 +→  1\\.4\\.0$"

# ── check mode: nothing outdated ─────────────────────────────────────────────
fixtures_current
rm -f "$HOME/.local/state/mac-outdated/last-check"
run
check "nothing outdated -> exit 0" equals "$rc" 0
check "nothing outdated: up to date" contains "$out" "everything up to date"
check "nothing outdated: progress" has "$out" "Microsoft AutoUpdate \\.+ up to date"
check "nothing outdated: no total" lacks "$out" "total"
check "nothing outdated: extensions still listed" has "$out" "^ johnpapa.vscode-peacock 4.5.1$"
check "nothing outdated: no install hint" lacks "$out" "next:"
check "nothing outdated: stamp written" test -f "$HOME/.local/state/mac-outdated/last-check"
MAC_OUTDATED_COLOR=always run
check "colour: up to date dim" grep -q $'\033\\[2mup to date' "$WORK/out"
check "colour: everything up to date green" grep -q $'\033\\[32meverything up to date' "$WORK/out"
check "colour: summary bar green when all up to date" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;42m %-57s\033[0m' Summary)" "$WORK/out"
make_app "Google Chrome" com.google.Chrome 150.0
run
check "nothing outdated: self-updating apps checked" has "$out" "^ Self-updating apps \\.+ 1 checked, all current$"
check "nothing outdated: current self-updating app not named" no_match "$out" "Google Chrome"
check "nothing outdated: no Open to update section" lacks "$out" "Open to update"
check "nothing outdated with self-updating apps: exit 0" equals "$rc" 0
check "nothing outdated with self-updating apps: everything up to date" contains "$out" "everything up to date"
MAC_OUTDATED_COLOR=always run
check "colour: all current green" grep -q $'\033\\[32m1 checked, all current' "$WORK/out"
rm -rf "$APPS/Google Chrome.app"
run
check "no self-updating app installed: up to date" has "$out" "^ Self-updating apps \\.+ up to date$"

# only an auto-updating cask and a stale record: brew itself is up to date
jq '.casks = [
  {name: "utm", installed_versions: ["4.7.5"], current_version: "5.0.8", pinned: false},
  {name: "discord", installed_versions: ["0.0.389"], current_version: "0.0.421", pinned: false}]' "$FIXTURES/brew-outdated-none.json" > "$FIX/brew-outdated.json"
make_app UTM com.utmapp.UTM 5.0.8
make_app Discord com.hammerandchisel.discord 0.0.420
run
check "open only: exit 1" equals "$rc" 1
check "open only: brew progress up to date" has "$out" "^ brew \\.+ up to date$"
check "open only: no brew section" lacks "$out" "brew · "
check "open only: stale note still shown" contains "$out" "utm: app already at 5.0.8 (brew's record is stale)"
check "open only: Discord to open" has "$(sed -n '/Open to update · 1/,/Summary/p' <<< "$out")" "Discord 0.0.420 → 0.0.421"
check "open only: summary row" has "$out" "^ open to update 1 open the app \\(updates on start\\)$"
check "open only: no brew row" no_match "$out" "^ brew [0-9]"
check "open only: stale not by hand" has "$out" "^ total 1 0 via --install · 1 by hand$"
check "open only: no install hint" lacks "$out" "next:"
MAC_OUTDATED_COLOR=always run
check "open only: brew up to date dim" grep -qE $'brew \\.+ \033\\[2mup to date' "$WORK/out"
cp "$FIX/brew-outdated-none.json" "$FIX/brew-outdated.json"
rm -rf "$APPS/UTM.app" "$APPS/Discord.app"

# a self-updating app reported by another source goes to Open to update too
printf '{"adamID":1,"bundleID":"org.mozilla.firefox","name":"Firefox","newVersion":"151.0","version":"150.0"}\n' > "$FIX/mas-outdated.json"
run
check "self-updating from another source: in Open to update" has "$(sed -n '/Open to update · 1/,/Summary/p' <<< "$out")" "Firefox 150.0 → 151.0"
check "self-updating from another source: not counted for its source" has "$out" "^ App Store \\.+ up to date$"
check "self-updating from another source: by hand" has "$out" "^ total 1 0 via --install · 1 by hand$"
: > "$FIX/mas-outdated.json"

# ── check mode: failed checks ────────────────────────────────────────────────
touch "$FIX/fail-brew-outdated"
rm -f "$HOME/.local/state/mac-outdated/last-check"
run
check "brew check failing: exit 1" equals "$rc" 1
check "brew check failing: progress" has "$out" "^ brew \\.+ check failed$"
check "brew check failing: summary row" has "$out" "^ brew ! check failed$"
check "brew check failing: total" has "$out" "^ total 0 1 check failed$"
check "brew check failing: not up to date" lacks "$out" "everything up to date"
check "brew check failing: no stamp" test ! -e "$HOME/.local/state/mac-outdated/last-check"
MAC_OUTDATED_COLOR=always run
check "brew check failing: red badge" grep -q $'\033\\[1;30;41m CHECK FAILED ' "$WORK/out"
check "brew check failing: summary bar red" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;41m %-57s\033[0m' Summary)" "$WORK/out"
rm -f "$FIX/fail-brew-outdated"

# offline: the App Store and macOS lists fail, the others still count
fixtures_outdated
touch "$FIX/fail-mas-outdated" "$FIX/fail-softwareupdate-list"
run
check "offline: exit 1" equals "$rc" 1
check "offline: App Store check failed" has "$out" "^ App Store \\.+ check failed$"
check "offline: macOS check failed" has "$out" "^ macOS \\.+ check failed$"
check "offline: macOS summary row" has "$out" "^ macOS ! check failed$"
check "offline: total" has "$out" "^ total 12 10 via --install · 2 by hand · 2 checks failed$"
check "offline: no stamp" test ! -e "$HOME/.local/state/mac-outdated/last-check"

# ── check mode: missing tools ────────────────────────────────────────────────
fixtures_outdated
SAVED_PATH=$PATH
mkdir -p "$WORK/empty"
ln -sf "$BIN/curl" "$BIN/sw_vers" "$WORK/empty/"
PATH="$WORK/empty:/usr/bin:/bin" MAC_OUTDATED_MAS="$WORK/none/mas" MAC_OUTDATED_MSUPDATE="$WORK/none/msupdate" MAC_OUTDATED_RUM="$WORK/none/rum" MAC_OUTDATED_SOFTWAREUPDATE="$WORK/none/softwareupdate" run
PATH=$SAVED_PATH
check "missing tools: no crash" equals "$rc" 1
check "missing brew: note" contains "$out" "skipped (brew not installed)"
check "missing mas: note" contains "$out" "skipped (mas not installed)"
check "missing msupdate: note" contains "$out" "skipped (msupdate not installed)"
check "missing RemoteUpdateManager: note" contains "$out" "skipped (RemoteUpdateManager not installed)"
check "missing softwareupdate: note" contains "$out" "skipped (softwareupdate not found)"
check "missing pipx: note" contains "$out" "skipped (pipx not installed)"
check "missing code: note" contains "$out" "skipped (code not found)"
check "missing brew: taps skipped" has "$out" "^ brew taps \\.+ skipped \\(brew not installed\\)$"
check "missing brew: vulnerabilities skipped" has "$out" "^ brew vulnerabilities \\.+ skipped \\(brew not installed\\)$"
check "missing brew: install scripts skipped" has "$out" "^ Install scripts \\.+ skipped \\(brew not installed\\)$"
check "missing uv: note" has "$out" "^ uv tools \\.+ skipped \\(uv not installed\\)$"
check "missing tools: sparkle still checked" contains "$out" "Fork 2.70.2 → 2.71.1"
check "missing brew: self-updating apps check failed" has "$out" "^ Self-updating apps \\.+ check failed$"
check "missing brew: self-updating apps summary row" has "$out" "^ Self-updating apps ! check failed$"

# ── check mode: casks found by app name in Homebrew's API cache ─────────────
# cask_cache <payload json>: the signed API file of current brew (internal/packages.*.jws.json)
cask_cache() {
  mkdir -p "$FIX/brew-cache/api/internal"
  jq -c '{payload: tojson, signatures: []}' <<< "$1" > "$FIX/brew-cache/api/internal/packages.arm64_test.jws.json"
}
CASKS='{"formulae": {}, "casks": {
  "bambu-studio": {"version": "02.08.02.61,20260820225108", "raw_artifacts": [[":app", ["BambuStudio.app"]], [":zap", {":trash": "~/x"}]]},
  "logi-options+": {"version": "2.9.9", "auto_updates": true, "raw_artifacts": [[":installer", {}], [":uninstall", {":delete": ["/Applications/logioptionsplus.app", "/Library/Logi"]}]]},
  "keepassxc": {"version": "2.8.0,2.8.0-1", "raw_artifacts": [[":app", ["KeePassXC.app"]]]},
  "foo-bar@beta": {"version": "9.0", "raw_artifacts": [[":app", ["Foo Bar.app"]]]},
  "foo-bar": {"version": "2.0", "raw_artifacts": [[":app", ["Foo Bar.app"]]]},
  "old-thing": {"version": "5.0", "disable_args": {":date": "2025-01-01"}, "raw_artifacts": [[":app", ["Old Thing.app"]]]},
  "self-app": {"version": "3.0", "auto_updates": true, "raw_artifacts": [[":app", ["SelfApp.app"]]]},
  "microsoft-word": {"version": "99.0", "raw_artifacts": [[":app", ["Microsoft Word.app"]]]},
  "telegram": {"version": "99.0", "raw_artifacts": [[":app", ["Telegram.app"]]]},
  "google-chrome": {"version": "999.0", "auto_updates": true, "raw_artifacts": [[":app", ["Google Chrome.app"]]]}
}}'
fixtures_outdated
cask_cache "$CASKS"
make_app BambuStudio com.bambulab.bambu-studio 02.07.01.57
make_app logioptionsplus com.logi.optionsplus 2.9.1
make_app "Foo Bar" com.example.foobar 1.0
make_app "Old Thing" com.example.oldthing 1.0
make_app SelfApp com.example.selfapp 3.0
run
check "cask cache: app name differs from the token" contains "$out" "BambuStudio 02.07.01.57 → 02.08.02.61"
check "cask cache: install hint with the real token" contains "$out" "brew install --cask --force bambu-studio"
check "cask cache: still finds same-name apps" contains "$out" "KeePassXC 2.7.9 → 2.8.0"
check "cask cache: app from uninstall delete, auto-updating -> Open to update" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "logioptionsplus 2.9.1 → 2.9.9"
check "cask cache: auto-updating app has no install hint" lacks "$out" "--force logi-options+"
check "cask cache: plain token preferred over @variant" contains "$out" "brew install --cask --force foo-bar"$'\n'
check "cask cache: @variant not used" lacks "$out" "foo-bar@beta"
check "cask cache: disabled cask ignored" lacks "$out" "Old Thing"
check "cask cache: current auto-updating app not listed" lacks "$out" "SelfApp"
check "cask cache: Microsoft app still excluded" lacks "$out" "--cask --force microsoft-word"
check "cask cache: App Store app still excluded" lacks "$out" "--cask --force telegram"
check "cask cache: self-updater still excluded" lacks "$out" "--cask --force google-chrome"
check "cask cache: no brew info per app" no_match "$(calls)" '^brew info --cask --json=v2 [^-]'
check "cask cache: progress" has "$out" "Apps without an updater \.+ 3 outdated$"
# older brew: api/cask.jws.json, payload is the cask array
rm -rf "$FIX/brew-cache"; mkdir -p "$FIX/brew-cache/api"
jq -nc --arg b bambu-studio --arg l logi-options+ '{payload: ([{token: $b, version: "02.08.02.61,2026", artifacts: [{app: ["BambuStudio.app"], target: "/Applications/BambuStudio.app"}]},
  {token: $l, version: "2.9.9", auto_updates: true, artifacts: [{uninstall: [{delete: "/Applications/logioptionsplus.app"}]}]}] | tojson)}' > "$FIX/brew-cache/api/cask.jws.json"
run
check "cask cache, old layout: app name differs from the token" contains "$out" "BambuStudio 02.07.01.57 → 02.08.02.61"
check "cask cache, old layout: uninstall delete" contains "$out" "logioptionsplus 2.9.1 → 2.9.9"
rm -rf "$FIX/brew-cache"
run
check "no cask cache: falls back to the app name" contains "$out" "KeePassXC 2.7.9 → 2.8.0"
check "no cask cache: name differing from the token not found" lacks "$out" "BambuStudio"

# Sparkle apps without SUFeedURL: the cask decides
fixtures_outdated
cask_cache '{"casks": {
  "vlc": {"version": "3.0.24", "auto_updates": true, "raw_artifacts": [[":app", ["VLC.app"]]]},
  "teamviewer": {"version": "15.82.6", "auto_updates": true, "raw_artifacts": [[":pkg", ["TeamViewer.pkg"]], [":uninstall", {":delete": ["/Applications/TeamViewer.app"]}]]},
  "plain-app": {"version": "2.0", "raw_artifacts": [[":app", ["Plain.app"]]]}
}}'
make_app VLC org.videolan.vlc 3.0.20 "" sparkle
make_app TeamViewer com.teamviewer.TeamViewer 15.83.3 "" sparkle
make_app Plain com.example.plain 1.0 "" sparkle
make_app NoFeed com.example.nofeed 1.0 "" sparkle
run
check "sparkle without feed: auto-updating cask -> Open to update" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "VLC 3.0.20 → 3.0.24"
check "sparkle without feed: app newer than the cask not listed" lacks "$out" "TeamViewer"
check "sparkle without feed: other cask, install hint" has "$(sed -n '/Sparkle apps ·/,/Open to update/p' <<< "$out")" "Plain 1.0 → 2.0"
check "sparkle without feed: hint text" contains "$out" "brew install --cask --force plain-app"
check "sparkle without feed: no cask, no line" lacks "$out" "NoFeed"
check "sparkle without feed: not under apps without an updater" no_match "$out" "Apps without an updater · "
check "sparkle without feed: open count" contains "$out" "Open to update · 2"
rm -rf "$FIX/brew-cache"
cask_like vlc VLC 3.0.24
jq '.casks[0].auto_updates = true' "$FIX/brew-info-vlc.json" > "$FIX/x" && mv "$FIX/x" "$FIX/brew-info-vlc.json"
run
check "sparkle without feed, no cache: cask named like the app" has "$(sed -n '/Open to update/,/Summary/p' <<< "$out")" "VLC 3.0.20 → 3.0.24"

# untrusted text: no field shift from "|", no escape bytes; only http(s) feeds fetched
fixtures_outdated
make_app "Fo|rk"$'\e'"[31m" com.example.pipe 2.70.2 https://example.com/pipe/appcast.xml sparkle
make_app Local com.example.local 1.0 file:///etc/passwd sparkle
run
check "untrusted text: | becomes /, no field shift" contains "$out" "Fo/rk[31m 2.70.2 → 2.71.1"
check "untrusted text: no escape byte" no_match "$(cat "$WORK/out")" $'\e'
check "file feed: not fetched" lacks "$(calls)" "file:///etc/passwd"
check "feed fetch: http(s) only" contains "$(calls)" "curl --proto =https,http"

# ── self-updating and managed apps: installed version vs the cask ───────────
# loosely <installed> <latest>: what the version comparison says
loosely() { /opt/homebrew/bin/bash -c 'source "$1"; if loosely_newer "$2" "$3"; then echo outdated; else echo current; fi' _ "$SCRIPT" "$1" "$2"; }
check "compare: Signal outdated" equals "$(loosely 8.35.0 8.36.0)" outdated
check "compare: Windows App outdated" equals "$(loosely 11.4.4 11.4.5)" outdated
check "compare: Brave Chromium prefix, same" equals "$(loosely 158.1.100.58 1.100.58.0,200.58)" current
check "compare: Brave, cask behind" equals "$(loosely 158.1.100.58 1.99.57)" current
check "compare: Brave, cask newer" equals "$(loosely 158.1.100.58 1.101.3.0,201.3)" outdated
check "compare: Office build stamp" equals "$(loosely 16.115.1 16.115.26111533)" current
check "compare: Office newer minor" equals "$(loosely 16.115.1 16.116.26120000)" outdated
check "compare: Zoom build in brackets" equals "$(loosely '7.2.5 (90525)' 7.2.5.90525)" current
check "compare: Docker build after comma" equals "$(loosely 4.99.0 4.99.0,245822)" current
check "compare: KeePassXC suffix after comma" equals "$(loosely 2.8.0 2.8.0,2.8.0-1)" current
check "compare: TeamViewer, cask behind" equals "$(loosely 15.83.3 15.82.6)" current
check "compare: short versions still differ" equals "$(loosely 1.2 2.0)" outdated

SELF_CASKS='{"casks": {
  "signal": {"version": "8.36.0", "auto_updates": true, "raw_artifacts": [[":app", ["Signal.app"]]]},
  "windows-app": {"version": "11.4.5", "raw_artifacts": [[":uninstall", {":pkgutil": "com.microsoft.rdc.macos"}], [":pkg", ["Windows_App_11.4.5_installer.pkg"]]]},
  "office-suite": {"version": "16.115.26110837", "raw_artifacts": [[":uninstall", {":delete": ["/Applications/Microsoft 365 Copilot Shim.app", "/Applications/Microsoft Defender.app", "/Applications/Microsoft Outlook.app"], ":pkgutil": ["com.microsoft.m365copilot.shim", "com.microsoft.wdav"]}]]},
  "steam": {"version": "6.1,1791918634", "auto_updates": true, "raw_artifacts": [[":app", ["Steam.app"]]]},
  "brave-browser": {"version": "1.100.58.0,200.58", "auto_updates": true, "raw_artifacts": [[":app", ["Brave Browser.app"]]]},
  "zoom": {"version": "7.2.5.90525", "auto_updates": true, "raw_artifacts": [[":pkg", ["zoomusInstallerFull.pkg"]], [":uninstall", {":delete": ["/Applications/zoom.us.app"]}]]},
  "docker-desktop": {"version": "4.99.0,245822", "auto_updates": true, "raw_artifacts": [[":app", ["Docker.app"]]]},
  "google-chrome": {"version": "150.0", "auto_updates": true, "raw_artifacts": [[":app", ["Google Chrome.app"]]]},
  "microsoft-word": {"version": "99.0", "auto_updates": true, "raw_artifacts": [[":app", ["Microsoft Word.app"]]]},
  "safari-thing": {"version": "99.0", "raw_artifacts": [[":app", ["Safari.app"]]]},
  "sparkly": {"version": "99.0", "raw_artifacts": [[":app", ["Sparkly.app"]]]}
}}'
fixtures_outdated
cask_cache "$SELF_CASKS"
make_app Signal org.whispersystems.signal-desktop 8.35.0
make_app "Windows App" com.microsoft.rdc.macos 11.4.4
make_app "Brave Browser" com.brave.Browser 158.1.100.58
make_app zoom.us us.zoom.xos "7.2.5 (90525)"
make_app Docker com.docker.docker 4.99.0
make_app "Microsoft Defender" com.microsoft.wdav 101.0
make_app "Microsoft 365 Copilot Shim" com.microsoft.m365copilot.shim 0.2602.0501
make_app "Microsoft Outlook" com.microsoft.Outlook 16.115.1
make_app Steam com.valvesoftware.steam 1.0
plutil -remove CFBundleShortVersionString "$APPS/Steam.app/Contents/Info.plist"
plutil -insert CFBundleVersion -string 6.1 "$APPS/Steam.app/Contents/Info.plist"
make_app Safari com.apple.Safari 26.0
make_app Sparkly com.microsoft.sparkly 1.0 "" sparkle
run
open_block=$(sed -n '/Open to update · /,/Summary/p' <<< "$out")
check "self: Signal to open" has "$open_block" "Signal 8.35.0 → 8.36.0"
check "self: MAU app missed by MAU to open" has "$open_block" "Windows App 11.4.4 → 11.4.5"
check "self: progress" has "$out" "^ Self-updating apps \\.+ 2 to open$"
check "self: Brave current" lacks "$out" "Brave Browser 158"
check "self: Zoom current" lacks "$out" "zoom.us 7.2.5"
check "self: Docker current" lacks "$out" "Docker 4.99.0"
check "self: Chrome current" no_match "$out" "Google Chrome"
check "self: current apps not in not-checkable line" no_match "$(grep 'not checkable' <<< "$out")" "Signal|Brave|zoom|Docker|Windows App"
check "self: no-cask managed app not checkable" has "$out" "not checkable \\(no upstream source\\):.*Microsoft Defender"
check "self: suite cask deleting many apps not used" has "$out" "not checkable \\(no upstream source\\):.*Microsoft 365 Copilot Shim"
check "self: suite cask version not shown" lacks "$out" "→ 16.115.26110837"
check "self: suite cask used for an app of the same major" no_match "$out" "Microsoft Outlook"
check "self: build version when no short version" no_match "$out" "Steam"
check "self: Apple apps left out" lacks "$out" "Safari"
check "self: Sparkle apps left to the Sparkle check" equals "$(grep -c 'Sparkly 1.0' <<< "$out")" 1
check "self: Word once, from MAU" equals "$(grep -c 'Microsoft Word 16.114.3' <<< "$out")" 1
check "self: summary counts them as open" has "$out" "^ open to update 3 open the app \\(updates on start\\)$"
check "self: no install hint for them" no_match "$out" "cask --force (signal|windows-app)"
check "self: no brew info per app" no_match "$(calls)" '^brew info --cask --json=v2 [^-]'
MAC_OUTDATED_COLOR=always run
check "self: outdated row name bold" grep -q $'\033\\[1mSignal' "$WORK/out"
check "self: not-checkable line dim" grep -q $'\033\\[2mnot checkable (no upstream source)' "$WORK/out"
# the cask list is read again after brew update
cask_cache "$(jq '.casks.signal.version = "8.35.0" | .casks["windows-app"].version = "11.4.4"' <<< "$SELF_CASKS")"
cp "$FIX/brew-cache/api/internal/packages.arm64_test.jws.json" "$FIX/stale.json"
jq -c '{payload: tojson, signatures: []}' <<< "$SELF_CASKS" > "$FIX/brew-update-cache.json"
run
check "self: cask list read after brew update" has "$(sed -n '/Open to update · /,/Summary/p' <<< "$out")" "Signal 8.35.0 → 8.36.0"
rm -f "$FIX/brew-update-cache.json"
cp "$FIX/stale.json" "$FIX/brew-cache/api/internal/packages.arm64_test.jws.json"
run
check "self: stale cask list, nothing to open" has "$out" "^ Self-updating apps \\.+ [0-9]+ checked, all current$"
# no API cache: brew info per app, like the other cask checks
rm -rf "$FIX/brew-cache"
cask_like signal Signal 8.36.0
run
check "self, no cache: brew info by app name" has "$(sed -n '/Open to update · /,/Summary/p' <<< "$out")" "Signal 8.35.0 → 8.36.0"

# ── waiting: apps Microsoft AutoUpdate or Jamf update ───────────────────────
WAIT_CASKS=$(jq '.casks += {
  "docker-desktop": {"version": "4.100.1", "auto_updates": true, "raw_artifacts": [[":app", ["Docker.app"]]]},
  "microsoft-teams": {"version": "2.0", "auto_updates": true, "raw_artifacts": [[":app", ["Microsoft Teams.app"]]]},
  "onedrive": {"version": "2.0", "auto_updates": true, "raw_artifacts": [[":app", ["OneDrive.app"]]]},
  "obsidian": {"version": "2.0", "auto_updates": true, "raw_artifacts": [[":app", ["Obsidian.app"]]]}
}' <<< "$SELF_CASKS")
# receipt <bundle id> <pkg file name>
receipt() {
  mkdir -p "$MAC_OUTDATED_RECEIPTS"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>PackageFileName</key><string>%s</string></dict></plist>\n' "$2" > "$MAC_OUTDATED_RECEIPTS/$1.plist"
}
# wait_setup: Signal and Windows App to open; Docker (Jamf install), Teams (MAU and Jamf), OneDrive (MAU), Obsidian (Jamf auto-update policy) waiting
wait_setup() {
  cask_cache "$WAIT_CASKS"
  make_app Signal org.whispersystems.signal-desktop 8.35.0
  make_app "Windows App" com.microsoft.rdc.macos 11.4.4
  make_app Docker com.docker.docker 4.99.0
  make_app "Microsoft Teams" com.microsoft.teams2 1.0
  make_app OneDrive com.microsoft.OneDrive 1.0
  make_app Obsidian md.obsidian 1.0
  rm -rf "$MAC_OUTDATED_RECEIPTS"
  receipt com.docker.docker DockerARM-4.99.0.pkg
  receipt com.microsoft.teams2 Microsoft_Teams_1.0.pkg
  printf '%s\n' "Fri Nov 20 10:01:41 host jamf[1]: Installing DockerARM-4.99.0.pkg..." \
    "Mon Nov 09 09:31:21 host jamf[2]: Installing Microsoft_Teams_1.0.pkg..." \
    "Mon Nov 16 09:08:31 host jamf[3]: Executing Policy Auto-update Obsidian" > "$MAC_OUTDATED_JAMF_LOG"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>Applications</key><dict>
<key>%s/Microsoft Teams.app</key><dict><key>Application ID</key><string>TEAMS10</string></dict>
<key>%s/OneDrive.app</key><dict><key>Application ID</key><string>ONDR18</string></dict>
</dict></dict></plist>\n' "$APPS" "$APPS" > "$MAC_OUTDATED_MAU_PREFS"
}
wait_clear() { rm -rf "$MAC_OUTDATED_RECEIPTS" "$MAC_OUTDATED_JAMF_LOG" "$MAC_OUTDATED_MAU_PREFS"; }
fixtures_outdated; wait_setup; wait_clear
run
base_total=$(grep -oE '^ total [0-9]+' <<< "$out" | grep -oE '[0-9]+$')
base_rc=$rc
check "wait: no channel files, all six to open" has "$out" "^ Self-updating apps \\.+ 6 to open$"
fixtures_outdated; wait_setup
run
open_block=$(sed -n '/Open to update · /,/Summary/p' <<< "$out")
check "wait: progress splits to open and waiting" has "$out" "^ Self-updating apps \\.+ 2 to open · 4 waiting$"
check "wait: section header counts" has "$out" "Open to update · 3 to open · 4 waiting"
check "wait: Jamf install" has "$open_block" "Docker 4\\.99\\.0 → 4\\.100\\.1 waiting for Jamf$"
check "wait: MAU and Jamf, MAU wins" has "$open_block" "Microsoft Teams 1\\.0 → 2\\.0 waiting for Microsoft AutoUpdate$"
check "wait: MAU" has "$open_block" "OneDrive 1\\.0 → 2\\.0 waiting for Microsoft AutoUpdate$"
check "wait: Jamf auto-update policy" has "$open_block" "Obsidian 1\\.0 → 2\\.0 waiting for Jamf$"
check "wait: no channel stays to open" has "$open_block" "Signal 8\\.35\\.0 → 8\\.36\\.0$"
check "wait: waiting rows after the ones to open" equals "$(grep -oE '^ (Signal|Windows App|Docker|Microsoft Teams|Obsidian|OneDrive) ' <<< "$open_block" | sed 's/^ //; s/ $//' | tr '\n' ,)" "Signal,Windows App,Docker,Microsoft Teams,Obsidian,OneDrive,"
check "wait: summary open row without them" has "$out" "^ open to update 3 open the app \\(updates on start\\)$"
check "wait: summary waiting row" has "$out" "^ waiting 4 Microsoft AutoUpdate or Jamf updates them$"
check "wait: not in the total" has "$out" "^ total $((base_total - 4)) "
check "wait: exit code unchanged" equals "$rc" "$base_rc"
MAC_OUTDATED_COLOR=always run
check "wait: hint dim" grep -q $'\033\\[2mwaiting for Jamf' "$WORK/out"
check "wait: progress waiting part dim" grep -q $'\033\\[1;30;43m 2 TO OPEN \033\\[0m\033\\[2m · 4 waiting' "$WORK/out"
rm -rf "$APPS/Signal.app" "$APPS/Windows App.app"
run
check "wait: only waiting, progress dim count" has "$out" "^ Self-updating apps \\.+ 4 waiting$"
wait_clear

# ── xxh remote binaries: VERSIONS of each store vs GitHub's latest release ──
fixtures_outdated
run
check "xxh: no store" has "$out" "^ xxh remote binaries \.+ none stored$"
check "xxh: no store, no GitHub lookup" lacks "$(calls)" "api.github.com"
gh_release() { mkdir -p "$FIX/gh"; printf '{"tag_name": "%s", "name": "x"}\n' "$2" > "$FIX/gh/$(tr / _ <<< "$1").json"; }
gh_release fish-shell/fish-shell 4.9.3
gh_release starship/starship v1.28.0
gh_release atuinsh/atuin v18.24.5
gh_release sharkdp/bat v0.26.1
gh_release fastfetch-cli/fastfetch 2.71.0
XXH="$HOME/.xxh/arch"
mkdir -p "$XXH/aarch64/bin" "$XXH/x86_64/bin" "$HOME/.xxh/arch.bak-1/x86_64"
VERSIONS='fish 4.9.3
starship 1.27.0
atuin 18.24.5
bat 0.26.1
fastfetch 2.70.0'
printf '%s\n' "$VERSIONS" > "$XXH/aarch64/VERSIONS"
printf '%s\n' "$VERSIONS" > "$XXH/x86_64/VERSIONS"
printf 'starship 1.0.0\n' > "$HOME/.xxh/arch.bak-1/x86_64/VERSIONS"
run
check "xxh: outdated tool" contains "$out" "starship 1.27.0 → 1.28.0"
check "xxh: tag without v" contains "$out" "fastfetch 2.70.0 → 2.71.0"
check "xxh: same version in both stores listed once" equals "$(grep -c 'starship 1.27.0' <<< "$out")" 1
check "xxh: current tool not listed" lacks "$out" "fish 4.9.3 →"
check "xxh: backup store ignored" lacks "$out" "starship 1.0.0"
check "xxh: progress" has "$out" "^ xxh remote binaries \.+ 2 outdated$"
check "xxh: section" contains "$out" "xxh remote binaries · 2 outdated"
check "xxh: section hint" contains "$out" "bump the pin in $REPO/terminal/remote-binaries.conf, then $REPO/terminal/install.sh --refresh-remote"
check "xxh: summary row" has "$out" "^ xxh remote binaries 2 $REPO/terminal/install.sh --refresh-remote$"
MAC_OUTDATED_REPO="$HOME/repo" run
check "xxh: repo under HOME shown with ~" has "$out" "^ xxh remote binaries 2 ~/repo/terminal/install.sh --refresh-remote$"
check "xxh: by hand, not via --install" has "$out" "total 18 14 via --install · 4 by hand"
check "xxh: GitHub latest release asked" contains "$(calls)" "https://api.github.com/repos/starship/starship/releases/latest"
MAC_OUTDATED_COLOR=always run
check "xxh: hint yellow" grep -q $'\033\\[33mbump the pin' "$WORK/out"
printf '%s\n' "$VERSIONS" | sed 's/^starship .*/starship 1.26.0/' > "$XXH/x86_64/VERSIONS"
run
check "xxh: stores differ, arch named" contains "$out" "starship (aarch64) 1.27.0 → 1.28.0"
check "xxh: stores differ, second arch" contains "$out" "starship (x86_64) 1.26.0 → 1.28.0"
check "xxh: stores agree on the other tools" contains "$out" "fastfetch 2.70.0 → 2.71.0"
rm "$XXH/x86_64/VERSIONS"
run
check "xxh: store without VERSIONS" contains "$out" "x86_64: versions not recorded: run $REPO/terminal/install.sh --refresh-remote"
check "xxh: store without VERSIONS, by hand" has "$out" "^ xxh remote binaries \.+ 2 outdated · 1 by hand$"
check "xxh: store without VERSIONS, summary row" has "$out" "^ xxh remote binaries by hand 1 $REPO/terminal/install.sh --refresh-remote$"
count_col() { awk -v re="$1" '$0 ~ re { print match($0, /[0-9]   [^ ]/); exit }' "$WORK/out"; }
check "summary: longest label keeps the columns aligned" test "$(count_col "binaries by hand")" = "$(count_col "^  total")"
mv "$FIX/gh/sharkdp_bat.json" "$FIX/gh-bat.json"
run
check "xxh: one lookup failing, a note for it" contains "$out" "bat: GitHub release lookup failed for sharkdp/bat (offline or rate limited)"
check "xxh: one lookup failing, others listed" contains "$out" "starship 1.27.0 → 1.28.0"
check "xxh: one lookup failing, no check failed" no_match "$out" "^ xxh remote binaries \.+ check failed$"
mv "$FIX/gh-bat.json" "$FIX/gh/sharkdp_bat.json"
touch "$FIX/fail-github"
run
check "xxh: GitHub API failing, release page used" contains "$out" "starship 1.27.0 → 1.28.0"
check "xxh: GitHub API failing, release page asked" contains "$(calls)" "https://github.com/starship/starship/releases/latest"
touch "$FIX/fail-github-web"
rm -f "$HOME/.local/state/mac-outdated/last-check"
run
check "xxh: GitHub failing, check failed" has "$out" "^ xxh remote binaries \.+ check failed$"
check "xxh: GitHub failing, summary row" has "$out" "^ xxh remote binaries ! check failed$"
check "xxh: GitHub failing, no stamp" test ! -e "$HOME/.local/state/mac-outdated/last-check"
rm -rf "$HOME/.xxh" "$FIX/fail-github" "$FIX/fail-github-web"

# ── brew taps: third-party taps nothing comes from, or without a commit in 2 years ──
fixtures_outdated
run
check "taps: none -> up to date" has "$out" "^ brew taps \.+ up to date$"
old_ct=$(( $(date +%s) - 3 * 365 * 86400 )) new_ct=$(( $(date +%s) - 86400 ))
old_day=$(date -r "$old_ct" +%Y-%m-%d)
printf 'arthurk/virt-manager\nasmvik/formulae\nfresh/tap\nnogit/tap\nhomebrew/core\nhomebrew/cask\n' > "$FIX/brew-tap.txt"
mkdir -p "$FIX/taps/arthurk/virt-manager" "$FIX/taps/asmvik/formulae" "$FIX/taps/fresh/tap/Formula" "$FIX/taps/nogit/tap" "$FIX/taps/homebrew/core"
touch "$FIX/taps/arthurk/virt-manager/virt-manager.rb" "$FIX/taps/asmvik/formulae/skhd.rb" "$FIX/taps/fresh/tap/Formula/tool.rb"
echo "$old_ct" > "$FIX/taps/arthurk/virt-manager/.ct"
echo "$new_ct" > "$FIX/taps/asmvik/formulae/.ct"
echo "$new_ct" > "$FIX/taps/fresh/tap/.ct"
echo "$old_ct" > "$FIX/taps/homebrew/core/.ct"
printf 'bash\nkoekeishiya/formulae/skhd\nfresh/tap/tool\nnogit/tap-other/x\n' > "$FIX/brew-list-full.txt"
run
check "taps: unused and old" contains "$out" "arthurk/virt-manager: nothing installed from it, no commit since $old_day: brew untap arthurk/virt-manager"
check "taps: installed under the tap's old owner counts as used" lacks "$out" "asmvik/formulae:"
check "taps: used and recent not listed" lacks "$out" "fresh/tap:"
check "taps: unused, no git date" contains "$out" "nogit/tap: nothing installed from it: brew untap nogit/tap"
check "taps: core and cask left out" lacks "$out" "homebrew/core"
check "taps: progress" has "$out" "^ brew taps \.+ 2 by hand$"
check "taps: section" contains "$out" "brew taps · 2 by hand"
check "taps: summary row" has "$out" "^ brew taps by hand 2 brew untap arthurk/virt-manager · brew untap nogit/tap$"
check "taps: total" has "$out" "total 18 14 via --install · 4 by hand"
check "taps: no formula loaded from a tap" no_match "$(calls)" "^brew (tap-info|info [^-])"
MAC_OUTDATED_COLOR=always run
check "taps: note yellow" grep -q $'\033\\[33marthurk/virt-manager: nothing installed' "$WORK/out"
printf 'fresh/tap\n' > "$FIX/brew-tap.txt"
echo "$old_ct" > "$FIX/taps/fresh/tap/.ct"
run
check "taps: used but old" contains "$out" "fresh/tap: no commit since $old_day: brew untap fresh/tap"
check "taps: used, not called unused" lacks "$out" "fresh/tap: nothing installed"
touch "$FIX/fail-brew-tap"
run
check "taps: brew tap failing" has "$out" "^ brew taps \.+ check failed$"
rm -rf "$FIX/taps" "$FIX/brew-tap.txt" "$FIX/brew-list-full.txt" "$FIX/fail-brew-tap"

# ── brew vulnerabilities: info only, never counted as outdated ──────────────
fixtures_current
run
check "vulns: none" has "$out" "^ brew vulnerabilities \.+ none known$"
check "vulns: none, no section" lacks "$out" "brew vulnerabilities ·"

cp "$FIX/vulns-findings.json" "$FIX/brew-vulns.json"
run
check "vulns: progress" has "$out" "^ brew vulnerabilities \.+ 2 notes$"
check "vulns: section" contains "$out" "brew vulnerabilities · 2 notes"
check "vulns: counts by severity, highest first" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown"
check "vulns: other package" contains "$out" "anotherlib 3.0: 1 low"
check "vulns: fixed by a formula patch left out" lacks "$out" "patchedlib"
check "vulns: details and blind spot" contains "$out" "details: brew vulns · 3 packages not scanned · not counted as outdated"
check "vulns: brew's exit 1 is not outdated" equals "$rc" 0
check "vulns: not in the total" contains "$out" "everything up to date"
check "vulns: no summary row" no_match "$out" "^ brew vulnerabilities [0-9?]"
check "vulns: no fix released, tagged" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown · no fix released yet"
check "vulns: both brew vulns calls" equals "$(grep -c '^brew vulns' "$CALLS")" 2
check "vulns: fix call" has "$(cat "$CALLS")" "^brew vulns --fix-available --json$"

cp "$FIXTURES/vulns-fix-some.json" "$FIX/brew-vulns-fix.json"
run
check "vulns: one fix released" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown · 1 has a fix released"
check "vulns: other package still open" contains "$out" "anotherlib 3.0: 1 low · no fix released yet"

cp "$FIXTURES/vulns-fix-more.json" "$FIX/brew-vulns-fix.json"
run
check "vulns: several fixes released" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown · 2 have a fix released"
check "vulns: all fixes released" contains "$out" "anotherlib 3.0: 1 low · fix released"
check "vulns: all fixed, no count" lacks "$out" "anotherlib 3.0: 1 low · 1 has"

rm -f "$FIX/brew-vulns-fix.json"; touch "$FIX/fail-brew-vulns-fix"
run
check "vulns: fix call failed, row kept" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown"
check "vulns: fix call failed, no tag" lacks "$out" "fix released"
check "vulns: fix call failed, details" contains "$out" "details: brew vulns · 3 packages not scanned · not counted as outdated · fix status unknown"
check "vulns: fix call failed, still notes" has "$out" "^ brew vulnerabilities \.+ 2 notes$"
check "vulns: fix call failed, exit 0" equals "$rc" 0
rm -f "$FIX/fail-brew-vulns-fix"

touch "$FIX/vulns-parallel-check"
run
check "vulns: both calls run in parallel" test ! -f "$FIX/vulns-sequential"
check "vulns: parallel run still tagged" contains "$out" "anotherlib 3.0: 1 low · no fix released yet"
rm -f "$FIX"/vulns-parallel-check "$FIX"/vulns-started-* "$FIX/vulns-sequential"

rm -f "$FIX/brew-vulns.json" "$HOME/.local/state/mac-outdated/last-check"
touch "$FIX/fail-brew-vulns"
run
check "vulns: no result, progress" has "$out" "^ brew vulnerabilities \.+ could not check$"
check "vulns: no result, summary row" has "$out" "^ brew vulnerabilities \? run brew vulns$"
check "vulns: no result, not a failed check" equals "$rc" 0
check "vulns: no result, stamp still written" test -f "$HOME/.local/state/mac-outdated/last-check"

# ── --install: the check-only sources as the last steps, the last-check stamp ──
STAMPF="$HOME/.local/state/mac-outdated/last-check"
fixtures_outdated; admin_setup admin 20; rm -f "$STAMPF"
run --install
check "install checks: after Apps to open, in order" equals "$(grep -E '^── (Apps to open|brew taps|brew vulnerabilities|Install scripts|xxh remote binaries)$' "$WORK/out")" "── Apps to open
── brew taps
── brew vulnerabilities
── Install scripts
── xxh remote binaries"
check "install checks: vulnerabilities after the brew upgrade" test "$(grep -n '^brew vulns' "$CALLS" | head -1 | cut -d: -f1)" -gt "$(grep -n '^brew upgrade' "$CALLS" | tail -1 | cut -d: -f1)"
check "install checks: taps up to date" has "$out" "^ brew taps \.+ up to date$"
check "install checks: vulns none known" has "$out" "^ brew vulnerabilities \.+ none known$"
check "install checks: scripts up to date" has "$out" "^ Install scripts \.+ up to date$"
check "install checks: xxh none stored" has "$out" "^ xxh remote binaries \.+ none stored$"
check "install checks: summary rows" has "$out" "^ xxh remote binaries none stored$"
check "install checks: counted as checked" has "$out" "total 8 installed · 4 checked"
check "install checks: nothing failed" contains "$out" "✓ nothing failed"
check "install checks: exit 0" equals "$rc" 0
check "install stamp: written when nothing failed" grep -qE '^[0-9]{10}$' "$STAMPF"
check "install stamp: is now" test "$(( $(date +%s) - $(cat "$STAMPF" 2>/dev/null || echo 0) ))" -le 5

fixtures_outdated; admin_setup admin 20; rm -f "$STAMPF"
gh_release fish-shell/fish-shell 4.9.3; gh_release starship/starship v1.28.0; gh_release atuinsh/atuin v18.24.5; gh_release sharkdp/bat v0.26.1; gh_release fastfetch-cli/fastfetch 2.71.0
mkdir -p "$HOME/.xxh/arch/aarch64/bin"; printf '%s\n' "$VERSIONS" > "$HOME/.xxh/arch/aarch64/VERSIONS"
printf 'nogit/tap\nhomebrew/core\n' > "$FIX/brew-tap.txt"; mkdir -p "$FIX/taps/nogit/tap"
cp "$FIX/vulns-findings.json" "$FIX/brew-vulns.json"
run --install
check "install findings: xxh progress" has "$out" "^ xxh remote binaries \.+ 2 outdated$"
check "install findings: xxh rows in the step" contains "$(sed -n '/^── xxh remote binaries$/,/^ *xxh remote binaries \.\.*/p' <<< "$out")" "starship 1.27.0 → 1.28.0"
check "install findings: xxh hint in the step" contains "$out" "$(printf '%s' "bump the pin in $REPO/terminal/remote-binaries.conf, then $REPO/terminal/install.sh --refresh-remote")"
check "install findings: xxh by hand" contains "$(sed -n '/By hand/,$p' <<< "$out")" "xxh remote binaries: 2 outdated: $REPO/terminal/install.sh --refresh-remote"
check "install findings: taps progress" has "$out" "^ brew taps \.+ 1 by hand$"
check "install findings: taps note in the step" contains "$out" "nogit/tap: nothing installed from it: brew untap nogit/tap"
check "install findings: taps by hand" contains "$(sed -n '/By hand/,$p' <<< "$out")" "brew taps: 1 by hand: brew untap nogit/tap"
check "install findings: vulns progress" has "$out" "^ brew vulnerabilities \.+ 2 notes$"
check "install findings: vulns note in the step" contains "$out" "libexample 1.2.2: 2 high, 1 medium, 1 unknown"
check "install findings: vulns not by hand" lacks "$(sed -n '/By hand/,$p' <<< "$out")" "brew vulnerabilities"
check "install findings: not a failure" contains "$out" "✓ nothing failed"
check "install findings: exit 0" equals "$rc" 0
check "install findings: stamp written" test -f "$STAMPF"

rm -f "$STAMPF" "$FIX/brew-vulns.json"; touch "$FIX/fail-github" "$FIX/fail-github-web"
run --install
check "install check failing: progress" has "$out" "^ xxh remote binaries \.+ check failed"
check "install check failing: in the failed line" contains "$out" "xxh remote binaries (check failed)"
check "install check failing: exit 1" equals "$rc" 1
check "install check failing: no stamp" test ! -e "$STAMPF"
rm -rf "$HOME/.xxh" "$FIX/fail-github" "$FIX/fail-github-web" "$FIX/taps" "$FIX/brew-tap.txt"

fixtures_outdated; admin_setup admin 20; rm -f "$STAMPF"
echo 2 > "$FIX/privileges-expire-after"; run --install; rm -f "$FIX/privileges-expire-after"
check "install stamp: admin ran out, exit 1" equals "$rc" 1
check "install stamp: admin ran out, no stamp" test ! -e "$STAMPF"
touch "$FIX/interrupt-script"; run --install; rm -f "$FIX/interrupt-script"
check "install stamp: Ctrl-C, exit 130" equals "$rc" 130
check "install stamp: Ctrl-C, no stamp" test ! -e "$STAMPF"
touch "$FIX/fail-softwareupdate"; run --install; rm -f "$FIX/fail-softwareupdate"
check "install stamp: a step failed, no stamp" test ! -e "$STAMPF"

# ── third-party tap formulae: held for review, never upgraded by --install ──
held_setup() {
  fixtures_current
  jq -n '{formulae: [
      {name: "aom", installed_versions: ["3.15.2"], current_version: "3.15.3", pinned: false},
      {name: "yabai", installed_versions: ["7.1.25"], current_version: "7.1.26", pinned: false},
      {name: "asmvik/formulae/skhd", installed_versions: ["0.3.9_1"], current_version: "0.3.10", pinned: false}
    ], casks: []}' > "$FIX/brew-outdated.json"
  printf '%s\n' aom koekeishiya/formulae/yabai asmvik/formulae/skhd > "$FIX/brew-list-full.txt"
  jq -n '{formulae: [{homepage: "https://github.com/asmvik/yabai", urls: {stable: {url: "https://github.com/asmvik/yabai/releases/download/v7.1.26/yabai-v7.1.26.tar.gz"}}}]}' > "$FIX/brew-info-yabai.json"
  jq -n '{formulae: [{homepage: "https://github.com/asmvik/skhd", urls: {stable: {url: "https://github.com/asmvik/skhd/archive/v0.3.10.zip"}}}]}' > "$FIX/brew-info-skhd.json"
  date -u -v-3d +%Y-%m-%dT%H:%M:%SZ > "$FIX/gh-commit-date"
}
held_setup
run
check "held: core formula still outdated" has "$out" "aom 3.15.2 → 3.15.3"
check "held: progress" has "$out" "^ brew \.+ 1 outdated · 2 by hand$"
check "held: versions" contains "$out" "yabai 7.1.25 → 7.1.26"
check "held: young release" contains "$out" "released 3 days ago, wait 11 more days"
check "held: change link from a release url" contains "$out" "https://github.com/asmvik/yabai/compare/v7.1.25...v7.1.26"
check "held: change link from an archive url, revision dropped" contains "$out" "https://github.com/asmvik/skhd/compare/v0.3.9...v0.3.10"
check "held: upgrade command" contains "$out" "then: brew upgrade yabai"
check "held: total" contains "$out" "total 3 1 via --install · 2 by hand"
check "held: exit 1" equals "$rc" 1

date -u -v-20d +%Y-%m-%dT%H:%M:%SZ > "$FIX/gh-commit-date"
run
check "held: old release" contains "$out" "released 20 days ago"
check "held: old release, no wait" lacks "$out" "more days"

rm -f "$FIX/gh-commit-date"
run
check "held: GitHub unreachable" contains "$out" "release date unknown"
check "held: GitHub unreachable, still a link" contains "$out" "compare/v7.1.25...v7.1.26"

jq -n '{formulae: [{homepage: "https://example.org/tool", urls: {stable: {url: "https://example.org/tool-7.1.26.tar.gz"}}}]}' > "$FIX/brew-info-yabai.json"
run
check "held: not on GitHub, homepage" contains "$out" "changes: https://example.org/tool"

rm -f "$FIX/brew-info-yabai.json"
run
check "held: no formula info, still held" contains "$out" "yabai 7.1.25 → 7.1.26"
check "held: no formula info, no link" contains "$out" "changes: unknown"

held_setup
admin_setup admin 20
run --install
check "held install: core formula upgraded by name" contains "$(calls)" "brew upgrade --formula aom"
check "held install: tap formulae not upgraded" no_match "$(calls)" "^brew upgrade .*(yabai|skhd)"
check "held install: says so" contains "$out" "yabai: third-party tap, held for review"

held_setup
admin_setup admin 20
jq '.formulae |= map(select(.name != "aom"))' "$FIX/brew-outdated.json" > "$FIX/o.json" && mv "$FIX/o.json" "$FIX/brew-outdated.json"
run --install
check "held install: only held, no formula upgrade" no_match "$(calls)" "^brew upgrade --formula"

held_setup
admin_setup admin 20
touch "$FIX/fail-brew-outdated"
run --install
check "held install: list unknown, nothing upgraded" no_match "$(calls)" "^brew upgrade --formula"
check "held install: list unknown, step failed" equals "$rc" 1

# ── install scripts in the repo naming a tap that is not tapped ─────────────
fixtures_outdated
run
check "scripts: nothing found -> up to date" has "$out" "^ Install scripts \.+ up to date$"
mkdir -p "$REPO/a" "$REPO/b" "$REPO/c/tests" "$REPO/d/fixtures" "$REPO/e" "$REPO/.git"
printf '#!/bin/sh\nfor p in yabai skhd; do\n  brew install "koekeishiya/formulae/$p"\ndone\n' > "$REPO/a/install.sh"
printf '#!/bin/sh\nbrew tap asmvik/formulae\nbrew install asmvik/formulae/yabai\n' > "$REPO/b/setup.sh"
printf 'brew install evil/tap/x\n' > "$REPO/c/tests/x.sh"
printf 'brew install fixture/tap/x\n' > "$REPO/d/fixtures/install.sh"
printf 'brew install --cask other/tap/thing 2>/dev/null\n' > "$REPO/d/install-tools"
printf 'brew install z/y/x\n' > "$REPO/d/README.md"
printf 'brew install foo 2>/dev/null && cp a/b c\n  # brew install commented/out/x\nbrew tap Homebrew/cask-fonts\n' > "$REPO/e/run.sh"
printf 'brew install git/hook/x\n' > "$REPO/.git/x.sh"
printf 'asmvik/formulae\n' > "$FIX/brew-tap.txt"
printf 'asmvik/formulae/yabai\n' > "$FIX/brew-list-full.txt"
run
check "scripts: untapped tap in a quoted install" contains "$out" "a/install.sh names tap koekeishiya/formulae, which is not tapped: fix the script"
check "scripts: install* file, after an option" contains "$out" "d/install-tools names tap other/tap, which is not tapped: fix the script"
check "scripts: tapped tap not listed" lacks "$out" "asmvik/formulae, which"
check "scripts: tests skipped" lacks "$out" "evil/tap"
check "scripts: fixtures skipped" lacks "$out" "fixture/tap"
check "scripts: only scripts scanned" lacks "$out" "z/y"
check "scripts: paths after && not taps" lacks "$out" "names tap a/b"
check "scripts: comments skipped" lacks "$out" "commented/out"
check "scripts: homebrew taps skipped" lacks "$out" "names tap homebrew"
check "scripts: .git skipped" lacks "$out" "git/hook"
check "scripts: progress" has "$out" "^ Install scripts \.+ 2 by hand$"
check "scripts: summary row" has "$out" "^ Install scripts by hand 2 fix the script$"
check "scripts: total" has "$out" "total 18 14 via --install · 4 by hand"
printf 'asmvik/formulae\nkoekeishiya/formulae\nother/tap\n' > "$FIX/brew-tap.txt"
run
check "scripts: all tapped -> up to date" has "$out" "^ Install scripts \.+ up to date$"
MAC_OUTDATED_REPO="$WORK/no-repo" run
check "scripts: repo not found" has "$out" "^ Install scripts \.+ repo not found$"
rm -rf "$REPO" "$FIX/brew-tap.txt" "$FIX/brew-list-full.txt"; mkdir -p "$REPO"
# a file name that perl's 2-arg open would run as a command
printf 'brew install evil/tap/x\n' > "$REPO/install x; touch \"\$PWNED\" |"
PWNED="$WORK/pwned" run
check "scripts: file name never run as a command" test ! -e "$WORK/pwned"
check "scripts: odd file name still read" contains "$out" "names tap evil/tap, which is not tapped"
rm -rf "$REPO" "$WORK/pwned"; mkdir -p "$REPO"

# ── uv tools ────────────────────────────────────────────────────────────────
fixtures_outdated
printf 'cowsay v5.0 [latest: 6.1]\n- cowsay\npyfiglet v1.0.4\n- pyfiglet\n' > "$FIX/uv-tool-list.txt"
run
check "uv: outdated tool" contains "$out" "cowsay 5.0 → 6.1"
check "uv: current tool not listed" lacks "$out" "pyfiglet 1.0.4 →"
check "uv: entry points not listed" lacks "$out" "- cowsay"
check "uv: asks for the latest versions" contains "$(calls)" "uv tool list --outdated"
check "uv: progress" has "$out" "^ uv tools \.+ 1 outdated$"
check "uv: section" contains "$out" "uv tools · 1 outdated"
check "uv: summary row" has "$out" "^ uv tools 1 mac-outdated --install$"
check "uv: via --install" has "$out" "total 17 15 via --install · 2 by hand"
printf 'pyfiglet v1.0.4\n- pyfiglet\n' > "$FIX/uv-tool-list.txt"
run
check "uv: all current" has "$out" "^ uv tools \.+ up to date$"
touch "$FIX/fail-uv"
run
check "uv: list failing" has "$out" "^ uv tools \.+ check failed$"
rm -f "$FIX/fail-uv" "$FIX/uv-tool-list.txt"

# ── test hooks: path overrides only with MAC_OUTDATED_TEST=1 ─────────────────
paths() { /opt/homebrew/bin/bash -c 'source "$1"; printf "%s\n" "$PRIVILEGESCLI" "$MSUPDATE" "$RUM" "$APP_DIRS"' _ "$SCRIPT"; }
check "hooks: overrides used in tests" equals "$(paths)" "$BIN/PrivilegesCLI
$BIN/msupdate
$BIN/RemoteUpdateManager
$APPS"
check "hooks: overrides ignored without MAC_OUTDATED_TEST=1" equals "$(MAC_OUTDATED_TEST='' paths)" "/Applications/Privileges.app/Contents/MacOS/PrivilegesCLI
/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app/Contents/MacOS/msupdate
/usr/local/bin/RemoteUpdateManager
/Applications:$HOME/Applications"
check "hooks: repo override used in tests" equals "$(/opt/homebrew/bin/bash -c 'source "$1"; echo "$REPO_ROOT"' _ "$SCRIPT")" "$REPO"
mkdir -p "$WORK/linked"; ln -sf "$SCRIPT" "$WORK/linked/mac-outdated"
check "hooks: repo root from the script's real path" equals "$(MAC_OUTDATED_TEST='' /opt/homebrew/bin/bash -c 'source "$1"; echo "$REPO_ROOT"' _ "$WORK/linked/mac-outdated")" "$(cd "$HERE/../.." && pwd -P)"
roots() { /opt/homebrew/bin/bash -c 'source "$1"; printf "%s\n" "$SUDO" "$SOFTWAREUPDATE" "$RUM" "$SCRIPT_CMD"' _ "$SCRIPT"; }
check "hooks: sudo-run overrides used with a stub sudo" equals "$(roots)" "$BIN/sudo
$BIN/softwareupdate
$BIN/RemoteUpdateManager
$BIN/script"
check "hooks: sudo-run overrides ignored with the real sudo" equals "$(MAC_OUTDATED_SUDO='' MAC_OUTDATED_RUM="$BIN/evil" roots)" "/usr/bin/sudo
/usr/sbin/softwareupdate
/usr/local/bin/RemoteUpdateManager
/usr/bin/script"
check "hooks: sudo-run overrides ignored with /usr/bin/sudo named" equals "$(MAC_OUTDATED_SUDO=/usr/bin/sudo roots | sed -n 2,4p)" "/usr/sbin/softwareupdate
/usr/local/bin/RemoteUpdateManager
/usr/bin/script"
check "hooks: sourcing runs nothing" equals "$(: > "$CALLS"; paths >/dev/null; calls)" ""

# ── usage ────────────────────────────────────────────────────────────────────
run --help
check "--help: exit 0" equals "$rc" 0
check "--help: usage" contains "$out" "usage: mac-outdated [--install]"
check "--help: lists -h" contains "$out" "-h, --help"
check "--help: examples" contains "$out" "examples:"
run --version
check "--version: exit 0" equals "$rc" 0
check "--version: prints the VERSION file" equals "$out" "mac-outdated $(cat "$HERE/../VERSION")"
run --help
check "help: version on the first line" has "$out" "^mac-outdated $(cat "$HERE/../VERSION")"
mkdir -p "$WORK/nover"; cp "$SCRIPT" "$WORK/nover/mac-outdated"
"$WORK/nover/mac-outdated" --version > "$WORK/out" 2>&1
check "--version without VERSION file: ?" equals "$(cat "$WORK/out")" "mac-outdated ?"
run -h
check "-h: usage" contains "$out" "usage: mac-outdated [--install]"
run --bogus
check "unknown option: exit 2" equals "$rc" 2

# ── completion ───────────────────────────────────────────────────────────────
COMPLETION="$HERE/../completions/mac-outdated.fish"
run --help
for flag in $(grep -oE -- '--[a-z-]+' <<< "$out" | sort -u); do
  check "completion: covers $flag" grep -q -- "-l ${flag#--}" "$COMPLETION"
done
FISH="$(PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" command -v fish)"
if [ -n "$FISH" ]; then
  complete_line() { "$FISH" --no-config -c "source '$COMPLETION'; complete -C '$1'" | cut -f1 | tr '\n' ' '; }
  check "completion: --version" contains "$(cat "$HERE/../completions/mac-outdated.fish")" "-l version"
  check "completion: first word offers --install, --help, --version" equals "$(complete_line 'mac-outdated --')" "--help --install --version "
  check "completion: flags offered without typing a dash" equals "$(complete_line 'mac-outdated ')" "--help --install --version "
  check "completion: nothing after a flag" equals "$(complete_line 'mac-outdated --install --')" ""
fi
HOME="$WORK/inst-home" "$HERE/../install.sh" > /dev/null 2>&1
check "install: links the completion" equals "$(readlink "$WORK/inst-home/.config/fish/completions/mac-outdated.fish")" "$(cd "$HERE/.." && pwd)/completions/mac-outdated.fish"

# ── install ──────────────────────────────────────────────────────────────────
fixtures_outdated
admin_setup standard 0
run --install
check "not admin: exit 2" equals "$rc" 2
check "not admin: message" contains "$out" "Click Privileges (lock icon in the menu bar), then rerun mac-outdated --install"
check "not admin: nothing run" equals "$(install_calls)" ""

printf 'User jane has standard user privileges\nStandard user privileges have been assigned by your administrator\n' > "$FIX/privileges-status.txt"
run --install
check "standard assigned by administrator: exit 2" equals "$rc" 2
check "standard assigned by administrator: nothing run" equals "$(install_calls)" ""
check "standard assigned by administrator: not admin" contains "$out" "Click Privileges (lock icon in the menu bar)"

printf 'Administrator privileges have been assigned\n' > "$FIX/privileges-status.txt"
run_input y --install
check "managed admin wording: counts as admin" equals "$rc" 0
check "managed admin wording: asks for unknown time" contains "$out" "admin time left unknown"

admin_setup admin 20
run --install
expected="sudo -v
sudo RemoteUpdateManager --action=install
RemoteUpdateManager --action=install
sudo mas upgrade 497799835 1747648890
mas upgrade 497799835 1747648890
brew update
brew upgrade --formula aom bash btop
brew upgrade --cask ghostty
msupdate --install --wait 600
pipx upgrade-all
uv tool upgrade --all
code --update-extensions
sudo softwareupdate --install Command Line Tools for Xcode-27.2
softwareupdate --install Command Line Tools for Xcode-27.2
sudo softwareupdate --download macOS Golden Gate 27.2.1-27C123
softwareupdate --download macOS Golden Gate 27.2.1-27C123"
check "admin 20 min: exit 0" equals "$rc" 0
check "admin 20 min: sudo -v once, short sudo steps first, macOS last" equals "$(install_calls)" "$expected"
check "admin 20 min: admin re-checked before each sudo step" equals "$(grep -c '^PrivilegesCLI --status' "$CALLS")" 4
check "admin 20 min: no password-once promise" lacks "$out" "password once"
check "admin 20 min: sudo hint" contains "$out" "sudo asks again before a step when the last sudo was over a minute ago; the macOS step asks for your sudo password and then the owner password (both your login password)"
check "admin 20 min: restart to install shown" contains "$out" "downloaded, restart to install"
check "admin 20 min: summary" has "$out" "pipx \\.+ installed"
check "admin 20 min: header" has "$out" "^mac-outdated v$(cat "$HERE/../VERSION") --install · [0-9-]+ [0-9:]+"
check "admin 20 min: subheader per source" contains "$out" "── brew"
check "admin 20 min: summary section" contains "$out" "Summary"
check "admin 20 min: summary total" has "$out" "total 8 installed"
check "admin 20 min: tool output indented" has "$out" "^ +==> Upgrading 1 outdated package"
check "admin 20 min: carriage return becomes a new indented line" has "$out" "^ +100%"
check "admin 20 min: no carriage returns in install output" no_match "$(cat "$WORK/out")" $'\r'
check "admin 20 min: softwareupdate runs on the terminal, not through a pipe" grep -q '^Restart is required to complete installation' "$WORK/out"
check "admin 20 min: softwareupdate --list before and after installing" equals "$(grep -E '^softwareupdate --(list|install)' "$CALLS" | cut -d' ' -f2)" "--list
--install
--list"
check "admin: time read from PrivilegesCLI --status" contains "$(calls)" 'PrivilegesCLI --status'
log=$(logpath)
check "install log: named install" has "$log" "[0-9]{6}(-[0-9]+)?-install\\.log$"
check "install log: softwareupdate output captured" contains "$(cat "$log" 2>/dev/null)" "Restart is required to complete installation"
check "install log: has the summary" has "$(cat "$log" 2>/dev/null)" "total +8 installed"
check "install log: log line last on the terminal" has "$(tail -n 1 "$WORK/out")" "^log: "
check "install log: softwareupdate --list before and after" has "$(grep -c 'softwareupdate --list \(before\|after\):' "$log")" '^2$'

fixtures_outdated; admin_setup admin 20
run --install
check "macOS: through script, sudo and softwareupdate by absolute path" has "$(calls)" "^script -q .* $BIN/sudo $BIN/softwareupdate --install Command Line Tools for Xcode-27.2$"
check "macOS: restart update only downloaded, through script" has "$(calls)" "^script -q .* $BIN/sudo $BIN/softwareupdate --download macOS Golden Gate 27.2.1-27C123$"
check "macOS: restart update never installed" no_match "$(calls)" "softwareupdate --install .*macOS Golden Gate"
check "macOS: no --all" no_match "$(calls)" "softwareupdate .*--all"
check "macOS: --list before/after only in the log" lacks "$out" "softwareupdate --list before:"
check "macOS: softwareupdate output on the terminal once" equals "$(grep -c 'Restart is required' "$WORK/out")" 1
check "macOS: installed and downloaded" has "$out" "macOS \.+ installed · downloaded, restart to install$"
check "macOS: installed and downloaded -> exit 0" equals "$rc" 0
check "macOS: downloaded -> by hand at the bottom" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "  macOS Golden Gate 27.2.1: $HAND"
check "macOS: downloaded -> nothing failed" contains "$out" "✓ nothing failed"

fixtures_outdated; admin_setup admin 20
touch "$FIX/fail-softwareupdate-download"; run --install; rm -f "$FIX/fail-softwareupdate-download"
check "macOS: download failing -> failed (exit 1)" has "$out" "macOS \.+ failed \(exit 1\)$"
check "macOS: download failing -> exit 1" equals "$rc" 1
check "macOS: download failing -> nothing remembered" test ! -e "$STAGED"
check "macOS: download failing -> no restart line" lacks "$out" "restart the Mac"

fixtures_outdated; admin_setup admin 20
{ head -4 "$FIXTURES/softwareupdate-list.txt"; sed -n 7,8p "$FIXTURES/softwareupdate-list.txt"; } > "$FIX/softwareupdate-list.txt"
cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-after.txt"; run --install; rm -f "$FIX/softwareupdate-after.txt"
check "macOS: no restart update, gone after install -> installed" has "$out" "macOS \.+ installed$"
check "macOS: no restart update -> no download" no_match "$(calls)" "softwareupdate --download"
check "macOS: gone after install -> exit 0" equals "$rc" 0

fixtures_outdated; admin_setup admin 20
touch "$FIX/fail-softwareupdate"; run --install; rm -f "$FIX/fail-softwareupdate"
check "macOS: exit 1 -> failed (exit 1)" has "$out" "macOS \.+ failed \(exit 1\)"
check "macOS: exit 1 -> no second --list" equals "$(grep -c '^softwareupdate --list' "$CALLS")" 1

fixtures_outdated; admin_setup admin 20
touch "$FIX/fail-softwareupdate-list-after"; run --install; rm -f "$FIX/fail-softwareupdate-list-after" "$FIX/fail-softwareupdate-list"
check "macOS: --list failing after install -> not verified" has "$out" "macOS \.+ installed \(not verified: softwareupdate --list failed\)"
check "macOS: --list failing after install -> exit 0" equals "$rc" 0

fixtures_outdated; admin_setup admin 20
touch "$FIX/interrupt-script"; run --install; rm -f "$FIX/interrupt-script"
check "macOS: Ctrl-C in script -> interrupted" has "$out" "macOS \\.+ interrupted$"
check "macOS: Ctrl-C in script -> exit 130" equals "$rc" 130
check "macOS: Ctrl-C in script -> summary" contains "$out" "Summary"
check "macOS: Ctrl-C in script -> no second --list" equals "$(grep -c '^softwareupdate --list' "$CALLS")" 1

fixtures_outdated; admin_setup admin 20
echo 1 > "$FIX/interrupt-script"; run --install; rm -f "$FIX/interrupt-script"
check "macOS: Ctrl-C at the sudo prompt (exit 1) -> interrupted" has "$out" "macOS \\.+ interrupted$"
check "macOS: Ctrl-C at the sudo prompt (exit 1) -> exit 130" equals "$rc" 130

fixtures_outdated; admin_setup admin 20
touch "$FIX/script-eof"; run --install; rm -f "$FIX/script-eof"
check "macOS: ^D and backspaces not in the log" no_match "$(cat "$(logpath)")" $'\\^D|\x08|\x04'

# text typed ahead of the password prompt (echoed by the pty) never reaches the log
fixtures_outdated; admin_setup admin 20
printf 'hunter2\nPassword:hunter2\nSoftware Update Tool\nFinding available software\nDownloading macOS Golden Gate 27.2.1\nhunter2Password:\nDownloaded: macOS Golden Gate 27.2.1\nhunter2\n' > "$FIX/softwareupdate-install-output.txt"
run --install
log=$(cat "$(logpath)")
check "typed ahead: not in the log" lacks "$log" "hunter2"
check "typed ahead: password prompt logged bare" has "$log" "^Password:$"
check "typed ahead: softwareupdate lines logged" contains "$log" "Downloaded: macOS Golden Gate 27.2.1"
check "typed ahead: result unchanged" has "$out" "macOS \\.+ installed · downloaded, restart to install$"
fixtures_outdated; admin_setup admin 20
printf 'Software Update Toolhunter2\nFinding available software\nDownloading macOS 27.2.1: 45%%hunter2\nDownloading macOS 27.2.1: 100.00%%\nDownloading macOS 27.2.1\nDone.\nRestart is required to complete installationhunter2\nRestart is required to complete installation.\n' > "$FIX/softwareupdate-install-output.txt"
run --install
log=$(cat "$(logpath)")
check "typed ahead on a known line: not in the log" lacks "$log" "hunter2"
check "typed ahead on a known line: exact lines still logged" equals "$(sed -n '/softwareupdate --install output:/,/softwareupdate --download output:/p' <<< "$log" | sed '1d;$d')" "Finding available software
Downloading macOS 27.2.1: 100.00%
Downloading macOS 27.2.1
Done.
Restart is required to complete installation."

fixtures_outdated; admin_setup admin 20
rm -f "$FIX/softwareupdate-after.txt"
MAC_OUTDATED_STDIN_TTY='' run --install
check "macOS: stdin not a terminal -> no script" no_match "$(calls)" '^script '
check "macOS: stdin not a terminal -> plain sudo" has "$(calls)" '^sudo softwareupdate --install Command Line Tools for Xcode-27.2$'
check "macOS: stdin not a terminal, still offered -> not verified" has "$out" "macOS \\.+ not verified \\(still offered, no terminal: restart if macOS asks, else rerun in a terminal\\)$"
check "macOS: stdin not a terminal, still offered -> exit 1" equals "$rc" 1
check "macOS: stdin not a terminal, still offered -> counted as failed" has "$out" "total 7 installed · 4 checked · 1 failed"

fixtures_outdated; admin_setup admin 20

cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-list.txt"
run --install
check "no restart update: no restart line" lacks "$out" "restart required"
check "no macOS update: up to date" has "$out" "macOS \\.+ up to date"
check "no macOS update: no install" lacks "$(calls)" "softwareupdate --install"
check "no macOS update: no admin check for it" equals "$(grep -c '^PrivilegesCLI --status' "$CALLS")" 3
check "no macOS update: total" has "$out" "total 7 installed · 1 up to date"
cp "$FIX/msupdate-none.txt" "$FIX/msupdate-list.txt"
run --install
check "no Microsoft update: --list first" contains "$(calls)" "msupdate --list"
check "no Microsoft update: --install never called" lacks "$(calls)" "msupdate --install"
check "no Microsoft update: up to date" has "$out" "Microsoft AutoUpdate \\.+ up to date"
cp "$FIXTURES/msupdate-list.txt" "$FIX/msupdate-list.txt"
echo 3 > "$FIX/privileges-expire-after"
run --install
rm -f "$FIX/privileges-expire-after"
check "admin gone, no macOS update: exit 0" equals "$rc" 0
check "admin gone, no macOS update: up to date" has "$out" "macOS \\.+ up to date"
touch "$FIX/fail-softwareupdate-list"
run --install
rm -f "$FIX/fail-softwareupdate-list"
check "macOS list failing: exit 1" equals "$rc" 1
check "macOS list failing: failed" has "$out" "macOS \\.+ failed \\(exit 1\\)"
check "macOS list failing: no install" lacks "$(calls)" "softwareupdate --install"
cp "$FIXTURES/softwareupdate-list.txt" "$FIX/softwareupdate-list.txt"

# repetitive tool output: more than 5 similar lines fold on the terminal, the log keeps them
touch "$FIX/chown-brew"
run --install
rm -f "$FIX/chown-brew"
term=$(cat "$WORK/out")
last_out=$(grep -n '^ *100%' "$WORK/out" | tail -1 | cut -d: -f1)
result_line=$(grep -nE '^  brew \.+ ' "$WORK/out" | head -1 | cut -d: -f1)
check "step output: brew's last line before its result line" test "${last_out:-999999}" -lt "${result_line:-0}"
check "fold: first 3 lines shown" contains "$term" "Example.app/Contents/f3: Operation not permitted"
check "fold: 4th line hidden" lacks "$term" "Example.app/Contents/f4: "
check "fold: last line hidden" lacks "$term" "Example.app/Contents/f300: "
check "fold: message" contains "$term" "… 297 more similar lines (full output in log)"
check "fold: message before the next line" has "$(grep -A1 '297 more similar' <<< "$term")" "==> Upgrading 1 outdated package"
check "fold: log keeps every line" equals "$(grep -c 'chown: /Applications/Example.app' "$(logpath)")" 600
check "fold: log has the message" contains "$(cat "$(logpath)")" "297 more similar lines"
touch "$FIX/five-brew"
run --install
rm -f "$FIX/five-brew"
check "fold: 5 similar lines all shown" contains "$(cat "$WORK/out")" "Warning: cask c5: not upgraded"
check "fold: 5 similar lines no message" lacks "$(cat "$WORK/out")" "more similar lines"

# progress lines with the same prefix: first, a count, last; blank lines dropped
echo 90 > "$FIX/progress-brew"
run --install
rm -f "$FIX/progress-brew"
term=$(cat "$WORK/out")
bs=$(sed -n '/── brew/,/brew \.\./p' <<< "$term")
check "progress fold: first line shown" contains "$bs" "Progress: 1%"
check "progress fold: middle hidden" lacks "$bs" "Progress: 2%"
check "progress fold: message" has "$bs" "^    … 88 progress lines \(full output in log\)$"
check "progress fold: last line after the message" has "$(grep -A1 '88 progress lines' <<< "$bs")" "^    Progress: 90%$"
check "progress fold: log keeps the hidden lines" contains "$(cat "$(logpath)")" "    Progress: 2%"
echo 4 > "$FIX/progress-brew"
run --install
rm -f "$FIX/progress-brew"
check "progress fold: 5 lines all shown" contains "$(cat "$WORK/out")" "Progress: 4%"
check "progress fold: 5 lines no message" lacks "$(cat "$WORK/out")" "progress lines"

# Microsoft AutoUpdate --install: app names, a line per finished or open app, the raw status only in the log
printf 'Updates available:\n\tONMC2019  Microsoft OneNote Update 16.115.0 (26110212)\n\tMSWD2019  Microsoft Word Update 16.115.0 (26110212)\n\tOPIM2019  Microsoft Outlook Update 16.115.0 (26110212)\n' > "$FIX/msupdate-list.txt"
cat > "$FIX/script-msupdate" <<'MS'
Update Assistant: Idle, Installing: [OPIM2019, ONMC2019: 97%, MSWD2019]
Update Assistant: Idle, Completed: [ONMC2019], Installing: [OPIM2019, MSWD2019: 45%]
Update Assistant: Idle, Completed: [ONMC2019], Installing: [OPIM2019, MSWD2019: 46%]
Update Assistant: Idle, Completed: [ONMC2019, MSWD2019], Installing: [OPIM2019]
Update Assistant: Idle, Completed: [ONMC2019, MSWD2019], App is Open: [OPIM2019]
Update Assistant: Idle, Completed: [ONMC2019, MSWD2019], App is Open: [OPIM2019]
MS
run --install
ms=$(sed -n '/── Microsoft AutoUpdate/,/Microsoft AutoUpdate \.\./p' "$WORK/out")
check "msupdate install: what updates, by name" has "$ms" "^    updating: Microsoft OneNote, Microsoft Word, Microsoft Outlook$"
check "msupdate install: OneNote done once" equals "$(grep -c '✓ Microsoft OneNote$' <<< "$ms")" 1
check "msupdate install: Word done" has "$ms" "^    ✓ Microsoft Word$"
check "msupdate install: open app said once" equals "$(grep -c 'Microsoft Outlook is open: quit it now, its update installs then' <<< "$ms")" 1
check "msupdate install: no raw status on the terminal" lacks "$ms" "Update Assistant"
check "msupdate install: no app IDs on the terminal" no_match "$ms" "OPIM2019|MSWD2019|ONMC2019"
check "msupdate install: no live row without a terminal" lacks "$ms" "↻"
check "msupdate install: no blank lines" no_match "$(sed '1d;$d' <<< "$ms")" $'^[ \t\033\[2K\r]*$'
check "msupdate install: log keeps the raw status" equals "$(grep -c 'App is Open: \[OPIM2019\]' "$(logpath)")" 2
check "msupdate install: open at the end is partly installed" has "$out" "Microsoft AutoUpdate \.+ partly installed: Microsoft Outlook open"
check "msupdate install: open app under By hand" contains "$out" "Microsoft AutoUpdate: quit Microsoft Outlook, then mac-outdated --install"
check "msupdate install: open app in the failed list" contains "$out" "Microsoft AutoUpdate (Microsoft Outlook open)"
check "msupdate install: open app exits 1" equals "$rc" 1
printf '%s\n' 'Update Assistant: Idle, Completed: [ONMC2019, MSWD2019], Installing: [OPIM2019: 50%]' 'Update Assistant: Idle, Completed: [ONMC2019, MSWD2019, OPIM2019]' >> "$FIX/script-msupdate"
run --install
ms=$(sed -n '/── Microsoft AutoUpdate/,/Microsoft AutoUpdate \.\./p' "$WORK/out")
check "msupdate install: open app closed later gets its done line" has "$(grep -A1 'Microsoft Outlook is open' <<< "$ms")" "^    ✓ Microsoft Outlook$"
check "msupdate install: closed in time is installed" has "$out" "Microsoft AutoUpdate \.+ installed"
check "msupdate install: closed in time, no By hand line" lacks "$out" "quit Microsoft Outlook"
MAC_OUTDATED_LIVE=1 run --install
check "msupdate live: row with the percentage" contains "$(cat "$WORK/out")" $'\r\033[2K    ↻ Microsoft Word  45%'
check "msupdate live: row updated in place" contains "$(cat "$WORK/out")" $'\r\033[2K    ↻ Microsoft Word  46%'
check "msupdate live: row cleared before a fixed line" contains "$(cat "$WORK/out")" $'\r\033[2K    ✓ Microsoft Word\n'
check "msupdate live: a quit app is back in the row" contains "$(cat "$WORK/out")" $'\r\033[2K    ↻ Microsoft Outlook  50%'
check "msupdate live: not in the log" lacks "$(cat "$(logpath)")" "↻"
check "msupdate live: fixed lines in the log" contains "$(cat "$(logpath)")" "    ✓ Microsoft Word"
COLUMNS=12 MAC_OUTDATED_LIVE=1 run --install
check "msupdate live: row never wraps" contains "$(cat "$WORK/out")" $'\r\033[2K    ↻ Micro\r'
rm -f "$FIX/script-msupdate"
echo 90 > "$FIX/progress-msupdate"
cp "$FIXTURES/msupdate-list.txt" "$FIX/msupdate-list.txt"
run --install
rm -f "$FIX/progress-msupdate"
ms=$(sed -n '/── Microsoft AutoUpdate/,/Microsoft AutoUpdate \.\./p' "$WORK/out")
check "msupdate install: other lines shown" has "$ms" "^    Detecting and downloading updates\.\.\.$"
check "msupdate install: 90 status lines become one done line" equals "$(grep -c . <<< "$ms")" 5
check "msupdate install: log keeps every status" equals "$(grep -c 'Update Assistant: Updating, Installing' "$(logpath)")" 90

# a prompt without a newline shows while the tool waits for an answer
touch "$FIX/prompt-brew"
: > "$CALLS"
"$SCRIPT" --install > "$WORK/out" 2>&1 < /dev/null &
pid=$!
seen=0
for _ in $(seq 40); do grep -q 'Proceed?' "$WORK/out" && { seen=1; break; }; sleep 0.1; done
touch "$FIX/go"
wait "$pid"
check "prompt without newline shows while waiting" equals "$seen" 1
rm -f "$FIX/prompt-brew" "$FIX/go"

admin_setup admin 10
run --install
check "10 min left: exit 2" equals "$rc" 2
check "10 min left: message" contains "$out" "only 10 min of admin left, need 15: revert and click Privileges again"
check "10 min left: nothing run" equals "$(install_calls)" ""

admin_setup admin none
run_input n --install
check "unknown time + n: exit 2" equals "$rc" 2
check "unknown time: message" contains "$out" "admin time left unknown"
check "unknown time: asks" contains "$out" "Continue anyway? [y/N]"
check "unknown time + n: nothing run" equals "$(install_calls)" ""

run_input y --install
check "unknown time + y: exit 0" equals "$rc" 0
check "unknown time + y: runs" equals "$(install_calls)" "$expected"

admin_setup admin 1
run --install
check "1 minute left (singular): exit 2" equals "$rc" 2
check "1 minute left (singular): message" contains "$out" "only 1 min of admin left, need 15: revert and click Privileges again"

admin_setup admin 15
run --install
check "15 min left: exit 0" equals "$rc" 0

admin_setup admin 20
touch "$FIX/fail-brew"
run --install
check "brew failing: exit 1" equals "$rc" 1
check "brew failing: later sources still run" contains "$(calls)" "code --update-extensions"
check "brew failing: step line" has "$out" "brew \\.+ failed \\(exit 1\\)"
check "brew failing: others installed" has "$out" "Microsoft AutoUpdate \\.+ installed"
check "brew failing: total" has "$out" "total 7 installed · 4 checked · 1 failed"
rm -f "$FIX/fail-brew"

# Ctrl-C: a step ending with 130 stops the run
echo 130 > "$FIX/exit-brew"
run --install
rm -f "$FIX/exit-brew"
check "step exit 130: exit 130" equals "$rc" 130
check "step exit 130: later steps not run" no_match "$(calls)" "^(msupdate --install|pipx upgrade-all|code --update-extensions|sudo softwareupdate|softwareupdate)"
check "step exit 130: earlier steps ran" contains "$(calls)" "mas upgrade"
check "step exit 130: message" contains "$out" "interrupted — remaining steps not run"
check "step exit 130: summary so far" has "$out" "App Store installed"
check "step exit 130: interrupted step" has "$out" "^ brew interrupted$"
check "step exit 130: failures line and by hand still print" has "$out" "nothing failed|✗ failed:"
check "step exit 130: by hand block" contains "$out" "By hand"
check "step exit 130: remaining steps listed as not run" has "$out" "^ macOS not run$"
check "step exit 130: no temp files left" no_tmp_left

# Ctrl-C while a step runs: the step finishes, nothing after it runs
touch "$FIX/prompt-brew"
: > "$CALLS"
set -m
"$SCRIPT" --install > "$WORK/out" 2>&1 < /dev/null &
pid=$!
set +m
for _ in $(seq 40); do grep -q 'Proceed?' "$WORK/out" && break; sleep 0.1; done
kill -INT "$pid"
touch "$FIX/go"
wait "$pid"; rc=$?
out="$(tr -s ' ' < "$WORK/out")"
rm -f "$FIX/prompt-brew" "$FIX/go"
check "Ctrl-C: exit 130" equals "$rc" 130
check "Ctrl-C: later steps not run" no_match "$(calls)" "^(msupdate --install|pipx upgrade-all|code --update-extensions|softwareupdate --install)"
check "Ctrl-C: message" contains "$out" "interrupted — remaining steps not run"
check "Ctrl-C: summary" contains "$out" "Summary"
check "Ctrl-C: summary not indented" has "$(cat "$WORK/out")" "^ Summary$"
check "Ctrl-C: no log-only end line on the terminal" no_match "$(cat "$WORK/out")" "end [0-9:]+, [0-9]+s total"
check "Ctrl-C: log complete" contains "$(cat "$(logpath)" 2>/dev/null)" "interrupted — remaining steps not run"
check "Ctrl-C: no temp files left" no_tmp_left

# Ctrl-C while a step's output is being captured to a temp file
touch "$FIX/prompt-rum"
: > "$CALLS"
set -m
"$SCRIPT" --install > "$WORK/out" 2>&1 < /dev/null &
pid=$!
set +m
for _ in $(seq 40); do grep -q 'Proceed?' "$WORK/out" && break; sleep 0.1; done
check "Ctrl-C in Adobe: temp file exists meanwhile" tmp_left
kill -INT "$pid"
touch "$FIX/go"
wait "$pid"; rc=$?
rm -f "$FIX/prompt-rum" "$FIX/go"
check "Ctrl-C in Adobe: exit 130" equals "$rc" 130
check "Ctrl-C in Adobe: no temp files left" no_tmp_left

# Ctrl-C to the whole process group (as a terminal sends it) while an indented step runs
fixtures_outdated; admin_setup admin 20
touch "$FIX/prompt-brew"
: > "$CALLS"
set -m
"$SCRIPT" --install > "$WORK/out" 2>&1 < /dev/null &
pid=$!
set +m
for _ in $(seq 40); do grep -q 'Proceed?' "$WORK/out" && break; sleep 0.1; done
t0=$(perl -MTime::HiRes=time -e 'printf "%d", time * 1000')
kill -INT -- "-$pid"
wait "$pid"; rc=$?
ms=$(( $(perl -MTime::HiRes=time -e 'printf "%d", time * 1000') - t0 ))
raw=$(cat "$WORK/out")
rm -f "$FIX/prompt-brew"
check "group Ctrl-C: exit 130" equals "$rc" 130
check "group Ctrl-C: ends within 3 s" test "$ms" -lt 3000
check "group Ctrl-C: brew interrupted" has "$raw" "^  brew \\.+ interrupted$"
check "group Ctrl-C: message not indented" has "$raw" "^  interrupted — remaining steps not run$"
check "group Ctrl-C: summary not indented" has "$raw" "^ Summary$"
check "group Ctrl-C: summary rows not indented" has "$raw" "^  brew {2,}interrupted$"
check "group Ctrl-C: by hand not indented" has "$raw" "^ By hand$"
check "group Ctrl-C: no log-only end line on the terminal" no_match "$raw" "end [0-9:]+, [0-9]+s total"
check "group Ctrl-C: log line last" has "$(tail -n 1 "$WORK/out")" "^log: "
check "group Ctrl-C: rest of the brew step not run" no_match "$(calls)" "^brew upgrade --cask"
check "group Ctrl-C: later steps not run" no_match "$(calls)" "^(msupdate --install|pipx upgrade-all|code --update-extensions|softwareupdate --install)"

# Ctrl-C during the admin check before a sudo step: that sudo never starts
int_on_status() {  # int_on_status <N>: run --install, Ctrl-C at the Nth PrivilegesCLI --status call
  echo "$1" > "$FIX/int-on-status"
  : > "$CALLS"; rm -f "$FIX/privileges-count" "$STAGED" "$FIX/softwareupdate-list.now"
  set -m
  sh -c 'echo $$ > "$FIX/script-pid"; exec "$0" --install' "$SCRIPT" > "$WORK/out" 2>&1 < /dev/null &
  pid=$!
  set +m
  wait "$pid"; rc=$?
  out="$(tr -s ' ' < "$WORK/out")"
  rm -f "$FIX/int-on-status" "$FIX/script-pid"
}
fixtures_outdated; admin_setup admin 20
int_on_status 2
check "Ctrl-C before Adobe's sudo: exit 130" equals "$rc" 130
check "Ctrl-C before Adobe's sudo: no sudo for it" no_match "$(calls)" "^sudo RemoteUpdateManager"
check "Ctrl-C before Adobe's sudo: interrupted" has "$out" "Adobe \\.+ interrupted$"
check "Ctrl-C before Adobe's sudo: later steps not run" no_match "$(calls)" "^(sudo mas|brew upgrade|softwareupdate --install)"
fixtures_outdated; admin_setup admin 20
int_on_status 4
check "Ctrl-C before macOS's sudo: exit 130" equals "$rc" 130
check "Ctrl-C before macOS's sudo: no install" no_match "$(calls)" "softwareupdate --install|^script "
check "Ctrl-C before macOS's sudo: interrupted" has "$out" "macOS \\.+ interrupted$"

# Adobe exit 2: some updates could not be installed, a warning, not a plain failure
echo 2 > "$FIX/exit-rum"
run --install
check "Adobe exit 2: exit 1" equals "$rc" 1
check "Adobe exit 2: some updates failed" has "$out" "Adobe \\.+ some updates failed \\(Adobe exit 2: often an open Adobe app; see Adobe's RUM log\\)"
check "Adobe exit 2: not a plain failure" lacks "$out" "failed (exit 2)"
check "Adobe exit 2: later steps still run" contains "$(calls)" "code --update-extensions"
MAC_OUTDATED_COLOR=always run --install
check "Adobe exit 2: yellow" grep -q $'\033\\[33msome updates failed' "$WORK/out"
echo 1 > "$FIX/exit-rum"
run --install
check "Adobe exit 1: failed" has "$out" "Adobe \\.+ failed \\(exit 1\\)"
MAC_OUTDATED_COLOR=always run --install
check "Adobe exit 1: red badge, reason red" grep -q $'\033\\[1;30;41m FAILED \033\\[0m\033\\[31m (exit 1)' "$WORK/out"
rm -f "$FIX/exit-rum"

# a real exit 3 from a tool is a failure, not a skip
echo 3 > "$FIX/exit-msupdate"
run --install
rm -f "$FIX/exit-msupdate"
check "tool exit 3: exit 1" equals "$rc" 1
check "tool exit 3: failed, not skipped" has "$out" "Microsoft AutoUpdate \\.+ failed \\(exit 3\\)"
check "tool exit 3: total" has "$out" "total 7 installed · 4 checked · 1 failed"

touch "$FIX/fail-softwareupdate"
run --install
check "macOS failing: exit 1" equals "$rc" 1
check "macOS failing: no restart line" lacks "$out" "restart the Mac"
check "macOS failing: Adobe still runs" contains "$(calls)" "RemoteUpdateManager --action=install"
rm -f "$FIX/fail-softwareupdate"

# admin runs out after Adobe: the later sudo steps are skipped, the rest still runs
echo 2 > "$FIX/privileges-expire-after"
run --install
rm -f "$FIX/privileges-expire-after"
check "admin expired: exit 1" equals "$rc" 1
check "admin expired: Adobe still installed" contains "$(calls)" "RemoteUpdateManager --action=install"
check "admin expired: mas upgrade not run" lacks "$(calls)" "mas upgrade"
check "admin expired: macOS not installed" lacks "$(calls)" "softwareupdate --install"
check "admin expired: non-sudo steps still run" contains "$(calls)" "code --update-extensions"
check "admin expired: App Store step skipped" has "$out" "App Store \\.+ skipped \\(admin expired: click Privileges and rerun\\)"
check "admin expired: macOS step skipped" has "$out" "macOS \\.+ skipped \\(admin expired: click Privileges and rerun\\)"
check "admin expired: total" has "$out" "total 6 installed · 4 checked · 2 skipped"

# admin about to run out before the sudo steps: under 2 min left is skipped, 2 min or unknown still runs
echo 1 > "$FIX/privileges-expire-after"
printf 'User jane has administrator privileges\nAdministrator privileges expire in 1 minute\n' > "$FIX/privileges-status-later.txt"
run --install
check "1 min left before a sudo step: exit 1" equals "$rc" 1
check "1 min left before a sudo step: Adobe not run" lacks "$(calls)" "RemoteUpdateManager --action=install"
check "1 min left before a sudo step: macOS not run" lacks "$(calls)" "softwareupdate --install"
check "1 min left before a sudo step: Adobe skipped" has "$out" "Adobe \\.+ skipped \\(admin expires in 1 min: click Privileges and rerun\\)"
check "1 min left before a sudo step: brew still runs" contains "$(calls)" "brew upgrade --formula"
printf 'User jane has administrator privileges\nAdministrator privileges expire in 2 minutes\n' > "$FIX/privileges-status-later.txt"
run --install
check "2 min left before a sudo step: exit 0" equals "$rc" 0
check "2 min left before a sudo step: macOS runs" contains "$(calls)" "softwareupdate --install"
printf 'User jane has administrator privileges\n' > "$FIX/privileges-status-later.txt"
run --install
check "unknown time before a sudo step: exit 0" equals "$rc" 0
check "unknown time before a sudo step: Adobe runs" contains "$(calls)" "RemoteUpdateManager --action=install"
rm -f "$FIX/privileges-expire-after" "$FIX/privileges-status-later.txt"

# nothing updated: "up to date" from the tool's own words or an empty App Store list, not "installed"
admin_setup admin 20
printf 'No new updates are available for Acrobat/Reader\nNo new applicable Updates. Seems like all products are up-to-date.\nRemoteUpdateManager exiting with Return Code (0)\n' > "$FIX/rum-install.txt"
printf "No packages upgraded after running 'pipx upgrade-all' 😴\n" > "$FIX/pipx-upgrade.txt"
printf 'Nothing to upgrade\n' > "$FIX/uv-upgrade.txt"
printf 'No extension to update\n' > "$FIX/code-update.txt"
: > "$FIX/mas-outdated.json"
run --install
check "nothing updated: exit 0" equals "$rc" 0
check "nothing updated: Adobe up to date" has "$out" "^ Adobe \\.+ up to date$"
check "nothing updated: App Store up to date" has "$out" "^ App Store \\.+ up to date$"
check "nothing updated: no mas upgrade" lacks "$(calls)" "mas upgrade"
check "nothing updated: pipx up to date" has "$out" "^ pipx \\.+ up to date$"
check "nothing updated: uv tools up to date" has "$out" "^ uv tools \\.+ up to date$"
check "nothing updated: VS Code extensions up to date" has "$out" "^ VS Code extensions \\.+ up to date$"
check "nothing updated: tool output still shown" contains "$out" "Nothing to upgrade"
check "nothing updated: brew still installed" has "$out" "^ brew \\.+ installed$"
check "nothing updated: summary row" has "$out" "^ pipx up to date$"
check "nothing updated: total" has "$out" "^ total 3 installed · 5 up to date · 4 checked · 2 to open$"
MAC_OUTDATED_COLOR=always run --install
check "nothing updated: dim" grep -q $'pipx \\.* \033\\[2mup to date' "$WORK/out"
touch "$FIX/fail-pipx" "$FIX/fail-mas-outdated"
cp "$FIXTURES/mas-outdated.json" "$FIX/mas-outdated.json"
run --install
rm -f "$FIX/fail-pipx" "$FIX/fail-mas-outdated"
check "nothing updated but failing: still failed" has "$out" "^ pipx \\.+ failed \\(exit 1\\)$"
check "App Store list failing: no upgrade" lacks "$(calls)" "mas upgrade"
check "App Store list failing: failed" has "$out" "^ App Store \\.+ failed \\(exit 1\\)$"
check "App Store list failing: error shown" contains "$out" "Error: offline"
rm -f "$FIX/rum-install.txt" "$FIX/pipx-upgrade.txt" "$FIX/uv-upgrade.txt" "$FIX/code-update.txt"

# brew: nothing to upgrade is up to date, a failed update or a missing jq is a failure
fixtures_current; admin_setup admin 20
run --install
check "brew nothing to upgrade: up to date" has "$out" "^ brew \\.+ up to date$"
check "brew nothing to upgrade: no upgrade call" no_match "$(calls)" "^brew upgrade"
fixtures_outdated; admin_setup admin 20
touch "$FIX/fail-brew-update"
run --install
rm -f "$FIX/fail-brew-update"
check "brew update failing: failed" has "$out" "^ brew \\.+ failed \\(exit 1\\)$"
check "brew update failing: message" contains "$out" "brew update failed, upgrading anyway"
check "brew update failing: still upgrades" contains "$(calls)" "brew upgrade --formula"
check "brew update failing: exit 1" equals "$rc" 1
mkdir -p "$WORK/nojq"
for f in /bin/* /usr/bin/* "$BIN"/*; do [ "$(basename "$f")" = jq ] || ln -sf "$f" "$WORK/nojq/"; done
PATH="$WORK/nojq" run --install
check "jq missing: brew failed" has "$out" "^ brew \\.+ failed \\(exit 1\\)$"
check "jq missing: hint" contains "$out" "jq not found: brew install jq"
check "jq missing: no brew upgrade" no_match "$(calls)" "^brew upgrade"
rm -rf "$WORK/nojq"

# a missing tool is skipped, not a failure
MAC_OUTDATED_MAS="$WORK/none/mas" run --install
check "mas missing: install exit 0" equals "$rc" 0
check "mas missing: skipped" has "$out" "App Store \\.+ skipped \\(mas not installed\\)"

mkdir -p "$WORK/nouv"
for f in "$BIN"/*; do [ "$(basename "$f")" = uv ] || ln -sf "$f" "$WORK/nouv/"; done
PATH="$WORK/nouv:/usr/bin:/bin" run --install
check "uv missing: install exit 0" equals "$rc" 0
check "uv missing: skipped" has "$out" "uv tools \\.+ skipped \\(uv not installed\\)"
touch "$FIX/fail-uv-upgrade"
run --install
rm -f "$FIX/fail-uv-upgrade"
check "uv upgrade failing: failed" has "$out" "uv tools \\.+ failed \\(exit 1\\)"
check "uv upgrade failing: later steps still run" contains "$(calls)" "code --update-extensions"

mkdir -p "$WORK/asroot"
for f in "$BIN"/*; do ln -sf "$f" "$WORK/asroot/"; done
printf '#!/bin/sh\necho 0\n' > "$WORK/asroot/id"; chmod +x "$WORK/asroot/id"
PATH="$WORK/asroot:/usr/bin:/bin" run --install
check "root: exit 2" equals "$rc" 2
check "root: says what to run instead" contains "$out" "run mac-outdated --install as your own user"
check "root: says it asks for the password itself" contains "$out" "asks for your password itself"

# ── failures line and by-hand block at the end of --install ──────────────────
fixtures_outdated; admin_setup admin 20
cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-after.txt"; run --install; rm -f "$FIX/softwareupdate-after.txt"
check "end: nothing failed" contains "$out" "✓ nothing failed"
check "end: nothing failed, nothing skipped" lacks "$out" "skipped: see By hand"
check "end: by hand heading" contains "$out" "By hand"
check "end: held formula absent without tap" no_match "$(sed -n '/By hand/,$p' "$WORK/out")" "held for review"

fixtures_outdated; admin_setup admin 20
jq '.casks += [{name: "discord", installed_versions: ["0.0.389"], current_version: "0.0.421", pinned: false}]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
make_app Discord com.hammerandchisel.discord 0.0.420
run --install
check "end: self-updating cask by hand, real app version" contains "$out" "discord 0.0.420 → 0.0.421: open the app, it updates itself"

fixtures_outdated; admin_setup admin 20
rm -f "$FIX/softwareupdate-after.txt"; run --install
check "end: failed line names macOS" contains "$out" "✗ failed: macOS (still offered after install: Command Line Tools for Xcode-27.2)"
check "end: failed line has the log path" has "$out" "details: .*/logs/.*-install\\.log"
check "end: failed line has the rerun hint" contains "$out" "rerun: mac-outdated --install"
check "end: failed, nothing nothing-failed" lacks "$out" "nothing failed"
MAC_OUTDATED_COLOR=always run --install
check "end: summary bar red when something failed" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;41m %-57s\033[0m' Summary)" "$WORK/out"
check "end: failed line red badge" grep -qF $'\033[1;30;41m ✗ FAILED \033[0m \033[31mmacOS (still offered' "$WORK/out"
check "end: failed summary row badge" grep -qE $'macOS +\033\\[1;30;41m FAILED ' "$WORK/out"

fixtures_outdated; admin_setup admin 20
rm -f "$FIX/softwareupdate-after.txt"
run --install
check "macOS: restart + CLT still offered -> failed naming CLT only" has "$out" "macOS \.+ failed \(still offered after install: Command Line Tools for Xcode-27.2\)$"
check "macOS: mixed -> by hand names only the downloaded update" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "  macOS Golden Gate 27.2.1: $HAND"
check "macOS: mixed -> CLT not in the restart line" no_match "$out" "Command Line Tools.*: restart the Mac"
check "macOS: mixed -> exit 1" equals "$rc" 1

# only a restart update: downloaded, nothing installed
fixtures_outdated; admin_setup admin 20
cp "$FIXTURES/softwareupdate-list-downloaded.txt" "$FIX/softwareupdate-list.txt"
printf 'Software Update Tool\nFinding available software\nDownloading macOS 27.2.1\nDownloaded: macOS 27.2.1\nDone.\n' > "$FIX/softwareupdate-download-output.txt"
run --install
check "macOS download only: result" has "$out" "macOS \.+ downloaded, restart to install$"
check "macOS download only: no install" no_match "$(calls)" "softwareupdate --install"
check "macOS download only: no second --list" equals "$(grep -c '^softwareupdate --list' "$CALLS")" 1
check "macOS download only: exit 0" equals "$rc" 0
check "macOS download only: by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "  macOS 27.2.1: $HAND"
check "macOS download only: output logged" contains "$(cat "$(logpath)")" "softwareupdate --download output:"
MAC_OUTDATED_COLOR=always run --install
rm -f "$FIX/softwareupdate-download-output.txt"
check "macOS download only: green" grep -q $'\033\\[32mdownloaded, restart to install' "$WORK/out"

fixtures_outdated; admin_setup admin 20
run --install
check "end: restart by hand" contains "$out" "macOS Golden Gate 27.2.1: $HAND"
check "end: restart names only the downloaded update" lacks "$out" "Command Line Tools for Xcode: downloaded"

fixtures_outdated; admin_setup admin 20
sed "s#/Users/jane#$HOME#g" "$FIXTURES/pipx-upgrade-conflict.txt" > "$FIX/pipx-upgrade.txt"
run --install
check "end: pipx link conflict by hand" contains "$out" "pipx example-tool: ~/.local/bin/example-tool links elsewhere: rm it, then pipx reinstall example-tool"
for v in after-at and-points; do
  fixtures_outdated; admin_setup admin 20
  sed "s#/Users/jane#$HOME#g" "$FIXTURES/pipx-upgrade-conflict-$v.txt" > "$FIX/pipx-upgrade.txt"
  run --install
  check "end: pipx link conflict, line break at a space ($v)" contains "$out" "pipx example-tool: ~/.local/bin/example-tool links elsewhere: rm it, then pipx reinstall example-tool"
done

fixtures_outdated; admin_setup admin 20
echo 2 > "$FIX/privileges-expire-after"
run --install
rm -f "$FIX/privileges-expire-after"
check "end: admin expired by hand" has "$out" "App Store: skipped, admin (expired|expires in [0-9]+ min): click Privileges, then mac-outdated --install"
check "end: skipped step not in the failed line" no_match "$out" "✗ failed:.*App Store"
check "end: nothing failed names the skipped steps" contains "$out" "✓ nothing failed (2 skipped: see By hand)"
echo 2 > "$FIX/privileges-expire-after"
MAC_OUTDATED_COLOR=always run --install
rm -f "$FIX/privileges-expire-after"
check "end: nothing failed with skipped steps in yellow" grep -q $'\033\\[33m✓ nothing failed (2 skipped' "$WORK/out"

fixtures_current; admin_setup admin 20
run --install
check "end: nothing by hand" contains "$out" "nothing to do by hand"

held_setup
admin_setup admin 20
run --install
check "end: held formula by hand" has "$(sed -n '/By hand/,$p' "$WORK/out")" "yabai: third-party tap, held for review"

# ── apps to open: self-updating, Sparkle and no-updater apps, checked after the installs ──
fixtures_outdated; admin_setup admin 20
make_app Signal org.whispersystems.signal-desktop 8.35.0
cask_like signal Signal 8.36.0
run --install
hand_block=$(sed -n '/By hand/,$p' "$WORK/out")
check "open: step right after macOS" equals "$(grep -E '^── ' "$WORK/out" | grep -A1 '^── macOS$' | tr '\n' '/')" "── macOS/── Apps to open/"
check "open: progress line" has "$out" "^ Apps to open \\.+ 3 to open$"
check "open: summary row" has "$(sed -n '/Summary/,/By hand/p' <<< "$out")" "^ Apps to open 3 to open$"
check "open: total counts them" has "$out" "^ total .* · 3 to open$"
check "open: self-updating app" contains "$hand_block" "  Signal 8.35.0 → 8.36.0: open the app, it updates itself"
check "open: Sparkle app" contains "$hand_block" "  Fork 2.70.2 → 2.71.1: open the app, it updates itself"
check "open: no-updater app with its command" contains "$hand_block" "  KeePassXC 2.7.9 → 2.8.0: brew install --cask --force keepassxc"
check "open: sorted by name" equals "$(grep -oE '^  (Fork|KeePassXC|Signal) ' <<< "$hand_block" | tr -d ' ' | tr '\n' ,)" "Fork,KeePassXC,Signal,"
check "open: command never run" no_match "$(calls)" "^brew install"
check "open: not-checkable note left out" lacks "$out" "not checkable"
check "open: unreachable appcast noted in the step" contains "$(sed -n '/── Apps to open/,/Summary/p' "$WORK/out")" "Broken: appcast not reachable"
check "open: alone not a failure" equals "$rc" 0
MAC_OUTDATED_COLOR=always run --install
check "open: progress result yellow badge" grep -q $'\033\\[1;30;43m 3 TO OPEN ' "$WORK/out"
check "open: step header bar" grep -qF "$(printf '\033[1;97;48;5;237m %-57s\033[0m' 'Apps to open')" "$WORK/out"
check "open: By hand bar yellow" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;43m %-57s\033[0m' 'By hand')" "$WORK/out"
check "open: summary bar green when nothing failed" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;42m %-57s\033[0m' Summary)" "$WORK/out"
check "open: log has the summary bar as dashes" grep -qx "── Summary" "$(logpath)"
check "open: app line name bold, aligned" grep -qF "$(printf '\033[1m%-9s\033[0m' Fork)" "$WORK/out"
check "open: app line new version bold yellow" grep -qF $'\033[1;33m2.71.1' "$WORK/out"
check "open: app line hint dim" grep -qF $'\033[2mopen the app, it updates itself' "$WORK/out"
check "open: summary row badge" grep -qE $'Apps to open +\033\\[1;30;43m 3 TO OPEN ' "$WORK/out"
check "open: total parts coloured" grep -qE $'total .*\033\\[33m3 to open\033\\[0m' "$WORK/out"
check "open: total installed green" grep -qE $'total +\033\\[32m[0-9]+ installed' "$WORK/out"
check "open: no step dashes with colour" no_match "$(cat "$WORK/out")" "^── "
check "open: log has the badge in lower case" has "$(cat "$(logpath)")" "Apps to open \\.+ 3 to open$"
check "open: log has bars as dashes" grep -qx "── By hand" "$(logpath)"
run --install
check "open: plain step header as before" has "$(cat "$WORK/out")" "^── Apps to open$"
check "open: plain app line as before" contains "$(cat "$WORK/out")" "  Fork 2.70.2 → 2.71.1: open the app, it updates itself"
# widest row: KeePassXC, 64 columns; Apps to open adds the step indent (4) and By hand its own (2)
COLUMNS=67 MAC_OUTDATED_COLOR=always run --install
plain_out=$(sed $'s/\033\\[[0-9;]*m//g' "$WORK/out")
check "wrap: Apps to open counts the step indent" contains "$(sed -n '/Apps to open *$/,/Summary/p' <<< "$plain_out")" $'KeePassXC  2.7.9 → 2.8.0\n        brew install --cask --force keepassxc'
check "wrap: By hand still fits on one line" has "$(sed -n '/By hand/,$p' <<< "$plain_out")" '^  KeePassXC +2\.7\.9 → 2\.8\.0 +brew install --cask --force keepassxc$'
COLUMNS=40 run --install
check "wrap: plain output never wraps" contains "$(cat "$WORK/out")" "  KeePassXC 2.7.9 → 2.8.0: brew install --cask --force keepassxc"

fixtures_outdated; admin_setup admin 20; wait_setup
run --install
hand_block=$(sed -n '/By hand/,$p' "$WORK/out")
check "wait install: step result" has "$out" "^ Apps to open \\.+ 4 to open · 4 waiting$"
check "wait install: summary row" has "$(sed -n '/Summary/,/By hand/p' <<< "$out")" "^ Apps to open 4 to open · 4 waiting$"
check "wait install: total" has "$out" "^ total .* · 4 to open · 4 waiting$"
check "wait install: by hand, MAU" contains "$hand_block" "  Microsoft Teams 1.0 → 2.0: waiting for Microsoft AutoUpdate"
check "wait install: by hand, Jamf" contains "$hand_block" "  Docker 4.99.0 → 4.100.1: waiting for Jamf"
check "wait install: by hand, to open unchanged" contains "$hand_block" "  Signal 8.35.0 → 8.36.0: open the app, it updates itself"
MAC_OUTDATED_COLOR=always run --install
check "wait install: summary badge then dim waiting" grep -qE $'Apps to open +\033\\[1;30;43m 4 TO OPEN \033\\[0m\033\\[2m · 4 waiting' "$WORK/out"
check "wait install: summary bar green" grep -qF "$(printf '\033[1;97;48;5;237m\033[1;30;42m %-57s\033[0m' Summary)" "$WORK/out"
rm -rf "$APPS"/{Signal,"Windows App",Fork,KeePassXC,"Microsoft Word"}.app
run --install
check "wait install: only waiting, dim result" has "$out" "^ Apps to open \\.+ 4 waiting$"
wait_clear

fixtures_outdated; admin_setup admin 20
jq '.casks += [{name: "discord", installed_versions: ["0.0.389"], current_version: "0.0.421", pinned: false}]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
make_app Discord com.hammerandchisel.discord 0.0.420
run --install
check "open: brew's self-updating cask listed once" equals "$(grep -ic 'discord 0.0.420' <<< "$(sed -n '/By hand/,$p' "$WORK/out")")" 1

fixtures_current; admin_setup admin 20
run --install
check "open: nothing to open, up to date" has "$out" "^ Apps to open \\.+ up to date$"
check "open: nothing to open, summary row" has "$(sed -n '/Summary/,/By hand/p' <<< "$out")" "^ Apps to open up to date$"
check "open: nothing to open, no count in total" no_match "$(grep "^ total" <<< "$out")" "to open"

fixtures_outdated; admin_setup admin 20
mkdir -p "$WORK/nojq"
for f in /bin/* /usr/bin/* "$BIN"/*; do [ "$(basename "$f")" = jq ] || ln -sf "$f" "$WORK/nojq/"; done
PATH="$WORK/nojq" run --install
rm -rf "$WORK/nojq"
check "open: jq missing, check failed" has "$out" "^ Apps to open \\.+ check failed \\(jq not found: brew install jq\\)$"
check "open: jq missing, in the failed line" has "$out" "✗ failed: .*Apps to open \\(check failed\\)"
check "open: jq missing, exit 1" equals "$rc" 1
mkdir -p "$WORK/nobrew"
for f in "$BIN"/*; do [ "$(basename "$f")" = brew ] || ln -sf "$f" "$WORK/nobrew/"; done
PATH="$WORK/nobrew:/usr/bin:/bin" run --install
rm -rf "$WORK/nobrew"
check "open: brew missing, check failed" has "$out" "^ Apps to open \\.+ check failed \\(brew not installed\\)$"

fixtures_outdated; admin_setup admin 20
touch "$FIX/interrupt-script"; run --install; rm -f "$FIX/interrupt-script"
check "open: Ctrl-C before it -> not run" has "$out" "^ Apps to open not run$"
touch "$FIX/interrupt-script"; MAC_OUTDATED_COLOR=always run --install; rm -f "$FIX/interrupt-script"
check "Ctrl-C: interrupted red badge" grep -qF $'\033[1;30;41m INTERRUPTED \033[0m' "$WORK/out"
check "Ctrl-C: not run red badge" grep -qE $'Apps to open +\033\\[1;30;41m NOT RUN ' "$WORK/out"
check "open: Ctrl-C before it -> no apps listed" lacks "$out" "Fork 2.70.2 → 2.71.1: open the app"

# result_word <colour: always|never> <result>
result_word() { MAC_OUTDATED_COLOR=$1 NO_COLOR=1 /opt/homebrew/bin/bash -c 'source "$1"; setup_color; result_word "$2"' _ "$SCRIPT" "$2"; }
check "badge: no comma after INSTALLED" equals "$(result_word always "installed, restart required")" "$(printf '\033[1;30;42m INSTALLED \033[0m\033[32m restart required\033[0m')"
check "badge: plain keeps the comma" equals "$(result_word never "installed, restart required")" "installed, restart required"
check "badge: bracket reason unchanged" equals "$(result_word always "failed (exit 1)")" "$(printf '\033[1;30;41m FAILED \033[0m\033[31m (exit 1)\033[0m')"

# wrap_rows <columns> [<indent>]: the four apps from a real run through app_lines, colour stripped
wrap_rows() {
  COLUMNS=$1 MAC_OUTDATED_COLOR=always /opt/homebrew/bin/bash -c 'source "$1"; setup_color
    for a in "Docker|4.99.0|4.100.1" "iStat Menus|7.30|7.50.3" "Microsoft Teams|26289.204.5281.6363|26304.1206.5384.1209" "OneDrive|26.212.1029|26.213.1101.0008"; do
      IFS="|" read -r n i l <<< "$a"; hand_app "$n" "$i" "$l" "open the app, it updates itself"
    done
    app_lines "$2" 0 "${BY_HAND[@]}"' _ "$SCRIPT" "${2-  }" | sed $'s/\033\\[[0-9;]*m//g'
}
check "wrap: fits, one line per app" equals "$(wrap_rows 93 | sed -n 1p)" "  Docker                       4.99.0 → 4.100.1               open the app, it updates itself"
check "wrap: exactly the width still fits" equals "$(wrap_rows 93 | wc -l | tr -d ' ')" 4
check "wrap: one column short, hints below" equals "$(wrap_rows 92 | sed -n 1,2p)" $'  Docker                       4.99.0 → 4.100.1\n      open the app, it updates itself'
check "wrap: whole block wraps, aligned" equals "$(wrap_rows 80 | sed -n 5,6p)" $'  Microsoft Teams 26289.204.5281.6363 → 26304.1206.5384.1209\n      open the app, it updates itself'
check "wrap: no trailing spaces" no_match "$(wrap_rows 80)" ' $'

# ── log: version, step times, exit codes, total time ────────────────────────
logs_dir="$HOME/.local/state/mac-outdated/logs"
fixtures_outdated; admin_setup admin 20
rm -f "$logs_dir"/*.log
run --install
logf=$(ls -t "$logs_dir"/*-install.log | head -1); log=$(cat "$logf")
check "log: version and mode first" has "$(head -1 "$logf")" "^mac-outdated $(cat "$HERE/../VERSION") · install · [0-9-]+ [0-9:]+$"
check "log: step start" has "$log" "^step brew: start [0-9:]+$"
check "log: step end with exit and result" has "$log" "^step brew: end [0-9:]+, [0-9]+s, exit 0, installed$"
check "log: total time last" has "$(tail -1 "$logf")" "^end [0-9:]+, [0-9]+s total$"
check "terminal: no step lines" no_match "$out" "^step brew:"
fixtures_outdated
rm -f "$logs_dir"/*.log
run
logf=$(ls -t "$logs_dir"/*-check.log | head -1)
check "log (check): version first" has "$(head -1 "$logf")" "^mac-outdated $(cat "$HERE/../VERSION") · check · [0-9-]+ [0-9:]+$"
check "log (check): total time last" has "$(tail -1 "$logf")" "^end [0-9:]+, [0-9]+s total$"

# ── planted sudo, softwareupdate, script on PATH: never used ───────────────
mkdir -p "$WORK/planted"
for n in sudo softwareupdate script mas; do printf '#!/bin/sh\necho "planted %s $*" | tee -a "$CALLS" >> "$ALLCALLS"\n' "$n" > "$WORK/planted/$n"; chmod +x "$WORK/planted/$n"; done
fixtures_outdated; admin_setup admin 20
PATH="$WORK/planted:$PATH" run --install
check "planted on PATH: never run" no_match "$(calls)" "^planted"
check "planted on PATH: install still ran" contains "$(calls)" "softwareupdate --download macOS Golden Gate 27.2.1-27C123"
check "planted on PATH: Homebrew's mas upgraded" contains "$(calls)" "sudo mas upgrade"
fixtures_outdated
PATH="$WORK/planted:$PATH" run
check "planted on PATH, check: never run" no_match "$(calls)" "^planted"
rm -rf "$WORK/planted"

# ── mas: only Homebrew's, resolved into its Cellar ─────────────────────────
fixtures_outdated; admin_setup admin 20
run --install
check "mas from Homebrew: upgraded" contains "$(calls)" "sudo mas upgrade"
check "mas from Homebrew: no ownership warning" lacks "$out" "mas is owned by your user"
MAC_OUTDATED_MAS="$BIN/mas" run --install
check "mas outside the Cellar: skipped" has "$out" "App Store \\.+ skipped \\(mas not from Homebrew\\)$"
check "mas outside the Cellar: no sudo" no_match "$(calls)" "^sudo mas"
check "mas outside the Cellar: by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "App Store: skipped, mas is not from Homebrew"
check "mas outside the Cellar: exit 0" equals "$rc" 0
mkdir -p "$WORK/fakecellar/mas/1.0/bin"
ln -sf "$BIN/mas" "$WORK/fakecellar/mas/1.0/bin/mas"
MAC_OUTDATED_MAS="$WORK/fakecellar/mas/1.0/bin/mas" run --install
check "mas linking out of the Cellar: skipped" has "$out" "App Store \\.+ skipped \\(mas not from Homebrew\\)$"
check "mas linking out of the Cellar: no sudo" no_match "$(calls)" "^sudo mas"
rm -rf "$WORK/fakecellar"

# ── mas: ETH-licensed apps (receipt ProductionVPP) ──────────────────────────
fixtures_outdated
cp "$FIX/mas-outdated-eth.json" "$FIX/mas-outdated.json"
run
check "eth: offered by Self Service -> outdated" contains "$out" "Xcode 27.2 → 27.3"
check "eth: offered -> open Self Service" contains "$out" "open ETH Self Service"
check "eth: not yet offered -> note" contains "$out" "Bitwarden: App Store has 2026.11.0, ETH Self Service not yet"
check "eth: not yet offered -> not listed as outdated" lacks "$out" "Bitwarden 2026.10.4 → 2026.11.0"
check "eth: description text not read as version" lacks "$out" "9999.0"
check "eth: own app still outdated" contains "$out" "Telegram 13.1.0 → 13.2.0"
check "eth: count without the not-yet app" has "$out" "App Store \.+ 2 outdated"
check "eth: no check failure" lacks "$out" "check failed"
MAC_OUTDATED_SELFSERVICE_CACHE="$WORK/none/cache" run
check "eth, no cache: note" contains "$out" "Bitwarden: ETH-licensed, App Store has 2026.11.0: Jamf / ETH Self Service updates it"
check "eth, no cache: Xcode note" contains "$out" "Xcode: ETH-licensed, App Store has 27.3: Jamf / ETH Self Service updates it"
check "eth, no cache: only own app counted" has "$out" "App Store \.+ 1 outdated"
check "eth, no cache: no check failure" lacks "$out" "check failed"

fixtures_outdated; admin_setup admin 20
cp "$FIX/mas-outdated-eth.json" "$FIX/mas-outdated.json"
run --install
check "eth install: only own apps upgraded" contains "$(calls)" "sudo mas upgrade 1747648890"
check "eth install: ETH apps not passed to mas" no_match "$(calls)" "mas upgrade.*(1352778147|497799835)"
check "eth install: offered -> by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "Xcode: ETH Self Service offers 27.3, open ETH Self Service"
check "eth install: not yet -> no by hand" lacks "$(sed -n '/By hand/,$p' "$WORK/out")" "Bitwarden"
check "eth install: App Store not failed" no_match "$out" "App Store \.+ failed"

fixtures_outdated; admin_setup admin 20
grep -v Telegram "$FIX/mas-outdated-eth.json" > "$FIX/mas-outdated.json"
run --install
check "eth only: no mas upgrade" lacks "$(calls)" "mas upgrade"
check "eth only: App Store up to date" has "$out" "App Store \.+ up to date"
check "eth only: by hand line" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "Xcode: ETH Self Service offers 27.3, open ETH Self Service"

# ── brew: root-owned app blocks a cask upgrade ──────────────────────────────
fixtures_outdated; admin_setup admin 20
touch "$FIX/rootowned-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents" "$APPS/UTM.app/Contents"
TERM_PROGRAM=ghostty run --install
hand=$(sed -n '/By hand/,$p' "$WORK/out")
check "root-owned: brew failed" has "$out" "brew \.+ failed"
check "root-owned: by hand names app and permission" contains "$hand" "utm: macOS blocked replacing $APPS/UTM.app (owned by root): allow ghostty in System Settings › Privacy & Security › App Management, then mac-outdated --install"
check "root-owned: leftover backup removed" equals "$(ls "$FIX/caskroom/utm/5.0.9")" ""
check "root-owned: app kept" equals "$(ls -d "$APPS/UTM.app")" "$APPS/UTM.app"

fixtures_outdated; admin_setup admin 20
touch "$FIX/rootowned-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents"
TERM_PROGRAM= run --install
check "root-owned, app gone: backup kept" equals "$(ls "$FIX/caskroom/utm/5.0.9")" "UTM.app"
check "root-owned, unknown terminal: generic wording" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "allow your terminal in System Settings"

fixtures_outdated; admin_setup admin 20
touch "$FIX/rootowned-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents" "$APPS/UTM.app/Contents" "$WORK/outside/UTM.app"
sed -i '' "s#'CASKROOM/utm/5.0.9/UTM.app'#'$WORK/outside/UTM.app'#" "$FIX/brew-upgrade-rootowned.txt"
run --install
check "root-owned, backup outside Caskroom: not removed" equals "$(ls -d "$WORK/outside/UTM.app")" "$WORK/outside/UTM.app"
rm -rf "$WORK/outside"

# ── brew: leftover backup from an earlier failed upgrade ────────────────────
fixtures_outdated; admin_setup admin 20
touch "$FIX/leftover-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents" "$APPS/UTM.app/Contents"
run --install
check "leftover: backup removed" equals "$(ls "$FIX/caskroom/utm/5.0.9")" ""
check "leftover: cask retried once" equals "$(grep -c '^brew upgrade --cask' "$CALLS")" 2
check "leftover: retry only the blocked cask" contains "$(calls)" "brew upgrade --cask utm"
check "leftover: brew not failed after retry" no_match "$out" "brew \\.+ failed"

fixtures_outdated; admin_setup admin 20
touch "$FIX/leftover-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents"
run --install
check "leftover, app gone: backup kept" equals "$(ls "$FIX/caskroom/utm/5.0.9")" "UTM.app"
check "leftover, app gone: no retry" equals "$(grep -c '^brew upgrade --cask' "$CALLS")" 1
check "leftover, app gone: brew failed" has "$out" "brew \\.+ failed"
check "leftover, app gone: by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "utm: brew's leftover backup $FIX/caskroom/utm/5.0.9/UTM.app blocks the upgrade and UTM.app is not in the app folders: move it back to /Applications, then mac-outdated --install"

# ── macOS staged: remembered until restart ──────────────────────────────────
# staged_run: run, but keeps the staged file
staged_run() { : > "$CALLS"; rm -f "$FIX/privileges-count" "$FIX/softwareupdate-list.now"; "$SCRIPT" "$@" > "$WORK/out" 2>&1 < /dev/null; rc=$?; out="$(tr -s ' ' < "$WORK/out")"; }
fixtures_outdated; admin_setup admin 20
run --install
check "staged: file has the boot time, then the staged label" equals "$(cat "$STAGED" 2>/dev/null)" "boot 1700000000
macOS Golden Gate 27.2.1-27C123"
check "staged: file is private" equals "$(stat -f %Lp "$STAGED" 2>/dev/null)" 600
head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-list.txt"
staged_run
check "staged check: restart note by hand" contains "$out" "macOS Golden Gate 27.2.1: downloaded, restart the Mac to install it"
check "staged check: not an outdated row" lacks "$out" "macOS Golden Gate 27.2.1 27.2 → 27.2.1"
check "staged check: summary by-hand row" has "$out" "^ macOS by hand 1 restart the Mac$"
check "staged check: no install hint for macOS" no_match "$out" "^ macOS [0-9]+ mac-outdated --install"
check "staged check: file kept" test -f "$STAGED"
fixtures_current; stage
head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-list.txt"
staged_run
check "staged check, nothing else: no next --install" lacks "$out" "next: mac-outdated --install"
check "staged check, nothing else: macOS by hand" has "$out" "macOS \\.+ 1 by hand$"
fixtures_outdated; admin_setup admin 20; stage
head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-list.txt"
staged_run --install
check "staged install: no softwareupdate --install or --download" no_match "$(calls)" "softwareupdate --(install|download)"
check "staged install: no script" no_match "$(calls)" "^script "
check "staged install: result" has "$out" "macOS \\.+ staged, restart required$"
check "staged install: by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "  macOS Golden Gate 27.2.1: $HAND"
check "staged install: counted as up to date" has "$out" "total 7 installed · 1 up to date"
check "staged install: exit 0" equals "$rc" 0
MAC_OUTDATED_COLOR=always staged_run --install
check "staged install: green" grep -q $'\033\\[32mstaged, restart required' "$WORK/out"
cp "$FIXTURES/softwareupdate-list.txt" "$FIX/softwareupdate-list.txt"
staged_run --install
check "staged + new label: installs the new one" contains "$(calls)" "softwareupdate --install Command Line Tools for Xcode-27.2"
check "staged + new label: no second download" no_match "$(calls)" "softwareupdate --download"
check "staged + new label: staged one still counts as downloaded" has "$out" "macOS \\.+ installed · downloaded, restart to install$"
fixtures_outdated; stage
cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-list.txt"
staged_run
check "staged gone (check): file removed" test ! -e "$STAGED"
check "staged gone (check): macOS up to date" has "$out" "macOS \\.+ up to date$"
fixtures_outdated; admin_setup admin 20; stage
cp "$FIX/softwareupdate-none.txt" "$FIX/softwareupdate-list.txt"
staged_run --install
check "staged gone (install): file removed" test ! -e "$STAGED"
check "staged gone (install): up to date" has "$out" "macOS \\.+ up to date$"
fixtures_outdated; stage 1600000000
head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-list.txt"
staged_run
check "staged before a reboot (check): outdated again" contains "$out" "macOS Golden Gate 27.2.1 27.2 → 27.2.1"
check "staged before a reboot (check): --install hint" has "$out" "^ macOS 1 mac-outdated --install"
check "staged before a reboot (check): file removed" test ! -e "$STAGED"
fixtures_outdated; admin_setup admin 20; stage 1600000000
head -6 "$FIXTURES/softwareupdate-list.txt" > "$FIX/softwareupdate-list.txt"
staged_run --install
check "staged before a reboot (install): downloads again" contains "$(calls)" "softwareupdate --download macOS Golden Gate 27.2.1-27C123"
check "staged before a reboot (install): downloaded" has "$out" "macOS \\.+ downloaded, restart to install$"
fixtures_outdated; admin_setup admin 20
printf 'Software Update Tool\nFinding available software\nDone.\nFailed to queue update and restart.\n' > "$FIX/softwareupdate-install-output.txt"
touch "$FIX/fail-softwareupdate"; run --install
check "restart cancelled: result" has "$out" "macOS \\.+ restart cancelled$"
check "restart cancelled: not failed" equals "$rc" 0
check "restart cancelled: logged" contains "$(cat "$(logpath)")" "Failed to queue update and restart."
check "restart cancelled: by hand" contains "$(sed -n '/By hand/,$p' "$WORK/out")" "  Command Line Tools for Xcode: restart cancelled, restart the Mac to install it (System Settings → General → Software Update → Restart Now)"
check "restart cancelled: download still runs" contains "$(calls)" "softwareupdate --download macOS Golden Gate 27.2.1-27C123"
MAC_OUTDATED_COLOR=always run --install; rm -f "$FIX/fail-softwareupdate"
check "restart cancelled: yellow" grep -q $'\033\\[33mrestart cancelled' "$WORK/out"
rm -f "$FIX/softwareupdate-install-output.txt"
rm -f "$STAGED"

# ── install: own lines coloured, tool output plain, brew result per package ─
fixtures_outdated; admin_setup admin 20
jq -n '{formulae: [{name: "aom", installed_versions: ["3.15.2"], current_version: "3.15.3", pinned: false}], casks: []}' > "$FIX/brew-outdated-after.json"
MAC_OUTDATED_COLOR=always run --install
check "results: upgraded formula, name bold, old dim, new bold green ✓" grep -qF "$(printf '\033[1m%s\033[0m \033[2m%s\033[0m  →  \033[1;32m%s\033[0m \033[32m✓\033[0m' 'bash   ' 5.3.15 5.3.20)" "$WORK/out"
check "results: upgraded cask" grep -qF "$(printf '\033[1m%s\033[0m \033[2m%s\033[0m  →  \033[1;32m%s\033[0m \033[32m✓\033[0m' ghostty '1.3.1 ' 1.4.0)" "$WORK/out"
check "results: still outdated, new red ✗" grep -qF "$(printf '\033[1m%s\033[0m \033[2m%s\033[0m  →  \033[1;31m%s\033[0m \033[31m✗\033[0m' 'aom    ' 3.15.2 3.15.3)" "$WORK/out"
check "results: pinned formula has no line" lacks "$(cat "$WORK/out")" "node@20"
check "results: formulae first, then casks" equals "$(stripped | grep -oE '(aom|bash|btop|ghostty) +[0-9.]+ +→' | cut -d' ' -f1 | tr '\n' ' ')" "aom bash btop ghostty "
brew_end=$(stripped | grep -n 'brew \.\.' | head -n 1 | cut -d: -f1)
check "results: at the end of the brew block" test "$(stripped | grep -n 'ghostty .*1\.4\.0 ✓' | cut -d: -f1)" -eq $((brew_end - 1))
check "tool output: brew plain" grep -q '^    ==> Upgrading 1 outdated package' "$WORK/out"
check "tool output: Adobe plain" grep -q '^    Successfully installed (AdobeAcrobatDC)' "$WORK/out"
log=$(logpath)
check "results: log without colour codes" no_match "$(cat "$log" 2>/dev/null)" $'\033'
check "results: log keeps the result line" contains "$(cat "$log" 2>/dev/null)" "aom     3.15.2  →  3.15.3 ✗"
run --install
check "results: aligned like the check rows" grep -q '^    aom     3\.15\.2  →  3\.15\.3 ✗$' "$WORK/out"
check "results: still outdated, step result unchanged" has "$out" "^ brew \\.+ installed$"
NO_COLOR=1 run --install
check "install: NO_COLOR no escape codes" no_match "$(cat "$WORK/out")" $'\033'
touch "$FIX/fail-brew-outdated-after"
MAC_OUTDATED_COLOR=always run --install
rm -f "$FIX/fail-brew-outdated-after"
check "results unknown: red" colored 31 "brew outdated failed, results unknown"
check "results unknown: no result lines" no_match "$(cat "$WORK/out")" '(✓|✗)'$'\033'
check "results unknown: step result green badge" has "$out" "^ brew \\.+ "$'\033'"\\[1;30;42m INSTALLED "

fixtures_current; admin_setup admin 20
run --install
check "nothing tried: no result lines" no_match "$(sed -n '/^── brew$/,/^  brew \./p' "$WORK/out")" '✓|✗'

fixtures_outdated; admin_setup admin 20
jq '.casks += [
  {name: "utm", installed_versions: ["4.7.5"], current_version: "5.0.8", pinned: false},
  {name: "discord", installed_versions: ["0.0.389"], current_version: "0.0.421", pinned: false},
  {name: "betterdisplay", installed_versions: ["4.2.3"], current_version: "5.2.1", pinned: false}]' "$FIXTURES/brew-outdated.json" > "$FIX/brew-outdated.json"
make_app UTM com.utmapp.UTM 5.0.8
make_app Discord com.hammerandchisel.discord 0.0.420
make_app BetterDisplay pro.betterdisplay.BetterDisplay 4.2.3
MAC_OUTDATED_COLOR=always run --install
check "stale cask install line: dim" colored 2 "utm: app already current, brew's record is stale"
check "self-updating cask install line: yellow, real app version" colored 33 "discord 0.0.420 → 0.0.421: updates itself on start, open the app"
check "results: tried cask listed" has "$(stripped)" 'betterdisplay +4\.2\.3 +→  5\.2\.1 ✓'
check "results: stale cask has no line" no_match "$(cat "$WORK/out")" 'utm +4\.7\.5'
check "results: self-updating cask has no line" no_match "$(cat "$WORK/out")" 'discord +0\.0\.389'

held_setup; admin_setup admin 20
MAC_OUTDATED_COLOR=always run --install
check "held install line: yellow" colored 33 "yabai: third-party tap, held for review (see mac-outdated)"
check "results: only the upgraded formula" contains "$(stripped)" "aom 3.15.2  →  3.15.3 ✓"
check "results: held formula has no line" no_match "$(cat "$WORK/out")" 'yabai +7\.1\.25'

fixtures_outdated; admin_setup admin 20
cp "$FIX/mas-outdated-eth.json" "$FIX/mas-outdated.json"
MAC_OUTDATED_COLOR=always run --install
check "eth offered install line: yellow" colored 33 "Xcode: ETH-licensed, ETH Self Service offers 27.3"
check "eth not yet install line: dim" colored 2 "Bitwarden: ETH-licensed, App Store has 2026.11.0, left to Jamf / ETH Self Service"

fixtures_outdated; admin_setup admin 20
touch "$FIX/leftover-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents" "$APPS/UTM.app/Contents"
MAC_OUTDATED_COLOR=always run --install
check "leftover removed, retry: green" colored 32 "utm: removed brew's leftover backup $FIX/caskroom/utm/5.0.9/UTM.app, upgrading again"

fixtures_outdated; admin_setup admin 20
touch "$FIX/rootowned-brew"
mkdir -p "$FIX/caskroom/utm/5.0.9/UTM.app/Contents" "$APPS/UTM.app/Contents"
MAC_OUTDATED_COLOR=always run --install
check "leftover removed, blocked: green" colored 32 "utm: removed brew's leftover backup $FIX/caskroom/utm/5.0.9/UTM.app"

fixtures_outdated; admin_setup admin 20
touch "$FIX/fail-brew-update"
MAC_OUTDATED_COLOR=always run --install
check "brew update failed: red" colored 31 "brew update failed, upgrading anyway"
rm -f "$FIX/fail-brew-update"
touch "$FIX/fail-brew-outdated"
MAC_OUTDATED_COLOR=always run --install
check "brew outdated failed: red" colored 31 "brew outdated failed, no formula upgraded"
check "brew outdated --cask failed: red" colored 31 "brew outdated --cask failed"
rm -f "$FIX/fail-brew-outdated"
touch "$FIX/fail-mas-outdated"
MAC_OUTDATED_COLOR=always run --install
check "mas outdated failed: red" colored 31 "mas outdated failed, nothing upgraded"
rm -f "$FIX/fail-mas-outdated"
mkdir -p "$WORK/nojq"
for f in /bin/* /usr/bin/* "$BIN"/*; do [ "$(basename "$f")" = jq ] || ln -sf "$f" "$WORK/nojq/"; done
PATH="$WORK/nojq" MAC_OUTDATED_COLOR=always run --install
check "jq missing: red" colored 31 "jq not found: brew install jq"
rm -rf "$WORK/nojq"
touch "$FIX/fail-sudo-v"
MAC_OUTDATED_COLOR=always run --install
rm -f "$FIX/fail-sudo-v"
check "sudo -v failing: exit 2" equals "$rc" 2
check "sudo -v failing: red" colored 31 "sudo failed"

# ── safety, over every run above ─────────────────────────────────────────────
all="$(cat "$ALLCALLS")"
check "PrivilegesCLI only ever --status" no_match "$all" '^PrivilegesCLI .*(--add|--remove)'
check "brew never via sudo" no_match "$all" '^sudo brew'
check "brew upgrade never greedy" no_match "$all" '^brew upgrade .*--greedy'
check "only sudo -v, macOS, Adobe and mas upgrade via sudo" only_allowed_sudo "$all"
check "softwareupdate never restarts" no_match "$all" '^softwareupdate .*(-R|--restart|--reboot)'
check "script never records input" no_match "$all" '^script( -[A-Za-z]+)* -[A-Za-z]*r'
check "safety regex catches a later -r" has "script -q -r f sudo x" '^script( -[A-Za-z]+)* -[A-Za-z]*r'
check "script only ever as script -q" equals "$(grep '^script' <<< "$all" | grep -vc '^script -q ')" 0

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
