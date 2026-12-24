# The measures of a program whose calls select their method when the program runs: sections 10 and 13 of the plan
# `plan/pending/a-call-selects-its-method-when-the-program-runs.md`, with the real server in the language.
#
#   julia --project test/run-selection-measures.jl edits [<callers>]      what an edit costs: section 10
#   julia --project test/run-selection-measures.jl limits [<measure>]...  the limits of section 13: `edit`, `call`, `compiler`, `memory`, or all of them
#
# `edits` makes the edits in a program with 100 callers of each kind, as the probe of the plan, or with the count of the command line. It prints a table with the
# functions that the compiler checks again, the functions and the other blocks that it compiles, the tests that run and the tests that can not run. It ends
# with the exit code 1 when a list is not the one of `list_selection_edits`.
#
# `limits` prints each number with its limit, and ends with the exit code 1 when a limit does not hold. Its times need a machine without other work.

include("Setup.jl")
load_helpers("CommandCount", "EditCost", "MeasurePrograms")

using Statistics: median

# The measures are those of a normal run, without the checks and the many searches of the memory that `Setup.jl` sets for the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

# What an edit costs.

"Whether a slot is that of a function, and not that of a block such as `open width(Label)`."
is_function_slot(slot) = !startswith(slot, r"[a-z]+ ")

"Print the table of the edits, and return whether each list is the expected one."
function print_edits(caller_count)
    failures = String[]
    println("| Edit, with $caller_count callers of each kind | the probe | checked | compiled functions | other blocks | tests that ran | tests with an error behind them |")
    println("|---|---|---|---|---|---|---|")
    mktempdir() do folder
        with_new_server(folder) do send
            measure_selection_edits(send, folder, caller_count) do edit, _, answer, cost
                functions = count(is_function_slot, cost.compiled)
                println("| ", join((edit.name, edit.probe, length(cost.checked), functions, length(cost.compiled) - functions, length(cost.ran),
                                    count("\"error_in\"", answer)), " | "), " |")
                for name in (:checked, :compiled, :ran)
                    found, expected = getfield(cost, name), getfield(edit, name)
                    found == expected || push!(failures, "$(edit.name), $name: more $(setdiff(found, expected)), missing $(setdiff(expected, found))")
                end
            end
        end
    end
    foreach(println, failures)
    return isempty(failures)
end

# The limits.

format_measure(value) = string(round(value; sigdigits = 4))

"Print a number with its limit, and return whether the limit holds."
function print_limit(name, value, limit, unit)
    holds = value <= limit
    println(rpad(name, 90), lpad(format_measure(value), 10), " ", rpad(unit, 13), "limit ", format_measure(limit), holds ? "" : "   DOES NOT HOLD")
    return holds
end

print_number(name, value, unit) = println(rpad(name, 90), lpad(format_measure(value), 10), " ", unit)

"Send a command, and return its answer. An error in the answer ends the measure."
send_checked(send, arguments...; input = "") = check_answer(send(arguments...; input), "the command `$(join(arguments, ' '))`")

"The abstract type `Item`, and structs below it with a method of `width` for each one."
make_items(count) = "abstract type Item end\n" * join("""
    struct Item$index <: Item
        size::Int
    end
    function width(item::Item$index)::Int
        return item.size + $(rem(index, 7))
    end
    """ for index in 1:count)

const METHOD_COUNT, FUNCTION_COUNT = 400, 10_000

"""
A program with `FUNCTION_COUNT` functions. `METHOD_COUNT` of them are methods of `width`, and as many are tests, each one with a value of another type. All others
reach `width` with a value of the open type.
"""
function make_many_method_program()
    caller_count = FUNCTION_COUNT - 2METHOD_COUNT
    get_callee(index) = index < 10 ? "width" : "add_width_$(index ÷ 10)"
    return make_items(METHOD_COUNT) *
           join("function add_width_$index(item::Item)::Int\n    return $(get_callee(index))(item) + 1\nend\n" for index in 1:caller_count) *
           join("function test_width_$index()\n    return add_width_$index(Item$index(2)) == $(2 + rem(index, 7) + ndigits(index))\nend\n" for index in 1:METHOD_COUNT)
end

"Measure 1: from an edit of one of 400 methods to the results of its tests, in a program with 10,000 functions."
function measure_edit_time()
    warm_count, counted_count = 20, 100
    times = Float64[]
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            # An agent knows the number of the program from the answer before. Without it, `send` reads the whole program first.
            program = "1"
            function send_edit(text)
                time = 1000 * @elapsed answer = send_checked(send, "set", "main", "--from", program; input = text)
                program = match(r"^\{\"program\": (\d+)", answer)[1]
                return time, answer
            end
            print_number("measure 1: the first edit, which gives the server the whole program", first(send_edit(make_many_method_program())), "ms")
            for index in 1:warm_count+counted_count
                time, answer = send_edit("function width(item::Item7)::Int\n    if item.size == $(1000 + index)\n        return 0\n    end\n    return item.size\nend\n")
                contains(answer, "\"ran_count\": 1}") && contains(answer, "\"problems\": []") || error("the edit gave another answer: $(first(answer, 1000))")
                index > warm_count && push!(times, time)
            end
        end
    end
    println("    from ", format_measure(minimum(times)), " to ", format_measure(maximum(times)), " ms")
    return print_limit("measure 1: from an edit of one of $METHOD_COUNT methods to its result, $FUNCTION_COUNT functions, median of $counted_count", median(times), 100, "ms")
end

const CALLS_OF_ROUND = 10_000

"""
A program of the measure that calls `width` for `CALLS_OF_ROUND` values in each round. The values have `kind_count` types, in an order by chance, and `width` has
`METHOD_COUNT` methods.
"""
make_call_program(kind_count) = make_items(METHOD_COUNT) * """
    function make_item(kind::Int, size::Int)::Item
    """ * join("    if kind == $index\n        return Item$index(size)\n    end\n" for index in 1:METHOD_COUNT-1) * """
        return Item$METHOD_COUNT(size)
    end
    function sum_widths(items::Vector{Item})::Int
        sum = 0
        for item in items
            sum = sum + width(item)
        end
        return sum
    end
    function run_calls(arguments::Vector{String})::Int
        rounds = read_round_count(arguments)
        items = Item[]
        number = 1
        for index in 1:$CALLS_OF_ROUND
            number = rem(number * 1103515245 + 12345, 2147483648)
            push!(items, make_item(rem(div(number, 65536), $kind_count) + 1, rem(index, 100)))
        end
        total = 0
        for round in 1:rounds
            total = rem(total * 31 + sum_widths(items), 1000000007)
        end
        write_number(total)
        return 0
    end
    """

"The runs of a command with R rounds and with 2R rounds, and a function that gives the cost of a round in a field of `ProgramRuns`."
function count_rounds(make_command, round_count, run_count)
    single, double = count_program_runs(make_command, round_count, run_count), count_program_runs(make_command, 2round_count, run_count)
    return (; output = only(unique(single.outputs)), get_cost = field -> compute_round_cost(single, double, field, round_count))
end

"Measure 2: a call that selects one of 400 methods after its first time, against the same program in stock Julia."
function measure_call_time()
    # Julia needs about 2 s to start and compile, with a spread of about 50 ms, so its rounds need seconds.
    kind_counts, julia_rounds = [1, 2, 16, 400], [20_000, 20_000, 3000, 3000]
    mktempdir() do folder
        programs = map(kind_counts) do kind_count
            path = joinpath(folder, "Calls$kind_count.gl")
            write(path, make_call_program(kind_count))
            MeasureProgram(path, "run_calls", 5000)
        end
        with_new_server(folder; seed = 1) do send
            for (kind_count, program) in zip(kind_counts, programs)
                rounds_text = read(joinpath(MEASURE_FOLDER, "Rounds.gl"), String)
                send_checked(send, "branch", "calls-$kind_count", "main")
                send_checked(send, "set", "calls-$kind_count"; input = "# group Rounds.gl\n$rounds_text\n# group Calls.gl\n$(read(program.file, String))")
                send_checked(send, "build", "calls-$kind_count", "run_calls(Vector{String})", joinpath(folder, "calls-$kind_count"))
            end
        end
        # Two programs run at the same time, because a process of Julia needs about 700 MB.
        times = asyncmap(kind_counts, programs, julia_rounds; ntasks = 2) do kind_count, program, julia_round_count
            path = joinpath(folder, "calls-$kind_count")
            readchomp(make_giulia_command(path, program, 3)) == readchomp(make_julia_command([(program, 3)])) || error("Giulia and Julia write other numbers")
            giulia = count_rounds(count -> make_giulia_command(path, program, count), program.round_count, 5)
            julia = count_rounds(count -> make_julia_command([(program, count)]), julia_round_count, 3)
            return giulia.get_cost(:processor_ns) / CALLS_OF_ROUND, julia.get_cost(:processor_ns) / CALLS_OF_ROUND
        end
        return all([print_limit("measure 2: a call that selects one of $METHOD_COUNT methods, values of $kind_count types, against Julia", giulia, julia, "ns")
                    for (kind_count, (giulia, julia)) in zip(kind_counts, times)])
    end
end

"The last `main` before the merge of the branch `abstract-types`."
const COMMIT_BEFORE = "877a0ba"

"The compiler of a folder of Giulia as a program of the measure, with its own `compile_text`, which stands in `SelfCompileTest.jl` in the folder of `COMMIT_BEFORE`."
function read_compiler_program(project)
    folder = joinpath(project, "compiler")
    files = ["# group $file\n" * read(joinpath(folder, file), String) for file in filter(endswith(".gl"), readdir(folder))]
    tests = join(read(path, String) for path in joinpath.(project, "test", ["CompilerExecutable.jl", "SelfCompileTest.jl"]) if isfile(path))
    compile_text = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, tests)[1]
    measure_files = ["# group $file\n" * read(joinpath(MEASURE_FOLDER, file), String) for file in ("Rounds.gl", "CompilerRounds.gl")]
    return join([files; "# group compile.gl\n" * compile_text; measure_files], '\n')
end

"Build a program with the server at a path, and return the path of its executable."
function build_with_server(server, program)
    folder = mktempdir()
    process = open(pipeline(addenv(`$server start $folder`, "GIULIA_SEED" => "1"); stderr))
    try
        startswith(readline(process), "The server is ready.") || error("the server did not start")
        send(arguments...; input = "") = send_command(folder, arguments...; input)
        send_checked(send, "set", "main"; input = program)
        send_checked(send, "build", "main", "run_compiler_rounds(Vector{String})", joinpath(folder, "compiler"))
        return joinpath(folder, "compiler")
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"""
Measure 5: the compiler compiles the source of the compiler of `COMMIT_BEFORE`, which uses no part of this plan. The compiler of that commit is also built by
the system of today, so the report shows apart what the new machine code costs and what the new work of the compiler costs.
"""
function measure_compiler_time()
    project, round_count = dirname(@__DIR__), 2
    old_project = mktempdir()
    run(pipeline(`git -C $project archive $COMMIT_BEFORE`, `tar -x -C $old_project`))
    depot = mktempdir()
    old_julia = addenv(`$(Base.julia_cmd()) --startup-file=no --threads=$(Sys.EFFECTIVE_CPU_THREADS) --project=$old_project $(joinpath(old_project, "server", "build.jl"))`,
                       "JULIA_DEPOT_PATH" => join([depot; DEPOT_PATH], ':'))
    old_server, server = last(split(readchomp(old_julia), '\n')), get_server_program()
    old_program, program = read_compiler_program(old_project), read_compiler_program(project)
    source = joinpath(old_project, "source.gl")
    write(source, join((read(joinpath(old_project, "compiler", file), String) for file in filter(endswith(".gl"), readdir(joinpath(old_project, "compiler")))), '\n'))
    function measure(name, path)
        rounds = count_rounds(count -> `$path $count $source`, round_count, 5)
        print_number("measure 5: $name, instructions", rounds.get_cost(:instructions) / 1e9, "* 10^9")
        print_number("measure 5: $name, processor time", rounds.get_cost(:processor_ns) / 1e6, "ms")
        return rounds
    end
    before = measure("$COMMIT_BEFORE built by its own system", build_with_server(old_server, old_program))
    rebuilt = measure("$COMMIT_BEFORE built by the system of today", build_with_server(server, old_program))
    before.output == rebuilt.output || error("the compiler of $COMMIT_BEFORE writes another code when the system of today builds it")
    today = measure("the compiler of today", build_with_server(server, program))
    return print_limit("measure 5: a round of the compiler of today against $COMMIT_BEFORE", today.get_cost(:processor_ns) / before.get_cost(:processor_ns), 1.05, "times")
end

"""
A program with two tests. Each one calls a function with two values of open types 10,000 times: `test_many` with 10,000 different pairs of types, and
`test_one` always with the same pair. Each test writes into a file how many kB of memory its process has alone more after the calls than before them.
"""
make_memory_program(folder) = make_items(100) * join("function meet(item::Item$index, other::Item)::Int\n    return item.size + $(rem(index, 5))\nend\n" for index in 1:100) * """
    const LIBC = "libc.so.6"
    function make_items()::Vector{Item}
        items = Item[]
    """ * join("    push!(items, Item$index($index))\n" for index in 1:100) * """
        return items
    end
    function call_with_pairs(items::Vector{Item}, kind_count::Int)::Int
        sum = 0
        for index in 0:99
            for other in 0:99
                sum = sum + meet(items[rem(index, kind_count) + 1], items[rem(other, kind_count) + 1])
            end
        end
        return sum
    end
    # The number in the line `Private_Dirty:` of `/proc/self/smaps_rollup`, in kB.
    function read_private_memory()::Int
        bytes = UInt8[]
        for index in 1:4096
            push!(bytes, UInt8(0))
        end
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), "/proc/self/smaps_rollup", Int32(0))
        ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 4095)
        ccall((:close, LIBC), Int32, (Int32,), file)
        name = "Private_Dirty:"
        place = 1
        matching = 0
        while matching < ncodeunits(name)
            if bytes[place] == codeunit(name, matching + 1)
                matching = matching + 1
            else
                matching = 0
            end
            place = place + 1
        end
        number = 0
        while bytes[place] != UInt8(107)
            if bytes[place] != UInt8(32)
                number = 10 * number + Int(bytes[place]) - 48
            end
            place = place + 1
        end
        return number
    end
    function write_growth(path::String, number::Int)
        bytes = UInt8[]
        rest = number
        while length(bytes) < 8
            push!(bytes, UInt8(48 + rem(rest, 10)))
            rest = div(rest, 10)
        end
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32, Int32), path, Int32(577), Int32(420))
        ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, length(bytes))
        ccall((:close, LIBC), Int32, (Int32,), file)
        return
    end
    function measure_growth(path::String, kind_count::Int)::Int
        items = make_items()
        read_private_memory()
        call_with_pairs(items, 1)
        before = read_private_memory()
        sum = call_with_pairs(items, kind_count)
        write_growth(path, read_private_memory() - before)
        return sum
    end
    # A test writes the number that it measured into a file.
    function test_many()
        declares(outside_effect)
        return measure_growth("$(joinpath(folder, "many"))", 100) == 525000
    end
    function test_one()
        declares(outside_effect)
        return measure_growth("$(joinpath(folder, "one"))", 1) == 20000
    end
    """

"Measure 6: the memory that a test process has alone after 10,000 different selections, against a process with one."
function measure_selection_memory()
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            answer = send_checked(send, "set", "main"; input = make_memory_program(folder))
            contains(answer, "\"passed\": 2, \"outside_count\": 2, \"problems\": [], \"blocked\": []") || error("a test did not pass: $(last(answer, 1000))")
        end
        # The digits are in the opposite order.
        many, one = (parse(Int, reverse(read(joinpath(folder, name), String))) for name in ("many", "one"))
        print_number("measure 6: a test process with 10,000 calls and one selection", one, "kB")
        return print_limit("measure 6: a test process with 10,000 different selections, more than with one", many - one, 1024, "kB")
    end
end

const LIMITS = ["edit" => measure_edit_time, "call" => measure_call_time, "compiler" => measure_compiler_time, "memory" => measure_selection_memory]

function main(mode = "", arguments...)
    mode == "edits" && return print_edits(parse(Int, get(arguments, 1, "100")))
    names = isempty(arguments) ? first.(LIMITS) : collect(arguments)
    mode == "limits" && issubset(names, first.(LIMITS)) || error("the arguments are `edits [<callers>]` or `limits [<measure>]...`")
    println("load of the machine ", round(Sys.loadavg()[1]; digits = 1), " of ", Sys.CPU_THREADS, " hardware threads")
    build_counter()
    return all([measure() for (name, measure) in LIMITS if name in names])
end

exit(main(ARGS...) ? 0 : 1)
