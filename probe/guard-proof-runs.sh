#!/bin/bash
# Measure 2 of the plan: 10 exact runs of one commit alone, then 10 beside a loop of all test files. Each run writes its log into a folder.
# The tests use 3 processes, so both fit into a job with 8 cores and 14 GB. Run it in the root of a checkout: probe/guard-proof-runs.sh <history folder>
history=$1
mkdir -p "$history"
run_exact() {
    GIULIA_MEASURES_HOME="$history" julia --startup-file=no --project test/run-measures.jl exact > "$history/$1.log" 2>&1
    echo "$1: exit $?, $(tail -1 "$history/$1.log"), at $(date +%H:%M:%S), load $(cut -d' ' -f1 /proc/loadavg)"
}
for index in $(seq 1 10); do run_exact alone-$index; done
touch "$history/tests-run"
( while [ -f "$history/tests-run" ]; do
      julia --startup-file=no --project test/runtests.jl --processes 3 > "$history/tests-$(date +%H%M%S).log" 2>&1
  done ) &
loop=$!
sleep 20
for index in $(seq 1 10); do run_exact beside-$index; done
rm -f "$history/tests-run"
wait $loop
grep -h 'files passed\|did not pass' "$history"/tests-*.log
