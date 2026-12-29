#!/bin/sh
# Compiles the run process `giulia`, with the small run process of an executable inside it:
#
#   sh runtime/compile.sh <path of giulia> [<options of cc>]
#
# Both come from one set of object files. The small run process is `ExecutableMain.c` and each other file but `Main.c` and the two files of a
# profile, and the linker keeps only the code that `run_executable` reaches. It needs no exported names. `giulia` is `Main.c` and each other file
# but `ExecutableMain.c`, and `ExecutableBytes.S` puts the small run process into it. `HelpBytes.S` puts the text of the help into it. The server calls
# functions of `giulia` by name, so `giulia` exports its names.
#
# An executable looks for each C library first in the folder `lib` beside the folder of its file, such as `bin/editor` and `lib/libSDL2.so`, and then in the
# system. Without `--disable-new-dtags`, the linker writes the newer form of this entry, which does not hold for the libraries that such a library needs.
#
# An executable that compiles new code calls functions of `giulia` too, so its run process is a copy of `giulia`. `giulia` itself takes its libraries only from the system. Its entry names a
# folder that no system has, and `giulia build` writes the folder of an executable into the copy (`server/Build.gl`). Both texts have the same length.
#
# The C compiler joins no two operations on floats into one, so a float has the same bits on each processor, as in Julia. The code has no marks for the
# shadow stack of the processor, because `Task.c` goes from the stack of one task to that of another one. It has no tables for a walk of the stack, because
# only a debugger or a profiler reads them, and they are a tenth of an executable. The option `-fasynchronous-unwind-tables` gives them back.
#
# The version of the run process is the SHA-256 of the files of this folder, in the order of the bytes of their names, and of the options of cc. So two C
# compilers give one version, and `giulia runtime-version` prints it. The version is a part of the key of a block and of the result of a test.

set -e
LC_ALL=C
export LC_ALL
path=$1
shift
folder=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
version=$({ cat "$folder"/*; printf '%s' "$*"; } | sha256sum | cut -c 1-64)
options="-std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -ffp-contract=off -fcf-protection=none -fno-asynchronous-unwind-tables -fno-unwind-tables -DRUNTIME_VERSION=\"$version\""

processes=""
for source in "$folder"/*.c; do
    cc $options "$@" -ffunction-sections -fdata-sections -c "$source" -o "$work/$(basename "$source" .c).o" &
    processes="$processes $!"
done
for process in $processes; do
    wait "$process"
done
objects=$(ls "$work"/*.o | grep -v -e '/Main\.o$' -e '/ExecutableMain\.o$')

cc $options "$@" -Wl,--gc-sections '-Wl,--disable-new-dtags,-rpath,$ORIGIN/../lib' -o "$work/executable" "$work/ExecutableMain.o" $(echo "$objects" | grep -v -e '/ProfileRun\.o$' -e '/Samples\.o$')
cc "$@" -DEXECUTABLE_PATH="\"$work/executable\"" -c "$folder/ExecutableBytes.S" -o "$work/ExecutableBytes.o"
cc "$@" -DHELP_PATH="\"$folder/Help.txt\"" -c "$folder/HelpBytes.S" -o "$work/HelpBytes.o"
cc $options "$@" -rdynamic '-Wl,--disable-new-dtags,-rpath,/giulia/no-lib' -o "$path.new" "$work/Main.o" $objects "$work/ExecutableBytes.o" "$work/HelpBytes.o"
mv -f "$path.new" "$path"
