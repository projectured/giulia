#!/bin/bash
# test-branch.sh <branch> [--compare <kind>,<kind>...]: GitHub tests the merge of a branch with `main`, and nothing lands.
#
# The command pushes the merge as the branch `queue/test-<branch>`. Its run is that of an entry of the queue, but it is no entry: land.sh takes only the names that start with a number. The first
# parent of the merge is also not the newest `main`, so the merge is never the next commit of the queue. The run needs the machines of the lands, so only one such branch is there at a time.
#
# `--compare` names the comparisons that GitHub also runs. The exit code is 2 when the branch can not get a run, and 3 when GitHub gave no answer.
set -euo pipefail

fail() { echo "$2" >&2; exit "$1"; }
usage="say a branch, and with --compare the kinds of the comparisons: test-branch.sh facts --compare proof,merges"
branch= kinds=
while [ $# -gt 0 ]; do
  case $1 in
    --compare) kinds=${2-}; shift ;;
    -*) fail 2 "$usage" ;;
    *) [ -z "$branch" ] || fail 2 "$usage"; branch=$1 ;;
  esac
  shift || fail 2 "$usage"
done
[ -n "$branch" ] || fail 2 "$usage"
[[ "$kinds" =~ ^([a-z-]+(,[a-z-]+)*)?$ ]] || fail 2 "$usage"
change=$(git rev-parse -q --verify "refs/heads/$branch^{commit}") || fail 2 "there is no branch $branch"

known=$({ git show "$change:test/run-comparisons.jl" | sed -nE 's/^    "([a-z-]+)" => \(; helper.*/\1/p'
          git show "$change:comparison/compare.jl" | sed -nE 's/^    ([a-z]+) = \(; file.*/\1/p'; } 2> /dev/null || true)
if [ -n "$kinds" ] && [ -n "$known" ] && unknown=$(grep -vxF "$known" <<< "${kinds//,/$'\n'}"); then
  fail 2 "there is no comparison $(paste -sd' ' <<< "$unknown"). The comparisons are $(sort <<< "$known" | paste -sd' ')"
fi

git fetch -q origin '+refs/heads/main:refs/remotes/origin/main' && others=$(git ls-remote origin 'refs/heads/queue/test-*') || fail 3 "GitHub gives no answer"
[ -z "$others" ] || fail 2 "there is a test already. When its run ended, remove it: git push origin :$(head -1 <<< "$others" | sed 's|.*refs/heads/||')"

main=$(git rev-parse origin/main)
tree=$(git merge-tree --write-tree --name-only --no-messages "$main" "$change") ||
  fail 2 "$branch has a conflict with main. Merge it by hand, and start the command again. The files: $(tail -n +2 <<< "$tree" | sort -u | paste -sd' ')"
message="Test $branch: $(git log -1 --no-merges --format=%s "$change")"
[ -z "$kinds" ] || message+=$'\n\n'"Comparisons: ${kinds//,/ }"
commit=$(git commit-tree "$tree" -p "$main^1" -p "$change" -m "$message")
name="queue/test-$branch"
git push -q origin "$commit:refs/heads/$name" 2> >(grep -v '^remote:' >&2) || fail 3 "GitHub did not take $name"
echo "GitHub tests $name, commit ${commit:0:8}. Its run: gh run list --branch $name"
echo "When the run ended, remove it: git push origin :$name"
