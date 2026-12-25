# Runs a `set` of a large program and some edits on a server with the hooks of `open-arenas.patch`: the probe of the open arenas, step 7 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md. Each process of the server writes a report, `server<count>.arenas.<process>`, which `open-arenas-report.py` reads.
# The same commands go to the same server without the arenas, and the answers and the stores must be equal.
#
#   julia --project=<checkout with the patch> probe/open-arenas-server.jl <folder> <count of the copies of the compiler> ...
const COUNTS = ARGS[2:end]
const REPORTS = abspath(ARGS[1])
empty!(ARGS)                                # `large-check-times.jl` measures the programs that its arguments name
include("large-check-times.jl")

"Adds the largest memory in MB (10^6 bytes) and the processor time in s of each process of the server until now."
function read_processes!(found, program)
    for process in filter(name -> all(isdigit, name), readdir("/proc"))
        try
            readlink("/proc/$process/exe") == program || continue
            largest = parse(Int, match(r"VmHWM:\s+(\d+)", read("/proc/$process/status", String))[1])
            times = parse.(Int, split(split(read("/proc/$process/stat", String), ") ")[end])[12:13])       # in units of 10 ms
            found[process] = (largest * 1024 / 1e6, sum(times) / 100)
        catch
            # The process ended between two reads.
        end
    end
end

"Sends the `set`, and prints its time and the processes that took more than 100 MB."
function send_set(folder, program)
    found, path = Dict{String, Tuple{Float64, Float64}}(), realpath(get_server_program())
    timer = Timer(_ -> read_processes!(found, path), 0; interval = 0.05)
    answer = nothing
    time = @elapsed answer = send_checked(folder, "set", "main"; input = program)
    close(timer)
    println("   the `set`: ", round(time; digits = 2), " s")
    for (largest, processor) in sort(collect(values(found)); rev = true)
        largest > 100 && println("      a process: the largest memory ", round(Int, largest), " MB, ", processor, " s of processor time")
    end
    return answer
end

"The answers of the commands, and the rows of each table of the store."
function run_commands(program, settings)
    return withenv(settings...) do
        mktempdir() do folder
            server = start_new_server(folder; seed = 1)
            answers = String[]
            try
                push!(answers, send_set(folder, program))
                foreach(number -> push!(answers, send_checked(folder, "set", "main"; input = make_read_function("can not open the file, $number"))), 1:3)
            finally
                kill(server, Base.SIGKILL)
                wait(server)
            end
            tables = first.(run_store_query(folder, "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"))
            return answers, [table => run_store_query(folder, "SELECT count(*) FROM \"$table\"") for table in tables]
        end
    end
end

get_server_program()
# The setting `GIULIA_ARENA_ZONES` has numbers of functions of the list `zones` of the patch, such as 2,14,20. Each call of these functions is a block too.
const NAME = haskey(ENV, "GIULIA_ARENA_ZONES") ? "zones" : "server"
for count in COUNTS
    program = make_large_program(parse(Int, count))
    println(length(collect(eachmatch(r"^function "m, program))), " functions")
    time = @elapsed with_arenas = run_commands(program, ("GIULIA_ARENA_REPORT" => joinpath(REPORTS, "$NAME$count.arenas"), "GIULIA_ARENA_PROCESSES" => "1", "GIULIA_ARENA_CHECK" => "1"))
    println("   with arenas: ", round(time; digits = 1), " s")
    # Without the arenas, each process adds a line with its searches, its time and its largest memory to this file.
    without = run_commands(program, ("GIULIA_ARENA_REPORT" => nothing, "GIULIA_SEARCH_REPORT" => joinpath(REPORTS, "today$count.searches")))
    println("   the answers are ", with_arenas[1] == without[1] ? "equal" : "DIFFERENT", ", and the counts of the rows are ", with_arenas[2] == without[2] ? "equal" : "DIFFERENT")
end
