# Runs tests with the run process, which is a small program in C in the folder `runtime`. The two
# processes send 64-bit numbers through pipes. `runtime/TestRun.c` describes them.

struct RunException <: Exception
    message::String
end

Base.showerror(io::IO, exception::RunException) = print(io, "RunException: ", exception.message)

const RUNTIME_FOLDER = joinpath(dirname(@__DIR__), "runtime")

const C_COMPILER = `cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra`

"""
Compile the run process with the C compiler of the machine, and put it at a path. A file that has the same version stays.
"""
function build_runtime(path::String)
    version = compute_runtime_version()
    isfile(path) && readchomp(ignorestatus(`$path runtime-version`)) == version && return path
    sources = filter(endswith(".c"), readdir(RUNTIME_FOLDER; join = true))
    run(`$C_COMPILER -DRUNTIME_VERSION="\"$version\"" -o $path.new $sources`)
    mv("$path.new", path; force = true)                          # a process that runs keeps the old file
    return path
end

"The hash of what makes the run process. The result of a test depends on it, as on the size of the stack."
compute_runtime_version() =
    bytes2hex(sha256(string(C_COMPILER, (read(path, String) for path in readdir(RUNTIME_FOLDER; join = true))...)))

"""
What a test gave. `stack_full` is a program that calls too deep. `stopped` is a program that ended its run, such as
with `error` or with an index outside of an array. `crashed` is a fault of the compiler or of a C function. The numbers
are those of `Outcome` in `runtime/Runtime.h`.
"""
@enum TestOutcome passed failed stack_full time_over stopped crashed

"""
The result of a test. `signal` is the signal of a crash, or 0. `used_slots` holds the function in each
slot that ran for the test, also when the test did not end. `reason` says why a test stopped.
"""
struct TestResult
    test::String
    outcome::TestOutcome
    signal::Int
    used_slots::Set{String}
    reason::String
end

"The signature of a test: no argument, and a `Bool` as its result."
const TEST_SIGNATURE = SignatureInput([], "Bool", [])

"""
Run tests, and return a result for each test. `code` is the code of each function that the tests reach and of
`TEST_SIGNATURE`, as `use_code!` returns it. `time_limit` is in seconds of processor time, for each test.
`copy_count` is the number of tests that run at the same time.
"""
function run_tests(runtime_path::String, store::Store, code::CodeUse, tests::Vector{String};
                   time_limit::Real = 1.0, copy_count::Int = Sys.CPU_THREADS)
    (; offsets) = code
    slot_numbers = @lock store.lock SlotNumbers(slot => get_slot_number!(store, slot) for slot in keys(offsets))
    slots = Dict(number => slot for (slot, number) in slot_numbers)
    header = [maximum(values(slot_numbers); init = 0), length(offsets), length(tests), only(code.callers),
              round(Int, time_limit * 1_000_000), copy_count]
    entries = [number for (slot, offset) in offsets for number in (slot_numbers[slot], offset)]
    numbers = run_process(`$runtime_path run-tests $(store.code_path)`, [header; entries; [slot_numbers[test] for test in tests]])
    results = Dict{String,TestResult}()
    position = 1
    while position <= length(numbers)
        test, outcome, signal, size, count = numbers[position:position+4]
        used_slots = Set(slots[number] for number in numbers[position+5:position+4+count])
        position += 5 + count
        reason = String(reinterpret(UInt8, numbers[position:position+cld(size, 8)-1])[1:size])
        results[slots[test]] = TestResult(slots[test], TestOutcome(outcome), signal, used_slots, reason)
        position += cld(size, 8)
    end
    return [results[test] for test in tests]
end

describe_end(process::Base.Process) = process.termsignal == 0 ? "the exit code $(process.exitcode)" : "the signal $(process.termsignal)"

"Send numbers to a new process, and return the numbers that it answers."
function run_process(command::Cmd, request::Vector{Int})
    errors = IOBuffer()
    process = open(pipeline(command; stderr = errors), "r+")
    try
        write(process, request)
    catch exception
        exception isa Base.IOError || rethrow()           # the process ended, and its message says why
    end
    close(process.in)
    answer = read(process)
    success(process) || throw(RunException(string("the run process stopped with ", describe_end(process), ": ", strip(String(take!(errors))))))
    return collect(reinterpret(Int, answer))
end
