#!/bin/sh
# Measures the two forms of a test of the server in Giulia, without Julia: the time of each command in a test, of an edit beside these tests, and of the seed that
# a test with a server of its own starts:
#
#   sh probe/server-tests.sh <an empty folder>
#
# The plan is `plan/pending/the-system-needs-no-julia.md`, section 15.

set -e
folder=$(cd "$1" && pwd)
root=$(cd "$(dirname "$0")/.." && pwd)
export GIULIA_PROBE_FOLDER="$folder"
mkdir "$folder/stores" "$folder/own"
cd "$root"
[ -x giulia ] || sh runtime/compile.sh giulia
cp giulia "$folder/own/"
cp -r seed "$folder/own/"
./giulia start "$folder/store" > "$folder/server.log" &
server=$!
trap 'kill $server' EXIT
until grep -q "The server is ready" "$folder/server.log"; do kill -0 $server; sleep 0.1; done
giulia="$folder/store/giulia"

# The answer of a command is in the file `answer`. Print the time of the command, and what the answer says about the tests.
measure() {
    name=$1
    shift
    start=$(date +%s%N)
    "$@" > "$folder/answer"
    echo "$name: $((($(date +%s%N) - start) / 1000000)) ms $(grep -o '"passed": [0-9]*' "$folder/answer")"
}
edit() { "$giulia" set probe --from "$("$giulia" show probe | sed -n '1s/^# program \([0-9]*\).*/\1/p')" "$@"; }

"$giulia" branch probe server > /dev/null
measure "the edit with the two tests" edit probe/ServerTests.gl --whole < probe/ServerTests.gl
measure "an edit of a function that nobody calls" edit <<'END'
function get_unused_number()
    return 1
end
END
measure "a seed of the branch" "$giulia" write-seed probe "$folder/seed"
"$giulia" test probe --again > "$folder/answer"
cat "$folder/times"
