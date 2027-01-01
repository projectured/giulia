# Says why a test does not pass. It runs the test again in the program that fails and in the last program where it passed, and finds the first
# call that gives something else. `runtime/TracedRun.c` describes the two runs, the request and the answer.

"The code of a function for a traced run, as a source of `use_sources!`."
struct TracedSlot
    slot::String
end

make_compile_work(store::Store, checked::CheckedProgram, key::String, source::TracedSlot) =
    make_compile_work(store, checked, key, source.slot, Compiler.ASK_TRACED_CODE)
add_offset!(use::CodeUse, source::TracedSlot, offset::Int) = use.offsets[source.slot] = offset

"One of the two programs, with the functions that ran in the test. `keys` gets the keys of the code for a traced run."
struct TracedProgram
    checked::CheckedProgram
    slots::Vector{String}
    keys::Dict{String,String}
end

make_traced_program(checked::CheckedProgram, used_slots) = TracedProgram(checked, sort!(collect(String, used_slots)), Dict())

add_traced_keys!(program::TracedProgram, slots) = @lock COMPILER_LOCK begin
    questions = use_questions!(program.checked)
    foreach(slot -> get!(() -> compute_function_key(questions, slot, Compiler.ASK_TRACED_CODE), program.keys, slot), slots)
end

"The slots that the code of a function names, or none for another slot."
get_function_called_slots(checks, slot::String) = (check = get(checks, slot, nothing); check isa FunctionCheck ? check.called_slots : String[])

"The slots `called f(T)` of the values that were called in a run."
list_called_values(program::TracedProgram) = filter(slot -> startswith(slot, Compiler.CALLED_SLOT_START), program.slots)

"Whether the function in a slot can call a value whose code only the run finds. The local facts of the function say so."
can_call_value(checked::CheckedProgram, slot::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    name = Compiler.get_number!(program.names, slot)
    Compiler.has_made_code(program.names, name) && return false
    Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_LOCAL_FACTS, name))
    facts = Compiler.read_local_facts(program, Compiler.ask(program, Compiler.ASK_LOCAL_FACTS, name))
    return !facts.is_known || Compiler.get_number!(program.names, Compiler.OPEN_CALL_SLOT) in facts.slots
end

"""
The functions that ran and whose calls the report can need: those that a changed function calls, also through others, those that call it
in the same way, the test, and the functions that the test calls. A call that finds its function in the run reaches it through the slots of a
selection. The call of a value names no slot, so a function with such a call can call each value whose code ran.
"""
function find_traced_slots(program::TracedProgram, changed_slots::Vector{String}, test::String)
    (; checks) = program.checked
    values = list_called_values(program)
    get_called_slots(slot) = !isempty(values) && can_call_value(program.checked, slot) ? [get_function_called_slots(checks, slot); values] : get_function_called_slots(checks, slot)
    # The slots that `next` gives for some slots, and for these, and so on, with the slots themselves.
    function follow(next::Function, slots::Vector{String})
        found, waiting = Set(slots), copy(slots)
        while !isempty(waiting)
            new_slots = filter(!in(found), next(pop!(waiting)))
            union!(found, new_slots)
            append!(waiting, new_slots)
        end
        return found
    end
    callers = Dict{String,Vector{String}}()
    foreach(slot -> foreach(called_slot -> push!(get!(() -> String[], callers, called_slot), slot), get_called_slots(slot)), program.slots)
    found = union!(follow(slot -> get(callers, slot, String[]), changed_slots), follow(get_called_slots, changed_slots),
                   follow(slot -> is_selection_slot(slot) ? get_called_slots(slot) : String[], get_called_slots(test)))
    return filter(slot -> slot == test || slot in found, program.slots)
end

# The report looks for a program where the test passed for so many seconds. It runs the test where no result is kept.
const SEARCH_TIME = 2.0

# A traced run is slower than a normal one.
const SLOWNESS = 20

"""
Say why a test of a branch does not pass.
"""
function answer_explanation!(server::Server, branch::String, reference::String)
    (; number, checked) = get_branch_state!(server, branch)
    slots = [get_thing_slot(checked.program, thing) for thing in find_things(checked, contains(reference, '(') ? reference : "$reference()")]
    filter!(slot -> is_test(checked.program, slot), slots)
    length(slots) == 1 || throw(RequestException("the branch $branch has $(isempty(slots) ? "no" : "more than one") test $reference"))
    test = only(slots)
    obstacle = get(find_obstacles(checked), test, nothing)
    obstacle === nothing || throw(RequestException(show_names(checked, "$test can not run, because $obstacle has an error")))
    result = find_test_result(server, checked, test)
    result.outcome == passed && return make_answer(true, show_names(checked, (; test, outcome = string(passed))))
    new_program = make_traced_program(checked, result.used_slots)
    found = find_passed_program(server, number, checked, test)
    if found === nothing
        report = compare_runs(server, test, result, new_program)
        return make_answer(true, add_output(show_names(checked, (; test, describe_outcome(checked, result)..., passed_in = nothing, describe_run(report)...)), report))
    end
    passed_number, passed_checked, passed_result = found
    report = compare_runs(server, test, result, new_program, make_traced_program(passed_checked, passed_result.used_slots))
    new_names = list_new_names(passed_checked, checked, passed_result)
    answer = (; test, describe_outcome(checked, result)..., passed_in = passed_number, describe_difference(report, new_program, new_names)..., describe_run(report)...)
    return make_answer(true, add_output(show_names(checked, answer, passed_checked.program), report))
end

function describe_outcome(checked::CheckedProgram, result::TestResult)
    calls, tasks = describe_waiting_calls(checked, result.calls), describe_waiting_tasks(checked, result.tasks)
    result.outcome == stopped && return (; outcome = string(stopped), describe_stop(checked, result.fault)..., calls..., tasks...)
    result.outcome == crashed && return (; outcome = string(crashed), result.signal)
    return (; outcome = string(result.outcome), calls...)
end

"The kept result of a test, or that of a new run."
function find_test_result(server::Server, checked::CheckedProgram, test::String)
    result = @lock server.store.lock find_result(server, checked, test)
    result === nothing || return result
    results, _ = run_checked_tests(server, checked, [test])
    @lock server.store.lock add_results!(server, checked, results)
    return only(results)
end

"""
The last program before `number` where a test passes: its number, the program and the result. It can be `nothing`.
"""
function find_passed_program(server::Server, number::Int, checked::CheckedProgram, test::String)
    (; store) = server
    end_time = time() + SEARCH_TIME
    # No program before the first one that got the test has it.
    numbers = @lock store.lock begin
        first_number = only(only(run_query!(store.database, "SELECT MIN(program) FROM changes WHERE thing = ?", get_thing(checked.program.definitions[test]))))
        filter(ancestor -> first_number <= ancestor < number, collect(keys(find_ancestors(store, number))))
    end
    known_number = number
    for passed_number in sort!(numbers; rev = true)
        time() < end_time || return nothing
        checked = make_checked_program((@lock store.lock get_program(store, passed_number, known_number, checked.program)), checked)
        known_number = passed_number
        haskey(checked.keys, test) && is_test(checked.program, test) && !haskey(find_obstacles(checked), test) || continue
        result = find_test_result(server, checked, test)
        result.outcome == passed && return passed_number, checked, result
    end
    return nothing
end

# ------------------------------------------------------------------------------------------------------------------------ the two runs

# The kinds of types in `runtime/TracedRun.h`.
const TYPE_KINDS = Dict("nothing" => 1, "Nothing" => 1, "Int" => 2, "UInt8" => 3, "Int32" => 4, "UInt32" => 5, "UInt64" => 6, "Int8" => 7, "Int16" => 8,
                        "UInt16" => 9, "Float64" => 10, "Float32" => 11, "Char" => 12, "Symbol" => 13, "Bool" => 14, "String" => 15,
                        "DataType" => 21, "UnionAll" => 21, "Union" => 21, "Core.TypeofBottom" => 21, "Val" => 27)
const KIND_ADDRESS = 16
const KIND_ARRAY, KIND_STRUCT, KIND_MUTABLE_STRUCT, KIND_OPEN, KIND_FUNCTION, KIND_TUPLE, KIND_OPEN_TUPLE, KIND_NAMED_TUPLE, KIND_OPEN_NAMED_TUPLE =
    17, 18, 19, 20, 22, 23, 24, 25, 26

"""
The definitions of the types that the compiler defines, such as `ErrorException`. No program holds them. A field that no program sees has no name,
and the run process does not show it.
"""
function make_defined_types()
    names = CompilerInJulia.make_names()
    definitions = Dict{String,Definition}()
    for number in CompilerInJulia.FIRST_DEFINED_TYPE:CompilerInJulia.LAST_DEFINED_TYPE
        name = names.texts[number]
        tree = CompilerInJulia.make_defined_type_tree(names, number)
        if tree.kind == CompilerInJulia.NODE_ABSTRACT_TYPE
            definitions[name] = AbstractTypeDefinition(name, names.texts[CompilerInJulia.get_supertype(tree)], 0, "")
        else
            fields = CompilerInJulia.get_fields(tree)
            shown_count = CompilerInJulia.count_shown_fields(number, length(fields))
            typed_names = [TypedName(index <= shown_count ? names.texts[field.name] : "", names.texts[only(field.children).name], 0) for (index, field) in enumerate(fields)]
            definitions[name] = StructDefinition(name, names.texts[CompilerInJulia.get_supertype(tree)],
                                                 tree.kind == CompilerInJulia.NODE_MUTABLE_STRUCT, typed_names, 0, "")
        end
    end
    return definitions
end

const DEFINED_TYPES = make_defined_types()

"The definition of a type of a program or of the compiler, or `nothing` for each other type. A type with braces has the definition of its name."
find_type_definition(program::Program, type::String) = get(() -> get(DEFINED_TYPES, type, nothing), program.definitions, first(split(type, '{'; limit = 2)))

"Whether a type is that of a closure or of a function with a name."
is_function_type(type::String) = startswith(type, Compiler.CLOSURE_TYPE_START) || startswith(type, Compiler.NAMED_FUNCTION_TYPE_START)

"Whether a type is that of the box of a variable that closures share, such as `Shared {Int}` and `Shared late {Int}`."
is_shared_type(type::String) = startswith(type, Compiler.SHARED_TYPE_START)

"Whether a type is that of tuples whose count of parts only the run knows, such as `Tuple` and `Tuple{Vararg{Int}}`."
is_open_tuple_type(type::String) = type == "Tuple" || startswith(type, Compiler.TUPLE_TYPE_START) && Compiler.ends_with_repeated_part(type)

"The fields of a struct, the variables that a closure uses, the parts of a tuple, or the value in a box, which has no name, with their types. Each other type has none."
function list_type_fields(checked::CheckedProgram, type::String)
    is_open_type(checked, type) && return TypedName[]
    definition = find_type_definition(checked.program, type)
    has_parts = definition isa StructDefinition && '{' in type
    definition isa StructDefinition && !has_parts && return definition.fields
    if is_shared_type(type)
        value = TypedName("", String(chopsuffix(last(split(type, '{'; limit = 2)), "}")), 0)
        return startswith(type, Compiler.LATE_TYPE_START) ? [value, TypedName("", "Bool", 0)] : [value]
    end
    is_open_tuple_type(type) && return TypedName[]
    (startswith(type, Compiler.TUPLE_TYPE_START) || startswith(type, Compiler.NAMED_TUPLE_TYPE_START)) && return list_tuple_parts(checked, type)
    has_parts || startswith(type, Compiler.CLOSURE_TYPE_START) || return TypedName[]
    return @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        number = Compiler.get_number!(program.names, type)
        Compiler.find_answer!(program, Compiler.get_question!(program, has_parts ? Compiler.ASK_LAYOUT : Compiler.ASK_CLOSURE, number))
        layout = has_parts ? Compiler.ask_layout(program, number) : Compiler.ask_function_layout(program, number)
        [TypedName(program.names.texts[name], program.names.texts[field_type], 0) for (name, field_type) in zip(layout.field_names, layout.field_types)]
    end
end

"The numbers of the fields of a type in the order of the memory. Only a struct with a type parameter can have another order than that of the text."
function list_memory_order(checked::CheckedProgram, type::String, count::Int)
    count > 0 && find_type_definition(checked.program, type) isa StructDefinition && '{' in type || return 1:count
    return @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        Compiler.list_memory_order(Compiler.ask_layout(program, Compiler.get_number!(program.names, type)))
    end
end

"The parts of a tuple type. The name of each one is its place in a tuple without names."
list_tuple_parts(checked::CheckedProgram, type::String) = @lock COMPILER_LOCK begin
    (; names) = use_questions!(checked).program
    number = Compiler.get_number!(names, type)
    [TypedName(names.texts[name], names.texts[part], 0) for (name, part) in zip(Compiler.list_layout_names(names, number), Compiler.get_part_types(names, number))]
end

"Whether only the run knows the type of a value of a type, such as `Any`, an abstract type, a union, and a struct type without its type parameters."
is_open_type(checked::CheckedProgram, type::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    Compiler.is_open_type(program, Compiler.get_number!(program.names, type))
end

"The kind of a type in `runtime/TracedRun.h`. Each value of `NamedTuple` and of `Tuple` is a tuple."
function get_type_kind(checked::CheckedProgram, type::String)
    is_function_type(type) && return KIND_FUNCTION
    is_shared_type(type) && return KIND_MUTABLE_STRUCT
    type == "NamedTuple" && return KIND_OPEN_NAMED_TUPLE
    is_open_tuple_type(type) && return KIND_OPEN_TUPLE
    # A place of the type `Type` holds a box too, whose value is the address of the description.
    is_open_type(checked, type) && return KIND_OPEN
    definition = find_type_definition(checked.program, type)
    definition isa StructDefinition && return definition.is_mutable ? KIND_MUTABLE_STRUCT : KIND_STRUCT
    startswith(type, "Ptr{") && return KIND_ADDRESS
    startswith(type, Compiler.TUPLE_TYPE_START) && return KIND_TUPLE
    startswith(type, Compiler.NAMED_TUPLE_TYPE_START) && return KIND_NAMED_TUPLE
    return get(TYPE_KINDS, type, KIND_ARRAY)
end

is_select_slot(slot::String) = startswith(slot, Compiler.SELECT_SLOT_START)

"Whether a slot is data that code reads: the description of a type, a block such as `methods f(T)` or `forms Box`, the name of a field, the calls of a type and the questions about them, or the names of calls."
is_data_slot(slot::String) = is_type_slot(slot) || is_block_slot(slot) ||
                              startswith(slot, Compiler.FIELD_SLOT_START) || startswith(slot, Compiler.FORMS_SLOT_START) || startswith(slot, Compiler.ENDED_SLOT_START) ||
                              is_type_list_slot(slot) || startswith(slot, Compiler.CALLS_SLOT_START) || startswith(slot, Compiler.ASKS_SLOT_START) || startswith(slot, Compiler.SIGNATURE_SLOT_START) || slot == Compiler.CALL_NAMES_SLOT

"Whether a slot is a block with methods, which only the run process reads: `methods f(T)`, `has f(T)` or `properties f(T)`."
is_block_slot(slot::String) = any(start -> startswith(slot, start), (Compiler.METHODS_SLOT_START, Compiler.HAS_SLOT_START, Compiler.PROPERTIES_SLOT_START))

"The slots of the data that the code of a slot `select f(T)` reads, such as its block `methods f(T)`. The caller holds the lock of the compiler."
list_selection_data(program::Compiler.Program, slot::String) =
    String[program.names.texts[data] for data in Compiler.list_selection_data(program, Compiler.get_number!(program.names, slot))]

"The result type of a call with values of open types, which the compiler gives for its slot `select f(T)`, and the number of its places. A call that never comes back gives nothing."
find_select_signature(checked::CheckedProgram, slot::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    slot_number = Compiler.get_number!(program.names, slot)
    number = Compiler.get_question!(program, Compiler.ASK_RESULT_TYPE, slot_number)
    Compiler.find_answer!(program, number)
    result = program.answers.texts[program.questions[number].answer]
    result == Compiler.NEVER_RESULT ? "nothing" : result, length(Compiler.get_slot_types(program.names, slot_number))
end

"The arguments of the code of a function, with the types of the values that they hold. The first argument of the code of a closure is the closure, which has no name."
find_code_arguments(checked::CheckedProgram, slot::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    get_text(number) = program.names.texts[number]
    arguments = Compiler.list_code_arguments(program, Compiler.get_number!(program.names, slot))
    get_name(index) = index == 1 && is_closure_slot(slot) ? "" : get_text(arguments[index].name)
    [TypedName(get_name(index), get_text(first(arguments[index].children).name), 0) for index in eachindex(arguments)]
end

"A call in an answer of the run process. `node` is the number of the expression that the function computes, or 0."
struct TracedCall
    slot::String
    node::Int
    arguments::String
    result::String
end

struct CallList
    total_count::Int
    calls::Vector{TracedCall}
end

"The answer of the run process. `state` is 1 when a call differs, 2 when the runs differ and no changed function did it, and 3 when the process of the test ended before the report."
struct RunReport
    state::Int
    fault::RunFault
    place::String
    old_value::String
    new_value::String
    difference_calls::CallList
    fault_calls::CallList
    last_calls::CallList
    output::String                           # what the test printed in the new program
    error_output::String                     # its text for `stderr`
    new_program::TracedProgram
end

"Add what the test wrote to an answer with the names that the agent sees. The output is a text of the program, so no name in it gets another form."
function add_output(answer, report::RunReport)
    isempty(report.output) || (answer = (; answer..., report.output))
    return isempty(report.error_output) ? answer : (; answer..., report.error_output)
end

"Whether a slot has the same normal code in each program."
has_same_code(programs, slot::String) = allequal(program -> get(program.checked.keys, slot, nothing), programs)

"""
The slots `type X` of the abstract types that are above one of some types in one program and not in another one. The description of a type names the types
above it, so a type with the same description has the same ones. The compiler holds one program at a time, so each program gives all its lists before the next
one does.
"""
function find_moved_supertypes(programs, types)
    changed_types = filter(type -> !has_same_code(programs, type), types)
    isempty(changed_types) && return Set{String}()
    lists = [list_supertype_slots(program, changed_types) for program in programs]
    return union(Set{String}(), (setdiff(union(slots...), intersect(slots...)) for slots in zip(lists...))...)
end

"The slots `type X` of the abstract types above each of some types."
list_supertype_slots(program::TracedProgram, slots) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(program.checked)
    get_type(slot) = Compiler.get_slot_type(program.names, Compiler.get_number!(program.names, slot))
    get_slot(type) = Compiler.get_text(program.names, Compiler.get_type_slot(program.names, type))
    [String[get_slot(supertype) for supertype in Compiler.find_supertypes(program, get_type(slot))] for slot in slots]
end

"""
The slots `type X` of `find_moved_supertypes`, the slots `methods f(T)`, `has f(T)` and `properties f(T)` whose block is another one in one of the programs or names such a type,
and the slots `field X` whose use finds another field there in one of the types that all runs can have. `data_slots` has the data that the code of each program
can read.
"""
function find_changed_data(programs, data_slots)
    slots = union(data_slots...)
    types = filter(is_type_slot, intersect(data_slots...))
    moved = find_moved_supertypes(programs, types)
    blocks = filter(slot -> is_block_slot(slot) || is_type_list_slot(slot), slots)
    changed = union(moved, setdiff(blocks, filter_same_work(programs, blocks, Compiler.ASK_CODE, moved)))
    # Code that asks for the types below a type of the run names only this list, which leads to each other one.
    any(startswith(Compiler.BELOW_SLOT_START), changed) && union!(changed, [Compiler.BELOW_SLOT_START * "Any"])
    fields = filter(startswith(Compiler.FIELD_SLOT_START), slots)
    isempty(fields) && return changed
    # A write into the field also reads the description of a type.
    all(type -> has_same_code(programs, type), types) || return union!(changed, fields)
    # The compiler holds one program at a time, so each program gives all its keys before the next one does.
    names = Dict(field => [make_selected_name(field, [type]) for type in types] for field in fields)
    keys = [compute_selection_keys(program.checked, Iterators.flatten(values(names))) for program in programs]
    return union!(changed, filter(field -> any(name -> !allequal(program_keys[name] for program_keys in keys), names[field]), fields))
end

"""
The slots that do the same work in each program: the code of a kind is the same, and it reads nothing of `changed_data`. A slot `select f(T)` reads the data
of `list_selection_data`, and code that reads the supertypes of a value names the abstract type that it looks for. The normal code of a function also names the data of
the functions whose copies it holds. Without changed data no code is read, and else only that of the last program, because the others have the same.
"""
function filter_same_work(programs, slots, kind::Int, changed_data)
    get_key(program, slot) = get(kind == Compiler.ASK_CODE ? program.checked.keys : program.keys, slot, nothing)
    same_slots = filter(slot -> allequal(program -> get_key(program, slot), programs), slots)
    isempty(changed_data) && return same_slots
    return @lock COMPILER_LOCK begin
        questions = use_questions!(last(programs).checked)
        list_read_data(slot) = is_select_slot(slot) ? list_selection_data(questions.program, slot) : last(get_llvm_text(questions, slot, kind))
        filter(slot -> isdisjoint(list_read_data(slot), changed_data), same_slots)
    end
end

"""
Run a test in the program where it fails, and side by side in the one where it passed, when there is one.
"""
function compare_runs(server::Server, test::String, result::TestResult, new_program::TracedProgram, old_programs::TracedProgram...)
    (; store) = server
    programs = (old_programs..., new_program)
    common_slots = intersect((program.slots for program in programs)...)
    # A function that did not change can hold a copy of one that did. Then its normal code is another one or reads other data, but not its traced
    # code. A call that selects its method changes with its block of methods, a function that asks `hasmethod` in the run changes with its block
    # `has f(T)`, and a function that finds a field by its name changes with the field. Each of them changes too when a type has another supertype
    # that its code or its block names. Then it needs its traced code in both tables.
    # The descriptions, the names of fields and the blocks `methods f(T)` and `has f(T)` that the code of the functions that ran can read. They mark no slot,
    # and they have only normal code.
    data_slots = [sort!(collect(String, filter(is_data_slot, find_reached_slots(program.checked.checks, program.slots)))) for program in programs]
    changed_data = find_changed_data(programs, data_slots)
    normal_slots = filter_same_work(programs, common_slots, Compiler.ASK_CODE, changed_data)
    other_slots = setdiff(common_slots, normal_slots)
    foreach(program -> add_traced_keys!(program, other_slots), programs)
    changed_slots = setdiff(other_slots, filter_same_work(programs, other_slots, Compiler.ASK_TRACED_CODE, changed_data))
    # A run that gives no result can end in each function. A call that selects needs its traced code only when both programs have it and its normal code
    # is another one.
    traced_slots = [filter(slot -> !is_select_slot(slot) || slot in other_slots,
                           result.outcome == failed ? find_traced_slots(program, changed_slots, test) : program.slots) for program in programs]
    # Each other function that only one program ran keeps its normal code there. Such a function can run without a call of a changed one: a changed value in the
    # memory can lead to it.
    own_slots = [setdiff(program.slots, common_slots, slots) for (program, slots) in zip(programs, traced_slots)]
    foreach(add_traced_keys!, programs, traced_slots)
    select_signatures = [Dict(slot => find_select_signature(program.checked, slot) for slot in slots if is_select_slot(slot))
                         for (program, slots) in zip(programs, traced_slots)]
    run_names = map(programs, data_slots) do program, slots
        slot_numbers = @lock store.lock SlotNumbers(slot => get_slot_number!(store, slot) for slot in [slots; program.slots])
        find_run_names(program.checked, slot_numbers)
    end
    uses = CodeUse[]
    try
        for (index, program) in enumerate(programs)
            push!(uses, use_code!(store, program.checked, [normal_slots; own_slots[index]; data_slots[index]], [TEST_SIGNATURE]))
            push!(uses, use_sources!(store, program.checked, Pair{String,Any}[program.keys[slot] => TracedSlot(slot) for slot in traced_slots[index]]))
        end
        request, names = @lock store.lock begin
            inputs = IOBuffer()
            # Equal names join the types and the fields of the two programs. So the names are those of the new one, where it has them.
            shown_names = merge((program.checked.program.names for program in programs)...)
            for (index, program) in enumerate(programs)
                write_program!(inputs, store, program, shown_names, traced_slots[index], uses[2index-1].offsets, uses[2index].offsets, changed_slots,
                               data_slots[index], run_names[index], select_signatures[index])
            end
            test_number = get_slot_number!(store, test)
            header = IOBuffer()
            get_time(seconds) = round(Int, seconds * 1_000_000)
            slow_time, new_time = SLOWNESS * server.time_limit, result.outcome == time_over ? server.time_limit : SLOWNESS * server.time_limit
            write(header, maximum(values(store.slot_numbers)), length(programs), first(uses[1].callers), test_number, get_time(slow_time), get_time(new_time),
                  Int(result.outcome != failed), Int(can_print(new_program.checked, test)),
                  Int(declares_outside_effect(first(programs).checked, test)), Int(declares_outside_effect(new_program.checked, test)))
            write(header, take!(inputs))
            take!(header), Dict(number => slot for (slot, number) in store.slot_numbers)
        end
        answer = IOBuffer(run_process(`$(server.runtime_path) compare-test-runs $(store.code_path) $(get_agent_folder())`, request))
        state, kind, first_number, _ = (read(answer, Int) for _ in 1:4)
        fault = read_run_fault(names, kind, first_number, read_text(answer))
        texts = [read_text(answer) for _ in 1:3]
        calls = [read_calls(answer, names) for _ in 1:3]
        return RunReport(state, fault, texts..., calls..., read_output(answer), read_output(answer), new_program)
    finally
        foreach(use -> release_code!(store, use), uses)
    end
end

function write_text(io::IO, text::String)
    write(io, ncodeunits(text))
    write(io, text)
end

"""
Write one of the programs for the run process. A value of an open type can have each type whose number the code that ran writes, so the types
are those of the slots `type X` that the program reaches, the types of the functions with traced code, and each type that a value of them holds.
A call of `select f(T)` gets each argument as a pointer, and its arguments have no names.
"""
function write_program!(io::IO, store::Store, traced::TracedProgram, type_names::Dict{String,String}, traced_slots::Vector{String},
                        normal_offsets::Dict{String,Int}, traced_offsets::Dict{String,Int}, changed_slots::Vector{String}, data_slots::Vector{String},
                        run_names::Vector{Pair{Int,String}}, select_signatures::Dict{String,Tuple{String,Int}})
    (; program, checks) = traced.checked
    types = String[]
    get_number!(slot) = get_slot_number!(store, slot)
    get_type_number!(type) = get_number!(Compiler.TYPE_SLOT_START * type)
    function write_fields(fields)
        write(io, length(fields))
        foreach(field -> (write_text(io, get(type_names, field.name, field.name)); write(io, get_type_number!(field.type))), fields)
    end
    type_slots = filter(is_type_slot, data_slots)
    write(io, length(traced.slots) + length(data_slots))
    foreach(slot -> write(io, get_number!(slot), get(normal_offsets, slot, -1), get(traced_offsets, slot, -1), Int(slot in changed_slots)), traced.slots)
    foreach(slot -> write(io, get_number!(slot), normal_offsets[slot], -1, 0), data_slots)

    slots = filter(slot -> !is_made_slot(slot) || has_made_tree(slot), traced_slots)
    code_arguments = Dict(slot => find_code_arguments(traced.checked, slot) for slot in slots)
    get_arguments(slot) = is_select_slot(slot) ? [TypedName("argument $index", "Any", 0) for index in 1:last(select_signatures[slot])] : code_arguments[slot]
    get_result_type(slot) = is_select_slot(slot) ? first(select_signatures[slot]) :
                            has_made_tree(slot) ? first(find_select_signature(traced.checked, slot)) : checks[slot].result_type
    signature_slots = [slots; sort!(collect(keys(select_signatures)))]
    foreach(slot -> add_type!(types, traced.checked, String(chopprefix(slot, Compiler.TYPE_SLOT_START))), type_slots)
    foreach(slot -> (add_type!(types, traced.checked, get_result_type(slot)); foreach(argument -> add_type!(types, traced.checked, argument.type), get_arguments(slot))),
            signature_slots)
    write(io, length(types))
    for type in types
        kind = get_type_kind(traced.checked, type)
        write(io, get_type_number!(type))
        write_text(io, Compiler.show_function_types(replace(type, r"~\w+" => number -> get(type_names, number, number))))
        write(io, kind, kind == KIND_ARRAY ? get_type_number!(get_element_type(type)) : 0)
        fields = list_type_fields(traced.checked, type)
        write_fields(fields)
        foreach(number -> write(io, number), list_memory_order(traced.checked, type, length(fields)))
    end
    write(io, length(signature_slots))
    for slot in signature_slots
        write(io, get_number!(slot), get_type_number!(get_result_type(slot)))
        write_fields(get_arguments(slot))
    end
    write_slot_names(io, run_names)
end

get_element_type(type::String) = type[ncodeunits("Vector{")+1:end-1]

"Add a type, and each type that a value of it can hold."
function add_type!(types::Vector{String}, checked::CheckedProgram, type::String)
    type in types && return
    push!(types, type)
    startswith(type, "Vector{") && return add_type!(types, checked, get_element_type(type))
    foreach(field -> add_type!(types, checked, field.type), list_type_fields(checked, type))
    return nothing
end

read_text(io::IO) = String(read(io, read(io, Int)))

"Whether a test can print. Its fact about the effect outside of the program says so."
can_print(checked::CheckedProgram, test::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    name = Compiler.get_number!(program.names, test)
    Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_SUMMARY, name))
    Compiler.read_summary(Compiler.ask(program, Compiler.ASK_SUMMARY, name)).values[Compiler.FACT_NO_OUTSIDE_EFFECT] != Compiler.FACT_YES
end

"What a program printed, from its start and its end. Of a text of more than 10,000 bytes, the first 5,000 bytes and the last 4,950 bytes stay, as whole characters."
function read_output(io::IO)
    size, first_part, last_part = read(io, Int), read_text(io), read_text(io)
    size <= 10_000 && return first_part * last_part
    is_continued(text, place) = codeunit(text, place) & 0xc0 == 0x80
    last = something(findlast(place -> !is_continued(first_part, place + 1), 1:5_000), 0)
    first = something(findfirst(place -> !is_continued(last_part, place), 1:ncodeunits(last_part)), ncodeunits(last_part) + 1)
    shown = codeunits(first_part)[1:last], codeunits(last_part)[first:end]
    return String(shown[1]) * " ⋯ $(size - sum(length, shown)) bytes ⋯ " * String(shown[2])
end

function read_calls(io::IO, names::Dict{Int,String})
    total_count = read(io, Int)
    return CallList(total_count, [TracedCall(names[read(io, Int)], read(io, Int), read_text(io), read_text(io)) for _ in 1:read(io, Int)])
end

# -------------------------------------------------------------------------------------------------------------------------- the answer

"A call with the values of its arguments, as the program wrote it."
describe_call(program::TracedProgram, call::TracedCall) = @lock COMPILER_LOCK begin
    compiled = use_questions!(program.checked).program
    Compiler.show_call(compiled, Compiler.get_number!(compiled.names, call.slot), call.arguments)
end

"""
The text of the expression that a function computes in a call, on one line, with at most 100 characters. It is `nothing` when the
function ended before its first call and before its first operation that can end the run, and for a function without a definition
whose text has the expression, such as `==` of two arrays or the small code of a method with keywords.
"""
get_expression(program::TracedProgram, call::TracedCall) = show_expression(program.checked, call.slot, call.node)

"The same for the expression with a number in the code of a slot. It is `nothing` for code that the compiler makes."
function show_expression(checked::CheckedProgram, slot::String, node::Int)
    node <= 0 && return nothing
    text = @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        number = Compiler.get_number!(questions.program.names, slot)
        Compiler.find_code_thing(questions.bound, number) == 0 ? "" : Compiler.find_shown_expression(questions.bound, number, node)
    end
    isempty(text) && return nothing
    line = replace(text, r"\s+" => " ")
    return length(line) > 100 ? first(line, 99) * "…" : line
end

describe_calls(program::TracedProgram, calls) = [(; call = describe_call(program, call), expression = get_expression(program, call)) for call in calls]

"The calls that wait for the first call of a list, the innermost one first, and how many more there are. The last call is the one at `last`."
function describe_callers(program::TracedProgram, list::CallList, last::Int = length(list.calls))
    callers = describe_calls(program, list.calls[2:last])
    return list.total_count == last ? (; callers) : (; callers, more_callers = list.total_count - last)
end

"The place in the calls that were open at the end of a run of the call that differs, when all calls around it are the same too."
function find_common_call(report::RunReport)
    (; calls, total_count) = report.difference_calls
    place = report.fault_calls.total_count - total_count + 1
    place in eachindex(report.fault_calls.calls) && report.fault_calls.calls[place].slot == first(calls).slot || return nothing
    same_calls = zip(report.fault_calls.calls[place+1:end], calls[2:end])
    return all(((call, other),) -> (call.slot, call.node) == (other.slot, other.node), same_calls) ? place : nothing
end

"What changed in the names that a test wrote into a text, such as `Point is now Label`. The compiler holds one program at a time."
function list_new_names(old_checked::CheckedProgram, new_checked::CheckedProgram, result::TestResult)
    things = [String(chopprefix(row, Compiler.SHOWN_NAME_START)) for row in result.selections if startswith(row, Compiler.SHOWN_NAME_START)]
    find_names(checked) = @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        [Compiler.ask_shown_name(program, Compiler.get_number!(program.names, thing)) for thing in things]
    end
    return sort!(["$old_name is now $new_name" for (old_name, new_name) in zip(find_names(old_checked), find_names(new_checked)) if !(new_name in (old_name, ""))])
end

"`new_names` are those of `list_new_names`."
function describe_difference(report::RunReport, program::TracedProgram, new_names::Vector{String})
    if report.state == 1
        call = first(report.difference_calls.calls)
        return (; first_difference = (; call = describe_call(program, call), (isempty(report.place) ? (;) : (; report.place))...,
                                        before = report.old_value, now = describe_new_value(report), describe_callers(program, report.difference_calls)...))
    end
    c_slots = filter(slot -> is_c_slot(slot) && !depends_only_on_arguments(program.checked, slot), program.slots)
    reason = isempty(c_slots) ? "" : "; these functions of C can give something else each time: $(join(c_slots, ", "))"
    note = report.state == 0 ? "the test gave the same in both programs when it ran again" :
           report.state == 3 ? "the process of the test ended in the run for the explanation too, so the answer names no call" : "the two runs differ, and no changed function did it"
    named = isempty(new_names) ? "" : "; a name in a text of the run changed: $(join(new_names, ", "))"
    listed = Compiler.SHOW_CALLS_SLOT in program.slots ? "; a run for an explanation has an empty list of calls" : ""
    return (; first_difference = nothing, note = note * named * listed * reason)
end

"What the call that differs gave in the new program. It is empty when the run ended there at a broken condition."
describe_new_value(report::RunReport) = isempty(report.new_value) ? describe_run_fault(report.new_program.checked, report.fault) : report.new_value

"The reason of the end of a run at a call. A fault in a condition names this condition."
function describe_end_of_run(program::TracedProgram, fault::RunFault, call::TracedCall)
    reason = describe_run_fault(program.checked, fault)
    (Compiler.is_condition_fault(fault.kind) || fault.kind == Compiler.FAULT_MAINTAINS || call.node <= 0) && return reason
    return @lock COMPILER_LOCK begin
        questions = use_questions!(program.checked)
        (; bound) = questions
        thing = Compiler.find_code_thing(bound, Compiler.get_number!(questions.program.names, call.slot))
        thing == 0 && return reason
        definition = Compiler.show_definition(bound, thing)
        Compiler.describe_fault_at_node(Compiler.read_shown_tree(bound, definition), definition, call.slot, call.node, reason)
    end
end

"Where the run ended, when it gave no result, and the last calls of the test, when it ran alone."
function describe_run(report::RunReport)
    program = report.new_program
    parts = (;)
    if !is_no_fault(report.fault)
        call = first(report.fault_calls.calls)
        # The report has the callers of the call that differs already.
        common = report.state == 1 ? find_common_call(report) : nothing
        ended = (; describe_stop(program.checked, report.fault, describe_end_of_run(program, report.fault, call))..., call = describe_call(program, call), expression = get_expression(program, call),
                   describe_callers(program, report.fault_calls, something(common, length(report.fault_calls.calls)))...)
        parts = (; parts..., ended)
    end
    isempty(report.last_calls.calls) && return parts
    last_calls = [(; call = describe_call(program, call), result = isempty(call.result) ? nothing : call.result) for call in report.last_calls.calls]
    more_count = report.last_calls.total_count - length(last_calls)
    return more_count == 0 ? (; parts..., last_calls) : (; parts..., last_calls, more_calls = more_count)
end
