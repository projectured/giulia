# The prints that the scripts of this folder share. A script reads this file with `. show.sh`. The colors are only for a person at a terminal: a file or a pipe
# gets the plain text, and so does a person who sets NO_COLOR.
cyan= bold= green= plain= red= plain_error=
if [ -z "$NO_COLOR" ]; then
    escape=$(printf '\033')
    if [ -t 1 ]; then
        cyan="$escape[36m" bold="$escape[1m" green="$escape[32m" plain="$escape[0m"
    fi
    if [ -t 2 ]; then
        red="$escape[31m" plain_error="$escape[0m"
    fi
fi

# Prints what the next command is for, and the command.
explain() {
    show_purpose "$1"
    show_command "$2"
}

show_purpose() {
    printf '\n%s# %s%s\n' "$cyan" "$1" "$plain"
}

show_command() {
    printf '%s$ %s%s\n' "$bold" "$1" "$plain"
}

show_result() {
    printf '%s%s%s\n' "$green" "$1" "$plain"
}

show_error() {
    printf '%s%s%s\n' "$red" "$1" "$plain_error" >&2
}

# ------------------------------------------------------------------------------------------------------------------------ the demonstrations

# Finds the store of a demonstration, whose only argument is the store.
find_store() {
    if [ $# -ne 1 ]; then
        show_error "say a store: sh $0 store"
        exit 2
    fi
    giulia=$1/giulia
    if [ ! -x "$giulia" ]; then
        show_error "there is no store in $1. To start one: sh $(dirname "$0")/start-store.sh $1"
        exit 2
    fi
}

# Runs `giulia` with the arguments behind the purpose. The answer is in `answer` then. The script ends when Giulia refuses the command.
ask_giulia() {
    purpose=$1
    shift
    command=$giulia
    for word in "$@"; do
        case $word in
            *[!A-Za-z0-9_./-]*) command="$command '$word'" ;;
            *) command="$command $word" ;;
        esac
    done
    explain "$purpose" "$command"
    answer=$("$giulia" "$@") || { show_error "$answer"; exit 1; }
}

# Sends a file with definitions to a branch, for the program that the branch has now. The time of the edit is in `time` then.
send_file() {
    number=$("$giulia" show "$2" | sed -n '1s/^# program \([0-9]*\).*/\1/p')
    explain "$1" "$giulia set $2 --from $number < $3"
    start=$(date +%s%N)
    answer=$("$giulia" set "$2" --from "$number" < "$3") || { show_error "$answer"; exit 1; }
    time=$((($(date +%s%N) - start) / 1000000))
}

# The answers are JSON in one line. `echo` of `sh` changes a `\n` in them, so `printf` writes them.

# Gives a number of the last answer, or 0 for an answer without it.
get_number() {
    number=$(printf '%s\n' "$answer" | sed -n "s/.*\"$1\": \([0-9]*\).*/\1/p")
    echo "${number:-0}"
}

# Gives a text of the last answer, with its lines.
get_text() {
    printf '%b\n' "$(printf '%s\n' "$answer" | sed -n "s/.*\"$1\": \"\(\([^\"\\\\]\|\\\\.\)*\)\".*/\1/p" | sed 's/\\"/"/g')"
}

# Adds a line to the table that `show_table` prints at the end.
table=
add_line() {
    table="$table$1
"
}

show_table() {
    show_purpose "$1"
    show_result "${table%?}"
}
