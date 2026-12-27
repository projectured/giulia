#!/bin/bash
# report-known-causes.sh: tells how many rounds of this night had each cause of test/known-differences.tsv, and which of its lines no round of the last 30 nights needed. It runs in
# the last job of the night run. The logs of the jobs are its memory: a job of a comparison names the causes of its rounds, and this job names the counts of its night.
set -euo pipefail
repository=$GITHUB_REPOSITORY
job_name="the known causes"
days=30

# The logs of the jobs of a run with some names, without the times of the lines.
read_logs() { # the run, and a condition of `jq` for the name of a job
  gh api --paginate "repos/$repository/actions/runs/$1/jobs?per_page=100" --jq ".jobs[] | select(.conclusion != null and .conclusion != \"skipped\" and (.name | $2)) | .id" |
    while read -r job; do gh api "repos/$repository/actions/jobs/$job/logs" 2> /dev/null | tr -d '\r' | cut -d' ' -f2- || true; done
}

# One line with the name of a cause for each round that has it.
causes=$(read_logs "$GITHUB_RUN_ID" ". != \"$job_name\"" | sed -nE 's/^known cause ([^:]+): .*$/\1/p' | tr ',' '\n' | tr -d ' ')
lines=$(grep -v '^#' test/known-differences.tsv | tail -n +2 || true)
oldest=$(date -u -d "$days days ago" +%F)

needed=""
if awk -F'\t' -v oldest="$oldest" '$4 < oldest { found = 1 } END { exit !found }' <<< "$lines"; then
  needed=$(gh run list -R "$repository" --workflow night.yml --branch main --limit 60 --created ">=$oldest" --json databaseId,displayTitle --jq '.[] | select(.displayTitle == "night") | .databaseId' |
    while read -r run; do read_logs "$run" ". == \"$job_name\""; done | sed -nE 's/^([a-z-]+): [1-9][0-9]* rounds?$/\1/p' | sort -u)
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
