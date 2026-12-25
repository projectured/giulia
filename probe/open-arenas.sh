#!/bin/sh
# Runs a program that `early-release.jl` compiled with `open-arenas.patch`, once without and once with the hooks, and compares the two answers. The run with the hooks frees the
# values of each block at its end, so a value that is free too early changes the answer. `runtime/Machine.c` with the patch describes the report, `<name>.arenas`.
#
#   sh probe/open-arenas.sh <folder> <name of a program> ...
set -e
folder=$1
shift
run() { "$(cat "$folder/runtime")" run-functions "$folder/$1.code" < "$folder/$1.request" > "$folder/$1.answer"; }
for name in "$@"; do
    GIULIA_ARENA_CHECK=1 GIULIA_ARENA_REPORT="$folder/$name.arenas" run "$name"
    run "plain:$name"
    cmp "$folder/$name.answer" "$folder/plain:$name.answer"
    grep '^Z ' "$folder/$name.arenas"
done
