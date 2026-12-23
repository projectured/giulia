# Runs tests with the run process, which is a small program in C in the folder `runtime`. The two
# processes send 64-bit numbers through pipes. `runtime/TestRun.c` describes them.

struct RunException <: Exception
    message::String
end

Base.showerror(io::IO, exception::RunException) = print(io, "RunException: ", exception.message)

"""
What a test gave. `stack_full` is a program that calls too deep. `stopped` is a program that ended its run, such as
with `error` or with an index outside of an array. `crashed` is a fault of the compiler or of a C function. The numbers
are those of `Outcome` in `runtime/Runtime.h`.
"""
@enum TestOutcome passed failed stack_full time_over stopped crashed

"""
Why a run stopped, as data: the kind of the fault, the slot of the method of a broken condition with the place of the condition in its part, and
the text of the fault: that of `error`, the value of a broken `provides`, or what a fault of the language says. A broken declaration has the slot
of the method that declares with the number of the fact, and its text is the name of the C function that the run called. An exception that no other
kind describes has the slot of its type. A run that did not stop has the kind 0 and no text.
"""
struct RunFault
    kind::Int
    slot::String
    place::Int
    text::String
end

const NO_FAULT = RunFault(0, "", 0, "")

is_no_fault(fault::RunFault) = fault.kind == 0 && isempty(fault.text)

"The fault from the numbers of an answer of a run process. `slots` gives the slot of each number of the program table."
function read_run_fault(slots, kind::Integer, first_number::Integer, text::String)
    Compiler.has_fault_slot(kind) || return RunFault(kind, "", 0, text)
    return RunFault(kind, slots[mod(first_number, Compiler.CONDITION_PLACE_UNIT)], div(first_number, Compiler.CONDITION_PLACE_UNIT), text)
end

"""
Why a run stopped, with the long numbers of things that `show_names` turns into names. A broken condition has the text of the condition, and a
broken declaration names the method that declares. The body of a method with keywords has a slot of its own, and the reason names the method.
"""
function describe_run_fault(checked::CheckedProgram, fault::RunFault)
    Compiler.has_fault_method(fault.kind) || return fault.text
    return @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        (; bound) = questions
        (; names) = questions.program
        code_slot = Compiler.get_number!(names, fault.slot)
        slot = Compiler.get_positional_slot(names, code_slot)
        definition = Compiler.show_definition(bound, Compiler.find_code_thing(bound, code_slot))
        Compiler.describe_method_fault(questions.program, definition, names.texts[slot], fault.kind, fault.place, fault.text)
    end
end

"""
What an answer says about a run that stopped: the type of the exception, when the fault is one in Julia, and the reason. The names have the long
numbers of things.
"""
function describe_stop(checked::CheckedProgram, fault::RunFault, reason::String = describe_run_fault(checked, fault))
    exception = @lock COMPILER_LOCK begin
        (; names) = use_questions!(checked).program
        Compiler.get_exception_name(names, fault.kind, Compiler.get_number!(names, fault.slot))
    end
    return isempty(exception) ? (; reason) : (; exception, reason)
end

"""
The result of a test. `signal` is the signal of a crash, or 0. `used_slots` holds the function in each
slot that ran for the test, also when the test did not end. `selections` names each method that a call with values of open types
selected, as `selected f(M)`, and each field that the run found by its name, as `found size(Item)`. `fault` says why a test stopped.
`depends_on_memory` says that the test called too deep, also when a `catch`
took the exception and the test passed, or that a search for free memory made a `WeakRef` empty.
"""
struct TestResult
    test::String
    outcome::TestOutcome
    signal::Int
    depends_on_memory::Bool
    used_slots::Set{String}
    selections::Set{String}
    fault::RunFault
end

"The signature of a test: no argument, and a `Bool` as its result."
const TEST_SIGNATURE = SignatureInput([], "Bool", [], [])

"""
Run tests of a checked program, and return a result for each test. `code` is the code of each function that the tests reach and of
`TEST_SIGNATURE`, as `use_code!` returns it. `time_limit` is in seconds of processor time, for each test.
`copy_count` is the number of tests that run at the same time.
"""
function run_tests(runtime_path::String, store::Store, checked::CheckedProgram, code::CodeUse, tests::Vector{String};
                   time_limit::Real = 1.0, copy_count::Int = Sys.CPU_THREADS)
    (; offsets) = code
    slot_numbers = @lock store.lock SlotNumbers(slot => get_slot_number!(store, slot) for slot in keys(offsets))
    slots = Dict(number => slot for (slot, number) in slot_numbers)
    header = [maximum(values(slot_numbers); init = 0), length(offsets), length(tests), only(code.callers),
              round(Int, time_limit * 1_000_000), copy_count]
    entries = [number for (slot, offset) in offsets for number in (slot_numbers[slot], offset)]
    request = IOBuffer()
    write(request, header, entries)
    write_slot_names(request, find_run_names(checked, slot_numbers))
    write(request, [slot_numbers[test] for test in tests])
    answer = run_process(`$runtime_path run-tests $(store.code_path)`, take!(request))
    numbers = collect(reinterpret(Int, answer))
    results = Dict{String,TestResult}()
    position = 1
    while position <= length(numbers)
        test, outcome, signal, depends_on_memory, kind, first_number, _, size, count, selection_size = numbers[position:position+9]
        used_slots = Set(slots[number] for number in numbers[position+10:position+9+count])
        position += 10 + count
        selections = read_selections(slots, numbers[position:position+selection_size-1])
        position += selection_size
        fault = read_run_fault(slots, kind, first_number, String(reinterpret(UInt8, numbers[position:position+cld(size, 8)-1])[1:size]))
        results[slots[test]] = TestResult(slots[test], TestOutcome(outcome), signal, depends_on_memory == 1, used_slots, selections, fault)
        position += cld(size, 8)
    end
    return [results[test] for test in tests]
end

"The names of the types and of the fields for a run process that runs code of a checked program, each with its number in the request."
function find_run_names(checked::CheckedProgram, slot_numbers::Dict{String,Int})
    types = Pair{Int,String}[slot_numbers[slot] => name for (slot, name) in find_type_names(keys(slot_numbers))]
    return @lock COMPILER_LOCK [types; find_field_names(use_questions!(checked).program, slot_numbers)]
end

"The names of the selections of a test, from the numbers of each row: its slot, the number of the types, and the types."
function read_selections(slots::Dict{Int,String}, numbers::Vector{Int})
    selections = Set{String}()
    place = 1
    while place <= length(numbers)
        select, count = numbers[place], numbers[place+1]
        push!(selections, make_selected_name(slots[select], [slots[type] for type in numbers[place+2:place+1+count]]))
        place += 2 + count
    end
    return selections
end

describe_end(process::Base.Process) = process.termsignal == 0 ? "the exit code $(process.exitcode)" : "the signal $(process.termsignal)"

"Send numbers or bytes to a new process, and return the bytes that it answers."
function run_process(command::Cmd, request::Vector)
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
    return answer
end
