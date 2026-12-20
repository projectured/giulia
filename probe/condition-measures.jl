# The measures of step 6 of the plan plan/pending/a-method-says-what-it-requires-and-provides.md, with the limits of its section 11:
#
#   1  the compile of the compiler by its machine code, before and after each land of the plan, of the source before the land
#   2  a loop that calls a method with `requires(0 <= part && part <= whole)` in an executable at level 2, against the same method with `if` and `error`,
#      and against the method without a check
#   3  the executable of the method with the condition at level 0, against the executable of the method without it
#   4  `test --safety 1` after a `test`, when the code of both levels exists, with 10,000 functions of which 1,000 have a condition, against a `test`
#      after a `test`
#   5  the size of the executable of a program without conditions, before and after each land
#   6  the compile of the compiler with the conditions in its source, by its machine code built at level 2 and at level 0
#
# Run: julia --startup-file=no --project probe/condition-measures.jl [<number of a measure> ...]
#      julia --startup-file=no --project=<checkout> probe/condition-measures.jl compile <folder of the compiler> <files> <count>
#
# The first form makes a worktree of each commit in /var/tmp/giulia-condition-measures, runs the measures of the numbers or all six, adds the report
# to /var/tmp/giulia-condition-measures/report, and removes the worktrees. The second form is one process of measures 1 and 6: it compiles the files
# of a folder, whose names come with commas between them, with the machine code of the compiler of its checkout, `count` times after one more run.
# Each process of measures 1 and 6 runs on two fixed cores, and the two machine codes of a measure run in turns, two rounds of 7 compiles each.

using Giulia

const ROOT = dirname(@__DIR__)
const WORK = "/var/tmp/giulia-condition-measures"
const COMPILE_COUNT = 7
const ROUNDS = 2
# Each land of the plan, with the commit of `main` before it. Step 5 came to `main` as a merge of `main` into the branch, so `main` before it is the
# second parent of the merge.
const LANDS = [("83e1033", "bee758b", "steps 1 to 3"), ("9a8d438", "3c1515b", "step 4"), ("bc860a5", "932e76e", "step 5")]

median(values) = (sorted = sort(values); n = length(sorted); isodd(n) ? sorted[(n + 1) ÷ 2] : (sorted[n ÷ 2] + sorted[n ÷ 2 + 1]) / 2)

# ------------------------------------------------------------------------------------------------------------------ one compile process

"The time in seconds of the part of one compile that runs in the machine code of the compiler, and of the whole compile with LLVM."
function measure_compile(source::String)
    compiler = Giulia.Compiler
    start = time_ns()
    program = compiler.make_program()
    reading = compiler.read_definitions(source, program.names)
    isempty(reading.error_lines) || error("the source has errors")
    get_text(definition) = String(codeunits(source)[definition.first:definition.last])
    foreach(definition -> compiler.set_definition!(program, definition.slot, get_text(definition)), reading.definitions)
    compiler.update_program!(program)
    functions = filter(definition -> compiler.find_function_name(program, definition.slot) != 0, reading.definitions)
    slots = [program.names.texts[definition.slot] for definition in functions]
    numbers = Dict(slot => length(slots) + 1 - index for (index, slot) in enumerate(slots))
    foreach(definition -> Giulia.compute_llvm_text(compiler, program, definition.slot, numbers), functions)
    foreach(definition -> Giulia.compute_signature(compiler, program, definition), functions)
    compiler_end = time_ns()
    whole = @elapsed Giulia.compile_compiler(compiler, source)
    return (compiler = (compiler_end - start) / 1e9, whole = whole)
end

function run_compile_process(folder::String, files::String, count::Int)
    source = join((read(joinpath(folder, file * ".gl"), String) for file in split(files, ',')), "\n")
    measure_compile(source)
    runs = [measure_compile(source) for _ in 1:count]
    println("compiler ", join((run.compiler for run in runs), ' '))
    println("whole ", join((run.whole for run in runs), ' '))
end

# ------------------------------------------------------------------------------------------------------------------ the worktrees

"The worktree of a commit, made when it is not there, with the package compiled."
function make_worktree(name::String, commit::String)
    folder = joinpath(WORK, name)
    isdir(folder) || run(`git -C $ROOT worktree add --detach $folder $commit`)
    run(`julia --startup-file=no --project=$folder -e "using Giulia"`)
    return folder
end

"A worktree of `HEAD` whose package builds the machine code of the compiler at level 0."
function make_level_0_worktree()
    folder = joinpath(WORK, "level-0")
    if !isdir(folder)
        run(`git -C $ROOT worktree add --detach $folder HEAD`)
        path = joinpath(folder, "src", "CompilerCode.jl")
        text = read(path, String)
        line = "    program = compiler.make_program()\n"
        occursin(line, text) || error("the build of the compiler has another form")
        write(path, replace(text, line => line * "    compiler.set_input!(program, compiler.ASK_SETTING, compiler.get_number!(program.names, " *
                                                 "compiler.SAFETY_LEVEL), \"0\")\n"; count = 1))
    end
    run(`julia --startup-file=no --project=$folder -e "using Giulia"`)
    return folder
end

remove_worktrees() = foreach(folder -> run(`git -C $ROOT worktree remove --force $(joinpath(WORK, folder))`),
                             filter(name -> isdir(joinpath(WORK, name, ".git")) || isfile(joinpath(WORK, name, ".git")), readdir(WORK)))

"The files of the compiler of a checkout, in its order."
read_compiler_files(folder::String) =
    join(eval(Meta.parse(match(r"const FILES = (\[[^\]]*\])", read(joinpath(folder, "src", "CompilerInJulia.jl"), String))[1])), ',')

"The two cores that this process may use first."
function find_cores()
    allowed = match(r"Cpus_allowed_list:\s*(\S+)", read("/proc/self/status", String))[1]
    cores = Int[]
    for part in split(allowed, ',')
        bounds = parse.(Int, split(part, '-'))
        append!(cores, bounds[1]:bounds[end])
    end
    return join(cores[1:min(2, length(cores))], ',')
end

"""
Measures 1 and 6: the compile of the compiler of `source_folder` by the machine code of the compiler of each of two checkouts, in turns. The medians of each
round, for the part in the machine code of the compiler and for the whole compile.
"""
function compare_compiles(first_folder::String, second_folder::String, source_folder::String)
    files, cores = read_compiler_files(source_folder), find_cores()
    medians = Dict(folder => (compiler = Float64[], whole = Float64[]) for folder in (first_folder, second_folder))
    for _ in 1:ROUNDS, folder in (first_folder, second_folder)
        output = read(`taskset -c $cores julia --startup-file=no --project=$folder $(@__FILE__) compile $(joinpath(source_folder, "compiler")) $files $COMPILE_COUNT`,
                      String)
        for part in (:compiler, :whole)
            values = parse.(Float64, split(match(Regex("^$part (.*)\$", "m"), output)[1]))
            push!(getfield(medians[folder], part), median(values))
        end
    end
    return medians[first_folder], medians[second_folder]
end

# ------------------------------------------------------------------------------------------------------------------ the server

"Start the server of a program `giulia` on a new store, give `action` a function that sends a command, and stop the server."
function with_server(action, giulia::String, store::String)
    rm(store; recursive = true, force = true)
    mkpath(store)
    process = open(pipeline(`$giulia start $store`; stderr = joinpath(WORK, "server-errors")))
    startswith(readline(process), "The server is ready.") || error("the server did not start: $(read(joinpath(WORK, "server-errors"), String))")
    function send(arguments...; input = "")
        answer = IOBuffer()
        client = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $arguments`); stdin = IOBuffer(input), stdout = answer))
        return client.exitcode, String(take!(answer))
    end
    try
        return action(send)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"Put a program into the branch `main` of a server, from the newest program of the branch."
function set_program(send, program::String)
    number = something(match(r"^# program (\d+)", last(send("show", "main"))), ("0",))[1]
    return send("set", "main", "--from", number; input = program)
end

"The program `giulia` of a checkout, built from its source."
build_server(folder::String) =
    String(chomp(read(`julia --startup-file=no --project=$folder -e "using Giulia; print(Giulia.build_server(ARGS[1]))" $(joinpath(folder, "build"))`, String)))

"Build a function of a program into an executable, at a level or at the default one, and return its path."
function build_executable(giulia::String, name::String, program::String, start::String; level = "")
    path = joinpath(WORK, name)
    with_server(giulia, joinpath(WORK, "store-$name")) do send
        code, answer = set_program(send, program)
        code == 0 || error("the program of $name was refused: $answer")
        arguments = isempty(level) ? String[] : ["--safety", level]
        code, answer = send("build", "main", start, path, arguments...)
        code == 0 || error("the build of $name failed: $answer")
    end
    return path
end

# The bounds come from the count of the arguments, so LLVM can not prove `part <= whole` and must keep the check. With no arguments, the condition
# holds in each call.
const LOOP = """
    function run_loop(arguments::Vector{String})::Int
        total = 0
        count = length(arguments)
        for index in 1:(200000000 + count)
            total = total + get_share(rem(index, 50 + count), 100 - count)
        end
        return rem(total, 200)
    end
    """

const WITH_CONDITION = """
    function get_share(part::Int, whole::Int)
        requires(0 <= part && part <= whole)
        return part * 100 + whole
    end
    """

const WITH_ERROR = """
    function get_share(part::Int, whole::Int)
        if !(0 <= part && part <= whole)
            error("the caller broke the condition")
        end
        return part * 100 + whole
    end
    """

const WITHOUT_CONDITION = """
    function get_share(part::Int, whole::Int)
        return part * 100 + whole
    end
    """

"Measure 2: the median and the range of the runs of each of the three executables, in turns: with `requires`, with `if` and `error`, and without a check."
function compare_loops(giulia::String)
    paths = [build_executable(giulia, "loop-condition", WITH_CONDITION * LOOP, "run_loop(Vector{String})"; level = "2"),
             build_executable(giulia, "loop-error", WITH_ERROR * LOOP, "run_loop(Vector{String})"; level = "2"),
             build_executable(giulia, "loop-without", WITHOUT_CONDITION * LOOP, "run_loop(Vector{String})"; level = "2")]
    times = [Float64[] for _ in paths]
    for _ in 1:COMPILE_COUNT, index in eachindex(paths)
        push!(times[index], @elapsed run(ignorestatus(`$(paths[index])`)))
    end
    return [(median(values), extrema(values)) for values in times]
end

"Measure 3: whether the executables at level 0 of the method with the condition and of the method without it have the same bytes."
function compare_level_0(giulia::String)
    with_condition = read(build_executable(giulia, "level-0-condition", WITH_CONDITION * LOOP, "run_loop(Vector{String})"; level = "0"))
    without = read(build_executable(giulia, "level-0-without", WITHOUT_CONDITION * LOOP, "run_loop(Vector{String})"; level = "0"))
    return with_condition == without, length(with_condition), length(without)
end

"""
Measure 4: the times of `test --safety 1` after a `test`, when the code of both levels exists, and the times of a `test` after a `test`, which has no
change of level. With `has_conditions`, each tenth function has a condition; without it, no function has one.
"""
function measure_many_functions(giulia::String, has_conditions::Bool)
    texts = String[]
    for index in 1:10_000
        condition = has_conditions && rem(index, 10) == 0 ? "    requires(x >= 0)\n" : ""
        push!(texts, "function f$index(x::Int)\n$(condition)    return x + $index\nend\n")
    end
    for test in 1:100
        calls = join(("f$index(1)" for index in (100 * test - 99):(100 * test)), " + ")
        push!(texts, "function test_$test()\n    return $calls > 0\nend\n")
    end
    times, same_level_times = Float64[], Float64[]
    with_server(giulia, joinpath(WORK, "store-many")) do send
        code, answer = set_program(send, join(texts))
        code == 0 || error("the program of 10,000 functions was refused: $answer")
        first(send("test", "main")) == 0 || error("the tests of 10,000 functions did not pass")
        send("test", "main", "--safety", "1")
        for _ in 1:COMPILE_COUNT
            send("test", "main")
            push!(same_level_times, @elapsed send("test", "main"))
            push!(times, @elapsed send("test", "main", "--safety", "1"))
        end
    end
    return (median(times), extrema(times)), (median(same_level_times), extrema(same_level_times))
end

# The program of measure 5, without conditions: it counts the bytes of its arguments.
const COUNT_BYTES = """
    function count_bytes(arguments::Vector{String})::Int
        total = 0
        for argument in arguments
            total = total + ncodeunits(argument)
        end
        return rem(total, 200)
    end
    """

# ------------------------------------------------------------------------------------------------------------------ the report

format_seconds(value) = string(round(value; digits = 4), " s")
format_change(before, after) = string(round(100 * (after - before) / before; digits = 1), " %")

function run_measures(parts::Vector{Int})
    mkpath(WORK)
    report = IOBuffer()
    say(texts...) = (println(report, texts...); println(texts...))
    try
        1 in parts && say("## Measure 1: the compile of the compiler before and after each land, of the source before it")
        for (before, after, name) in (1 in parts ? LANDS : [])
            before_folder, after_folder = make_worktree(before, before), make_worktree(after, after)
            first_medians, second_medians = compare_compiles(before_folder, after_folder, before_folder)
            say("$name ($before against $after): compiler ", join(format_seconds.(first_medians.compiler), ", "), " against ",
                join(format_seconds.(second_medians.compiler), ", "), " (", format_change(median(first_medians.compiler), median(second_medians.compiler)),
                "); whole ", join(format_seconds.(first_medians.whole), ", "), " against ", join(format_seconds.(second_medians.whole), ", "), " (",
                format_change(median(first_medians.whole), median(second_medians.whole)), ")")
        end

        if 6 in parts
            say("## Measure 6: the compile of the compiler with its conditions, by its machine code at level 2 and at level 0")
            level_0 = make_level_0_worktree()
            level_2 = make_worktree("level-2", "HEAD")
            first_medians, second_medians = compare_compiles(level_2, level_0, level_2)
            say("level 2 against level 0: compiler ", join(format_seconds.(first_medians.compiler), ", "), " against ",
                join(format_seconds.(second_medians.compiler), ", "), " (level 2 is ",
                format_change(median(second_medians.compiler), median(first_medians.compiler)), " slower); whole ",
                join(format_seconds.(first_medians.whole), ", "), " against ", join(format_seconds.(second_medians.whole), ", "))
        end

        giulia = any(in(parts), 2:4) ? build_server(ROOT) : ""
        if 2 in parts
            say("## Measure 2: a loop of 200,000,000 calls of a method with `requires` at level 2, against `if` and `error`")
            with_condition, with_error, without = compare_loops(giulia)
            format_run((value, range)) = string(format_seconds(value), " (", format_seconds(range[1]), " to ", format_seconds(range[2]), ")")
            say("requires ", format_run(with_condition), ", if and error ", format_run(with_error), ", no check ", format_run(without),
                ": requires against if and error ", format_change(with_error[1], with_condition[1]))
        end
        if 3 in parts
            say("## Measure 3: the executable at level 0 of the method with `requires`, against the method without it")
            is_same, with_size, without_size = compare_level_0(giulia)
            say(is_same ? "the same bytes, $with_size" : "other bytes: $with_size against $without_size")
        end
        if 4 in parts
            say("## Measure 4: `test --safety 1` after `test`, with 10,000 functions of which 1,000 have a condition, and of which none has one")
            for has_conditions in (true, false)
                (many_median, many_range), (same_median, same_range) = measure_many_functions(giulia, has_conditions)
                say(has_conditions ? "1,000 conditions" : "no condition", ": test --safety 1 after test: median ", format_seconds(many_median), ", ",
                    format_seconds(many_range[1]), " to ", format_seconds(many_range[2]), "; test after test: median ", format_seconds(same_median), ", ",
                    format_seconds(same_range[1]), " to ", format_seconds(same_range[2]), "; $COMPILE_COUNT runs each")
            end
        end

        5 in parts && say("## Measure 5: the executable of a program without conditions, before and after each land")
        for (before, after, name) in (5 in parts ? LANDS : [])
            sizes = map((before, after)) do commit
                server = build_server(make_worktree(commit, commit))
                filesize(build_executable(server, "count-bytes-$commit", COUNT_BYTES, "count_bytes(Vector{String})"))
            end
            say("$name ($before against $after): $(sizes[1]) B against $(sizes[2]) B, $(sizes[2] - sizes[1]) B")
        end
    finally
        open(file -> write(file, take!(report)), joinpath(WORK, "report"), "a")
        remove_worktrees()
    end
end

if first(ARGS, 1) == ["compile"]
    run_compile_process(ARGS[2], ARGS[3], parse(Int, ARGS[4]))
else
    run_measures(isempty(ARGS) ? collect(1:6) : parse.(Int, ARGS))
end
