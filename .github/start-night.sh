#!/bin/bash
# start-night.sh [--find]: starts the night run on GitHub when this day has none. With `--find`, it prints the number of the night run of the day, or nothing, and
# starts no run. A timer on the machine of the owner calls it, and the workflow asks it before a run that GitHub starts. The day is the one of UTC, because a run
# takes its seeds from it. A run by hand with a kind, a count or a seed has another title, so it does not count.
set -euo pipefail
day=$(date -u +%F)
run=$(gh run list --workflow night.yml --branch main --limit 30 --json databaseId,displayTitle,createdAt,conclusion |
  jq -r --arg day "$day" --arg own "${GITHUB_RUN_ID:-}" \
    'map(select(.displayTitle == "night" and .createdAt >= $day and .conclusion != "cancelled" and "\(.databaseId)" != $own)) | .[0].databaseId // empty')
if [ "${1:-}" = --find ]; then echo "$run"
elif [ -n "$run" ]; then echo "the run $run is the night run of $day"
else gh workflow run night.yml --ref main; fi
