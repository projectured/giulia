// The samples of a run: what `Samples.c` counts, and what a process with a profile gives to the server. A profile is one of the time or one of the memory.

#include "Runtime.h"

// Where a run is at a sample: in the code of the program, in the machine, in the search for free memory, or in a C function.
enum SampledPart { PART_CODE, PART_MACHINE, PART_SEARCH, PART_C_FUNCTION, PART_COUNT };

enum { SAMPLED_LIST_ROOM = 1 << 17, SAMPLED_CALL_ROOM = 1 << 24 };

// A list of calls with the time or the bytes of its samples. Its calls lie one after the other in `Samples`.
typedef struct {
    uint64_t hash;
    int64_t amount;                     // in ns or in bytes
    int64_t first_call, call_count;
} SampledList;

// The sum of all samples. It lies in memory that a process shares with its copies, so the runs of several copies, one after the other, add to one sum. A time
// is processor time in ns, without that of the samples themselves.
typedef struct {
    int64_t sample_count;
    int64_t processor_time, waiting_time;
    int64_t pending_time;               // the processor time after the last sample; the next sample stands for it too, also in a later run
    int64_t part_times[PART_COUNT];
    int64_t taken_bytes;                // in a profile of the memory: what a run took for its values, also what it gave back
    int64_t unknown_amount;             // the time or the bytes of the samples without a complete list
    int64_t list_count, call_count;
    int64_t is_memory, list_place, call_place;  // for a reader of a file with this struct: whether the amounts are bytes, and the places of `lists` and `calls`
    int32_t places[2 * SAMPLED_LIST_ROOM];      // for the hash of a list, its place in `lists` plus 1
    SampledList lists[SAMPLED_LIST_ROOM];
    SampledCall calls[SAMPLED_CALL_ROOM];
} Samples;

// Lets each run of this process and of its copies add its samples to `samples`, after `prepare_calls`. The code of the program must have the tables of its calls.
void prepare_samples(Samples *samples);

// The same for samples of the memory: one for `step` bytes, or one for each value with the step 1.
void prepare_memory_samples(Samples *samples, int64_t step);

// The samples of a program that makes copies of its process: each process has a file with a `Samples` in the folder.
void sample_processes(const char *folder, bool is_memory);

void run_profile(const char *code_path, const char *agent_folder);
