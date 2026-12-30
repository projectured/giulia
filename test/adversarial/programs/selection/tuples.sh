#!/bin/bash
# tuples.sh <server> <server of main> <folder for the answers>: 7,040 random calls of methods with tuples with names (fault 320), beside stock Julia and main.
# It prints each call where the two servers differ, and the number of calls that main runs as Julia does and that the server does not. It needs 256 MB and 2 minutes.
# <server> is the file `giulia` of a build, with its folder `seed` beside it. The programs and the answers of main stay in the folder, so a second run is shorter.
L=$(cd "$(dirname "$0")" && pwd); mkdir -p "$3" && cd "$3" || exit 1
[ -s t320.txt ] || julia --startup-file=no -O0 --compile=min $L/gen320.jl 5 400 t320.txt
[ -s t320b.txt ] || julia --startup-file=no -O0 --compile=min $L/gen320b.jl 8 480 t320b.txt
run() { rm -f $2-$3 $2-$3.*; for f in $(seq 0 30 $4); do python3 -I $L/run.py $1 $2.txt $2-$3.$f $f $((f+30)); done; cat $2-$3.* > $2-$3; rm $2-$3.*; }
for t in "t320 399" "t320b 479"; do set -- "$1" "$2" "$3" $t; [ -s $4-main ] || run "$2" $4 main $5; run "$1" $4 new $5; echo "== $4: $(grep -c . $4-new) programs"; python3 -I $L/short.py $4.txt $4-new $4-main 40 | cut -c1-600; done
echo "== calls that main runs as Julia does, and this server does not:"; for t in t320 t320b; do python3 -I $L/short.py $t.txt $t-new $t-main 0; done | grep -E "winner .*main: right" | grep -v "new: right" | awk '{n+=$1} END {print n+0}'
