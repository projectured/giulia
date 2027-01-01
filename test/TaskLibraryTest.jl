# The library of the tasks: the locks, the value with a lock, the condition with a lock, the event, the semaphore and the timers of the group `library/task.gl`, and the channel of the group
# `library/channel.gl`, give the order, the values and the exceptions of those of Julia. `asyncmap` of the group `library/asyncmap.gl` does so too.

load_helpers("TaskComparison")

# A program that reads a text as the start of a list of random actions. Each task takes its next action from this one list, so a task that runs too early or
# too late changes each action after it. A task can end with a lock that it keeps, and it can give back a lock that it never took. At the end, the first task
# stops the tasks that still wait.
const LOCK_PLAY = DESCRIBE_TEXT * """
    mutable struct Play
        seed::Int
        log::Vector{String}
        tasks::Vector{Task}
        locks::Vector{ReentrantLock}
        conditions::Vector{LockedCondition}
        events::Vector{Event}
    end

    function draw!(play::Play, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end

    function note!(play::Play, name::Int, word::String, value)
        push!(play.log, combine_texts([make_number_text(name), word, describe(value)]))
        return
    end

    function start!(play::Play)
        if length(play.tasks) >= 12
            return
        end
        name = length(play.tasks) + 1
        count = draw!(play, 8)
        push!(play.tasks, @async act_all!(play, name, count))
        return
    end

    function act_all!(play::Play, name::Int, count::Int)
        for index in 1:count
            if draw!(play, 12) == 1
                act!(play, name)
            else
                try
                    act!(play, name)
                catch exception
                    note!(play, name, "x", exception)
                end
            end
        end
        return name
    end

    function pause!(play::Play)
        for index in 1:draw!(play, 60)
            yield()
        end
        return
    end

    function act!(play::Play, name::Int)
        action = draw!(play, 26)
        owned = play.locks[draw!(play, length(play.locks))]
        condition = play.conditions[draw!(play, length(play.conditions))]
        event = play.events[draw!(play, length(play.events))]
        if action <= 3
            yield()
        elseif action <= 5
            pause!(play)
        elseif action <= 7
            start!(play)
        elseif action <= 10
            value = lock(owned) do
                note!(play, name, "in", islocked(owned))
                act_all!(play, name, 2)
                note!(play, name, "out", islocked(owned))
                return name * 100
            end
            note!(play, name, "value", value)
        elseif action == 11
            lock(owned) do
                pause!(play)
            end
            note!(play, name, "after", islocked(owned))
        elseif action == 12
            lock(owned)
            note!(play, name, "lock", islocked(owned))
            yield()
        elseif action <= 14
            unlock(owned)
            note!(play, name, "unlock", islocked(owned))
        elseif action == 15
            note!(play, name, "try", trylock(owned))
        elseif action <= 17
            lock(condition)
            try
                note!(play, name, "wait", wait(condition))
            finally
                note!(play, name, "held", islocked(condition))
                unlock(condition)
            end
        elseif action <= 19
            lock(condition) do
                note!(play, name, "count", notify(condition, name; all = draw!(play, 2) == 1))
                if draw!(play, 3) == 1
                    pause!(play)
                end
            end
        elseif action == 20
            lock(condition) do
                note!(play, name, "count", notify(condition, NotFound(name); all = draw!(play, 2) == 1, error = true))
            end
        elseif action == 21
            note!(play, name, "bare", notify(condition))
        elseif action == 22
            wait(event)
            note!(play, name, "event", name)
        elseif action == 23
            notify(event)
        elseif action == 24
            reset(event)
        elseif action == 25
            throw(NotFound(name))
        else
            other = play.tasks[draw!(play, length(play.tasks))]
            if other !== current_task()
                note!(play, name, "sent", schedule(other, NotFound(name + 100); error = true) === other)
            end
        end
        return
    end

    function has_open_task(play::Play)
        for task in play.tasks
            if !istaskdone(task)
                return true
            end
        end
        return false
    end

    function run_locks(text::String)
        seed = 7
        for index in 1:ncodeunits(text)
            seed = rem(seed * 131 + Int(codeunit(text, index)), 2147483648)
        end
        first = ReentrantLock()
        second = ReentrantLock()
        play = Play(seed, String[], Task[], [first, second], [LockedCondition(), LockedCondition(second)], [Event(), Event(true)])
        for index in 1:4
            start!(play)
        end
        round = 0
        while has_open_task(play) && round < 3000
            round = round + 1
            yield()
            if round > 300 && rem(round, 50) == 0
                for index in 1:length(play.tasks)
                    task = play.tasks[index]
                    if !istaskdone(task)
                        schedule(task, NotFound(200 + index); error = true)
                    end
                end
            end
        end
        for task in play.tasks
            note!(play, 0, "s", istaskfailed(task))
            note!(play, 0, "r", task.exception)
        end
        note!(play, 0, "first", islocked(first))
        note!(play, 0, "second", islocked(second))
        note!(play, 0, "rounds", round)
        return join_texts(play.log, " ")
    end
    """

# The same for channels: one that gives each value from task to task, and channels with room for one value, for three and for each number of values.
const CHANNEL_PLAY = DESCRIBE_TEXT * """
    mutable struct ChannelPlay
        seed::Int
        log::Vector{String}
        tasks::Vector{Task}
        channels::Vector{Channel}
    end

    function draw!(play::ChannelPlay, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end

    function note!(play::ChannelPlay, name::Int, word::String, value)
        push!(play.log, combine_texts([make_number_text(name), word, describe(value)]))
        return
    end

    function start!(play::ChannelPlay)
        if length(play.tasks) >= 12
            return
        end
        name = length(play.tasks) + 1
        count = draw!(play, 14)
        push!(play.tasks, @async act_all!(play, name, count))
        return
    end

    function act_all!(play::ChannelPlay, name::Int, count::Int)
        for index in 1:count
            if draw!(play, 12) == 1
                act!(play, name)
            else
                try
                    act!(play, name)
                catch exception
                    note!(play, name, "x", exception)
                end
            end
        end
        return name
    end

    function act!(play::ChannelPlay, name::Int)
        action = draw!(play, 30)
        place = draw!(play, length(play.channels))
        channel = play.channels[place]
        other = play.tasks[draw!(play, length(play.tasks))]
        if action <= 3
            yield()
        elseif action <= 5
            start!(play)
        elseif action <= 11
            note!(play, name, "put", put!(channel, name * 100 + draw!(play, 100)))
        elseif action <= 17
            note!(play, name, "take", take!(channel))
        elseif action == 18
            note!(play, name, "fetch", fetch(channel))
        elseif action == 19
            wait(channel)
            note!(play, name, "waited", isready(channel))
        elseif action == 20
            note!(play, name, "ready", isready(channel))
            note!(play, name, "empty", isempty(channel))
            note!(play, name, "open", isopen(channel))
        elseif action == 21
            close(channel)
            note!(play, name, "close", place)
        elseif action == 22
            close(channel, NotFound(name))
            note!(play, name, "fail", place)
        elseif action == 23
            play.channels[place] = Channel(draw!(play, 4) - 1)
        elseif action == 24
            note!(play, name, "bind", bind(channel, other) === channel)
        elseif action <= 26
            play.channels[place] = channel
            for index in 1:draw!(play, 6)
                put!(channel, index)
            end
        elseif action == 27
            for index in 1:draw!(play, 6)
                note!(play, name, "each", take!(channel))
            end
        elseif action == 28
            throw(NotFound(name))
        elseif action == 29
            note!(play, name, "nothing", put!(channel, nothing))
        elseif other !== current_task()
            note!(play, name, "sent", schedule(other, NotFound(name + 100); error = true) === other)
        end
        return
    end

    function has_open_task(play::ChannelPlay)
        for task in play.tasks
            if !istaskdone(task)
                return true
            end
        end
        return false
    end

    function run_channels(text::String)
        seed = 11
        for index in 1:ncodeunits(text)
            seed = rem(seed * 131 + Int(codeunit(text, index)), 2147483648)
        end
        play = ChannelPlay(seed, String[], Task[], [Channel(), Channel(1), Channel(3), Channel(Inf)])
        for index in 1:6
            start!(play)
        end
        round = 0
        while has_open_task(play) && round < 2000
            round = round + 1
            yield()
            if round > 100 && rem(round, 20) == 0
                for index in 1:length(play.tasks)
                    task = play.tasks[index]
                    if !istaskdone(task)
                        schedule(task, NotFound(200 + index); error = true)
                    end
                end
            end
        end
        for task in play.tasks
            note!(play, 0, "s", istaskfailed(task))
            note!(play, 0, "r", task.exception)
        end
        for channel in play.channels
            note!(play, 0, "o", isopen(channel))
            note!(play, 0, "n", isready(channel))
        end
        note!(play, 0, "rounds", round)
        return join_texts(play.log, " ")
    end
    """

# Random calls of `asyncmap`. The function for an item lets other tasks run, throws, gives values of different types, or calls `asyncmap` itself.
const MAP_PLAY = DESCRIBE_TEXT * """
    mutable struct MapPlay
        seed::Int
        log::Vector{String}
    end

    function draw!(play::MapPlay, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end

    function note!(play::MapPlay, name::Int, word::String)
        push!(play.log, combine_texts([make_number_text(name), word]))
        return
    end

    function change_item!(play::MapPlay, depth::Int, item::Int)::Any
        note!(play, item, "starts")
        for step in 1:(draw!(play, 4) - 1)
            yield()
        end
        note!(play, item, "ends")
        kind = draw!(play, 16)
        if kind == 1
            throw(NotFound(item))
        elseif kind <= 4
            return nothing
        elseif kind == 5
            return "text"
        elseif kind <= 7 && depth < 3
            return change_all!(play, depth + 1)
        end
        return item * 10
    end

    function describe_type(results)::String
        if results isa Vector{Int}
            return "Int"
        elseif results isa Vector{String}
            return "String"
        elseif results isa Vector{Union{Nothing,Int}}
            return "Union{Nothing,Int}"
        elseif results isa Vector{Union{Nothing,String}}
            return "Union{Nothing,String}"
        elseif results isa Vector{Nothing}
            return "Nothing"
        elseif results isa Vector{Any}
            return "Any"
        end
        return "another type"
    end

    function change_all!(play::MapPlay, depth::Int)::String
        items = Int[]
        for index in 1:(draw!(play, 7) - 1)
            push!(items, depth * 100 + index)
        end
        texts = String[]
        try
            count = draw!(play, 6) - 2
            results = asyncmap(item -> change_item!(play, depth, item), items; ntasks = count)
            push!(texts, describe_type(results))
            for result in results
                push!(texts, describe(result))
            end
        catch exception
            push!(texts, describe(exception))
        end
        return combine_texts(texts)
    end

    function run_maps(text::String)
        seed = 13
        for index in 1:ncodeunits(text)
            seed = rem(seed * 131 + Int(codeunit(text, index)), 2147483648)
        end
        play = MapPlay(seed, String[])
        for index in 1:4
            push!(play.log, change_all!(play, 1))
        end
        # A task that still works after an exception goes on.
        for round in 1:20
            yield()
        end
        return join_texts(play.log, " ")
    end

    function map_tuples(text::String)
        rows = [(1, "a", true, 2), (3, "b", false, 4), (5, "c", true, 6)]
        steps = String[]
        results = asyncmap(rows; ntasks = 8) do (number, name, is_wanted, other)
            push!(steps, name)
            yield()
            push!(steps, name)
            if is_wanted
                return number + other
            end
            return nothing
        end
        for result in results
            push!(steps, describe(result))
        end
        push!(steps, describe_type(results))
        return join_texts(steps, " ")
    end

    function measure_name(name::String)::Int
        return ncodeunits(name)
    end

    function map_names(text::String)
        counts = asyncmap(measure_name, ["a", "bcd", ""]; ntasks = 2)::Vector{Int}
        return describe(100 * counts[1] + 10 * counts[2] + counts[3])
    end

    # A list whose length has an open type.
    struct Pool <: AbstractVector{Int}
        places::Vector{Int}
        count::Any
    end
    function Base.length(pool::Pool)
        return pool.count
    end
    function Base.iterate(pool::Pool, place::Int = 1)
        if place > pool.count
            return nothing
        end
        return (pool.places[place], place + 1)
    end
    function use_open_length(text::String)
        doubles = asyncmap(place -> 2 * place, Pool([3, 1, 4], 2))
        return describe(10 * doubles[1] + doubles[2])
    end

    # Julia throws a `DimensionMismatch` here.
    function change_length(text::String)
        steps = String[]
        for is_longer in [true, false]
            items = [1, 2, 3]
            try
                asyncmap(items) do item
                    yield()
                    if item == 3 && is_longer
                        push!(items, 4)
                    elseif item == 3
                        pop!(items)
                    end
                    return item
                end
            catch exception
                push!(steps, describe(exception))
            end
        end
        return join_texts(steps, " ")
    end

    # The largest number of calls that run at the same time.
    function map_counts(text::String)
        steps = String[]
        numbers = Int[]
        for number in 1:120
            push!(numbers, number)
        end
        for limit in [0, 1, 3, 200]
            active = 0
            largest = 0
            results = asyncmap(numbers; ntasks = limit) do number
                active = active + 1
                if active > largest
                    largest = active
                end
                for step in 1:250
                    yield()
                end
                active = active - 1
                return number
            end
            push!(steps, describe(largest))
            push!(steps, describe(results[120]))
        end
        return join_texts(steps, " ")
    end
    """

# The same for permits. `inside` says how many tasks have a permit of a semaphore through a call with a function. A task can keep a permit, and it can give back one that it never took.
const PERMIT_PLAY = DESCRIBE_TEXT * """
    mutable struct PermitPlay
        seed::Int
        log::Vector{String}
        tasks::Vector{Task}
        semaphores::Vector{Semaphore}
        inside::Vector{Int}
    end

    function draw!(play::PermitPlay, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end

    function note!(play::PermitPlay, name::Int, word::String, value)
        push!(play.log, combine_texts([make_number_text(name), word, describe(value)]))
        return
    end

    function pause!(play::PermitPlay)
        for index in 1:draw!(play, 12)
            yield()
        end
        return
    end

    function use_permit!(play::PermitPlay, name::Int, place::Int)
        return acquire(play.semaphores[place]) do
            play.inside[place] = play.inside[place] + 1
            note!(play, name, "in", play.inside[place])
            try
                pause!(play)
                if draw!(play, 6) == 1
                    throw(NotFound(name))
                end
            finally
                play.inside[place] = play.inside[place] - 1
            end
            return name * 10
        end
    end

    function act!(play::PermitPlay, name::Int)
        action = draw!(play, 14)
        place = draw!(play, length(play.semaphores))
        if action <= 6
            note!(play, name, "value", use_permit!(play, name, place))
        elseif action <= 8
            note!(play, name, "got", acquire(play.semaphores[place]))
        elseif action <= 11
            note!(play, name, "gave", release(play.semaphores[place]))
        elseif action <= 13
            pause!(play)
        else
            other = play.tasks[draw!(play, length(play.tasks))]
            if other !== current_task()
                note!(play, name, "sent", schedule(other, NotFound(name + 100); error = true) === other)
            end
        end
        return
    end

    function act_all!(play::PermitPlay, name::Int)
        for index in 1:draw!(play, 10)
            try
                act!(play, name)
            catch exception
                note!(play, name, "x", exception)
            end
        end
        return name
    end

    function count_open(play::PermitPlay)
        count = 0
        for task in play.tasks
            if !istaskdone(task)
                count = count + 1
            end
        end
        return count
    end

    # How many permits the tasks kept.
    function count_kept(semaphore::Semaphore)
        count = 0
        try
            while true
                release(semaphore)
                count = count + 1
            end
        catch exception
            return count
        end
    end

    function run_permits(text::String)
        seed = 7
        for index in 1:ncodeunits(text)
            seed = rem(seed * 131 + Int(codeunit(text, index)), 2147483648)
        end
        play = PermitPlay(seed, String[], Task[], [Semaphore(1), Semaphore(2), Semaphore(4)], [0, 0, 0])
        for index in 1:8
            push!(play.tasks, @async act_all!(play, index))
        end
        round = 0
        while count_open(play) > 0 && round < 3000
            round = round + 1
            yield()
            if round > 300 && rem(round, 50) == 0
                for index in 1:length(play.tasks)
                    task = play.tasks[index]
                    if !istaskdone(task)
                        note!(play, index, "stopped", play.inside[rem(index, 3) + 1])
                        schedule(task, NotFound(200 + index); error = true)
                    end
                end
            end
        end
        for index in 1:length(play.tasks)
            note!(play, index, "end", play.tasks[index].exception)
        end
        for place in 1:length(play.semaphores)
            note!(play, place, "kept", count_kept(play.semaphores[place]))
        end
        note!(play, 0, "round", round)
        return join_texts(play.log, " ")
    end

    function catch_text(action::Function)::String
        try
            return describe(action())
        catch exception
            return combine_texts(["thrown ", describe(exception)])
        end
    end

    function permit_limits(text::String)
        steps = String[]
        for limit in [-1, 0, 1, 9223372036854775807]
            push!(steps, catch_text(() -> acquire(() -> limit, Semaphore(limit))))
            push!(steps, catch_text(() -> release(Semaphore(limit))))
        end
        return join_texts(steps, " ")
    end
    """

const CHANNEL_TEXT = DESCRIBE_TEXT * """
    function catch_text(action::Function)::String
        try
            return describe(action())
        catch exception
            return combine_texts(["thrown ", describe(exception)])
        end
    end
    function take_all!(channel::Channel, steps::Vector{String})
        try
            while true
                push!(steps, describe(take!(channel)))
            end
        catch exception
            push!(steps, describe(exception))
        end
        return
    end
    function channel_of_producer(text::String)
        steps = String[]
        for size in 0:3
            channel = Channel(size)
            producer = @async begin
                for number in 1:5
                    put!(channel, number)
                    push!(steps, "put")
                end
            end
            bind(channel, producer)
            take_all!(channel, steps)
        end
        return join_texts(steps, " ")
    end
    function channel_of_fault(text::String)
        steps = String[]
        for size in 0:2
            channel = Channel(size)
            bind(channel, @async begin
                put!(channel, "value")
                throw(NotFound(size))
            end)
            take_all!(channel, steps)
            push!(steps, catch_text(() -> put!(channel, 1)))
            push!(steps, catch_text(() -> wait(channel)))
        end
        return join_texts(steps, " ")
    end
    function channel_sizes(text::String)
        steps = [catch_text(() -> isopen(Channel(-1))), catch_text(() -> isopen(Channel(2.5))), catch_text(() -> isopen(Channel(Inf))), catch_text(() -> isopen(Channel(2.0)))]
        channel = Channel(Inf)
        for number in 1:2000
            put!(channel, number)
        end
        sum = 0
        while isready(channel)
            sum = sum + take!(channel)::Int
        end
        push!(steps, make_number_text(sum))
        return join_texts(steps, " ")
    end
    function channel_of_answer(text::String)
        answer = Channel(1)
        timer = Timer(timer -> put!(answer, "late"), 0.05)
        first = take!(answer)::String
        put!(answer, nothing)
        close(answer)
        return join_texts([first, catch_text(() -> fetch(answer)), catch_text(() -> take!(answer)), catch_text(() -> take!(answer))], " ")
    end
    """

# Two times whose order a program shows lie 60 ms apart.
const TIMER_TEXT = TEXT_FUNCTIONS * """
    function tell(value)::String
        if value isa EOFError
            return "closed"
        elseif value isa ArgumentError
            return "argument"
        elseif value isa InexactError
            return "inexact"
        elseif value isa ErrorException
            return value.msg
        elseif value isa TaskFailedException
            return combine_texts(["task(", tell(value.task.exception), ")"])
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value === :ok
            return "ok"
        elseif value === :timed_out
            return "timed_out"
        elseif value isa Int
            return make_number_text(value)
        elseif value === nothing
            return "nothing"
        elseif value isa String
            return value
        end
        return "another value"
    end

    function catch_text(action::Function)::String
        try
            return tell(action())
        catch exception
            return combine_texts(["thrown ", tell(exception)])
        end
    end

    function time_one_shot(text::String)
        timer = Timer(0.02)
        steps = [tell(isopen(timer))]
        wait(timer)
        push!(steps, tell(isopen(timer)))
        wait(timer)
        close(timer)
        push!(steps, tell(isopen(timer)))
        wait(timer)
        return join_texts(steps, " ")
    end

    function time_zero(text::String)
        steps = String[]
        timer = Timer(timer -> push!(steps, "called"), 0)
        wait(timer)
        push!(steps, "waited")
        return join_texts(steps, " ")
    end

    # A timer calls its function when a task waits, in Julia and in Giulia. On a slow machine, its time can come before each task of a program waits for it, and
    # the order is then another one. So such a program checks the clock before each wait. When a wait starts too late, the program tries again with pauses of
    # twice the length. Julia counts whole milliseconds, so a time can come up to 2 ms before its place.
    function is_before(start::UInt64, seconds::Float64)::Bool
        return Float64(time_ns() - start) < (seconds - 0.002) * 1.0e9
    end
    function try_until_early(action::Function)::String
        pause = 0.01
        steps = action(pause)::Vector{String}
        while length(steps) == 0
            pause = pause * 2.0
            steps = action(pause)::Vector{String}
        end
        return join_texts(steps, " ")
    end

    function order_waits(pause::Float64)::Vector{String}
        steps = String[]
        is_early = true
        start = time_ns()
        timer = Timer(pause) do timer
            push!(steps, combine_texts(["called ", tell(isopen(timer))]))
            return
        end
        others = Task[]
        for number in 1:3
            push!(others, @async begin
                is_early = is_early && is_before(start, pause)
                wait(timer)
                push!(steps, make_number_text(number))
            end)
        end
        wait(timer)
        push!(steps, "first")
        for other in others
            wait(other)
        end
        if !is_early
            return String[]
        end
        return steps
    end
    function time_order(text::String)
        return try_until_early(order_waits)
    end

    function repeat_calls(pause::Float64)::Vector{String}
        count = 0
        is_early = true
        start = time_ns()
        timer = Timer(pause; interval = pause) do timer
            count = count + 1
            if count == 3
                close(timer)
            end
            return
        end
        steps = String[]
        while isopen(timer)
            is_early = is_early && is_before(start, pause * Float64(length(steps) + 1))
            push!(steps, catch_text(() -> wait(timer)))
        end
        push!(steps, catch_text(() -> wait(timer)))
        sleep(0.05)
        push!(steps, make_number_text(count))
        if !is_early
            return String[]
        end
        return steps
    end
    function time_interval(text::String)
        return try_until_early(repeat_calls)
    end

    function time_waits(text::String)
        start = time_ns()
        timer = Timer(0.005; interval = 0.005)
        for number in 1:4
            wait(timer)
        end
        pause = Float64(time_ns() - start) / 1.0e9
        close(timer)
        return join_texts([tell(pause > 0.018), tell(isopen(timer))], " ")
    end

    function time_close(text::String)
        steps = String[]
        timer = Timer(timer -> push!(steps, "called"), 30)
        others = Task[]
        for number in 1:3
            push!(others, @async begin
                push!(steps, combine_texts([make_number_text(number), " ", catch_text(() -> wait(timer))]))
            end)
        end
        yield()
        push!(others, @async push!(steps, "late"))
        close(timer)
        push!(steps, "after")
        close(timer)
        push!(steps, "again")
        push!(steps, catch_text(() -> wait(timer)))
        for other in others
            wait(other)
        end
        return join_texts(steps, " ")
    end

    function time_close_at_once(text::String)
        steps = String[]
        timer = Timer(timer -> push!(steps, "called"), 0)
        close(timer)
        push!(steps, catch_text(() -> wait(timer)))
        sleep(0.01)
        return join_texts(steps, " ")
    end

    function time_bad_numbers(text::String)
        nothing_to_do = timer -> nothing
        steps = [catch_text(() -> Timer(-1)), catch_text(() -> Timer(NaN)), catch_text(() -> Timer(Inf)), catch_text(() -> Timer(1; interval = -0.5)), catch_text(() -> Timer(nothing_to_do, -0.1)),
                 catch_text(() -> timedwait(() -> true, 1; pollint = 0.0)), catch_text(() -> timedwait(() -> true, 1; pollint = 0)), catch_text(() -> timedwait(() -> error("test"), 1))]
        return join_texts(steps, " ")
    end

    function call_three(pause::Float64)::Vector{String}
        steps = String[]
        start = time_ns()
        late = Timer(timer -> push!(steps, "late"), pause * 14.0)
        early = Timer(timer -> push!(steps, "early"), pause * 2.0)
        middle = Timer(timer -> push!(steps, "middle"), pause * 8.0; interval = 100)
        is_early = is_before(start, pause * 2.0)
        wait(late)
        push!(steps, tell(isopen(middle)))
        close(middle)
        if !is_early
            return String[]
        end
        return steps
    end
    function time_two(text::String)
        return try_until_early(call_three)
    end

    # The program computes until all times are over, so the timers come late. Their functions still run in the order of the times.
    function call_late(pause::Float64)::Vector{String}
        steps = String[]
        start = time_ns()
        late = Timer(timer -> push!(steps, "late"), pause * 5.0)
        middle = Timer(timer -> push!(steps, "middle"), pause * 3.0; interval = 100)
        early = Timer(timer -> push!(steps, "early"), pause)
        is_early = is_before(start, pause)
        while Float64(time_ns() - start) < pause * 7.0e9
        end
        push!(steps, "computed")
        wait(late)
        close(middle)
        if !is_early
            return String[]
        end
        return steps
    end
    function time_late(text::String)
        return try_until_early(call_late)
    end

    # The function sleeps longer than the interval. So its next call starts at once, and the other task has more waits than the function has calls. A slow machine
    # needs more time, so one of five tries must be in the time.
    function call_slowly(pause::Float64)::String
        count = 0
        start = time_ns()
        ends = Float64[]
        timer = Timer(pause * 2.0; interval = pause * 2.0) do timer
            count = count + 1
            sleep(pause * 5.0)
            push!(ends, Float64(time_ns() - start) / 1.0e9)
            if count == 3
                close(timer)
            end
            return
        end
        waits = 0
        while isopen(timer)
            try
                wait(timer)
                waits = waits + 1
            catch exception
                break
            end
        end
        sleep(0.01)
        return join_texts([make_number_text(count), tell(ends[3] > pause * 16.5), tell(waits >= 5 && ends[3] < pause * 21.5)], " ")
    end
    function time_slow_call(text::String)
        pause = 0.01
        result = call_slowly(pause)
        for number in 1:4
            if result != "3 true false"
                return result
            end
            pause = pause * 2.0
            result = call_slowly(pause)
        end
        return result
    end

    function time_out(text::String)
        calls = 0
        start = time_ns()
        steps = [tell(timedwait(() -> true, 30)), tell(timedwait(() -> false, 0.03; pollint = 0.01)), tell(timedwait(() -> false, 0; pollint = 0.001))]
        push!(steps, tell(timedwait(30.0; pollint = 0.001) do
            calls = calls + 1
            return calls == 7
        end))
        push!(steps, make_number_text(calls))
        gate = Event()
        task = @async wait(gate)
        push!(steps, tell(timedwait(() -> istaskdone(task), 0.001; pollint = 0.001)))
        @async begin
            sleep(0.03)
            notify(gate)
        end
        push!(steps, tell(timedwait(() -> istaskdone(task), 30; pollint = 0.001)))
        push!(steps, tell(Float64(time_ns() - start) < 2.0e10))
        return join_texts(steps, " ")
    end

    # What the editor does while it waits for an input: an event with a limit.
    function wait_for_gate(gate::Event, seconds::Float64)
        timer = Timer(timer -> notify(gate), seconds)
        try
            wait(gate)
        finally
            close(timer)
        end
        return
    end

    function time_gate(text::String)
        gate = Event(true)
        steps = String[]
        wait_for_gate(gate, 0.02)
        push!(steps, "limit")
        @async begin
            push!(steps, "input")
            notify(gate)
        end
        wait_for_gate(gate, 30.0)
        push!(steps, "end")
        return join_texts(steps, " ")
    end

    function time_condition(text::String)
        condition = LockedCondition()
        is_done = false
        timer = Timer(0.02) do timer
            lock(condition) do
                is_done = true
                notify(condition)
            end
            return
        end
        waits = 0
        lock(condition) do
            while !is_done
                wait(condition)
                waits = waits + 1
            end
        end
        close(timer)
        return join_texts([make_number_text(waits), tell(islocked(condition))], " ")
    end

    function time_failed_call(text::String)
        timer = Timer(timer -> error("the call"), 0.01; interval = 0.01)
        wait(timer)
        wait(timer)
        wait(timer)
        close(timer)
        return "went on"
    end
    """

# A stop by a person while tasks wait for a lock. The holder of the lock makes the signal. The task that a lock woke gets the lock before its exception.
const LOCK_STOP_TEXT = LOCK_PLAY * """
    const LIBC = "libc.so.6"
    function press()
        ccall((:raise, LIBC), Int32, (Int32,), Int32(2))
        return nothing
    end
    @noinline function count_to(limit::Int)
        number = 0
        while number < limit
            number = number + 1
        end
        return number
    end
    function wait_in_line(owned::ReentrantLock, presses_first::Bool, steps::Vector{String})
        holder = @async begin
            lock(owned)
            for index in 1:100
                yield()
            end
            if presses_first
                press()
                yield()
            end
            unlock(owned)
            if !presses_first
                press()
            end
        end
        other = @async begin
            yield()
            yield()
            lock(() -> push!(steps, "other"), owned)
        end
        yield()
        try
            lock(owned)
            try
                push!(steps, "locked")
                count_to(5000)
                push!(steps, "never")
            finally
                unlock(owned)
            end
        catch exception
            if exception isa InterruptException
                push!(steps, "stop")
            end
        end
        wait(holder)
        wait(other)
        push!(steps, describe(islocked(owned)))
        return join_texts(steps, " ")
    end
    function stop_woken(text::String)
        return wait_in_line(ReentrantLock(), false, String[])
    end
    function stop_waiting(text::String)
        return wait_in_line(ReentrantLock(), true, String[])
    end
    function stop_take(text::String)
        steps = String[]
        for size in 0:1
            channel = Channel(size)
            @async press()
            try
                take!(channel)
            catch exception
                push!(steps, describe(exception isa InterruptException))
            end
            other = @async put!(channel, 5)
            push!(steps, describe(take!(channel)))
            push!(steps, describe(fetch(other)))
            push!(steps, describe(isready(channel)))
        end
        return join_texts(steps, " ")
    end
    function stop_put(text::String)
        steps = String[]
        for size in 0:1
            channel = Channel(size)
            if size == 1
                put!(channel, 4)
            end
            @async press()
            try
                put!(channel, 5)
            catch exception
                push!(steps, describe(exception isa InterruptException))
            end
            push!(steps, describe(isready(channel)))
            other = @async put!(channel, 6)
            push!(steps, describe(take!(channel)))
            wait(other)
            push!(steps, describe(isready(channel)))
        end
        return join_texts(steps, " ")
    end
    function stop_condition(text::String)
        condition = LockedCondition()
        steps = String[]
        @async press()
        lock(condition)
        try
            wait(condition)
        catch exception
            push!(steps, describe(exception isa InterruptException))
        finally
            push!(steps, describe(islocked(condition)))
            unlock(condition)
        end
        push!(steps, describe(islocked(condition)))
        return join_texts(steps, " ")
    end
    """

"The calls whose results in Giulia with the library differ from those of Julia with its own functions."
function find_library_differences(text, calls; settings...)
    program = compile_program(TASK_LIBRARY * "\n" * text; settings...)
    # A timer whose function throws writes a line to the standard error.
    results = redirect_stderr(() -> run_calls(program, calls), devnull)
    program_module = get!(() -> define_in_julia(JULIA_TYPES * "\n" * text), JULIA_PROGRAMS, text)
    expected = redirect_stderr(devnull) do
        answers = [run_in_julia(program_module, call...) for call in calls]
        yield()             # Julia writes this line in a task of its own
        return answers
    end
    return [(call, first, second) for (call, first, second) in zip(calls, expected, results) if !is_same(first, second)]
end

# A value with a lock, and a second task that wants it while the first one has it. Each line of the log is what a call gives or its exception.
const LOCKABLE_TEXT = DESCRIBE_TEXT * """
    function describe_call(action::F)::String where {F}
        try
            return describe(action())
        catch exception
            return describe(exception)
        end
    end

    function add_count!(counts::L, count::Int)::Int where {L}
        return lock(counts) do items
            push!(items, count)
            return length(items)
        end
    end

    function describe_lockable(counts::L)::String where {L}
        log = String[]
        push!(log, describe_call(() -> length(counts[])))           # without the lock
        push!(log, describe_call(() -> trylock(counts)))
        push!(log, describe_call(() -> length(counts[])))
        other = @async begin
            push!(log, describe_call(() -> trylock(counts)))
            push!(log, describe_call(() -> length(counts[])))
            push!(log, describe_call(() -> unlock(counts)))
            lock(counts)
            push!(log, describe_call(() -> counts[][1]))
            unlock(counts)
        end
        yield()
        yield()
        push!(counts[], 7)
        push!(log, "first ends")
        unlock(counts)
        wait(other)
        push!(log, describe_call(() -> unlock(counts)))
        push!(log, describe_call(() -> lock(items -> throw(NotFound(length(items))), counts)))
        push!(log, describe(islocked(counts.lock)))
        push!(log, describe(add_count!(counts, 2)))
        return join_texts(log, "; ")
    end

    function hold_with_new_lock(text::String)
        return describe_lockable(Lockable(Int[]))
    end

    function hold_with_old_lock(text::String)
        owned = ReentrantLock()
        counts = Lockable(Int[], owned)
        lock(owned)
        size = length(counts[])
        unlock(owned)
        return join_texts([describe(size), describe_lockable(counts)], "; ")
    end

    function make_number()
        return Lockable(3)
    end

    function hold_without_name(text::String)
        return describe_call(() -> make_number()[])
    end

    function hold_number(text::String)
        number = Lockable(3)
        lock(number)
        return join_texts([describe(number[]), describe(lock(value -> value + 1, number)), describe(islocked(number.lock))], " ")
    end
    """

make_play_calls(name, numbers) = [name => string(number) for number in numbers]
find_calls(text, start) = [String(m.captures[1]) => "" for m in eachmatch(Regex("^function ($start\\w+)\\(text::String\\)", "m"), text)]

@testset "the library of the tasks" begin
    each_check = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

    @testset "the programs use each function that Julia has" begin
        names = unique(String(m.captures[1]) for m in eachmatch(r"^(?:mutable )?(?:function|struct) (?:Base\.)?([\w!]+)"m, TASK_LIBRARY))
        names = filter(name -> isdefined(Base, Symbol(name)) && !(name in ("showerror", "getindex")), names)
        @test length(names) == 31
        @test filter(name -> !occursin(Regex("\\b$name(?!\\w)"), LOCK_PLAY * CHANNEL_PLAY * MAP_PLAY * PERMIT_PLAY * TIMER_TEXT * LOCKABLE_TEXT), names) == []
    end
    @testset "$name have the order of Julia" for (name, text, run) in (("the locks, the conditions and the events", LOCK_PLAY, "run_locks"), ("the channels", CHANNEL_PLAY, "run_channels"), ("the calls of `asyncmap`", MAP_PLAY, "run_maps"),
                                                                    ("the permits of a semaphore", PERMIT_PLAY, "run_permits"))
        @test find_library_differences(text, make_play_calls(run, 1:500)) == []
        @test find_library_differences(text, make_play_calls(run, 501:550); copy_limit = 0) == []
        @test find_library_differences(text, make_play_calls(run, 551:600); safety_level = 2) == []
        withenv(() -> (@test find_library_differences(text, make_play_calls(run, 601:650)) == []), each_check...)
        # The text of the library gives the same in Julia.
        own, julia = define_in_julia(TASK_LIBRARY * "\n" * text), define_in_julia(JULIA_TYPES * "\n" * text)
        @test [call for call in make_play_calls(run, 1:500) if run_in_julia(own, call...) != run_in_julia(julia, call...)] == []
    end
    @testset "programs with a channel" begin
        calls = find_calls(CHANNEL_TEXT, "channel_")
        @test length(calls) == 4
        @test find_library_differences(CHANNEL_TEXT, calls) == []
        @test find_library_differences(CHANNEL_TEXT, calls; safety_level = 2) == []
    end
    @testset "a value with a lock" begin
        calls = find_calls(LOCKABLE_TEXT, "hold_")
        @test length(calls) == 4
        @test find_library_differences(LOCKABLE_TEXT, calls) == []
        @test find_library_differences(LOCKABLE_TEXT, calls; safety_level = 2) == []
        # The text of the library gives the same in Julia.
        own, julia = define_in_julia(TASK_LIBRARY * "\n" * LOCKABLE_TEXT), define_in_julia(JULIA_TYPES * "\n" * LOCKABLE_TEXT)
        @test [call for call in calls if run_in_julia(own, call...) != run_in_julia(julia, call...)] == []
    end
    @testset "the limits of a semaphore" begin
        @test find_library_differences(PERMIT_PLAY, ["permit_limits" => ""]) == []
    end
    @testset "asyncmap with tuples, with a function that has a name, and with a number of tasks" begin
        calls = find_calls(MAP_PLAY, "map_")
        @test length(calls) == 3
        @test find_library_differences(MAP_PLAY, calls) == []
        @test find_library_differences(MAP_PLAY, calls; safety_level = 2) == []
        @test [result.text for result in run_calls(compile_program(TASK_LIBRARY * "\n" * MAP_PLAY), ["change_length" => "", "use_open_length" => ""])] == ["argument argument", "62"]
    end
    @testset "the timers" begin
        timer_calls = find_calls(TIMER_TEXT, "time_")
        @test length(timer_calls) == 15
        @test find_library_differences(TIMER_TEXT, timer_calls) == []
    end
    @testset "a stop by a person loses no wake-up of a lock" begin
        program = compile_program(TASK_LIBRARY * "\n" * LOCK_STOP_TEXT)
        @test [result.text for result in run_calls(program, ["stop_woken" => "", "stop_waiting" => "", "stop_condition" => ""])] ==
              ["locked stop other false", "stop other false", "true true false"]
    end
    @testset "a channel goes on after a stop by a person" begin
        program = compile_program(TASK_LIBRARY * "\n" * LOCK_STOP_TEXT)
        @test [result.text for result in run_calls(program, ["stop_take" => "", "stop_put" => ""])] == ["true 5 5 false true 5 5 false", "true false 6 false true true 4 true"]
    end
end
