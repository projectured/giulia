#!/bin/bash
# A hello world from a new clone to a file that runs without Giulia, with the time and the space of each step. It needs no Julia:
#
#   probe/hello-world.sh [runs]       # runs: the count of the runs of each file for the time of a run, 1000 when not given
#
# It clones the commit of HEAD into a new folder, compiles the command `giulia`, starts the server from the seed, writes the program
# below into the branch `main`, builds the file `hello`, and runs it beside the same program in C. At its end, it stops the server and
# removes the folder. The tools `perf`, `strace`, `/usr/bin/time` and `bwrap` give more measures when the machine has them.

set -euo pipefail
runs=${1:-1000}
repository=$(git rev-parse --show-toplevel)
folder=$(mktemp -d "${TMPDIR:-/var/tmp}/giulia-hello-world.XXXXXX")
server=0
stop() {
    if [ "$server" != 0 ]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi
    rm -rf "$folder"
}
trap stop EXIT

milliseconds() { echo $(( $(date +%s%N) / 1000000 )); }
has() { command -v "$1" > /dev/null; }
# The time of a command in ms; its output goes away.
time_of() { local start; start=$(milliseconds); "$@" > /dev/null; echo $(( $(milliseconds) - start )); }

cat > "$folder/hello.gl" << 'EOF'
const LIBC = "libc.so.6"

# Writes a text to the standard output.
function write_text(text::String)
    return ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
end

# Prints a greeting. An executable starts here.
function hello()
    write_text("Hello, world!\n")
end

# The write of an empty text writes 0 bytes.
function test_write_text()
    return write_text("") == 0
end
EOF
printf '#include <stdio.h>\nint main(void) { puts("Hello, world!"); return 0; }\n' > "$folder/hello-c.c"

echo "commit $(git -C "$repository" rev-parse --short HEAD), $(nproc) processors"
git clone -q "$repository" "$folder/giulia"
cd "$folder/giulia"

echo
echo "== the clone"
start=$(milliseconds)
cc -std=c11 -D_GNU_SOURCE -O2 -rdynamic -o giulia runtime/*.c
echo "compile of the command giulia:  $(( $(milliseconds) - start )) ms, $(stat -c %s giulia) bytes"
start=$(milliseconds)
./giulia start "$folder/store" > "$folder/server.log" 2>&1 &
server=$!
until [ -x "$folder/store/giulia" ] && "$folder/store/giulia" list main > /dev/null 2>&1; do
    kill -0 "$server" 2>/dev/null || { cat "$folder/server.log"; exit 1; }
    sleep 0.05
done
echo "first start of the server:      $(( $(milliseconds) - start )) ms to the first answer"
echo "server:                         $(grep -E '^Pss_Anon:' /proc/$server/smaps_rollup | tr -s ' ' | cut -d' ' -f2) kB of its own memory, $(grep -E '^Rss:' /proc/$server/smaps_rollup | tr -s ' ' | cut -d' ' -f2) kB resident"
cd "$folder"
giulia=store/giulia

echo
echo "== the program"
start=$(milliseconds)
answer=$($giulia set main --from 1 < hello.gl)
echo "set:                            $(( $(milliseconds) - start )) ms"
echo "  $answer"
[ "$($giulia show main | grep -c 'function hello()')" = 1 ]

echo
echo "== the build"
for round in first again; do
    start=$(milliseconds)
    answer=$($giulia build main 'hello()' hello)
    echo "build, $round:$(printf '%*s' $(( 24 - ${#round} )) '')$(( $(milliseconds) - start )) ms, sha256 $(sha256sum hello | cut -c1-16)"
    echo "  $answer"
done
printf 'list main, 5 times:            '; for _ in 1 2 3 4 5; do printf '%s ' "$(time_of $giulia list main)"; done; echo ms
printf 'test main, 5 times:            '; for _ in 1 2 3 4 5; do printf '%s ' "$(time_of $giulia test main)"; done; echo ms
printf 'build again, 5 times:          '; for _ in 1 2 3 4 5; do printf '%s ' "$(time_of $giulia build main 'hello()' hello)"; done; echo ms

echo
echo "== the parts of the file"
python3 -I - "$folder/hello" "$folder/giulia/giulia" << 'EOF'
import struct, sys
data = open(sys.argv[1], "rb").read()
command = open(sys.argv[2], "rb").read()
list_place, mark = struct.unpack("<q8s", data[-16:])
slots, blocks, start_slot, start_caller, form, code_place, code_size, source_size = struct.unpack("<8q", data[list_place:list_place + 64])
source_place = list_place + 64 + 16 * blocks
source = data[source_place:source_place + source_size].decode()
print(f"run process   {len(command):7} bytes, the bytes of the command giulia: {data[:len(command)] == command}")
print(f"list          {64 + 16 * blocks:7} bytes, {blocks} blocks, highest slot {slots}")
print(f"source        {source_size:7} bytes: {source.strip().replace(chr(10), ', ')}")
print(f"padding       {code_place - source_place - source_size:7} bytes")
print(f"code          {code_size:7} bytes")
print(f"end           {16:7} bytes, mark {mark.decode()}")
print(f"all           {len(data):7} bytes")
EOF

echo
echo "== the store"
du -sh store | cut -f1 | sed 's/^/all:  /'
ls -l store | awk 'NR > 1 && $5 > 0 { printf "%-18s %10d bytes\n", $9, $5 }'
[ -d store/server ] && echo "server/            $(du -sb store/server | cut -f1) bytes"

echo
echo "== the run, $runs times"
cc -O2 -o hello-c hello-c.c
[ "$(./hello)" = "Hello, world!" ]
for file in hello hello-c; do
    echo "$file: $(stat -c %s $file) bytes"
    if has perf && perf stat -r 1 true > /dev/null 2>&1; then
        perf stat -r "$runs" "./$file" 2>&1 > /dev/null | grep -E 'task-clock|elapsed|page-faults' | sed -E 's/ +/ /g; s/^/ /'
    else
        start=$(date +%s%N); for _ in $(seq "$runs"); do "./$file" > /dev/null; done
        echo "  $(( ($(date +%s%N) - start) / runs / 1000 )) µs for each run"
    fi
    if [ -x /usr/bin/time ]; then echo "  peak memory: $(/usr/bin/time -f %M "./$file" 2>&1 > /dev/null) kB"; fi
    if has strace; then strace -f -o "$folder/trace" "./$file" > /dev/null; echo "  system calls: $(grep -vc '+++' "$folder/trace")"; fi
done
if has strace; then
    strace -o "$folder/trace" ./hello > /dev/null
    echo "the region of hello: $(grep -m1 MAP_NORESERVE "$folder/trace" | sed -E 's/^mmap\(NULL, ([0-9]+).*/\1/') bytes of addresses, without memory"
fi

echo
echo "== without Giulia"
if has bwrap && bwrap --ro-bind / / true 2> /dev/null; then
    output=$(bwrap --unshare-all --ro-bind "$folder/hello" /hello \
        --ro-bind /lib/x86_64-linux-gnu/libc.so.6 /lib/x86_64-linux-gnu/libc.so.6 \
        --ro-bind /lib64/ld-linux-x86-64.so.2 /lib64/ld-linux-x86-64.so.2 --proc /proc /hello)
    echo "a container with only the file, the C library and its loader: $output"
else
    echo "bwrap can not make a container here"
fi
output=$(sh -c "ulimit -v 1000000; ./hello" 2>&1) || true
echo "with ulimit -v 1000000: $output"
