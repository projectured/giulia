#!/bin/bash
# Measure 3 of the plan: an exact run for each of the ten changes with a known cost, one at a time in a detached checkout.
# Run it in a job with 8 cores: probe/guard-proof-changes.sh <checkout> <history folder> [<number>...]
checkout=$1; history=$2; shift 2
numbers=${@:-1 2 3 4 5 6 7 8 9 10}
mkdir -p "$history"
cd "$checkout" || exit 2
for number in $numbers; do
    git checkout -q -- .
    python3 "$(dirname "$0")/guard-proof-change.py" "$checkout" $number || { echo "change $number: does not apply"; continue; }
    GIULIA_MEASURES_HOME="$history" julia --startup-file=no --project test/run-measures.jl exact > "$history/change-$number.log" 2>&1
    status=$?
    stops=$(grep -c 'worse than its record\|better than its record\|over its limit' "$history/change-$number.log")
    echo "change $number: exit $status, $stops rows out of their rules, at $(date +%H:%M:%S), load $(cut -d' ' -f1 /proc/loadavg)"
done
git checkout -q -- .
