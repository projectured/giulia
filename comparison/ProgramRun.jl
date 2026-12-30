# What `test/LanguageRun.jl` does with the package of `src/`, by the commands of `giulia`: it checks a program, asks the compiler about it, and runs its functions.
# So the comparisons of the folder `test` run here as they are.

"A program that the compiler checked: the slots of its definitions, and each error as its slot, its line in the definition and its message."
struct AskedProgram
    text::String
    slots::Vector{String}
    errors::Vector{Tuple{String,Int,String}}
    names::Nothing                           # a name of this program is its text
end

"The text of the program that is open in the process of the compiler."
const OPEN_TEXT = Ref("")

function ask_about(text::String)
    slots, errors = String[], Tuple{String,Int,String}[]
    for answer in ask_compiler("program", [text])
        push!(slots, first(split(answer, '\n')))
        append!(errors, ((last(slots), line, message) for (line, message) in zip(Compiler.read_errors(answer)...)))
    end
    OPEN_TEXT[] = text
    first(slots) == "" && error(join(("line $line: $message" for (_, line, message) in errors), '\n'))
    return AskedProgram(text, slots, errors, nothing)
end

"Ask the compiler one question about a program."
function ask_program(program::AskedProgram, question, text)
    program.text == OPEN_TEXT[] || ask_about(program.text)
    return only(ask_compiler(question, [text]))
end

get_answer(program::AskedProgram, kind, slot) = ask_program(program, "answers", "$kind $slot")
get_slots(program::AskedProgram) = program.slots
find_errors(program::AskedProgram) = program.errors

"The objects of a result of the method in a slot of a program."
list_result_objects(program::AskedProgram, slot, result) = list_placed_objects(program, ask_program(program, "results", slot), result)

"The depth of the calls of some methods, or 0 for one whose depth the compiler does not know."
read_call_depths(program::AskedProgram, slots) = [parse(Int, ask_program(program, "depths", slot)) for slot in slots]

"The most bytes that a call of each of some methods makes, or `nothing` for one whose bytes the compiler does not know."
function read_made_bytes(program::AskedProgram, slots)
    bytes = [parse(Int, ask_program(program, "bytes", slot)) for slot in slots]
    return [number == Compiler.UNKNOWN_BYTES ? nothing : number for number in bytes]
end

"The slot of the body of a method from its head: the types of the arguments, and then each keyword with its type."
describe_body_slot(head) = only(ask_compiler("body slots", ["function $(write_head(head))\nend\n"]))

"""
A program without errors. With `is_direct`, an executable runs its functions, and its calls with a value of an open type call the methods themselves. Else an
instance runs them, and its run process finds the method of such a call, as in a test. `called_names` has the functions that the start function can call now.
"""
mutable struct CompiledProgram
    const questions::AskedProgram
    const is_direct::Bool
    called_names::Vector{String}
end

"Check a program and make it ready for calls. Each command runs at the safety level 2, which is that of a request without the option `--safety`."
function compile_program(text::String; is_direct = false, safety_level = 2)
    safety_level == 2 || error("the calls run only at the safety level 2")
    program = ask_about(text)
    isempty(program.errors) || error(join(("$slot, line $line: $message" for (slot, line, message) in program.errors), '\n'))
    return CompiledProgram(program, is_direct, String[])
end

"What a call of a function gave. `text` is its result, or why the run ended, and `exception` the type of the exception that ended it."
struct CallResult
    outcome::Giulia.TestOutcome
    text::String
    exception::String
end

const EXECUTABLE_FILE = joinpath(WORK_FOLDER, "program")
const ARGUMENT_FILE = joinpath(WORK_FOLDER, "argument")
const RESULT_FILE = joinpath(WORK_FOLDER, "result")
const INSTANCE_NAME = "calls"

"""
The start function of a program. Its first argument is the name of a function that gets a text and gives a text. The argument of the call is in a file, and the
start function writes the processor time of the call in microseconds and the result into another one, because each of them can have any byte. When an exception
ends the call, its type stands there in place of the result, and nothing for a tuple, because `typeof` of a tuple can end the run. A call of a function that always
throws gives no value, so it is a statement.
"""
write_start_function(names, has_value) = """
    const COMPARISON_LIBRARY = "libc.so.6"

    function start_comparison_run(arguments::Vector{String})::Int
        text = read_comparison_argument()
        start = ccall((:clock, COMPARISON_LIBRARY), Int, ())
        result = ""
        try
            $(join(("if arguments[1] == \"$name\"\n            $(has_value(name) ? "result = " : "")$name(text)\n        end" for name in names), "\n        "))
        catch exception
            type = ""
            if !(exception isa Tuple) && !(exception isa NamedTuple)
                type = string(typeof(exception))
            end
            write_comparison_result(start, type)
            rethrow()
        end
        write_comparison_result(start, result)
        return 0
    end

    function read_comparison_argument()::String
        file = ccall((:open, COMPARISON_LIBRARY), Int32, (Ptr{UInt8}, Int32), $(repr(ARGUMENT_FILE)), Int32(0))
        size = ccall((:lseek, COMPARISON_LIBRARY), Int, (Int32, Int, Int32), file, 0, Int32(2))
        ccall((:lseek, COMPARISON_LIBRARY), Int, (Int32, Int, Int32), file, 0, Int32(0))
        bytes = Vector{UInt8}(undef, size)
        ccall((:read, COMPARISON_LIBRARY), Int, (Int32, Ptr{UInt8}, Int), file, bytes, size)
        ccall((:close, COMPARISON_LIBRARY), Int32, (Int32,), file)
        return String(copy(bytes))
    end

    function write_comparison_result(start::Int, result::String)
        time = ccall((:clock, COMPARISON_LIBRARY), Int, ()) - start
        text = string(time, "\\n", result)
        file = ccall((:creat, COMPARISON_LIBRARY), Int32, (Ptr{UInt8}, UInt32), $(repr(RESULT_FILE)), UInt32(384))
        ccall((:write, COMPARISON_LIBRARY), Int, (Int32, Ptr{UInt8}, Int), file, text, ncodeunits(text))
        ccall((:close, COMPARISON_LIBRARY), Int32, (Int32,), file)
        return nothing
    end
    """

"The number of the last program of the branch of the random programs. The first use makes the branch."
const get_program_number = OncePerProcess{Base.RefValue{String}}(() -> Ref(read_program_number(send_command("branch", "program", "main"))))
# The program that the branch and the executable have, and the one that the instance has.
const PREPARED_PROGRAM = Ref{Any}(nothing)
const INSTANCE_PROGRAM = Ref{Any}(nothing)

"Start the instance of the program that the branch has."
function start_instance!(program)
    INSTANCE_PROGRAM[] === nothing || send_command("stop", INSTANCE_NAME)
    send_command("start", "program", INSTANCE_NAME, "--no-backup")
    INSTANCE_PROGRAM[] = program
end

"Give the branch of the random programs the text of a program with a start function for some of its functions, and make the executable or the instance."
function prepare_calls!(program::CompiledProgram, names)
    number = get_program_number()
    has_value(name) = ask_program(program.questions, "results", "$name(String)") == "String"
    text = "# group main.gl\n$(program.questions.text)\n$(write_start_function(names, has_value))"
    answer = send_command("set", "program", "--from", number[], "--whole", "--all"; input = text)
    # The branch keeps a program with an error too, so the next edit starts from it.
    number[] = read_program_number(answer)
    check_edit(answer)
    program.is_direct ? send_command("build", "program", "start_comparison_run(Vector{String})", EXECUTABLE_FILE) : start_instance!(program)
    program.called_names = names
    PREPARED_PROGRAM[] = program
    return program
end

"""
Call functions of a program that get a text and give a text. `calls` holds names of functions with their arguments. An exception that ends a call
must be one of those that the compiler finds for the function: this is the proof of the fact "throws nothing".
"""
function run_calls(program::CompiledProgram, calls; time_limit = 10.0)
    names = unique(first.(calls))
    PREPARED_PROGRAM[] === program && issubset(names, program.called_names) || prepare_calls!(program, names)
    return map(calls) do (name, argument)
        result = run_call(program, name, argument, time_limit)
        result.exception in ("", "StackOverflowError", "InterruptException", "DeclarationError", "FieldError", "LimitError") ||
            can_throw(program.questions, "$name(String)", write_language_type(result.exception)) ||
            error("$name($(repr(argument))) throws $(result.exception), and the compiler says that it can throw only $(join(find_thrown_types(program.questions, "$name(String)"), ", "))")
        return result
    end
end

"""
Compile a program and compare each call with stock Julia. Return the calls that differ. `known` holds the functions of `known_text`, which belongs to the program. A
call that reaches a limit of its run is not compared, because Julia has no such limits.
"""
function find_differences(text::String, calls; known_text = "", known = nothing, is_interpreted = false, time_limit = 10.0, change = identity, settings...)
    program = compile_program(known_text * text; settings...)
    results = run_calls(program, calls; time_limit)
    program_module = define_in_julia(text; known, is_interpreted, change)
    return [(call, expected, result) for (call, result) in zip(calls, results) if !has_reached_limit(result)
            for expected in (find_expected_end(program, program_module, call...),) if !is_same(expected, result)]
end

"What a call must give. When the program throws a value, an executable writes the text of its `showerror`, and an instance prints the value."
function find_expected_end(program, program_module, name, argument)
    outcome, reason, exception = run_in_julia(program_module, name, argument)
    program.is_direct && outcome == Giulia.stopped || return outcome, reason, exception
    return outcome, Base.invokelatest(find_file_reason, program_module, name, argument, CallResult(outcome, reason, exception)), exception
end

"The type of an exception as the language writes it, from its name in Julia. For a tuple, only that it is one."
write_language_type(type) = startswith(type, "Tuple{") ? "Tuple" : startswith(type, "@NamedTuple{") ? "NamedTuple" : replace(type, r"\bInt64\b" => "Int", ", " => ",")

"Run one call by the start function."
function run_call(program, name, argument, time_limit)
    write(ARGUMENT_FILE, argument)
    rm(RESULT_FILE; force = true)
    outcome, reason = program.is_direct ? run_executable(name, time_limit) : read_outcome(run_in_instance(name, time_limit))
    time, result = isfile(RESULT_FILE) ? split(read(RESULT_FILE, String), '\n'; limit = 2) : ("0", nothing)
    (outcome == Giulia.time_over || parse(Int, time) > 1e6 * time_limit) && return CallResult(Giulia.time_over, "the run needed more than $time_limit s", "")
    outcome == Giulia.passed && return CallResult(outcome, result, "")
    outcome in (Giulia.stopped, Giulia.stack_full) || return CallResult(outcome, reason, "")
    # No `catch` of the program takes these ends.
    result === nothing && return CallResult(outcome, reason, contains(reason, " declares `") ? "DeclarationError" : startswith(reason, "no part of the tuple") ? "FieldError" : "LimitError")
    return CallResult(outcome, reason, isempty(result) ? find_tuple_type(program, name, time_limit) : result)
end

"The type of the tuple that a call throws. Only the answer of an instance names it."
function find_tuple_type(program, name, time_limit)
    INSTANCE_PROGRAM[] === program || start_instance!(program)
    answer = run_in_instance(name, time_limit)
    type = read_text_field(answer, "exception")
    type === nothing && error("the instance names no exception: $answer")
    return type
end

"""
Run the executable in a process of its own. The process can need more time than the limit of its processor time, because the machine has other work. A missing form ends the
process, also when a `catch` waits, because the program could go another way than in stock Julia.
"""
function run_executable(name, time_limit)
    errors = IOBuffer()
    command = addenv(`$EXECUTABLE_FILE $name`, "GIULIA_MISSING_FORM" => "stop")
    process = run(pipeline(ignorestatus(command); stdout = devnull, stderr = errors); wait = false)
    timer = Timer(_ -> kill(process, Base.SIGKILL), time_limit + 2)
    wait(process)
    is_over = !isopen(timer)
    close(timer)
    is_over && return Giulia.time_over, ""
    process.termsignal == 0 || return Giulia.crashed, "signal $(process.termsignal)"
    process.exitcode == 0 && return Giulia.passed, ""
    # The file names itself before the reason, and in the last line it names its program and the places of the calls that waited.
    fault = String(take!(errors))
    found = match(r"^program: (.*)\nprogram: made from program \d+ of program(?:; calls [^\n]*)?\n$"s, fault)
    process.exitcode == 1 && found !== nothing || return Giulia.crashed, "exit code $(process.exitcode): $fault"
    return found[1] == "the stack is full" ? Giulia.stack_full : Giulia.stopped, String(found[1])
end

"Run the start function in the instance, and return the answer in JSON."
run_in_instance(name, time_limit) = last(send_request("evaluate", INSTANCE_NAME, "start_comparison_run([$(repr(name))])", "--time", string(ceil(Int, time_limit))))

"How the run of an answer ended, and its reason."
function read_outcome(answer)
    outcome = read_text_field(answer, "outcome")
    outcome === nothing && error("the instance gave no outcome: $answer")
    reason = something(read_text_field(answer, "reason"), "")
    # The answer is JSON, so it shows a byte that starts no character as U+FFFD, and a long reason without its middle. Such a call is not compared.
    contains(reason, '\ufffd') || contains(reason, " bytes ⋯ ") ? (Giulia.time_over, "") : (getproperty(Giulia, Symbol(outcome)), reason)
end

"The text of a field of an answer in JSON, or `nothing`."
function read_text_field(answer, name)
    found = match(Regex("\"$name\": \"((?:[^\"\\\\]|\\\\.)*)\""), answer)
    found === nothing && return nothing
    return replace(found[1], r"\\u[0-9a-fA-F]{4}|\\." => part -> part[2] == 'u' ? string(Char(parse(UInt16, part[3:end]; base = 16))) : get(JSON_SIGNS, part[2], string(part[2])))
end
const JSON_SIGNS = Dict('n' => "\n", 't' => "\t", 'r' => "\r", 'b' => "\b", 'f' => "\f")
