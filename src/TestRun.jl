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
How long the outcome of a run holds, as in `runtime/TestRun.c`: until a name of the record of the test changes; the same, but the run used something outside of the
program, or a search for free memory made a `WeakRef` empty; or only for the run. The run did not come to the end of its work, the stack was full, the names of the
types that it made have more than 256 KB together (`KEPT_NAME_LIMIT` in `runtime/Runtime.h`), or the record can not name each type that it used.
"""
@enum Validity result_stays result_can_be_old result_for_one_run result_of_full_stack result_of_long_names result_of_unnamed_type

"""
Why a run stopped, as data: the kind of the fault, the slot of the method of a broken condition with the place of the condition in its part, and
the text of the fault: that of `error`, the value of a broken `provides`, or what a fault of the language says. A broken declaration has the slot
of the method that declares with the number of the fact, and its text is the name of the C function that the run called. An exception that no other
kind describes has the slot of its type, and for a tuple, the place is the number of the bytes at the start of the text that name the type. A run that did not stop has the kind 0 and no text.
"""
struct RunFault
    kind::Int
    slot::String
    place::Int
    text::String
    condition::String       # the slot of the broken condition of a struct, or ""
end

const NO_FAULT = RunFault(0, "", 0, "", "")

is_no_fault(fault::RunFault) = fault.kind == 0 && isempty(fault.text)

"The fault from the numbers of an answer of a run process. `slots` gives the slot of each number of the program table."
function read_run_fault(slots, kind::Integer, first_number::Integer, text::String)
    Compiler.has_fault_slot(kind) || return RunFault(kind, "", 0, text, "")
    slot, place = mod(first_number, Compiler.CONDITION_PLACE_UNIT), div(first_number, Compiler.CONDITION_PLACE_UNIT)
    kind == Compiler.FAULT_MAINTAINS && return RunFault(kind, slots[slot], 0, text, slots[place])
    return RunFault(kind, slots[slot], place, text, "")
end

"""
Why a run stopped, with the long numbers of things that `show_names` turns into names. A broken condition has the text of the condition, and a
broken declaration names the method that declares.
"""
function describe_run_fault(checked::CheckedProgram, fault::RunFault)
    Compiler.has_fault_method(fault.kind) || return Compiler.get_fault_reason(fault.kind, fault.place, fault.text)
    return @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        (; bound) = questions
        (; names) = questions.program
        slot = Compiler.get_number!(names, fault.slot)
        definition_slot = isempty(fault.condition) ? slot : Compiler.get_number!(names, fault.condition)
        definition = Compiler.show_definition(bound, Compiler.find_code_thing(bound, definition_slot))
        Compiler.describe_method_fault(questions.program, definition, Compiler.describe_run_method(questions.program, slot), fault.kind, fault.place, fault.text)
    end
end

"""
What an answer says about a run that stopped: the type of the exception, when the fault is one in Julia, and the reason. The names have the long
numbers of things.
"""
function describe_stop(checked::CheckedProgram, fault::RunFault, reason::String = describe_run_fault(checked, fault))
    exception = @lock COMPILER_LOCK begin
        (; names) = use_questions!(checked).program
        Compiler.get_exception_name(names, fault.kind, Compiler.get_number!(names, fault.slot), fault.place, fault.text)
    end
    return isempty(exception) ? (; reason) : (; exception, reason)
end

"""
The calls that waited when a run ended, the innermost one first: the slot of the method of each one, and its place among the calls in the text for LLVM of
the method. `count` is the count of all calls. Of a long list, only the first 15 calls and the last 5 are in `calls` (`runtime/WaitingCalls.c`).
"""
struct WaitingCalls
    count::Int
    calls::Vector{Tuple{String,Int}}
end

const NO_CALLS = WaitingCalls(0, [])
const WAITING_CALL_LIMIT = 20                # as in `runtime/Runtime.h`

"Read the calls from the numbers of an answer of a run process, from a place on. Return also the place after them."
function read_waiting_calls(slots, numbers::Vector{Int}, first::Int)
    count = numbers[first]
    last = first + 2 * min(count, WAITING_CALL_LIMIT)
    return WaitingCalls(count, [(slots[numbers[index]], numbers[index+1]) for index in first+1:2:last]), last + 1
end

"""
The calls of the tasks of a run that ended because each task waits for another one: first the task that the run started with, and then the others, the oldest
one first. `calls` has at most `WAITING_TASK_LIMIT` tasks, and `count` is the count of all tasks. It is 0 for a run with another end.
"""
struct WaitingTasks
    count::Int
    calls::Vector{WaitingCalls}
end

const NO_TASKS = WaitingTasks(0, [])
const WAITING_TASK_LIMIT = 20                # as in `runtime/Runtime.h`

"Read the tasks from the numbers of an answer of a run process, from a place on. Return also the place after them."
function read_waiting_tasks(slots, numbers::Vector{Int}, first::Int)
    tasks, position = WaitingTasks(numbers[first], []), first + 1
    for _ in 1:min(tasks.count, WAITING_TASK_LIMIT)
        calls, position = read_waiting_calls(slots, numbers, position)
        push!(tasks.calls, calls)
    end
    return tasks, position
end

"The text of the expression that a call is, or `nothing` for a call in the code of a tree that the compiler made, such as that of a method of default values."
function show_waiting_call(checked::CheckedProgram, slot::String, place::Int)
    node = @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        nodes = split(ask_compiler(Compiler, program, Compiler.ASK_CALL_NODES, Compiler.get_number!(program.names, slot)), '\n'; keepempty = false)
        parse(Int, get(nodes, place, "0"))
    end
    return show_expression(checked, slot, node)
end

"What an answer says about the calls that waited: the method and the expression of each one, and how many calls it leaves out before the last 5."
function describe_waiting_calls(checked::CheckedProgram, waiting::WaitingCalls)
    waiting.count == 0 && return (;)
    calls = map(waiting.calls) do (method, place)
        expression = show_waiting_call(checked, method, place)
        shown_method = get_shown_slot(method)
        expression === nothing ? (; method = shown_method) : (; method = shown_method, expression)
    end
    more_calls = waiting.count - length(calls)
    return more_calls == 0 ? (; calls) : (; calls, more_calls)
end

"What an answer says about the tasks that wait for each other: the calls of each one, and how many tasks it leaves out."
function describe_waiting_tasks(checked::CheckedProgram, waiting::WaitingTasks)
    waiting.count == 0 && return (;)
    tasks = [describe_waiting_calls(checked, calls) for calls in waiting.calls]
    more_tasks = waiting.count - length(tasks)
    return more_tasks == 0 ? (; tasks) : (; tasks, more_tasks)
end

"""
The result of a test. `signal` is the signal of a crash, or 0. `used_slots` holds the function in each
slot that ran for the test, also when the test did not end. `selections` names each method that a call with values of open types
selected, as `selected f(M)`, each field that the run found by its name, as `found size(Item)`, and each type whose description the run read, as `type Box`. `fault` says why a test stopped.
`inputs` has each question of the test about a file of the machine, such as `getsize person.json`, with the hash of the answer.
`validity` says how long the outcome holds. `calls` has the
calls that waited when a fault or a full stack ended the test, and `tasks` those of each task when each one waits for another one.
"""
struct TestResult
    test::String
    outcome::TestOutcome
    signal::Int
    validity::Validity
    used_slots::Set{String}
    selections::Set{String}
    inputs::Vector{Pair{String,String}}
    fault::RunFault
    calls::WaitingCalls
    tasks::WaitingTasks
end

"The working folder of the agent of a request, where a relative path of a test starts. A request inside of this process has the folder of this process."
const AGENT_FOLDER = ScopedValue("")
get_agent_folder() = isempty(AGENT_FOLDER[]) ? pwd() : AGENT_FOLDER[]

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
    write(request, [number for test in tests for number in (slot_numbers[test], Int(declares_outside_effect(checked, test)))])
    answer = run_process(`$runtime_path run-tests $(store.code_path) $(get_agent_folder())`, take!(request))
    numbers = collect(reinterpret(Int, answer))
    results = Dict{String,TestResult}()
    position = 1
    while position <= length(numbers)
        test, outcome, signal, validity, kind, first_number, _, size, count, selection_size, input_size = numbers[position:position+10]
        marked_slots = Set(slots[number] for number in numbers[position+11:position+10+count])
        used_slots = filter(!is_read_slot, marked_slots)
        # A C function can read what the store does not see, such as a file, unless the program declares that its result depends only on its arguments.
        validity == Int(result_stays) && !all(slot -> depends_only_on_arguments(checked, slot), used_slots) && (validity = Int(result_can_be_old))
        position += 11 + count
        selections = union!(filter(is_read_slot, marked_slots), read_selections(slots, numbers[position:position+selection_size-1]))
        position += selection_size
        inputs = split(String(reinterpret(UInt8, numbers[position:position+cld(input_size, 8)-1])[1:input_size]), '\0'; keepempty = false)
        position += cld(input_size, 8)
        calls, position = read_waiting_calls(slots, numbers, position)
        tasks, position = read_waiting_tasks(slots, numbers, position)
        fault = read_run_fault(slots, kind, first_number, String(reinterpret(UInt8, numbers[position:position+cld(size, 8)-1])[1:size]))
        results[slots[test]] = TestResult(slots[test], TestOutcome(outcome), signal, Validity(validity), used_slots, selections,
                                          [name => key for (name, key) in Iterators.partition(inputs, 2)], fault, calls, tasks)
        position += cld(size, 8)
    end
    return [results[test] for test in tests]
end

"The rows `name X` for the name of a slot, which is in a text of the run of a test: one for each thing in the name."
function list_shown_names(slot::String)
    return @lock COMPILER_LOCK begin
        program = Compiler.make_program()
        String[program.names.texts[row] for row in Compiler.list_shown_names(program, Compiler.get_number!(program.names, slot))]
    end
end

"Whether the row of a slot in the record of a test stands for the name of this slot in a text of the run."
is_shown_slot(slot::String) = !startswith(slot, Compiler.SELECT_SLOT_START) && !startswith(slot, Compiler.HAS_SLOT_START) && !startswith(slot, Compiler.FIELD_SLOT_START) &&
                              !startswith(slot, Compiler.PROPERTIES_SLOT_START)

"The names of the types and of the fields for a run process that runs code of a checked program, each with its number in the request."
function find_run_names(checked::CheckedProgram, slot_numbers::Dict{String,Int})
    return @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        [Pair{Int,String}[slot_numbers[slot] => name for (slot, name) in find_type_names(program, keys(slot_numbers))]; find_field_names(program, slot_numbers);
         find_call_names(program, slot_numbers)]
    end
end

"""
The names of the selections of a test, from the numbers of each row: its slot, the number of the types, and the types. The slot of a type, of a method and of a
block `methods f(T)` stands for its name in a text of the run. So does the slot `field X` in a row without a type.
"""
function read_selections(slots::Dict{Int,String}, numbers::Vector{Int})
    selections = read_made_types!(slots, numbers)
    place = 1
    while place <= length(numbers)
        select, count = numbers[place], numbers[place+1]
        if select == 0
            # The row of a made type, which `read_made_types!` read.
        elseif slots[select] == Compiler.VALUE_FIELD_SLOT
            # The name that the run looked for stands behind the type: the count of its bytes, and the bytes.
            name = count == 1 ? "" : String(reinterpret(UInt8, numbers[place+4:place+1+count])[1:numbers[place+3]])
            push!(selections, make_found_name(name, slots[numbers[place+2]]))
        elseif is_shown_slot(slots[select]) || (count == 0 && startswith(slots[select], Compiler.FIELD_SLOT_START))
            union!(selections, list_shown_names(slots[select]))
        else
            push!(selections, make_selected_name(slots[select], read_type_slots(slots, numbers[place+2:place+1+count])))
        end
        place += 2 + count
    end
    return selections
end

# The kinds of a made type, as `KEY_BRACES` and the others in `runtime/MadeType.h`.
@enum MadeKind made_braces = 1 made_union made_tuple made_named_tuple made_open_tuple

"""
Give each type that a test made its slot in `slots`, from the rows with the slot 0. The slots of these types are in the record of the test, because a change of a struct changes each
type with its name. The names that a text of the run has of them are there too.
"""
function read_made_types!(slots::Dict{Int,String}, numbers::Vector{Int})
    found = Set{String}()
    names = CompilerInJulia.make_names()
    place = 1
    while place <= length(numbers)
        select, count = numbers[place], numbers[place+1]
        if select == 0
            slot = string(Compiler.TYPE_SLOT_START, names.texts[read_made_type(names, slots, numbers[place+3:place+1+count])])
            slots[numbers[place+2]] = slot
            push!(found, slot)
            union!(found, list_shown_names(slot))
        end
        place += 2 + count
    end
    return found
end

"The type that a test made, from the words of its row: the kind, the name before the braces or the names of the parts, and the parts."
function read_made_type(names, slots::Dict{Int,String}, words::Vector{Int})
    kind = MadeKind(words[1])
    if kind == made_union
        return CompilerInJulia.make_union_type(names, read_made_parts(names, slots, words[2:end], false))
    elseif kind == made_open_tuple
        parts = read_made_parts(names, slots, words[2:end], false)
        parts[end] = CompilerInJulia.make_repeated_part(names, parts[end])
        return CompilerInJulia.make_tuple_type(names, parts)
    elseif kind == made_braces
        return CompilerInJulia.make_braces_type(names, read_family(names, slots, words[2]), read_made_parts(names, slots, words[3:end], true))
    elseif kind == made_tuple
        return CompilerInJulia.make_tuple_type(names, read_made_parts(names, slots, words[2:end], true))
    end
    is_limited, size = words[2] == 1, words[3]
    start = 4 + cld(size, 8)
    part_names = String(reinterpret(UInt8, words[4:start-1])[1:size])
    type = CompilerInJulia.make_tuple_type(names, read_made_parts(names, slots, words[start:end], true))
    return CompilerInJulia.make_named_tuple_type(names, CompilerInJulia.split_type_list(names, part_names * "}", 1), is_limited ? CompilerInJulia.make_limit(names, type) : type)
end

"""
The number in `names` of each part in some words: a type, or a value such as `3` or `:name`. With `has_marks`, a mark stands before each part: 1 when the part is the limit with this type.
"""
function read_made_parts(names, slots::Dict{Int,String}, words::Vector{Int}, has_marks::Bool)
    parts = Int[]
    place = 1
    while place <= length(words)
        is_open = has_marks && words[place] == 1
        first = place + has_marks
        place = first + count_type_words(words[first])
        text = chopprefix(only(read_type_slots(slots, words[first:place-1])), Compiler.TYPE_SLOT_START)
        is_value = words[first] >= Compiler.PART_VALUE_SYMBOL_START
        part = CompilerInJulia.get_number!(names, String(is_value ? chop(text; head = length("Val{"), tail = 1) : text))
        push!(parts, is_open ? CompilerInJulia.make_limit(names, part) : part)
    end
    return parts
end

"The name before the braces of a made type, which has a number of its own for an array."
function read_family(names, slots::Dict{Int,String}, number::Int)
    number == CompilerInJulia.FAMILY_VECTOR && return CompilerInJulia.NAME_VECTOR
    number == CompilerInJulia.FAMILY_ABSTRACT_ARRAY && return CompilerInJulia.NAME_ABSTRACT_ARRAY
    return CompilerInJulia.get_number!(names, String(chopprefix(slots[number], Compiler.TYPE_SLOT_START)))
end

"The count of the words of a type in a row. The bytes of a symbol are behind its first word."
count_type_words(word::Int) = Compiler.is_symbol_word(word) ? 1 + cld(Compiler.get_val_word(word), 8) : 1

"""
The slots of the types of the values in a row. A value that is a type has its own number there with a mark, and its type is `Type{Label}`. A `Val` has its 8 bytes, with the count of
the bytes of a symbol in the place of its address, and the bytes behind it.
"""
function read_type_slots(slots::Dict{Int,String}, words::Vector{Int})
    types = String[]
    place = 1
    while place <= length(words)
        word = words[place]
        if word & Compiler.TYPE_VALUE_MARK == 0
            push!(types, slots[word])
        elseif word < Compiler.PART_VALUE_SYMBOL_START
            push!(types, string(Compiler.TYPE_SLOT_START, "Type{", chopprefix(slots[word&typemax(UInt32)], Compiler.TYPE_SLOT_START), "}"))
        elseif Compiler.is_symbol_word(word)
            count = Compiler.get_val_word(word)
            size = cld(count, 8)
            name = String(reinterpret(UInt8, words[place+1:place+size])[1:count])
            names = CompilerInJulia.make_names()
            push!(types, string(Compiler.TYPE_SLOT_START, "Val{", CompilerInJulia.make_symbol_part(names, CompilerInJulia.get_number!(names, name)), "}"))
            place += size
        else
            push!(types, string(Compiler.TYPE_SLOT_START, "Val{", Compiler.print_val_word(word), "}"))
        end
        place += 1
    end
    return types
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
