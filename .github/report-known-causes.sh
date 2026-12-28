#!/bin/bash
# report-known-causes.sh <folder>: tells how many rounds of this night had each cause of test/known-differences.tsv, and which of its lines no round of the last 30 nights needed. It runs in
# the last job of the night run. The folder has a file from each job of a comparison, with its lines `known cause …`. This job reads no log of its own run.
# For the nights before, it reads the log of the job with its own name. A log that it can not read makes the job red.
set -euo pipefail
folder=$1 repository=$GITHUB_REPOSITORY
job_name="the known causes"
days=30

# What the last job of another night printed, without the times of the lines.
read_last_log() { # the run
  gh api --paginate "repos/$repository/actions/runs/$1/jobs?per_page=100" --jq ".jobs[] | select(.conclusion == \"success\" and .name == \"$job_name\") | .id" |
    while read -r job; do gh api "repos/$repository/actions/jobs/$job/logs" | tr -d '\r' | cut -d' ' -f2-; done
}

# One line with the name of a cause for each round that has it.
files=$(find "$folder" -type f)
[ -n "$files" ] || { echo "report-known-causes.sh: $folder has no file of a job" >&2; exit 1; }
causes=$(find "$folder" -type f -exec cat {} + | sed -nE 's/^known cause ([^:]+): .*$/\1/p' | tr ',' '\n' | tr -d ' ')
lines=$(grep -v '^#' test/known-differences.tsv | tail -n +2 || true)
oldest=$(date -u -d "$days days ago" +%F)

needed=""
if awk -F'\t' -v oldest="$oldest" '$4 < oldest { found = 1 } END { exit !found }' <<< "$lines"; then
  needed=$(gh run list -R "$repository" --workflow night.yml --branch main --limit 60 --created ">=$oldest" --json databaseId,displayTitle --jq '.[] | select(.displayTitle == "night") | .databaseId' |
    while read -r run; do [ "$run" = "$GITHUB_RUN_ID" ] || read_last_log "$run"; done | sed -nE 's/^([a-z-]+): [1-9][0-9]* rounds?$/\1/p' | sort -u)
fi

summary=${GITHUB_STEP_SUMMARY:-/dev/null}
printf '| Known cause | Fault | Kinds | Rounds of this night | |\n|---|---|---|---|---|\n' >> "$summary"
while IFS=$'\t' read -r cause fault kinds date _; do
  [ -n "$cause" ] || continue
  count=$(grep -cxF "$cause" <<< "$causes" || true)
  note=""
  if [ "$count" = 0 ] && [[ "$date" < "$oldest" ]] && ! grep -qxF "$cause" <<< "$needed"; then note="no round of $days days needed this line: take it away"; fi
  echo "$cause: $count rounds${note:+, $note}"
  echo "| $cause | $fault | $kinds | $count | $note |" >> "$summary"
done <<< "$lines"
