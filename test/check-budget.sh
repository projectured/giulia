#!/bin/bash
# check-budget.sh <folder> [--limit <share>], in a checkout of Giulia: checks the budget of the test files of `main`, one time each day. A land does not
# check it, because GitHub can not count instructions.
#
# The folder keeps a checkout of `main`, the shares of each check in `budget.tsv`, and the findings. All files run two times and the last run counts,
# because the first run of new code also pays for the work of Julia to compile it. The second run can still be some points too high. So when it is over the
# limit, all files run again, at most two times, until two runs one after the other differ by less than 1 point. The limit, 100 % without the option, is for
# the files that a run without a name has, and the script also says the share of all files with those that only GitHub runs. When the last run needs more
# than the limit, or when a file did not pass, the script writes a finding: the files that grew and the lands since the last check. The exit code is 0
# within the limit and also when `main` did not move, 1 with a finding, and 2 when the script can not run.
set -euo pipefail

fail() { echo "$1" >&2; exit 2; }
usage="say a folder, and with --limit the share of the budget: check-budget.sh ../giulia-budget --limit 100"
folder=${1-} limit=100
[ -n "$folder" ] && [ "${folder#-}" = "$folder" ] || fail "$usage"
if [ $# -gt 1 ]; then [ $# = 3 ] && [ "$2" = --limit ] && [[ "$3" =~ ^[0-9]+$ ]] || fail "$usage"; limit=$3; fi
mkdir -p "$folder"
folder=$(cd "$folder" && pwd) history=$folder/budget.tsv

git fetch -q origin '+refs/heads/main:refs/remotes/origin/main' || fail "GitHub gives no answer"
commit=$(git rev-parse --short origin/main)
last=$([ ! -f "$history" ] || tail -1 "$history" | cut -f2)
if [ "$commit" = "$last" ]; then echo "main is $commit, as in the last run"; exit 0; fi
if [ -d "$folder/main" ]; then git -C "$folder/main" checkout -q --detach origin/main; else git worktree add -q --detach "$folder/main" origin/main; fi
cd "$folder/main"

# Each file has a line such as `StoreTest   16,918 checks   3.2 s   0.9 %`, and the last line of the results ends with `89.2 % of the budget`. The share
# with the files of GitHub has a line of its own. With 4 processes, the files need more than 8 GB, and a test whose own process the system ends does not pass.
total="" shares=""
for number in 1 2 3 4; do
  before=$total
  julia --project test/runtests.jl --part 1/1 --processes 3 > "$folder/run.txt" 2>&1 || true
  total=$(sed -nE 's/^.* checks, .* s, ([0-9.]+) % of the budget$/\1/p' "$folder/run.txt")
  shares="$shares${shares:+, }${total:-no share}"
  if [ $number -ge 2 ] && awk -v now="$total" -v before="$before" -v limit=$limit 'BEGIN {change = now - before; exit !(now <= limit || (change < 1 && change > -1))}'; then break; fi
done
whole=$(sed -nE 's/^with the files that only GitHub runs: ([0-9.]+) % of the budget$/\1/p' "$folder/run.txt")
[ -n "$total" ] && [ -n "$whole" ] || fail "the run gave no share of the budget: $folder/run.txt"
get_shares() { sed -nE 's/^(\w+Test) .* ([0-9.]+) %$/\1\t\2/p' "$folder/run.txt"; }
day=$(date +%F)
{ get_shares; printf 'here\t%s\nall\t%s\n' "$total" "$whole"; } | sed "s/^/$day\t$commit\t/" >> "$history"
failed=$(grep -E ' files did not pass, ' "$folder/run.txt" || true)
echo "main $commit needs $total % of the budget, and the limit is $limit %. With the files that only GitHub runs, it is $whole %"
echo "the shares of the runs: $shares"
if [ -z "$failed" ] && awk "BEGIN{exit !($total <= $limit)}"; then exit 0; fi

finding=$folder/finding-$day-$commit.md
{
  echo "# The test files of main on $day"
  echo
  echo "The test files of \`main\` ($commit) that run on the machine of an agent need $total % of the budget, and the limit is $limit %. With the files that only"
  echo "GitHub runs, all files need $whole %. ${failed:-All files passed}. The shares of the runs: $shares."
  if [ -n "$last" ]; then
    printf '\n## The files that grew since %s\n\n| File | Before | Now |\n|---|---|---|\n' "$last"
    # A new file has the share 0 before. A growth below 0.2 points is not in the list.
    awk -F '\t' -v last="$last" -v commit="$commit" '$2 == last {before[$3] = $4} $2 == commit {now[$3] = $4}
      END {for (file in now) if (now[file] - before[file] >= 0.2) printf "%.1f\t| %s | %.1f %% | %.1f %% |\n", now[file] - before[file], file, before[file], now[file]}' \
      "$history" | sort -rn | cut -f2
    printf '\n## The lands since %s, with the test files that they changed\n\n' "$last"
    git log --first-parent --format=%h "$last..$commit" | while read -r land; do
      echo "- $(git log -1 --format='%h %s' "$land"): $(git diff --name-only "$land^1" "$land" -- test | xargs -rn1 basename | paste -sd' ')"
    done
  fi
  printf '\n## The run\n\n```\n%s\n```\n' "$(grep -vE '^\w+Test .* %$' "$folder/run.txt" | tail -40)"
} > "$finding"
notify-send "The test files of Giulia" "$total % of the budget: $finding" 2> /dev/null || true
echo "the finding is $finding"
exit 1
