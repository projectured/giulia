#!/bin/bash
# land.sh <branch> [--compare <kind>,<kind>...]: lands a branch on `main` after GitHub tested it. The owner approves each land before.
#
# The queue is a chain of branches `queue/<number>-<branch>` on GitHub. Each entry is a merge of a branch with the entry before it, or with `main`.
# GitHub tests each entry, and `main` moves forward to an entry when it and all entries before it are green. So nothing else holds the state of the
# queue, and the script of any entry can land the entries before its own. The testing guide describes the queue. A branch `queue/test-<name>` of test-branch.sh is no entry.
#
# The first job that does not pass ends this command, which prints the failure. The command also stops the run of its entry when the entry leaves the queue.
#
# `--compare` names the short random comparisons that GitHub also runs. `--pause <seconds>` is the time between two looks, and `--patience <seconds>`
# the time in which GitHub must give a result. The exit code is 0 after the land, 1 when the tests did not pass, 2 when the branch can not
# enter the queue, and 3 when GitHub gave no result.
set -euo pipefail

fail() { echo "$2" >&2; exit "$1"; }
usage="say a branch, and with --compare the kinds of the random comparisons: land.sh facts --compare proof,merges"
branch= kinds= pause=30 patience=5400
while [ $# -gt 0 ]; do
  case $1 in
    --compare) kinds=${2-}; shift ;;
    --pause) pause=${2-}; shift ;;
    --patience) patience=${2-}; shift ;;
    -*) fail 2 "$usage" ;;
    *) [ -z "$branch" ] || fail 2 "$usage"; branch=$1 ;;
  esac
  shift || fail 2 "$usage"
done
[ -n "$branch" ] || fail 2 "$usage"
[[ "$kinds" =~ ^([a-z-]+(,[a-z-]+)*)?$ ]] || fail 2 "$usage"
change=$(git rev-parse -q --verify "refs/heads/$branch^{commit}") || fail 2 "there is no branch $branch"

# A name that is no comparison ends the command here. Else GitHub says it after a run of all other jobs.
known=$({ git show "$change:test/run-comparisons.jl" | sed -nE 's/^    "([a-z-]+)" => \(; helper.*/\1/p'
          git show "$change:comparison/compare.jl" | sed -nE 's/^    ([a-z]+) = \(; file.*/\1/p'; } 2> /dev/null || true)
if [ -n "$kinds" ] && [ -n "$known" ] && unknown=$(grep -vxF "$known" <<< "${kinds//,/$'\n'}"); then
  fail 2 "there is no comparison $(paste -sd' ' <<< "$unknown"). The comparisons are $(sort <<< "$known" | paste -sd' ')"
fi

# The entries, also of a branch with a `/` in its name. A script lands each green entry, so no branch without a number is one: nobody approved the land of a branch that is there only for its tests.
entries_of_queue=('refs/remotes/origin/queue/[0-9]*-*' 'refs/remotes/origin/queue/[0-9]*-*/**')

# One script at a time looks at the queue and changes it.
exec 9> "$(git rev-parse --git-common-dir)/land.lock"

# Reads `main`, the entries and their results, and fails without an answer of GitHub, such as in a gap of the network. An entry without a result for
# too long counts as red, because its script can be gone.
# `runs` has the numbers of the runs that did not end.
declare -A results runs
read_queue() {
  git fetch -q --prune origin '+refs/heads/main:refs/remotes/origin/main' '+refs/heads/queue/*:refs/remotes/origin/queue/*' || return 1
  local list commit result run
  list=$(gh run list --workflow tests.yml --limit 100 --json headSha,status,conclusion,databaseId \
           --jq '.[] | "\(.headSha) \(if .status != "completed" then "waiting" elif .conclusion == "success" then "green" else "red" end) \(.databaseId)"') || return 1
  results=() runs=()
  while read -r commit result run; do
    [ -n "$commit" ] || continue
    # A commit can have more than one run, and one green run is enough.
    [ "${results[$commit]-}" = green ] || results[$commit]=$result
    [ "$result" != waiting ] || runs[$commit]=$run
  done <<< "$list"
}

get_result() {
  local result=${results[$1]-waiting}
  if [ "$result" = waiting ] && (( $(date +%s) - $(git log -1 --format=%ct "$1") > patience )); then result=late; fi
  echo "$result"
}

has_red_job() {
  [ "$(gh api "repos/{owner}/{repo}/actions/runs/${runs[$1]}/jobs?per_page=100" --jq 'any(.jobs[]; .conclusion == "failure" or .conclusion == "timed_out")')" = true ]
}

# Ends the run of an entry that left the queue, so its machines are free. GitHub refuses this for a login that can only read. So this command, and no other one here, takes the login of the
# owner of the repository when `gh` has it on this computer. The owner allowed it for this use only.
stop_run() {
  local owner token
  [ -n "${runs[$1]-}" ] || return 0
  owner=$(gh repo view --json owner --jq .owner.login) || owner=
  token=$(gh auth token -u "$owner" 2> /dev/null) || token=
  GH_TOKEN=$token gh run cancel "${runs[$1]}" > /dev/null || echo "GitHub did not stop the run ${runs[$1]}, so its jobs that work now go on to their end"
}

# Follows the entries from `main`: `chain` has their commits, and `green` the last commit before the first one that is not green. A red
# entry ends the chain, so the next entry gets the parent of the red one.
find_chain() {
  local commit parent result found
  chain=() green=$(git rev-parse origin/main) end=$green is_green=true
  while true; do
    found=
    while read -r commit parent; do
      if [ "$parent" = "$end" ]; then
        result=$(get_result "$commit")
        case $result in green | waiting) found=$commit; break ;; esac
      fi
    done < <(git for-each-ref --format='%(objectname) %(parent)' "${entries_of_queue[@]}" | cut -d' ' -f1,2)
    [ -n "$found" ] || return 0
    chain+=("$found") end=$found
    if $is_green && [ "$result" = green ]; then green=$found; else is_green=false; fi
  done
}

name_entry() { git for-each-ref --points-at "$1" --format='%(refname:lstrip=3)' "${entries_of_queue[@]}" | head -1; }

remove_entry() { git push -q origin ":refs/heads/$1" 2> /dev/null || true; }

# Merges the branch with the end of the chain, without a checkout, and pushes the merge as a new entry.
add_entry() {
  local tree message
  find_chain
  if git merge-base --is-ancestor "$change" "$end"; then fail 2 "$branch is already in $([ ${#chain[@]} = 0 ] && echo main || name_entry "$end")"; fi
  if ! tree=$(git merge-tree --write-tree --name-only --no-messages "$end" "$change"); then
    local place=main
    git merge-tree --write-tree origin/main "$change" > /dev/null && place="an entry of the queue before it, up to $(name_entry "$end")"
    fail 2 "$branch has a conflict with $place. Merge it by hand, and start the command again. The files: $(tail -n +2 <<< "$tree" | sort -u | paste -sd' ')"
  fi
  # The last commit of a branch is often a merge of `main`, which says nothing about the branch.
  message="Merge $branch: $(git log -1 --no-merges --format=%s "$change" --not "$end")"
  [ -z "$kinds" ] || message+=$'\n\n'"Comparisons: ${kinds//,/ }"
  commit=$(git commit-tree "$tree" -p "$end" -p "$change" -m "$message")
  entry="queue/$(git rev-list --count "$commit")-$branch"
  git push -q origin "$commit:refs/heads/$entry" 2> >(grep -v '^remote:' >&2) || fail 3 "GitHub did not take $entry"
  echo "$entry is entry $((${#chain[@]} + 1)) of the queue, commit ${commit:0:8}"
}

# Moves `main` to the last green entry of the chain. GitHub refuses the push when `main` moved in the meantime.
land_green_entries() {
  local entries name folder
  [ "$green" != "$(git rev-parse origin/main)" ] || return 0
  entries=$(git for-each-ref --merged "$green" --no-merged origin/main --format='%(refname:lstrip=3)' "${entries_of_queue[@]}")
  git push -q origin "$green:refs/heads/main" || return 0
  git fetch -q origin '+refs/heads/main:refs/remotes/origin/main' || true
  for name in $entries; do echo "landed $name"; remove_entry "$name"; done
  # The checkout of `main` on this machine follows, so that a new branch starts from the newest commit.
  folder=$(git worktree list --porcelain | awk '/^worktree /{folder = substr($0, 10)} $0 == "branch refs/heads/main" {print folder}')
  [ -z "$folder" ] || git -C "$folder" merge -q --ff-only origin/main || echo "the checkout $folder does not follow main"
}

# Prints the page of the run of a commit, and the lines about the tests that did not pass.
show_failure() {
  local run job
  run=$(gh run list --workflow tests.yml --commit "$1" --json databaseId --jq '.[0].databaseId')
  gh run view "$run" --json url --jq .url
  for job in $(gh run view "$run" --json jobs --jq '.jobs[] | select(.conclusion == "failure") | .databaseId'); do
    gh api "repos/{owner}/{repo}/actions/jobs/$job/logs" | cut -c30- | grep -E -A 5 'Test +(failed|over the limit|ended)|^(seed|repeat:) |^[a-z]+: (Test Failed|Error During Test) ' | head -40 || true
  done
}

# Stops when the branch has commits of an entry before it that left the queue and is not green. They would come to `main` with only the comparisons of this
# branch, and a red entry brings its fault along. An entry that is back in the queue tests its commits itself. When the branch has the repair, a person or an
# agent starts the command again, which does not look here.
check_commits_of_others() {
  local before name shared
  for before in $(git rev-list --first-parent "$commit^1" --not origin/main); do
    [ "$(get_result "$before")" != green ] || continue
    shared=$(git rev-list "$before^2" --not "$end" | grep -Fxf <(git rev-list "$change" --not origin/main)) || continue
    name="queue/$(git rev-list --count "$before")-$(git log -1 --format=%s "$before" | sed 's/^Merge \([^:]*\):.*/\1/')"
    echo "$name left the queue and is not green, and $branch has $(wc -l <<< "$shared") of its commits that are not on main:" >&2
    git log --no-walk --format='  %h %s' $(head -5 <<< "$shared") >&2
    fail 2 "$branch does not enter again by itself. Start the command again when it has the repair, or when that branch is back in the queue"
  done
}

is_in_chain() { local each; for each in "${chain[@]}"; do [ "$each" != "$1" ] || return 0; done; return 1; }

flock 9
read_queue || fail 3 "GitHub gives no answer"
add_entry
flock -u 9
while true; do
  sleep "$pause"
  flock 9
  if ! read_queue; then
    flock -u 9
    (( $(date +%s) - $(git log -1 --format=%ct "$commit") <= patience )) || fail 3 "GitHub gives no answer, and $entry stays in the queue"
    continue
  fi
  # A red job decides the result before the end of the run.
  if [ -n "${runs[$commit]-}" ] && [ "${results[$commit]}" = waiting ] && has_red_job "$commit"; then results[$commit]=red; fi
  find_chain
  land_green_entries
  if git merge-base --is-ancestor "$commit" origin/main; then echo "main is $(git rev-parse origin/main)"; exit 0; fi
  if ! is_in_chain "$commit"; then
    result=$(get_result "$commit") parent=$(git rev-parse "$commit^1")
    before=
    if is_in_chain "$parent" && [ "$parent" != "$green" ]; then before=$(name_entry "$parent"); fi
    remove_entry "$entry"
    # The entries before this one are on `main`, or they are green, so the fault is in this branch. An entry before it without a result began earlier, so its test files probably passed.
    if [ -n "$before" ] || [ "$parent" = "$green" ] || [ "$parent" = "$(git rev-parse origin/main)" ]; then
      if [ "$result" = red ]; then
        echo "the tests of $entry did not pass"
        [ -z "$before" ] || echo "$before before it has no result yet. When it does not pass, the fault can be there: then start this command again"
        show_failure "$commit"
        stop_run "$commit"
        exit 1
      fi
      [ -n "$before" ] || [ "$result" != late ] || fail 3 "GitHub gave no result for $entry in $patience s"
    fi
    stop_run "$commit"
    check_commits_of_others
    echo "an entry before $entry left the queue, or main moved, so $branch enters again"
    add_entry
  fi
  flock -u 9
done
