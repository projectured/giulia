# The server that is written in the language, and its commands.

using Giulia: build_server

load_helpers("ServerUse")

"The server, which each process of the tests uses. The build keeps the machine code of the functions that did not change."
const get_server_program = OncePerProcess{String}() do
    build_server(joinpath(dirname(@__DIR__), "build"))
end

"""
Start the server of a folder. Return its process when it is ready. With a seed, each edit gives the same numbers to its new things in each run. `settings` are
those of the compiler. With others than before, the server checks each program again.
"""
function start_new_server(folder; seed = 0, settings = get(ENV, "GIULIA_SETTINGS", ""))
    process = open(pipeline(addenv(`$(get_server_program()) start $folder`, "GIULIA_SEED" => string(seed), "GIULIA_SETTINGS" => settings); stderr))
    startswith(readline(process), "The server is ready.") || error("the server did not start")
    return process
end

"Call a function with a function that sends a command to the server of a folder."
function with_new_server(action, folder)
    process = start_new_server(folder)
    try
        action((arguments...; options...) -> send_command(folder, arguments...; options...))
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end
