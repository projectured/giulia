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
# The definitions of a file, without the comment about the file. In a text of definitions, Giulia takes such a comment as the text of a group.
definitions() { sed '1,/^$/d' "$1"; }
{ definitions "$here/Things.gl"; cat "$folder/finished.gl"; definitions "$here/Program.gl"; } > "$folder/all.gl"
$giulia set "$branch" --from "$program" < "$folder/all.gl" > "$folder/set.out" || { cut -c1-2000 "$folder/set.out"; exit 1; }
$giulia merge giulia-compiler "$branch" --only run_code parse_code parse_written_code convert_julia_code showerror --with-used > "$folder/merge.out" || { cut -c1-2000 "$folder/merge.out"; exit 1; }
$giulia build "$branch" "run_random(Vector{String})" "$folder/program"
"$folder/program" new < "$folder/texts" > "$folder/new.out"
"$folder/program" written < "$folder/texts" > "$folder/written.out"
"$folder/program" finished > "$folder/finished.out"
python3 "$here/compare.py" "$folder"
