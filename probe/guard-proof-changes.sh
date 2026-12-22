#!/bin/bash
# Measure 3 of the plan: exact runs with each of the ten changes with a known cost, one at a time in a detached checkout. A row that breaks its rule in
# one group stops the whole exact run, so each change runs the groups that must notice it, and all groups only when these do not stop. The number 0
# is the checkout without a change, which must hold each rule.
# Run it in a job with 8 cores: probe/guard-proof-changes.sh <checkout> <history folder> [<number>...]
scripts=$(cd "$(dirname "$0")" && pwd); checkout=$1; history=$2; shift 2
numbers=${@:-0 1 2 3 4 5 6 7 8 9 10}
declare -A groups=([0]="cycles queries programs" [1]="programs" [2]="programs" [3]="cycles" [4]="cycles" [5]="cycles queries" [6]="cycles" [7]="programs" [8]="programs"
                   [9]="programs" [10]="programs")
mkdir -p "$history"
cd "$checkout" || exit 2
run_exact() {   # <name of the log> [<group>...]
    local log="$history/$1.log"; shift
    local start=$SECONDS
    GIULIA_MEASURES_HOME="$history" julia --startup-file=no --project test/run-measures.jl exact "$@" > "$log" 2>&1
    status=$?
    stops=$(grep -c 'worse than its record\|better than its record\|over its limit' "$log")
    echo "$(basename "$log" .log) ${*:-all groups}: exit $status, $stops rows out of their rules, $((SECONDS - start)) s, load $(cut -d' ' -f1 /proc/loadavg)"
}
for number in $numbers; do
    git checkout -q -- .
    [ "$number" = 0 ] || python3 "$scripts/guard-proof-change.py" "$checkout" "$number" || { echo "change $number: does not apply"; continue; }
    options=(); for group in ${groups[$number]}; do options+=(--only "$group"); done
    run_exact "change-$number" "${options[@]}"
    [ "$number" = 0 ] || [ $status != 0 ] || run_exact "change-$number-all"
done
git checkout -q -- .
