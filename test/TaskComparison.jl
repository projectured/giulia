# Random programs with tasks, compared with stock Julia, and the reports of random edits of such programs.
#
# Each function writes lines into one log: the number of a statement, a value, which can be a random number, and the scoped value there. A task that goes on too early or too late changes
# the order of the lines. Each function calls only functions before it, and each loop has at most 3 passes. The first task gives values and turns to the
# others for some time, and then it stops those that still wait. It never waits, so each run ends.

load_helpers("Example", "LanguageRun", "LanguageText", "ServerUse")

const TASK_LIBRARY = join(map(read_library_group, ("task.gl", "channel.gl", "exception.gl", "asyncmap.gl")), "\n")
# The names of the library that Julia writes with a module, or not at all.
const JULIA_TYPES = """
    const LockedCondition = Threads.Condition
    const Event = Base.Event
    const ConcurrencyViolationError = Base.ConcurrencyViolationError
    const reset = Base.reset
    const Lockable = Base.Lockable
    const Semaphore = Base.Semaphore
    const acquire = Base.acquire
    const release = Base.release
    """

const DESCRIBE_TEXT = TEXT_FUNCTIONS * """
    struct NotFound <: Exception
        place::Int
    end

    function describe(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value === nothing
            return "nothing"
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value isa Symbol
            if value === :done
                return "done"
            elseif value === :failed
                return "failed"
            elseif value === :runnable
                return "runnable"
            elseif value === :ok
                return "ok"
            elseif value === :timed_out
                return "timed_out"
            end
            return "another symbol"
        elseif value isa NotFound
            return combine_texts(["place", make_number_text(value.place)])
        elseif value isa ConcurrencyViolationError
            return combine_texts(["violation:", value.msg])
        elseif value isa InvalidStateException
            return combine_texts(["state:", value.msg])
        elseif value isa ErrorException
            return combine_texts(["error:", value.msg])
        elseif value isa EOFError
            return "closed"
        elseif value isa ArgumentError
            return "argument"
        elseif value isa InexactError
            return "inexact"
        elseif value isa TaskFailedException
            return combine_texts(["task(", describe(value.task.exception), ")"])
        elseif value isa CapturedException
            return combine_texts(["captured(", describe(value.ex), ")"])
        elseif value isa Task
            return "task"
        end
        return "another value"
    end
    """

const WORLD_TEXT = DESCRIBE_TEXT * """
    const DEPTH = ScopedValue(0)
    mutable struct World
        log::Vector{String}
        tasks::Vector{Task}
        locks::Vector{ReentrantLock}
        conditions::Vector{Base.Condition}
        guarded::Vector{LockedCondition}
        events::Vector{Event}
        channels::Vector{Channel}
        semaphores::Vector{Semaphore}
    end
    function note!(world::World, place::Int, value)
        push!(world.log, combine_texts([make_number_text(place), ":", describe(value), ":", make_number_text(DEPTH[])]))
        return nothing
    end
    function get_index(number::Int, count::Int)
        return rem(rem(number, count) + count, count) + 1
    end
    function get_other(world::World, number::Int)
        return world.tasks[get_index(number, length(world.tasks))]
    end
    function has_open_task(world::World)
        for task in world.tasks
            if !istaskdone(task)
                return true
            end
        end
        return false
    end
    function help!(world::World, number::Int)
        for condition in world.conditions
            notify(condition, number; all = false)
        end
        for condition in world.guarded
            if trylock(condition)
                notify(condition, number)
                unlock(condition)
            end
        end
        for event in world.events
            notify(event)
        end
        for channel in world.channels
            if length(world.tasks) >= 60
                return nothing
            elseif isready(channel)
                push!(world.tasks, @async note!(world, number, take!(channel)))
            elseif isopen(channel)
                push!(world.tasks, @async put!(channel, number))
            end
        end
        return nothing
    end
    function finish!(world::World, has_stops::Bool)
        round = 0
        while has_open_task(world) && round < 600
            round = round + 1
            yield()
            if round < 300 && rem(round, 6) == 0
                help!(world, 1000 + round)
            end
            if has_stops && round > 300 && rem(round, 10) == 0
                for index in 1:length(world.tasks)
                    task = world.tasks[index]
                    if !istaskdone(task)
                        schedule(task, NotFound(900 + index); error = true)
                    end
                end
            end
        end
        for index in 1:length(world.tasks)
            task = world.tasks[index]
            if istaskdone(task)
                note!(world, 0 - index, task.exception)
            end
        end
        for owned in world.locks
            note!(world, 0, islocked(owned))
        end
        note!(world, 0, round)
        return join_texts(world.log, " ")
    end
    function make_world()
        owned = ReentrantLock()
        return World(String[], Task[], [ReentrantLock(), owned], [Base.Condition(), Base.Condition()], [LockedCondition(), LockedCondition(owned)], [Event(), Event(true)],
                     [Channel(0), Channel(1), Channel(3)], [Semaphore(1), Semaphore(2)])
    end
    """

mutable struct TaskGenerator
    const random::MersenneTwister
    const has_exceptions::Bool               # whether a statement can throw or stop a task
    const uses_test::Bool                    # whether a statement can use the clock and the files of a test
    function_count::Int                      # the functions that the text can call: f1 to this number
    call_count::Int                          # the calls and the new tasks that the function can still hold
    place::Int                               # gives each line of the log and each variable a number of its own
end

choose(generator::TaskGenerator, values) = rand(generator.random, values)
make_place!(generator::TaskGenerator) = generator.place += 1

"""
The parts of the text of a random program, without the library and `WORLD_TEXT`: 1 to 4 functions `f1`, `f2` and so on, and one function `run` that starts some
tasks with them. With `uses_test`, it has the clock, the files and the first random numbers of a test, so only a test can run it.
"""
function make_task_functions(random; has_exceptions = true, uses_test = false)
    generator = TaskGenerator(random, has_exceptions, uses_test, 0, 0, 0)
    functions = map(1:choose(generator, 1:4)) do index
        generator.call_count = 4
        body = make_task_statements(generator, ["x"], 1, false, false, false)
        generator.function_count = index
        "function f$index(world::World, x::Int)::Int\n    total = x\n$(body)    note!(world, $(make_place!(generator)), total)\n    return total\nend\n"
    end
    starts = ["    push!(world.tasks, @async f$(choose(generator, 1:length(functions)))(world, ncodeunits(text) + $number))\n" for number in 0:choose(generator, 1:4)]
    run = "function run(text::String)\n$(uses_test ? "" : "    Random.seed!(ncodeunits(text))\n")    world = make_world()\n$(join(starts))    return finish!(world, $has_exceptions)\nend\n"
    return [functions; run]
end

"A value of the type `Int`. `names` holds the variables of the text."
make_task_number(generator, names) =
    choose(generator, (() -> string(choose(generator, -3:9)), () -> choose(generator, names), () -> "total", () -> "DEPTH[]", () -> "length(world.tasks)",
                       () -> "($(choose(generator, names)) + $(choose(generator, 1:5)))", () -> "(total - $(choose(generator, names)))", () -> "rem(total * 3, 7)"))()

"A statement that uses the clock or the files of a test."
function make_test_statement(generator, number, make_line)
    path() = "get_path($(number()))"
    get_time() = choose(generator, ("0", "0.001", "0.004", "0.05", "3"))
    use_file(action) = make_line("use_file(() -> $action)")
    channel = "world.channels[$(choose(generator, 1:3))]"
    kind = choose(generator, 1:12)
    kind <= 2 && return "sleep($(get_time()))"
    kind == 3 && return make_line(choose(generator, ("reinterpret(Int, time())", "Int(time_ns())")))
    kind == 4 && return "wait(Timer($(get_time())))"
    kind == 5 && return make_line("timedwait(() -> isready($channel), $(get_time()))")
    kind <= 7 && return use_file("write($(path()), string($(number()), \"\\n\"))")
    kind == 8 && return use_file("read($(path()), String)")
    kind == 9 && return use_file("join(readdir(tempdir()), \",\")")
    kind == 10 && return use_file(choose(generator, ("filesize($(path()))", "Int(filemode($(path())))", "Int(stat($(path())).inode)", "reinterpret(Int, mtime($(path())))", "isfile($(path()))")))
    kind == 11 && return use_file(choose(generator, ("mktempdir()", "tempname()", "mkdir($(path()))", "mkpath($(path()))", "touch($(path()))")))
    return use_file(choose(generator, ("rm($(path()); force = true)", "cp($(path()), $(path()); force = true)", "mv($(path()), $(path()); force = true)", "symlink(\"repeat-a\", $(path()))")))
end

"""
The text of some statements of a function or a closure. `can_leave` says whether a `return` can stand here, `is_in_loop` whether a `break` can, and `is_in_catch` whether a
`rethrow()` can.
"""
function make_task_statements(generator, names, depth, can_leave, is_in_loop, is_in_catch)
    indent = "    "^depth
    lines = String[]
    inside(can_leave = can_leave, is_in_loop = is_in_loop, is_in_catch = is_in_catch; names = names) = make_task_statements(generator, names, depth + 1, can_leave, is_in_loop, is_in_catch)
    number() = make_task_number(generator, names)
    place() = make_place!(generator)
    get_part(field, count) = "world.$field[$(choose(generator, 1:count))]"
    get_flag() = choose(generator, ("true", "false"))
    # A closure starts with no loop and no `catch` around it.
    make_block() = "$(inside(true, false, false))$indent    return $(number())\n"
    for _ in 1:choose(generator, depth < 3 ? (2:7) : (1:3))
        kind = choose(generator, 1:(generator.uses_test ? 57 : 41))
        is_deep = depth >= 5
        if kind <= 3
            push!(lines, "note!(world, $(place()), $(number()))")
        elseif kind <= 5
            push!(lines, "total = total + $(number())")
        elseif kind <= 8
            push!(lines, choose(generator, ("yield()", "yield()", "for step$(place()) in 1:$(choose(generator, 2:6))\n$indent    yield()\n$(indent)end")))
        elseif kind <= 12 && generator.call_count > 0 && !is_deep
            generator.call_count -= 1
            block = make_block()
            push!(lines, "if length(world.tasks) < 25\n$indent    " * choose(generator, ("push!(world.tasks, @async begin\n$block$(indent)    end)",
                         "task$(place()) = Task(() -> begin\n$block$(indent)    end)\n$indent    push!(world.tasks, task$(generator.place))\n$indent    schedule(task$(generator.place))")) * "\n$(indent)end")
        elseif kind <= 14
            name = "other$(place())"
            action = choose(generator, generator.has_exceptions ? ("wait($name)", "note!(world, $(place()), fetch($name))", "note!(world, $(place()), istaskdone($name))", "istaskdone($name) && note!(world, $(place()), $(choose(generator, ("$name.exception", "$name.result"))))") :
                                                                  ("wait($name)", "note!(world, $(place()), fetch($name))"))
            push!(lines, "$name = get_other(world, $(number()))\n$(indent)if $name !== current_task()\n$indent    $action\n$(indent)end")
        elseif kind <= 17 && !is_deep
            name = "value$(place())"
            push!(lines, "$name = lock($(get_part("locks", 2))) do\n$(make_block())$(indent)end", choose(generator, ("total = $name::Int", "total = total + $name::Int")))
        elseif kind == 18 && !is_deep
            owned = get_part("locks", 2)
            push!(lines, "if trylock($owned)\n$(inside(false, false))$indent    unlock($owned)\n$(indent)end")
        elseif kind == 19
            push!(lines, "note!(world, $(place()), wait($(get_part("conditions", 2))))")
        elseif kind <= 21
            is_error = generator.has_exceptions && choose(generator, 1:4) == 1
            push!(lines, "note!(world, $(place()), notify($(get_part("conditions", 2)), $(is_error ? "NotFound($(number()))" : number()); all = $(get_flag()), error = $is_error))")
        elseif kind == 22
            condition = get_part("guarded", 2)
            push!(lines, choose(generator, ("lock($condition) do\n$indent    note!(world, $(place()), wait($condition))\n$(indent)end", "lock($condition) do\n$indent    notify($condition, $(number()))\n$(indent)end")))
        elseif kind == 23
            event = get_part("events", 2)
            push!(lines, choose(generator, ("wait($event)", "notify($event)", "notify($event)", "reset($event)")))
        elseif kind <= 26
            push!(lines, "note!(world, $(place()), put!($(get_part("channels", 3)), $(number())))")
        elseif kind <= 29
            push!(lines, "note!(world, $(place()), $(choose(generator, ("take!", "take!", "take!", "isready")))($(get_part("channels", 3))))")
        elseif kind == 30 && !is_deep
            name = "value$(place())"
            push!(lines, "$name = $(choose(generator, ("with(DEPTH => $(number()))", "with(DEPTH => $(number()))", "disable_sigint()"))) do\n$(make_block())$(indent)end", "total = total + $name::Int")
        elseif kind <= 32 && !is_deep && generator.has_exceptions
            # A `return`, `break` or `continue` that leaves the block of a `finally` is an error.
            has_finally = choose(generator, 1:5) <= 2
            text = "try\n$(inside())"
            if !has_finally || choose(generator, 1:5) > 1
                text *= "$(indent)catch exception\n$indent    note!(world, $(place()), exception)\n$(inside(can_leave, is_in_loop, true))"
            end
            has_finally && (text *= "$(indent)finally\n$(inside(false, false, false))")
            push!(lines, "$text$(indent)end")
        elseif kind == 33 && generator.has_exceptions
            name = "other$(place())"
            push!(lines, "if $(number()) > $(number())\n$indent    $(choose(generator, ("throw(NotFound($(number())))", "error(\"far\")", is_in_catch ? "rethrow()" : "unlock(world.locks[1])", "close($(get_part("channels", 3)))")))\n$(indent)end",
                  "$name = get_other(world, $(number()))\n$(indent)if $name !== current_task() && !istaskdone($name)\n$indent    schedule($name, NotFound($(number())); error = true)\n$(indent)end")
        elseif kind == 34 && depth < 4
            name = "i$(place())"
            push!(lines, "for $name in 1:$(choose(generator, 1:3))\n$(inside(can_leave, true, is_in_catch; names = [names; name]))$(indent)end")
        elseif kind == 35 && generator.function_count > 0 && generator.call_count > 0
            generator.call_count -= 1
            push!(lines, "total = $(choose(generator, ("", "total + ")))f$(choose(generator, 1:generator.function_count))(world, $(number()))")
        elseif kind == 36 && (can_leave || is_in_loop)
            leaves = [can_leave ? ["return total", "return DEPTH[]"] : String[]; is_in_loop ? ["break", "continue"] : String[]]
            push!(lines, "if $(number()) < $(number())\n$indent    $(choose(generator, leaves))\n$(indent)end")
        elseif kind == 37
            push!(lines, choose(generator, ("total = total + rand(-5:5)", "Random.seed!($(number()))")))
        elseif kind >= 42
            push!(lines, make_test_statement(generator, number, value -> "note!(world, $(place()), $value)"))
        elseif kind == 40 && generator.call_count > 0 && !is_deep
            generator.call_count -= 1
            name = "item$(place())"
            block = "$(inside(true, false, false; names = [names; name]))$indent    return $(choose(generator, (number(), name)))\n"
            items = join((number() for _ in 1:choose(generator, 1:4)), ", ")
            push!(lines, "for result$(place()) in asyncmap(($name::Int) -> begin\n$block$(indent)end, [$items]; ntasks = $(choose(generator, 0:3)))\n$indent    note!(world, $(generator.place), result$(generator.place))\n$(indent)end")
        elseif kind == 41 && !is_deep
            semaphore = get_part("semaphores", 2)
            if generator.has_exceptions && choose(generator, 1:3) == 1
                push!(lines, "$(choose(generator, ("acquire", "release")))($semaphore)")
            else
                name = "value$(place())"
                push!(lines, "$name = acquire($semaphore) do\n$(make_block())$(indent)end", "total = total + $name::Int")
            end
        elseif kind in (38, 39)
            # Each task has its own numbers. The bits of a float say more than its text.
            count = choose(generator, 1:12)
            value = choose(generator, ("rand(1:$(choose(generator, (6, 1000, typemax(Int)))))", "rand([$(join((number() for _ in 1:choose(generator, 1:4)), ", "))])", "reinterpret(Int, rand())",
                                       "reinterpret(Int, rand($count)[$count])", "rand(-3:3, $count)[$count]"))
            push!(lines, "note!(world, $(place()), $value)")
        end
    end
    return join("$indent$line\n" for line in lines)
end

"""
The calls of a program whose results in Giulia with the library differ from those of Julia with its own functions. A run where each task waits is a difference,
because Julia waits there without an end.
"""
function find_task_differences(text, calls; time_limit = 0.5, settings...)
    results = run_calls(compile_program(TASK_LIBRARY * "\n" * text; settings...), calls; time_limit)
    has_no_end(result) = result.text == "each task waits for another one"
    any(has_no_end, results) && return [(call, "an end", result) for (call, result) in zip(calls, results) if has_no_end(result)]
    program_module = define_in_julia(JULIA_TYPES * "\n" * text; is_interpreted = true)
    return [(call, expected, result) for (call, result) in zip(calls, results) if !has_reached_limit(result) for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)]
end

"Run `count` random programs with tasks, and compare each call with stock Julia."
function compare_task_programs(random, count)
    calls = different = 0
    for _ in 1:count
        text = join(make_task_functions(random), "\n")
        program_calls = ["run" => "x"^size for size in 0:7]
        settings = (; copy_limit = rand(random, (Compiler.COPY_LIMIT, 0)), safety_level = rand(random, 1:2))
        # A search for free memory runs after some values, after each value, or at each check of the code too.
        searches = ("GIULIA_SEARCH_EACH" => rand(random, ("1", "100")), "GIULIA_SEARCH_EACH_CHECKS" => rand(random, (nothing, nothing, "1")))
        differences = withenv(() -> find_task_differences(WORLD_TEXT * "\n" * text, program_calls; settings...), searches...)
        calls += length(program_calls)
        different += length(differences)
        isempty(differences) || println("These calls differ with $settings: ", join(differences, '\n'), "\nin the program:\n$text\n")
    end
    return (; calls, different)
end

"Change one line of a function: take it away, have it two times, or add a statement after it."
function change_task_function(random, text)
    lines = split(text, '\n')
    places = findall(contains(r"^ +(note!|total = |yield|notify|reset).*\)?$"), lines)
    filter!(place -> !endswith(lines[place], r"(do|begin)") && lines[place] != "    total = x", places)
    isempty(places) && return text
    place = rand(random, places)
    indent = match(r"^ +", lines[place]).match
    added = rand(random, (SubString{String}[], [lines[place], lines[place]], [lines[place], indent * "total = total + 1"], [lines[place], indent * "yield()"]))
    startswith(strip(lines[place]), "total = value") && isempty(added) && return text
    return join([lines[1:place-1]; added; lines[place+1:end]], '\n')
end

"""
Change a line of one function of each of `count` random programs with tasks, and ask for the report of the test that then fails. The report must name this function or one of its
closures. A throw that leaves a changed call ends the run of a report, so these programs have no exceptions.
"""
function compare_task_reports(random, count)
    calls = different = 0
    for _ in 1:count
        functions = make_task_functions(random; has_exceptions = false)
        program = TASK_LIBRARY * "\n" * WORLD_TEXT * "\n" * join(functions, "\n")
        expected = only(run_calls(compile_program(program), ["run" => "x"]))
        place = rand(random, 1:length(functions)-1)
        edit = change_task_function(random, functions[place])
        answer = with_server() do server
            test = "function test_run()\n    return run(\"x\") == \"$(expected.text)\"\nend\n"
            for text in (program * test, edit)
                change = ask_server(server, "set", "main"; input = text)
                contains(change.text, "\"errors\": []") || error("the edit gives $(change.text) in\n$text")
                ask_server(server, "test", "main")
            end
            return ask_server(server, "explain", "main", "test_run()").text
        end
        contains(answer, "\"outcome\": \"passed\"") && continue
        calls += 1
        contains(answer, Regex("\"first_difference\": \\{\"call\": \"(closure \\d+ of )?f$place\\(")) && continue
        different += 1
        println("The report of a change of f$place names something else: $answer\nThe function after the change:\n$edit\nand the program before it:\n$(join(functions, "\n"))\n")
    end
    return (; calls, different)
end

"Both comparisons: `count` random programs, and the reports of random edits of `report_count` other ones."
function compare_tasks(random, count, report_count)
    programs, reports = compare_task_programs(random, count), compare_task_reports(random, report_count)
    return (; calls = programs.calls + reports.calls, different = programs.different + reports.different)
end
