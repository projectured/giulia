# The server of a comparison, and the compiler as an executable that answers questions. Only the commands of `giulia` make both.

const ROOT_FOLDER = dirname(@__DIR__)
const DRIVER_GROUP = "comparison/CompilerAnswer.gl"

# Each program of Giulia that a comparison starts searches for free memory after each 100 values, or after as many as were alive after the last search when this is
# more. Each search moves the values of each page that can move, and a check finds a value without a description that fits it.
const MEMORY_SETTINGS = ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY")
foreach(name -> ENV[name] = "100", MEMORY_SETTINGS)

include(joinpath(ROOT_FOLDER, "test", "ProcessFolder.jl"))

"The folder of this run, with the store, the executables and each temporary file. It goes away at the end of the process, or with the next run when a signal ended the process."
const WORK_FOLDER = make_process_folder()
ENV["TMPDIR"] = WORK_FOLDER

"""
The program `giulia` of the store. The first use starts a server with a new store, which begins with the seed of the repository. It ends with this process.
Two comparisons can run at the same time, and a server starts its program again for an instance. So each comparison has a clone of its own: a folder with its own
run process and links to the files of the repository.
"""
const get_server = OncePerProcess{String}() do
    clone = mkdir(joinpath(WORK_FOLDER, "clone"))
    foreach(name -> symlink(joinpath(ROOT_FOLDER, name), joinpath(clone, name)), filter(!=("giulia"), readdir(ROOT_FOLDER)))
    program = joinpath(clone, "giulia")
    run(Cmd(`sh runtime/compile.sh $program`; dir = ROOT_FOLDER))
    store = joinpath(WORK_FOLDER, "store")
    server = open(Cmd(`$program start $store`; dir = ROOT_FOLDER))
    atexit() do
        kill(server, Base.SIGKILL)
        wait(server)
    end
    startswith(readline(server), "The server is ready.") || error("the server did not start")
    return joinpath(store, "giulia")
end

"Send a command to the server. Return whether it did what the command says, and its answer."
function send_request(arguments...; input = "")
    output = IOBuffer()
    process = run(pipeline(ignorestatus(`$(get_server()) $(collect(String, arguments))`); stdin = IOBuffer(input), stdout = output))
    return success(process), String(take!(output))
end

"Send a command to the server and return its answer. A command that fails stops the comparison."
function send_command(arguments...; input = "")
    is_good, answer = send_request(arguments...; input)
    is_good || error("the command $(join(arguments, ' ')) failed: $answer")
    return answer
end

"The number of the program in an answer, as a text."
read_program_number(answer) = String(match(r"\"program\": (\d+)", answer)[1])

"An error in the program of the answer to an edit stops the comparison."
check_edit(answer) = contains(answer, "\"errors\": []") || error("the program has errors: $(match(r"\"errors\": .*"s, answer).match)")

"""
The path of the compiler as an executable. The first use builds it from the branch `server`, which has the compiler of the repository. The driver must have names of its
own: an edit that changes a definition of the compiler would compare another compiler.
"""
const build_compiler = OncePerProcess{String}() do
    program = read_program_number(send_command("branch", "comparison", "server"))
    answer = send_command("set", "comparison", "--from", program, DRIVER_GROUP, "--whole", "--all"; input = read(joinpath(ROOT_FOLDER, DRIVER_GROUP), String))
    check_edit(answer)
    all(found -> found[1] == "added", eachmatch(r"\"change\": \"(\w+)\"", answer)) || error("the driver changes the compiler: $answer")
    path = joinpath(WORK_FOLDER, "compiler")
    send_command("build", "comparison", "answer_comparison(Vector{String})", path)
    return path
end

start_compiler() = open(`$(build_compiler())`, "r+")

const COMPILER_PROCESS = Ref{Union{Nothing,Base.Process}}(nothing)

"The process of the compiler. After a question that ended it, the next question starts it again, so one end makes no other round red."
function get_compiler()
    COMPILER_PROCESS[] === nothing && (COMPILER_PROCESS[] = start_compiler())
    return COMPILER_PROCESS[]
end

"Ask the compiler one question about each text. Return its answers. When the process ends, the error names the text that ends it."
function ask_compiler(question, texts = String[])
    try
        return ask_process(get_compiler(), question, texts)
    catch exception
        exception isa Union{EOFError,Base.IOError} || rethrow()
        COMPILER_PROCESS[] = nothing
        error("the compiler ended at the question `$question`$(describe_ending_text(question, texts))")
    end
end

"Write a question to a process of the compiler and read its answers."
function ask_process(process, question, texts)
    request = IOBuffer()
    println(request, question)
    println(request, length(texts))
    foreach(text -> print(request, ncodeunits(text), '\n', text), texts)
    write(process, take!(request))
    return read_answers(process)
end

"Whether a new process of the compiler ends at a question."
function ends_at(question, texts)
    process = start_compiler()
    try
        ask_process(process, question, texts)
        return false
    catch exception
        exception isa Union{EOFError,Base.IOError} || rethrow()
        return true
    finally
        close(process)
    end
end

"The first text that ends a new process of the compiler, for an error message. The halves of the list find it with few processes."
function describe_ending_text(question, texts)
    ends_at(question, texts) || return ", and a new process answers it"
    isempty(texts) && return ""
    first_count, last_count = 0, length(texts)
    while last_count - first_count > 1
        middle = (first_count + last_count) ÷ 2
        ends_at(question, texts[1:middle]) ? (last_count = middle) : (first_count = middle)
    end
    return " about the text\n$(texts[last_count])"
end

"Read the answers to a question, up to the line `end`."
function read_answers(output)
    answers = String[]
    while (size = readline(output)) != "end"
        isempty(size) && throw(EOFError())
        push!(answers, String(read(output, parse(Int, size))))
    end
    return answers
end
