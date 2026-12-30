// Machine code that comes while the tests run.
//
// The server makes the code of some functions only when a test calls one of them. These are the late functions. The processes of the tests and the compile
// processes share one file in memory, the exchange. It has a state for each late function:
//
//   LATE_MISSING ── a test calls it ──> LATE_WISHED ── a compile process takes it ──> LATE_IN_WORK ──> LATE_READY, or LATE_REFUSED
//
// The process of the test waits until the last step. Each step is one operation of the processor, so signal 9 can end each process at each moment, and no
// function stays between two states. The list of the wishes is only the fast way from a test to a compile process: each compile process waits for the next number
// of this list. When a process ended before it wrote its wish into the list, a compile process without work finds the state after a second.
//
// The server in the language calls the functions with the address of the exchange, and with the number of a compile process, its maker. The run process calls the same ones.

#include "Runtime.h"
#include <errno.h>
#include <limits.h>
#include <linux/futex.h>
#include <stdatomic.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

enum { LATE_MISSING, LATE_WISHED, LATE_READY, LATE_REFUSED, LATE_IN_WORK };     // the last one plus the number of the maker
enum { MAKER_LIMIT = 1024 };            // the most compile processes of one exchange
#define NO_MORE_WISHES UINT32_MAX       // in the list of the wishes: no test runs any more

typedef struct {
    _Atomic uint32_t state;
    uint32_t slot;
    int64_t place, size;                // of the block in the file of the late code
} LateFunction;

// In each list, a function is its number plus 1, and 0 is an entry that nobody wrote yet. A maker waits for the entry of the wishes that its ticket names, also plus 1.
struct Exchange {
    int64_t count;                      // the number of the late functions
    _Atomic uint32_t is_over;           // no test runs any more
    _Atomic uint32_t wish_count, ticket_count, ready_count;
    _Atomic uint32_t tickets[MAKER_LIMIT], works[MAKER_LIMIT];
    LateFunction functions[];           // then the list of the wishes, and then that of the functions that are ready
};

static _Atomic uint32_t *get_wishes(Exchange *exchange) { return (_Atomic uint32_t *)(exchange->functions + exchange->count); }
static _Atomic uint32_t *get_ready_list(Exchange *exchange) { return get_wishes(exchange) + exchange->count + MAKER_LIMIT; }

static size_t compute_size(int64_t count) { return sizeof(Exchange) + count * sizeof(LateFunction) + (2 * count + MAKER_LIMIT) * sizeof(uint32_t); }

// Waits until a word has another value than `value`, for a second at most.
static void wait_for_change(_Atomic uint32_t *word, uint32_t value) {
    struct timespec pause = {.tv_sec = 1};
    syscall(SYS_futex, word, FUTEX_WAIT, value, &pause, NULL, 0);
}

static void wake_waiting(_Atomic uint32_t *word) { syscall(SYS_futex, word, FUTEX_WAKE, INT_MAX, NULL, NULL, 0); }

static bool change_word(_Atomic uint32_t *word, uint32_t before, uint32_t after) { return atomic_compare_exchange_strong(word, &before, after); }

static Exchange *map_exchange(int file, int64_t count) {
    if (count < 1 || count > SLOT_LIMIT) fail("the number of the late functions is outside of its limits");
    Exchange *exchange = mmap(NULL, compute_size(count), PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
    if (exchange == MAP_FAILED) fail("cannot map the memory of the late code");
    return exchange;
}

// Makes the exchange for `count` functions in an empty file, and maps it into the memory of this process and of its later copies.
Exchange *make_exchange(int64_t file, int64_t count) {
    if (ftruncate((int)file, compute_size(count)) < 0) fail("cannot make the memory of the late code");
    Exchange *exchange = map_exchange((int)file, count);
    exchange->count = count;
    return exchange;
}

// Maps the exchange that another process made in a file.
Exchange *open_exchange(int file) {
    int64_t count;
    if (pread(file, &count, sizeof count, 0) != sizeof count) fail("the memory of the late code is not complete");
    return map_exchange(file, count);
}

void free_exchange(Exchange *exchange) { munmap(exchange, compute_size(exchange->count)); }

int64_t count_late_functions(const Exchange *exchange) { return exchange->count; }
int64_t get_late_slot(const Exchange *exchange, int64_t index) { return exchange->functions[index].slot; }
void set_late_slot(Exchange *exchange, int64_t index, int64_t slot) { exchange->functions[index].slot = (uint32_t)slot; }

// --------------------------------------------------------------------------------------------------------------------------- the tests

// Gives the place of the block of a function, and waits until it is there. The result is -1 when the server could not make the block.
int64_t wait_for_late_code(Exchange *exchange, int64_t index) {
    LateFunction *function = &exchange->functions[index];
    if (change_word(&function->state, LATE_MISSING, LATE_WISHED)) {
        _Atomic uint32_t *wish = &get_wishes(exchange)[atomic_fetch_add(&exchange->wish_count, 1)];
        if (change_word(wish, 0, (uint32_t)index + 1)) wake_waiting(wish);
    }
    for (;;) {
        uint32_t state = atomic_load(&function->state);
        if (state == LATE_READY) return function->place;
        if (state == LATE_REFUSED) return -1;
        // After the end of the tests, only a process that a test left behind can wait here. It ends, because nobody makes the function.
        if (state == LATE_WISHED && atomic_load(&exchange->is_over)) _exit(UNMADE);
        wait_for_change(&function->state, state);
    }
}

// Gives the function with a number in the list of those that are ready, or -1 when the list does not have it yet.
int64_t get_ready_function(Exchange *exchange, int64_t number) {
    return number < exchange->count ? (int64_t)atomic_load(&get_ready_list(exchange)[number]) - 1 : -1;
}

int64_t get_late_place(const Exchange *exchange, int64_t index) { return exchange->functions[index].place; }

// ------------------------------------------------------------------------------------------------------------------------------ the server

static bool take_wished(Exchange *exchange, int64_t maker, int64_t index) {
    atomic_store(&exchange->works[maker], (uint32_t)index + 1);
    return change_word(&exchange->functions[index].state, LATE_WISHED, LATE_IN_WORK + (uint32_t)maker);
}

// Takes one of the functions that a test wished and that no maker has, or gives -1.
static int64_t search_wished(Exchange *exchange, int64_t maker) {
    for (int64_t index = 0; index < exchange->count; index++)
        if (atomic_load(&exchange->functions[index].state) == LATE_WISHED && take_wished(exchange, maker, index)) return index;
    return -1;
}

// Gives a maker the next function that a test wished, and waits until there is one. The result is -1 when no test runs any more and no wish is left.
int64_t take_late_wish(Exchange *exchange, int64_t maker) {
    for (;;) {
        uint32_t ticket = atomic_load(&exchange->tickets[maker]);
        if (!ticket) {
            ticket = atomic_fetch_add(&exchange->ticket_count, 1) + 1;
            atomic_store(&exchange->tickets[maker], ticket);
        }
        _Atomic uint32_t *wish = &get_wishes(exchange)[ticket - 1];
        bool is_over = atomic_load(&exchange->is_over);
        uint32_t value = atomic_load(wish);
        if (value && value != NO_MORE_WISHES) {
            atomic_store(&exchange->tickets[maker], 0);
            if (take_wished(exchange, maker, value - 1)) return value - 1;
            continue;
        }
        if (!is_over && !value) {
            wait_for_change(wish, 0);
            if (atomic_load(wish)) continue;
        }
        int64_t index = search_wished(exchange, maker);
        if (index >= 0 || is_over) return index;
    }
}

static void change_state(Exchange *exchange, int64_t index, uint32_t state) {
    atomic_store(&exchange->functions[index].state, state);
    wake_waiting(&exchange->functions[index].state);
}

// Gives the tests a function whose block is in the file of the late code.
void finish_late_function(Exchange *exchange, int64_t index, int64_t place, int64_t size) {
    exchange->functions[index].place = place;
    exchange->functions[index].size = size;
    change_state(exchange, index, LATE_READY);
    uint32_t number = atomic_fetch_add(&exchange->ready_count, 1);
    atomic_store(&get_ready_list(exchange)[number], (uint32_t)index + 1);
}

// Ends the run of each test that calls a function, because nobody can make its block.
void refuse_late_function(Exchange *exchange, int64_t index) { change_state(exchange, index, LATE_REFUSED); }

// Gives the function that a maker had in work when it ended, or -1.
int64_t find_late_work(Exchange *exchange, int64_t maker) {
    int64_t index = (int64_t)atomic_load(&exchange->works[maker]) - 1;
    return index >= 0 && atomic_load(&exchange->functions[index].state) == LATE_IN_WORK + (uint32_t)maker ? index : -1;
}

// No test runs any more. The makers take all wishes that are there, and then `take_late_wish` gives them -1. A maker that takes its ticket after this function read
// their count knows it from `is_over`.
void end_late_wishes(Exchange *exchange) {
    atomic_store(&exchange->is_over, 1);
    for (uint32_t number = 0, count = atomic_load(&exchange->ticket_count); number < count; number++) {
        _Atomic uint32_t *wish = &get_wishes(exchange)[number];
        if (change_word(wish, 0, NO_MORE_WISHES)) wake_waiting(wish);
    }
}

// The size of the block of a function, 0 when no test called the function, or -1 when nobody could make the block.
int64_t get_late_size(Exchange *exchange, int64_t index) {
    uint32_t state = atomic_load(&exchange->functions[index].state);
    return state == LATE_READY ? exchange->functions[index].size : state == LATE_REFUSED ? -1 : 0;
}
