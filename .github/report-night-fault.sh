#!/bin/bash
# report-night-fault.sh <kind> <output file> <job>: tells about a job of the night run that did not pass. It opens an issue for the kind, or adds a
# comment to the open one. A kind can have more jobs, such as `store` and `store 2`. It runs in GitHub Actions, and `gh` needs the right to write issues.
set -euo pipefail
kind=$1 output=$2 job=$3
repository=$GITHUB_REPOSITORY commit=$GITHUB_SHA
title="The night run of \`$kind\` does not pass"
body=$(mktemp)

# The commit of the last run on `main` in which all jobs of this kind passed. A job that gave its machine back to a land is green, but it made no rounds. So it does not count, and its part needs a job in the last list.
find_good_commit() {
  gh run list -R "$repository" --workflow night.yml --branch main --limit 30 --json databaseId,headSha --jq '.[] | "\(.databaseId) \(.headSha)"' |
    while read -r run sha; do
      passed=$(gh api --paginate "repos/$repository/actions/runs/$run/jobs?per_page=100" \
        --jq ".jobs[] | select(.name == \"$kind\" or (.name | startswith(\"$kind \"))) | {name, conclusion, gave_back: ([.steps[]? | select(.name == \"The rounds\" and .conclusion == \"skipped\")] | length > 0)}" |
        jq -s 'map(select(.gave_back | not)) as $real | ($real | length > 0 and all(.conclusion == "success")) and (map(select(.gave_back) | "\(.name) in the last list") - ($real | map(.name)) == [])')
      if [ "$passed" = true ]; then echo "$sha"; break; fi
    done
}

{
  echo "The job \`$job\` of [this run]($GITHUB_SERVER_URL/$repository/actions/runs/$GITHUB_RUN_ID) did not pass on $commit."
  echo
  seeds=$( { grep -oE '^seed [0-9]+' "$output" 2> /dev/null || true; } | cut -d' ' -f2)
  if [ -n "$seeds" ]; then
    echo "Seeds with a difference: $(head -20 <<< "$seeds" | paste -sd' ' | sed 's/ /, /g')"
    echo
    echo "This command repeats the first one on this commit:"
    echo
    echo '```'
    echo "julia --project test/run-comparisons.jl $kind 1 --seed $(head -1 <<< "$seeds")"
    echo '```'
  elif grep -q '^repeat: ' "$output" 2> /dev/null; then
    echo "These commands repeat the rounds with a difference on this commit:"
    echo
    echo '```'
    grep '^repeat: ' "$output" | head -20 | cut -c9-
    echo '```'
  else
    echo "No round names a seed, so the job ended before its rounds, over its time, or with fewer rounds than the short comparison."
  fi
  good=$(find_good_commit)
  echo
  if [ -z "$good" ]; then
    echo "No earlier run on \`main\` passed all jobs of this kind."
  elif [ "$good" = "$commit" ]; then
    echo "The last run on \`main\` that passed all jobs of this kind had the same commit."
  else
    echo "The commits after the last run on \`main\` that passed all jobs of this kind:"
    echo
    gh api "repos/$repository/compare/$good...$commit" --jq '.commits[-50:][] | "- \(.sha[0:7]) \(.commit.message | split("\n")[0])"'
  fi
  if [ -s "$output" ]; then
    echo
    echo "The start of the output:"
    echo
    echo '````'
    head -c 20000 "$output"
    echo
    echo '````'
  fi
} > "$body"

# Only a person with rights in the repository can give an issue the label, so a stranger can not take the place of the issue.
gh label create night -R "$repository" --force --description "A fault that the night run found" > /dev/null
number=$(gh issue list -R "$repository" --state open --label night --limit 100 --json number,title | jq -r --arg title "$title" 'map(select(.title == $title)) | .[0].number // empty')
if [ -n "$number" ]; then
  gh issue comment "$number" -R "$repository" --body-file "$body"
else
  gh issue create -R "$repository" --title "$title" --label night --body-file "$body"
fi
