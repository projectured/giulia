#!/bin/sh
# run.sh <giulia> <folder> <seed> [count]: compares what random texts give as new code, as finished code and in stock Julia. `giulia` is the command of a store whose server runs and that has
# the branch `library` (`giulia load library library`). The folder gets the files of the run.
set -e
giulia=$1 folder=$2 seed=$3 count=${4:-1000} here=$(cd "$(dirname "$0")" && pwd)
branch=texts-$seed-$$
mkdir -p "$folder"
python3 "$here/generate.py" "$seed" "$count" "$folder"
julia --startup-file=no "$here/julia.jl" "$folder"
program=$($giulia branch "$branch" library | grep -o '"program": [0-9]*' | grep -o '[0-9]*$')
cat "$here/Things.gl" "$folder/finished.gl" "$here/Program.gl" | $giulia set "$branch" --from "$program" > "$folder/set.out"
$giulia merge giulia-compiler "$branch" --only run_code parse_code showerror --with-used > "$folder/merge.out"
$giulia build "$branch" "run_random(Vector{String})" "$folder/program"
"$folder/program" < "$folder/texts" > "$folder/new.out"
"$folder/program" finished > "$folder/finished.out"
python3 "$here/compare.py" "$folder"
