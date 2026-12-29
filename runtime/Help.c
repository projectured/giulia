// The help of the command line. `Help.txt` has one page for `giulia` and one for each command, and `HelpBytes.S` puts the file into this program. So the
// help needs no server and no store. The server answers a wrong command with the page of the command (`server/Usage.gl`).
//
// The line `== <name>` starts a page. The page is the text below this line, up to the empty line before the next page.

#include "Runtime.h"
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define PAGE_START "\n== "

extern const char help_text[], help_text_end[];

static const char *find_text(const char *start, const char *text) {
    const char *found = memmem(start, help_text_end - start, text, strlen(text));
    return found ? found : help_text_end;
}

static const char *find_next_page(const char *page) {
    const char *found = memmem(page, help_text_end - page, PAGE_START, strlen(PAGE_START));
    return found ? found + 1 : help_text_end;
}

// The page of a command and its size, or `NULL`.
static const char *find_page(const char *command, int64_t *size) {
    size_t name_size = strlen(command);
    for (const char *page = help_text; page < help_text_end; page = find_next_page(page)) {
        const char *name = page + strlen("== "), *line_end = find_text(name, "\n");
        if ((size_t)(line_end - name) != name_size || memcmp(name, command, name_size) != 0) continue;
        *size = find_text(line_end, PAGE_START) - line_end - 1;
        return line_end + 1;
    }
    return NULL;
}

// The same, with the page of `giulia` for a command that does not exist.
const char *find_help_page(const char *command, int64_t *size) {
    const char *page = find_page(command, size);
    return page ? page : find_page("giulia", size);
}

static int print_all_pages(void) {
    for (const char *page = help_text; page < help_text_end; page = find_next_page(page)) {
        const char *start = find_text(page, "\n") + 1, *end = find_text(start - 1, PAGE_START);
        if (page != help_text) write_bytes(STDOUT_FILENO, "\n", 1);
        write_bytes(STDOUT_FILENO, start, end - start);
    }
    return 0;
}

static bool is_help_option(const char *word) { return strcmp(word, "--help") == 0 || strcmp(word, "-h") == 0; }

// Answers `giulia`, `giulia help [<command>]`, `giulia --help` and `giulia <command> --help`, and gives the exit code. The option counts only directly
// behind the command, because it can be a text of the program at a later place. The result is -1 when the words ask for no help.
int answer_help(int count, char **words) {
    const char *command = count == 0 ? "help" : words[0];
    if (count >= 2 && (strcmp(command, "help") == 0 || is_help_option(command))) {
        if (strcmp(words[1], "--all") == 0) return print_all_pages();
        command = words[1];
    } else if (count >= 2 && !is_help_option(words[1])) {
        return -1;
    } else if (count == 1 && strcmp(command, "help") != 0 && !is_help_option(command)) {
        return -1;
    }
    if (strcmp(command, "help") == 0 || is_help_option(command)) command = "giulia";
    int64_t size;
    const char *page = find_page(command, &size);
    if (!page) {
        fprintf(stderr, "giulia: there is no command %s; 'giulia help' lists the commands\n", command);
        return 1;
    }
    write_bytes(STDOUT_FILENO, page, size);
    return count == 0;
}
