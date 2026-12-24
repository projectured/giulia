#!/bin/sh
# Runs a program that `early-release.jl` compiled, follows sampled values of the run, and writes when each one dies. `runtime/Machine.c` with
# `early-release.patch` describes the lines of the report, `<name>.<seed>.report`.
#
#   sh probe/early-release.sh <folder> <bytes between two samples> <seed> <name of a program> ...
set -e
folder=$1 bytes=$2 seed=$3
shift 3
for name in "$@"; do
    report="$folder/$name.$seed.report"
    GIULIA_EARLY_REPORT="$report" GIULIA_EARLY_BYTES=$bytes GIULIA_EARLY_SEED=$seed \
        "$(cat "$folder/runtime")" run-functions "$folder/$name.code" < "$folder/$name.request" > "$folder/$name.$seed.answer"
    tail -n 1 "$report" | grep '^Z '
done
