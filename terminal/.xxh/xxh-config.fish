#!/usr/bin/env fish
# xxh Fish Shell configuration file that loads xxh plugins.
set -U fish_greeting ""
set CURRENT_DIR (dirname (realpath (status current-filename)))

set -l dirs $CURRENT_DIR/../../../plugins/*/build
# No plugin dirs: a bare find would search the cwd, the remote home with its network mounts.
set -q dirs[1]; and for pluginrc_file in (find $dirs -type f -name '*pluginrc.fish' -printf '%f\t%p\n' 2>/dev/null | sort -k1 | cut -f2)
  if  test  -f $pluginrc_file 
    set plugin_name (basename (dirname (dirname $pluginrc_file)))

    # Load plugin
    if test "$XXH_VERBOSE" = "1" -o "$XXH_VERBOSE" = "2"
      echo Load plugin $pluginrc_file
    end
    source $pluginrc_file
  end
end

# xxhc passes TERM=xterm-256color via +e so fish sees the right value before it
# starts (preventing the "unknown terminal" warning). This line is a fallback for
# anyone running xxh directly without xxhc.
set -x TERM xterm-256color

# ── Per-session home bookkeeping ────────────────────────────────────────────
# xxhc gives every session its own remote home (~/.xxh-<sid>), so concurrent
# sessions to one host never share binaries or an atuin DB. Record which process
# owns this one, then remove the homes whose owner is gone.
#
# The old fixed ~/.xxh was self-cleaning: the next session removed whatever the
# last one left. Per-session names give that up, so a session killed with
# SIGKILL -- which never runs its fish_exit handler -- would leak a directory
# forever. This sweep restores the property without bringing back a shared path.
# The bare `.xxh` in the glob catches homes left by the pre-1.5 scheme.
if set -q XXH_HOME; and test -n "$XXH_HOME"
    echo $fish_pid > $XXH_HOME/.owner-pid 2>/dev/null
    for d in (dirname $XXH_HOME)/.xxh (dirname $XXH_HOME)/.xxh-*
        test -d $d; or continue
        test "$d" = "$XXH_HOME"; and continue
        set -l owner (cat $d/.owner-pid 2>/dev/null | string trim)
        if string match -qr '^[0-9]+$' -- "$owner"
            # kill -0 only probes for the process; it sends no signal.
            command kill -0 $owner 2>/dev/null; or rm -rf $d 2>/dev/null
        else
            # No owner recorded: either a peer that is still uploading and has
            # not started its shell yet, or a home from before this scheme.
            # Only the unambiguously stale ones go.
            set -l stale (find $d -maxdepth 0 -mtime +1 2>/dev/null)
            test (count $stale) -gt 0; and rm -rf $d 2>/dev/null
        end
    end
end

# ── Attach to the host's persistent ssh-agent ───────────────────────────────
# xxh runs a portable fish that never sources /etc/profile.d, so it misses the
# system ssh-key-handler that normal SSH logins use to attach to (or start) an
# ssh-agent. Without it, onward hops (e.g. `ssh opennebula`) and key-dependent
# commands re-prompt for the key passphrase on every connection.
#
# Replicate that handler: find an agent socket owned by us and attach; load keys
# if the agent is empty; start a fresh agent only if none exists. Mirrors the
# find/attach logic of /etc/profile.d/03-ssh-key-handler.sh on ETH s4d hosts.
# (ssh-add -l exit codes: 0 = has keys, 1 = reachable but empty, 2 = stale socket.)
if not set -q SSH_AUTH_SOCK; or not test -S "$SSH_AUTH_SOCK"
    set -l got_agent 0
    for sock in (find /tmp -maxdepth 2 -type s -user (whoami) -path '/tmp/ssh-*/agent.*' 2>/dev/null)
        set -gx SSH_AUTH_SOCK $sock
        ssh-add -l >/dev/null 2>&1
        set -l rc $status
        if test $rc -eq 0
            set got_agent 1; break                              # has keys — reuse, no prompt
        else if test $rc -eq 1
            test -f ~/.ssh/id_ed25519; and ssh-add ~/.ssh/id_ed25519
            test -f ~/.ssh/id_rsa; and ssh-add ~/.ssh/id_rsa
            set got_agent 1; break                              # was empty — loaded keys
        end
        # rc == 2: stale socket, try the next one
    end
    if test $got_agent -eq 0
        # No usable agent — start one (its socket lives in /tmp and survives the
        # ~/.xxh cleanup, so later logins reuse it, same as the system handler).
        set -e SSH_AUTH_SOCK
        for line in (ssh-agent -s 2>/dev/null)
            set -l kv (string match -r '^(SSH_AUTH_SOCK|SSH_AGENT_PID)=([^;]+);' -- $line)
            test (count $kv) -ge 3; and set -gx $kv[2] $kv[3]
        end
        test -f ~/.ssh/id_ed25519; and ssh-add ~/.ssh/id_ed25519
        test -f ~/.ssh/id_rsa; and ssh-add ~/.ssh/id_rsa
    end
end

if test -f $CURRENT_DIR/bin/starship; or test -f $CURRENT_DIR/bin/fastfetch; or test -f $CURRENT_DIR/bin/atuin; or test -f $CURRENT_DIR/bin/bat
    set -x PATH $CURRENT_DIR/bin $PATH
end

if test -f $CURRENT_DIR/bin/starship
    set -x STARSHIP_CONFIG $CURRENT_DIR/starship.toml
    starship init fish | source
end

# Over SSH fastfetch finds sshd as the parent and prints the tty plus the sshd version as the terminal; a per-session config names the terminal xxhc forwards from the Mac instead.
function _xxhc_fastfetch
    set -l term (string trim -- "$XXH_TERM_PROGRAM $XXH_TERM_PROGRAM_VERSION")
    if test -n "$XXH_TERM_PROGRAM"; and string match -qr '^[A-Za-z0-9._ -]+$' -- $term
        set -l cfg $XDG_CONFIG_HOME/fastfetch/xxhc.jsonc
        mkdir -p (dirname $cfg)
        # fastfetch's default module list, with only the terminal line replaced
        printf '{"modules":["title","separator","os","host","kernel","uptime","packages","shell","display","de","wm","wmtheme","theme","icons","font","cursor",{"type":"terminal","format":"%s"},"terminalfont","cpu","gpu","memory","swap","disk","localip","battery","poweradapter","locale","break","colors"]}\n' $term > $cfg
        fastfetch -c $cfg $argv
    else
        fastfetch $argv
    end
end

# Root servers announce themselves: the alias typed for xxhc (not the hostname, root hosts are named id-s4d-sNN) contains "root".
function _xxhc_root_banner
    string match -qi -- '*root*' "$XXH_SSH_ALIAS"; or return 0
    set -l bg 2b8a3e
    if string match -qr '^[0-9]+$' -- "$COLUMNS"; and test $COLUMNS -lt 80
        echo -n "  "
        set_color -b $bg ffffff
        echo -n "  🌳 I AM ROOT  "
        set_color normal
        echo ""
        return 0
    end
    set -l text \
        '                                             ' \
        '█████    ███  █   █   ████   ███   ███  █████' \
        '  █     █   █ ██ ██   █   █ █   █ █   █   █  ' \
        '  █     █████ █ █ █   ████  █   █ █   █   █  ' \
        '  █     █   █ █   █   █  █  █   █ █   █   █  ' \
        '█████   █   █ █   █   █   █  ███   ███    █  ' \
        '                                             '
    set -l tree \
        '   ▄███▄   ' \
        ' ▄███████▄ ' \
        ' █████████ ' \
        '  ▀█████▀  ' \
        '    ███    ' \
        '    ███    ' \
        '  ▄▄███▄▄  '
    for i in (seq 7)
        set -l leaf b2f2bb
        test $i -ge 5; and set leaf e0b872
        echo -n "  "
        set_color -b $bg ffffff
        echo -n "  $text[$i]    "
        set_color -b $bg $leaf
        echo -n "$tree[$i]  "
        set_color normal
        echo ""
    end
end

if test -f $CURRENT_DIR/bin/fastfetch
    # The version line, shared by every greeting variant below.
    # Passed in by xxhc (+e XXH_SETUP_VERSION) so the remote greeting matches the Mac.
    function _xxhc_version_line
        if set -q XXH_SETUP_VERSION; and test -n "$XXH_SETUP_VERSION"
            echo ""
            echo -n "  "                              # indent (outside the highlight)
            set_color -b 1864ab ffffff                # highlighted badge: white on deep blue (hex, theme-proof)
            echo -n "  Tomigorn's xxhc Terminal Setup — v$XXH_SETUP_VERSION  "
            set_color normal
            echo ""
        end
    end

    # Connect time, read at the END of the greeting. It used to print above
    # fastfetch, which stopped the clock before fastfetch had rendered — so the
    # remote's own greeting cost (disk/GPU/network probes) fell outside the number
    # even though you sit and wait for it. Reading it here means the figure covers
    # everything from pressing enter to the prompt appearing.
    #
    # $XXH_CONNECT_START is stamped on the Mac, but xxhc rebases it onto THIS
    # host's clock before sending it (it measures the offset during the arch
    # probe), so a remote clock that is minutes off no longer lands in the
    # figure — that bug reported 422.3s for a ~2s connect. A negative result now
    # means the correction itself failed; print nothing rather than nonsense.
    function _xxhc_connect_time_line
        set -q XXH_CONNECT_START; or return
        string match -qr '^[0-9]+(\.[0-9]+)?$' -- "$XXH_CONNECT_START"; or return
        set -l now (date +%s.%N 2>/dev/null)
        string match -qr '^[0-9]+(\.[0-9]+)?$' -- "$now"; or set now (date +%s)
        set -l elapsed (math -s1 $now - $XXH_CONNECT_START)
        string match -q -- '-*' $elapsed; and return    # skewed clock — no figure beats a wrong one
        set_color brblack
        printf "  Connected in %ss\n" $elapsed
        set_color normal
    end

    function fish_greeting
        _xxhc_root_banner
        _xxhc_fastfetch
        _xxhc_version_line
        _xxhc_connect_time_line
        echo ""
    end

    # clear-greet = clear + greeting. Shows fastfetch + version but not the stale
    # "Connected in Xs" line — that timer is only meaningful at connect time.
    # Plain `clear` is left alone for a fully blank screen.
    function clear-greet --description "clear the screen, then show the greeting"
        command clear
        _xxhc_root_banner
        _xxhc_fastfetch
        _xxhc_version_line
    end

    # Re-show the greeting when you return from an inner `ssh` hop, so it's obvious
    # you're back on this host. fish_postexec fires after every interactive command
    # (the commandline is $argv[1]); we act only when it was an ssh. Non-destructive
    # (no screen clear) and without the connect timer.
    function _xxhc_greet_after_ssh --on-event fish_postexec
        if string match -qr '^\s*ssh\s' -- "$argv[1]"
            echo ""
            _xxhc_fastfetch
            _xxhc_version_line
        end
    end
end

# Private staging dir for the history-transfer files, chosen by xxhc and passed in
# via XXH_STAGE_DIR (a per-user 0700 dir — $XDG_RUNTIME_DIR when available). Falls
# back sensibly for direct `xxh` use without xxhc. Keeps history out of shared /tmp.
function _xxhc_stage_dir
    if set -q XXH_STAGE_DIR; and test -n "$XXH_STAGE_DIR"
        echo $XXH_STAGE_DIR
    else if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
        echo $XDG_RUNTIME_DIR
    else
        echo /tmp
    end
end

if test -f $CURRENT_DIR/bin/atuin
    # Seed atuin DB with history from previous sessions on this host
    mkdir -p $XDG_DATA_HOME/atuin
    # Per-session filename (matches xxhc's $sid), for the same reason the export
    # file carries one: a per-host name is racy against a concurrent session's
    # teardown, which removes the pre-seed it thinks is its own.
    set -l preseed (_xxhc_stage_dir)/xxh_atuin_pre_$XXH_SSH_ALIAS
    test -n "$XXH_STAGE_ID"; and set preseed $preseed-$XXH_STAGE_ID
    set preseed $preseed.db
    if test -f $preseed
        cp $preseed $XDG_DATA_HOME/atuin/history.db
        rm -f $preseed
    end

    mkdir -p $XDG_CONFIG_HOME/atuin
    printf 'auto_sync = false\nsearch_mode = "fuzzy"\n' > $XDG_CONFIG_HOME/atuin/config.toml
    atuin init fish | source

    function _xxhc_export_history --on-event fish_exit
        # Export atuin history to the private staging dir so xxhc can retrieve it.
        if set -q XXH_SSH_ALIAS; and test -n "$XXH_SSH_ALIAS"
            set -l db $XDG_DATA_HOME/atuin/history.db
            # Per-session filename (matches xxhc's $sid) so concurrent sessions to
            # the same host don't overwrite each other's export.
            set -l dst (_xxhc_stage_dir)/xxh_atuin_$XXH_SSH_ALIAS
            test -n "$XXH_STAGE_ID"; and set dst $dst-$XXH_STAGE_ID
            set dst $dst.db
            if test -f $db
                # Best-effort: if the host has the sqlite3 CLI, fold the WAL into
                # the main file so we can ship one consistent file. We do NOT rely
                # on it — we also copy any -wal/-shm sidecars, so no freshly-typed
                # history is lost on hosts without sqlite3 (atuin uses WAL mode).
                # The local side checkpoints again, where sqlite3 is guaranteed.
                command -q sqlite3; and sqlite3 $db "PRAGMA wal_checkpoint(TRUNCATE);" 2>/dev/null
                cp $db $dst 2>/dev/null; and chmod 600 $dst 2>/dev/null
                for ext in -wal -shm
                    test -f $db$ext; and cp $db$ext $dst$ext 2>/dev/null; and chmod 600 $dst$ext 2>/dev/null
                end
            end
        end

        # Remove fish's generated_completions before xxh's +hhr cleanup runs.
        # On NFS home directories, files open during completion generation leave
        # .nfsXXXX stubs that cause rm to fail with "Directory not empty".
        # Removing this dir here lets xxh's chmod + rm -rf succeed cleanly.
        rm -rf $XDG_DATA_HOME/fish 2>/dev/null
    end
end

# Runs on both clean exit and SIGHUP (VPN drop, terminal crash, lost connection).
# Deletes THIS session's home immediately so other users can't see it even if
# local xxhc never runs. Safe to delete while running: open file descriptors hold
# the inodes alive until exit.
#
# It used to delete the fixed ~/.xxh. With concurrent sessions that meant deleting
# a *peer's* live environment and its unexported history, which is exactly how a
# second connect broke the first one.
function _xxhc_cleanup_home --on-event fish_exit
    # $XXH_HOME is an environment variable, so guard the values that would turn
    # this into `rm -rf ~` or worse before letting rm -rf near it.
    set -q XXH_HOME; or return
    test -n "$XXH_HOME"; or return
    test "$XXH_HOME" = /; and return
    test "$XXH_HOME" = "$HOME"; and return
    test "$XXH_HOME" = "$USER_HOME"; and return
    # Must look like an xxh home: .xxh, or .xxh-<pid>-<epoch>. Anything else is
    # not ours to delete.
    string match -qr '/\.xxh(-[0-9]+-[0-9]+)?$' -- "$XXH_HOME"; or return
    rm -rf $XXH_HOME 2>/dev/null
end

cd ~
