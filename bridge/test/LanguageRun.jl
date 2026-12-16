# Compiles programs in the new language with the new compiler, and runs them in the run process. A program has functions that get a
# text and give a text, so the tests compare these texts with those of stock Julia.

using Giulia: compile_llvm_text, make_code_block, build_runtime, with_target_machine

"A compiled program. The run process gets the code file and the numbers."
struct CompiledProgram
    questions::NewCompiler.Program
    code_path::String
    slot_numbers::Dict{String,Int}
    offsets::Dict{String,Int}
    caller_offset::Int
end

"What a call of a function gave. `text` is its result, or why the run ended."
struct CallResult
    outcome::Giulia.TestOutcome
    text::String
    used_slots::Set{String}
end

"The questions of the new compiler about a program, with the settings of the compiler."
function ask_about(text::String; settings...)
    program = NewCompiler.make_program()
    names = program.names
    foreach(((name, value),) -> NewCompiler.set_input!(program, NewCompiler.ASK_SETTING, NewCompiler.get_number!(names, replace(string(name), '_' => ' ')), string(value)), collect(settings))
    reading = NewCompiler.read_definitions(text, names)
    isempty(reading.error_lines) || error(join(("line $line: $message" for (line, message) in zip(reading.error_lines, reading.error_messages)), '\n'))
    for definition in reading.definitions
        NewCompiler.set_definition!(program, definition.slot, String(codeunits(text)[definition.first:definition.last]))
    end
    NewCompiler.update_program!(program)
    return program
end

get_answer(program, kind, slot) = NewCompiler.ask(program, kind, NewCompiler.get_number!(program.names, slot))

"The slots of the definitions of a program."
get_slots(program) = [program.names.texts[question.name] for question in program.questions
                      if question.kind == NewCompiler.ASK_SOURCE && question.answer > 0 && program.answers.texts[question.answer] != ""]

"Each error of the checker: the slot, the line in the definition, and the message."
function find_errors(program)
    errors = Tuple{String,Int,String}[]
    for slot in get_slots(program)
        number = NewCompiler.get_number!(program.names, slot)
        text = get_answer(program, endswith(slot, ')') ? NewCompiler.ASK_FUNCTION : NewCompiler.ASK_LAYOUT, slot)
        text == "" && continue
        answer = endswith(slot, ')') ? NewCompiler.read_function_answer(program, text) : NewCompiler.ask_layout(program, number)
        for (line, message) in zip(NewCompiler.find_lines(program, number, answer.error_nodes), answer.error_messages)
            push!(errors, (slot, line, message))
        end
    end
    return errors
end

function compile_program(text::String; settings...)
    program = ask_about(text; settings...)
    errors = find_errors(program)
    isempty(errors) || error(join(("$slot, line $line: $message" for (slot, line, message) in errors), '\n'))
    slot_numbers = Dict{String,Int}()
    number_slot!(slot) = get!(() -> length(slot_numbers) + 1, slot_numbers, slot)
    offsets = Dict{String,Int}()
    code_path = tempname()
    caller_offset = 0
    open(code_path, "w") do file
        function add_block!(llvm_text)
            write(file, zeros(UInt8, mod(-position(file), 64)))
            offset = position(file)
            write(file, make_code_block(with_target_machine(machine -> compile_llvm_text(llvm_text, machine))))
            return offset
        end
        for slot in filter(endswith(')'), get_slots(program))
            code = NewCompiler.read_code(program, get_answer(program, NewCompiler.ASK_CODE, slot))
            numbers = [number_slot!(program.names.texts[name]) for name in code.slots]
            offsets[slot] = add_block!(NewCompiler.fill_slot_numbers(code.text, numbers))
        end
        caller_offset = add_block!(get_answer(program, NewCompiler.ASK_CALLER, "String\nString"))
    end
    return CompiledProgram(program, code_path, slot_numbers, offsets, caller_offset)
end

const TEST_RUNTIME = OncePerProcess{String}() do
    build_runtime(joinpath(mktempdir(), "giulia"))
end

"""
Call functions of a program that get a text and give a text. `calls` holds names of functions with their arguments.
"""
function run_calls(program::CompiledProgram, calls; time_limit = 10.0, memory_limit = 2^30)
    request = IOBuffer()
    write_number(number) = write(request, Int64(number))
    write_text(text) = (write_number(ncodeunits(text)); write(request, text))
    c_slots = filter(startswith("ccall("), collect(keys(program.slot_numbers)))
    foreach(write_number, (length(program.slot_numbers), length(program.offsets), length(c_slots), length(calls), program.caller_offset,
                           round(Int, 1e6 * time_limit), memory_limit))
    for (slot, offset) in program.offsets
        write_number(get!(() -> length(program.slot_numbers) + 1, program.slot_numbers, slot))
        write_number(offset)
    end
    for slot in c_slots
        name, library = match(r"^ccall\(\(:(.*?), \"(.*)\"\)\)$", slot).captures
        write_number(program.slot_numbers[slot])
        write_text(library)
        write_text(name)
    end
    for (name, argument) in calls
        write_number(program.slot_numbers["$name(String)"])
        write_text(argument)
    end
    answer = IOBuffer(read(pipeline(`$(TEST_RUNTIME()) run-functions $(program.code_path)`; stdin = IOBuffer(take!(request)))))
    slots = Dict(number => slot for (slot, number) in program.slot_numbers)
    return map(calls) do _
        outcome = Giulia.TestOutcome(read(answer, Int64))
        signal = read(answer, Int64)
        used_slots = Set(slots[read(answer, Int64)] for _ in 1:read(answer, Int64))
        text = String(read(answer, read(answer, Int64)))
        CallResult(outcome, signal == 0 ? text : "signal $signal", used_slots)
    end
end

"What stock Julia gives for a call, in the form of a `CallResult`: the outcome and the text."
function run_in_julia(program_module::Module, name, argument)
    try
        return Giulia.passed, Base.invokelatest(() -> getglobal(program_module, Symbol(name))(argument))::String
    catch exception
        exception isa ErrorException && return Giulia.stopped, exception.msg
        exception isa BoundsError && return Giulia.stopped, "the index "
        exception isa DivideError && return Giulia.stopped, "a division by zero"
        exception isa InexactError && return Giulia.stopped, "the number "
        exception isa ArgumentError && return Giulia.stopped, "`pop!`"
        exception isa StackOverflowError && return Giulia.stack_full, ""
        rethrow()
    end
end

function define_in_julia(text::String)
    program_module = Module(:Program)
    foreach(expression -> Core.eval(program_module, expression), Meta.parseall(text).args)
    return program_module
end

"Whether a call gives the same as in stock Julia."
is_same((outcome, text), result::CallResult) =
    outcome == result.outcome && (outcome == Giulia.passed ? text == result.text : startswith(result.text, text))

"Compile a program and compare each call with stock Julia. Return the calls that differ."
function find_differences(text::String, calls; settings...)
    results = run_calls(compile_program(text; settings...), calls)
    program_module = define_in_julia(text)
    expected = [run_in_julia(program_module, name, argument) for (name, argument) in calls]
    return [(call, one, other) for (call, one, other) in zip(calls, expected, results) if !is_same(one, other)]
end
