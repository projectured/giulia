#!/bin/bash
# share-night.sh: shares the machines of GitHub between the night run and a land. The night takes 12 machines when it is alone, and 4 while a land or the tests of a branch run. Its parts stand in a list, and GitHub
# starts the next one when one ends. Each part looks at its start, because a land can start in the middle of the night. A part that is too much gives its machine back: it ends at once and uploads a file `gave back <part>`.
# The last list makes these parts later. It waits until no land runs, at most 2 hours, and then its parts look at nothing. So the night always ends.
#
#   share-night.sh keep <part>   `true` when this part keeps its machine, `false` when it gives it back
#   share-night.sh wait          waits until no land runs, and says how many parts of the last list run at the same time: 12, or 4 when a land still runs after 2 hours
#   share-night.sh rest          the parts for the last list: those of `$PARTS` that gave their machine back, as a list in JSON
#   share-night.sh check         red, with their names, when a part of `$PARTS` has no result or more than one
#
# The jobs of a run have an order that is the same for each part: the time of their start, and then their number. A part keeps its machine when fewer than 4 running jobs of the night stand before it. So of some parts that
# start at the same moment, the first ones keep their machines. A part that runs already goes to its end. The worst case: GitHub shows a job some seconds late, so some parts that start at the same moment do not see each other
# and all keep their machines. Then the night has more than 4 machines until they end, at most an hour, and never more than 12, the limit of the list. When GitHub gives no answer, the night works as if it was alone.
set -euo pipefail
repository=${GITHUB_REPOSITORY:-} run=${GITHUB_RUN_ID:-}
machines_alone=12 machines_beside_land=4 most_minutes=120

# Whether a land or the tests of a branch run or wait for a machine. Their commits are on branches `queue/…`.
has_land() {
  local lands
  lands=$(gh run list -R "$repository" --workflow tests.yml --limit 60 --json status,headBranch \
    --jq 'map(select(.status != "completed" and (.headBranch | startswith("queue/")))) | length') || { echo "GitHub does not say whether a land runs" >&2; return 1; }
  [ "${lands:-0}" -gt 0 ]
}

list_files() { gh api --paginate "repos/$repository/actions/runs/$run/artifacts?per_page=100" --jq '.artifacts[].name'; }

case "${1:-}" in
  keep)
    has_land || { echo true; exit; }
    jobs=$(gh api --paginate "repos/$repository/actions/runs/$run/jobs?per_page=100" --jq '.jobs[] | select(.status == "in_progress") | {name, id, started_at}') || { echo true; exit; }
    jq -rs --arg part "$2" --argjson most "$machines_beside_land" 'sort_by(.started_at, .id) | (map(.name) | index($part)) as $place | $place == null or $place < $most' <<< "$jobs" ;;
  wait)
    # Without an answer of GitHub, `has_land` is false, so the wait ends at once.
    for ((minute = 0; minute < most_minutes; minute++)); do
      has_land || { echo $machines_alone; exit; }
      sleep 60
    done
    if has_land; then echo $machines_beside_land; else echo $machines_alone; fi ;;
  rest)
    files=$(list_files)
    jq -c --arg files "$files" '($files | split("\n")) as $files | map(select("gave back \(.name)" | IN($files[])))' <<< "$PARTS" ;;
  check)
    files=$(list_files)
    wrong=$(jq -r --arg files "$files" '($files | split("\n")) as $files | .[].name | . as $part |
      ([$files[] | select(. == "causes of \($part)" or . == "causes of \($part) in the last list")] | length) as $count | select($count != 1) | "\($part): \($count) results"' <<< "$PARTS")
    if [ -n "$wrong" ]; then echo "These parts of the night do not have one result:"; echo "$wrong"; exit 1; fi
    echo "Each of the $(jq length <<< "$PARTS") parts of the night has one result, $(grep -c ' in the last list$' <<< "$files" || true) of them from the last list." ;;
  *) sed -n '2,11s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
