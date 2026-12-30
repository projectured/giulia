#!/bin/sh
# Builds the versions of the small program, runs the first changes and then 1,000 random ones, and shows that the comparison of the walk finds a missed code.
#
#   sh probe/program-changes/run.sh <folder> [--new]
set -e
folder=$(dirname "$0")
julia --project "$folder/start.jl" "$@"
julia --startup-file=no "$folder/first-changes.jl" "$1" || echo "the first changes have faults"
julia --startup-file=no "$folder/special-cases.jl" "$1"
julia --startup-file=no "$folder/random-changes.jl" "$1" 1000 1
julia --project "$folder/without-readers.jl" "$1"
