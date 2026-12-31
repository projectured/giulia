#!/bin/sh
# Starts the server of a store, and returns when it is ready:
#
#   sh example/start-store.sh <store>
#
# The store is a folder, which the first start creates. This start compiles the server from its source, which takes some seconds. The server works until its
# process ends: the last line says how to stop it. With a server that works already, the script starts nothing. It prints each command that it runs.
set -e
if [ $# -ne 1 ]; then
    echo "say the folder of the store: sh example/start-store.sh store" >&2
    exit 2
fi
store=$1
clone=$(cd "$(dirname "$0")/.." && pwd)

# Prints what the next command is for, and the command.
explain() {
    printf '\n# %s\n$ %s\n' "$1" "$2"
}

if [ -x "$store/giulia" ]; then
    explain "Ask the store for its branches, to see if its server works:" "$store/giulia branches"
    if "$store/giulia" branches > /dev/null 2>&1; then
        echo "The server of $store works already."
        exit
    fi
    echo "The server of $store does not work."
fi

# Compile the command `giulia`, if the clone has none or one of an older source. Its version is the hash of its source files, in the order of the bytes of
# their names. `runtime/compile.sh` computes the same one.
export LC_ALL=C
if [ "$("$clone/giulia" runtime-version 2> /dev/null)" != "$(cat "$clone"/runtime/* | sha256sum | cut -c 1-64)" ]; then
    explain "Compile the command giulia from its C files. This is necessary one time for each version of these files:" "sh $clone/runtime/compile.sh $clone/giulia"
    sh "$clone/runtime/compile.sh" "$clone/giulia"
fi

mkdir -p "$store"
explain "Start the server of the store in the background. The first start compiles the server from its source:" "$clone/giulia start $store > $store/server.log &"
nohup "$clone/giulia" start "$store" > "$store/server.log" 2>&1 < /dev/null &
server=$!
until grep -q "The server is ready" "$store/server.log"; do
    kill -0 "$server" 2> /dev/null || { cat "$store/server.log" >&2; exit 1; }
    sleep 0.1
done
echo "The server of $store is ready. To stop it: kill $server"
