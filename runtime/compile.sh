#!/bin/sh
# Compiles the run process `giulia`, with the small run process of an executable inside it:
#
#   sh runtime/compile.sh <path of giulia> [<options of cc>]
#
# Both come from one set of object files. The small run process is `ExecutableMain.c` and each other file but `Main.c`, and the linker keeps only
# the code that `run_executable` reaches. It needs no exported names. `giulia` is `Main.c` and each other file but `ExecutableMain.c`, and
# `ExecutableBytes.S` puts the small run process into it. The server calls functions of `giulia` by name, so `giulia` exports its names.
#
# The C compiler joins no two operations on floats into one, so a float has the same bits on each processor, as in Julia.
# Each function keeps its frame pointer, so that `throw` can walk the frames of the run.

set -e
path=$1
shift
folder=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
options="-std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -ffp-contract=off -fno-omit-frame-pointer"

processes=""
for source in "$folder"/*.c; do
    cc $options "$@" -ffunction-sections -fdata-sections -c "$source" -o "$work/$(basename "$source" .c).o" &
    processes="$processes $!"
done
for process in $processes; do
    wait "$process"
done
objects=$(ls "$work"/*.o | grep -v -e '/Main\.o$' -e '/ExecutableMain\.o$')

cc $options "$@" -Wl,--gc-sections -o "$work/executable" "$work/ExecutableMain.o" $objects
cc "$@" -DEXECUTABLE_PATH="\"$work/executable\"" -c "$folder/ExecutableBytes.S" -o "$work/ExecutableBytes.o"
cc $options "$@" -rdynamic -o "$path.new" "$work/Main.o" $objects "$work/ExecutableBytes.o"
mv -f "$path.new" "$path"
