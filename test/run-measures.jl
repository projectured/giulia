# The measures of Giulia against the table `measure/record.tsv`: the time and the instructions of the requests of an agent with a real server in
# the language and the real commands, the memory of the programs that run, and the build, the size and the start of an executable. The plan is
# `plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md`.
#
#   julia --project test/run-measures.jl exact [--only <group>]...   the exact numbers, with few runs: the guard before a land
#   julia --project test/run-measures.jl times [--only <group>]...   each number, with many runs: the run of each day
#   julia --project test/run-measures.jl report                       each row, with its record and its newest values
#   julia --project test/run-measures.jl record <measure>... [--reason <text>] [--owner]
#                                                                      the newest exact value of this commit becomes the record of a row; a worse
#                                                                      value and the row of a time need the reason, and a value that is worse than
#                                                                      the record on `main` by more than 2 % needs the word of the owner: `--owner`
#   julia --project test/run-measures.jl record --new               the same for each exact row without a record, such as a new row
#
# `exact` and `times` add each result to the history, compare it with its row, and end with the exit code 1 when a rule of section 7 of the plan
# stops a land. The groups are `cycles`, `memory`, `reports`, `renames`, `late-edits`, `git`, `library`, `queries`, `whole-texts`, `quiet-edits`,
# `closures`, `open-calls`, `open-builds`, `first-set`, `circles`, `errors`, `open-properties`, `kept-tests`, `repeated-tests`, `field-names`, `listed-callers`, `instances`, `executables`, `programs` and `disk`, and the groups of times only, which `exact` leaves out: `server-memory`,
# `idle-server`, `clone`, `long-chain` and `work`.
# Run `exact` in a job with 4 cores or more and 8 GB: it gives each server 4 processors, or one for the edits of `cycles`, and stops when the job has fewer than 4. Run `times` in a job with 8
# cores. The group `work` runs all test files, so its job needs 24 GB. Other work on the machine makes a time longer, so each result keeps the load of the machine.

include("Setup.jl")
load_helpers("NewServerUse", "LanguageRun", "CompilerExecutable", "Example", "MeasureTable", "MeasurePrograms", "CloneUse", "CommandCount")

using Libdl: Libdl
using Statistics: median

# The measures are those of a normal run, without the checks and the many searches of the memory that `Setup.jl` sets for the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

# A request searches for free memory late when enough memory is free. Here it never does, so no number depends on the other work of the machine, and the servers
# of the parts that run at the same time stay in the memory of the job.
ENV["GIULIA_SEARCH_RESERVE"] = "100000000"

# A search takes more threads when processors are free, and the instructions of all threads count. So an exact run searches on one thread.
get(ARGS, 1, "") == "exact" && (ENV["GIULIA_SEARCH_THREADS"] = "1")

const PROJECT = dirname(@__DIR__)
const TABLE_PATH = joinpath(PROJECT, "measure", "record.tsv")
const IS_EXACT = get(ARGS, 1, "") == "exact"
const FUNCTION_COUNT, PROGRAM_COUNT = 10_000, 16
const CALLER_COUNT = min(1000, FUNCTION_COUNT ÷ 2)
const SIGNAL_USER, SIGNAL_KILL, SIGNAL_STOP, SIGNAL_CONTINUE = 10, 9, 19, 18

# The runs of a request before those that a measure counts, and those that it counts. A count of instructions is exact, so few runs give it.
const CYCLE_RUNS = IS_EXACT ? (3, 5) : (20, 100)
const OTHER_RUNS = IS_EXACT ? (2, 5) : (5, 20)
const SMALL_EDIT_RUNS = IS_EXACT ? (2, 10) : (5, 20)
# A `load` needs 2 s and more, and its instructions differ by 0.1 % from run to run.
const LOAD_RUNS = IS_EXACT ? (1, 2) : (5, 20)
const PROCESS_RUNS = IS_EXACT ? 100 : 1000
# The server splits a compile among the processors that it can use, and each more compile process counts more instructions: 8.3 million for an edit
# of 100 functions. So an exact run gives each server the same count.
const PROCESSOR_COUNT = IS_EXACT ? 4 : Sys.EFFECTIVE_CPU_THREADS
# A compile process prepares LLVM for 5.9 million instructions, but only when it gets a function. With 4 processors, the edit of `wrap` has three processes for its three functions, and
# a fast one can take two of them. So the same edit has one, two or three processes with work. With one processor, one process makes all three functions.
const EDIT_PROCESSOR_COUNT = 1
# The name of a measure is the same in each mode, so the count of the commits that one `load` reads is too.
const COMMIT_COUNT = 10
# The parts that an exact run does at the same time.
const PART_COUNT = 5

"What a measure found wrong in the work of the system, such as a rename that compiles a function."
const CHECK_FAILURES = String[]

# A server under the counter of instructions.

"A server in the language in a folder of its own, under the counter, and the count of the lines that the counter wrote."
mutable struct CountedServer
    folder::String
    counter::Base.Process
    counts_path::String
    line_count::Int
end

"The process of the server, which is the only one that the counter started."
get_server_process(server::CountedServer) = only(process.id for process in list_process_tree(getpid(server.counter)) if process.depth == 1)

"""
Start a server in a new folder under the counter, call the function with it, and stop the server and each process under it. With `program`, the folder has a
store with this program at the start. Each server gets the same seed, so each run of an edit gives the same numbers to its new things. An exact run gives the
server and each process under it fixed addresses, because with random ones the instructions of the edit of the example differ by up to 0.5 % from run to
run, and `processor_count` processors.
"""
function with_counted_server(action; program = "", processor_count = PROCESSOR_COUNT)
    folder = mktempdir()
    isempty(program) || copy_prepared_store(program, folder)
    path = joinpath(folder, "counts")
    options = IS_EXACT ? ["--fixed-addresses", "--processors", string(processor_count)] : String[]
    counter = open(pipeline(addenv(`$COUNTER_PATH $options $path $(get_server_program()) start $folder`, "GIULIA_SEED" => "1"); stderr))
    try
        startswith(readline(counter), "The server is ready.") || error("the server did not start")
        return action(CountedServer(folder, counter, path, 0))
    finally
        process_exited(counter) || end_server(counter)
        rm(folder; recursive = true, force = true)
    end
end

"Stop a server and each process under it."
function end_server(counter)
    foreach(process -> ccall(:kill, Cint, (Cint, Cint), process.id, SIGNAL_KILL), list_process_tree(getpid(counter)))
    wait(counter)
end

"Stop the server, and return the largest memory in kB that it or a process that it waited for had, with the memory that this process shared."
function end_with_largest_memory(server::CountedServer)
    end_server(server.counter)
    return parse(Int, match(r"largest_kB (\d+)", last(readlines(server.counts_path)))[1])
end

"The tasks that make the prepared stores, by their program. The first part that needs a store makes it, and the others wait for it."
const PREPARED_STORES = Dict{String,Task}()

"""
Copy a store that has a program on the branch `main` into a folder. The first edit of a program with 10,000 functions needs up to 19 s of processor time, so the
parts that do not measure it use copies of one store.
"""
function copy_prepared_store(program, folder)
    task = get!(PREPARED_STORES, program) do
        @async with_counted_server() do server
            send_edit(server.folder, "set"; input = program)
            wait_until_quiet!(server)
            prepared = mktempdir()
            copy_files(server.folder, prepared)
            return (; folder = prepared, number = PROGRAM_NUMBERS[server.folder])
        end
    end
    prepared = fetch(task)
    copy_files(prepared.folder, folder)
    PROGRAM_NUMBERS[folder] = prepared.number
end

copy_files(from, to) = foreach(name -> isfile(joinpath(from, name)) && cp(joinpath(from, name), joinpath(to, name)), readdir(from))

"The numbers of the server and each process under it since the start of the server: `instructions`, `processor_ns` and `time_ns`."
function read_counts!(server::CountedServer)
    server.line_count += 1
    ccall(:kill, Cint, (Cint, Cint), getpid(server.counter), SIGNAL_USER)
    for _ in 1:10_000
        text = isfile(server.counts_path) ? read(server.counts_path, String) : ""
        # A line that crosses a page of the file arrives in two parts, so only a line with its end counts.
        if count('\n', text) >= server.line_count
            words = split(split(text, '\n')[server.line_count])
            return Dict(words[index] => parse(Int, words[index+1]) for index in 1:2:length(words))
        end
        sleep(0.001)
    end
    error("the counter wrote no line")
end

read_instructions!(server::CountedServer) = read_counts!(server)["instructions"]

"The times in ms of the counted runs of one request, and the instructions of the server in each one."
struct RequestSamples
    times::Vector{Float64}
    instructions::Vector{Float64}
end

RequestSamples() = RequestSamples(Float64[], Float64[])

"Run a request, add its time and the instructions of the server to the samples, and return what the request gave."
function measure_request!(action, samples::RequestSamples, server::CountedServer)
    before = read_instructions!(server)
    start = time_ns()
    result = action()
    push!(samples.times, (time_ns() - start) / 1e6)
    push!(samples.instructions, read_instructions!(server) - before)
    return result
end

"Run a request. After the runs before the measure, add its time and its instructions to the samples. An exact run counts it on a quiet server."
function measure_run!(action, samples, server, index, warm_count)
    index > warm_count || return action()
    IS_EXACT && wait_until_quiet!(server)
    return measure_request!(action, samples, server)
end

"""
Wait until the processes of the server need less than 100,000 instructions in 200 ms. After the answer to a request, its process still ends, and a holder
starts a search for free memory after 100 ms without a request: 180 million instructions after an edit of 100 functions. The next request would count a
part of this work, which is as much as a small request needs itself.
"""
function wait_until_quiet!(server::CountedServer)
    count = read_instructions!(server)
    for _ in 1:100
        sleep(0.2)
        before, count = count, read_instructions!(server)
        count - before < 100_000 && return
    end
    push!(CHECK_FAILURES, "the server still works 20 s after an edit")
end

"""
The median of the times of a request, and that of its instructions. The time decides whether the server handles its last events before a count or after it, and at a high load
one count of five is up to 0.3 million lower than the others. So the least of the counts is a rare one.
"""
make_request_results(name, samples::RequestSamples) =
    [make_median_result(name, samples.times), make_median_result("$name, instructions", samples.instructions)]

# The commands of an agent.

function run_command(folder, arguments...; input = "")
    answer = IOBuffer()
    # The exit code of `test` is 1 when a test fails, and some edits make a test fail.
    run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(arguments))`); stdin = IOBuffer(input), stdout = answer))
    return String(take!(answer))
end

# The newest program of the branch of each store, from the answer to the edit before. A new store has the program 1.
const PROGRAM_NUMBERS = Dict{String,String}()

"Send an edit of the branch `main`. Without `from`, the edit is from the last program."
function send_edit(folder, command, parameters...; input = "", from = get(PROGRAM_NUMBERS, folder, "1"))
    answer = run_command(folder, command, "main", "--from", from, parameters...; input)
    # The answer of a merged edit has the program of the agent first, and then the one of the branch.
    found = match(r"^\{\"program\": (?:\d+, \"merged\": \{\"program\": )?(\d+)", answer)
    found === nothing && error(first(answer, 1000))
    PROGRAM_NUMBERS[folder] = found[1]
    return answer
end

"The edit of row 3 in section 5 of the first plan, with another limit each time."
make_edit(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    else\n        return 0\n    end\nend\n"

"The slots in one list of the answer of `test`."
find_slots(answer, list) = sort!([match[1] for match in eachmatch(r"\"([^\"]*)\"", match(Regex("\"$list\": \\[([^\\]]*)\\]"), answer)[1])])

"A number in the answer of `set` about its tests, such as `compiled_count`."
find_count(answer, name) = parse(Int, match(Regex("\"$name\": (\\d+)"), answer)[1])

"""
Programs with the example in them, and functions until they have `FUNCTION_COUNT`. In the first one, `advance` reaches each function. In the second
one, each more function also reaches `wrap`. In the third one, no more function has to do with `wrap`, and a tenth of them are tests.
"""
function make_large_programs()
    count = FUNCTION_COUNT - 8                                       # the example has 8 functions, and the first one more
    calls(index) = join((" + work_$next(x)" for next in (2index, 2index + 1) if next <= count))
    tree = join("function work_$index(x::Int)\n    return x + $index$(calls(index))\nend\n" for index in 1:count)
    advance = "State(wrap(state.position + state.speed), state.speed)"
    @assert occursin(advance, EXAMPLE)
    reaching = replace(EXAMPLE, advance => "State(wrap(state.position + state.speed + 0 * work_1(1)), state.speed)") * tree
    callers = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n" for index in 1:count)
    test_count = count ÷ 10
    strangers = EXAMPLE * join("function work_$index(x::Int)\n    return x + $index\nend\n" for index in 1:count-test_count) *
                join("function test_work_$index()\n    return work_$index(1) == $(index + 1)\nend\n" for index in 1:test_count)
    return ["`advance` reaches all" => reaching, "all others reach `wrap`" => callers, "no other reaches `wrap`" => strangers]
end

const LARGE_PROGRAMS = make_large_programs()
const REACHING_PROGRAM, CALLERS_PROGRAM = last(LARGE_PROGRAMS[1]), last(LARGE_PROGRAMS[2])
const LABELED_PROGRAMS = ["the example" => EXAMPLE; ["$FUNCTION_COUNT functions, $name" => program for (name, program) in LARGE_PROGRAMS]]

# The groups of measures. Each one gives its results.

"""
Make the edit many times. The results: the time of `set`, which also runs the tests, its instructions, the time of the first edit, and how many
functions compiled and how many tests ran. The server makes the program itself: after a load of a program with 10,000 functions from the store, each edit
of it needs up to 52 % more instructions. In a large program, the largest process of the server is a copy of the first edit that makes machine code.
This number guards the memory of the server. The first edit of a large program makes more than 128 MB of garbage, so its process gives the garbage back
before it makes the copies (`prepare_copies` in `Holder.gl`).
"""
function measure_cycles(label, program)
    with_counted_server(; processor_count = EDIT_PROCESSOR_COUNT) do server
        first_time = @elapsed send_edit(server.folder, "set"; input = program)
        warm_count, counted_count = CYCLE_RUNS
        samples, answer = RequestSamples(), ""
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set"; input = make_edit(1000 + index)), samples, server, index, warm_count)
        end
        # `wrap`, and the two functions with a copy of it: `advance` and `test_wrap`. The same edit does the same work in a large program.
        compiled_count = find_count(answer, "compiled_count")
        compiled_count == 3 || push!(CHECK_FAILURES, "the edit of `wrap` compiles $compiled_count functions, and not 3, $label")
        results = [make_request_results("from the edit to its results, $label", samples);
                   MeasureResult("the first edit with its tests, $label", 1000first_time);
                   MeasureResult("functions that the edit compiles, $label", compiled_count);
                   MeasureResult("tests that the edit runs, $label", find_count(answer, "ran_count"))]
        program === EXAMPLE || push!(results, MeasureResult("the largest process of the server, $label", end_with_largest_memory(server)))
        return results
    end
end

"Run a program in many processes. The results: the memory that each one has alone, the copies of the machine code in all of them, and the code file."
function measure_memory(label, program)
    with_counted_server(; program = program) do server
        programs = [open(`$(joinpath(server.folder, "giulia")) run main 20`) for _ in 1:PROGRAM_COUNT]
        try
            foreach(process -> foreach(_ -> readline(process), 1:5), programs)
            private = [sum(size for (name, size) in read_mapping_sizes(process, "") if startswith(name, "Private_")) for process in programs]
            results = [make_median_result("memory that one of $PROGRAM_COUNT programs has alone, $label", private)]
            program === EXAMPLE && return results                       # its code has one page, which is too small for the next numbers
            code_path = find_code_path(server.folder)
            code = [read_mapping_sizes(process, code_path) for process in programs]
            touched, shares = maximum(sizes -> sizes["Rss"], code), sum(sizes -> sizes["Pss"], code)
            return [results; MeasureResult("copies of the machine code in the memory of the programs, $label", round(shares / touched; digits = 2));
                    MeasureResult("the code file of the store, $label", filesize(code_path));
                    MeasureResult("the memory of the code file that one program touches, $label", touched)]
        finally
            foreach(kill, programs)
            foreach(wait, programs)
        end
    end
end

"The numbers in kB of each mapping of a process whose line in `smaps` ends with a text."
function read_mapping_sizes(process, ending)
    sizes, is_inside = Dict{String,Int}(), false
    for line in eachline("/proc/$(getpid(process))/smaps")
        if occursin(r"^[0-9a-f]+-[0-9a-f]+ ", line)
            is_inside = endswith(line, ending)
        elseif is_inside && endswith(line, " kB")
            name, size = split(line, ':')
            sizes[name] = get(sizes, name, 0) + parse(Int, split(size)[1])
        end
    end
    return sizes
end

"The code file of a store. The server gives each one a number, and `collect` writes the next one."
find_code_path(folder) = isfile(joinpath(folder, "code")) ? joinpath(folder, "code") :
    joinpath(folder, last(sort!(filter(startswith("code-"), readdir(folder)); by = name -> parse(Int, chopprefix(name, "code-")))))

"Make a test fail many times, each time after a program where it passed. The results: the time of `explain`, its instructions, and the time of the first one."
function measure_reports(label, program)
    with_counted_server(; program = program) do server
        samples, first_time = RequestSamples(), 0.0
        warm_count, counted_count = OTHER_RUNS
        function explain()
            answer = run_command(server.folder, "explain", "main", "test_advance()")
            occursin("\"first_difference\": {\"call\": \"wrap(", answer) || push!(CHECK_FAILURES, "a report names another call: $(first(answer, 500))")
        end
        for index in 1:warm_count+counted_count
            send_edit(server.folder, "set"; input = make_edit(1000 + index))
            send_edit(server.folder, "set"; input = make_edit(-index))
            if index == 1
                first_time = 1000 * @elapsed explain()
            else
                measure_run!(explain, samples, server, index, warm_count)
            end
        end
        return [make_request_results("from a failed test to its report, $label", samples); MeasureResult("the first report, $label", first_time)]
    end
end

"Give `wrap` another name many times, in a program of `FUNCTION_COUNT` functions where `CALLER_COUNT` of them call it. A rename must compile nothing and run no test."
function measure_renames()
    get_body(index) = index <= CALLER_COUNT ? "wrap(x) + $index" : "x + $index"
    program = EXAMPLE * join("function work_$index(x::Int)\n    return $(get_body(index))\nend\n" for index in 1:FUNCTION_COUNT-8)
    with_counted_server() do server
        send_edit(server.folder, "set"; input = program)
        names, samples = ["wrap", "wrap_position"], RequestSamples()
        warm_count, counted_count = SMALL_EDIT_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> send_edit(server.folder, "rename", names...), samples, server, index, warm_count)
            reverse!(names)
            answer = run_command(server.folder, "test", "main")
            isempty(find_slots(answer, "compiled")) && isempty(find_slots(answer, "ran")) || push!(CHECK_FAILURES, "a rename compiles or runs a test")
        end
        return make_request_results("a rename of a function with $CALLER_COUNT callers, $FUNCTION_COUNT functions", samples)
    end
end

"""
Give a field another name many times, in a program of `FUNCTION_COUNT` functions where only the run finds the field in `CALLER_COUNT` of them. The answer lists these uses. The old name comes back after each
measure.
"""
function measure_field_renames()
    get_body(index) = index <= CALLER_COUNT ? "item.size + $index" : "$index"
    program = EXAMPLE * "abstract type Item end\nstruct Label <: Item\n    size::Int\nend\nstruct Icon <: Item\n    size::Int\nend\n" *
              join("function read_$index(item::Item)\n    return $(get_body(index))\nend\n" for index in 1:FUNCTION_COUNT-8)
    with_counted_server() do server
        send_edit(server.folder, "set"; input = program)
        samples = RequestSamples()
        warm_count, counted_count = SMALL_EDIT_RUNS
        for index in 1:warm_count+counted_count
            answer = Ref("")
            measure_run!(() -> answer[] = send_edit(server.folder, "rename", "Label.size", "height"), samples, server, index, warm_count)
            listed = count("\"tests\": 0}", answer[]) + parse(Int, something(match(r"\"open_uses\": (\d+)", answer[]), ["0"])[1])
            listed == CALLER_COUNT || push!(CHECK_FAILURES, "the answer to a new name of a field has $listed open uses in place of $CALLER_COUNT")
            send_edit(server.folder, "rename", "Label.height", "size")
        end
        return make_request_results("a rename of a field with $CALLER_COUNT open uses, $FUNCTION_COUNT functions", samples)
    end
end

"Make the edit many times, each time from a program after which another agent made `edit_count` edits."
function measure_late_edits(edit_count)
    with_counted_server(; program = REACHING_PROGRAM) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            from = PROGRAM_NUMBERS[server.folder]
            foreach(number -> send_edit(server.folder, "set"; input = "function work_2(x::Int)\n    return x + $(100index + number)\nend"), 1:edit_count)
            measure_run!(() -> send_edit(server.folder, "set"; input = make_edit(1000 + index), from), samples, server, index, warm_count)
        end
        return make_request_results("from an edit of an older program to its results, $edit_count edits by others", samples)
    end
end

"""
Make the first edit of a branch many times, and then show the whole branch. Each time the branch has the name of a deleted one, whose program is newer than the one of the new branch. A request
that gets no copy of the holder of `main` reads only what an edit needs, and then the `show` reads the rest.
"""
function measure_first_edits()
    with_counted_server(; program = REACHING_PROGRAM) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        function use_branch(index)
            answer = run_command(server.folder, "set", "agent", "--from", PROGRAM_NUMBERS[server.folder]; input = make_edit(1000 + index))
            run_command(server.folder, "show", "agent")
            return answer
        end
        run_command(server.folder, "show", "main", "wrap")
        run_command(server.folder, "branch", "agent", "main")
        use_branch(0)
        for index in 1:warm_count+counted_count
            run_command(server.folder, "delete-branch", "agent")
            run_command(server.folder, "branch", "agent", "main")
            answer = measure_run!(() -> use_branch(index), samples, server, index, warm_count)
            occursin(r"^\{\"program\": .*\"errors\": \[\]", answer) || push!(CHECK_FAILURES, "the first edit of a branch makes no program: $(first(answer, 500))")
        end
        return make_request_results("the first edit and the first `show` of a branch with the name of a deleted one, $FUNCTION_COUNT functions", samples)
    end
end

run_git(folder, arguments...) = run(pipeline(addenv(`git -C $folder $(collect(String, arguments))`, "GIT_AUTHOR_NAME" => "agent", "GIT_AUTHOR_EMAIL" => "agent",
                                                    "GIT_COMMITTER_NAME" => "agent", "GIT_COMMITTER_EMAIL" => "agent"); stdout = devnull))

"""
Save a program after each of many edits, and load each commit into another store. The results: `save`, the first `load` into an empty store, `load` of
one more commit, and `load` of `COMMIT_COUNT` commits in one command, for each commit.
"""
function measure_git()
    with_counted_server(; program = REACHING_PROGRAM) do saver
        with_counted_server() do loader
            files = mktempdir()
            run_git(files, "init", "-q")
            saves, loads, first_load, many_loads = RequestSamples(), RequestSamples(), RequestSamples(), RequestSamples()
            function save_program(samples, index)
                measure_run!(() -> run_command(saver.folder, "save", "main", files), samples, saver, index, 0)
                run_git(files, "add", "-A")
                run_git(files, "commit", "-q", "-m", "edit")
            end
            function load_program(samples, index)
                answer = measure_run!(() -> run_command(loader.folder, "load", files, "main"), samples, loader, index, 0)
                occursin("\"commits\": ", answer) || push!(CHECK_FAILURES, "a load gives no program: $(first(answer, 500))")
            end
            save_program(saves, 0)
            load_program(first_load, 1)
            warm_count, counted_count = LOAD_RUNS
            for index in 1:warm_count+counted_count
                send_edit(saver.folder, "set"; input = make_edit(1000 + index))
                save_program(saves, index - warm_count)
                load_program(loads, index - warm_count)
            end
            foreach(index -> (send_edit(saver.folder, "set"; input = make_edit(2000 + index)); save_program(saves, 0)), 1:COMMIT_COUNT)
            load_program(many_loads, 1)
            get_text(folder) = match(r"\"text\": \"[^\"]*", run_command(folder, "show", "main", "wrap")).match
            get_text(saver.folder) == get_text(loader.folder) || push!(CHECK_FAILURES, "the other store has another program")
            rm(files; recursive = true)
            each_commit = RequestSamples(many_loads.times ./ COMMIT_COUNT, round.(many_loads.instructions ./ COMMIT_COUNT))
            return [make_request_results("`save` after an edit, $FUNCTION_COUNT functions in one file", saves);
                    make_request_results("`load` into an empty store, $FUNCTION_COUNT functions in one file", first_load);
                    make_request_results("`load` of one more commit, $FUNCTION_COUNT functions", loads);
                    make_request_results("`load` of $COMMIT_COUNT commits in one command, for each commit", each_commit)]
        end
    end
end

"""
Load the library of this checkout into an empty store, and bring `startswith` with all that it uses into an empty branch, both many times. Most definitions of the library use many others through open
calls, so these are the edits and the merges with the most uses. A library that grows makes both dearer. Then change one small function in the branch with the library: the price of this edit must not
follow the size of the library. After this, the branch gets a method of `getindex` with a warning in its exact code. Each answer names the callers of this code, and the many uses of `getindex` in the
library must not make this dear.
"""
function measure_library()
    files = mktempdir()
    cp(joinpath(PROJECT, "library"), joinpath(files, "library"))
    run_git(files, "init", "-q")
    run_git(files, "add", "-A")
    run_git(files, "commit", "-q", "-m", "library")
    loads, merges, edits, warned_edits = RequestSamples(), RequestSamples(), RequestSamples(), RequestSamples()
    warm_count, counted_count = LOAD_RUNS
    warned_code = "struct Grid{T}\n    value::T\nend\nfunction Base.getindex(grid::Grid{T}, index::Int)::Int where {T}\n    return grid.value.size + index\nend\nfunction read_grid()\n    return Grid{Int}(1)[2]\nend"
    small_function(number) = "function add_number(x::Int)\n    return x + $number\nend"
    for index in 1:warm_count+counted_count
        with_counted_server() do server
            answer = measure_run!(() -> run_command(server.folder, "load", joinpath(files, "library"), "library"), loads, server, index, warm_count)
            occursin("\"commits\": ", answer) || push!(CHECK_FAILURES, "the library does not load: $(first(answer, 500))")
            number = read_program(answer)
            run_command(server.folder, "branch", "other", "main")
            answer = measure_run!(() -> run_command(server.folder, "merge", "library", "other", "--only", "startswith", "--with-used"), merges, server, index, warm_count)
            occursin("\"with_used\": 0, ", answer) && occursin("\"errors\": []", answer) || push!(CHECK_FAILURES, "`startswith` does not come with all that it uses: $(first(answer, 500))")
            for value in 1:2
                number = read_program(run_command(server.folder, "set", "library", "--from", number; input = small_function(value)))
            end
            answer = measure_run!(() -> run_command(server.folder, "set", "library", "--from", number; input = small_function(3)), edits, server, index, warm_count)
            occursin("\"slot\": \"add_number(Int)\", \"change\": \"changed\"", answer) || push!(CHECK_FAILURES, "the edit of the library does not change one function: $(first(answer, 500))")
            for input in (warned_code, small_function(4), small_function(5))
                number = read_program(run_command(server.folder, "set", "library", "--from", number; input))
            end
            answer = measure_run!(() -> run_command(server.folder, "set", "library", "--from", number; input = small_function(6)), warned_edits, server, index, warm_count)
            occursin("\"warnings\": [{\"slot\": \"read_grid()\", \"line\": 2, ", answer) || push!(CHECK_FAILURES, "the edit of the library does not name the caller with the warning: $(first(answer, 500))")
        end
    end
    rm(files; recursive = true)
    return [make_request_results("`load` of the library into an empty store", loads);
            make_request_results("`merge` of `startswith` of the library with all that it uses into an empty branch", merges);
            make_request_results("`set` of one small function in the branch with the library", edits);
            make_request_results("`set` of one small function in the library with a warning of an exact code", warned_edits)]
end

"Edit 100 functions of the branch `other` from its program with the number, with another text for each index, and return the number of the new program."
function edit_other_branch(server::CountedServer, number, index)
    changed = join("function work_$function_index(x::Int)\n    return x - $(function_index + index)\nend\n" for function_index in 100:199)
    answer = run_command(server.folder, "set", "other", "--from", number; input = changed)
    found = match(r"^\{\"program\": (\d+)", answer)
    found === nothing && error("the edit of the other branch made no program: $(first(answer, 500))")
    return found[1]
end

"Ask each query many times, about a program with another branch that has 100 other definitions. `list` with a text reads the text of each definition."
function measure_queries()
    with_counted_server(; program = CALLERS_PROGRAM) do server
        run_command(server.folder, "branch", "other", "main")
        number = edit_other_branch(server, PROGRAM_NUMBERS[server.folder], 0)
        queries = [("show", "main", "wrap"), ("show", "main", "wrap", "State", "work_1"), ("uses", "main", "wrap"), ("list", "main"),
                   ("list", "main", "--in", "main.gl"), ("list", "main", "position"), ("compare", "main", "other")]
        samples = [RequestSamples() for _ in queries]
        warm_count, counted_count = OTHER_RUNS
        send_edit(server.folder, "set"; input = make_edit(1000))
        for index in 1:warm_count+counted_count
            for (query, query_samples) in zip(queries, samples)
                answer = measure_run!(() -> run_command(server.folder, query...), query_samples, server, index, warm_count)
                occursin("\"error\"", answer) && push!(CHECK_FAILURES, "a query has an error: $(first(answer, 500))")
            end
        end
        # The first request on `main` after an edit of another branch reads what the edit wrote, and the next requests do not. So each run has its own edit.
        late_samples = RequestSamples()
        for index in 1:warm_count+counted_count
            number = edit_other_branch(server, number, index)
            measure_run!(() -> run_command(server.folder, "show", "main", "wrap"), late_samples, server, index, warm_count)
        end
        return [make_request_results("`show main wrap` after an edit of 100 functions of another branch, $FUNCTION_COUNT functions", late_samples);
                [result for (query, query_samples) in zip(queries, samples)
                        for result in make_request_results("`$(join(query, ' '))`, $FUNCTION_COUNT functions", query_samples)]]
    end
end

"Print a program, change one function in its text, and send the whole text back, many times. The results: `set --whole` and `show`."
function measure_whole_texts()
    with_counted_server(; program = CALLERS_PROGRAM) do server
        shows, sets = RequestSamples(), RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            text = measure_run!(() -> run_command(server.folder, "show", "main"), shows, server, index, warm_count)
            changed = replace(text, r"if position < \d+" => "if position < $(1000 + index)"; count = 1)
            answer = measure_run!(() -> send_edit(server.folder, "set", "--whole"; input = changed), sets, server, index, warm_count)
            length(collect(eachmatch(r"\"change\": ", answer))) == 1 || push!(CHECK_FAILURES, "a whole text changes more than one function")
        end
        return [make_request_results("`set --whole` after a change of one function, $FUNCTION_COUNT functions", sets);
                make_request_results("`show` of the whole program, $FUNCTION_COUNT functions", shows)]
    end
end

"Make an edit of a function that no test reaches, many times, in a program where all others reach `wrap`. It checks records, and compiles and runs nothing."
function measure_quiet_edits()
    with_counted_server(; program = CALLERS_PROGRAM) do server
        # Each edit calls another function than the text before it, because an edit that keeps its calls costs only a seventh.
        body(index) = "function work_$(FUNCTION_COUNT ÷ 2 + index)(x::Int)\n    return work_$(FUNCTION_COUNT ÷ 20 + 5 + index % 10)(x) + $index\nend\n"
        samples = RequestSamples()
        warm_count, counted_count = SMALL_EDIT_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> send_edit(server.folder, "set"; input = body(index)), samples, server, index, warm_count)
        end
        return make_request_results("an edit that no test reaches, $FUNCTION_COUNT functions", samples)
    end
end

# The groups of closures in the test of `measure_closures`, and the closures in each group.
const CLOSURE_GROUP_COUNT, CLOSURE_COUNT = 10, 10

"""
A test as the converter makes it from a Julia test with test sets: a closure for each group, and in it a closure for each step. Each step reads a variable of
its group and changes one of the test. `line_count` statements stand before the groups.
"""
function make_closure_test(line_count)
    line(index) = "    count = count + read_value($index)\n"
    step(index) = "        run_step(() -> begin\n            count = count + read_value(base) + $index\n            return base\n        end)\n"
    group(index) = "    run_step(() -> begin\n        base = $index\n$(join(step(place) for place in 1:CLOSURE_COUNT))        return base\n    end)\n"
    return "function test_steps()\n    count = 0\n$(join(line(index) for index in 1:line_count))" *
           "$(join(group(index) for index in 1:CLOSURE_GROUP_COUNT))    return count > 0\nend\n"
end

"""
Add a statement to a test with many closures. The code of the closures stays the same, but the answer about the body of the test changes, so the compiler asks for each
closure again. The check of the test checks each closure in place. The work must grow with the count of the closures and not with its square. The server compiles the
test itself, because an edit of a test that the server read from its store does not show the cost of the new starts of the facts.
"""
function measure_closures()
    helpers = "function run_step(step::Function)::Int\n    return step()\nend\nfunction read_value(value::Int)\n    return value + 1\nend\n"
    with_counted_server() do server
        send_edit(server.folder, "set"; input = helpers * make_closure_test(0))
        samples, answer = RequestSamples(), ""
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set"; input = make_closure_test(index)), samples, server, index, warm_count)
        end
        compiled_count = find_count(answer, "compiled_count")
        compiled_count == 1 || push!(CHECK_FAILURES, "the edit of a test with many closures compiles $compiled_count functions, and not 1")
        find_count(answer, "passed") == 1 || push!(CHECK_FAILURES, "the test with many closures did not pass")
        return make_request_results("a new statement in a test with $(CLOSURE_GROUP_COUNT * (CLOSURE_COUNT + 1)) closures", samples)
    end
end

"The methods of the function that the open calls of a program select."
const OPEN_METHOD_COUNT = 300

"""
A program as an editor in work: `draw` has `OPEN_METHOD_COUNT` methods, each one with an error, and 10 functions call it with values of open types. So each of
these calls can select each method, and no function can run.
"""
function make_open_call_program()
    types(index) = "struct View$index <: View\n    value::Int\nend\nstruct Item$index <: Item\n    value::Int\nend\n"
    method(index) = "function draw(view::View$index, item::Item$index)\n    return view.value + missing_$index\nend\n"
    caller(index) = "function draw_$index(view::View, item::Item)\n    return draw(view, item) + $index\nend\n"
    return "abstract type View end\nabstract type Item end\n" * join(types(index) for index in 0:OPEN_METHOD_COUNT) *
           join(method(index) for index in 1:OPEN_METHOD_COUNT) * join(caller(index) for index in 1:10)
end

"Add a method to `draw`. The server compares each pair of its methods for each open call, and looks for the functions that each error stops."
function measure_open_calls()
    with_counted_server(; program = make_open_call_program()) do server
        method(index) = "function draw(view::View0, item::Item$index)\n    return view.value + missing_0\nend\n"
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> send_edit(server.folder, "set"; input = method(index)), samples, server, index, warm_count)
        end
        return make_request_results("a new method of a function with $OPEN_METHOD_COUNT methods that have an error", samples)
    end
end

# The methods that the open calls of a program can select, in `BUILD_FUNCTION_COUNT` functions with a method for each struct.
const BUILD_METHOD_COUNT, BUILD_FUNCTION_COUNT = 2_000, 10

"A program that makes a value of each second struct of an abstract type, and gives each value to each function in an open call."
function make_many_methods_program()
    type_count = BUILD_METHOD_COUNT ÷ BUILD_FUNCTION_COUNT
    method(index, type) = "function measure_$index(value::Shape$type)::Int\n    return value.size + $(index * type)\nend\n"
    return "abstract type Shape end\n" * join("struct Shape$type <: Shape\n    size::Int\nend\n" for type in 1:type_count) *
           join(method(index, type) for index in 1:BUILD_FUNCTION_COUNT for type in 1:type_count) *
           "function sum_shapes()::Int\n    values = Any[]\n" * join("    push!(values, Shape$type($type))\n" for type in 1:2:type_count) *
           "    sum = 0\n    for value in values\n" * join("        sum = sum + measure_$index(value)::Int\n" for index in 1:BUILD_FUNCTION_COUNT) *
           "    end\n    return sum\nend\n"
end

"""
Build a program without a change, so that the build compiles nothing. The time is that of the search for the methods that an executable needs: the builder must not compare each method with
each type of a value. Then build it after another body of one method: the builder must take the names and the texts of the other functions from the build before.
"""
function measure_open_builds()
    with_counted_server(; program = make_many_methods_program()) do server
        file = joinpath(server.folder, "sum-shapes")
        build() = send_checked(server.folder, "build", "main", "sum_shapes()", file)
        build()
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(build, samples, server, index, warm_count)
        end
        edited = RequestSamples()
        for index in 1:warm_count+counted_count
            send_edit(server.folder, "set"; input = "function measure_1(value::Shape1)::Int\n    return value.size + $(1000 + index)\nend\n")
            measure_run!(build, edited, server, index, warm_count)
        end
        return [make_request_results("a build without an edit, $BUILD_METHOD_COUNT methods behind open calls", samples);
                make_request_results("a build after another body, $BUILD_METHOD_COUNT methods behind open calls", edited)]
    end
end

"The functions that `measure_open_checks` checks in each run."
const OPEN_CALLER_COUNT = 200

"""
Set functions that call each function of `make_many_methods_program` with a value of an open type. Each function has the number of the run in its text, so each run checks them all. The compiler must not
compare the types of each call with each method again.
"""
function measure_open_checks()
    make_callers(run) = join("function add_shape_$index(value)::Int\n    sum = $run\n" * join("    sum = sum + measure_$called(value)::Int\n" for called in 1:BUILD_FUNCTION_COUNT) *
                             "    return sum\nend\n" for index in 1:OPEN_CALLER_COUNT)
    with_counted_server(; program = make_many_methods_program()) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> send_edit(server.folder, "set"; input = make_callers(index)), samples, server, index, warm_count)
        end
        return make_request_results("the check of $OPEN_CALLER_COUNT functions with $BUILD_FUNCTION_COUNT open calls each, $BUILD_METHOD_COUNT methods", samples)
    end
end

"The kinds of items in the program of `measure_first_set`."
const ITEM_KIND_COUNT = 20

"""
A program where the run selects much: for each kind of items, an own `getproperty`, a method of `measure`, a general method, a closure and a struct with a call that stand in a field as values,
and functions that call and read values of open types.
"""
function make_selecting_program()
    group(index) = """
        struct Item$index <: Item
            size::Int
        end
        struct Counter$index
            step::Int
        end
        function (counter::Counter$index)(size)
            return size + counter.step
        end
        function Base.getproperty(item::Item$index, name::Symbol)
            if name === :double
                return 2 * getfield(item, :size)
            end
            return getfield(item, name)
        end
        function measure(item::Item$index)
            return item.size + $index
        end
        function choose_$index(value::T) where {T}
            return value
        end
        function hold_$index()
            return Any[Holder(choose_$index), Holder(Counter$index($index)), Holder(size -> choose_$index(size) + $index)]
        end
        function use_$index(holder::Holder, item)
            return holder.action(measure(item)) == item.double
        end
        """
    return "abstract type Item end\nstruct Holder\n    action::Any\nend\n" * join(group(index) for index in 1:ITEM_KIND_COUNT)
end

"""
The answers that the first edit of a program writes into its store. An answer that only a run needs makes each check of a large program longer, and no test sees it. The count does not
depend on the machine.
"""
function measure_first_set()
    with_counted_server() do server
        answer = send_edit(server.folder, "set"; input = make_selecting_program())
        occursin("\"errors\": []", answer) || push!(CHECK_FAILURES, "the program where the run selects much has an error")
        return [MeasureResult("answers that the first edit writes, a program where the run selects much", count_states(server.folder))]
    end
end

"The types of the program of `measure_test_after_start`."
const CALLED_TYPE_COUNT = 200

"""
Add a test that calls a type which only the run knows, as the first request after a start of the server. The plan of such a test asks for the constructors of each type that the test has as a value.
The store has these answers from the test before it, so the server computes only what the new test needs. Each run has a server of its own.
"""
function measure_test_after_start()
    types = join(("Item$index" for index in 1:CALLED_TYPE_COUNT), ", ")
    test(name) = "function test_$name()\n    types = Any[$types]\n    return make_item(types[1], [1, 2]) isa Item1{Int}\nend\n"
    # The check of the program asks for no code of a constructor with a type parameter. Only the plan of a test does.
    make_type(index) = """
        struct Item$index{T}
            items::Vector{T}
            count::Int
            function Item$index{T}(items::Vector{T}) where {T}
                count = 0
                for place in 1:length(items)
                    if items[place] == items[1] && place > $index
                        count = count + $index
                    elseif place % 2 == 0
                        count = count - place
                    end
                end
                return new(items, count)
            end
        end
        function Item$index(items::Vector{T}) where {T}
            return Item$index{T}(items)
        end
        """
    program = join(make_type(index) for index in 1:CALLED_TYPE_COUNT) *
              "function make_item(type, value)\n    return type(value)\nend\n" * test("before")
    samples = RequestSamples()
    for _ in 1:(IS_EXACT ? 1 : 5)
        with_counted_server(; program) do server
            IS_EXACT && wait_until_quiet!(server)
            answer = measure_request!(() -> send_edit(server.folder, "set"; input = test("after")), samples, server)
            occursin("\"passed\": 2, ", answer) || push!(CHECK_FAILURES, "a test after a start of the server did not pass: $(last(answer, 500))")
        end
    end
    return make_request_results("a new test that calls one of $CALLED_TYPE_COUNT types, after a start of the server", samples)
end

"The answers of all checks in the store of a folder."
function count_states(folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        return only(only(Giulia.run_query!(database, "SELECT COUNT(*) FROM states")))
    finally
        Giulia.close_database!(database)
    end
end

"The functions of a ring."
const RING_SIZE = 300

"""
A ring of functions without a written result type: each one calls the next one and two others, so each question about a result type waits for itself. Each function
has the number of the run in its text, so each run checks the whole ring.
"""
function make_ring(run)
    name(index) = "turn_$(mod(index, RING_SIZE))"
    calls(index) = join("    value_$place = $(name(called))(depth - 1)\n" for (place, called) in enumerate((index + 1, 7 * index + 3, 11 * index + 5)))
    return join("function $(name(index))(depth)\n    if depth < 1\n        return $run\n    end\n$(calls(index))    return value_1\nend\n" for index in 0:RING_SIZE-1)
end

"Set a ring of functions. The work must grow with one walk over the ring, and not with one for each search that runs inside a computation."
function measure_ring()
    with_counted_server() do server
        samples, answer = RequestSamples(), ""
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set"; input = make_ring(index)), samples, server, index, warm_count)
        end
        # The answer has room for the texts of some errors only, and gives the count of the others.
        shown, left_out = count("none of them has a written result type", answer), match(r"\"left_out\": \{[^}]*\"errors\": (\d+)\}", answer)
        shown + (left_out === nothing ? 0 : parse(Int, left_out[1])) == RING_SIZE || push!(CHECK_FAILURES, "a function of the ring has no error")
        return make_request_results("a ring of $RING_SIZE functions without written result types", samples)
    end
end

"The functions that one error stops."
const STOPPED_COUNT = 2000

"""
A program as an editor in the middle of a change: `wait_for` has an error, each of the 20 methods of `read_cell` calls it, and `STOPPED_COUNT` functions call `read_cell` with a value of an open type and one
function before them. All have written result types, so no other function has an error, and each one can not run.
"""
function make_stopped_program()
    cell(index) = "struct Cell$index <: Cell\n    value::Int\nend\nfunction read_cell(cell::Cell$index)::Int\n    return wait_for(cell.value)\nend\n"
    caller(index) = "function draw_$index(cell::Cell)::Int\n    return read_cell(cell) + $(index == 1 ? "1" : "draw_$(index ÷ 2)(cell)")\nend\n"
    test(index) = "function test_draw_$index()\n    return draw_$index(Cell1(1)) == 1\nend\n"
    return "abstract type Cell end\nfunction wait_for(value::Int)::Int\n    return missing_value\nend\n" * join(cell(index) for index in 1:20) * join(caller(index) for index in 1:STOPPED_COUNT) *
           join(test(index) for index in 1:10)
end

"Give one of the stopped functions a new body, and ask for the tests again. Both answers name what can not run, and the second request changed nothing."
function measure_stopped_functions()
    with_counted_server(; program = make_stopped_program()) do server
        edits, tests, answer = RequestSamples(), RequestSamples(), ""
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            input = "function draw_$STOPPED_COUNT(cell::Cell)::Int\n    return read_cell(cell) + $index\nend\n"
            answer = measure_run!(() -> send_edit(server.folder, "set"; input), edits, server, index, warm_count)
            measure_run!(() -> send_command(server.folder, "test", "main"), tests, server, index, warm_count)
        end
        # The 20 methods, the callers and the tests.
        blocked_count = find_count(answer, "blocked_count")
        blocked_count == STOPPED_COUNT + 30 || push!(CHECK_FAILURES, "one error stops $blocked_count functions, and not $(STOPPED_COUNT + 30)")
        return [make_request_results("an edit beside an error that stops $STOPPED_COUNT functions", edits); make_request_results("the tests with no change and an error that stops $STOPPED_COUNT functions", tests)]
    end
end

"The functions that read a property of an open type."
const OPEN_USE_COUNT = 1000

"The structs with an own `getproperty`."
const OWN_PROPERTY_COUNT = 100

"""
A program as an editor, whose documents say with an own `getproperty` what their fields give: `OWN_PROPERTY_COUNT` structs with type parameters have one, and `OPEN_USE_COUNT` functions read a property of a value of one of 10
abstract types. No own method can take a value of these types.
"""
function make_open_property_program()
    field(index) = "    part_$index::Vector{Union{Nothing,T}}\n"
    document(index) = "struct Document$index{T} <: Document\n$(join(field(place) for place in 1:10))end\n"
    method(index) = "function Base.getproperty(document::Document$index, name::Symbol)\n    return getfield(document, name)\nend\n"
    item(index) = "abstract type Item$index end\nstruct Label$index <: Item$index\n    size::Int\nend\n"
    use(index) = "function read_$index(item::Item$(index % 10))\n    return item.size === $index\nend\n"
    return "abstract type Document end\n" * join(document(index) for index in 0:OWN_PROPERTY_COUNT) * join(method(index) for index in 1:OWN_PROPERTY_COUNT) * join(item(index) for index in 0:9) *
           join(use(index) for index in 1:OPEN_USE_COUNT)
end

"Change which struct has an own `getproperty`, many times. The answer about each open use stays, so no function with such a use is checked again."
function measure_open_properties()
    with_counted_server(; program = make_open_property_program()) do server
        # Each edit adds a method that no program before it had.
        method(index) = "struct Page$index{T} <: Document\n    part::T\nend\nfunction Base.getproperty(page::Page$index, name::Symbol)\n    return getfield(page, name)\nend\n"
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set"; input = method(index)), samples, server, index, warm_count)
            occursin("\"errors\": []", answer) || push!(CHECK_FAILURES, "an own `getproperty` has an error: $(first(answer, 500))")
        end
        return make_request_results("a new own `getproperty` beside $OPEN_USE_COUNT open uses that it can not take", samples)
    end
end

"The structs of the program of `measure_field_names`, each with a name of its own for its field."
const FIELD_NAME_COUNT = 100

"Ask for the report of a failed test whose run reads each field by its name in a value of an open type. The work must not grow with the names times the types of the run."
function measure_field_names()
    item(index) = "struct Item$index\n    part_$index::Int\nend\nfunction read_$index(value)\n    return value.part_$index\nend\n"
    calls = join(("read_$index(Item$index(1))::Int" for index in 1:FIELD_NAME_COUNT), " + ")
    with_counted_server(; program = join(item(index) for index in 1:FIELD_NAME_COUNT) * "function test_items()\n    return $calls == $FIELD_NAME_COUNT\nend\n") do server
        edit = send_edit(server.folder, "set"; input = "function read_1(value)\n    return value.part_1 + 1\nend\n")
        occursin("\"errors\": []", edit) || push!(CHECK_FAILURES, "the edit of a function that reads a field has an error: $(first(edit, 500))")
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> run_command(server.folder, "explain", "main", "test_items()"), samples, server, index, warm_count)
            occursin("\"call\": \"read_1(Item1(1))\"", answer) || push!(CHECK_FAILURES, "the report names another call: $(first(answer, 500))")
        end
        return make_request_results("the report of a failed test with $FIELD_NAME_COUNT names of fields in $FIELD_NAME_COUNT types", samples)
    end
end

"The own methods of `getproperty` in the program of `measure_listed_callers`, and the functions that read a property."
const LISTED_METHOD_COUNT = 400

"""
Give each own `getproperty` of a program another result type, and ask for the whole answer, which names the callers of each method before and after the edit. The callers of all these methods read the
methods of one name, so the work must not grow with the methods times the callers.
"""
function measure_listed_callers()
    item(index) = "struct Item$index\n    size::Int\nend\nfunction read_$index(item::Item$index)\n    return item.size\nend\n"
    make_methods(type, value) = join("function Base.getproperty(item::Item$index, name::Symbol)::$type\n    return $value\nend\n" for index in 1:LISTED_METHOD_COUNT)
    texts = [make_methods("Any", "getfield(item, name)"), make_methods("Int", "getfield(item, name)::Int")]
    with_counted_server(; program = join(item(index) for index in 1:LISTED_METHOD_COUNT) * texts[1]) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set", "--all"; input = texts[1+index%2]), samples, server, index, warm_count)
            count("\"callers\": [\"read_", answer) == LISTED_METHOD_COUNT || push!(CHECK_FAILURES, "the answer does not name the caller of each `getproperty`: $(first(answer, 500))")
        end
        return make_request_results("the whole answer about $LISTED_METHOD_COUNT own methods of `getproperty` with a new result type", samples)
    end
end

"The tests of the program of `measure_kept_tests`. Each one makes types that no text of the program names, and reads the clock of the system."
const KEPT_TEST_COUNT = 200

"Add a function that no test reaches. The server then only finds the kept result of each test, so the work must not grow with the runs of the tests."
function measure_kept_tests()
    program = """
        struct Box{T}
            value::T
        end
        function wrap(value::T) where {T}
            return Box{T}(value)
        end
        function find_number(index::Int)::Any
            return index
        end
        function describe(value)
            return 1
        end
        """
    test(index) = """
        function test_kept_$index()
            declares(outside_effect)
            boxes::Any = [wrap(wrap((find_number($index), "a")))]
            return describe(boxes) + describe(boxes[1]) == 2 && time() > 0.0
        end
        """
    with_counted_server(; program = program * join(test(index) for index in 1:KEPT_TEST_COUNT)) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> send_edit(server.folder, "set"; input = "function get_other_$index()\n    return $index\nend\n"), samples, server, index, warm_count)
            occursin("\"passed\": $KEPT_TEST_COUNT, \"can_be_old_count\": $KEPT_TEST_COUNT, ", answer) && find_count(answer, "ran_count") == 0 ||
                push!(CHECK_FAILURES, "an edit that no test reaches ran a test: $(last(answer, 500))")
        end
        return make_request_results("a new function that none of $KEPT_TEST_COUNT tests with made types and the clock of the system reaches", samples)
    end
end

"""
Run the test that reaches each function again and again. It has a kept result. The first request leaves the answers of its plan in the holder, so the requests that count find each of them there.
"""
function measure_repeated_tests()
    with_counted_server(; program = REACHING_PROGRAM) do server
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            answer = measure_run!(() -> run_command(server.folder, "test", "main", "test_advance", "--again"), samples, server, index, warm_count)
            occursin("\"passed\": 1, ", answer) && occursin("\"ran\": [\"test_advance()\"]", answer) || push!(CHECK_FAILURES, "a repeated test did not run: $(last(answer, 500))")
        end
        return make_request_results("a repeated test that reaches $FUNCTION_COUNT functions", samples)
    end
end

"""
The memory in kB that a process has alone, from `smaps_rollup`: the clean pages of files, which the system can drop, and the other pages. A page of a
library that no other process maps counts as clean memory of this process alone.
"""
function read_private_sizes(process_id)
    summary = read("/proc/$process_id/smaps_rollup", String)
    read_size(name) = parse(Int, match(Regex("$name: +(\\d+) kB"), summary)[1])
    return read_size("Private_Clean"), read_size("Private_Dirty")
end

"Stop a process with `SIGSTOP`. Return false when it ended before it could stop."
function stop_process(process_id)
    ccall(:kill, Cint, (Cint, Cint), process_id, SIGNAL_STOP)
    while true
        status = try read("/proc/$process_id/stat", String) catch; return false end
        name_end = findlast(')', status)
        name_end === nothing && return false
        state = split(status[name_end+2:end])[1]
        state in ("T", "t") && return true
        state in ("Z", "X") && return false
    end
end

"""
Send edits until a process under the server that `is_target` takes is seen at work, and return the memory that it has alone at the first look, in kB.
The process stops for the look, and then goes on.
"""
function measure_first_look(is_target, server_process, edit)
    for index in 1:20
        request = @async edit(index)
        while !istaskdone(request)
            for process in list_process_tree(server_process)
                if is_target(process) && stop_process(process.id)
                    size = try sum(read_private_sizes(process.id)) catch; 0 end
                    ccall(:kill, Cint, (Cint, Cint), process.id, SIGNAL_CONTINUE)
                    wait(request)
                    size > 0 && return size
                end
            end
            yield()
        end
    end
    return 0
end

"""
The memory in kB that the server and the processes that it keeps between two requests have alone: its keeper and the holder of each branch. The
other memory first, then the clean pages of files.
"""
function read_kept_sizes(server_process)
    sleep(1)
    processes = [server_process; [process.id for process in list_process_tree(server_process)]]
    # A request that answered can end between the list and the read.
    sizes = [try read_private_sizes(process) catch; (0, 0) end for process in processes]
    return sum(last, sizes), sum(first, sizes)
end

"""
The memory of a server: the other memory and the clean memory that the server, its keeper and its holder have alone between two requests, with the
example and with `FUNCTION_COUNT` functions, and the memory that one more compile process and one more process of the tests have alone at the
first look, in kB.
"""
function measure_server_memory()
    with_counted_server() do server
        send_edit(server.folder, "set"; input = EXAMPLE)
        foreach(index -> send_edit(server.folder, "set"; input = make_edit(1000 + index)), 1:5)
        server_process = get_server_process(server)
        dirty, clean = read_kept_sizes(server_process)
        # A compile process is a copy of a request, which is a copy of the holder. Each edit has a new limit, so it compiles `wrap` and runs the tests again.
        limit = Ref(2000)
        edit(_) = send_edit(server.folder, "set"; input = make_edit(limit[] += 1))
        compiler = measure_first_look(process -> process.depth == 3 && !contains(process.command, "run-tests"), server_process, edit)
        tests = measure_first_look(process -> contains(process.command, "run-tests"), server_process, edit)
        send_edit(server.folder, "set"; input = REACHING_PROGRAM)
        foreach(index -> send_edit(server.folder, "set"; input = make_edit(3000 + index)), 1:5)
        large_dirty, large_clean = read_kept_sizes(server_process)
        return [MeasureResult("memory that the server, its keeper and its holder have alone between two requests, the example", dirty),
                MeasureResult("clean pages of files that only these processes map, the example", clean),
                MeasureResult("memory that the server, its keeper and its holder have alone between two requests, $FUNCTION_COUNT functions", large_dirty),
                MeasureResult("clean pages of files that only these processes map, $FUNCTION_COUNT functions", large_clean),
                MeasureResult("memory that one more compile process has alone at the first look", compiler),
                MeasureResult("memory that one more process of the tests has alone at the first look", tests)]
    end
end

"The times in ms of runs of a file without arguments, from the start of its process to its end."
function measure_process_times(path, count)
    times = Float64[]
    process, status = Ref{Cint}(0), Ref{Cint}(0)
    GC.@preserve path begin
        arguments, environment = Ptr{UInt8}[pointer(path), C_NULL], Ptr{UInt8}[C_NULL]
        for _ in 1:count
            start = time_ns()
            failure = ccall(:posix_spawn, Cint, (Ref{Cint}, Cstring, Ptr{Cvoid}, Ptr{Cvoid}, Ptr{Ptr{UInt8}}, Ptr{Ptr{UInt8}}),
                            process, path, C_NULL, C_NULL, arguments, environment)
            failure == 0 || error("posix_spawn gave $failure")
            ccall(:waitpid, Cint, (Cint, Ref{Cint}, Cint), process[], status, 0) == process[] || error("waitpid failed")
            push!(times, (time_ns() - start) / 1e6)
            status[] == 0 || error("$path ended with the status $(status[])")
        end
    end
    return times
end

"""
The bytes of the machine code in an executable: the seventh of the nine numbers of its list. The last 16 bytes of the file are the place of the list
and the mark `giulia:1` (`runtime/Executable.c`).
"""
function read_code_size(path)
    open(path) do file
        seek(file, filesize(path) - 16)
        place = read(file, Int64)
        String(read(file, 8)) == "giulia:1" || error("$path has no program")
        seek(file, place + 6 * 8)
        return read(file, Int64)
    end
end

"The bytes of the small run process that `giulia` carries: from the name `executable_run_process` to `executable_run_process_end`."
function read_run_process_size(path)
    places = Dict(String(words[3]) => parse(Int, words[1]; base = 16) for words in split.(eachline(`nm $path`)) if length(words) == 3)
    return places["executable_run_process_end"] - places["executable_run_process"]
end

"The highest minor version of the C library 2 that a file needs."
find_highest_glibc(path) = maximum(VersionNumber(found[1]) for found in eachmatch(r"GLIBC_(\d+\.\d+(?:\.\d+)?)", read(`objdump -T $path`, String))).minor

"Send a command, and stop when it fails. The first build of the compiler needs more than 30 s on a machine with other work."
function send_checked(folder, arguments...; input = "")
    code, answer = send_request(folder, collect(String, arguments), input, 600)
    code == 0 || error("the command $(join(arguments, ' ')) failed: $(first(answer, 2000))")
    return answer
end

"The number of the program of a branch, as `show` gives it."
read_branch_program(folder, branch) = something(match(r"^# program (\d+)", last(send_request(folder, ["show", branch]))), ("0",))[1]

read_program(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])
read_compiled(answer) = parse(Int, match(r"\"compiled\": (\d+)", answer)[1])

# The instances: the limits of `plan/done/the-tools-of-an-agent-are-functions.md`.

"Send code to an instance, and return the answer. A request that does not pass does not measure what it must."
function evaluate_code(folder, instance, code)
    answer = run_command(folder, "evaluate", instance, "-", "--time", "600"; input = code)
    occursin("\"outcome\": \"passed\"", answer) || push!(CHECK_FAILURES, "a request does not pass: $(first(answer, 500))")
    return answer
end

const ROWS_PROGRAM = """
    function make_rows(count::Int)
        rows = Vector{Int}[]
        for index in 1:count
            row = Int[]
            for place in 1:131072
                push!(row, place)
            end
            push!(rows, row)
        end
        return rows
    end
    """

"Ask an instance whose variable `rows` holds `megabytes` MB many times for a new expression, which compiles."
function measure_instance_requests(megabytes)
    with_counted_server() do server
        send_edit(server.folder, "set"; input = ROWS_PROGRAM)
        run_command(server.folder, "start", "main", "work")
        evaluate_code(server.folder, "work", "rows = make_rows($megabytes)")
        samples = RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> evaluate_code(server.folder, "work", "length(rows) + $index"), samples, server, index, warm_count)
        end
        return make_request_results("`evaluate` of a new expression in an instance with $megabytes MB", samples)
    end
end

"Start many instances, one after the other. The result: the memory in kB that each one has alone after its start."
function measure_instance_memory()
    with_counted_server() do server
        send_edit(server.folder, "set"; input = EXAMPLE)
        sizes = map(1:sum(OTHER_RUNS)) do index
            answer = run_command(server.folder, "start", "main", "i$index")
            size = sum(read_private_sizes(parse(Int, match(r"\"process\": (\d+)", answer)[1])))
            run_command(server.folder, "stop", "i$index")
            return size
        end
        return make_median_result("memory that a new instance has alone", sizes)
    end
end

const WORK_COUNT = 100
make_work_text(index, limit) = "function work_$index(x::Int)\n    return x + $(index + limit)\nend\n"

# `WORK_COUNT` functions, a test that calls each one, and the function that gives the text of one of them with a limit, as `make_work_text` does.
const WORK_PROGRAM = EXAMPLE * join(make_work_text(index, 0) for index in 1:WORK_COUNT) *
                     "function test_works()\n    return $(join(("work_$index(0)" for index in 1:WORK_COUNT), " + ")) > 0\nend\n" *
                     read(joinpath(PROJECT, "compiler", "Text.gl"), String) * """
                     function make_work_text(index::Int, limit::Int)
                         return combine_texts(["function work_", make_number_text(index), "(x::Int)\\n    return x + ", make_number_text(index + limit), "\\nend\\n"])
                     end
                     """

"""
Edit `WORK_COUNT` functions many times: by code in an instance, and by `set` with the same texts. Each edit gives each function a new limit, so each one
compiles and runs the test. The results: both edits, and how much longer the edit by code takes.
"""
function measure_code_edits()
    with_counted_server() do server
        send_edit(server.folder, "set"; input = WORK_PROGRAM)
        run_command(server.folder, "start", "main", "work")
        by_code, by_set = RequestSamples(), RequestSamples()
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            code = "for index in 1:$WORK_COUNT\n    set_text!(program, make_work_text(index, $(2index)))\nend\n"
            answer = measure_run!(() -> run_command(server.folder, "evaluate", "work", "-"; input = code), by_code, server, index, warm_count)
            found = match(r"\"edit\": \{\"program\": (\d+)", answer)
            found === nothing && error("an edit by code did not take effect: $(first(answer, 500))")
            texts = join(make_work_text(work, 2index + 1) for work in 1:WORK_COUNT)
            measure_run!(() -> send_edit(server.folder, "set"; input = texts, from = found[1]), by_set, server, index, warm_count)
            run_command(server.folder, "update", "work")
        end
        name = "an edit of $WORK_COUNT definitions by code"
        return [make_request_results(name, by_code); make_request_results("`set` with the same $WORK_COUNT texts", by_set);
                MeasureResult("$name, more than `set` with the same texts", round(median(by_code.times) - median(by_set.times); digits = 1))]
    end
end

const FIXED_COMMIT = "2bb1785"

"The source of the compiler in a commit as one text, in the order that this commit gives its files."
function read_compiler_source(commit)
    read_committed(path) = read(`git -C $PROJECT show $commit:$path`, String)
    files = match(r"const FILES = \[(.*?)\]"s, read_committed("src/CompilerInJulia.jl"))[1]
    # The ending of a file can be another one in this commit.
    paths = readlines(`git -C $PROJECT ls-tree --name-only $commit compiler/`)
    return join((read_committed(only(filter(startswith("compiler/$(found[1])."), paths))) for found in eachmatch(r"\"(\w+)\"", files)), "\n")
end

"""
The measures of the executables: the size and the start of a file that only gives a number, the first build of the compiler, a build after an edit,
the compiler as a file, and the highest version of the C library.
"""
function measure_executables()
    with_counted_server() do server
        folder = server.folder
        results = MeasureResult[]
        send_checked(folder, "branch", "zero", "main")
        first(send_command(folder, "set", "zero"; input = "function give_zero()::Int\n    return 0\nend\n")) == 0 || error("the set of give_zero failed")
        zero = joinpath(folder, "zero")
        send_checked(folder, "build", "zero", "give_zero()", zero)
        push!(results, MeasureResult("the size of a file that only gives a number", filesize(zero)))
        push!(results, make_median_result("from the start to the end of this file", measure_process_times(zero, PROCESS_RUNS)))
        zero_counts = last(count_command(`$zero`; has_fixed_addresses = IS_EXACT))
        push!(results, MeasureResult("from the start to the end of this file, instructions", zero_counts["instructions"]))
        # The rows of the programs have only the memory that their work adds, so this row shows the memory that each executable takes at its start.
        push!(results, MeasureResult("the largest memory of this file", zero_counts["largest_kB"]))

        # The first build of the compiler, in a store with no code for it. The processor time of the server and its processes in this time, divided
        # by this time, says how many cores the build uses. The row has the cores of this process that it leaves unused, so a smaller value is better.
        first_set, first_build = RequestSamples(), RequestSamples()
        from = read_branch_program(folder, "main")
        before = read_counts!(server)
        program = read_program(measure_request!(() -> send_checked(folder, "set", "main", "--from", from; input = make_store_text()), first_set, server))
        compiler = joinpath(folder, "compile")
        answer = measure_request!(() -> send_checked(folder, "build", "main", START, compiler), first_build, server)
        after = read_counts!(server)
        both = RequestSamples(first_set.times .+ first_build.times, first_set.instructions .+ first_build.instructions)
        append!(results, make_request_results("the first build of the compiler, `set` and `build`", both))
        cores = (after["processor_ns"] - before["processor_ns"]) / (after["time_ns"] - before["time_ns"])
        push!(results, MeasureResult("cores that the first build of the compiler leaves unused", round(PROCESSOR_COUNT - cores; digits = 2)))
        push!(results, MeasureResult("functions that the first build of the compiler compiles", read_compiled(answer)))
        push!(results, MeasureResult("the size of the compiler as a file", filesize(compiler)))
        push!(results, MeasureResult("the machine code of the compiler as a file", read_code_size(compiler)))

        # A build after an edit of one function that the start function reaches, and a build without an edit.
        kept, edits, builds, compiled = RequestSamples(), RequestSamples(), RequestSamples(), Float64[]
        warm_count, counted_count = OTHER_RUNS
        for index in 1:warm_count+counted_count
            measure_run!(() -> send_checked(folder, "build", "main", START, compiler), kept, server, index, warm_count)
            message = "can not open the file, edit $index"
            set() = send_checked(folder, "set", "main", "--from", string(program); input = make_read_function(message))
            program = read_program(measure_run!(set, edits, server, index, warm_count))
            answer = measure_run!(() -> send_checked(folder, "build", "main", START, compiler), builds, server, index, warm_count)
            index > warm_count && push!(compiled, read_compiled(answer))
        end
        append!(results, make_request_results("a build after an edit of one function", builds))
        push!(results, make_median_result("functions that a build after an edit of one function compiles", compiled))
        append!(results, make_request_results("the `set` of this edit", edits))
        append!(results, make_request_results("a build without an edit", kept))

        # The compiler as a file compiles its own source, and gives the same bytes as the code of the tests.
        input = joinpath(folder, "compiler.gl")
        write(input, CompilerInJulia.SOURCE)
        output, counts = count_command(`$compiler $input`; has_fixed_addresses = IS_EXACT)
        push!(results, MeasureResult("the compiler as a file compiles its source, instructions", counts["instructions"]))
        push!(results, MeasureResult("the compiler as a file compiles its source, largest memory", counts["largest_kB"]))
        # Its own source grows with each feature, so the source of one commit shows the cost of the compiler alone.
        fixed_input = joinpath(folder, "fixed.gl")
        write(fixed_input, read_compiler_source(FIXED_COMMIT))
        fixed_counts = last(count_command(`$compiler $fixed_input`; has_fixed_addresses = IS_EXACT))
        push!(results, MeasureResult("the compiler as a file compiles its source of $FIXED_COMMIT, instructions", fixed_counts["instructions"]))
        # A value that the compiler keeps, and that does not lie beside its tables, makes the arena of a computation join the common memory. The answers stay right, so only this number shows it.
        report = joinpath(folder, "report")
        read(addenv(`$compiler $fixed_input`, "GIULIA_SEARCH_REPORT" => report))
        blocks, joins = parse.(Int, match(r" blocks (\d+) joins (\d+) ", read(report, String)).captures)
        blocks > 1000 || push!(CHECK_FAILURES, "the compiler as a file ran $blocks blocks with an arena, and not one for each large computation")
        push!(results, MeasureResult("the compiler as a file compiles its source of $FIXED_COMMIT, arenas that join", joins))
        # The comparison `compiler` of the folder `comparison` and the program `CompilerRounds` compare the compiler as an executable with stock Julia. So an
        # exact run leaves out this check, whose compile takes 12 s in this process and stops the other parts.
        if !IS_EXACT
            compiled_program = compile_program(CompilerInJulia.SOURCE * COMPILE_TEXT)
            expected = only(run_calls(compiled_program, [("compile_text", CompilerInJulia.SOURCE)]; memory_limit = 2^32))
            expected.outcome == Giulia.passed || error("the code of the tests gave $(expected.outcome): $(expected.text)")
            output == expected.text || push!(CHECK_FAILURES, "the compiler as a file gives other bytes than the code of the tests")
            file_times, test_times = Float64[], Float64[]
            for _ in 1:30
                push!(file_times, 1000 * @elapsed read(`$compiler $input`))
                push!(test_times, 1000 * @elapsed run_calls(compiled_program, [("compile_text", CompilerInJulia.SOURCE)]; memory_limit = 2^32))
            end
            push!(results, make_median_result("the compiler as a file compiles its source", file_times))
            push!(results, MeasureResult("the compiler as a file, against the code of the tests", round(median(file_times) / median(test_times); digits = 3)))
        end
        push!(results, MeasureResult("the highest minor version of the C library 2 that `giulia` needs", find_highest_glibc(get_runtime_path())))
        send_checked(folder, "build", "zero", "give_zero()", zero, "--small")
        push!(results, MeasureResult("the size of a file that only gives a number, with `--small`", filesize(zero)))
        return results
    end
end

"""
The time in ms of the longest search for free memory in a run of an executable, from the report that it writes at its end: the median of 3 runs,
because the other work of the machine can make one search longer. A run without a search gives 0.
"""
function measure_longest_search(command::Cmd)
    times = map(1:3) do _
        path = tempname()
        run(pipeline(addenv(command, "GIULIA_SEARCH_REPORT" => path); stdout = devnull))
        report = match(r"^searches (\d+) longest_ns (\d+) threads \d+\n$", read(path, String))
        rm(path)
        return parse(Int, report[2]) / 1e6
    end
    return round(median(times); digits = 2)
end

"A memory below 1,024 kB counts as 1,024 kB in a comparison of the two systems, so a work without values gives the ratio 1."
compute_memory_ratio(giulia, julia) = round(max(giulia, 1024) / max(julia, 1024); digits = 3)

"""
The programs of the measure (section 6 of the plan). The cost of a round in instructions and in processor time, and the memory of the work: the
largest memory of a run with R rounds, less that of a run with no round. An exact run measures Giulia with one run at each count. A run of the
times measures both systems with 5 runs at each count, compares the two, and measures the longest search for free memory of a run with R rounds.
It also checks that a round of Giulia does the same work at each count, with one run at R, 2R and 4R with fixed addresses. A program with a version in C has
the processor time of a round in C too. The lines of a program that prints them go to `/dev/null` in each counted run.
"""
function measure_programs(programs)
    folder = mktempdir()
    try
        paths = build_measure_programs(folder, programs)
        return reduce(vcat, asyncmap(program -> measure_program(paths[program.file], program), programs; ntasks = IS_EXACT ? 3 : 1))
    finally
        rm(folder; recursive = true, force = true)
    end
end

function measure_program(path, program)
    run_count = IS_EXACT ? 1 : 5
    results = MeasureResult[]
    name, rounds = get_program_name(program), program.round_count
    make_command(count) = make_giulia_command(path, program, count)
    options = (has_fixed_addresses = IS_EXACT, keeps_output = !program.prints_lines)
    # `MeasureProgramTest` compares the small programs with stock Julia, but not the compiler, whose build costs too much for a test.
    julia_text = IS_EXACT && program.is_compiler ? @async(readchomp(make_julia_command([(program, 1)]))) : nothing
    giulia = asyncmap(count -> count_program_runs(make_command, count, run_count; options...), [0, rounds, 2rounds]; ntasks = IS_EXACT && program.is_compiler ? 3 : 1)
    all(runs -> allequal(runs.outputs), giulia) || push!(CHECK_FAILURES, "$name: two runs of one count write two numbers")
    giulia_instructions = round(compute_round_cost(giulia[2], giulia[3], :instructions, rounds))
    giulia_memory = max(0, giulia[2].largest_kB - giulia[1].largest_kB)
    push!(results, MeasureResult("$name: the size of its file", filesize(path)))
    push!(results, MeasureResult("$name: instructions of a round in Giulia", giulia_instructions))
    push!(results, MeasureResult("$name: memory of the work in Giulia", giulia_memory))
    julia_text === nothing || readchomp(make_command(1)) == fetch(julia_text) || push!(CHECK_FAILURES, "$name: Giulia and Julia write other numbers")
    IS_EXACT && return results
    push!(results, MeasureResult("$name: longest search for free memory", measure_longest_search(make_command(rounds))))
    single, double, quadruple = [count_program_runs(make_command, count, 1; options..., has_fixed_addresses = true) for count in (rounds, 2rounds, 4rounds)]
    first_cost = compute_round_cost(single, double, :instructions, rounds)
    later_cost = compute_round_cost(double, quadruple, :instructions, 2rounds)
    # A round of the compiler makes about 300 MB of values in R = 3 rounds, so one search for free memory more or less in a run moves
    # the cost of its round by about 1.3 %.
    rule_step = MeasureStep(program.is_compiler ? 2 : 0.5, 0)
    is_within_step(rule_step, first_cost, later_cost) ||
        push!(CHECK_FAILURES, "$name: a round of Giulia has $(format_value(first_cost)) instructions from R to 2R and " *
                              "$(format_value(later_cost)) from 2R to 4R")
    julia = [count_program_runs(count -> make_julia_command([(program, count)]), count, run_count; options...) for count in (0, rounds, 2rounds)]
    first.(getfield.(julia, :outputs)) == first.(getfield.(giulia, :outputs)) ||
        push!(CHECK_FAILURES, "$name: Giulia and Julia write other numbers")
    giulia_time = compute_round_cost(giulia[2], giulia[3], :processor_ns, rounds) / 1000
    julia_time = compute_round_cost(julia[2], julia[3], :processor_ns, rounds) / 1000
    julia_memory = max(0, julia[2].largest_kB - julia[1].largest_kB)
    append!(results, [MeasureResult("$name: processor time of a round in Giulia", round(giulia_time; digits = 2)),
                      MeasureResult("$name: instructions of a round in Julia", round(compute_round_cost(julia[2], julia[3], :instructions, rounds))),
                      MeasureResult("$name: processor time of a round in Julia", round(julia_time; digits = 2)),
                      MeasureResult("$name: memory of the work in Julia", julia_memory),
                      MeasureResult("$name: processor time of a round, Giulia against Julia", round(giulia_time / julia_time; digits = 3)),
                      MeasureResult("$name: memory of the work, Giulia against Julia", compute_memory_ratio(giulia_memory, julia_memory))])
    if program.c_file !== nothing
        c_path = build_c_version(dirname(path), program)
        c = [count_program_runs(count -> `$c_path $count`, count, run_count; options...) for count in (rounds, 2rounds)]
        c_time = compute_round_cost(c..., :processor_ns, rounds) / 1000
        append!(results, [MeasureResult("$name: processor time of a round in C", round(c_time; digits = 2)),
                          MeasureResult("$name: processor time of a round, Giulia against C", round(giulia_time / c_time; digits = 3))])
    end
    return results
end

"""
The bytes of a store: the pages of its database and its code files. The log of SQLite stays out, because its size depends on when the keeper wrote
it into the database.
"""
function read_store_size(folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    pages = try
        read_number(name) = only(only(Giulia.run_query!(database, "PRAGMA $name")))
        read_number("page_count") * read_number("page_size")
    finally
        Giulia.close_database!(database)
    end
    return pages + sum(name -> filesize(joinpath(folder, name)), filter(startswith("code"), readdir(folder)))
end

"The bytes on the disk: the seed in git, `giulia`, the small run process in it, and a store after a fixed list of edits."
function measure_disk()
    program = get_server_program()
    results = [MeasureResult("the seed in git", sum(name -> filesize(joinpath(PROJECT, "seed", name)), list_seed_files(joinpath(PROJECT, "seed")))),
               MeasureResult("the size of `giulia`", filesize(program)),
               MeasureResult("the small run process that `giulia` carries", read_run_process_size(program))]
    with_counted_server(; program = REACHING_PROGRAM) do server
        foreach(index -> send_edit(server.folder, "set"; input = make_edit(1000 + index)), 1:20)
        push!(results, MeasureResult("a store after an edit of $FUNCTION_COUNT functions and 20 edits of `wrap`", read_store_size(server.folder)))
    end
    return results
end

"""
The processor time in ms of the server and its processes in 60 s without a request, with `FUNCTION_COUNT` functions. The 60 s start 15 s after the
last edit, when the keeper wrote the log of SQLite into the store.
"""
function measure_idle_server()
    with_counted_server() do server
        send_edit(server.folder, "set"; input = REACHING_PROGRAM)
        foreach(index -> send_edit(server.folder, "set"; input = make_edit(1000 + index)), 1:5)
        sleep(15)
        before = read_counts!(server)
        sleep(60)
        after = read_counts!(server)
        time = (after["processor_ns"] - before["processor_ns"]) / 1e6
        return [MeasureResult("processor time of a server without a request in 60 s, $FUNCTION_COUNT functions", round(time; digits = 2))]
    end
end

"The first start of a clone from the seed in git, three times, each one with a new store. Each start must end after two or three rounds."
function measure_clone_starts()
    folder = mktempdir()
    try
        clone = dirname(make_clone(joinpath(folder, "clone"), joinpath(PROJECT, "seed")))
        times = Float64[]
        for _ in 1:3
            rm(joinpath(clone, "store"); recursive = true, force = true)
            start = time_ns()
            failure = with_clone_server(clone) do _, round
                push!(times, (time_ns() - start) / 1e6)
                round <= 3 || push!(CHECK_FAILURES, "the first start of a clone needs $round rounds")
            end
            isempty(failure) || error("a clone did not start: $(first(failure, 2000))")
        end
        return [make_median_result("the first start of a clone from the seed", times)]
    finally
        rm(folder; recursive = true, force = true)
    end
end

"Run a command of Julia in the project, and return its time in ms. A command that fails is a fault of the checkout, so its output is shown."
function measure_julia_command(arguments...)
    output = IOBuffer()
    command = Cmd(`$(Base.julia_cmd()) --startup-file=no --project=$PROJECT $(collect(String, arguments))`; dir = PROJECT)
    time = @elapsed process = run(pipeline(ignorestatus(command); stdout = output, stderr = output))
    success(process) || push!(CHECK_FAILURES, "`$(join(arguments, ' '))` failed:\n$(String(take!(output)))")
    return 1000time
end

"The work on Giulia itself: all test files in 8 processes, and a build of the server into an empty folder, which compiles each function."
function measure_work()
    folder = mktempdir()
    try
        tests = measure_julia_command(joinpath("test", "runtests.jl"), "--part", "1/1", "--processes", "8")
        build = measure_julia_command("--threads", "auto", joinpath("server", "build.jl"), folder)
        return [MeasureResult("all test files in 8 processes", tests), MeasureResult("a build of the server into an empty folder", build)]
    finally
        rm(folder; recursive = true, force = true)
    end
end

"The check of a chain of 10,000 calls in Julia, after a first check of the same program."
function measure_long_chain()
    text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
    program = Giulia.make_program(text)
    Giulia.check_program(program)
    return [make_median_result("the check of a chain of 10,000 calls, in Julia", [1000 * @elapsed(Giulia.check_program(program)) for _ in 1:5])]
end

"""
The groups, and the parts of each one. No part uses a server of another part, so an exact run does some parts at the same time. The groups with the longest
parts stand first, because a long part that starts last makes the run longer.
"""
const GROUPS = ["git" => [measure_git], "library" => [measure_library], "disk" => [measure_disk], "late-edits" => [() -> measure_late_edits(1), () -> measure_late_edits(20), measure_first_edits],
                "programs" => [() -> measure_programs(filter(program -> program.is_compiler, MEASURE_PROGRAMS)),
                               () -> measure_programs(filter(program -> !program.is_compiler, MEASURE_PROGRAMS))],
                "reports" => [() -> measure_reports(label, program) for (label, program) in LABELED_PROGRAMS],
                "cycles" => [() -> measure_cycles(label, program) for (label, program) in LABELED_PROGRAMS],
                "memory" => [() -> measure_memory("the example", EXAMPLE), () -> measure_memory("$FUNCTION_COUNT functions", REACHING_PROGRAM)],
                "queries" => [measure_queries], "executables" => [measure_executables],
                "quiet-edits" => [measure_quiet_edits], "closures" => [measure_closures], "open-calls" => [measure_open_calls], "open-builds" => [measure_open_builds, measure_open_checks], "first-set" => [measure_first_set, measure_test_after_start], "circles" => [measure_ring], "errors" => [measure_stopped_functions], "open-properties" => [measure_open_properties], "kept-tests" => [measure_kept_tests], "repeated-tests" => [measure_repeated_tests], "field-names" => [measure_field_names], "listed-callers" => [measure_listed_callers], "whole-texts" => [measure_whole_texts],
                "renames" => [measure_renames, measure_field_renames],
                "instances" => [() -> measure_instance_requests(100), () -> measure_instance_requests(1000), measure_instance_memory, measure_code_edits],
                "server-memory" => [measure_server_memory], "idle-server" => [measure_idle_server], "clone" => [measure_clone_starts],
                "long-chain" => [measure_long_chain], "work" => [measure_work]]

"The groups that give only times. An exact run leaves them out."
const TIME_GROUPS = ["server-memory", "idle-server", "clone", "long-chain", "work"]

# The commands of this file.

read_git(arguments...) = String(strip(read(`git -C $PROJECT $(collect(String, arguments))`, String)))

"The commit of the checkout, with `+` when its files differ from it. The table does not count, so one `record` can follow another one."
get_commit() = read_git("rev-parse", "--short", "HEAD") * (isempty(read_git("status", "--porcelain", "--untracked-files=no", "--", ".", ":!measure/record.tsv")) ? "" : "+")

"The processor and the versions of the programs that a count of instructions depends on."
function find_configuration()
    llvm = Giulia.read_llvm_version(Libdl.dlopen(Giulia.find_llvm()))
    c_compiler = read_text(`cc -dumpfullversion`)
    c_library = unsafe_string(ccall(:gnu_get_libc_version, Cstring, ()))
    return "processor $(Sys.CPU_NAME); LLVM $llvm; C compiler $c_compiler; C library $c_library; Julia $VERSION"
end

read_text(command) = String(strip(read(command, String)))

format_value(value) = value == round(value) || abs(value) >= 1000 ? format_table_number(round(value)) : string(round(value; sigdigits = 4))

"The limit and the record of a row, as text."
function format_target(row)
    parts = String[]
    row.limit === nothing || push!(parts, "limit $(format_value(row.limit))")
    row.record === nothing || push!(parts, "record $(format_value(row.record))")
    return join(parts, ", ")
end

"Run the groups of a mode, add the results to the history, compare each one with its row, and give the exit code."
function run_measures(mode, groups)
    unknown = setdiff(groups, first.(GROUPS))
    isempty(unknown) || error("no group has the name $(join(unknown, ", "))")
    table, main_table = read_measure_table(TABLE_PATH), read_main_table()
    configuration = find_configuration()
    is_same_configuration = configuration == table.configuration
    is_same_configuration || println("the configuration of this machine is not that of the records, so no exact value is compared:\n  here:    ",
                                     configuration, "\n  records: ", table.configuration)
    Sys.EFFECTIVE_CPU_THREADS >= PROCESSOR_COUNT || error("an exact run needs $PROCESSOR_COUNT processors, and this job has $(Sys.EFFECTIVE_CPU_THREADS)")
    build_counter()
    get_server_program()
    commit, branch = get_commit(), read_git("rev-parse", "--abbrev-ref", "HEAD")
    println("$mode at $commit on $branch; load of the machine ", round(Sys.loadavg()[1]; digits = 1), " of ", Sys.CPU_THREADS, " hardware threads")
    chosen = [group for (group, _) in GROUPS if (isempty(groups) || group in groups) && !(mode == "exact" && group in TIME_GROUPS)]
    # A count of instructions does not depend on the other work of the machine, so an exact run does some parts at a time. A time does.
    start = time()
    parts = [(group, measure) for (group, measures) in GROUPS if group in chosen for measure in measures]
    outcomes = asyncmap(parts; ntasks = mode == "exact" ? PART_COUNT : 1) do (group, measure)
        seconds = @elapsed results = measure()
        return (; group, seconds, results, load = Sys.loadavg()[1])
    end
    println("\nall groups in $(round(time() - start; digits = 1)) s")
    problem_count, missing_rows = 0, String[]
    for group in chosen
        parts = filter(outcome -> outcome.group == group, outcomes)
        results, load = reduce(vcat, [part.results for part in parts]; init = MeasureResult[]), maximum(part.load for part in parts)
        add_history_lines!(get_history_path(), [HistoryLine(now(), commit, branch, mode, result.name, result.value, result.run_count, result.least,
                                                            result.largest, load, configuration) for result in results])
        println("\n$group, $(join([round(part.seconds; digits = 1) for part in parts], " + ")) s, load $(round(load; digits = 1))")
        for result in results
            index = find_row(table, result.name)
            if index === nothing
                push!(missing_rows, result.name)
                println("  ", rpad(result.name, 96), lpad(format_value(result.value), 16), "  no row")
                continue
            end
            row = table.rows[index]
            problems = find_problems(row, result.value; mode, is_same_configuration, main_record = find_main_record(main_table, row))
            problem_count += length(problems)
            println("  ", rpad(result.name, 96), lpad(format_value(result.value), 16), " ", rpad(row.unit, 13), rpad(format_target(row), 36),
                    isempty(problems) ? (isempty(row.reason) ? "" : "reason: $(row.reason)") : join(problems, "; "))
        end
    end
    isempty(CHECK_FAILURES) || println("\nthe checks of the measures found: ", join(CHECK_FAILURES, "; "))
    isempty(missing_rows) || println("\n$(length(missing_rows)) results have no row in $TABLE_PATH")
    worse_records = mode == "exact" ? describe_worse_records(table, main_table) : String[]
    isempty(worse_records) || println("\nrecords that this branch makes worse than those of `main`, for the report of the land:\n  ", join(worse_records, "\n  "))
    is_good = problem_count == 0 && isempty(CHECK_FAILURES) && isempty(missing_rows)
    println(is_good ? "\neach rule holds" : "\n$problem_count problems with the rules of the table")
    return is_good ? 0 : 1
end

"The table of the measures on the branch `main` of this repository."
read_main_table() = read_measure_table(IOBuffer(read(`git -C $PROJECT show main:measure/record.tsv`)))

"Write the newest exact value of this commit as the record of each row that a name gives. A row of a time gets only its reason."
function record_measures(names, reason, has_owner_word)
    table, main_table = read_measure_table(TABLE_PATH), read_main_table()
    history, commit = read_history(get_history_path()), get_commit()
    for name in names
        index = find_row(table, name)
        index === nothing && error("the table has no row `$name`")
        row = table.rows[index]
        value = 0.0
        if row.kind != :time
            line = find_newest_line(history, name, commit, "exact")
            line === nothing && error("the history has no exact value of `$name` for the commit $commit: run `exact` first")
            value = line.value
        end
        table.rows[index] = make_recorded_row(row, value, reason; main_record = find_main_record(main_table, row), has_owner_word)
        println(name, ": ", row.kind == :time ? "the reason `$reason`" : "the record $(format_value(value))")
    end
    table.configuration = find_configuration()
    write_measure_table(TABLE_PATH, table)
    return 0
end

"Show each row with its limit and its record, its newest value, and the least and the largest value of the last 30 days."
function show_report()
    table, history = read_measure_table(TABLE_PATH), read_history(get_history_path())
    since = now() - Dates.Day(30)
    for row in table.rows
        lines = filter(line -> line.measure == row.name && line.time >= since, history)
        values = "no value"
        if !isempty(lines)
            newest = lines[argmax([line.time for line in lines])]
            values = "newest $(format_value(newest.value)) ($(newest.mode), $(newest.commit), $(Dates.format(newest.time, "mm-dd HH:MM"))); " *
                     "$(length(lines)) values from $(format_value(minimum(line -> line.value, lines))) to $(format_value(maximum(line -> line.value, lines)))"
        end
        println(rpad(row.name, 96), " ", rpad(row.unit, 13), rpad(format_target(row), 36), values, isempty(row.reason) ? "" : "; reason: $(row.reason)")
    end
    return 0
end

"The values that follow each time that an option is in the arguments, and the other arguments."
function read_option(arguments, option)
    values, others, position = String[], String[], 1
    while position <= length(arguments)
        if arguments[position] == option
            position < length(arguments) || error("`$option` needs a value")
            push!(values, arguments[position+1])
            position += 2
        else
            push!(others, arguments[position])
            position += 1
        end
    end
    return values, others
end

function main(arguments)
    command = get(arguments, 1, "")
    if command in ("exact", "times")
        groups, others = read_option(arguments[2:end], "--only")
        isempty(others) || error("`$command` knows only `--only`")
        return run_measures(command, groups)
    elseif command == "record"
        reasons, names = read_option(arguments[2:end], "--reason")
        has_owner_word = "--owner" in names
        filter!(!=("--owner"), names)
        if names == ["--new"]
            names = [row.name for row in read_measure_table(TABLE_PATH).rows if row.kind == :exact && row.record === nothing]
        end
        isempty(names) && error("`record` needs the name of a measure, or `--new`")
        length(reasons) <= 1 || error("`record` needs one reason at most")
        return record_measures(names, isempty(reasons) ? nothing : only(reasons), has_owner_word)
    elseif command == "report"
        return show_report()
    end
    for line in eachline(@__FILE__)
        startswith(line, "#") || break
        println(chopprefix(chopprefix(line, "#"), " "))
    end
    return 2
end

exit(main(ARGS))
