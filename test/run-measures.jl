# Measures the limits of the first plan with a real server and the real commands: the time from an edit to the results of
# its tests, the time to the report of a fault, the memory of one more program that runs, the copies of the machine code
# in memory, the time of a rename, the time of an edit from an older program, the times of `save` and `load`, the times
# of the queries, the time of an edit with the whole text, and the time of the check of a long chain of calls. The exit code is 1
# when a limit does not hold. Other work on the machine makes the times longer.
#
#   julia --project test/run-measures.jl [<functions>] [--server julia|language]
#   julia --project test/run-measures.jl [<functions>] --tools
#
# The server in Julia is the default. The server in the language must be built first, with `julia --project server/build.jl`. For it, the script
# also measures the memory of the server alone, and of one more process of the tests and of the compiler.
#
# `--tools` measures the limits of the plan of the tools in the server in the language: the queries, a request in an instance with much memory, the
# memory of a new instance, and an edit by code against `set`. Each number is the median of 100.

import Giulia

const PROJECT = dirname(Base.active_project())

include("Example.jl")

const IS_TOOLS = "--tools" in ARGS
const SERVER = "--server" in ARGS ? ARGS[findfirst(==("--server"), ARGS) + 1] : IS_TOOLS ? "language" : "julia"
SERVER in ("julia", "language") || error("the server is `julia` or `language`")
IS_TOOLS && SERVER != "language" && error("only the server in the language has instances")
const COUNT_ARGUMENT = findfirst(argument -> all(isdigit, argument), ARGS)
const FUNCTION_COUNT = COUNT_ARGUMENT === nothing ? 10000 : parse(Int, ARGS[COUNT_ARGUMENT])
const CYCLE_COUNT, REPORT_COUNT, PROGRAM_COUNT, PAGE_SIZE = 100, 20, 16, 4096
const CALLER_COUNT = min(1000, FUNCTION_COUNT ÷ 2)

"Start a server in a new folder, call the function with the folder, and stop the server."
function with_server_process(action)
    folder = mktempdir()
    command = SERVER == "julia" ? `$(Base.julia_cmd()) --startup-file=no --threads=auto --project=$PROJECT -m Giulia $folder` :
              `$(joinpath(PROJECT, "build", "giulia")) start $folder`
    server = open(pipeline(command; stderr))
    try
        readline(server)
        return action(folder, server)
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

function run_command(folder, arguments...; input = "")
    answer = IOBuffer()
    # The exit code of `test` is 1 when a test fails, and some edits make a test fail.
    run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(arguments))`); stdin = IOBuffer(input), stdout = answer))
    return String(take!(answer))
end

# An agent knows the number of the program from the answer to its edit before. A new store has the program 1.
const PROGRAM_NUMBERS = Dict{String,String}()

"Send an edit of the branch `main`. Without `from`, the edit is from the last program."
function edit_program(folder, command, parameters...; input = "", from = get(PROGRAM_NUMBERS, folder, "1"))
    answer = run_command(folder, command, "main", "--from", from, parameters...; input)
    found = match(r"^\{\"program\": (\d+)", answer)
    found === nothing && error(first(answer, 1000))
    PROGRAM_NUMBERS[folder] = found[1]
    return answer
end

get_median(values) = sort(values)[cld(length(values), 2)]

"The edit of row 3 in section 5 of the plan, with another limit each time."
make_edit(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    else\n        return 0\n    end\nend\n"

"The slots in one list of the answer of `test`."
find_slots(answer, list) = sort!([match[1] for match in eachmatch(r"\"([^\"]*)\"", match(Regex("\"$list\": \\[([^\\]]*)\\]"), answer)[1])])

"""
Programs with the example in them, and functions until they have `FUNCTION_COUNT`. In the first one, `advance` reaches each
function. In the second one, each more function also reaches `wrap`. In the third one, no more function has to do with
`wrap`, and a tenth of them are tests.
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

"A number in the answer of `set` about its tests, such as `compiled_count`."
find_count(answer, name) = parse(Int, match(Regex("\"$name\": (\\d+)"), answer)[1])

"""
Make the edit many times. Return the median time of `set`, which also runs the tests, the time of the first one, and how many functions compiled and how many
tests ran.
"""
function measure_cycles(program)
    with_server_process() do folder, _
        first_time = @elapsed edit_program(folder, "set"; input = program)
        local answer
        times = [@elapsed(answer = edit_program(folder, "set"; input = make_edit(1000 + index))) for index in 1:20+CYCLE_COUNT]
        return 1000get_median(times[21:end]), first_time, find_count(answer, "compiled_count"), find_count(answer, "ran_count")
    end
end

"""
Print a program, change one function in its text, and send the whole text back, many times. Return the median times of `show` and of `set --whole`.
"""
function measure_whole_texts(program)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        times = map(1:5+REPORT_COUNT) do index
            show_time = @elapsed text = run_command(folder, "show", "main")
            changed = replace(text, r"if position < \d+" => "if position < $(1000 + index)"; count = 1)
            set_time = @elapsed answer = edit_program(folder, "set", "--whole"; input = changed)
            length(collect(eachmatch(r"\"change\": ", answer))) == 1 || push!(FAILURES, "a whole text changes more than one function")
            return show_time, set_time
        end
        return 1000get_median(first.(times[6:end])), 1000get_median(last.(times[6:end]))
    end
end

"""
Give `wrap` another name many times, in a program of `FUNCTION_COUNT` functions where `CALLER_COUNT` of them call it. Return the median time. A
rename must compile nothing and run no test.
"""
function measure_renames()
    get_body(index) = index <= CALLER_COUNT ? "wrap(x) + $index" : "x + $index"
    program = EXAMPLE * join("function work_$index(x::Int)\n    return $(get_body(index))\nend\n" for index in 1:FUNCTION_COUNT-8)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        names = ["wrap", "wrap_position"]
        times = map(1:10+REPORT_COUNT) do _
            time = @elapsed edit_program(folder, "rename", names...)
            reverse!(names)
            answer = run_command(folder, "test", "main")
            isempty(find_slots(answer, "compiled")) && isempty(find_slots(answer, "ran")) || push!(FAILURES, "a rename compiles or runs a test")
            return time
        end
        return 1000get_median(times[11:end])
    end
end

"""
Make the edit many times, each time from a program after which another agent made `edit_count` edits. Return the median time of `set`, which also runs the tests.
"""
function measure_late_edits(program, edit_count)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        times = map(1:10+REPORT_COUNT) do index
            from = PROGRAM_NUMBERS[folder]
            foreach(number -> edit_program(folder, "set"; input = "function work_2(x::Int)\n    return x + $(100index + number)\nend"), 1:edit_count)
            return @elapsed edit_program(folder, "set"; input = make_edit(1000 + index), from)
        end
        return 1000get_median(times[11:end])
    end
end

"Make a test fail many times, each time after a program where it passed. Return the median time of `explain`, and that of the first one."
function measure_reports(program)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        times = map(1:5+REPORT_COUNT) do index
            edit_program(folder, "set"; input = make_edit(1000 + index))
            edit_program(folder, "set"; input = make_edit(-index))
            @elapsed begin
                answer = run_command(folder, "explain", "main", "test_advance()")
                occursin("\"first_difference\": {\"call\": \"wrap(", answer) || push!(FAILURES, "a report names another call: $answer")
            end
        end
        return 1000get_median(times[6:end]), 1000first(times)
    end
end

run_git(folder, arguments...) = run(pipeline(addenv(`git -C $folder $(collect(String, arguments))`, "GIT_AUTHOR_NAME" => "agent", "GIT_AUTHOR_EMAIL" => "agent",
                                                    "GIT_COMMITTER_NAME" => "agent", "GIT_COMMITTER_EMAIL" => "agent"); stdout = devnull))

"""
Save a program after each of many edits, and load each commit into another store. Return the median times of `save` and of `load`, the time of the first load, and
the time for each commit when one load reads all commits of the edits.
"""
function measure_git(program)
    with_server_process() do folder, _
        with_server_process() do other_folder, _
            files = mktempdir()
            run_git(files, "init", "-q")
            save_program() = (time = @elapsed run_command(folder, "save", "main", files); run_git(files, "add", "-A"); run_git(files, "commit", "-q", "-m", "edit"); time)
            function load_program(branch)
                time = @elapsed answer = run_command(other_folder, "load", files, branch)
                occursin("\"commits\": ", answer) || push!(FAILURES, "a load gives no program: $answer")
                return time
            end
            edit_program(folder, "set"; input = program)
            save_program()
            first_load = load_program("main")
            times = map(1:5+REPORT_COUNT) do index
                edit_program(folder, "set"; input = make_edit(1000 + index))
                (save_program(), load_program("main"))
            end
            foreach(index -> (edit_program(folder, "set"; input = make_edit(2000 + index)); save_program()), 1:CYCLE_COUNT)
            many_loads = load_program("main")
            get_text(folder) = match(r"\"text\": \"[^\"]*", run_command(folder, "show", "main", "wrap")).match
            get_text(folder) == get_text(other_folder) || push!(FAILURES, "the other store has another program")
            return 1000get_median(first.(times[6:end])), 1000get_median(last.(times[6:end])), first_load, 1000many_loads / CYCLE_COUNT
        end
    end
end

"""
Ask each query `count` times and 5 more, about a program with another branch that has 100 other definitions. Return the median times. `list` with a text
reads the text of each definition.
"""
function measure_queries(program; count = REPORT_COUNT)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        run_command(folder, "branch", "other", "main")
        changed = join("function work_$index(x::Int)\n    return x - $index\nend\n" for index in 100:199)
        occursin("\"program\": ", run_command(folder, "set", "other", "--from", PROGRAM_NUMBERS[folder]; input = changed)) || push!(FAILURES, "the other branch has no changes")
        queries = [("show", "main", "wrap"), ("show", "main", "wrap", "State", "work_1"), ("uses", "main", "wrap"), ("list", "main"), ("list", "main", "--in", "main.gl"),
                   ("list", "main", "position"), ("compare", "main", "other")]
        return map(queries) do query
            answers = [@timed(run_command(folder, query...)) for _ in 1:5+count]
            occursin("\"error\"", last(answers).value) && push!(FAILURES, "a query has an error: $(last(answers).value)")
            return join(query, ' ') => 1000get_median([answer.time for answer in answers[6:end]])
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

"The code file of a store. The server in the language gives each one a number, and `collect` writes the next one."
find_code_path(folder) = isfile(joinpath(folder, "code")) ? joinpath(folder, "code") :
    joinpath(folder, last(sort!(filter(startswith("code-"), readdir(folder)); by = name -> parse(Int, chopprefix(name, "code-")))))

"Run the program in many processes. Return the memory that each one has alone, and the memory of the code in all of them."
function measure_memory(program)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        programs = [open(`$(joinpath(folder, "giulia")) run main 20`) for _ in 1:PROGRAM_COUNT]
        try
            foreach(process -> foreach(_ -> readline(process), 1:5), programs)
            private = [sum(size for (name, size) in read_mapping_sizes(process, "") if startswith(name, "Private_")) for process in programs]
            code = [read_mapping_sizes(process, find_code_path(folder)) for process in programs]
            return private, code, filesize(find_code_path(folder))
        finally
            foreach(kill, programs)
            foreach(wait, programs)
        end
    end
end

"""
Make an edit of a function that no test reaches, many times, in a program where all others reach `wrap`. The request checks the records of the questions
that the edit reaches, and compiles and runs nothing. Return the median time.
"""
function measure_quiet_edits(program)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = program)
        body(index) = "function work_$(FUNCTION_COUNT ÷ 2 + index)(x::Int)\n    return work_$(FUNCTION_COUNT ÷ 20 + index % 10)(x) + $index\nend\n"
        times = [@elapsed(edit_program(folder, "set"; input = body(index))) for index in 1:10+REPORT_COUNT]
        return 1000get_median(times[11:end])
    end
end

"""
The memory in kB that a process has alone, from `smaps_rollup`: the clean pages of files, which the system can drop, and the other pages. A page of a library
that no other process maps counts as clean memory of this process alone.
"""
function read_private_sizes(process_id)
    summary = read("/proc/$process_id/smaps_rollup", String)
    read_size(name) = parse(Int, match(Regex("$name: +(\\d+) kB"), summary)[1])
    return read_size("Private_Clean"), read_size("Private_Dirty")
end

"The processes under a process: the number, the depth and the command line of each one."
function list_process_tree(process_id, depth = 1)
    found = NamedTuple{(:id, :depth, :command),Tuple{Int,Int,String}}[]
    for task in (try readdir("/proc/$process_id/task") catch; String[] end)
        for child in parse.(Int, split(try read("/proc/$process_id/task/$task/children", String) catch; "" end))
            push!(found, (; id = child, depth, command = replace(try read("/proc/$child/cmdline", String) catch; "" end, '\0' => ' ')))
            append!(found, list_process_tree(child, depth + 1))
        end
    end
    return found
end

"Stop a process with `SIGSTOP`. Return false when it ended before it could stop."
function stop_process(process_id)
    ccall(:kill, Cint, (Cint, Cint), process_id, 19)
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
Send edits until a process under the server that `is_target` takes is seen at work, and return the memory that it has alone at the first look, in kB. The
process stops for the look, and then goes on.
"""
function measure_first_look(is_target, folder, server, edit)
    for index in 1:20
        request = @async edit(index)
        while !istaskdone(request)
            for process in list_process_tree(server)
                if is_target(process) && stop_process(process.id)
                    size = try sum(read_private_sizes(process.id)) catch; 0 end
                    ccall(:kill, Cint, (Cint, Cint), process.id, 18)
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
The memory of a server. Return the clean and the other memory that the server has alone between two requests, and the memory that one more
compile process and one more process of the tests have alone at the first look, in kB.
"""
function measure_server_memory(program)
    with_server_process() do folder, server
        edit_program(folder, "set"; input = program)
        foreach(index -> edit_program(folder, "set"; input = make_edit(1000 + index)), 1:5)
        sleep(1)
        alone = read_private_sizes(getpid(server))
        # The server in Julia compiles and runs the tests in its own process.
        SERVER == "julia" && return alone, 0, 0
        # Each edit has a new limit, so it compiles `wrap` and runs the tests again.
        limit = Ref(2000)
        edit(_) = edit_program(folder, "set"; input = make_edit(limit[] += 1))
        compiler = measure_first_look(process -> process.depth == 3 && !contains(process.command, "run-tests"), folder, getpid(server), edit)
        tests = measure_first_look(process -> contains(process.command, "run-tests"), folder, getpid(server), edit)
        return alone, compiler, tests
    end
end

"The time of the check of a chain of 10,000 calls in Julia, after a first check of the same program, in ms."
function measure_long_chain()
    text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
    program = Giulia.make_program(text)
    Giulia.check_program(program)
    return 1000 * @elapsed(Giulia.check_program(program))
end

const FAILURES = String[]

# The measures of the plan of the tools.

const TOOL_COUNT, WORK_COUNT = 100, 100

"Send code to an instance, and return the answer. A request that does not pass does not measure what it must."
function evaluate_code(folder, instance, code)
    answer = run_command(folder, "evaluate", instance, "-", "--time", "600"; input = code)
    occursin("\"outcome\": \"passed\"", answer) || push!(FAILURES, "a request does not pass: $(first(answer, 500))")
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

"""
Make an instance whose variable `rows` holds `megabytes` MB, and ask it many times for a new expression, which compiles. Return the median time of
`evaluate`, and the memory of the instance as `instances` gives it.
"""
function measure_instance_requests(megabytes)
    with_server_process() do folder, _
        edit_program(folder, "set"; input = ROWS_PROGRAM)
        run_command(folder, "start", "main", "work")
        evaluate_code(folder, "work", "rows = make_rows($megabytes)")
        times = [@elapsed(evaluate_code(folder, "work", "length(rows) + $index")) for index in 1:5+TOOL_COUNT]
        memory = parse(Int, match(r"\"memory\": (\d+)", run_command(folder, "instances"))[1])
        return 1000get_median(times[6:end]), memory
    end
end

"Start many instances, one after the other. Return the median of the memory in kB that each one has alone after its start."
function measure_instance_memory()
    with_server_process() do folder, _
        edit_program(folder, "set"; input = EXAMPLE)
        sizes = map(1:5+TOOL_COUNT) do index
            answer = run_command(folder, "start", "main", "i$index")
            size = sum(read_private_sizes(parse(Int, match(r"\"process\": (\d+)", answer)[1])))
            run_command(folder, "stop", "i$index")
            return size
        end
        return get_median(sizes[6:end])
    end
end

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
compiles and runs the test. Return the median times of both.
"""
function measure_code_edits()
    with_server_process() do folder, _
        edit_program(folder, "set"; input = WORK_PROGRAM)
        run_command(folder, "start", "main", "work")
        times = map(1:5+TOOL_COUNT) do index
            code = "for index in 1:$WORK_COUNT\n    set_text!(program, make_work_text(index, $(2index)))\nend\n"
            code_time = @elapsed answer = run_command(folder, "evaluate", "work", "-"; input = code)
            found = match(r"\"edit\": \{\"program\": (\d+)", answer)
            found === nothing && (push!(FAILURES, "an edit by code did not take effect: $(first(answer, 500))"); return code_time, 0.0)
            set_time = @elapsed edit_program(folder, "set"; input = join(make_work_text(work, 2index + 1) for work in 1:WORK_COUNT), from = found[1])
            run_command(folder, "update", "work")
            return code_time, set_time
        end
        return 1000get_median(first.(times[6:end])), 1000get_median(last.(times[6:end]))
    end
end

function report(name, value, limit, unit)
    value <= limit || push!(FAILURES, name)
    println(rpad(name, 78), lpad(value, 8), " ", rpad(unit, 7), "limit ", limit, value <= limit ? "" : ", which does not hold")
end

if IS_TOOLS
    println("the plan of the tools, in the server in the language; load of the machine: ", round(Sys.loadavg()[1]; digits = 1), " of ", Sys.CPU_THREADS,
            " hardware threads")
    for (query, time) in measure_queries(last(make_large_programs()[2]); count = TOOL_COUNT)
        report("1. `$query`, $FUNCTION_COUNT functions", round(time; digits = 1), 10, "ms")
    end
    for (number, megabytes, limit) in ((2, 100, 20), (3, 1000, 100))
        local time, memory = measure_instance_requests(megabytes)
        report("$number. `evaluate` of a new expression in an instance with $megabytes MB, with its compile", round(time; digits = 1), limit, "ms")
        println("   the instance has $memory in the field `memory` of `instances`")
    end
    report("4. memory that a new instance has alone", measure_instance_memory(), 512, "kB")
    code_time, set_time = measure_code_edits()
    report("5. an edit of $WORK_COUNT definitions by code, more than `set` with the same texts", round(code_time - set_time; digits = 1), 20, "ms")
    println("   by code ", round(code_time; digits = 1), " ms, by `set` ", round(set_time; digits = 1), " ms")
    isempty(FAILURES) || (println("does not hold: ", join(FAILURES, "; ")); exit(1))
    exit(0)
end

println("the server in ", SERVER == "julia" ? "Julia" : "the language", "; load of the machine: ", round(Sys.loadavg()[1]; digits = 1), " of ",
        Sys.CPU_THREADS, " hardware threads")
time, _, compiled, ran = measure_cycles(EXAMPLE)
report("1. from the edit to its results, the example", round(time; digits = 1), 50, "ms")
println("   functions that compiled: $compiled, tests that ran: $ran")
# `wrap`, and the two functions with a copy of it: `advance` and `test_wrap`.
compiled == 3 || push!(FAILURES, "the example compiles other functions")
programs = make_large_programs()
for (name, program) in programs
    local time, first_time, large_compiled, large_ran = measure_cycles(program)
    report("2. the same with $FUNCTION_COUNT functions, $name", round(time; digits = 1), 100, "ms")
    is_same = (compiled, ran) == (large_compiled, large_ran)
    is_same || push!(FAILURES, "the same edit does other work in a large program")
    println("   ", is_same ? "the same functions compile and the same tests run" : "compiled: $large_compiled, ran: $large_ran",
            "; the first edit with its tests took ", round(first_time; digits = 2), " s")
end
for (name, program) in ["the example" => EXAMPLE, "$FUNCTION_COUNT functions" => last(first(programs))]
    private, code, file_size = measure_memory(program)
    report("3. memory that one of $PROGRAM_COUNT programs has alone, $name", maximum(private), 1024, "kB")
    program === EXAMPLE && continue                                  # its code has one page, which is too small for the next numbers
    touched, shares = maximum(sizes -> sizes["Rss"], code), sum(sizes -> sizes["Pss"], code)
    report("4. copies of the machine code in their memory, $name", round(shares / touched; digits = 2), 1, "")
    println("   the code file has ", cld(file_size, 1024), " kB, and each program touches ", touched, " kB of it")
end
# The runs of these tests are short, so the time is that of the report.
for (name, program) in ["the example" => EXAMPLE; programs]
    local time, first_time = measure_reports(program)
    report("5. from a failed test to its report, $name", round(time; digits = 1), 100, "ms")
    println("   the first report took ", round(first_time; digits = 1), " ms")
end
report("6. a rename of a function with $CALLER_COUNT callers, $FUNCTION_COUNT functions", round(measure_renames(); digits = 1), 10, "ms")
for edit_count in (1, 20)
    local time = round(measure_late_edits(last(first(programs)), edit_count); digits = 1)
    report("7. from an edit of an older program to its results, $edit_count edits by others", time, 100, "ms")
end
save_time, load_time, first_load, many_loads = measure_git(last(first(programs)))
report("8. `save` after an edit, $FUNCTION_COUNT functions in one file", round(save_time; digits = 1), 50, "ms")
report("9. `load` into an empty store, $FUNCTION_COUNT functions in one file", round(first_load; digits = 2), 5, "s")
println("   `load` of one more commit takes ", round(load_time; digits = 1), " ms, and ", round(many_loads; digits = 1), " ms for each of $CYCLE_COUNT commits in one command")
for (query, time) in measure_queries(last(programs[2]))
    report("10. `$query`, $FUNCTION_COUNT functions", round(time; digits = 1), 10, "ms")
end
show_time, set_time = measure_whole_texts(last(programs[2]))
report("11. `set --whole` after a change of one function, $FUNCTION_COUNT functions", round(set_time; digits = 1), 250, "ms")
println("   `show` of the whole program takes ", round(show_time; digits = 1), " ms")
report("12. an edit that no test reaches, $FUNCTION_COUNT functions", round(measure_quiet_edits(last(programs[2])); digits = 1), 10, "ms")
alone, compiler, tests = measure_server_memory(EXAMPLE)
if SERVER == "julia"
    println(rpad("13. memory that the server has alone between two requests, without pages of files", 78), lpad(last(alone), 8), " kB      no limit for the server in Julia")
else
    report("13. memory that the server has alone between two requests, without pages of files", last(alone), 40 * 1024, "kB")
end
println("   and $(first(alone)) kB of clean pages of files that no other process maps now, such as those of LLVM")
if SERVER == "language"
    report("14. memory that one more compile process has alone at the first look", compiler, 512, "kB")
    report("15. memory that one more process of the tests has alone at the first look", tests, 512, "kB")
end
report("16. the check of a chain of 10,000 calls, in Julia", round(measure_long_chain(); digits = 1), 2000, "ms")
isempty(FAILURES) || (println("does not hold: ", join(FAILURES, "; ")); exit(1))
