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
