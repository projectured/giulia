#!/bin/sh
# From an empty folder to an executable: puts the towers of Hanoi of `hanoi.gl` into a new store, builds the file `hanoi`, and runs it.
#
#   sh example/hanoi.sh <new folder> [<number of disks>]
#
# The shell shows each step before it runs it. The first start of a server compiles it from its source, which takes some seconds.
set -e
if [ $# -eq 0 ]; then
    echo "say a new folder, and then the number of disks: sh example/hanoi.sh hanoi 3" >&2
    exit 2
fi
folder=$1
count=${2:-3}
clone=$(cd "$(dirname "$0")/.." && pwd)
if [ -e "$folder/hanoi" ]; then
    echo "$folder has the executable of this example already: run it with $folder/hanoi $count, or say a new folder" >&2
    exit 2
fi

# The version of `giulia` is the hash of its source files, in the order of the bytes of their names. `runtime/compile.sh` computes the same one.
export LC_ALL=C
is_current() {
    [ "$("$clone/giulia" runtime-version 2> /dev/null)" = "$(cat "$clone"/runtime/* | sha256sum | cut -c 1-64)" ]
}

wait_for_server() {
    until grep -q "The server is ready" server.log; do
        kill -0 "$server" 2> /dev/null || { cat server.log >&2; exit 1; }
        sleep 0.2
    done
}
set -v

# Compile the command `giulia`. A clone needs this one time, and again after a `git pull` that changes the folder `runtime`.
is_current || sh "$clone/runtime/compile.sh" "$clone/giulia"

# Start a server in the new folder. It keeps the program in the folder `store`, and it ends with this script.
mkdir -p "$folder" && cd "$folder"
"$clone/giulia" start store > server.log 2>&1 &
server=$!
trap 'kill $server' EXIT
wait_for_server

# Put the program into the branch `main`. In a new store, this branch has an empty program, which is program 1.
store/giulia set main --from 1 < "$clone/example/hanoi.gl"

# Write a file that runs the function `solve_hanoi` with the arguments of its command line.
store/giulia build main 'solve_hanoi(Vector{String})' hanoi

# Run it. The file needs no server and no Giulia.
./hanoi "$count"
