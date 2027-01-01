# The tasks on one thread: the order, the values, the exceptions and the memory, compared with stock Julia.

load_helpers("Example", "LanguageRun", "LanguageText")

const TASK_TEXT = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        y::Float64
    end
    struct NotFound <: Exception
        place::Int
    end
    mutable struct Event
        is_free::Base.Condition
        is_set::Bool
        count::Int
    end
    function Base.wait(event::Event)
        event.count = event.count + 1
        while !event.is_set
            wait(event.is_free)
        end
        return nothing
    end
    function Base.notify(event::Event)
        event.is_set = true
        return notify(event.is_free)
    end
    function Base.fetch(event::Event)
        wait(event)
        return event.count
    end

    const DEPTH = ScopedValue(0)
    const NUMBERS = ScopedValue{Union{Vector{Int}, Nothing}}(nothing)

    function show_number(number::Int)
        return make_number_text(number)
    end
    function describe_state(state::Symbol)
        if state === :done
            return "done"
        elseif state === :failed
            return "failed"
        elseif state === :runnable
            return "runnable"
        end
        return "another symbol"
    end
    function describe(value)::String
        if value isa Int
            return show_number(value)
        elseif value isa String
            return value
        elseif value === nothing
            return "nothing"
        elseif value isa Point
            return combine_texts(["point", show_number(value.x)])
        elseif value isa NotFound
            return combine_texts(["place", show_number(value.place)])
        elseif value isa ErrorException
            return combine_texts(["error:", value.msg])
        elseif value isa TaskFailedException
            return combine_texts(["failed:", describe(value.task.exception)])
        elseif value isa InterruptException
            return "interrupt"
        elseif value isa DivideError
            return "division"
        elseif value isa Symbol
            return describe_state(value)
        elseif value isa Bool
            return show_number(Int(value))
        end
        return "another value"
    end
    function wait_all(tasks::Vector{Task})
        for task in tasks
            wait(task)
        end
        return
    end

    # ------------------------------------------------------------------------------------------------------------------- the order

    function run_order(text::String)
        log = String[]
        first = @async begin
            push!(log, "a1")
            yield()
            push!(log, "a2")
            return 5
        end
        second = @async begin
            push!(log, "b1")
            wait(first)
            push!(log, "b2")
            return 6 + ncodeunits(text)
        end
        push!(log, "main")
        push!(log, describe(fetch(second)))
        push!(log, describe(fetch(first)))
        return join_texts(log, " ")
    end
    # The program of the plan.
    function run_shared(text::String)
        total = 0
        tasks = Task[]
        for number in 1:20
            push!(tasks, @async begin
                yield()
                total = total + number * ncodeunits(text)
            end)
        end
        before = total
        wait_all(tasks)
        return join_texts([show_number(before), show_number(total)], " ")
    end
    function run_nested(text::String)
        log = String[]
        inner = Task[]
        outer = Task[]
        for index in 1:3
            push!(outer, @async begin
                push!(log, combine_texts(["o", show_number(index)]))
                for part in 1:2
                    push!(inner, @async push!(log, combine_texts(["i", show_number(index * 10 + part)])))
                    yield()
                end
                push!(log, combine_texts(["e", show_number(index)]))
            end)
        end
        wait_all(outer)
        push!(log, "outer")
        wait_all(inner)
        return join_texts(log, " ")
    end
    function run_many_wait(text::String)
        log = String[]
        first = @async begin
            yield()
            yield()
            push!(log, "first")
        end
        others = Task[]
        for index in 1:4
            push!(others, @async begin
                wait(first)
                push!(log, show_number(index))
            end)
        end
        wait_all(others)
        return join_texts(log, " ")
    end
    function run_condition(text::String)
        log = String[]
        condition = Base.Condition()
        tasks = Task[]
        for index in 1:5
            push!(tasks, @async begin
                value = wait(condition)
                push!(log, combine_texts([show_number(index), describe(value)]))
            end)
        end
        push!(log, show_number(notify(condition)))
        yield()
        push!(log, show_number(notify(condition, text; all = false)))
        push!(log, show_number(notify(condition, 7; all = ncodeunits(text) == 1)))
        yield()
        push!(log, show_number(notify(condition, Point(3, 0.5))))
        push!(log, show_number(notify(condition)))
        wait_all(tasks)
        return join_texts(log, " ")
    end
    function run_own_methods(text::String)
        log = String[]
        event = Event(Base.Condition(), false, 0)
        tasks = [(@async begin
            wait(event)
            push!(log, "woke")
        end), (@async push!(log, describe(fetch(event))))]
        yield()
        push!(log, show_number(notify(event)))
        wait(event)
        wait_all(tasks)
        push!(log, show_number(event.count))
        return join_texts(log, " ")
    end
    struct Latch
        event::Event
        name::String
    end
    function Base.wait(latch::Latch)
        wait(latch.event)
        return latch.name
    end
    function Base.notify(latch::Latch)
        return 10 + notify(latch.event)
    end
    function Base.fetch(latch::Latch)
        return combine_texts([wait(latch), "!"])
    end
    function choose_gate(event::Event, text::String)::Union{Event,Latch}
        if text == "a"
            return event
        end
        return Latch(event, text)
    end
    # Only the run knows which method each of these calls has.
    function run_open_gates(text::String)
        log = String[]
        gate = choose_gate(Event(Base.Condition(), false, 0), text)
        tasks = [(@async push!(log, describe(wait(gate)))), (@async push!(log, describe(fetch(gate))))]
        yield()
        push!(log, show_number(notify(gate)))
        push!(log, describe(wait(gate)))
        wait_all(tasks)
        return join_texts(log, " ")
    end
    function run_started_later(text::String)
        log = String[]
        task = Task(() -> begin
            push!(log, "runs")
            return 9
        end)
        push!(log, describe(task.state))
        yield()
        push!(log, describe(schedule(task) === task))
        push!(log, describe(istaskdone_here(task)))
        push!(log, describe(fetch(task)))
        push!(log, describe(istaskdone_here(task)))
        push!(log, describe(fetch(schedule(Task(get_seven)))))
        push!(log, describe(fetch(schedule(Task(get_seven), text))))
        return join_texts(log, " ")
    end
    function get_seven()
        return 7
    end
    function istaskdone_here(task::Task)
        return task.state === :done || task.state === :failed
    end
    function run_current(text::String)
        first = current_task()
        inner = @async current_task()
        found = fetch(inner)
        other = @async (current_task() === first)
        return combine_texts([describe(first === current_task()), describe(found === inner), describe(fetch(other)), describe(first.state)])
    end
    function run_yield_alone(text::String)
        yield()
        yield()
        return text
    end

    # ------------------------------------------------------------------------------------------------------------------ the values

    function find_number(text::String)
        return ncodeunits(text) * 3
    end
    function find_answer(text::String)::Any
        if text == ""
            return 8
        end
        return "yes"
    end
    function run_fetch(text::String)
        point = Point(4, 1.5)
        tasks = [(@async find_number(text)), (@async text), (@async nothing), (@async point), (@async :word), (@async 2 + 3), (@async find_answer(text))]
        texts = String[]
        for task in tasks
            push!(texts, describe(fetch(task)))
            push!(texts, describe(task.result))
            push!(texts, describe(task.state))
            push!(texts, describe(task.exception))
        end
        return join_texts(texts, " ")
    end
    function run_exact(text::String)
        half = @async 1.5
        whole = @async find_number(text)
        point = @async Point(ncodeunits(text), 2.5)
        found = fetch(point)::Point
        return show_number(Int(fetch(half)::Float64 * 2.0) + fetch(whole)::Int + found.x + Int(found.y * 2.0))
    end
    function run_no_value(text::String)
        count = 0
        task = @async begin
            count = count + 1
        end
        wait(task)
        fetch(task)
        return show_number(count)
    end
    function run_fields(text::String)
        task = @async begin
            yield()
            return 4
        end
        before = [describe(task.state), describe(task.result), describe(task.exception)]
        yield()
        wait(task)
        push!(before, describe(task.state))
        push!(before, describe(task.result))
        push!(before, describe(task.exception))
        return join_texts(before, " ")
    end

    # -------------------------------------------------------------------------------------------------------------- the exceptions

    function divide(number::Int)
        yield()
        return div(10, number)
    end
    function run_failed(text::String)
        log = String[]
        task = @async divide(ncodeunits(text))
        for round in 1:2
            try
                push!(log, describe(fetch(task)))
            catch exception
                push!(log, describe(exception))
                if exception isa TaskFailedException
                    push!(log, describe(exception.task === task))
                end
            end
        end
        push!(log, describe(task.state))
        push!(log, describe(task.exception))
        return join_texts(log, " ")
    end
    function run_passed_on(text::String)
        first = @async throw(NotFound(ncodeunits(text)))
        second = @async wait(first)
        third = @async fetch(second)
        try
            wait(third)
        catch exception
            return combine_texts([describe(exception), describe(first.state), describe(second.state)])
        end
        return "no exception"
    end
    function run_nobody_waits(text::String)
        task = @async throw(NotFound(1))
        yield()
        return describe(task.state)
    end
    function run_catch_in_task(text::String)
        log = String[]
        task = @async begin
            try
                divide(ncodeunits(text))
                push!(log, "good")
            catch exception
                yield()
                push!(log, describe(exception))
            finally
                yield()
                push!(log, "finally")
            end
            return length(log)
        end
        other = @async begin
            try
                yield()
                throw(NotFound(2))
            catch exception
                yield()
                push!(log, describe(exception))
            end
        end
        push!(log, describe(fetch(task)))
        wait(other)
        return join_texts(log, " ")
    end
    function run_stop(text::String)
        log = String[]
        condition = Base.Condition()
        task = @async begin
            try
                wait(condition)
                push!(log, "good")
            catch exception
                push!(log, describe(exception))
                rethrow()
            finally
                push!(log, "finally")
            end
        end
        kept = @async begin
            push!(log, describe(wait(condition)))
        end
        yield()
        schedule(task, InterruptException(); error = true)
        push!(log, show_number(notify(condition, 5)))
        try
            wait(task)
        catch exception
            push!(log, describe(exception))
        end
        wait(kept)
        push!(log, describe(task.state))
        return join_texts(log, " ")
    end
    # A stop reaches a task in each place where it can be: before its start, in the line, and at the end of another task.
    function run_stops(text::String)
        log = String[]
        never = @async push!(log, "never")
        schedule(never, NotFound(1); error = true)
        ready = @async begin
            yield()
            push!(log, "not here")
        end
        waits = @async wait(ready)
        last = @async begin
            yield()
            yield()
            yield()
        end
        blocked = @async wait(last)
        yield()
        schedule(ready, NotFound(2); error = true)
        schedule(blocked, NotFound(3); error = true)
        unused = Task(() -> 5)
        schedule(unused, NotFound(4); error = true)
        for task in [never, ready, waits, blocked, unused, last]
            try
                wait(task)
                push!(log, "end")
            catch exception
                push!(log, describe(exception))
            end
        end
        return join_texts(log, " ")
    end
    function run_wrong_use(text::String)
        log = String[]
        task = @async 5
        for round in 1:2
            try
                schedule(task)
            catch exception
                push!(log, describe(exception))
            end
            wait(task)
        end
        condition = Base.Condition()
        waiting = @async begin
            try
                wait(condition)
            catch exception
                push!(log, describe(exception))
            end
        end
        yield()
        push!(log, show_number(notify(condition, NotFound(8); error = true)))
        wait(waiting)
        return join_texts(log, " ")
    end
    function fail_wait(text::String)
        task = @async divide(ncodeunits(text))
        wait(task)
        return "good"
    end
    function fail_chain(text::String)
        first = @async throw(NotFound(ncodeunits(text)))
        second = @async wait(first)
        fetch(second)
        return "good"
    end
    function fail_exact(text::String)
        return show_number(fetch(@async text)::Int)
    end

    # ----------------------------------------------------------------------------------------------------------- the scoped values

    function run_scoped(text::String)
        log = String[]
        tasks = Task[]
        with(DEPTH => 1) do
            push!(tasks, @async begin
                push!(log, combine_texts(["a", show_number(DEPTH[])]))
                yield()
                with(DEPTH => DEPTH[] + 10) do
                    push!(log, combine_texts(["b", show_number(DEPTH[])]))
                    yield()
                    push!(tasks, @async push!(log, combine_texts(["c", show_number(DEPTH[])])))
                    push!(log, combine_texts(["d", show_number(DEPTH[])]))
                end
                push!(log, combine_texts(["e", show_number(DEPTH[])]))
            end)
            with(DEPTH => 2) do
                push!(tasks, @async begin
                    yield()
                    push!(log, combine_texts(["f", show_number(DEPTH[])]))
                end)
            end
            yield()
            push!(log, combine_texts(["main", show_number(DEPTH[])]))
        end
        yield()
        push!(log, combine_texts(["main", show_number(DEPTH[])]))
        while length(tasks) > 0
            wait(pop!(tasks))
        end
        push!(log, combine_texts(["main", show_number(DEPTH[])]))
        return join_texts(log, " ")
    end
    function get_later_depth()
        yield()
        return DEPTH[]
    end
    # The task gets the scoped values where it is made, and not where it starts.
    function run_protected_calls(text::String)
        log = String[]
        count = ncodeunits(text)
        task = @async disable_sigint() do
            yield()
            push!(log, "task")
            return count + 1
        end
        value = disable_sigint() do
            push!(log, "first")
            yield()
            return disable_sigint(() -> fetch(task))
        end
        push!(log, describe(value))
        try
            disable_sigint(() -> divide(count))
            push!(log, "good")
        catch exception
            exception isa DivideError && push!(log, "divide")
        end
        for number in 1:3
            half = disable_sigint() do
                number == 2 && return nothing
                return Point(number, 0.5)
            end
            push!(log, describe(half))
        end
        return combine_texts(log)
    end
    function run_scoped_start(text::String)
        made = with(() -> Task(() -> DEPTH[]), DEPTH => 5)
        with(DEPTH => 6) do
            schedule(made)
        end
        inside = with(() -> (@async get_later_depth()), DEPTH => 7)
        return combine_texts([describe(fetch(made)), describe(fetch(inside)), show_number(DEPTH[])])
    end
    function run_scoped_exception(text::String)
        log = String[]
        task = with(DEPTH => 3) do
            return @async begin
                try
                    with(DEPTH => 4) do
                        yield()
                        divide(ncodeunits(text))
                    end
                    push!(log, "good")
                catch
                    push!(log, show_number(DEPTH[]))
                end
                return DEPTH[]
            end
        end
        with(DEPTH => 8) do
            push!(log, describe(fetch(task)))
            push!(log, show_number(DEPTH[]))
        end
        return join_texts(log, " ")
    end

    # ----------------------------------------------------------------------------------------------------------------- the memory

    function make_waste(count::Int)
        kept = 0
        for index in 1:count
            kept = kept + length([index, index])
        end
        return kept
    end
    # Only the stacks and the closures of the tasks hold the arrays.
    function add_parts(first::Int)
        numbers = [first, first + 1]
        make_waste(50)
        yield()
        others = [first * 2, first * 3]
        make_waste(50)
        yield()
        return numbers[1] + numbers[2] + others[1] + others[2]
    end
    function run_memory(text::String)
        tasks = Task[]
        for index in 1:30
            push!(tasks, @async add_parts(index))
        end
        GC.gc()
        total = 0
        for task in tasks
            total = total + fetch(task)::Int
        end
        return show_number(total)
    end
    function run_held_value(text::String)
        numbers = with(NUMBERS => [ncodeunits(text), 2, 3]) do
            return @async begin
                yield()
                make_waste(100)
                found = NUMBERS[]
                if found === nothing
                    return 0
                end
                return found[1] + length(found)
            end
        end
        GC.gc()
        make_waste(100)
        return describe(fetch(numbers))
    end
    function run_result_lives(text::String)
        tasks = Task[]
        for index in 1:10
            push!(tasks, @async [index, ncodeunits(text)])
        end
        yield()
        GC.gc()
        make_waste(200)
        total = 0
        for task in tasks
            numbers = fetch(task)
            if numbers isa Vector{Int}
                total = total * 2 + numbers[1] + numbers[2]
            end
        end
        return show_number(total)
    end
    """

# A program that reads a text as a list of actions. Each task takes its next action from one random list, so a task that runs too early or too late changes
# each action after it. The first task waits only with `yield`, because stock Julia hangs when all tasks wait. At the end it stops the tasks that still wait.
const PLAY_TEXT = TASK_TEXT * """
    mutable struct Play
        seed::Int
        log::Vector{String}
        tasks::Vector{Task}
        conditions::Vector{Base.Condition}
    end
    function draw!(play::Play, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end
    function note!(play::Play, name::Int, word::String, value)
        push!(play.log, combine_texts([show_number(name), word, describe(value)]))
        return
    end
    function start!(play::Play, is_late::Bool)
        if length(play.tasks) >= 14
            return
        end
        name = length(play.tasks) + 1
        count = draw!(play, 6)
        if is_late
            push!(play.tasks, Task(() -> act_all!(play, name, count)))
        else
            push!(play.tasks, @async act_all!(play, name, count))
        end
        return
    end
    function act_all!(play::Play, name::Int, count::Int)
        for index in 1:count
            if draw!(play, 4) == 1
                act!(play, name)
            else
                try
                    act!(play, name)
                catch exception
                    note!(play, name, "x", exception)
                finally
                    if draw!(play, 6) == 1
                        yield()
                    end
                    note!(play, name, "d", DEPTH[])
                end
            end
        end
        return name * 10 + DEPTH[]
    end
    function act!(play::Play, name::Int)
        action = draw!(play, 18)
        other = play.tasks[draw!(play, length(play.tasks))]
        condition = play.conditions[draw!(play, length(play.conditions))]
        if action <= 3
            yield()
        elseif action <= 5
            note!(play, name, "n", DEPTH[])
        elseif action <= 8
            start!(play, action == 8)
        elseif action == 9
            note!(play, name, "c", wait(condition))
        elseif action == 10
            note!(play, name, "k", notify(condition, name; all = draw!(play, 2) == 1))
        elseif action == 11
            note!(play, name, "k", notify(condition, NotFound(name); all = false, error = true))
        elseif action == 12
            throw(NotFound(name))
        elseif action == 13
            with(() -> act_all!(play, name, 2), DEPTH => DEPTH[] + 1)
        elseif other === current_task()
            yield()
        elseif action == 14
            wait(other)
            note!(play, name, "w", other.state)
        elseif action == 15
            note!(play, name, "f", fetch(other))
        elseif action == 16
            schedule(other)
        elseif action == 17
            note!(play, name, "t", schedule(other, NotFound(name + 100); error = true) === other)
        else
            make_waste(20)
        end
        return
    end
    function has_open_task(play::Play)
        for task in play.tasks
            if task.state === :runnable
                return true
            end
        end
        return false
    end
    function run_play(text::String)
        seed = 7
        for index in 1:ncodeunits(text)
            seed = rem(seed * 131 + Int(codeunit(text, index)), 2147483648)
        end
        play = Play(seed, String[], Task[], [Base.Condition(), Base.Condition()])
        for index in 1:4
            start!(play, false)
        end
        round = 0
        while has_open_task(play) && round < 1000
            round = round + 1
            yield()
            if round > 20
                for index in 1:length(play.tasks)
                    task = play.tasks[index]
                    if task.state === :runnable
                        schedule(task, NotFound(200 + index); error = true)
                    end
                end
            end
        end
        for task in play.tasks
            note!(play, 0, "s", task.state)
            note!(play, 0, "r", task.exception)
        end
        note!(play, 0, "rounds", round)
        return join_texts(play.log, " ")
    end
    """

# Stock Julia does not survive a full stack in a task.
const FULL_STACK_TEXT = TASK_TEXT * """
    function dig(depth::Int)::Int
        return depth - dig(depth + 1)
    end
    function run_full_stack(text::String)
        log = String[]
        for round in 1:2
            task = @async dig(1)
            try
                wait(task)
            catch
                push!(log, describe(task.exception isa StackOverflowError))
            end
            caught = @async begin
                try
                    return dig(1)
                catch
                    yield()
                    return round
                end
            end
            push!(log, describe(fetch(caught)))
        end
        return join_texts(log, " ")
    end
    """

# The stacks of 20 tasks name more than 100,000 arrays.
const DEEP_TEXT = TASK_TEXT * """
    function add_deep(depth::Int)::Int
        numbers = [depth, 1]
        others = [depth, 2]
        if depth == 0
            yield()
            return 0
        end
        found = add_deep(depth - 1)
        return found + numbers[1] + others[2]
    end
    function run_deep(text::String)
        tasks = Task[]
        for index in 1:ncodeunits(text)
            push!(tasks, @async add_deep(3000))
        end
        yield()
        GC.gc()
        total = 0
        for task in tasks
            total = total + fetch(task)::Int
        end
        GC.gc()
        return show_number(total)
    end
    """

"The random texts of the plays."
make_seeds(count, first = 1) = ["run_play" => string(number) for number in first:first+count-1]

# The first number of `/proc/self/statm` is the size of the memory of the process in pages.
const LOST_TEXT = TASK_TEXT * """
    const LIBC = "libc.so.6"
    const LIBC_open_is_pure = false
    const LIBC_read_is_pure = false
    const LIBC_close_is_pure = false
    function count_pages()
        bytes = UInt8[]
        for index in 1:100
            push!(bytes, UInt8(0))
        end
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), "/proc/self/statm", Int32(0))
        ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 99)
        ccall((:close, LIBC), Int32, (Int32,), file)
        count = 0
        index = 1
        while bytes[index] != UInt8(32)
            count = count * 10 + Int(bytes[index]) - 48
            index = index + 1
        end
        return count
    end
    # Each task waits for a condition that only the task itself holds.
    function lose_tasks(count::Int, references::Vector{WeakRef}, log::Vector{String})
        for index in 1:count
            numbers = [index, index]
            push!(references, WeakRef(numbers))
            @async begin
                condition = Base.Condition()
                try
                    wait(condition)
                finally
                    push!(log, "finally")
                end
                push!(numbers, 1)
            end
        end
        yield()
        return count_pages()
    end
    function count_values(references::Vector{WeakRef})
        count = 0
        for reference in references
            if reference.value !== nothing
                count = count + 1
            end
        end
        return count
    end
    # The memory with 200 tasks that nobody can wake, and after a search. The place of the stacks is free then.
    function run_lost(text::String)
        references = WeakRef[]
        log = String[]
        before = count_pages()
        during = lose_tasks(200, references, log)
        held = count_values(references)
        make_waste(10)
        GC.gc()
        after = count_pages()
        return join_texts([show_number(div(during - before, 1000)), show_number(held), show_number(Int(after - before < 20000)),
            show_number(Int(count_values(references) < 5)), show_number(length(log))], " ")
    end
    # A task that the program can still wake keeps its stack over the search.
    function run_kept(text::String)
        condition = Base.Condition()
        tasks = Task[]
        for index in 1:200
            push!(tasks, @async begin
                numbers = [index]
                wait(condition)
                return numbers[1]
            end)
        end
        yield()
        GC.gc()
        make_waste(500)
        GC.gc()
        notify(condition)
        total = 0
        for task in tasks
            total = total + fetch(task)::Int
        end
        return show_number(total)
    end
    # More tasks one after the other than the memory has stacks for at one time.
    function run_many(text::String)
        total = 0
        for index in 1:20000
            total = total + fetch(@async index)::Int
        end
        return show_number(total)
    end
    """

const WAIT_TEXT = TASK_TEXT * """
    function fail_alone(text::String)
        wait(Base.Condition())
        return text
    end
    function wait_quietly(task::Task)
        try
            wait(task)
        catch
            return "caught"
        finally
            throw(NotFound(1))
        end
    end
    function fail_in_circle(text::String)
        tasks = Task[]
        push!(tasks, @async wait(tasks[2]))
        push!(tasks, @async wait(tasks[1]))
        return wait_quietly(tasks[1])
    end
    function fail_after_others(text::String)
        condition = Base.Condition()
        task = @async wait(condition)
        yield()
        yield()
        return describe(fetch(task))
    end
    """

const EACH_CHECK = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

# Each function starts, wakes or waits for a task while a declaration is active. A task keeps the declarations of the method that makes it, but not its
# measures.
const DECLARED_TEXT = TEXT_FUNCTIONS * """
    const LIBC = "libc.so.6"
    const LIBC_getppid_is_pure = false
    function show_number(number)
        return make_number_text(number::Int)
    end
    function get_parent()
        return Int(ccall((:getppid, LIBC), Int32, ()))
    end
    function get_one()
        return 1
    end
    function wait_one()
        yield()
        return 1
    end
    function keep_same(action::Function)
        declares(same_result)
        return action()
    end
    function keep_reads(action::Function)
        declares(!writes)
        return action()
    end
    function keep_writes(numbers::Vector{Int}, action::Function)
        declares(writes(numbers))
        return action()
    end
    function keep_inside(action::Function)
        declares(!outside_effect)
        return action()
    end
    function keep_throws(action::Function)
        declares(!throws)
        return action()
    end

    function run_same_start(text::String)
        return show_number(keep_same(() -> fetch(@async get_one())))
    end
    function run_same_make(text::String)
        return show_number(fetch(schedule(keep_same(() -> Task(get_one))::Task)))
    end
    function run_same_body(text::String)
        return show_number(fetch(schedule(keep_same(() -> Task(wait_one))::Task)))
    end
    function run_same_yield(text::String)
        return show_number(keep_same(() -> wait_one()))
    end
    function run_same_wait(text::String)
        condition = Base.Condition()
        @async notify(condition, 5)
        return show_number(keep_same(() -> wait(condition)))
    end
    function run_reads_start(text::String)
        return show_number(keep_reads(() -> fetch(@async get_one())))
    end
    function run_reads_make(text::String)
        return show_number(fetch(schedule(keep_reads(() -> Task(get_one))::Task)))
    end
    function run_reads_notify(text::String)
        return show_number(keep_reads(() -> notify(Base.Condition())))
    end
    function run_reads_wait(text::String)
        task = @async get_one()
        return show_number(keep_reads(() -> fetch(task)))
    end
    function run_reads_schedule(text::String)
        task = Task(get_one)
        return show_number(fetch(keep_reads(() -> schedule(task))::Task))
    end
    function run_writes_start(text::String)
        numbers = [1]
        return show_number(keep_writes(numbers, () -> fetch(@async get_one())))
    end
    function run_writes_body(text::String)
        numbers = [1]
        wait(schedule(keep_writes(numbers, () -> Task(() -> push!(numbers, 1)))::Task))
        return show_number(length(numbers))
    end
    function run_inside_body(text::String)
        task = keep_inside(() -> (@async get_parent()))::Task
        return show_number(fetch(task))
    end
    function run_inside_wait(text::String)
        return show_number(keep_inside(() -> fetch(@async wait_one())))
    end
    # The other task was made before the declaration, so it can call a C function while `keep_inside` waits.
    function run_inside_other(text::String)
        numbers = Int[]
        task = @async begin
            push!(numbers, get_parent())
            yield()
            push!(numbers, get_parent())
            return length(numbers)
        end
        keep_inside(() -> yield())
        return show_number(fetch(task))
    end
    function run_throws_body(text::String)
        task = keep_throws(() -> (@async error("bad")))::Task
        try
            wait(task)
        catch
            return "caught"
        end
        return "good"
    end

    function count_steps(number::Int)::Int
        declares(ends(measure = number))
        yield()
        if number == 0
            return 0
        end
        return count_steps(number - 1) + 1
    end
    # Two tasks are in the same method, each one with its own measures.
    function run_measure_tasks(text::String)
        task = @async count_steps(5)
        return combine_texts([show_number(count_steps(3)), " ", show_number(fetch(task))])
    end
    function start_larger(number::Int)::Task
        declares(ends(measure = number))
        if number > 3
            return @async number
        end
        return fetch(@async start_larger(number + 1))::Task
    end
    function run_measure_start(text::String)
        return show_number(fetch(start_larger(1)))
    end
    function call_larger(number::Int)::Int
        declares(ends(measure = number))
        if number > 3
            return number
        end
        return call_larger(number + 1)
    end
    function run_measure_broken(text::String)
        return show_number(fetch(@async call_larger(1)))
    end
    """

# A stop by a person. `press` sends the signal of Ctrl-C to the own process, so the place of the stop is the same in each run.
const STOP_TEXT = TASK_TEXT * """
    const LIBC = "libc.so.6"
    struct Box
        call::Function
    end
    function press()
        ccall((:raise, LIBC), Int32, (Int32,), Int32(2))
        return nothing
    end
    function join_steps(steps::Vector{String})
        text = steps[1]
        for place in 2:length(steps)
            text = combine_texts([text, " ", steps[place]])
        end
        return text
    end
    # The loop comes to a check, because it has more than 1,024 passes.
    @noinline function count_to(limit::Int)
        number = 0
        while number < limit
            number = number + 1
        end
        return number
    end
    function name_exception(exception)
        exception isa InterruptException && return "stop"
        return describe(exception)
    end
    function run_loop(text::String)
        number = 0
        try
            press()
            while number >= 0
                number = xor(number, 1)
            end
        catch exception
            return name_exception(exception)
        end
        return "no stop"
    end
    function run_late(text::String)
        press()
        return "end"
    end
    function run_finally(text::String)
        steps = String[]
        try
            try
                push!(steps, "body")
            finally
                press()
                count_to(5000)
                push!(steps, "finally")
            end
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_thrown_finally(text::String)
        steps = String[]
        try
            try
                try
                    throw(NotFound(3))
                finally
                    press()
                    count_to(5000)
                    push!(steps, "finally")
                end
            catch exception
                push!(steps, name_exception(exception))
                count_to(5000)
                push!(steps, "after")
            end
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function leave_finally!(steps::Vector{String})
        for place in 1:3
            try
                try
                    place == 2 && return place
                    continue
                finally
                    place == 2 && press()
                    count_to(5000)
                    push!(steps, "inner")
                end
            finally
                count_to(5000)
                push!(steps, "outer")
            end
        end
        return 0
    end
    function run_left_finally(text::String)
        steps = String[]
        try
            leave_finally!(steps) == 2 && push!(steps, "2")
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_catch_in_finally(text::String)
        steps = String[]
        try
            try
                push!(steps, "body")
            finally
                try
                    press()
                    throw(NotFound(4))
                catch exception
                    count_to(5000)
                    push!(steps, name_exception(exception))
                end
                count_to(5000)
                push!(steps, "finally")
            end
            count_to(5000)
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_protected(text::String)
        steps = String[]
        try
            number = disable_sigint() do
                press()
                disable_sigint() do
                    push!(steps, "inner")
                    return nothing
                end
                return count_to(5000)
            end
            number == 5000 && push!(steps, "5000")
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_protected_value(text::String)
        box = Box(() -> count_to(7))
        value = disable_sigint(box.call)
        return join_steps([describe(value), describe(disable_sigint(() -> "text"))])
    end
    function fail_protected(place::Int)
        disable_sigint() do
            throw(NotFound(place))
        end
        return nothing
    end
    function run_failed_protection(text::String)
        steps = String[]
        try
            try
                fail_protected(5)
            catch exception
                push!(steps, name_exception(exception))
            end
            press()
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_scopes(text::String)
        steps = String[]
        try
            with(DEPTH => 3) do
                push!(steps, show_number(DEPTH[]))
                press()
                count_to(5000)
                push!(steps, "after")
                return nothing
            end
        catch exception
            push!(steps, name_exception(exception))
        end
        push!(steps, show_number(DEPTH[]))
        return join_steps(steps)
    end
    function press_and_count(limit::Int)
        press()
        return count_to(limit)
    end
    function run_waiting(text::String)
        steps = String[]
        condition = Base.Condition()
        task = @async begin
            press()
            count_to(5000)
            push!(steps, "task")
        end
        try
            wait(condition)
        catch exception
            push!(steps, name_exception(exception))
        end
        push!(steps, show_number(notify(condition)))
        wait(task)
        return join_steps(steps)
    end
    function run_waiting_task(text::String)
        steps = String[]
        task = @async press_and_count(5000)
        try
            wait(task)
        catch exception
            push!(steps, name_exception(exception))
        end
        push!(steps, describe(fetch(task)))
        return join_steps(steps)
    end
    function run_ready(text::String)
        steps = String[]
        condition = Base.Condition()
        task = @async begin
            notify(condition, 8)
            press()
            count_to(5000)
            push!(steps, "task")
        end
        try
            wait(condition) isa Int && push!(steps, "8")
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        wait(task)
        return join_steps(steps)
    end
    function run_line(text::String)
        steps = String[]
        task = @async begin
            press()
            yield()
            push!(steps, "task")
        end
        try
            yield()
            push!(steps, "first")
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        wait(task)
        return join_steps(steps)
    end
    function run_ended_task(text::String)
        steps = String[]
        condition = Base.Condition()
        @async begin
            push!(steps, "task")
            press()
        end
        try
            wait(condition)
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_protected_wait(text::String)
        steps = String[]
        condition = Base.Condition()
        @async begin
            press()
            count_to(5000)
            push!(steps, "task")
            notify(condition, 9)
        end
        try
            disable_sigint() do
                push!(steps, describe(wait(condition)))
                count_to(5000)
                push!(steps, "inside")
            end
            count_to(5000)
            push!(steps, "after")
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function run_protected_task(text::String)
        steps = String[]
        condition = Base.Condition()
        task = @async disable_sigint() do
            press()
            count_to(5000)
            push!(steps, "task")
        end
        try
            wait(condition)
        catch exception
            push!(steps, name_exception(exception))
        end
        wait(task)
        return join_steps(steps)
    end
    function count_quietly(limit::Int)
        declares(!throws)
        number = 0
        while number < limit
            number = number + 1
        end
        return number
    end
    function count_same(limit::Int)
        declares(same_result)
        number = 0
        while number < limit
            number = number + 1
        end
        return number
    end
    function run_declared(text::String)
        steps = String[]
        try
            press()
            count_quietly(5000)
        catch exception
            push!(steps, name_exception(exception))
        end
        try
            press()
            count_same(5000)
        catch exception
            push!(steps, name_exception(exception))
        end
        push!(steps, describe_state(current_task().state))
        return join_steps(steps)
    end
    function run_after(text::String)
        return show_number(count_to(5000))
    end
    function fail_alone(text::String)
        press()
        return show_number(count_to(5000))
    end
    function fail_other(text::String)
        condition = Base.Condition()
        @async press_and_count(5000)
        wait(condition)
        return "no stop"
    end
    function fail_twice(text::String)
        disable_sigint() do
            press()
            press()
        end
        return "no stop"
    end
    """

const STOP_RESULTS = ["run_loop" => "stop", "run_late" => "end", "run_after" => "5000", "run_finally" => "body finally stop", "run_thrown_finally" => "finally stop",
                      "run_left_finally" => "inner outer inner outer 2 stop", "run_catch_in_finally" => "body place4 finally stop", "run_protected" => "inner 5000 stop",
                      "run_protected_value" => "7 text", "run_failed_protection" => "place5 stop", "run_scopes" => "3 stop 0", "run_waiting" => "stop 0 task",
                      "run_waiting_task" => "stop 5000", "run_ready" => "8 stop task", "run_line" => "first stop task", "run_ended_task" => "task stop",
                      "run_protected_wait" => "task 9 inside stop", "run_protected_task" => "stop task", "run_declared" => "stop stop runnable"]

# `Base._wait2`, `Base.isempty` and `errormonitor`, which the library needs.
const WAITER_TEXT = STOP_TEXT * """
    function keep_inside(action::Function)
        declares(!outside_effect)
        return action()
    end
    function catch_text(action::Function)
        try
            return describe(action())
        catch exception
            return combine_texts(["thrown ", describe(exception)])
        end
    end
    function add_after(steps::Vector{String}, task::Task, word::String)
        waiter = Task(() -> push!(steps, word))
        Base._wait2(task, waiter)
        return waiter
    end
    function start_waiters(text::String)
        steps = String[]
        task = @async begin
            yield()
            push!(steps, "task")
        end
        first = add_after(steps, task, "first")
        other = @async begin
            wait(task)
            push!(steps, "other")
        end
        second = add_after(steps, task, "second")
        wait(task)
        push!(steps, "main")
        third = add_after(steps, task, "third")
        wait(third)
        failed = @async error("failed")
        fourth = add_after(steps, failed, "fourth")
        wait(fourth)
        push!(steps, describe(failed.state))
        push!(steps, describe(first.state === :done && second.state === :done))
        push!(steps, catch_text(() -> Base._wait2(task, second)))
        return join_steps(steps)
    end
    function find_empty(text::String)
        condition = Base.Condition()
        steps = [describe(Base.isempty(condition))]
        task = @async wait(condition)
        push!(steps, describe(Base.isempty(condition)))
        yield()
        push!(steps, describe(Base.isempty(condition)))
        if !Base.isempty(condition)
            notify(condition, 1)
        end
        push!(steps, describe(Base.isempty(condition)))
        push!(steps, describe(fetch(task)))
        return join_steps(steps)
    end
    function fail_monitored(text::String)
        task = @async error("late")
        steps = [describe(errormonitor(task) === task), describe(task.state)]
        yield()
        push!(steps, describe(task.state))
        good = errormonitor(@async 1)
        push!(steps, describe(fetch(good)))
        failed = @async wait(task)
        yield()
        push!(steps, describe(errormonitor(failed) === failed))
        return join_steps(steps)
    end
    function fail_inside(text::String)
        keep_inside(() -> errormonitor(@async 1))
        return text
    end
    """

# `Base._wait2(seconds, waiter)`, which Julia does not have: the tasks start in the order of their times, also when all times are over at the first wait.
const SLEEPER_TEXT = WAITER_TEXT * """
    function compute_until(start::UInt64, seconds::Float64)
        while Float64(time_ns() - start) < seconds * 1.0e9
        end
        return nothing
    end
    function start_late(text::String)
        steps = String[]
        start = time_ns()
        tasks = [Task(() -> push!(steps, "c")), Task(() -> push!(steps, "a")), Task(() -> push!(steps, "b")), Task(() -> push!(steps, "d"))]
        Base._wait2(3.0, tasks[1])
        Base._wait2(1, tasks[2])
        Base._wait2(2.0f0, tasks[3])
        Base._wait2(3.0, tasks[4])
        schedule(tasks[1], NotFound(5); error = true)
        yield()
        push!(steps, describe(tasks[1].exception))
        tasks[1] = Task(() -> push!(steps, "e"))
        Base._wait2(0.02, tasks[1])
        first = Task(() -> push!(steps, "first"))
        Base._wait2(0.01, first)
        compute_until(start, 0.05)
        push!(steps, "computed")
        wait(tasks[1])
        push!(steps, describe(tasks[2].state))
        return join_steps(steps)
    end
    function name_refusal(action::Function)
        try
            action()
        catch exception
            exception isa ArgumentError && return exception.msg
            exception isa ErrorException && return exception.msg
            exception isa InexactError && return "inexact"
        end
        return "taken"
    end
    function start_wrongly(text::String)
        waiter = Task(() -> 1)
        steps = [name_refusal(() -> Base._wait2(-1, waiter)), name_refusal(() -> Base._wait2(-0.5, waiter)), name_refusal(() -> Base._wait2(1e17, waiter)), name_refusal(() -> Base._wait2(0, current_task())),
                 name_refusal(() -> Base._wait2(0, waiter)), name_refusal(() -> Base._wait2(0, waiter)), name_refusal(() -> schedule(waiter)), describe(fetch(waiter)), name_refusal(() -> Base._wait2(0, waiter))]
        return join_steps(steps)
    end
    function start_inside(text::String)
        waiter = Task(() -> 1)
        keep_inside(() -> Base._wait2(0, waiter))
        return text
    end
    """

# The clock. The times lie 60 ms apart where the order of the tasks depends on them. When a slow machine needs 50 ms before each task sleeps, the program tries
# again.
const TIME_TEXT = STOP_TEXT * """
    function sleep_and_add(log::Vector{String}, name::String, pause::Float64)
        push!(log, "start")
        sleep(pause)
        push!(log, name)
        return nothing
    end
    function sleep_in_order(text::String)
        while true
            log = String[]
            start = time_ns()
            tasks = [(@async sleep_and_add(log, "c", 0.13)), (@async sleep_and_add(log, "a", 0.01)), (@async sleep_and_add(log, "b", 0.07)), (@async sleep_and_add(log, "d", 0.19))]
            yield()
            is_early = time_ns() - start < UInt64(50_000_000)
            wait_all(tasks)
            if is_early
                return join_steps(log)
            end
        end
    end
    function sleep_equally(text::String)
        log = String[]
        tasks = Task[]
        for number in 1:5
            push!(tasks, @async sleep_and_add(log, show_number(number), 0.01))
        end
        wait_all(tasks)
        return join_steps(log)
    end
    function sleep_exactly(text::String)
        start = time_ns()
        started = time()
        sleep(0.02)
        sleep(0)
        sleep(UInt8(0))
        sleep(0.005f0)
        sleep(-0.0)
        pause = time_ns() - start
        return join_steps([describe(pause >= UInt64(25_000_000)), describe(time() - started > 0.024), describe(started > 1.7e9)])
    end
    function sleep_while_other_computes(text::String)
        log = String[]
        state = Event(Base.Condition(), false, 0)
        task = @async begin
            sleep(0.02)
            push!(log, "awake")
            state.is_set = true
        end
        while !state.is_set
            yield()
        end
        push!(log, "main")
        wait(task)
        return join_steps(log)
    end
    function sleep_and_notify(text::String)
        condition = Base.Condition()
        value = combine_texts([text, "value"])
        @async begin
            sleep(0.01)
            notify(condition, combine_texts([value, "!"]))
        end
        return describe(wait(condition))
    end
    function name_error(action::Function)
        try
            action()
        catch exception
            exception isa ArgumentError && return exception.msg
            exception isa InexactError && return "inexact"
        end
        return "no error"
    end
    function sleep_wrongly(text::String)
        return join_steps([name_error(() -> sleep(-1)), name_error(() -> sleep(-0.5)), name_error(() -> sleep(-1.5f0)), name_error(() -> sleep(NaN)), name_error(() -> sleep(Int8(-3))), name_error(() -> sleep(Inf)),
                           name_error(() -> sleep(1e17))])
    end
    function sleep_until_exception(text::String)
        log = String[]
        task = @async begin
            try
                sleep(3600)
            catch exception
                push!(log, describe(exception))
            end
            sleep(0.001)
            push!(log, "end")
        end
        other = @async sleep(3600.5)
        yield()
        push!(log, name_error(() -> schedule(task)))
        schedule(task, NotFound(5); error = true)
        schedule(other, NotFound(6); error = true)
        wait(task)
        push!(log, describe(other.exception))
        return join_steps(log)
    end

    function stop_sleep(text::String)
        steps = String[]
        @async begin
            sleep(0.01)
            press()
        end
        try
            sleep(3600)
        catch exception
            push!(steps, name_exception(exception))
        end
        sleep(0.001)
        return join_steps(steps)
    end
    function stop_protected_sleep(text::String)
        steps = String[]
        @async begin
            sleep(0.01)
            press()
            push!(steps, "task")
        end
        try
            disable_sigint() do
                sleep(0.5)
                push!(steps, "awake")
            end
            sleep(3600)
        catch exception
            push!(steps, name_exception(exception))
        end
        return join_steps(steps)
    end
    function fail_long(text::String)
        sleep(3600)
        return "awake"
    end
    function fail_often(text::String)
        while true
            sleep(0.01)
        end
    end
    function fail_in_task(text::String)
        wait(@async sleep(3600))
        return "awake"
    end
    function fail_asleep_forever(text::String)
        sleep(1e12)
        return "awake"
    end
    """

# Each function here uses the clock while a declaration is active.
const CLOCK_TEXT = DECLARED_TEXT * """
    function same_time(text::String)
        return show_number(Int(round(keep_same(() -> time())::Float64)))
    end
    function same_sleep(text::String)
        keep_same(() -> sleep(0))
        return text
    end
    function inside_time(text::String)
        keep_inside(() -> time_ns())
        return text
    end
    function inside_sleep(text::String)
        keep_inside(() -> sleep(0))
        return text
    end
    function reads_sleep(text::String)
        keep_reads(() -> sleep(0))
        return text
    end
    function reads_time(text::String)
        keep_reads(() -> time())
        return "good"
    end
    """

# The texts with values, the arrays without values, `end` in an index, the loops with a step and two kinds of numbers, in tasks and with tasks.
const FORM_TEXT = """
    struct Shelf
        first::Int
        holder::Int
    end
    struct Measure
        value::Float64
        kind::UInt8
    end
    function wait_and_join(first, second)
        yield()
        return string(first, " ", second)
    end
    # A `\$value` runs before the task starts, and once. The `\$` of a task in the task belongs to the inner one.
    function run_value(text::String)
        count = ncodeunits(text)
        items = [count, 2]
        tasks = [@async wait_and_join(\$count, count)]
        push!(tasks, @async begin
            later = [item + \$(add_item!(items, 7) * 10) for item in items]
            yield()
            return string(later, \$text, "x", fetch(@async wait_and_join(\$count, \$items[1])))
        end)
        for number in 1:3
            push!(tasks, Threads.@spawn :default wait_and_join(\$number, \$wait_and_join(number, \$text)))
        end
        @async push!(items, \$count)
        count += 5
        text = "changed"
        all = ""
        for task in tasks
            all = "\$all\$(fetch(task)::String); "
        end
        return string(all, items)
    end
    function add_item!(items::Vector{Int}, item::Int)
        push!(items, item)
        return length(items)
    end
    function make_tasks(count::Int)
        tasks = Vector{Task}(undef, count)
        for number in count:-1:1
            tasks[number] = @async begin
                yield()
                return string(number, "-", number * 2.0)
            end
        end
        return tasks
    end
    function run_text(text::String)
        count = ncodeunits(text)
        task = @async return "\$text has \$count bytes and \$(count + 1) places"
        return fetch(task)::String
    end
    function run_array(text::String)
        all = text
        for task in make_tasks(ncodeunits(text) + 2)
            all = "\$all \$(fetch(task)::String)"
        end
        return all
    end
    function run_last(text::String)
        tasks = make_tasks(ncodeunits(text) + 2)
        return "\$(fetch(tasks[end])::String) \$(fetch(tasks[end - 1])::String)"
    end
    function name_failure(action::Function)
        task = Task(action)
        schedule(task)
        try
            wait(task)
        catch exception
            if exception isa TaskFailedException
                inner = exception.task.exception
                return string(inner isa UndefRefError, " ", inner isa ArgumentError)
            end
        end
        return "no failure"
    end
    function run_undefined(text::String)
        tasks = Vector{Task}(undef, 2)
        return name_failure(() -> begin
            wait(tasks[2])
            return nothing
        end)
    end
    function run_step(text::String)
        step = ncodeunits(text)
        return name_failure(() -> begin
            for number in 1:step:3
                yield()
            end
            return nothing
        end)
    end
    function run_count(text::String)
        count = ncodeunits(text) - 1
        return name_failure(() -> begin
            tasks = Vector{Base.Condition}(undef, count)
            return nothing
        end)
    end
    function describe_parse(task::Task)
        try
            return string(fetch(task)::Int8)
        catch exception
            inner = (exception::TaskFailedException).task.exception
            if inner isa OverflowError
                return string("overflow: ", inner.msg)
            end
            return string("argument: ", (inner::ArgumentError).msg)
        end
    end
    function run_parse(text::String)
        all = ""
        tasks = Task[]
        for part in [text, "300", "12", string("4", text)]
            push!(tasks, @async begin
                yield()
                return parse(Int8, part)
            end)
        end
        for task in tasks
            all = string(all, describe_parse(task), "; ")
        end
        return all
    end
    function run_numbers(text::String)
        condition = Base.Condition()
        task = @async begin
            value = wait(condition)::Int
            sleep(0.0f0)
            return Measure(value, 3)
        end
        yield()
        count = notify(condition, ncodeunits(text))
        sleep(0)
        measure = fetch(task)::Measure
        return "\$count \$(measure.value + measure.kind) \$(rem(measure.value + 7, 2.5))"
    end
    function describe_task(value)
        state = "runnable"
        if value.state === :done
            state = "done"
        elseif value.state === :failed
            state = "failed"
        end
        return "\$state \$(value.result === nothing) \$(value.exception isa Exception)"
    end
    function run_open_fields(text::String)
        other = @async throw(ErrorException(text))
        task = @async return ncodeunits(text)
        before = describe_task(task)
        try
            wait(other)
        catch exception
            before = string(before, "; ", describe_task(exception.task), "; ", exception.task.exception.msg::String)
        end
        return string(before, "; ", describe_task(task), "; ", (Any[task][1]).result::Int)
    end
    function run_field_names(text::String)
        values = Any[@async(1), Base.Condition()]
        value = values[rem(ncodeunits(text), 2) + 1]
        try
            if ncodeunits(text) == 3
                return string(value.holder)
            end
            return string(value.first)
        catch exception
            exception isa FieldError || rethrow()
            return string(exception.type === Task, " ", exception.type === Base.Condition, " ", exception.field === :first)
        end
    end
    abstract type Step end
    struct CountBytes <: Step
        text::String
    end
    struct AddSign <: Step
        text::String
    end
    function (step::CountBytes)()::Int
        yield()
        return ncodeunits(step.text)
    end
    function (step::AddSign)(sign::String = "!")::String
        return string(step.text, sign)
    end
    function run_structs(text::String)
        steps = Step[CountBytes(text), AddSign(text)]
        exact = schedule(Task(CountBytes(text)))
        first = schedule(Task(steps[1]))
        second = schedule(Task(steps[2]))
        return string(fetch(first)::Int, " ", fetch(second)::String, " ", fetch(exact)::Int)
    end
    function run_named_parts(text::String)
        task = @async return (count = ncodeunits(text), text = text, half = ncodeunits(text) / 2)
        named = fetch(task)
        exact = fetch(@async return (; text))::@NamedTuple{text::String}
        return string((named::NamedTuple).count::Int, " ", (named::NamedTuple).text::String, " ", (named::NamedTuple).half::Float64, " ", exact.text)
    end
    """

const TASK_FIELD_TEXT = """
    function give_result(value)
        return value.result
    end
    function run_field(text::String)
        task = @async begin
            yield()
        end
        wait(task)
        object = Any[task][1]
        if text == "write"
            object.result = 5
        elseif text == "missing"
            number = object.result
            return string(number isa Int)
        elseif text == "code"
            return string(object.code isa Int)
        end
        give_result(object)
        return "passed"
    end
    """

"The messages about the method `f(Int)` with a body, or those of the reader."
function find_messages(body)
    text = "struct Own\n x::Int\nend\nconst DEPTH = ScopedValue(0)\nconst LIBC = \"libc.so.6\"\nfunction g()\n return 1\nend\nfunction h(y::Int)\n return y\nend\n" *
           "function get_parent()\n return ccall((:getppid, LIBC), Int32, ())\nend\nfunction f(x::Int)::Int\n $body\n return 1\nend"
    try
        return [error.message for error in check_program(make_program(text))["f(Int)"].errors]
    catch exception
        exception isa ReadException || rethrow()
        return [error.message for error in exception.errors]
    end
end

@testset "tasks" begin
    names = [String(m.captures[1]) for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, TASK_TEXT)]
    @test length(names) > 25
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    @test find_differences(PLAY_TEXT, [calls; make_seeds(300)]) == []
    @test find_differences(PLAY_TEXT, [calls; make_seeds(30)]; copy_limit = 0) == []
    @test find_differences(PLAY_TEXT, [calls; make_seeds(30)]; safety_level = 2) == []
    withenv(() -> (@test find_differences(PLAY_TEXT, [calls; make_seeds(30, 301)]) == []), EACH_CHECK...)

    @testset "the other forms of the language in a task" begin
        calls = [String(m.captures[1]) => argument for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, FORM_TEXT) for argument in ("", "a", "abc")]
        @test length(calls) == 39
        for safety_level in (1, 2)
            @test find_differences(FORM_TEXT, calls; safety_level) == []
        end
        # The rules of the language for the fields of a task that only the run knows.
        program = compile_program(TASK_FIELD_TEXT)
        @test [(result.outcome, result.text) for result in run_calls(program, ["run_field" => name for name in ("write", "missing", "passed", "code")])] ==
              [(Giulia.stopped, "a program can only read the field result of a Task; `schedule(task, exception; error = true)` ends its wait with an exception"),
               (Giulia.stopped, "the called function gives no value, and the place of its call needs one"), (Giulia.passed, "passed"),
               (Giulia.stopped, "the language does not have the field code of Task")]
    end

    @testset "a task that nobody can wake goes away with its stack" begin
        program = compile_program(LOST_TEXT)
        withenv("GIULIA_SEARCH_EACH" => string(2^62)) do
            @test [result.text for result in run_calls(program, ["run_lost" => "", "run_kept" => "", "run_many" => "", "run_lost" => ""])] ==
                  ["416 200 1 1 0", "20100", "200010000", "416 200 1 1 0"]
        end
        @test [result.text for result in run_calls(program, ["run_kept" => "", "run_many" => ""])] == ["20100", "200010000"]
    end

    @testset "a run ends when each task waits for another one" begin
        for safety_level in (1, 2)
            results = run_calls(compile_program(WAIT_TEXT; safety_level), [name => "" for name in ("fail_alone", "fail_in_circle", "fail_after_others", "run_order")])
            @test [(result.outcome, result.text) for result in results] == [fill((Giulia.stopped, "each task waits for another one"), 3); (Giulia.passed, "main a1 b1 a2 b2 6 5")]
        end
    end

    @testset "the reason of a run names the exception of the task and the calls that waited there" begin
        results = run_calls(compile_program(TASK_TEXT), ["fail_wait" => "", "fail_chain" => "ab"])
        @test [result.text for result in results] == ["a division by zero, or the smallest number divided by -1", "NotFound(2)"]
        @test [[slot for (slot, _) in result.waiting.calls] for result in results] ==
              [["divide(Int)", "Closure {1, fail_wait(String)}()"], ["Closure {1, fail_chain(String)}()"]]
    end

    @testset "a search reads the values of many deep stacks" begin
        program = compile_program(DEEP_TEXT)
        withenv("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_CHECK_MEMORY" => "1") do
            # The second run takes stacks that the first one used.
            @test [result.text for result in run_calls(program, ["run_deep" => "a"^count for count in (20, 2)])] == [string(count * (3000 * 3001 ÷ 2 + 2 * 3000)) for count in (20, 2)]
        end
    end

    @testset "a full stack in a task is an exception of this task" begin
        program = compile_program(FULL_STACK_TEXT)
        withenv("GIULIA_SEARCH_EACH" => "1000000") do
            @test [result.text for result in run_calls(program, ["run_full_stack" => "" for _ in 1:3])] == ["1 1 1 2", "1 1 1 2", "1 1 1 2"]
        end
    end

    @testset "a task keeps the declarations of its maker, and not its measures" begin
        calls = [String(m.captures[1]) => "" for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, DECLARED_TEXT)]
        @test find_differences(DECLARED_TEXT, calls; safety_level = 2) == []
        results = Dict(name => result.text for ((name, _), result) in zip(calls, run_calls(compile_program(DECLARED_TEXT; safety_level = 2), calls)))
        @test results["run_same_body"] == "`keep_same(Function)` declares `same_result`, and its run called the function `yield`"
        @test results["run_reads_start"] == "`keep_reads(Function)` declares `!writes`, and its run changed the memory of the run with `schedule`"
        @test results["run_inside_body"] == "`keep_inside(Function)` declares `!outside_effect`, and its run called the function `getppid`"
        @test startswith(results["run_measure_broken"], "`call_larger(Int)` declares `ends`, and its measure is not smaller")
        @test [results[name] for name in ("run_same_make", "run_inside_other", "run_throws_body", "run_measure_tasks", "run_measure_start")] == ["1", "2", "caught", "3 5", "4"]
    end

    @testset "a stop by a person is an exception of the first task" begin
        for safety_level in (0, 1, 2)
            program = compile_program(STOP_TEXT; safety_level)
            for settings in ((), EACH_CHECK)
                results = withenv(() -> run_calls(program, first.(STOP_RESULTS) .=> ""), settings...)
                @test (safety_level, first.(STOP_RESULTS) .=> [result.text for result in results]) == (safety_level, STOP_RESULTS)
            end
            for (name, slots) in ("fail_alone" => ["count_to(Int)", "fail_alone(String)"], "fail_other" => ["fail_other(String)"])
                result = only(run_calls(program, [name => ""]))
                @test (result.outcome, result.text, result.exception, first.(result.waiting.calls)) == (Giulia.stopped, "InterruptException()", "InterruptException", slots)
            end
            result = only(run_calls(program, ["fail_twice" => ""]))
            @test (result.outcome, result.text) == (Giulia.crashed, "signal 2")
        end
    end

    @testset "a task can wait without its first run, and a monitored task writes its exception" begin
        calls = ["start_waiters" => "", "find_empty" => ""]
        @test find_differences(WAITER_TEXT, calls) == []
        withenv(() -> (@test find_differences(WAITER_TEXT, calls; safety_level = 2) == []), EACH_CHECK...)
        refusal = "schedule: Task not runnable"
        for settings in ((;), (; safety_level = 2), (; copy_limit = 0))
            program = compile_program(SLEEPER_TEXT; settings...)
            results = withenv(() -> run_calls(program, ["start_late" => "", "start_wrongly" => ""]), EACH_CHECK...)
            @test [result.text for result in results] ==
                  ["place5 computed first e runnable", join(["cannot sleep for -1 seconds", "cannot sleep for -0.5 seconds", "inexact", refusal, "taken", refusal, refusal, "1", refusal], " ")]
        end
        @test only(run_calls(compile_program(SLEEPER_TEXT; safety_level = 2), ["start_inside" => "started"])).text == "started"
        path = tempname()
        program = compile_program(WAITER_TEXT; safety_level = 2)
        monitored, inside = open(file -> redirect_stderr(() -> run_calls(program, ["fail_monitored" => "", "fail_inside" => ""]), file), path, "w")
        julia_text = redirect_stderr(devnull) do
            result = run_in_julia(define_in_julia(WAITER_TEXT), "fail_monitored", "")[2]
            yield()         # Julia writes the exceptions in tasks of its own
            return result
        end
        @test (monitored.text, julia_text) == ("1 runnable failed 1 1", "1 runnable failed 1 1")
        @test read(path, String) == "UNHANDLED TASK ERROR: ErrorException(\"late\")\n"^2
        @test inside.text == "`keep_inside(Function)` declares `!outside_effect`, and its run called the function `errormonitor`"
    end
    @testset "the clock" begin
        calls = [String(m.captures[1]) => "" for m in eachmatch(r"^function (sleep_\w+)\(text::String\)"m, TIME_TEXT)]
        @test length(calls) == 7
        @test find_differences(TIME_TEXT, calls) == []
        withenv(() -> (@test find_differences(TIME_TEXT, calls; safety_level = 2) == []), EACH_CHECK...)
        program = compile_program(TIME_TEXT)
        @test [result.text for result in run_calls(program, ["stop_sleep" => "", "stop_protected_sleep" => ""])] == ["stop", "task awake stop"]
        # A sleep uses no processor time, but it counts for the limit of the run.
        seconds = @elapsed results = run_calls(program, [name => "" for name in ("fail_long", "fail_often", "fail_in_task", "fail_asleep_forever", "run_after")]; time_limit = 0.3)
        @test ([result.outcome for result in results], results[5].text) == ([fill(Giulia.time_over, 4); Giulia.passed], "5000")
        @test seconds > 1.2
        program = compile_program(CLOCK_TEXT; safety_level = 2)
        names = ["same_time", "same_sleep", "inside_time", "inside_sleep", "reads_sleep", "reads_time"]
        @test [result.text for result in run_calls(program, names .=> "good")] ==
              ["`keep_same(Function)` declares `same_result`, and its run called the function `time`", "`keep_same(Function)` declares `same_result`, and its run called the function `sleep`",
               "good", "good", "`keep_reads(Function)` declares `!writes`, and its run changed the memory of the run with `sleep`",
               "`keep_reads(Function)` declares `!writes`, and its run changed the memory of the run with `time`"]
    end
end

@testset "the errors of a task" begin
    async_form, task_form, schedule_form, notify_form = Compiler.ASYNC_FORM, Compiler.TASK_FORM, Compiler.SCHEDULE_FORM, Compiler.NOTIFY_FORM
    disable_form = "write `disable_sigint() do … end` or `disable_sigint(f)`"
    spawn_form, thread_form = Compiler.SPAWN_FORM, Compiler.TASK_THREAD_FORM
    for (body, message) in (
        "y = @async" => "`@async`: $async_form", "y = @async()" => "`@async()`: $async_form", "y = @async(g(), 1)" => "`@async(g(), 1)`: $async_form",
        "y = @async x -1" => "`@async x -1`: $async_form",
        "if @async h(x) g()\n end" => "`@async h(x) g()`: $async_form", "while x == @async h(x)  !true\n end" => "`@async h(x)  !true`: $async_form",
        "if @async x, x h(x)\n end" => "`@async x, x h(x)`: $async_form", "if @async h(x) if true\n end\n end" => "`@async h(x) if true`: $async_form",
        # The rest of the line with its block belongs to the refused call, also behind a macro in a macro.
        "@async h(x) if true\n end" => "`@async h(x) if true`: $async_form", "@async h(x) for z in 1:x\n end" => "`@async h(x) for z in 1:x`: $async_form",
        "@async @inbounds h(x) if true\n end" => "`@inbounds h(x) if true`: $(Compiler.MARK_FORM)", "@async @foo h(x) -1 if true\n end" => "`@foo h(x) -1 if true`: $(Compiler.MACRO_SIGN_FORM)",
        "y = Base.@async g()" => "`Base.@async g()`: $async_form", "y = @spawn" => "`@spawn`: $spawn_form", "y = Threads.@spawn()" => "`@spawn()`: $spawn_form",
        "y = @spawn :other g()" => "`@spawn :other g()`: $spawn_form", "y = @spawn(:default, g(), 1)" => "`@spawn(:default, g(), 1)`: $spawn_form", "y = @spawn z g()" => "`@spawn z g()`: $spawn_form",
        "y = Base.@spawn g()" => "`Base.@spawn g()`: $spawn_form", "y = ccall(:jl_set_task_tid, Cint, (Any, Int), Task(g), 0)" => "`ccall(:jl_set_task_tid, Cint, (Any, Int)…`: $thread_form",
        "y = ccall(:jl_set_task_tid, Cint, (Any, Cint), Task(g))" => "`ccall(:jl_set_task_tid, Cint, (Any, Cint…`: $thread_form",
        "y = ccall(:jl_set_task_tid, Cint, (Any, Cint), g, 0)" => "jl_set_task_tid needs Task, g gives Typeof {g}",
        "y = ccall(:jl_set_task_tid, Cint, (Any, Cint), Task(g), 1.5)" => "jl_set_task_tid needs the number of a thread, the value gives Float64",
        "y = h(\$x)" => "`\$x`: $(Compiler.DOLLAR_FORM)", "y = @async @inbounds h(\$x)" => "`\$x`: $(Compiler.DOLLAR_FORM)", "y = @async x.\$x" => "`x.\$x`: $(Compiler.DOLLAR_FORM)",
        "y = @lock x g()" => "`@lock x g()`: `@lock` is not in the language yet; write `lock(name) do`, with the statements of the `@lock` in its block",
        "y = Task()" => "`Task()`: $task_form", "y = Task(g, 1)" => "`Task(g, 1)`: $task_form", "y = Task(h)" => "$task_form; h gives Typeof {h}",
        "y = Task(5)" => "$task_form; the value gives Int", "y = Task(z -> z)" => "$task_form; the value gives Closure {1, f(Int)}", "y = Task(Own(1))" => "$task_form; Own gives Own",
        "y = schedule()" => "`schedule()`: $schedule_form", "y = schedule(5)" => "schedule needs Task, the value gives Int", "y = schedule(Task(g); now = true)" => schedule_form,
        "y = schedule(Task(g), 1; error = 5)" => "the keyword error needs Bool, the value gives Int", "yield(1)" => "`yield(1)`: `yield()` takes no value",
        "y = current_task(1)" => "`current_task(1)`: `current_task()` takes no value", "y = Base.Condition(1)" => "`Base.Condition(1)`: `Base.Condition()` takes no value",
        "y = Condition()" => "there is no function or struct Condition; the condition on which tasks wait is `Base.Condition`",
        "y = disable_sigint()" => "`disable_sigint()`: $disable_form", "y = disable_sigint(g, 1)" => "`disable_sigint(g, 1)`: $disable_form",
        "y = disable_sigint(5)" => "a call needs a function, the value gives Int",
        "y = sleep()" => "`sleep()`: write `sleep(seconds)`", "sleep(1, 2)" => "`sleep(1, 2)`: write `sleep(seconds)`", "sleep(\"1\")" => "sleep needs a number of seconds, the value gives String",
        "y = time(1)" => "`time(1)`: `time()` takes no value", "y = time_ns(1)" => "`time_ns(1)`: `time_ns()` takes no value",
        "y = errormonitor()" => "`errormonitor()`: write `errormonitor(task)`", "errormonitor(x)" => "errormonitor needs Task, x gives Int",
        "y = Base.isempty()" => "`Base.isempty()`: write `Base.isempty(condition)`", "y = Base.isempty(x)" => "Base.isempty needs Base.Condition, x gives Int",
        "Base._wait2(Task(g))" => "`Base._wait2(Task(g))`: write `Base._wait2(task, waiter)`", "Base._wait2(Task(g), g)" => "Base._wait2 needs Task, g gives Typeof {g}", "Base._wait2(1, 2)" => "Base._wait2 needs Task, the value gives Int", "Base._wait2(\"1\", Task(g))" => "Base._wait2 needs Task, the value gives String",
        "y = notify()" => "`notify()`: `notify` needs a value", "y = notify(Base.Condition(), 1, 2)" => notify_form, "y = notify(Base.Condition(); any = true)" => notify_form,
        "wait(x)" => "wait needs a Task or a Base.Condition, x gives Int", "wait(Own(1))" => "wait needs a Task or a Base.Condition, Own gives Own",
        "y = fetch(x, x)" => "`fetch` needs 1 value", "y = notify(x)" => "notify needs Base.Condition, x gives Int",
        "wait()" => "`wait()`: `wait` needs a value", "wait(@async(g()), 1)" => "`wait` needs 1 value", "y = sleep" => "sleep is a function of the language, which is no value; write a closure that calls it, such as `value -> sleep(value)`")
        @test (body, find_messages(body)) == (body, [message])
    end
    for body in ("y = @async h(\$x)", "y = @async g()", "@async begin\n g()\n end", "@async @inbounds for z in 1:x\n h(z)\n end", "y = Task(g)", "y = Task(() -> h(x))", "y = schedule(Task(g), nothing; error = false)", "wait(@async g())", "y = fetch(@async g())::Int", "y = fetch(x)::Int", "y = fetch(Base.Condition())", "y = wait",
                 "y = wait(Base.Condition())", "y = notify(Base.Condition(), x; all = false, error = true)", "y = disable_sigint(() -> x)::Int", "y = errormonitor(@async g())\n wait(y)", "errormonitor(Task(g))", "y = Base.isempty(Base.Condition())\n y || return 1", "Base._wait2(Task(g), Task(g))", "Base._wait2(x, Task(g))", "Base._wait2(0.5, Task(g))", "isempty = 5\n y = isempty", "y = time() - 1.5\n y > 2.5 || return 1", "y = time_ns() + UInt64(1)", "sleep(x)", "sleep(UInt8(1))", "time = 5\n y = time + Int(time_ns()) - time", "disable_sigint() do\n g()\n end", "y = current_task().state", "y = @async 1\n y.result isa Int || return 2")
        @test (body, find_messages(body)) == (body, String[])
    end
end

@testset "the compiler knows what a task can do" begin
    changes(name) = "`$name` changes the memory of the run"
    can_differ(name) = "`$name` can give another result each time"
    outside(name) = "`$name` has an effect outside of the program"
    no_task = "it is the call of a value, whose code the run finds"
    for (word, body, reason) in (
        ("ends", "@async g()", nothing), ("ends", "x > 0 && return 2\n @async f(x)", nothing), ("ends", "y = notify(Base.Condition())", nothing), ("ends", "yield()", "`yield` waits for other tasks"),
        ("ends", "wait(@async g())", "`wait` waits for other tasks"), ("!outside_effect", "wait(@async g())", nothing), ("!outside_effect", "y = Task(() -> h(x))", nothing),
        ("!outside_effect", "@async get_parent()", "this call can have an effect outside of the program: Closure {1, f(Int)}() calls get_parent(), where `ccall((:getppid, LIBC))` " *
                                                     "has an effect outside of the program"),
        ("!outside_effect", "y = Task(get_parent)", "the compiler can not say whether this call has an effect outside of the program: $no_task"),
        ("ends", "Base._wait2(Task(() -> g()), Task(() -> g()))", nothing), ("!outside_effect", "Base._wait2(Task(() -> g()), Task(() -> g()))", nothing),
        ("ends", "Base._wait2(1, Task(() -> g()))", nothing), ("!outside_effect", "Base._wait2(1, Task(() -> g()))", nothing),
        ("!throws", "Base._wait2(Task(() -> g()), Task(() -> g()))", "this can throw `ErrorException`"), ("!writes", "y = Base.isempty(Base.Condition())", nothing), ("same_result", "y = Base.isempty(Base.Condition())", can_differ("Base.isempty")),
        ("!outside_effect", "y = errormonitor(@async g())", outside("errormonitor")), ("!throws", "y = errormonitor(@async g())", nothing), ("ends", "sleep(1)", "`sleep` waits for other tasks"), ("ends", "y = time()", nothing), ("!outside_effect", "y = time()", nothing), ("!outside_effect", "sleep(1)", nothing),
        ("same_result", "y = time_ns()", can_differ("time_ns")), ("!writes", "y = time()", changes("time")), ("!writes", "sleep(1)", "other tasks can change each value while `sleep` waits"),
        ("!throws", "y = time()", nothing), ("!throws", "sleep(1)", "this can throw `Any`"), ("!writes", "y = Base.Condition()", nothing), ("!writes", "@async g()", changes("@async")), ("!writes", "yield()", "other tasks can change each value while `yield` waits"),
        ("!writes", "y = notify(Base.Condition())", changes("notify")), ("same_result", "@async g()", can_differ("@async")), ("same_result", "yield()", can_differ("yield")),
        ("same_result", "y = current_task()", can_differ("current_task")), ("!throws", "@async error(\"bad\")", nothing), ("!throws", "yield()", "this can throw `Any`"),
        ("!makes", "yield()", "other tasks can make values while `yield` waits"), ("!makes", "y = Base.Condition()", "this makes a value of the type `Base.Condition`"),
        ("!makes", "@async g()", "this makes a value of the type `Task`"), ("!makes", "y = current_task()", "`current_task` takes memory"), ("!makes", "y = time()", nothing))
        @test (word, body, find_messages("keeps($word)\n $body")) == (word, body, reason === nothing ? [] : ["`f(Int)` keeps `$word`, and $reason"])
    end
    @test find_messages("declares(!writes)\n yield()") == ["`yield` changes the memory of the run, and the method declares `!writes`"]
    @test find_messages("declares(!writes)\n sleep(1)") == ["`sleep` changes the memory of the run, and the method declares `!writes`"]
    @test find_messages("declares(!writes)\n errormonitor(current_task())") == ["`errormonitor` changes the memory of the run, and the method declares `!writes`"]
    @test find_messages("declares(!writes)\n y = time()\n print(y)") == ["`time` changes the memory of the run, and the method declares `!writes`"]
    @test find_messages("requires(time() > 1.0)\n g()") == ["a `requires` keeps `!writes` of `condition`, and `time` changes the memory of the run"]
    @test find_messages("declares(same_result)\n @async g()") == ["`@async` can give another result each time, and the method declares `same_result`"]
end

const KEPT_BY_TASKS = """
    mutable struct Job
        name::String
    end
    function make_task(job::Job)::Task
        return Task(() -> job)
    end
    function run_job(job::Job)::Task
        return @async job
    end
    function plan!(task::Task, job::Job)::Nothing
        schedule(task, job)
        return nothing
    end
    function wake!(condition::Base.Condition, job::Job)::Nothing
        notify(condition, job)
        return nothing
    end
    function wake_all!(condition::Base.Condition)::Nothing
        notify(condition)
        return nothing
    end
    function follow!(task::Task, waiter::Task)::Nothing
        Base._wait2(task, waiter)
        return nothing
    end
    function call_plan!(task::Task, job::Job)::Nothing
        return plan!(task, job)
    end
    function make_condition()::Base.Condition
        return Base.Condition()
    end
    function make_lost_task()::Task
        return Task(() -> 1)
    end
    function get_task()::Task
        return current_task()
    end
    function wait_long(job::Job)::Vector{Int}
        items = [1]
        yield()
        return items
    end
    """

@testset "the compiler knows what a task can keep" begin
    program = ask_about(KEPT_BY_TASKS)
    yes, no, unknown = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN
    first, second, first_parts, new_values, task = 1, 2, 1 << 31, 1 << 62, Compiler.KEEPER_TASK
    get_slot(name) = only(slot for slot in get_slots(program) if startswith(slot, "$name("))
    function describe_cause(slot, fact)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        number = Compiler.get_number!(program.names, slot)
        step = Compiler.find_cause_step(program, number, summary.causes[fact])
        return step.kind == 0 ? "" : Compiler.describe_cause_step(program, number, step, fact, false)
    end
    function read_keep(name)
        answer = get_answer(program, Compiler.ASK_KEEPS_NOTHING, get_slot(name))
        keepers = Compiler.read_fact_keepers(answer)
        return Compiler.read_fact_value(answer), [keepers[index] => keepers[index + 1] for index in 1:2:length(keepers)], describe_cause(get_slot(name), Compiler.FACT_KEEPS_NOTHING)
    end
    read_fresh(name) = (Compiler.read_fact_value(get_answer(program, Compiler.ASK_FRESH_RESULT, get_slot(name))), describe_cause(get_slot(name), Compiler.FACT_FRESH_RESULT))
    keeps(name) = "a task can keep what `$name` gives it"
    @test read_keep("make_task") == (no, [], "the result can be or hold an object of an argument")
    # The new task holds the job through its closure, so what keeps the task also reaches the parts of the job.
    @test read_keep("run_job") == (no, [task => first | first_parts | new_values], keeps("@async"))
    @test read_keep("plan!") == (no, [task => first | second], keeps("schedule"))
    @test read_keep("call_plan!") == (no, [task => first | second], "calls plan!(Task, Job)")
    @test read_keep("wake!") == (no, [task => second | first_parts], keeps("notify"))
    @test read_keep("wake_all!") == (no, [task => first_parts], keeps("notify"))
    @test read_keep("follow!") == (no, [task => second], keeps("Base._wait2"))
    @test read_keep("make_condition") == read_keep("make_lost_task") == (yes, [], "")
    # A task that can run is in a line, so the result of `@async` has another holder. The run gives the task of the program again at each ask.
    @test read_fresh("make_task") == read_fresh("make_lost_task") == read_fresh("make_condition") == (yes, "")
    @test read_fresh("run_job") == (no, keeps("@async"))
    @test read_fresh("get_task") == (no, "the result can be a value that existed before the call")
    # Another task can change each value while a method waits.
    @test read_fresh("wait_long") == (unknown, "other tasks can change each value while `yield` waits")
    @test read_keep("wait_long")[1] == unknown
end
