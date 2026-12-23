complete -c after-update -f
set -l first 'test (count (commandline -opc)) -eq 1'
for flag in only:'Run only these sections' snapshot:'Save current settings as the baseline' lint:'Check that the config files parse' sections:'List the sections' help:'Usage'
    set -l f (string split -m1 : $flag)
    complete -c after-update -n $first -l $f[1] -d $f[2]
    # fish lists options only after a typed dash; offer them on a bare tab too
    complete -c after-update -n $first -a --$f[1] -d $f[2]
end
complete -c after-update -n '__fish_seen_argument -l only' -a '(after-update --sections)' -d 'Section'
