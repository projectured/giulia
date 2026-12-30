#!/bin/bash
# Part 3 of the proof of the executables: each call that the comparison `executables` wrote into a folder runs again in a container, which has no
# Giulia, no LLVM, no SQLite and no network. The output, the error output and the exit code must be those that the file gave on the machine
# that built it:
#
#   GIULIA_EXECUTABLES=<folder> julia --project test/run-comparisons.jl executables 50
#   probe/executables-in-container.sh <folder> [<image>]       # the image is ubuntu:22.04 when not given
#
# It needs podman and the image on this machine, and it starts one container for all calls. The folder has the files, a file `<round>.calls` for
# each round with a line for each call (the call, the file, the number of `run_<k>`, the argument as 1 for "" or 2 for "héllo", and the exit code), and the
# output and the error output of each call.

set -euo pipefail
folder=$(cd "$1" && pwd)
image=${2:-ubuntu:22.04}

podman run --rm --pull never --network none -v "$folder:/files:ro,z" "$image" sh -c '
    # The comparison ends a file at a missing form, so this run does it too.
    export GIULIA_MISSING_FORM=stop
    # The files get the names that they had on the machine that built them, because a file names itself in its messages.
    cp -r /files /tmp/run && chmod +x /tmp/run/* && cd /tmp/run
    tab=$(printf "\t")
    cat ./*.calls > /tmp/calls
    calls=0
    different=0
    while IFS="$tab" read -r call file run argument code; do
        if [ "$argument" = 1 ]; then value=""; else value="héllo"; fi
        found=0
        ./"$file" "$run" "$value" > /tmp/output 2> /tmp/errors || found=$?
        calls=$((calls + 1))
        if [ "$found" != "$code" ] || ! cmp -s /tmp/output "$call.output" || ! cmp -s /tmp/errors "$call.errors"; then
            different=$((different + 1))
            [ "$different" -le 5 ] && echo "the call $call differs: exit code $found, $(head -c 200 /tmp/errors)"
        fi
    done < /tmp/calls
    outputs=$(ls ./*.output | wc -l)
    echo "$calls calls, $different differ, $outputs outputs"
    [ "$calls" = "$outputs" ] || { echo "the lists of the calls do not name each output"; exit 1; }
    echo "the C library: $(ldd --version 2>&1 | head -1)"
    echo "files of LLVM or SQLite: $(find / -xdev \( -iname "*llvm*" -o -iname "*sqlite*" \) 2>/dev/null | wc -l), giulia: $(command -v giulia || echo none)"
    [ "$different" = 0 ]
'
