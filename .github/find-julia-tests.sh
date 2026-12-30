#!/bin/bash
# find-julia-tests.sh <folder>: gets the record of the tests of Julia from the last night run on `main` that has one, and puts it into the folder. Without such a run, it says so and makes no folder.
# Only a night run on `main` keeps the record under this name, for 30 days. A run for a pull request can have another workflow and a branch `main` too, but it has another repository. A second try
# of a run does not take the record of its first one.
set -euo pipefail
folder=$1 repository=$GITHUB_REPOSITORY
run=$(gh api "repos/$repository/actions/artifacts?name=julia-tests&per_page=100" |
  jq -r --arg own "$GITHUB_RUN_ID" '[.artifacts[] | select((.expired | not) and .workflow_run.head_branch == "main" and .workflow_run.head_repository_id == .workflow_run.repository_id and "\(.workflow_run.id)" != $own)] | sort_by(.created_at) | last | .workflow_run.id // empty')
if [ -z "$run" ]; then
  echo "No earlier night has a record of the tests of Julia, so this night compares with none."
else
  gh run download "$run" -R "$repository" --name julia-tests --dir "$folder"
  echo "The night before is the run $run."
fi
