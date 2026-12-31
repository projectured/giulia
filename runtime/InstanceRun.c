// An instance: a run process that keeps variables between its requests. The region of memory stays, so a value in a variable can point
// into it. A request is a function that the compiler made, in the form of a caller: it reads its arguments from a block and writes its value
// and the variables that it gives back into another block. `compiler/Request.gl` gives the offsets. Each variable keeps the text of its type,
// so a client can check a request against the variables before it compiles it.
//
// The instance listens on a socket file and takes one connection at a time. So a second request waits until the first one ended, and a
// request and the question that it needs before it, as the types of the variables, can use one connection with no change between them.
//
// A request takes effect completely, or not at all. Before the code runs, the instance makes a copy of itself, which waits on a pipe. When the
// code ends well, the instance writes `d` into the pipe, waits until the copy ends, and then answers. When it fails, the instance writes `f`,
// the outcome, the time and why the run ended into the pipe, and ends. When the pipe closes before that message is complete, the instance
// died. In these two cases the copy is the instance now, with the variables from before the request: it answers that the request failed or
// that the instance crashed, and takes the next request. So each request gets one answer, and a death after `d` loses the instance with no
// answer. The copy also watches the connection: when it closes during the code, nobody waits for the answer, so the copy ends the instance and
// is the instance from then on.
//
// The code can ask the server questions on the connection of its request, through the tools of an agent. When the code changed the program of the
// branch, the copy of the holder stores the edit only after the code ended well, so the end has one more step: the instance writes `w` into the pipe
// and answers, the copy of the holder says `KEEP` or `DROP`, and only then the copy of the instance ends or takes its place. From `w` on, the edit can
// be stored, so a death of the instance or of the copy of the holder before the word ends the instance with its copy.
//
// An optional control socket leads to the server. When it closes, or has a message to end, the instance ends before its next request. The copy holds it too, so
// its other end sees the instance until the last process of the instance ended. Another message gives the instance the place of another one: its name, and the
// name of the instance that it is a copy of. The instance reads each message before its next request. After an update, it tells the server its branch.
//
// A request can also make a copy that lives on as an instance with a name of its own. The client makes the socket of the copy and its control socket, and
// gives them to the instance. The copy takes them, searches its memory, and answers the request. The instance does not wait for it.
//
// The numbers are 64 bits. A text is the number of its bytes and then the bytes.
//   the start, on the input: the count of the slots and of the entries; the memory limit; 1 when the instance makes a copy; the file of the
//              control socket, or -1; the file of the socket that listens; the number of the program and of its code file; the safety level of
//              its code; a slot and an offset for each entry; the name of the instance and its branch. The instance writes one byte to its
//              output when it takes requests.
// A request is the number of its bytes and then the bytes:
//   evaluate:  1; the count of the slots, which can grow; the count of the new entries, and a slot and an offset for each, such as the
//              description of a type that the program did not make before; the offset of the code of the request; the time limit;
//              the size of the block of the arguments; the count of the arguments, and for each its name, its type, its offset and its
//              size; the size of the value and the slot of its type, whose description the print reads, or 0 when the request gives no
//              value; the size of the result block; the count of the variables that the request gives back, and for each its name, its
//              type, the offset of its flag, its offset and its size
//   forget:    2; the count of the names, and the names
//   state:     3
//   stop:      4
//   update:    5; the number of the newer program, and its branch, which is the branch of the instance from then on; the slots, the entries and the names of
//              the types of the variables in the program of now, as at the start of an evaluate; the count of the types whose values can not stay, and for each its
//              slot and its `enum OldKind`; the count of the pairs of a place and a value that do not fit any more, and the two slots of each; the
//              sum of the flags of `enum UpdateFlag`; the count of the variables, and for each its name and the slot of its type, or 0 when no
//              entry describes it; then the slots, the entries and the names of the types whose description is another one in the newer program; the count of
//              the computed constants whose code is another one there, and the slot of each: the instance forgets their values
//   types:     7
//   copy:      6; the name of the copy. After the request comes one number, with the control socket and the listening socket of the copy as files
// A message on the control socket is five numbers and a text. The first number is the kind:
//   end:       2, from the server
//   branch:    8, to the server; the branch of the instance from now on
//   place:     11, from the server; the name of the instance from now on, a line end, and the name of the instance that it is a copy of, or nothing
// An answer is the number of its bytes and then the bytes:
//   evaluate:  the outcome, or -1 when the request does not fit the instance; the process; the microseconds of the code; the count of the
//              changed variables and their names; the kind of the fault and its two numbers, which are 0 when the run did not stop; a text:
//              the start of the print of the value, the text of the fault, or why the request does not fit. After a run that ended: the bytes
//              of the whole print, its end, the count of the names of types that the print wrote, and each name with how often it wrote it. After
//              both, the calls that waited, at the end of the run or in a value of `catch_backtrace()`: the count of them, and the slot and the place
//              of each one that `WaitingCalls` holds; then what the code printed: the bytes of the whole text, its start, and its end
//   forget:    the process, the count of the variables that it forgot, and their names
//   state:     the process; the bytes of the region that the instance uses; the number of the program and of its code file; the seconds
//              since the start; 1 when the instance makes a copy; the safety level; the name and the branch; the name of the instance that
//              this one is a copy of, or nothing; the count of the variables, and the name and the type of each; the count of the types of
//              functions that the code of its requests reached, and the slot of each
//   stop:      the process
//   update:    0, or -1 when the instance refuses the update, or 1 when a value can not stay; the process; a text: why the instance refuses, or nothing; the count
//              of the types with such values, and for each its slot, how many values it has, and the count of the ways to the first ones. A way is an
//              `enum WayStart` with its number; the slot of the type of the value at the start, or 0; the count of all parts, and the count of the parts that
//              follow, because a long way has only its first and its last ones here. A part is the slot of the type that has it, its number from 1 on, and a text:
//              the names of the parts of a tuple with names, or nothing
//   types:     the count of the slots with a name, and for each its number and the place of its entry in the code file, or -1 without one: the types that the
//              code of its requests reached, and the fields that a run finds by a name; the count of the computed constants that have a value, and the slot of each
//   copy:      0 and the process of the copy, which the copy sends when it takes requests, or -1 and the process of the instance; a text: why the instance
//              can not make a copy, or nothing. The instance closes the connection, so a copy that ends before gives no answer
//   live:      0, or -1 when the request does not fit the instance; a text: why, or nothing; the bytes of the values that live; the count of the words of their list, and the words
//              (`LiveValue.h`). A copy of the instance answers and ends, and the instance closes the connection
// During the code of an evaluate, the instance can send a question: -2 in the place of the outcome, and a text. Its answer is 1 when the command was
// good, or 0; 1 when the request has an edit now, or 0; and a text. After the answer of a request with an edit, the instance waits for a word: 1 to keep
// the edit, or 0 to drop it. Its answer to keep is 1, and to drop it is the answer of a request that failed, or 0 without a copy.

#include "Runtime.h"
#include <errno.h>
#include <inttypes.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { REQUEST_EVALUATE = 1, REQUEST_FORGET = 2, REQUEST_STATE = 3, REQUEST_STOP = 4, REQUEST_UPDATE = 5, REQUEST_COPY = 6, REQUEST_TYPES = 7, REQUEST_LIVE = 8 };
enum { REFUSED = -1 };                  // the outcome of a request that does not fit the instance
enum { HAS_OLD_VALUES = 1 };            // the outcome of an update when a value of the instance can not stay in the newer program
enum UpdateFlag {
    HAS_NEW_TYPES = 1,                  // the entry of a type changes, and a value of `DataType` can name it
    ONLY_CHECKS = 2                     // the server knows a value that can not stay, so the instance gives the others and does not take the program
};
enum { MESSAGE_BRANCH = 8, MESSAGE_PLACE = 11 };        // the messages of `server/Holder.gl` that an instance sends and takes; each other one ends it
#define REQUEST_LIMIT ((int64_t)1 << 30)        // bytes

typedef struct {
    Text *name, *type;
    char *bytes;
    int64_t size;
} Variable;

typedef struct {
    Text *name, *type;
    int64_t flag_offset, offset, size;
} Place;

typedef struct {
    int64_t code_offset, time_limit;
    int64_t argument_count, argument_size;
    Place *arguments;                   // the flag offset of an argument is not used
    int64_t value_size;
    int64_t value_type;                 // the slot of the type of the value, or 0
    int64_t result_count, result_size;
    Place *results;
} Evaluation;

// The bytes of a request, and the place of the next part. A part that is not in the bytes makes the request short.
typedef struct {
    const char *bytes;
    int64_t size, place;
    bool is_short;
} Reader;

// The bytes of an answer. The first 8 bytes get the number of the other bytes.
typedef struct {
    char *bytes;
    int64_t size, room;
} Writer;

static Program program;
static Variable *variables;
static int64_t variable_count;
static bool has_backup;
static int64_t safety_level;           // the level of the checks of the code, which only the server reads
static int control = -1;
static int listener = -1;
static int64_t program_number, code_file_number;
static Text *instance_name, *branch;
static Text *origin;                   // the name of the instance that this one is a copy of, or NULL
static pid_t backup;                   // the copy that waits as the backup of the request that runs now
static pid_t *copies;                  // the copies that live on and whose end this process did not see yet
static int64_t copy_count;
static struct timespec start_time;
static KeptOutput *output;             // what the request printed; the backup shares it, so the answer of a request that crashed has it too

#ifdef TEST_POINTS
// A build for the tests stops the instance at the points that `GIULIA_TEST_POINTS` names, in its second request, as a kill from outside does. A list
// such as `2,13` stops the instance at one point and its copy at another.
static int64_t request_count;

static void stop_at_test_point(int point) {
    const char *points = getenv("GIULIA_TEST_POINTS");
    if (request_count != 2 || !points) return;
    for (const char *place = points; *place; place++)
        if ((place == points || place[-1] == ',') && atoi(place) == point) raise(SIGKILL);
}
#else
#define stop_at_test_point(point) ((void)0)
#endif

// ---------------------------------------------------------------------------------------------------------------------------- requests and answers

static int64_t take_number(Reader *reader) {
    int64_t number = 0;
    if (reader->size - reader->place < (int64_t)sizeof number) {
        reader->is_short = true;
        return 0;
    }
    memcpy(&number, reader->bytes + reader->place, sizeof number);
    reader->place += sizeof number;
    return number;
}

static Text *take_text(Reader *reader) {
    int64_t count = take_number(reader);
    if (count < 0 || count > reader->size - reader->place) {
        reader->is_short = true;
        count = 0;
    }
    Text *text = allocate(1, sizeof *text + count + 1);
    text->count = count;
    memcpy(text->bytes, reader->bytes + reader->place, count);
    reader->place += count;
    return text;
}

// A count of parts that each have at least `size` bytes, or 0 when the rest of the request is too short for them.
static int64_t take_count(Reader *reader, int64_t size) {
    int64_t count = take_number(reader);
    if (count < 0 || count > (reader->size - reader->place) / size) {
        reader->is_short = true;
        return 0;
    }
    return count;
}

static Writer make_answer(void) {
    Writer writer = {.bytes = allocate(1, 256), .size = 8, .room = 256};
    return writer;
}

static void add_bytes(Writer *writer, const void *bytes, int64_t size) {
    if (writer->size + size > writer->room) {
        writer->room = 2 * (writer->size + size);
        writer->bytes = reallocate(writer->bytes, writer->room);
    }
    memcpy(writer->bytes + writer->size, bytes, size);
    writer->size += size;
}

static void add_number(Writer *writer, int64_t number) { add_bytes(writer, &number, sizeof number); }

static void add_text(Writer *writer, const char *bytes, int64_t size) {
    add_number(writer, size);
    add_bytes(writer, bytes, size);
}

// Write into a connection or into the pipe of the copy. A reader that is gone is no fault of the instance: return false.
static bool try_to_write(int file, const void *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = write(file, bytes, size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0) return false;
        bytes = (const char *)bytes + count;
        size -= count;
    }
    return true;
}

// Send an answer in two parts: the number of its bytes, and then the bytes. A test point can stop the instance between them.
static void send_answer(int connection, Writer *writer, int point) {
    (void)point;
    int64_t size = writer->size - 8;
    memcpy(writer->bytes, &size, sizeof size);
    if (try_to_write(connection, writer->bytes, 8)) {
        stop_at_test_point(point);
        try_to_write(connection, writer->bytes + 8, size);
    }
    free(writer->bytes);
}

// Read the next request of a connection. Return false when the connection ends before the request is complete.
static bool read_message(int connection, Reader *reader) {
    int64_t size;
    if (!read_bytes(connection, &size, sizeof size) || size < 0 || size > REQUEST_LIMIT) return false;
    char *bytes = allocate(1, size);
    if (!read_bytes(connection, bytes, size)) {
        free(bytes);
        return false;
    }
    *reader = (Reader){.bytes = bytes, .size = size};
    return true;
}

// ------------------------------------------------------------------------------------------------------------------ the questions of the code

// The code of a request asks the server through the tools of an agent, on the connection of the request. A question is a message of the instance that
// starts with `QUESTION` in the place of an outcome, and has a text: the words of a command, each with a line end, then an empty line, and the input.
// The answer has 1 when the command was good, or 0; 1 when the request has an edit of the program now, or 0; and then its text.
enum { QUESTION = -2 };

static int question_connection = -1;    // the connection of the request that runs now, or -1
static char *answer_bytes;
static int64_t answer_size = -1;
static bool is_good_answer;
static bool has_edit;                   // the request that runs now has an edit, so its end waits for the word of the copy of the holder

// The parts of a long way that an answer has: so many from its start, and so many from its end.
enum { WAY_END_PARTS = 20 };

static void add_way(Writer *answer, const Way *way) {
    bool is_cut = way->part_count > 2 * WAY_END_PARTS;
    add_number(answer, way->start);
    add_number(answer, way->start == START_VARIABLE || way->start == START_WORD ? way->number + 1 : way->number);
    add_number(answer, way->first_type);
    add_number(answer, way->part_count);
    add_number(answer, is_cut ? 2 * WAY_END_PARTS : way->part_count);
    for (int64_t index = way->part_count - 1; index >= 0; index--) {
        if (is_cut && index >= WAY_END_PARTS && index < way->part_count - WAY_END_PARTS) continue;
        const WayPart *part = &way->parts[index];
        add_number(answer, part->type);
        add_number(answer, part->index);
        add_text(answer, part->names ? part->names->bytes : "", part->names ? part->names->count : 0);
    }
}

static void add_old_values(Writer *answer, const OldReport *report) {
    add_number(answer, report->count);
    for (int64_t index = 0; index < report->count; index++) {
        const OldValues *values = &report->types[index];
        add_number(answer, values->type);
        add_number(answer, values->count);
        add_number(answer, values->way_count);
        for (int64_t way = 0; way < values->way_count; way++) add_way(answer, &values->ways[way]);
    }
}

// Send a question, and keep its answer for `giulia_read_answer`. Return the number of bytes of the answer, or -1 when none came. The limit of a request
// counts processor time, so the wait for the answer does not count. A run ends only at a check, so no message stays half written.
int64_t giulia_send_question(const char *bytes, int64_t size) {
    free(answer_bytes);
    answer_bytes = NULL;
    answer_size = -1;
    Reader reader;
    if (question_connection >= 0 && size >= 0) {
        Writer question = make_answer();
        add_number(&question, QUESTION);
        add_text(&question, bytes, size);
        send_answer(question_connection, &question, 0);
        if (read_message(question_connection, &reader)) {
            is_good_answer = take_number(&reader) == 1;
            if (take_number(&reader) == 1) has_edit = true;
            Text *text = take_text(&reader);
            if (!reader.is_short) {
                answer_size = text->count;
                answer_bytes = allocate(1, text->count + 1);
                memcpy(answer_bytes, text->bytes, text->count);
            }
            free(text);
            free((char *)reader.bytes);
        }
    }
    return answer_size;
}

#ifdef TEST_POINTS
// A build for the tests can make the check before an update in the middle of a run, where the stacks of the tasks hold values. The code of a request calls this
// function, which sends the old values as a question. The setting `GIULIA_OLD_TYPES` has the slot of each old type, with a space between two of them.
int64_t giulia_send_old_values(void) {
    OldTypes types = {.slot_count = program.slot_count, .kinds = allocate(program.slot_count + 1, 1)};
    const char *slots = getenv("GIULIA_OLD_TYPES");
    for (char *end; slots && *slots; slots = end) types.kinds[strtoll(slots, &end, 10)] = OLD_TYPE;
    OldReport report;
    find_old_values(program.table, &types, &report);
    Writer question = make_answer();
    add_old_values(&question, &report);
    int64_t size = giulia_send_question(question.bytes + 8, question.size - 8);
    free(question.bytes);
    free_old_report(&report);
    free(types.kinds);
    return size;
}
#endif

// Copy the answer of the last question into the bytes of the code. Return 1 when the command was good, 0 when it was not, and -1 without an answer.
int64_t giulia_read_answer(char *bytes, int64_t size) {
    if (answer_size < 0) return -1;
    memcpy(bytes, answer_bytes, size < answer_size ? size : answer_size);
    return is_good_answer ? 1 : 0;
}

// ------------------------------------------------------------------------------------------------------------------------------------ variables

static bool is_same_text(const Text *text, const Text *other) {
    return text->count == other->count && memcmp(text->bytes, other->bytes, text->count) == 0;
}

static Variable *find_variable(const Text *name) {
    for (int64_t index = 0; index < variable_count; index++)
        if (is_same_text(variables[index].name, name)) return &variables[index];
    return NULL;
}

// Set a variable. It takes the name and the type.
static void set_variable(Text *name, Text *type, const char *bytes, int64_t size) {
    Variable *variable = find_variable(name);
    if (!variable) {
        variables = reallocate(variables, (variable_count + 1) * sizeof *variables);
        variable = &variables[variable_count++];
        *variable = (Variable){.name = name};
    } else {
        free(name);
        free(variable->type);
        free(variable->bytes);
    }
    variable->type = type;
    variable->bytes = allocate(1, size);
    memcpy(variable->bytes, bytes, size);
    variable->size = size;
}

static bool forget_variable(const Text *name) {
    Variable *variable = find_variable(name);
    if (!variable) return false;
    free(variable->name);
    free(variable->type);
    free(variable->bytes);
    *variable = variables[--variable_count];
    return true;
}

// Give the bytes of all variables, and those of the result of a request, to the search for free memory, each at an offset of a multiple of 8, as on the
// stack: each value that a variable points to lives, and its page does not move. The bytes stay until the next call.
static void hold_variables(const char *result, int64_t result_size) {
    static char *bytes;
    static int64_t room;
    int64_t size = (result_size + 7) / 8 * 8, offset = 0;
    for (int64_t index = 0; index < variable_count; index++) size += (variables[index].size + 7) / 8 * 8;
    if (size > room) {
        room = 2 * size;
        bytes = reallocate(bytes, room);
    }
    if (size > 0) memset(bytes, 0, size);
    for (int64_t index = 0; index < variable_count; offset += (variables[index].size + 7) / 8 * 8, index++)
        memcpy(bytes + offset, variables[index].bytes, variables[index].size);
    if (result_size > 0) memcpy(bytes + offset, result, result_size);
    hold_words(bytes, size);
}

// --------------------------------------------------------------------------------------------------------------------------------------- evaluate

static Place *take_places(Reader *reader, int64_t *count, bool has_flag) {
    *count = take_count(reader, 4 * 8);
    Place *places = allocate(*count, sizeof *places);
    for (int64_t index = 0; index < *count; index++) {
        places[index].name = take_text(reader);
        places[index].type = take_text(reader);
        places[index].flag_offset = has_flag ? take_number(reader) : 0;
        places[index].offset = take_number(reader);
        places[index].size = take_number(reader);
    }
    return places;
}

static void free_evaluation(Evaluation *evaluation) {
    for (int64_t index = 0; index < evaluation->argument_count; index++) {
        free(evaluation->arguments[index].name);
        free(evaluation->arguments[index].type);
    }
    for (int64_t index = 0; index < evaluation->result_count; index++) {
        free(evaluation->results[index].name);
        free(evaluation->results[index].type);
    }
    free(evaluation->arguments);
    free(evaluation->results);
}

// The names in a request: the place of each one, as `set_name` has it, and its text.
typedef struct {
    int64_t count;
    int64_t *slots;
    Text **texts;
} Names;

static Names take_names(Reader *reader) {
    Names names = {.count = take_count(reader, 2 * 8)};
    names.slots = allocate(names.count + 1, sizeof *names.slots);
    names.texts = allocate(names.count + 1, sizeof *names.texts);
    for (int64_t index = 0; index < names.count; index++) {
        names.slots[index] = take_number(reader);
        names.texts[index] = take_text(reader);
    }
    return names;
}

// The slots of the types of functions and structs that a variable can keep in a place of an open type, as the server says with each request. A slot with a minus sign is that of the block with the
// constructors of a type that a variable can hold as a value, which the table does not always have.
static int64_t *kept_types;
static int64_t kept_type_count;

static void add_kept_type(int64_t slot) {
    for (int64_t index = 0; index < kept_type_count; index++)
        if (kept_types[index] == slot) return;
    kept_types = reallocate(kept_types, (kept_type_count + 1) * sizeof *kept_types);
    kept_types[kept_type_count++] = slot;
}

// Put each name into its place. The places are in the table.
static void set_names(Names *names) {
    for (int64_t index = 0; index < names->count; index++) {
        set_name(&program, names->slots[index], names->texts[index]);
        names->texts[index] = NULL;
    }
}

static void free_names(Names *names) {
    for (int64_t index = 0; index < names->count; index++) free(names->texts[index]);
    free(names->slots);
    free(names->texts);
}

// Why the entries, the names and the kept types of a request do not fit a table with `slot_count` slots and the code file, or NULL.
static const char *find_entries_refusal(const char *entries, int64_t entry_count, const Names *names, const char *kept, int64_t kept_count, int64_t slot_count) {
    for (int64_t index = 0; index < entry_count; index++) {
        int64_t entry[2];
        memcpy(entry, entries + index * sizeof entry, sizeof entry);
        if (entry[0] < 1 || entry[0] > slot_count || !has_code(&program, entry[1])) return "an entry of the request is outside the table or the code";
    }
    for (int64_t index = 0; index < names->count; index++)
        if (!has_name_place(names->slots[index], slot_count)) return "a name of the request is outside the table";
    for (int64_t index = 0; index < kept_count; index++) {
        int64_t slot;
        memcpy(&slot, kept + index * sizeof slot, sizeof slot);
        if (!slot || slot > slot_count || slot < -SLOT_LIMIT) return "a kept type of the request is outside the table";
    }
    return NULL;
}

// The address of the block of an entry. A value of `DataType` is the address of the description of its type, so a type keeps its description when the new block
// has the same bytes. The store makes such a block again when a `collect` deleted its row, because no program needs a type that only an instance has.
static const char *choose_block(int64_t slot, int64_t offset) {
    const char *block = get_code(&program, offset), *old = program.table[slot];
    bool is_same = program.names[slot] && old && read_block_sizes(old).code_size == read_block_sizes(block).code_size && memcmp(old, block, read_block_sizes(block).code_size) == 0;
    return is_same ? old : block;
}

// Read the new slots, entries and names of a request into the table, and the types that a variable can keep. Return why they do not fit the code file, or NULL.
static const char *take_entries(Reader *reader) {
    int64_t slot_count = take_number(reader);
    int64_t entry_count = take_count(reader, 2 * 8);
    const char *entries = reader->bytes + reader->place;
    reader->place += entry_count * 2 * 8;
    Names names = take_names(reader);
    int64_t kept_count = take_count(reader, 8);
    const char *kept = reader->bytes + reader->place;
    reader->place += kept_count * 8;
    const char *refusal = NULL;
    if (!reader->is_short && slot_count > SLOT_LIMIT) refusal = "the request has too many slots";
    if (slot_count < program.slot_count) slot_count = program.slot_count;
    if (!reader->is_short && !refusal) refusal = find_entries_refusal(entries, entry_count, &names, kept, kept_count, slot_count);
    if (!reader->is_short && !refusal) {
        grow_table(&program, slot_count);
        for (int64_t index = 0; index < entry_count; index++) {
            int64_t entry[2];
            memcpy(entry, entries + index * sizeof entry, sizeof entry);
            program.table[entry[0]] = (char *)choose_block(entry[0], entry[1]);
        }
        set_names(&names);
        forget_known_types();
        for (int64_t index = 0; index < kept_count; index++) {
            int64_t slot;
            memcpy(&slot, kept + index * sizeof slot, sizeof slot);
            add_kept_type(slot);
        }
    }
    free_names(&names);
    return refusal;
}

static bool is_place_in_block(const Place *place, int64_t block_size, bool has_flag) {
    return place->offset >= 0 && place->size >= 0 && place->offset <= block_size - place->size &&
           (!has_flag || (place->flag_offset >= 0 && place->flag_offset < block_size));
}

// Read a request. Return why it does not fit the instance, or NULL.
static const char *take_evaluation(Reader *reader, Evaluation *evaluation) {
    const char *refusal = take_entries(reader);
    evaluation->code_offset = take_number(reader);
    evaluation->time_limit = take_number(reader);
    evaluation->argument_size = take_number(reader);
    evaluation->arguments = take_places(reader, &evaluation->argument_count, false);
    evaluation->value_size = take_number(reader);
    evaluation->value_type = take_number(reader);
    evaluation->result_size = take_number(reader);
    evaluation->results = take_places(reader, &evaluation->result_count, true);
    if (refusal || reader->is_short) return refusal;
    if (!has_code(&program, evaluation->code_offset)) return "the code of the request is outside the code file";
    if (evaluation->argument_size < 0 || evaluation->argument_size > REQUEST_LIMIT || evaluation->result_size < 0 ||
        evaluation->result_size > REQUEST_LIMIT || evaluation->value_size < 0 || evaluation->value_size > evaluation->result_size)
        return "a block of the request has a wrong size";
    if (evaluation->value_type < 0 || evaluation->value_type > program.slot_count ||
        (evaluation->value_type > 0 && !program.table[evaluation->value_type]))
        return "the type of the value has no description in the table";
    for (int64_t index = 0; index < evaluation->argument_count; index++) {
        Place *argument = &evaluation->arguments[index];
        Variable *variable = find_variable(argument->name);
        if (!variable || !is_same_text(variable->type, argument->type) || variable->size != argument->size)
            return "the request uses a variable that the instance does not have with this type";
        if (!is_place_in_block(argument, evaluation->argument_size, false)) return "an argument is outside its block";
    }
    for (int64_t index = 0; index < evaluation->result_count; index++)
        if (!is_place_in_block(&evaluation->results[index], evaluation->result_size, true)) return "a variable is outside the result block";
    return NULL;
}

static int64_t measure_microseconds(const struct timespec *start) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (now.tv_sec - start->tv_sec) * 1000000 + (now.tv_nsec - start->tv_nsec) / 1000;
}

static void map_output(void) { output = map_memory(2 * sizeof *output, PROT_READ | PROT_WRITE, MAP_SHARED); }

static void keep_request_output(const char *bytes, int64_t size) { keep_output(output, bytes, size); }
static void keep_request_error_output(const char *bytes, int64_t size) { keep_output(&output[1], bytes, size); }

static void add_kept_output(Writer *answer, const KeptOutput *kept) {
    char end[OUTPUT_END];
    add_number(answer, kept->size);
    add_text(answer, kept->start, kept->size < OUTPUT_START ? kept->size : OUTPUT_START);
    add_text(answer, end, copy_output_end(kept, end));
}

// Each answer comes here, also after a stop, a time limit and a crash. A program of the request can end while nothing waits for it, so its text can still be in
// the pipe, and the answer of the next request would show it.
static void add_output(Writer *answer) {
    SERVER_PROGRAMS.take_outputs((const Machine *)program.table[0]);
    add_kept_output(answer, output);
    add_kept_output(answer, &output[1]);
}

static void send_failure(int connection, int64_t outcome, int64_t microseconds, const Fault *fault) {
    Writer answer = make_answer();
    add_number(&answer, outcome);
    add_number(&answer, getpid());
    add_number(&answer, microseconds);
    add_number(&answer, 0);
    add_number(&answer, fault->kind);
    add_number(&answer, fault->first);
    add_number(&answer, fault->second);
    add_text(&answer, fault->text, fault->size);
    int64_t calls[WAITING_CALL_NUMBERS];
    for (int64_t index = 0, count = get_call_numbers(&fault->calls, calls); index < count; index++) add_number(&answer, calls[index]);
    add_output(&answer);
    send_answer(connection, &answer, 0);
}

// What a request that failed tells the copy. The text of the fault follows.
typedef struct {
    int64_t outcome, microseconds;
    Fault fault;
} Failure;

// Why an instance ended that did not say how its request ended. Its parent is another process, so the copy gets no number of a signal. The system counts
// only the ends for a full memory, so the text names no other cause.
static Fault describe_death(int64_t kills_before) {
    static const char FULL[] = "the memory was full, so the system ended the process of the request", OTHER[] = "a signal or a C function ended the process of the request";
    if (count_memory_kills() > kills_before) return (Fault){.text = FULL, .size = sizeof FULL - 1};
    return (Fault){.text = OTHER, .size = sizeof OTHER - 1};
}

// The copy waits until the instance says how the request ended, or until the connection closes. Return only when the copy is the instance now:
// true when it answered, and false when the connection closed. The copy writes the answer of a request that failed, so a death of the instance at
// any time gives one answer.
//
// A request with an edit ends in two steps. The instance writes `w` before its answer, and then waits for the word of the copy of the holder, which
// stores the edit. From `w` on, the edit can be stored, so the backup does not take the place of the instance: when the instance or the copy of the
// holder ends before the word, the backup ends too, and the instance is gone.
static bool wait_as_backup(int done, int connection, pid_t instance) {
    const int64_t kills_before = count_memory_kills();
    stop_at_test_point(12);
    // A connection that closed reports `POLLHUP` with no event asked for. A client that only ends its writes still waits for the answer.
    struct pollfd sources[2] = {{.fd = done, .events = POLLIN}, {.fd = connection, .events = 0}};
    bool is_edited = false;
    char byte = 0;
    bool is_told = false;
    while (true) {
        while (poll(sources, 2, -1) < 0)
            if (errno != EINTR) fail("cannot wait for the instance");
        if (sources[0].revents == 0) {
            // Nobody waits for the answer, so the request takes no effect. A parent that changed is an instance that died.
            if (getppid() == instance) kill(instance, SIGKILL);
            close(done);
            if (is_edited) _exit(0);
            return false;
        }
        is_told = read_bytes(done, &byte, 1);
        if (!is_told || byte != 'w' || is_edited) break;
        is_edited = true;
        stop_at_test_point(14);
    }
    if (is_told && byte == 'd') _exit(0);
    if (!is_told && is_edited) _exit(0);
    Failure failure;
    char *text = NULL;
    bool has_failure = is_told && read_bytes(done, &failure, sizeof failure) && failure.fault.size >= 0 && (text = malloc(failure.fault.size + 1)) &&
                       read_bytes(done, text, failure.fault.size);
    close(done);
    stop_at_test_point(13);
    if (has_failure) {
        failure.fault.text = text;
        send_failure(connection, failure.outcome, failure.microseconds, &failure.fault);
    } else {
        const Fault death = describe_death(kills_before);
        send_failure(connection, CRASHED, 0, &death);
    }
    free(text);
    return true;
}

// Tell the copy that the request failed, and why, and end. The copy is the instance after this. When the copy is gone too, the instance ends
// with no answer, because its variables can hold a part of the request.
static _Noreturn void give_failure_to_backup(int done, enum Outcome outcome, int64_t microseconds, const Fault *fault) {
    stop_at_test_point(9);
    Failure failure = {outcome, microseconds, *fault};
    if (try_to_write(done, "f", 1) && try_to_write(done, &failure, sizeof failure)) {
        stop_at_test_point(10);
        try_to_write(done, fault->text, fault->size);
    }
    stop_at_test_point(11);
    _exit(0);
}

// Wait until the backup ended. The instance can have other children: the copies that live on, and what its code started.
static void wait_for_backup(void) {
    while (waitpid(backup, NULL, 0) < 0 && errno == EINTR) {}
}

// The words of the copy of the holder at the end of a request with an edit, and the answer of the instance to `KEEP`.
enum { DROP = 0, KEEP = 1 };
static const char DROP_REASON[] = "the edit of the request did not take effect";
static const Fault drop_fault = {.text = DROP_REASON, .size = sizeof DROP_REASON - 1};

// End a request with an edit after its answer. The copy of the holder stored the edit and says `KEEP`: the backup ends, and the instance answers that it
// has the new variables. Or the copy did not store it and says `DROP`: the backup is the instance from then on, or an instance without a backup answers
// that it keeps the variables of the request. When no word comes, nobody knows whether the edit took effect, so the instance ends with its backup.
static void end_edited_request(int connection, int done, int64_t microseconds) {
    Reader reader;
    if (!read_message(connection, &reader)) _exit(0);
    int64_t word = take_number(&reader);
    bool is_short = reader.is_short;
    free((char *)reader.bytes);
    if (is_short || (word != KEEP && word != DROP)) _exit(0);
    if (word == DROP && has_backup) {
        stop_at_test_point(16);
        give_failure_to_backup(done, STOPPED, microseconds, &drop_fault);
    }
    if (has_backup) {
        stop_at_test_point(17);
        try_to_write(done, "d", 1);
        close(done);
        wait_for_backup();
        stop_at_test_point(18);
    }
    Writer answer = make_answer();
    add_number(&answer, word);
    send_answer(connection, &answer, 0);
}

// The parts of the print of a value after its start: the bytes of the whole print, its end, and the count of the names of types that it wrote,
// with each name and how often the print wrote it.
static void add_print_parts(Writer *answer, const AnswerPrint *print) {
    add_number(answer, (int64_t)print->size);
    add_text(answer, print->end ? print->end : "", print->end_size);
    int64_t count = 0;
    for (int64_t slot = 1; print->name_counts && slot <= program.slot_count; slot++) count += print->name_counts[slot] > 0;
    add_number(answer, count);
    for (int64_t slot = 1; print->name_counts && slot <= program.slot_count; slot++) {
        if (print->name_counts[slot] == 0) continue;
        add_text(answer, program.names[slot]->bytes, program.names[slot]->count);
        add_number(answer, print->name_counts[slot]);
    }
}

// The calls in the value of a request, or a list without a call.
static void add_value_calls(Writer *answer, int64_t type, const char *value) {
    const Array *calls = type > 0 ? find_backtrace_calls(program.table, type, value) : NULL;
    if (!calls) add_number(answer, 0);
    for (int64_t index = 0; calls && index < calls->count; index++) add_number(answer, ((const int64_t *)calls->elements)[index]);
}

// End the tasks of a request whose code came to its end, and return how many of them did not end by themselves. A task that nobody can wake does not
// count, because it goes away in the next search.
static int64_t end_request_tasks(const char *result, int64_t result_size) {
    if (count_open_tasks() > 0) {
        hold_variables(result, result_size);
        free_kept_tasks(&program);
    }
    int64_t count = count_open_tasks();
    end_tasks(program.table, count == 0);
    return count;
}

// Run the code of a request with its own copy of the arguments. Return false when the connection closed.
static bool run_evaluation(int connection, Evaluation *evaluation) {
    char *arguments = aligned_alloc(16, (evaluation->argument_size + 15) / 16 * 16 + 16);
    char *result = aligned_alloc(16, (evaluation->result_size + 15) / 16 * 16 + 16);
    if (!arguments || !result) fail("cannot get memory");
    memset(result, 0, evaluation->result_size);
    for (int64_t index = 0; index < evaluation->argument_count; index++) {
        Place *argument = &evaluation->arguments[index];
        memcpy(arguments + argument->offset, find_variable(argument->name)->bytes, argument->size);
    }
    bool is_connected = true;
    int done[2] = {-1, -1};
#ifdef TEST_POINTS
    request_count++;
#endif
    stop_at_test_point(1);
    if (has_backup) {
        if (pipe(done) < 0) fail("cannot make a pipe");
        open_outputs();
        pid_t instance = getpid();
        backup = fork();
        if (backup < 0) fail("cannot make a copy of the instance");
        if (backup == 0) {
            close(done[1]);
            is_connected = wait_as_backup(done[0], connection, instance);
            free(arguments);
            free(result);
            return is_connected;
        }
        close(done[0]);
    }
    stop_at_test_point(2);
    hold_variables(NULL, 0);
    struct timespec start;
    clock_gettime(CLOCK_MONOTONIC, &start);
    question_connection = connection;
    has_edit = false;
    int64_t time_end = read_processor_time() + evaluation->time_limit;
    // A crash of the code is an answer, so the system writes no report of it: the copy sees the crash only after the report, which can take
    // seconds. Between two requests, other processes of the user can read the instance in `/proc`.
    prctl(PR_SET_DUMPABLE, 0);
    enum Outcome outcome = call_function(&program, evaluation->code_offset, 0, result, arguments, evaluation->time_limit);
    question_connection = -1;
    const Fault *fault = get_fault();
    char open_text[80];
    Fault open_fault = {.text = open_text};
    if (outcome == COMPLETE) {
        int64_t count = end_request_tasks(result, evaluation->result_size);
        open_fault.size = snprintf(open_text, sizeof open_text, "%" PRId64 " task%s of the request did not end", count, count == 1 ? "" : "s");
        if (count > 0) {
            outcome = STOPPED;
            fault = &open_fault;
        }
    } else end_tasks(program.table, false);
    // The print reads what the code made, so it comes before the first byte of the answer. It counts in the time of the request, so a value whose
    // print does not end in time stops the request as a run that does not.
    AnswerPrint print = {0};
    if (outcome == COMPLETE) {
        stop_at_test_point(3);
        if (evaluation->value_type > 0 &&
            !print_answer_value(program.table, program.slot_count, evaluation->value_type, result, time_end, &print))
            outcome = TIME_OVER;
        stop_at_test_point(4);
    }
    prctl(PR_SET_DUMPABLE, 1);
    int64_t microseconds = measure_microseconds(&start);
    if (outcome != COMPLETE) {
        if (has_backup) give_failure_to_backup(done[1], outcome, microseconds, fault);
        send_failure(connection, outcome, microseconds, fault);
    } else {
        // The copy ends before the first byte of the answer: after it, a death of the instance loses the instance, and no answer says that
        // the request took effect when it did not. With an edit, the copy waits for the word of the copy of the holder.
        bool is_edited = has_edit;
        if (has_backup && is_edited) {
            try_to_write(done[1], "w", 1);
            stop_at_test_point(15);
        } else if (has_backup) {
            try_to_write(done[1], "d", 1);
            close(done[1]);
            stop_at_test_point(5);
            wait_for_backup();
        }
        stop_at_test_point(6);
        Writer answer = make_answer();
        int64_t changed = 0;
        for (int64_t index = 0; index < evaluation->result_count; index++) changed += result[evaluation->results[index].flag_offset] & 1;
        add_number(&answer, COMPLETE);
        add_number(&answer, getpid());
        add_number(&answer, microseconds);
        add_number(&answer, changed);
        for (int64_t index = 0; index < evaluation->result_count; index++) {
            Place *place = &evaluation->results[index];
            if (result[place->flag_offset] & 1) {
                add_text(&answer, place->name->bytes, place->name->count);
                set_variable(place->name, place->type, result + place->offset, place->size);
                place->name = place->type = NULL;
            }
        }
        for (int index = 0; index < 3; index++) add_number(&answer, 0);
        add_text(&answer, print.start ? print.start : "", print.start_size);
        add_print_parts(&answer, &print);
        free_answer_print(&print);
        add_value_calls(&answer, evaluation->value_type, result);
        add_output(&answer);
        send_answer(connection, &answer, 7);
        stop_at_test_point(8);
        if (is_edited) end_edited_request(connection, done[1], microseconds);
    }
    free(arguments);
    free(result);
    return is_connected;
}

// Return false when the connection closed.
static bool evaluate(int connection, Reader *reader) {
    Evaluation evaluation = {0};
    output[0].size = output[1].size = 0;
    const char *refusal = take_evaluation(reader, &evaluation);
    bool is_connected = !reader->is_short;
    if (is_connected && refusal) {
        Fault fault = {.text = refusal, .size = strlen(refusal)};
        send_failure(connection, REFUSED, 0, &fault);
    }
    else if (is_connected) is_connected = run_evaluation(connection, &evaluation);
    free_evaluation(&evaluation);
    return is_connected;
}

// ------------------------------------------------------------------------------------------------------------------------------ other requests

static bool forget(int connection, Reader *reader) {
    int64_t count = take_count(reader, 8);
    Text **names = allocate(count, sizeof *names);
    for (int64_t index = 0; index < count; index++) names[index] = take_text(reader);
    bool is_connected = !reader->is_short;
    if (is_connected) {
        Writer answer = make_answer();
        add_number(&answer, getpid());
        int64_t forgotten = 0;
        for (int64_t index = 0; index < count; index++)
            if (find_variable(names[index])) forgotten++;
        add_number(&answer, forgotten);
        for (int64_t index = 0; index < count; index++)
            if (forget_variable(names[index])) add_text(&answer, names[index]->bytes, names[index]->count);
        send_answer(connection, &answer, 0);
    }
    for (int64_t index = 0; index < count; index++) free(names[index]);
    free(names);
    return is_connected;
}

// Tell the server the branch of the instance, so that the holder of this branch gets its next requests. The instance sends it, and not the copy of the holder,
// because the server knows an instance by its control socket, also when the instance has another name at the time when the server reads the message.
static void tell_branch(void) {
    if (control < 0) return;
    Writer message = {0};
    add_number(&message, MESSAGE_BRANCH);
    for (int index = 0; index < 4; index++) add_number(&message, 0);
    add_bytes(&message, branch->bytes, branch->count);
    send(control, message.bytes, message.size, MSG_DONTWAIT | MSG_NOSIGNAL);
    free(message.bytes);
}

static bool is_type(int64_t slot) { return slot >= 1 && slot <= program.slot_count && program.names[slot] && program.table[slot]; }

// Read the variables with the slots of their types, or 0 for a type without a description. Return why they do not fit the instance, or NULL.
static const char *take_held_variables(Reader *reader, OldTypes *types) {
    const char *refusal = NULL;
    types->variable_count = take_count(reader, 2 * 8);
    types->variables = allocate(types->variable_count, sizeof *types->variables);
    for (int64_t index = 0; index < types->variable_count; index++) {
        Text *name = take_text(reader);
        const Variable *variable = find_variable(name);
        free(name);
        int64_t slot = take_number(reader);
        if (!variable || (slot != 0 && !is_type(slot))) refusal = "the request names a variable that the instance does not have";
        else types->variables[index] = (HeldVariable){.type = slot, .bytes = variable->bytes, .size = variable->size};
    }
    return refusal;
}

// Read which values can not stay in the newer program. Return why the lists do not fit the table, or NULL.
static const char *take_old_types(Reader *reader, OldTypes *types, int64_t *flags) {
    types->slot_count = program.slot_count;
    types->kinds = allocate(program.slot_count + 1, sizeof *types->kinds);
    const char *refusal = NULL;
    for (int64_t index = 0, count = take_count(reader, 2 * 8); index < count; index++) {
        int64_t slot = take_number(reader), kind = take_number(reader);
        if (!is_type(slot) || (kind != OLD_TYPE && kind != OLD_HOLDER)) refusal = "an old type of the request is outside the table";
        else types->kinds[slot] = (uint8_t)kind;
    }
    types->pair_count = take_count(reader, 2 * 8);
    types->pairs = allocate(types->pair_count, 2 * sizeof *types->pairs);
    for (int64_t index = 0; index < 2 * types->pair_count; index++) {
        types->pairs[index] = take_number(reader);
        if (!is_type(types->pairs[index])) refusal = "a pair of types of the request is outside the table";
    }
    *flags = take_number(reader);
    const char *variable_refusal = take_held_variables(reader, types);
    return refusal ? refusal : variable_refusal;
}

static void free_old_types(OldTypes *types) {
    free(types->kinds);
    free(types->pairs);
    free(types->variables);
}

static bool has_old_types(const OldTypes *types) {
    for (int64_t slot = 1; slot <= types->slot_count; slot++)
        if (types->kinds[slot] != KEPT_TYPE) return true;
    return types->pair_count > 0;
}

// Forget the values of some computed constants. Return why the list does not fit the table, or NULL.
static const char *take_old_constants(Reader *reader) {
    const char *refusal = NULL;
    for (int64_t index = 0, count = take_count(reader, 8); index < count; index++) {
        int64_t slot = take_number(reader);
        if (slot < 1 || slot > program.slot_count) refusal = "a constant of the request is outside the table";
        else forget_constant_value(slot);
    }
    return refusal;
}

// Take the number of another program, its branch, and the entries of the types that changed, when each value of the instance can stay. Else change nothing, and
// name the values that can not. Without a type whose values can not stay, no search is necessary. A search also comes before a change of the values of `DataType`.
// Return false when the connection closed.
static bool update(int connection, Reader *reader) {
    int64_t number = take_number(reader);
    Text *new_branch = take_text(reader);
    OldTypes types = {0};
    OldReport report = {0};
    int64_t flags = 0;
    const char *refusal = take_entries(reader);
    if (!refusal) refusal = take_old_types(reader, &types, &flags);
    if (!refusal && !reader->is_short && (flags & HAS_NEW_TYPES || has_old_types(&types))) {
        hold_variables(NULL, 0);
        forget_last_run(&program);
        find_old_values(program.table, &types, &report);
    }
    bool has_old_values = report.count > 0 || flags & ONLY_CHECKS;
    if (!refusal && !reader->is_short && !has_old_values) refusal = take_entries(reader);
    if (!refusal && !reader->is_short && !has_old_values) refusal = take_old_constants(reader);
    bool is_whole = !reader->is_short || refusal;
    if (is_whole && !refusal && !has_old_values) {
        if (flags & HAS_NEW_TYPES) correct_type_values(program.table, &types);
        program_number = number;
        Text *old_branch = branch;
        branch = new_branch;
        new_branch = old_branch;
        tell_branch();
    }
    free(new_branch);
    if (is_whole) {
        Writer answer = make_answer();
        add_number(&answer, refusal ? REFUSED : has_old_values ? HAS_OLD_VALUES : 0);
        add_number(&answer, getpid());
        add_text(&answer, refusal ? refusal : "", refusal ? (int64_t)strlen(refusal) : 0);
        add_old_values(&answer, &report);
        send_answer(connection, &answer, 0);
    }
    free_old_report(&report);
    free_old_types(&types);
    return is_whole;
}

// The slots with names: the types that the code of the requests reached, of which each value of the instance has one, and the fields that a run finds by a name.
// The place of the entry of a type says which description of the type the instance has.
static void answer_types(int connection) {
    Writer answer = make_answer();
    int64_t count = 0;
    for (int64_t slot = 1; slot <= program.slot_count; slot++) count += program.names[slot] != NULL;
    add_number(&answer, count);
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (program.names[slot]) {
            const char *entry = program.table[slot];
            add_number(&answer, slot);
            add_number(&answer, is_program_code(&program, entry) ? entry - program.code : -1);
        }
    count = 0;
    for (int64_t slot = 1; slot <= program.slot_count; slot++) count += has_constant_value(slot);
    add_number(&answer, count);
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (has_constant_value(slot)) add_number(&answer, slot);
    send_answer(connection, &answer, 0);
}

// List the values that live. The search and the entries of the request change only this copy of the instance, so its process ends here.
static _Noreturn void answer_live_values(int connection, Reader *reader) {
    OldTypes held = {0};
    LiveReport *report = map_memory(sizeof *report, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    const char *refusal = take_entries(reader);
    if (!refusal) refusal = take_held_variables(reader, &held);
    if (!refusal && reader->is_short) refusal = "the request is too short";
    if (!refusal) {
        hold_variables(NULL, 0);
        forget_last_run(&program);
        list_held_values(program.table, &held, report);
    }
    Writer answer = make_answer();
    add_number(&answer, refusal ? REFUSED : 0);
    add_text(&answer, refusal ? refusal : "", refusal ? (int64_t)strlen(refusal) : 0);
    add_number(&answer, report->living_bytes);
    add_number(&answer, report->word_count);
    add_bytes(&answer, report->words, report->word_count * sizeof *report->words);
    send_answer(connection, &answer, 0);
    _exit(0);
}

static void answer_state(int connection) {
    Writer answer = make_answer();
    add_number(&answer, getpid());
    add_number(&answer, get_used_memory());
    add_number(&answer, program_number);
    add_number(&answer, code_file_number);
    add_number(&answer, measure_microseconds(&start_time) / 1000000);
    add_number(&answer, has_backup);
    add_number(&answer, safety_level);
    add_number(&answer, get_search_threads());
    add_text(&answer, instance_name->bytes, instance_name->count);
    add_text(&answer, branch->bytes, branch->count);
    add_text(&answer, origin ? origin->bytes : "", origin ? origin->count : 0);
    add_number(&answer, variable_count);
    for (int64_t index = 0; index < variable_count; index++) {
        add_text(&answer, variables[index].name->bytes, variables[index].name->count);
        add_text(&answer, variables[index].type->bytes, variables[index].type->count);
    }
    add_number(&answer, kept_type_count);
    for (int64_t index = 0; index < kept_type_count; index++) {
        add_number(&answer, kept_types[index]);
        add_number(&answer, kept_types[index] > 0 && ((const TypeDescription *)program.table[kept_types[index]])->calls_place != 0);
    }
    send_answer(connection, &answer, 0);
}

// ------------------------------------------------------------------------------------------------------------------------- a copy that lives on

// Receive one number with `count` files. Return false when the connection closed or the number has other files.
static bool receive_files(int connection, int *files, int count) {
    int64_t number;
    union {
        struct cmsghdr header;
        char bytes[CMSG_SPACE(4 * sizeof(int))];
    } parts;
    struct iovec place = {.iov_base = &number, .iov_len = sizeof number};
    struct msghdr message = {.msg_iov = &place, .msg_iovlen = 1, .msg_control = parts.bytes, .msg_controllen = sizeof parts.bytes};
    ssize_t size;
    while ((size = recvmsg(connection, &message, MSG_CMSG_CLOEXEC | MSG_WAITALL)) < 0 && errno == EINTR) {}
    int received[4], received_count = 0;
    struct cmsghdr *part = size > 0 ? CMSG_FIRSTHDR(&message) : NULL;
    if (part && part->cmsg_level == SOL_SOCKET && part->cmsg_type == SCM_RIGHTS) {
        received_count = (int)((part->cmsg_len - CMSG_LEN(0)) / sizeof(int));
        memcpy(received, CMSG_DATA(part), received_count * sizeof(int));
    }
    if (size == sizeof number && received_count == count) {
        memcpy(files, received, count * sizeof(int));
        return true;
    }
    for (int index = 0; index < received_count; index++) close(received[index]);
    return false;
}

// Read the end of each copy that ended, so that the system forgets its process. The code of a request can wait for a process that it started, so the
// instance asks only for its copies. The backup that took the place of an instance is no parent of the copies, and forgets them here.
static void forget_ended_copies(void) {
    int64_t kept = 0;
    for (int64_t index = 0; index < copy_count; index++)
        if (waitpid(copies[index], NULL, WNOHANG) == 0) copies[kept++] = copies[index];
    copy_count = kept;
}

static void add_copy(pid_t copy) {
    copies = reallocate(copies, (copy_count + 1) * sizeof *copies);
    copies[copy_count++] = copy;
}

// Let a copy of the instance list the values that live, while the instance takes its next request. The connection closes, so a copy that ends before its answer gives none.
static void list_live_values(int connection, Reader *reader) {
    pid_t copy = fork();
    if (copy == 0) {
        prctl(PR_SET_PDEATHSIG, SIGKILL);
        close(listener);
        if (control >= 0) close(control);
        answer_live_values(connection, reader);
    }
    if (copy > 0) add_copy(copy);
}

// Be an instance with a name of its own. The copy closes the sockets of the instance, and searches its memory: the instance writes into its pages from now on,
// so each page without a live value that the copy keeps would cost the machine a page. Then the copy says that it takes requests.
static void start_copy(int connection, Text *name, const int *files) {
    stop_at_test_point(20);
    close(listener);
    if (control >= 0) close(control);
    control = files[0];
    listener = files[1];
    origin = instance_name;
    instance_name = name;
    copy_count = 0;
    munmap(output, 2 * sizeof *output);
    map_output();
    forget_outputs();
    clock_gettime(CLOCK_MONOTONIC, &start_time);
    hold_variables(NULL, 0);
    search_kept_region(&program);
    stop_at_test_point(21);
    Writer answer = make_answer();
    add_number(&answer, 0);
    add_number(&answer, getpid());
    add_text(&answer, "", 0);
    send_answer(connection, &answer, 22);
    stop_at_test_point(23);
}

// Make a copy of the instance that lives on, with all variables. Return false when the connection must close: the copy answers, and the instance takes its
// next request.
static bool copy_instance(int connection, Reader *reader) {
    Text *name = take_text(reader);
    int files[2];
    if (reader->is_short || !receive_files(connection, files, 2)) {
        free(name);
        return false;
    }
    stop_at_test_point(19);
    pid_t copy = fork();
    if (copy == 0) {
        start_copy(connection, name, files);
        return false;
    }
    int reason = errno;
    stop_at_test_point(24);
    close(files[0]);
    close(files[1]);
    free(name);
    if (copy > 0) {
        add_copy(copy);
        return false;
    }
    char text[160];
    snprintf(text, sizeof text, "the system makes no copy of the process: %s", strerror(reason));
    Writer answer = make_answer();
    add_number(&answer, REFUSED);
    add_number(&answer, getpid());
    add_text(&answer, text, (int64_t)strlen(text));
    send_answer(connection, &answer, 0);
    return true;
}

// ---------------------------------------------------------------------------------------------------------------------------------- connections

static Text *make_text(const char *bytes, int64_t count) {
    Text *text = allocate(1, sizeof *text + count + 1);
    text->count = count;
    memcpy(text->bytes, bytes, count);
    return text;
}

// Take a message of the server. Return false when the instance must end.
static bool take_control_message(void) {
    struct {
        int64_t words[5];
        char text[256];
    } message;
    ssize_t size;
    while ((size = recv(control, &message, sizeof message, 0)) < 0 && errno == EINTR) {}
    if (size < (ssize_t)sizeof message.words || message.words[0] != MESSAGE_PLACE) return false;
    size -= sizeof message.words;
    const char *end = memchr(message.text, '\n', size);
    if (!end) return false;
    int64_t count = end - message.text;
    free(instance_name);
    free(origin);
    instance_name = make_text(message.text, count);
    origin = size - count > 1 ? make_text(end + 1, size - count - 1) : NULL;
    return true;
}

// Wait until a file can be read, and take each message of the server that came before. Return false when the instance must end. The server sends the place
// of the instance before an agent learns of it, and `poll` looks at the file first, so a request never sees the old place.
static bool wait_for(int file) {
    while (true) {
        struct pollfd sources[2] = {{.fd = file, .events = POLLIN}, {.fd = control, .events = POLLIN}};
        if (poll(sources, control >= 0 ? 2 : 1, -1) < 0) {
            if (errno != EINTR) fail("cannot wait for a request");
        } else if (control < 0 || sources[1].revents == 0) return true;
        else if (!take_control_message()) return false;
    }
}

// Answer the requests of a connection until it closes. Return false when the instance must end.
static bool serve_connection(int connection) {
    bool is_connected = true;
    while (is_connected) {
        if (!wait_for(connection)) return false;
        Reader reader;
        if (!read_message(connection, &reader)) break;
        int64_t kind = take_number(&reader);
        if (kind == REQUEST_EVALUATE) is_connected = evaluate(connection, &reader);
        else if (kind == REQUEST_FORGET) is_connected = forget(connection, &reader);
        else if (kind == REQUEST_STATE) answer_state(connection);
        else if (kind == REQUEST_TYPES) answer_types(connection);
        else if (kind == REQUEST_UPDATE) is_connected = update(connection, &reader);
        else if (kind == REQUEST_COPY) is_connected = copy_instance(connection, &reader);
        else if (kind == REQUEST_LIVE) {
            list_live_values(connection, &reader);
            is_connected = false;
        }
        else if (kind == REQUEST_STOP) {
            Writer answer = make_answer();
            add_number(&answer, getpid());
            send_answer(connection, &answer, 0);
            return false;
        } else is_connected = false;
        free((char *)reader.bytes);
    }
    close(connection);
    return true;
}

// The instance ends with `_exit`. The functions that a C library runs at `exit` can wait for a thread of the library, and a copy does not have the threads of
// the process that it is a copy of.
_Noreturn void run_instance(const char *code_path) {
    signal(SIGCHLD, SIG_DFL);
    signal(SIGPIPE, SIG_IGN);           // a client or a copy that is gone is no fault of the instance
    int64_t header[10];
    read_request(header, sizeof header);
    program = open_program(code_path, header[0]);
    read_entries(&program, STDIN_FILENO, header[1]);
    read_names(&program, STDIN_FILENO);
    prepare_calls(header[2]);
    if (header[9]) set_search_threads(header[9]);       // the option `--search-threads`
    map_output();
    set_output(keep_request_output, keep_request_error_output, NULL);
    has_backup = header[3] != 0;
    control = (int)header[4];
    listener = (int)header[5];
    program_number = header[6];
    code_file_number = header[7];
    safety_level = header[8];
    instance_name = read_text();
    branch = read_text();
    keep_region();
    clock_gettime(CLOCK_MONOTONIC, &start_time);
    write_bytes(STDOUT_FILENO, "r", 1);
    empty_file(STDIN_FILENO);           // the instance answers only on its connections
    empty_file(STDOUT_FILENO);
    while (wait_for(listener)) {
        int connection = accept4(listener, NULL, NULL, SOCK_CLOEXEC);
        if (connection < 0 && (errno == EINTR || errno == ECONNABORTED)) continue;
        if (connection < 0) fail("cannot take a connection");
        forget_ended_copies();
        if (!serve_connection(connection)) break;
    }
    call_end_functions(false);
    _exit(0);
}
