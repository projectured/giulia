# The compiler as an executable that answers questions. Only the commands of `giulia` make it.

const ROOT_FOLDER = dirname(@__DIR__)
const DRIVER_GROUP = "comparison/CompilerAnswer.gl"

"The folder of this run, with the store and the files of the questions. It goes away at the end of the process."
const WORK_FOLDER = mktempdir()

"""
Start a server with a new store, which begins with the seed of the repository. Call a function with a function that sends a command and gives its answer,
or stops the comparison when the command fails.
"""
function with_server(action)
    program = joinpath(ROOT_FOLDER, "giulia")
    run(Cmd(`sh runtime/compile.sh $program`; dir = ROOT_FOLDER))
    store = joinpath(WORK_FOLDER, "store")
    server = open(Cmd(`$program start $store`; dir = ROOT_FOLDER))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        function send(arguments...; input = "")
            command = `$(joinpath(store, "giulia")) $(collect(String, arguments))`
            output = IOBuffer()
            process = run(pipeline(ignorestatus(command); stdin = IOBuffer(input), stdout = output))
            answer = String(take!(output))
            success(process) || error("the command $(join(arguments, ' ')) failed: $answer")
            return answer
        end
        return action(send)
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

"The number of the program in an answer, as a text."
read_program_number(answer) = match(r"\"program\": (\d+)", answer)[1]

"""
The path of the executable. The first use builds it from the branch `server`, which has the compiler of the repository. The driver must have names of its
own: an edit that changes a definition of the compiler would compare another compiler.
"""
const get_compiler_program = OncePerProcess{String}() do
    with_server() do send
        program = read_program_number(send("branch", "comparison", "server"))
        answer = send("set", "comparison", "--from", program, DRIVER_GROUP, "--whole", "--all"; input = read(joinpath(ROOT_FOLDER, DRIVER_GROUP), String))
        contains(answer, "\"errors\": []") || error("the driver has errors: $answer")
        all(found -> found[1] == "added", eachmatch(r"\"change\": \"(\w+)\"", answer)) || error("the driver changes the compiler: $answer")
        path = joinpath(WORK_FOLDER, "compiler")
        send("build", "comparison", "answer_comparison(Vector{String})", path)
        return path
    end
end

"Ask the compiler one question about each text. Return its answers."
function ask_compiler(question, texts = String[])
    input = joinpath(WORK_FOLDER, "questions")
    write(input, join("$(ncodeunits(text))\n$text" for text in texts))
    output = IOBuffer(read(`$(get_compiler_program()) $question $input`))
    answers = String[]
    while !eof(output)
        push!(answers, String(read(output, parse(Int, readline(output)))))
    end
    return answers
end
