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
is_open_result(program::AskedProgram, slot) = startswith(ask_program(program, "results", slot), "open ")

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

function compile_program(text::String; is_direct = false)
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
ends the call, only the time stands there. With a second argument, the reason of the run is the type of the exception: `print` takes no type, and the reason
shows each value that a program throws. `typeof` of a tuple ends the run before the file.
"""
write_start_function(names) = """
    const COMPARISON_LIBRARY = "libc.so.6"

    function start_comparison_run(arguments::Vector{String})::Int
        text = read_comparison_argument()
        start = ccall((:clock, COMPARISON_LIBRARY), Int, ())
        result = ""
        try
            $(join(("if arguments[1] == \"$name\"\n            result = $name(text)\n        end" for name in names), "\n        "))
        catch exception
            if length(arguments) == 1
                write_comparison_result(start, "")
                rethrow()
            elseif exception isa NamedTuple
                write_comparison_result(start, "")
                error("NamedTuple")
            end
            type = typeof(exception)
            write_comparison_result(start, "")
            throw(type)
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
const HAS_INSTANCE = Ref(false)
"The program that the executable or the instance has."
const PREPARED_PROGRAM = Ref{Any}(nothing)

"Give the branch of the random programs the text of a program with a start function for some of its functions, and make the executable or the instance."
function prepare_calls!(program::CompiledProgram, names)
    number = get_program_number()
    text = "# group main.gl\n$(program.questions.text)\n$(write_start_function(names))"
    number[] = read_program_number(send_edit("set", "program", "--from", number[], "--whole", "--all"; input = text))
    if program.is_direct
        send_command("build", "program", "start_comparison_run(Vector{String})", EXECUTABLE_FILE)
    else
        HAS_INSTANCE[] && send_command("stop", INSTANCE_NAME)
        send_command("start", "program", INSTANCE_NAME, "--no-backup")
        HAS_INSTANCE[] = true
    end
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
        result.exception in ("", "StackOverflowError", "InterruptException", "DeclarationError", "FieldError", "LimitError") || can_throw(program.questions, "$name(String)", result.exception) ||
            error("$name($(repr(argument))) throws $(result.exception), and the compiler says that it can throw only $(join(find_thrown_types(program.questions, "$name(String)"), ", "))")
        return result
    end
end

"Run one call. A second run names the type of the exception that ended the first one."
function run_call(program, name, argument, time_limit)
    write(ARGUMENT_FILE, argument)
    outcome, text, has_file = run_start_function(program, [name], time_limit)
    outcome in (Giulia.stopped, Giulia.stack_full) || return CallResult(outcome, text, "")
    if has_file
        type_outcome, type, has_type = run_start_function(program, [name, "the type"], time_limit)
        type_outcome == Giulia.time_over && return CallResult(type_outcome, type, "")
        return CallResult(outcome, text, has_type ? type : "Tuple")
    end
    # No `catch` of the program takes these ends.
    return CallResult(outcome, text, contains(text, " declares `") ? "DeclarationError" : startswith(text, "no part of the tuple") ? "FieldError" : "LimitError")
end

"Run the start function. Return how the run ended, the result or the reason of the end, and whether the function wrote its file."
function run_start_function(program, arguments, time_limit)
    rm(RESULT_FILE; force = true)
    outcome, reason = program.is_direct ? run_executable(arguments, time_limit) : run_in_instance(arguments, time_limit)
    has_file = isfile(RESULT_FILE)
    result = ""
    if has_file
        time, result = split(read(RESULT_FILE, String), '\n'; limit = 2)
        parse(Int, time) > 1e6 * time_limit && (outcome = Giulia.time_over)
    end
    outcome == Giulia.time_over && return outcome, "the run needed more than $time_limit s", false
    outcome == Giulia.passed && !has_file && error("the start function did not write its file")
    return outcome, outcome == Giulia.passed ? String(result) : reason, has_file
end

"Run the executable in a process of its own. The process can need more time than the limit of its processor time, because the machine has other work."
function run_executable(arguments, time_limit)
    errors = IOBuffer()
    process = run(pipeline(ignorestatus(`$EXECUTABLE_FILE $arguments`); stdout = devnull, stderr = errors); wait = false)
    timer = Timer(_ -> kill(process, Base.SIGKILL), time_limit + 2)
    wait(process)
    is_over = !isopen(timer)
    close(timer)
    is_over && return Giulia.time_over, ""
    process.termsignal == 0 || return Giulia.crashed, "signal $(process.termsignal)"
    process.exitcode == 0 && return Giulia.passed, ""
    # The file names itself before the reason, and in the last line it names its program.
    fault = String(take!(errors))
    found = match(r"^program: (.*)\nprogram: made from program \d+ of program\n$"s, fault)
    process.exitcode == 1 && found !== nothing || return Giulia.crashed, "exit code $(process.exitcode): $fault"
    return found[1] == "the stack is full" ? Giulia.stack_full : Giulia.stopped, String(found[1])
end

"Run the start function in the instance."
function run_in_instance(arguments, time_limit)
    code = "start_comparison_run([$(join(map(repr, arguments), ", "))])"
    is_good, answer = send_request("evaluate", INSTANCE_NAME, code, "--time", string(ceil(Int, time_limit)))
    outcome = read_text_field(answer, "outcome")
    outcome === nothing && error("the instance gave no outcome, and the command $(is_good ? "passed" : "failed"): $answer")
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
