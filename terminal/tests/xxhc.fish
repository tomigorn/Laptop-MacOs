#!/opt/homebrew/bin/fish
# Characterizes xxhc helpers and its early-abort paths; ssh and xxh are stubs, nothing connects.
#   terminal/tests/xxhc.fish
set -l here (cd (dirname (status -f)); and pwd)
set -g XXHC_SRC $here/../.config/fish/functions/xxhc.fish
set -g XXHCONF_SRC $here/../.xxh/xxh-config.fish

set -g WORK (mktemp -d)
function cleanup --on-event fish_exit
    rm -rf $WORK
end
mkdir -p $WORK/bin $WORK/home
set -gx HOME $WORK/home
set -gx TMPDIR $WORK
set -g SSH_LOG $WORK/ssh.log

printf '%s\n' \
    '#!/bin/sh' \
    'printf "%s\n" "$*" >> "$SSH_LOG"' \
    'case "$*" in' \
    '  *"uname -m"*) [ -n "$STUB_PROBE" ] && printf "%b\n" "$STUB_PROBE"; exit 0 ;;' \
    '  *"-O check"*) exit "${STUB_CHECK_RC:-1}" ;;' \
    'esac' \
    'exit 1' > $WORK/bin/ssh
printf '#!/bin/sh\nexit "${STUB_AGENT_RC:-0}"\n' > $WORK/bin/ssh-add
printf '#!/bin/sh\necho "XXH-CALLED $*" >> "$SSH_LOG"\nexit 1\n' > $WORK/bin/xxh
# scp: uploads succeed, the history export is served from $REMOTE_DB, its -wal/-shm sidecars are absent
printf '%s\n' \
    '#!/bin/sh' \
    'for last; do :; done' \
    'case "$last" in *:*) exit 0 ;; *-wal|*-shm) exit 1 ;; esac' \
    'cp "$REMOTE_DB" "$last"' > $WORK/bin/scp
chmod +x $WORK/bin/ssh $WORK/bin/xxh $WORK/bin/ssh-add $WORK/bin/scp
set -gx PATH $WORK/bin $PATH
set -gx SSH_LOG $SSH_LOG

set -g fails 0
function check -a name
    if $argv[2..-1]
        echo "PASS  $name"
    else
        echo "FAIL  $name"
        set fails (math $fails + 1)
    end
end
function plain
    cat | string replace -ra '\e\[[0-9;?]*[A-Za-z]' ''
end
function has -a text pattern
    string match -q -- "*$pattern*" $text
end
function lacks -a text pattern
    not string match -q -- "*$pattern*" $text
end
function no_line -a line
    not contains -- $line $argv[2..-1]
end
function eq -a got want
    test "$got" = "$want"
end

source $XXHC_SRC

# _xxhc_clock_skew: remote_clock local_before local_after
check "skew: synced clocks -> 0" eq (_xxhc_clock_skew 1000 998 1000) 0
check "skew: remote ahead" eq (_xxhc_clock_skew 1010 998 1000) 11
check "skew: remote behind" eq (_xxhc_clock_skew 980 998 1000) -19
check "skew: inside round-trip deadband -> 0" eq (_xxhc_clock_skew 999.5 998 1000) 0
check "skew: fractional inputs" eq (_xxhc_clock_skew 1010.5 998.5 1000.5) 11
check "skew: garbage remote -> 0" eq (_xxhc_clock_skew abc 998 1000) 0
check "skew: empty remote -> 0" eq (_xxhc_clock_skew "" 998 1000) 0
check "skew: garbage local -> 0" eq (_xxhc_clock_skew 1000 x 1000) 0
check "skew: remote 'N' suffix keeps whole seconds" eq (_xxhc_clock_skew 1010.N 998 1000) 11

# _xxhc_stage_dir lives in the remote-side config; extract just that function
awk '/^function _xxhc_stage_dir/{p=1} p{print} p&&/^end/{exit}' $XXHCONF_SRC > $WORK/stage.fish
check "stage_dir function extracted" test -s $WORK/stage.fish
source $WORK/stage.fish
set -e XXH_STAGE_DIR XDG_RUNTIME_DIR
check "stage_dir: falls back to /tmp" eq (_xxhc_stage_dir) /tmp
set -gx XDG_RUNTIME_DIR /run/user/1000
check "stage_dir: XDG_RUNTIME_DIR" eq (_xxhc_stage_dir) /run/user/1000
set -gx XXH_STAGE_DIR /stage
check "stage_dir: XXH_STAGE_DIR wins" eq (_xxhc_stage_dir) /stage
set -gx XXH_STAGE_DIR ""
check "stage_dir: empty XXH_STAGE_DIR ignored" eq (_xxhc_stage_dir) /run/user/1000
set -e XXH_STAGE_DIR XDG_RUNTIME_DIR

# _xxhc_release_master: last claim out stops the master
set -l cm $WORK/cm; set -l users $cm.users
mkdir -p $users; touch $users/s1 $users/s2
: > $SSH_LOG
_xxhc_release_master host1 $cm $users s1
check "release: peer claim keeps master" test ! -s $SSH_LOG
check "release: own claim removed" test ! -e $users/s1
_xxhc_release_master host1 $cm $users s2
check "release: last claim stops master" eq (cat $SSH_LOG) "-q -o ControlPath=$cm -O stop host1"
check "release: claim dir removed" test ! -e $users

# xxhc: no host -> usage, nothing runs
: > $SSH_LOG
set out (xxhc 2>&1 | plain | string collect)
xxhc >/dev/null 2>&1
check "xxhc: no host -> exit 1" test $status -eq 1
check "xxhc: no host usage" has $out "usage: xxhc <host>"
check "xxhc: no host runs nothing" test ! -s $SSH_LOG
check "xxhc: no host no touch usage" lacks $out "touch"

# xxhc: unreachable host -> arch detection fails, abort before xxh
: > $SSH_LOG
set -gx STUB_PROBE ""
set -l out (xxhc nohost 2>&1 | plain | string collect)
xxhc nohost >/dev/null 2>&1
check "xxhc: no arch -> exit 1" test $status -eq 1
check "xxhc: no arch message" has $out "could not detect remote architecture on nohost"
check "xxhc: agent has keys -> connection failed hint" has $out "(connection failed?)"
check "xxhc: aborts before upload" has $out "Aborting — no binaries uploaded."
check "xxhc: master pre-setup warning" has $out "ControlMaster pre-setup failed"
check "xxhc: xxh never run" lacks (cat $SSH_LOG | string collect) XXH-CALLED
check "xxhc: claim dir cleaned" test ! -e $HOME/.ssh/cm/xxh-nohost.users

# xxhc: probe fails, branch on ssh-add -l
for rc in 1 2
    : > $SSH_LOG
    set -gx STUB_PROBE ""
    set -gx STUB_AGENT_RC $rc
    set -l out (xxhc nohost 2>&1 | plain | string collect)
    check "xxhc: ssh-add rc $rc aborts" has $out "Aborting — no binaries uploaded."
    check "xxhc: ssh-add rc $rc no 'connection failed'" lacks $out "(connection failed?)"
    if test $rc -eq 1
        check "xxhc: ssh-add rc 1 hint" has $out "xxhc: no ssh key loaded in the agent — run ssh-add, then retry."
        check "xxhc: ssh-add rc 1 not the agent-missing hint" lacks $out "no ssh-agent running"
    else
        check "xxhc: ssh-add rc 2 hint" has $out "xxhc: no ssh-agent running — start one or load your key, then retry."
        check "xxhc: ssh-add rc 2 not the no-key hint" lacks $out "no ssh key loaded"
    end
end
set -e STUB_AGENT_RC

# unsupported architecture
set -gx STUB_PROBE '1000.0\nriscv64'
set out (xxhc riscvhost 2>&1 | plain | string collect)
check "xxhc: unsupported arch message" has $out "unsupported remote architecture 'riscv64' on riscvhost."
check "xxhc: lists supported archs" has $out "Supported: x86_64, aarch64."

# supported arch but no local xxh home
set -gx STUB_PROBE '1000.0\narm64'
set out (xxhc armhost 2>&1 | plain | string collect)
xxhc armhost >/dev/null 2>&1
check "xxhc: missing home -> exit 1" test $status -eq 1
check "xxhc: arm64 maps to aarch64 home" has $out "xxh home for aarch64 is missing or incomplete at $HOME/.xxh-homes/aarch64"
check "xxhc: points at install.sh" has $out "Run terminal/install.sh to build it."
set -gx STUB_PROBE '1000.0\namd64'
set out (xxhc amdhost 2>&1 | plain | string collect)
check "xxhc: amd64 maps to x86_64 home" has $out "xxh home for x86_64 is missing"
check "xxhc: xxh still never run" lacks (cat $SSH_LOG | string collect) XXH-CALLED

# a remote clock far off is reported before the home check
set -gx STUB_PROBE '5000.0\nx86_64'
set out (xxhc skewhost 2>&1 | plain | string collect)
check "xxhc: large skew reported" has $out "skewhost's clock is"
check "xxhc: skew says behind" has $out "behind this Mac — connect timer corrected for it."

set -gx STUB_PROBE '9999999999.0\nx86_64'
set out (xxhc aheadhost 2>&1 | plain | string collect)
check "xxhc: skew says ahead" has $out "ahead of this Mac — connect timer corrected for it."

# _xxhc_fastfetch: over SSH fastfetch finds sshd as the parent and prints the tty plus the sshd version; a per-session config names the Mac's terminal instead
awk '/^function _xxhc_fastfetch/{p=1} p{print} p&&/^end/{exit}' $XXHCONF_SRC > $WORK/ff.fish
check "fastfetch wrapper extracted" test -s $WORK/ff.fish
source $WORK/ff.fish
set -l real_ff (command -s fastfetch)
printf '#!/bin/sh\necho "args=$*"\n' > $WORK/bin/fastfetch
chmod +x $WORK/bin/fastfetch
set -gx XDG_CONFIG_HOME $WORK/xdg
set -l ffcfg $XDG_CONFIG_HOME/fastfetch/xxhc.jsonc
set -gx XXH_TERM_PROGRAM ghostty
set -gx XXH_TERM_PROGRAM_VERSION 1.4.0
check "fastfetch: Mac terminal -> session config" eq (_xxhc_fastfetch -x) "args=-c $ffcfg -x"
check "fastfetch: config sets the terminal line" string match -q -- '*{"type":"terminal","format":"ghostty 1.4.0"}*' (cat $ffcfg)
if test -n "$real_ff"
    check "fastfetch: real fastfetch reads the config" string match -q -- '*Terminal: ghostty 1.4.0*' ($real_ff -c $ffcfg --logo none --pipe 2>&1)
end
set -e XXH_TERM_PROGRAM_VERSION
_xxhc_fastfetch >/dev/null
check "fastfetch: no version -> name only" string match -q -- '*"format":"ghostty"}*' (cat $ffcfg)
set -gx XXH_TERM_PROGRAM 'evil"}{x'
check "fastfetch: odd characters -> plain fastfetch" eq (_xxhc_fastfetch) "args="
set -e XXH_TERM_PROGRAM
check "fastfetch: nothing forwarded -> plain fastfetch" eq (_xxhc_fastfetch) "args="
set -e XDG_CONFIG_HOME
rm $WORK/bin/fastfetch

# root banner: alias containing "root" -> big green "I AM ROOT" with a tree; narrow window -> one-line badge
awk '/^function _xxhc_root_banner/{p=1} p{print} p&&/^end/{exit}' $XXHCONF_SRC > $WORK/root.fish
check "root banner extracted" test -s $WORK/root.fish
source $WORK/root.fish
set -gx COLUMNS 120
for alias in root6 root-itet ROOT19 user@root7
    set -gx XXH_SSH_ALIAS $alias
    set out (_xxhc_root_banner | string collect)
    check "root banner: $alias -> big banner" has (echo $out | plain | string collect) "█████"
    check "root banner: $alias -> green background" has "$out" "48;2;43;138;62m"
end
set -gx XXH_SSH_ALIAS root6
set -l rows (_xxhc_root_banner | plain)
check "root banner: 7 rows" eq (count $rows) 7
check "root banner: rows of equal width" eq (string length -V -- $rows | sort -u | count) 1
check "root banner: fits 80 columns" test (string length -V -- $rows[1]) -lt 80
check "root banner: tree crown" has "$rows" "▄███▄"
for alias in itet-ifa-comp01 id-s4d-s09.ethz.ch ""
    set -gx XXH_SSH_ALIAS $alias
    check "root banner: '$alias' -> nothing" eq (_xxhc_root_banner | string collect) ""
end
set -e XXH_SSH_ALIAS
check "root banner: no alias -> nothing" eq (_xxhc_root_banner | string collect) ""
set -gx XXH_SSH_ALIAS root6
set -gx COLUMNS 60
set rows (_xxhc_root_banner | plain)
check "root banner: narrow -> one line" eq (count $rows) 1
check "root banner: narrow -> badge text" has "$rows" "🌳 I AM ROOT"
check "root banner: narrow badge green" has (_xxhc_root_banner | string collect) "48;2;43;138;62m"

# root banner placement: at connect and in clear-greet, not in the re-greet after an inner ssh
mkdir -p $WORK/gr/bin
touch $WORK/gr/bin/fastfetch
printf '#!/bin/sh\necho CLEARED\n' > $WORK/bin/clear
chmod +x $WORK/bin/clear
awk '/^if test -f \$CURRENT_DIR\/bin\/fastfetch$/{p=1} p{print} p&&/^end/{exit}' $XXHCONF_SRC > $WORK/greet.fish
check "greeting block extracted" test -s $WORK/greet.fish
set -g CURRENT_DIR $WORK/gr
source $WORK/greet.fish
function _xxhc_fastfetch
    echo FASTFETCH
end
set -gx COLUMNS 120
set out (fish_greeting | plain | string collect)
check "greeting: banner at connect" has "$out" "▄███▄"
check "greeting: banner above fastfetch" string match -qr -- '▄███▄[\s\S]*FASTFETCH' "$out"
set out (clear-greet | plain | string collect)
check "clear-greet: banner" has "$out" "▄███▄"
set out (_xxhc_greet_after_ssh 'ssh other' | plain | string collect)
check "after inner ssh: fastfetch shown" has "$out" FASTFETCH
check "after inner ssh: no banner" lacks "$out" "▄███▄"
set -gx XXH_SSH_ALIAS itet-ifa-comp01
set out (fish_greeting | plain | string collect)
check "greeting: other host -> no banner" lacks "$out" "▄███▄"
set -e XXH_SSH_ALIAS COLUMNS
functions -e fish_greeting clear-greet _xxhc_greet_after_ssh _xxhc_fastfetch
rm $WORK/bin/clear

# plugin loader: without plugin build dirs, find must not run (it would search the cwd, e.g. a network share under the remote home)
awk '/^set -l dirs/{p=1} p{print} p&&/^end/{exit}' $XXHCONF_SRC > $WORK/plugins.fish
check "plugin loader extracted" test -s $WORK/plugins.fish
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$FIND_LOG"\n' > $WORK/bin/find
chmod +x $WORK/bin/find
set -gx FIND_LOG $WORK/find.log
set -g CURRENT_DIR $WORK/xh/.xxh/shells/fish/build
mkdir -p $CURRENT_DIR
: > $FIND_LOG
source $WORK/plugins.fish
check "plugins: none -> find not run" test ! -s $FIND_LOG
mkdir -p $WORK/xh/.xxh/plugins/p1/build
source $WORK/plugins.fish
check "plugins: build dir -> find searches it" string match -q -- "$CURRENT_DIR/../../../plugins/p1/build -type f*" (cat $FIND_LOG)
rm $WORK/bin/find
set -e FIND_LOG CURRENT_DIR

# full connect: xxh stubbed, the history export comes back through the scp stub
set -l fish86 $HOME/.xxh-homes/x86_64/.xxh/shells/xxh-shell-fish/build/fish-portable/bin
mkdir -p $fish86 $HOME/.local/share/atuin
touch $fish86/fish
set -l cols 'id text primary key, timestamp integer, duration integer, exit integer, command text, cwd text, session text, hostname text, deleted_at integer'
sqlite3 $HOME/.local/share/atuin/history.db "create table history($cols);"
sqlite3 $WORK/remote.db "create table history($cols); insert into history values('r1',1,0,0,'remote-cmd','/','s','h',null);"
set -gx REMOTE_DB $WORK/remote.db
set -gx STUB_PROBE (date +%s)'.0\nx86_64'
set -gx TERM_PROGRAM ghostty
set -gx TERM_PROGRAM_VERSION 1.4.0
: > $SSH_LOG
set out (xxhc fullhost 2>&1 | plain)
set -l xxh_call (string match -- 'XXH-CALLED*' < $SSH_LOG)
check "connect: xxh runs quiet" string match -q -- '* +q *' "$xxh_call "
check "connect: terminal forwarded" string match -q -- '*+e XXH_TERM_PROGRAM=ghostty +e XXH_TERM_PROGRAM_VERSION=1.4.0*' "$xxh_call"
check "connect: history merged" string match -q -- '*History from fullhost merged into local atuin*' $out
check "connect: merged row in local db" eq (sqlite3 $HOME/.local/share/atuin/history.db "select command from history;") remote-cmd
check "connect: no busy_timeout row printed" no_line 5000 $out
check "connect: per-host db created" test -f $HOME/.xxh/history/fullhost.db

set -e TERM_PROGRAM TERM_PROGRAM_VERSION
: > $SSH_LOG
set out (xxhc fullhost 2>&1 | plain)
check "reconnect: no terminal forwarded when unset" lacks (cat $SSH_LOG | string collect) XXH_TERM_PROGRAM
check "reconnect: no busy_timeout row printed" no_line 5000 $out
check "reconnect: per-host db still one row" eq (sqlite3 $HOME/.xxh/history/fullhost.db "select count(*) from history;") 1

test $fails -eq 0
