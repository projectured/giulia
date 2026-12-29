#!/bin/bash
# give-tests.sh <store> <branch> [<file>…], in a checkout of Giulia: gives the files of a program of tests to its branch in a store, and shows the tests that
# do not pass.
#
# The server of the store must run, in another terminal or as a job: `./giulia start <store>`. The branch is `server-tests`, `program-tests` or another
# program of tests, and a list in `test/` names its files. The first call gives all files, which needs about half a minute. Each later call gives the files that
# changed in the checkout since the last one, or only the named files. The folder `given` of the store has a copy of each file that the branch has.
# The exit code is 0 when each test passes, 1 when one does not or a file has an error, and 2 when the script can not run.
set -euo pipefail

fail() { echo "$1" >&2; exit 2; }
[ $# -ge 2 ] || fail "say a store and a program of tests: give-tests.sh /var/tmp/test-store server-tests"
[ -S "$1/socket" ] || fail "no server has the store $1: start it with ./giulia start $1"
store=$(cd "$1" && pwd) branch=$2
giulia=$store/giulia given=$store/given
cd "$(dirname "$0")/.."
list=test/${branch%tests}groups
[ -f "$list" ] || fail "no list names the files of $branch"
[ "${branch%tests}" != "$branch" ] || fail "$branch is no program of tests"

for file in "${@:3}"; do grep -qxF "$file" "$list" || fail "$list does not name $file"; done

# A test file that defines a name of the server changes the server without an error. The files of the other programs have texts of programs, whose lines look like definitions.
if grep -q '^server/' "$list"; then
    twice=$(xargs cat < "$list" | sed -nE 's/^((const|struct|mutable struct|abstract type) \w+).*/\1/p; s/^(function [^)]*\)).*/\1/p' | sort | uniq -d)
    [ -z "$twice" ] || fail "two files of $list have the definition: $twice"
fi

# Give the text of the input to a branch. The words after the name of the branch say which part of the program it is.
give() {
    local answer number
    number=$("$giulia" show "$1" | sed -n '1s/^# program \([0-9]*\).*/\1/p')
    answer=$("$giulia" set "$1" --from "$number" "${@:2}" --whole) || true
    case $answer in *'"errors": [], '*) ;; *) echo "$answer"; return 1 ;; esac
}

keep_copy() { mkdir -p "$given/$1/$(dirname "$2")" && cp "$2" "$given/$1/$2"; }

# Make a branch out of the program of another one, and give it the files of the compiler and of the server. They use each other, so they go in one edit.
make_branch() {
    # The branch is there without its files when an earlier call found an error in them.
    "$giulia" branch "$1" "$2" > /dev/null 2>&1 || true
    if [ -d "$given/$2" ]; then cp -r "$given/$2" "$given/$1"; return; fi
    grep -v '^test/' "$list" | while read -r file; do printf '# group %s\n\n' "$file"; cat "$file"; echo; done | give "$1" || fail "the branch $1 has errors"
    grep -v '^test/' "$list" | while read -r file; do keep_copy "$1" "$file"; done
}

if [ ! -d "$given/$branch" ]; then
    base=main
    # The programs with the server start with one branch that has it, so the store compiles it one time.
    if grep -q '^server/' "$list"; then base=server; [ -d "$given/server" ] || make_branch server main; fi
    make_branch "$branch" "$base"
fi

wrong=0
while read -r file; do
    if [ $# -gt 2 ]; then case " ${*:3} " in *" $file "*) ;; *) continue ;; esac
    elif cmp -s "$file" "$given/$branch/$file"; then continue; fi
    start=$(date +%s%N)
    if give "$branch" "$file" < "$file"; then keep_copy "$branch" "$file"; else wrong=1; fi
    echo "$file: $((($(date +%s%N) - start) / 1000000)) ms"
done < "$list"

# A test with an error can not run, so the number of the tests that pass must be the number of the tests in the files.
count=$(grep '^test/' "$list" | xargs cat | grep -c '^function test_' || true)
answer=$("$giulia" test "$branch") || true
case $answer in
    "{\"passed\": $count,"*) echo "all $count tests pass" ;;
    *) echo "the files have $count tests, and the answer is $answer"; wrong=1 ;;
esac
exit $wrong
