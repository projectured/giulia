# One server for the small cases of a test file. The start of a server costs more than most of these cases, so they share it, and each case has branches of its own.

load_helpers("NewServerUse")

"The folder of the server and its process, or `nothing` before the first case of a file."
const CASE_SERVER = Ref{Union{Nothing,Tuple{String,Base.Process}}}(nothing)

"How many times each case ran. A loop can run one case with other values, and each run has branches of its own."
const CASE_COUNTS = Dict{String,Int}()

"Start the server of the cases, with the options of `start_new_server`. A file that needs no option starts it with its first case."
start_case_server(folder = mktempdir(); options...) = CASE_SERVER[] = (folder, start_new_server(folder; options...))

"The folder of the server of the cases. A case that ends the server fails alone, because the next case starts the server again."
function get_case_server()
    server = CASE_SERVER[]
    server === nothing && return first(start_case_server())
    process_running(last(server)) || start_case_server(first(server))
    return first(server)
end

"""
Call a function with a function that sends a command, and with an empty folder for the files of the case. The case has the branches and the instances of its commands for itself: `main` is a branch
without a definition, or with the definitions of the branch `start` of the server, and in the server each name has the name of the case before it. The instances end with the case. Return what the function returns, or
`nothing` when it stopped.
"""
function with_case(action, case; start = "main")
    server_folder = get_case_server()
    run = CASE_COUNTS[case] = get(CASE_COUNTS, case, 0) + 1
    name_thing(name) = "$case-$run-$name"
    first(send_command(server_folder, "branch", name_thing("main"), start)) == 0 || error("the case $case has no branch")
    instances = String[]
    function send(command, name, arguments...; options...)
        command in ("start", "copy-instance") && push!(instances, name_thing(first(arguments)))
        # These commands name two branches, or a branch and an instance.
        names = command in ("branch", "merge", "start", "copy-instance") ? (name_thing(first(arguments)), Base.tail(arguments)...) : arguments
        return send_command(server_folder, command, name_thing(name), names...; options...)
    end
    result = Ref{Any}(nothing)
    # The test set gives the name of the case to each check that does not hold.
    @testset "$case" begin
        try
            result[] = mktempdir(folder -> action(send, folder))
        finally
            foreach(name -> send_command(server_folder, "stop", name), instances)
        end
    end
    return result[]
end

"End the server of the cases. A file with cases ends with this call."
function close_case_server()
    folder, process = CASE_SERVER[]
    kill(process, Base.SIGKILL)
    wait(process)
    rm(folder; recursive = true)
    CASE_SERVER[] = nothing
    empty!(CASE_COUNTS)
end
