#!/bin/sh
# Makes a new seed for git from the source of this clone:
#
#   sh server/make-seed.sh <folder>
#
# The new folder gets a copy of the source, and a server starts from it with the seed of this clone. LLVM 22 makes each block, because GitHub and Ubuntu 26.04 have this version, and a first start takes a block of
# the seed only with the version that made it. No block comes from the seed before. A server that starts with the new seed writes it again, until two seeds have the same code. The result is the folder `seed` in <folder>.
set -eu
llvm=libLLVM-22.so
if [ $# -ne 1 ]; then
    echo "say a new folder: sh server/make-seed.sh <folder>" >&2
    exit 2
fi
source=$(cd "$(dirname "$0")/.." && pwd)
mkdir "$1" "$1/clone"
cd "$1"
for name in compiler parser runtime seed server tools; do
    cp -r "$source/$name" clone
done
sh clone/runtime/compile.sh clone/giulia

for round in 1 2 3 4; do
    rm -f clone/seed/blocks
    GIULIA_LLVM=$llvm clone/giulia start "store-$round" > "log-$round" 2>&1 < /dev/null &
    server=$!
    until grep -q "The server is ready" "log-$round"; do
        if ! kill -0 "$server" 2> /dev/null; then
            cat "log-$round" >&2
            if grep -q "GIULIA_LLVM names no library" "log-$round"; then
                echo "The seed in git needs LLVM 22, and this system does not have it. Ubuntu has it in the package libllvm22." >&2
            fi
            exit 1
        fi
        sleep 0.1
    done
    "store-$round/giulia" write-seed server new-seed
    kill "$server"
    wait "$server" || true
    if cmp -s new-seed/code clone/seed/code && cmp -s new-seed/table clone/seed/table && cmp -s new-seed/source clone/seed/source; then
        mv new-seed seed
        echo "The round $round gave the seed that it started with. The new seed is $PWD/seed."
        exit
    fi
    rm -r clone/seed
    mv new-seed clone/seed
done
echo "4 rounds gave 4 different seeds." >&2
exit 1
