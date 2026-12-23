# Measures the check of a large program: the time of the `set` that brings the whole program into an empty branch, and the time of the edit of one
# function after it.
#
#   julia --project probe/large-check-times.jl [--build] [--memory] <count>...
#
# The program is the compiler `count` times, with other names in each copy, and one function that calls the start function of each copy. A copy has
# about 1,950 functions. The copies do not call each other. `--build` also measures the build of an executable from the program.
#
# `--memory` adds the largest memory of the server and all processes under it. A page that processes share counts one time. A reader looks 10 times in a
# second, and a process waits while the system counts its pages, so the times of such a run are too long. `GIULIA_SEARCH_RESERVE` says from which free memory of the machine on a request searches late: 0 is always, and 100000000 is never.

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("NewServerUse", "CompilerExecutable")

using Statistics: median

# The times are those of a normal run, without the checks and the many searches of the memory that `Setup.jl` sets for the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

const EDIT_COUNT = 21
const HAS_BUILD, HAS_MEMORY = "--build" in ARGS, "--memory" in ARGS
list_matches(pattern, text) = [match[1] for match in eachmatch(pattern, text)]

"The names that a program defines, without those that each copy must share: the names of the C libraries, and the words that say that a C function is pure."
function list_defined_names(text)
    shared = Set([list_matches(r"^ *const (\w+) = \"lib[^\"]*\""m, text); list_matches(r"^ *const (\w+_is_pure)\b"m, text)])
    patterns = (r"^ *function (\w+!?)\("m, r"^ *(?:mutable )?struct (\w+)"m, r"^ *abstract type (\w+)"m, r"^ *const (\w+)"m)
    return setdiff(Set(Iterators.flatten(list_matches(pattern, text) for pattern in patterns)), shared), shared
end

"A copy of a program in which each name that it defines ends with the number of the copy. The first copy has the names of the program."
function make_copy(text, number, names, shared)
    number == 1 && return text
    text = replace(text, Regex("^ *const (?:$(join(shared, '|'))) = .*\n", "m") => "")
    rename(name) = name in names ? (endswith(name, '!') ? "$(chop(name))_$(number)!" : "$(name)_$number") : name
    text = replace(text, r"(?<!\w)[A-Za-z_]\w*(?:!(?!=))?" => rename)
    return replace(text, r"^# group (\w+)\.gl"m => SubstitutionString("# group \\1_$number.gl"))
end

function make_large_program(count)
    text = make_store_text()
    names, shared = list_defined_names(text)
    calls = join(("compile_file$(number == 1 ? "" : "_$number")(arguments)" for number in 1:count), " + ")
    return join((make_copy(text, number, names, shared) for number in 1:count), "\n") *
           "\n# group all.gl\n\nfunction run_all(arguments::Vector{String})::Int\n    return $calls\nend\n"
end

"The memory in MB of a process and all processes under it, where a page that some of them share counts one time."
function read_tree_memory(process_id)
    memory = 0
    for process in list_process_tree(process_id)
        # A process can end before the read.
        text = try read("/proc/$(process.id)/smaps_rollup", String) catch; "" end
        found = match(r"^Pss:\s+(\d+)"m, text)
        memory += found === nothing ? 0 : parse(Int, found[1])
    end
    return memory ÷ 1024
end

"The seconds of a function as a text, and the largest memory of the server while it runs."
function describe_costs(action, server)
    HAS_MEMORY || return "$(round(@elapsed(action()); digits = 2)) s"
    largest, is_running = 0, Ref(true)
    reader = Threads.@spawn while is_running[]
        largest = max(largest, read_tree_memory(getpid(server)))
        sleep(0.1)
    end
    seconds = @elapsed action()
    is_running[] = false
    wait(reader)
    return "$(round(seconds; digits = 2)) s with the reader, largest memory $largest MB"
end

function send_checked(folder, arguments...; input = "")
    code, answer = send_command(folder, arguments...; input, limit = 600)
    code == 0 && !contains(answer, "\"errors\": [{") || error("$(join(arguments, ' ')): $(first(answer, 1000))")
    return answer
end

function measure_program(count)
    program = make_large_program(count)
    function_count = length(collect(eachmatch(r"^function "m, program)))
    mktempdir() do folder
        server = start_new_server(folder; seed = 1)
        try
            println("$function_count functions: set ", describe_costs(() -> send_checked(folder, "set", "main"; input = program), server))
            sleep(2)
            edits = map(1:EDIT_COUNT) do number
                1000 * @elapsed send_checked(folder, "set", "main"; input = make_read_function("can not open the file, $number"))
            end
            println("$function_count functions: an edit of one function $(round(Int, median(edits))) ms, the first one $(round(Int, edits[1])) ms")
            build() = send_checked(folder, "build", "main", "run_all(Vector{String})", joinpath(folder, "all"))
            HAS_BUILD && println("$function_count functions: build ", describe_costs(build, server))
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

foreach(count -> measure_program(parse(Int, count)), filter(!startswith("--"), ARGS))
