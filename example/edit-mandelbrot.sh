#!/bin/sh
# Shows that the server compiles only what an edit changed. It edits a copy of mandelbrot.gl some times, and after each edit it builds the executable again:
#
#   sh example/edit-mandelbrot.sh <store> <executable>
#
# Each line says how many functions of the executable the server compiled, and the time of the edit and the build together. The executable of the last edit
# shows the set with other colors.
set -e
if [ $# -ne 2 ]; then
    echo "say a store and the name of the executable: sh example/edit-mandelbrot.sh store mandelbrot" >&2
    exit 2
fi
giulia=$1/giulia
executable=$2
if [ ! -x "$giulia" ]; then
    echo "there is no store in $1. To start one: sh example/start-store.sh $1" >&2
    exit 2
fi

# The program has its own branch, which ends with this script.
branch=edit-$$
number=$("$giulia" branch "$branch" main | sed -n 's/.*"program": \([0-9]*\).*/\1/p')
trap '"$giulia" delete-branch "$branch" > /dev/null' EXIT
text=$(cat "$(dirname "$0")/mandelbrot.gl")

# Changes the text with an expression of `sed`, sends the whole text to the server, and builds the executable.
edit() {
    text=$(echo "$text" | sed "$2")
    start=$(date +%s%N)
    answer=$(echo "$text" | "$giulia" set "$branch" --from "$number") || { echo "$answer" >&2; exit 1; }
    number=$(echo "$answer" | sed -n 's/^{"program": \([0-9]*\).*/\1/p')
    answer=$("$giulia" build "$branch" 'main()' "$executable") || { echo "$answer" >&2; exit 1; }
    time=$((($(date +%s%N) - start) / 1000000))
    counts=$(echo "$answer" | sed -n 's/.*"functions": \([0-9]*\), "compiled": \([0-9]*\).*/\2 of \1/p')
    printf '%-34s compiled %8s functions in %4d ms\n' "$1" "$counts" "$time"
}

edit "the whole program" ""
edit "a longer comment" "s/^# Red, green and blue in one number\./& Each one has 8 bits./"
edit "a picture with 1200 x 800 pixels" "s/^const WIDTH = 900/const WIDTH = 1200/; s/^const HEIGHT = 600/const HEIGHT = 800/"
edit "back to 900 x 600 pixels" "s/^const WIDTH = 1200/const WIDTH = 900/; s/^const HEIGHT = 800/const HEIGHT = 600/"
edit "other colors" "s/rounds \* 9/rounds * 2/; s/rounds \* 13/rounds * 4/"
