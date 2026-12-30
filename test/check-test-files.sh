#!/bin/bash
# check-test-files.sh <folder>, in a checkout of Giulia: runs all test files of `main` with their limits, one time each day. A land does not check the limit
# of instructions, because GitHub can not count them.
#
# The folder keeps a checkout of `main`, the counts of each check in `counts.tsv`, and the findings. All files run one time. A file over its limit runs one
# more time in the same command, because the first run of new code also pays for the work of Julia to compile it. When a file did not pass, also because it
# needs more than its limit, the script writes a finding: the files that grew and the lands since the last check, and the comparisons that make fewer rounds
# than at the last finding, because such a change makes the check before a land weaker. The sum of all files has no limit. The exit code is 0 when all files
# passed and also when `main` did not move, 1 with a finding, and 2 when the script can not run.
set -euo pipefail

fail() { echo "$1" >&2; exit 2; }
folder=${1-}
[ $# = 1 ] && [ -n "$folder" ] && [ "${folder#-}" = "$folder" ] || fail "say a folder: check-test-files.sh ../giulia-checks"
mkdir -p "$folder"
folder=$(cd "$folder" && pwd) history=$folder/counts.tsv

git fetch -q origin '+refs/heads/main:refs/remotes/origin/main' || fail "GitHub gives no answer"
commit=$(git rev-parse --short origin/main)
last=$([ ! -f "$history" ] || tail -1 "$history" | cut -f2)
if [ "$commit" = "$last" ]; then echo "main is $commit, as in the last run"; exit 0; fi
if [ -d "$folder/main" ]; then git -C "$folder/main" checkout -q --detach origin/main; else git worktree add -q --detach "$folder/main" origin/main; fi
cd "$folder/main"

# Each file has a line such as `StoreTest   16,918 checks   3.2 s   7 % of the limit`, and the line with the results ends with `7,100 G instructions`. Three
# files at the same time can use 13 GB by their limits, so the job needs 14 GB: a test whose own process the system ends does not pass.
julia --project test/runtests.jl --part 1/1 --processes 3 > "$folder/run.txt" 2>&1 || true
total=$(sed -nE 's/^.* checks, .* s, ([0-9,]+) G instructions$/\1/p' "$folder/run.txt" | tr -d ,)
[ -n "$total" ] || fail "the run gave no count of the instructions: $folder/run.txt"
day=$(date +%F)
{ sed -nE 's/^([A-Z]\w+) .* ([0-9]+) % of the limit$/\1\t\2/p' "$folder/run.txt"; printf 'all\t%s\n' "$total"; } | sed "s/^/$day\t$commit\t/" >> "$history"
failed=$(grep -E ' files did not pass, |^the store .* did not pass: ' "$folder/run.txt" | paste -sd' ' || true)
echo "all test files of main $commit need $total G instructions. ${failed:-All files passed}"
[ -n "$failed" ] || exit 0

list_rounds() { git show "$1:test/run-comparisons.jl" 2> /dev/null | sed -nE 's/^ +"([a-z-]+)" => .* short = ([0-9]+),.*/\1 \2/p' | sort; }
# The name of a finding ends with its commit. Before the first finding, the first check stands for it.
found=$(ls "$folder" | sed -nE 's/^finding-.*-([0-9a-f]+)\.md$/\1/p' | tail -1)
fewer=$(join <(list_rounds "${found:-$(head -1 "$history" | cut -f2)}") <(list_rounds "$commit") | awk '$3 < $2 {printf "| %s | %s | %s |\n", $1, $2, $3}')
finding=$folder/finding-$day-$commit.md
{
  echo "# The test files of main on $day"
  echo
  echo "The run of \`main\` ($commit): $failed."
  if [ -n "$last" ]; then
    printf '\n## The files that grew since %s\n\n| File | Before | Now |\n|---|---|---|\n' "$last"
    # The numbers are shares of the limit of the file. A new file has the share 0 before, and a growth of 1 point is not in the list.
    awk -F '\t' -v last="$last" -v commit="$commit" '$2 == last {before[$3] = $4} $2 == commit {now[$3] = $4}
      END {for (file in now) if (file != "all" && now[file] - before[file] >= 2) printf "%d\t| %s | %d %% | %d %% |\n", now[file] - before[file], file, before[file], now[file]
           printf "0\t| all files | %d G | %d G |\n", before["all"], now["all"]}' "$history" | sort -rn | cut -f2
    printf '\n## The lands since %s, with the test files that they changed\n\n' "$last"
    git log --first-parent --format=%h "$last..$commit" | while read -r land; do
      echo "- $(git log -1 --format='%h %s' "$land"): $(git diff --name-only "$land^1" "$land" -- test | xargs -rn1 basename | paste -sd' ')"
    done
  fi
  [ -z "$fewer" ] || printf '\n## The comparisons with fewer rounds before a land\n\n| Kind | Before | Now |\n|---|---|---|\n%s\n' "$fewer"
  printf '\n## The run\n\n```\n%s\n```\n' "$(grep -vE '^[A-Z]\w+ .* checks .* % of the limit$' "$folder/run.txt" | tail -40)"
} > "$finding"
notify-send "The test files of Giulia" "$failed: $finding" 2> /dev/null || true
echo "the finding is $finding"
exit 1
