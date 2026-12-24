#!/bin/bash
# The print of values in C beside a print in Giulia: the size of the run process of an executable with and without the print in C, the size of the
# executables of `print-in-giulia.gl`, the texts beside stock Julia, and the time of a print. It needs about a minute:
#
#   probe/print-in-giulia.sh <new folder>

set -euo pipefail
probe=$(cd "$(dirname "$0")" && pwd)
mkdir "$1" && cd "$1"

# Links the small run process of an executable as `runtime/compile.sh` does, with a change of `Print.c`.
measure_run_process() {
    cp -r "$probe/../runtime" "$1"
    sed -i "$2" "$1/Print.c"
    options="-std=c11 -D_GNU_SOURCE -O2 -w -ffp-contract=off -fcf-protection=none"
    for source in "$1"/*.c; do
        case $source in */Main.c | */ProfileRun.c | */Samples.c) continue ;; esac
        cc $options '-DRUNTIME_VERSION=""' -ffunction-sections -fdata-sections -c "$source" -o "${source%.c}.o" &
    done
    wait
    cc $options -Wl,--gc-sections -o "$1/process" "$1"/*.o
    echo "the run process, $1: $(stat -c %s "$1/process") bytes"
}
measure_run_process "with-all" ""
measure_run_process "without-the-tables-of-symbols" 's/if (is_identifier(symbol) || .*{$/if (symbol->count > 0) {/'
measure_run_process "without-the-print-of-values" 's/^static void show(Printer \*printer, int64_t type, const char \*value, int64_t typeinfo) {/&return;/'

for folder in compiler server seed library tools; do ln -s "$probe/../$folder" "$folder"; done      # what a start of a server reads beside its command
sh "$probe/../runtime/compile.sh" ./giulia
./giulia start store > server.log 2>&1 &
server=$!
trap 'kill $server' EXIT
until grep -q "The server is ready" server.log; do
    kill -0 "$server"
    sleep 0.2
done
store/giulia set main --from 1 < "$probe/print-in-giulia.gl" > answer.json
for function in 'print_nothing_at_all()' 'print_text()' 'print_number_label(Vector{String})' 'print_label(Vector{String})' 'print_any_value(Vector{String})' \
    'print_values(Vector{String})' 'print_nested(Vector{String})'; do
    file=${function%%(*}
    echo "$file: $(store/giulia build main "$function" "$file" | grep -o '"functions": [0-9]*\|"size": [0-9]*' | tr '\n' ' ')"
done
julia --startup-file=no "$probe/print-in-giulia.jl"
