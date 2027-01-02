# Compiles programs of the whole language, and runs them in the run process. A program has functions that get a
# text and give a text, so the tests compare these texts with those of stock Julia.

using Giulia: compile_stored_block, with_target_machine

load_helpers("StockJulia")

load_helpers("StoreUse")

"A compiled program. The run process gets the code file and the numbers."
struct CompiledProgram
    questions::Compiler.Program
    code_path::String
    slot_numbers::Dict{String,Int}
    offsets::Dict{String,Int}
    caller_offset::Int
end

"""
What a call of a function gave. `text` is its result, or why the run ended, and `exception` the type of the exception that ended it. `waiting` has the
calls that waited then.
"""
struct CallResult
    outcome::Giulia.TestOutcome
    text::String
    exception::String
    used_slots::Set{String}
    waiting::Giulia.WaitingCalls
end

"A program of the compiler with the definitions of a text and without an answer. `has_definition` says of each slot of the text whether the program has its definition."
function make_unanswered_program(text::String; has_definition = Returns(true), settings...)
    program = Compiler.make_program()
    names = program.names
    foreach(((name, value),) -> Compiler.set_input!(program, Compiler.ASK_SETTING, Compiler.get_number!(names, replace(string(name), '_' => ' ')), string(value)), collect(settings))
    reading = Compiler.read_definitions(text, names)
    isempty(reading.error_lines) || error(join(("line $line: $message" for (line, message) in zip(reading.error_lines, reading.error_messages)), '\n'))
    for (index, definition) in enumerate(reading.definitions)
        has_definition(names.texts[definition.slot]) && Compiler.set_definition!(program, definition.slot, Compiler.get_read_definition_text(reading, index))
    end
    return program
end

"The questions of the compiler about a program, with the settings of the compiler."
function ask_about(text::String; settings...)
    program = make_unanswered_program(text; settings...)
    Compiler.update_program!(program)
    return program
end

"""
The questions of the compiler about a program that is as large as the compiler. The answers are those of `ask_about`. The search for all of them in one call needs 3 GB for the compiler,
where 0.1 GB are alive, so the function of the build finds them in parts and moves the program between two parts.
"""
ask_about_large(text::String) = Giulia.answer_program!(make_unanswered_program(text))

"Free the memory of a program of the compiler. The garbage collector does not see how large it is."
free_program!(program) = Giulia.CompilerMemory.free_memory!(Giulia.CompilerMemory.get_region(program))

"""
Move a program of the compiler into a region of its own, and return it there. The calls that find the answers about a large program leave much more memory than the program holds, and
the system gets this memory back. The caller has no other value of the program.
"""
function move_program!(program)
    region = Giulia.CompilerMemory.get_region(program)
    program = Giulia.CompilerMemory.move_value!(program, Giulia.CompilerMemory.Region())
    Giulia.CompilerMemory.free_memory!(region)
    return program
end

function get_answer(program, kind, slot)
    name = Compiler.get_number!(program.names, slot)
    Compiler.find_answer!(program, Compiler.get_question!(program, kind, name))
    return Compiler.ask(program, kind, name)
end

"The depth of the calls of some methods, or 0 for one whose depth the compiler does not know."
function read_call_depths(program, slots)
    found = Compiler.find_call_depths!(program, [Compiler.get_number!(program.names, slot) for slot in slots])
    return [found.depths[findfirst(==(Compiler.get_number!(program.names, slot)), found.graph.slots)] for slot in slots]
end

"The methods of a list whose depth of the calls rests on a declared one."
function list_promised_depths(program, slots)
    found = Compiler.find_call_depths!(program, [Compiler.get_number!(program.names, slot) for slot in slots])
    return filter(slot -> found.is_promised[findfirst(==(Compiler.get_number!(program.names, slot)), found.graph.slots)], slots)
end

"The most bytes that a call of each of some methods makes, or `nothing` for one whose bytes the compiler does not know."
function read_made_bytes(program, slots)
    found = Compiler.find_call_bytes!(program, [Compiler.get_number!(program.names, slot) for slot in slots])
    read_bytes(slot) = found.bytes[findfirst(==(Compiler.get_number!(program.names, slot)), found.graph.slots)]
    return [read_bytes(slot) == Compiler.UNKNOWN_BYTES ? nothing : Int(read_bytes(slot)) for slot in slots]
end

"The methods of a list whose bytes are above 0 and rest on a declared number."
function list_promised_bytes(program, slots)
    found = Compiler.find_call_bytes!(program, [Compiler.get_number!(program.names, slot) for slot in slots])
    return filter(slots) do slot
        place = findfirst(==(Compiler.get_number!(program.names, slot)), found.graph.slots)
        return found.is_promised[place] && found.bytes[place] > 0
    end
end

"The slots of the methods in all groups of a program, in the order of their texts."
function list_all_methods(program)
    read_lines(kind, name) = split(get_answer(program, kind, name), '\n'; keepempty = false)
    return sort!(reduce(vcat, (read_lines(Compiler.ASK_GROUP_METHODS, group) for group in read_lines(Compiler.ASK_METHOD_GROUPS, "module")); init = String[]))
end

"The slots of the definitions of a program."
get_slots(program) = [program.names.texts[question.name] for question in program.questions
                      if question.kind == Compiler.ASK_SOURCE && question.answer > 0 && program.answers.texts[question.answer] != ""]

"A message as the server shows it to a person."
function show_message(program, message)
    shown = Compiler.write_circle_lists(program, message)
    while !Compiler.has_each_answer!(program)
        shown = Compiler.write_circle_lists(program, message)
    end
    return Compiler.show_lists(shown)
end

"Each error of the checker: the slot, the line in the definition, and the message."
function find_errors(program)
    errors = Tuple{String,Int,String}[]
    for slot in get_slots(program)
        number = Compiler.get_number!(program.names, slot)
        get_answer(program, Compiler.ASK_TREE, slot)
        code_slot = program.names.texts[Compiler.find_code_slot(program, number)]
        text = get_answer(program, endswith(code_slot, ')') ? Compiler.ASK_FUNCTION : Compiler.ASK_LAYOUT, code_slot)
        text == "" && continue
        answer = endswith(code_slot, ')') ? Compiler.read_function_answer(program, text) : Compiler.ask_layout(program, number)
        for (line, message) in zip(Compiler.find_lines(program, number, answer.error_nodes), answer.error_messages)
            push!(errors, (slot, line, show_message(program, message)))
        end
    end
    return errors
end

const TEXT_SLOT = Compiler.TYPE_SLOT_START * "String"

# The blocks of code by their texts for LLVM, because many programs have the same functions. Each one has its size before it, and the table of its
# calls behind it.
const CODE_BLOCKS = Dict{String,Vector{UInt8}}()
make_stored_block(llvm_text) = get!(() -> with_target_machine(machine -> compile_stored_block(llvm_text, machine)), CODE_BLOCKS, llvm_text)

"The block of a text for LLVM alone."
make_block(llvm_text) = get_block_code(make_stored_block(llvm_text))

"Write the block of a text for LLVM at the end of a code file, and return its offset. `get_block` gives the block of the text."
function append_block!(file, llvm_text, get_block = make_stored_block)
    write(file, zeros(UInt8, mod(-8 - position(file), 64)))
    offset = position(file) + 8
    write(file, get_block(llvm_text))
    return offset
end

"""
A slot without code is a method with type parameters, which has only the codes for its types, or a function that calls such a code with an error. This error is not among those of
the definitions. Stop with the error of an exact code or with the names of the obstacles, or give the exact codes that the slot calls.
"""
function find_hidden_error(program, slot)
    number = Compiler.get_number!(program.names, slot)
    text = get_answer(program, Compiler.ASK_FUNCTION, slot)
    text == "" && return String[]
    answer = Compiler.read_function_answer(program, text)
    isempty(answer.error_messages) || error("$slot: ", join(answer.error_messages, '\n'))
    exact_slots = filter(name -> Compiler.is_exact_slot(program.names, Compiler.get_number!(program.names, name)), program.names.texts[answer.called_slots])
    # An obstacle needs a reason: an error of an exact code that the slot calls.
    obstacles = program.names.texts[answer.obstacles]
    foreach(obstacle -> endswith(obstacle, "*}") && find_hidden_error(program, obstacle), obstacles)
    isempty(obstacles) || any(name -> get_answer(program, Compiler.ASK_CODE, name) == "", exact_slots) ||
        error("$slot has no code, and $(join(obstacles, ", ")) is an obstacle without an error")
    return exact_slots
end

load_helpers("ArenaUse")

"The functions `run_1(String)`, `run_splits(String)` and so on, for the `starts` of `compile_program`."
const RUN_FUNCTIONS = r"^run_\w*\(String\)$"

"The bytes in the region of a program from which `compile_program` moves the program into a region of its own."
const LARGE_REGION = 2^28

compile_program(text::String; settings...) = compile_program(make_stored_block, text, Dict{String,Int}(); settings...)
compile_program(program::Compiler.Program; is_direct = false, starts = nothing) = compile_program(make_stored_block, program, Dict{String,Int}(); is_direct, starts)
function compile_program(get_block::Function, text::String, slot_numbers::Dict{String,Int}; is_direct = false, starts = nothing, settings...)
    haskey(ENV, "GIULIA_TEST_ARENAS") && (text = put_program_in_arenas(text; settings...))
    program = ask_about(text; settings...)
    # The check of a program with the library leaves 1.2 GB in its region, where 16 MB are alive, and the code of its functions then needs 2 GB more.
    Giulia.CompilerMemory.get_used_size(Giulia.CompilerMemory.get_region(program)) > LARGE_REGION && (program = move_program!(program))
    return compile_program(get_block, program, slot_numbers; is_direct, starts)
end

"""
Compile a program that `ask_about` gave, with the function that gives the block of a text for LLVM. The slots in `slot_numbers` keep their numbers there, and the other slots of the
program get the next ones. With `is_direct`, the calls with a value of an open type call the methods themselves, as in an executable. A test asks the run
process for the method.

A program has a block with the constructors of each type that is a value somewhere. With `starts`, only the functions whose slots match it start a run, and the program has these blocks only
when such a run can call a type that it does not know, as in a server and in an executable. The library needs this: it calls a value in `|>`, so without `starts` a program with the library has the
constructors of 90 types, which are a sixth of its functions.
"""
function compile_program(get_block::Function, program::Compiler.Program, slot_numbers::Dict{String,Int}; is_direct = false, starts = nothing)
    errors = find_errors(program)
    isempty(errors) || error(join(("$slot, line $line: $message" for (slot, line, message) in errors), '\n'))
    number_slot!(slot) = get!(() -> length(slot_numbers) + 1, slot_numbers, slot)
    offsets = Dict{String,Int}()
    named_slots = Dict{String,Vector{String}}()             # for each slot the names in its code
    waiting = Pair{String,String}[]                         # a slot, and a block with the constructors of a type that its code names
    code_path = tempname()
    caller_offset = 0
    open(code_path, "w") do file
        # Each argument is a text, so the run process needs the number of its type.
        functions = filter(endswith(')'), get_slots(program))
        slots = [functions; TEXT_SLOT]
        for slot in slots
            kind = is_direct && startswith(slot, "select ") ? Compiler.ASK_DIRECT_CODE : Compiler.ASK_CODE
            code_text = get_answer(program, kind, slot)
            if code_text == ""
                named_slots[slot] = find_hidden_error(program, slot)
                append!(slots, setdiff(named_slots[slot], slots))
            else
                code = Compiler.read_code(program, code_text)
                named_slots[slot] = unique(program.names.texts[code.slots])
                offsets[slot] = append_block!(file, Compiler.fill_slot_numbers(code.text, [number_slot!(program.names.texts[name]) for name in code.slots]), get_block)
                for name in setdiff(filter(Giulia.is_made_slot, named_slots[slot]), slots)
                    is_waiting = starts !== nothing && !isempty(Giulia.list_needed_marks(slot, name))
                    is_waiting ? push!(waiting, slot => name) : push!(slots, name)         # the loop also comes to them
                end
            end
            slot == last(slots) && !isempty(waiting) && append!(slots, find_needed_blocks(named_slots, waiting, filter(contains(starts), functions)))
        end
        caller_offset = append_block!(file, get_answer(program, Compiler.ASK_CALLER, "String\nString"), get_block)
    end
    return CompiledProgram(program, code_path, slot_numbers, offsets, caller_offset)
end

"The blocks with the constructors of a type that a run from the functions `starts` needs and that have no code yet, because the run reaches a name of the block and the marks for which the block waits."
function find_needed_blocks(named_slots, waiting, starts)
    reached = Set{String}(starts)
    next = collect(reached)
    while !isempty(next)
        caller = pop!(next)
        for slot in get(named_slots, caller, String[])
            (slot in reached || !haskey(named_slots, slot) && !isempty(Giulia.list_needed_marks(caller, slot))) && continue
            push!(reached, slot)
            push!(next, slot)
        end
    end
    return unique(slot for (caller, slot) in waiting if !haskey(named_slots, slot) && caller in reached && issubset(Giulia.list_needed_marks(caller, slot), reached))
end

"""
Call functions of a program that get a text and give a text. `calls` holds names of functions with their arguments. An exception that ends a call
must be one of those that the compiler finds for the function: this is the proof of the fact "throws nothing". `runtime_path` is the run process.
With `has_test_clock`, each call has the clock, the random numbers and the files of a test.
"""
function run_calls(program::CompiledProgram, calls; time_limit = 10.0, memory_limit = 2^30, runtime_path = get_runtime_path(), has_test_clock = false)
    request = IOBuffer()
    write_number(number) = write(request, Int64(number))
    write_text(text) = (write_number(ncodeunits(text)); write(request, text))
    foreach(write_number, (length(program.slot_numbers), length(program.offsets), length(calls), program.caller_offset,
                           round(Int, 1e6 * time_limit), memory_limit, program.slot_numbers[TEXT_SLOT], has_test_clock))
    for (slot, offset) in program.offsets
        write_number(get!(() -> length(program.slot_numbers) + 1, program.slot_numbers, slot))
        write_number(offset)
    end
    # The output goes to the person, so each type has the name of the source.
    get_type(slot) = Compiler.get_number!(program.questions.names, chopprefix(slot, Compiler.TYPE_SLOT_START))
    type_slots = filter(Giulia.is_type_slot, collect(keys(program.offsets)))
    names = [program.slot_numbers[slot] => Compiler.get_julia_type_name(program.questions, get_type(slot)) for slot in type_slots]
    append!(names, Giulia.find_field_names(program.questions, Dict{String,Int}(slot => program.slot_numbers[slot] for slot in keys(program.offsets))))
    append!(names, Giulia.find_call_names(program.questions, Dict{String,Int}(slot => program.slot_numbers[slot] for slot in keys(program.offsets))))
    write_number(length(names))
    foreach(((place, name),) -> (write_number(place); write_text(name)), names)
    for (name, argument) in calls
        write_number(program.slot_numbers["$name(String)"])
        write_text(argument)
    end
    answer = IOBuffer(read(pipeline(`$runtime_path run-functions $(program.code_path)`; stdin = IOBuffer(take!(request)))))
    slots = Dict(number => slot for (slot, number) in program.slot_numbers)
    # Only a run at level 2 checks a declaration, so the list that comes from one is not complete for a run at another level.
    is_complete = Compiler.get_safety_level(program.questions) == 2 ||
                  !any(slot -> occursin("declares(throws", get_answer(program.questions, Compiler.ASK_SOURCE, slot)), get_slots(program.questions))
    return map(calls) do (name, argument)
        outcome = Giulia.TestOutcome(read(answer, Int64))
        signal = read(answer, Int64)
        used_slots = Set(slots[read(answer, Int64)] for _ in 1:read(answer, Int64))
        kind, number, _ = read(answer, Int64), read(answer, Int64), read(answer, Int64)
        # The number of a thrown tuple has the size of the name of its type.
        first, name_size = kind == Compiler.FAULT_THROWN ? reverse(divrem(number, Compiler.CONDITION_PLACE_UNIT)) : (number, 0)
        waiting_count = read(answer, Int64)
        waiting = [(slots[read(answer, Int64)], read(answer, Int64)) for _ in 1:min(waiting_count, Giulia.WAITING_CALL_LIMIT)]
        whole_text = String(read(answer, read(answer, Int64)))
        text = describe_fault(program, slots, kind, first, Compiler.get_fault_reason(kind, name_size, whole_text))
        exception = Compiler.get_exception_name(program.questions.names, kind, kind == Compiler.FAULT_THROWN ? Compiler.get_number!(program.questions.names, slots[first]) : 0, 0, "")
        !is_complete || exception in ("", "StackOverflowError", "InterruptException") || can_throw(program.questions, "$name(String)", exception) ||
            error("$name($(repr(argument))) throws $exception, and the compiler says that it can throw only $(join(find_thrown_types(program.questions, "$name(String)"), ", "))")
        result = CallResult(outcome, signal == 0 ? text : "signal $signal", name_size > 0 ? whole_text[1:name_size] : find_exception_name(program, slots, kind, first, text), used_slots,
                            Giulia.WaitingCalls(waiting_count, waiting))
        haskey(ENV, "GIULIA_TEST_ARENAS") ? hide_arenas(result) : result
    end
end

"The types of the exceptions that can leave a call of a function, also before its body, as the compiler finds them."
function find_thrown_types(program, slot)
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    return [summary.thrown; summary.start_thrown]
end

"""
Whether an exception of a type can leave a call of a function, as the compiler says. The number of the type of a thrown tuple says only that it is one, so for `Tuple`
each tuple type of the compiler agrees.
"""
function can_throw(program, slot, exception)
    type = Compiler.get_number!(program.names, exception)
    type in (Compiler.NAME_TUPLE, Compiler.NAME_NAMED_TUPLE) &&
        any(other -> Compiler.is_subtype(program, Compiler.get_number!(program.names, other), type), find_thrown_types(program, slot)) && return true
    return any(other -> other == exception || Compiler.is_subtype(program, type, Compiler.get_number!(program.names, other)), find_thrown_types(program, slot))
end

"""
The reason of a fault, as a server writes it: a broken condition gets the text of its condition, and a broken declaration names the method that
declares. `slots` has the slot of each number.
"""
function describe_fault(program::CompiledProgram, slots, kind, first, text)
    # The name of a call holds the text of a type as the compiler has it.
    kind == Compiler.FAULT_METHOD && return Compiler.show_function_types(text)
    Compiler.has_fault_method(kind) || return text
    slot = slots[mod(first, Compiler.CONDITION_PLACE_UNIT)]
    place = div(first, Compiler.CONDITION_PLACE_UNIT)
    text_slot = kind == Compiler.FAULT_MAINTAINS ? slots[place] : slot
    # The text of a closure is a part of the text of its method.
    method = Compiler.find_code_definition(program.questions, Compiler.get_number!(program.questions.names, text_slot))
    definition = get_answer(program.questions, Compiler.ASK_SOURCE, program.questions.names.texts[method])
    shown = Compiler.describe_run_method(program.questions, Compiler.get_number!(program.questions.names, slot))
    return Compiler.describe_method_fault(program.questions, definition, shown, kind, place, text)
end

"""
The type of the exception that ended a run, as stock Julia names it. In the tests, Julia uses exceptions for two faults that are no exceptions: a
`DeclarationError` for a broken declaration, and `error` for `free_address!` of a value that is not fixed.
A `LimitError` is no exception of Julia: it says that Julia goes on, and that the language does not have what the program asks for.
"""
function find_exception_name(program::CompiledProgram, slots, kind, first, text)
    kind == 0 && return ""
    (; names) = program.questions
    kind == Compiler.FAULT_THROWN && return Compiler.get_julia_type_name(program.questions, Compiler.get_slot_type(names, Compiler.get_number!(names, slots[first])))
    kind == Compiler.FAULT_DECLARES && return "DeclarationError"
    kind == Compiler.FAULT_LANGUAGE_LIMIT && return "LimitError"
    exception = Compiler.get_exception_name(names, kind, 0, 0, "")
    return isempty(exception) ? "ErrorException" : exception
end

"""
What stock Julia gives for a call, in the form of a `CallResult`: the outcome, the text and the type of the exception. A print in Julia names the module of a
type, which the program of the language does not have.
"""
function run_in_julia(program_module::Module, name, argument)
    try
        text = Base.invokelatest(() -> getglobal(program_module, Symbol(name))(argument))::String
        return Giulia.passed, replace(text, "$program_module." => ""), ""
    catch exception
        exception isa StackOverflowError && return Giulia.stack_full, "the stack is full", "StackOverflowError"
        # The reason of a run names the exception inside of a task that failed.
        while exception isa TaskFailedException
            exception = exception.task.exception
        end
        type = replace(repr(typeof(exception); context = :module => program_module), "Main.Program." => "")
        # The program can have its own `show` for the exception, and its methods are newer than the world of the caller.
        return Giulia.stopped, Base.invokelatest(describe_in_julia, exception, program_module), type
    end
end

"The reason for an index that is no number. The language prints a function by its type, and a closure has another name in Julia, so their names are not compared."
describe_wrong_index(message) = occursin(r"typeof\(|var\"", message) ? "invalid index: " : message

"The starts of the messages of `parse`."
const NUMBER_MESSAGES = ("input string is empty", "premature end of integer", "invalid base ", "extra characters after whitespace", "overflow parsing ", "cannot parse ")

"The start of the reason that the language gives for an exception of stock Julia."
function describe_in_julia(exception, program_module::Module)
    exception isa ErrorException && return replace(exception.msg, "$program_module." => "")
    exception isa Union{ConditionError,DeclarationError} && return exception.reason
    # Julia makes some of these exceptions without the value.
    # A pair comes here from `a, b, c = pair`, which reads its parts by their index.
    exception isa BoundsError && return !isdefined(exception, :a) || exception.a isa Union{Array,Tuple,NamedTuple,String,Pair} ? "the index " : "a value of "
    exception isa StringIndexError && return "the byte "
    exception isa Base.CodePointError && return "the code point "
    exception isa Base.InvalidCharError && return "the character "
    exception isa DivideError && return "a division by zero"
    exception isa FieldError && return "a value of $(repr(exception.type; context = :module => program_module)) has no field $(exception.field)"
    exception isa InexactError && return "the number "
    exception isa DomainError && startswith(exception.msg, "sqrt was called") && return "`sqrt` of the negative number "
    exception isa DomainError && startswith(exception.msg, "Cannot raise") && return "the negative exponent "
    exception isa ArgumentError && startswith(exception.msg, "Symbol name") && return "the text of a symbol "
    exception isa ArgumentError && startswith(exception.msg, "array must be") && return "`pop!`"
    exception isa ArgumentError && startswith(exception.msg, "step cannot be") && return "the step of the loop is 0"
    exception isa ArgumentError && startswith(exception.msg, "type does not have a definite") && return "the type has no definite number of fields"
    exception isa ArgumentError && startswith(exception.msg, "invalid GenericMemory size") && return "the count of a new array "
    exception isa ArgumentError && startswith(exception.msg, "invalid index: ") && return describe_wrong_index(replace(exception.msg, "$program_module." => ""))
    exception isa ArgumentError && startswith(exception.msg, "cannot convert a value to Union{}") && return exception.msg
    exception isa UndefRefError && return "the program reads "
    exception isa UndefVarError && exception.scope === :local && return "the program reads the variable `$(exception.var)` before it has a value"
    exception isa UndefVarError && exception.scope === :static_parameter && return "the call leaves the type parameter `$(exception.var)` without a type"
    exception isa ArgumentError && startswith(exception.msg, "cannot convert NULL") && return "`unsafe_string` of the null address"
    # The message of `parse` is the reason.
    exception isa Union{ArgumentError,OverflowError} && any(start -> startswith(exception.msg, start), NUMBER_MESSAGES) && return exception.msg
    # The message reads the functions of the program, which are newer than the world of a test set.
    exception isa TypeError && exception.func === :if && return "non-boolean ("
    exception isa TypeError && exception.func === :typeassert && return "the value has the type "
    exception isa MethodError && exception.f === convert && return "no method changes a value of "
    exception isa MethodError && return occursin("ambiguous", Base.invokelatest(sprint, showerror, exception)) ? "the call " : "no method fits"
    # The `expected` and the `got` of Julia are tuples of all values here. In the language they are the first wrong value and its type.
    exception isa TypeError && exception.func === Symbol("invoke: argument type error") && return "TypeError($(repr(exception.func)), \"\", "
    # Another exception is a value of the program, and the reason is its print.
    try
        return repr(exception; context = :module => program_module)
    catch
        # Julia prints a value below `AbstractChar` or `AbstractString` by its letters, and a struct of the program has none. So the value of the
        # exception of a keyword can have no print in Julia, and the reason is the print up to this value.
        exception isa TypeError || rethrow()
        without_value = TypeError(exception.func, exception.context, exception.expected, nothing)
        return chopsuffix(repr(without_value; context = :module => program_module), "nothing)")
    end
end

"""
Give each struct below `Integer`, `AbstractString` or `AbstractChar` the print of a struct, such as `Money(3)`, which the language shows, where the program has
no print of its own. The print of Julia for these types stops for a struct, because it reads the digits or the characters of the value. So does `string` below
`Integer`, also with an own `show`. The print of a struct asks for `sizeof`, which counts the characters of a value below `AbstractString`. The print
does not make a value below `AbstractString` a `String`: without an own `String`, its conversion stops, as it does without a print.
"""
function define_struct_prints(program_module::Module)
    for name in Base.invokelatest(names, program_module; all = true)
        Base.invokelatest(isdefined, program_module, name) || continue
        type = Base.invokelatest(getglobal, program_module, name)
        type isa Union{DataType,UnionAll} && (isstructtype(type) || isprimitivetype(type)) && type <: Union{Integer,AbstractString,AbstractChar} && parentmodule(type) === program_module || continue
        has_own(printer, types = Tuple{IO,type}) = parentmodule(Base.invokelatest(which, printer, types)) === program_module
        has_own(show) || Core.eval(program_module, :(Base.show(io::IO, value::$type) = Base.show_default(io, value)))
        has_own(print) || Core.eval(program_module, :(Base.print(io::IO, value::$type) = show(io, value)))
        type <: Integer && Core.eval(program_module, :(Base.string(value::$type) = sprint(print, value)))
        type <: AbstractString || continue
        Core.eval(program_module, :(Base.sizeof(value::$type) = Core.sizeof(value)))
        has_own(String, Tuple{type}) || Core.eval(program_module, :(Base.String(value::$type) = throw(MethodError(convert, (String, value)))))
    end
end

"""
Define a program in a new module of Julia. `known` is a module whose functions the program can call. To interpret saves the time of the compiler, and
then no line `precompile` runs.
`change` can give a definition other checks.
"""
function define_in_julia(text::String; known = nothing, is_interpreted = false, change = identity)
    program_module = add_language_functions!(Module(:Program))
    is_interpreted && Core.eval(program_module, :(Base.Experimental.@compiler_options compile = min optimize = 0 infer = false))
    if known !== nothing
        for name in filter(name -> getglobal(known, name) isa Function && !startswith(string(name), '#') && !(name in (:eval, :include)), names(known; all = true))
            Core.eval(program_module, :(const $name = $(getglobal(known, name))))
        end
    end
    for expression in Meta.parseall(text).args
        is_interpreted && Meta.isexpr(expression, :call) && expression.args[1] == :precompile && continue
        Core.eval(program_module, change(add_condition_checks(expression)))
    end
    define_struct_prints(program_module)
    return program_module
end

# The programs that stock Julia compiled, by their texts. A test compares one program with many settings of our compiler. Stock Julia does not know
# them, so it compiles the program one time and runs each call each time.
const JULIA_PROGRAMS = Dict{String,Module}()

"""
A text with the types of each `Union{…}` in the order of their names. The print of a `TypeError` can name them in another order than Julia, because the order
of Julia depends on the fields of each type.
"""
function sort_unions(text::String)
    place = findlast("Union{", text)
    while place !== nothing
        parts, start, depth, index = String[], last(place) + 1, 0, last(place) + 1
        while index <= ncodeunits(text) && depth >= 0
            byte = codeunit(text, index)
            depth += (byte in (UInt8('{'), UInt8('('))) - (byte in (UInt8('}'), UInt8(')')))
            if depth < 0 || depth == 0 && byte == UInt8(',')
                push!(parts, strip(text[start:prevind(text, index)]))
                start = index + 1
            end
            index += 1
        end
        depth < 0 && (text = text[1:last(place)] * join(sort!(parts), ", ") * text[index - 1:end])
        place = findprev("Union{", text, first(place))
    end
    return text
end

"Whether a call gives the same as in stock Julia."
is_same((outcome, text, exception), result::CallResult) =
    outcome == result.outcome && exception == result.exception &&
    (outcome == Giulia.passed ? text == result.text : startswith(result.text, text) || exception == "TypeError" && startswith(sort_unions(result.text), sort_unions(text)))

"The start of the text of a call that stops for two methods without a winner. The names of the methods come behind it, because the text of an end has a limit."
const NO_WINNER_FACT = "the language does not know which method Julia takes: "

"""
Whether a call stops for two methods without a winner where the run process is not sure that stock Julia has none too. Julia can then continue its run, so its outcome tells
nothing. A `MethodError` is no such stop: Julia must throw one too.
"""
is_no_winner(result::CallResult) = result.outcome == Giulia.stopped && is_no_winner(result.text)

is_no_winner(reason::AbstractString) = startswith(reason, NO_WINNER_FACT)

"""
Compile a program and compare each call with stock Julia. Return the calls that differ. `known` holds the functions of `known_text`,
which belongs to the program. A call that reaches a limit of its run is not compared, because Julia has no such limits.
"""
function find_differences(text::String, calls; known_text = "", known = nothing, is_interpreted = false, time_limit = 10.0, change = identity, settings...)
    return find_differences(compile_program(known_text * text; settings...), text, calls; known, is_interpreted, time_limit, change)
end

"The same for a program that is compiled already. `text` is its text for stock Julia."
function find_differences(program::CompiledProgram, text::String, calls; known = nothing, is_interpreted = false, time_limit = 10.0, change = identity)
    results = run_calls(program, calls; time_limit)
    is_kept = known === nothing && !is_interpreted && change === identity
    program_module = is_kept ? get!(() -> define_in_julia(text), JULIA_PROGRAMS, text) : define_in_julia(text; known, is_interpreted, change)
    return [(call, expected, result) for (call, result) in zip(calls, results) if !has_reached_limit(result)
            for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)]
end

has_reached_limit(result::CallResult) = result.outcome == Giulia.time_over || startswith(result.text, "the run used ")
