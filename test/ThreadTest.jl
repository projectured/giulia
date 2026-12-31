# The names of the threads in a program with one thread, against stock Julia: the storage of a task (the group `library/storage.gl`), the threads, their pools and `Atomic` (the group
# `library/thread.gl`), `Threads.@spawn`, the choice of a thread for a task, and the fields with an `@atomic`.

load_helpers("LanguageComparison", "LibraryCalls", "NamedProgram")

const STORAGE_GROUPS = ["storage.gl", "thread.gl", "pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const STORAGE_LIBRARY = string(join(map(read_library_group, STORAGE_GROUPS), "\n"), "\n", TEXT_FUNCTIONS)

# Each function runs its work in a new task, because the first task of Julia has entries of its own. `run_play` reads a text as the start of a list of random actions. Each task takes
# its next action from this one list, so a value that comes from another task changes each action after it.
const STORAGE_TEXT = """
    mutable struct Place
        number::Int
    end
    mutable struct Play
        seed::Int
        log::Vector{String}
        tasks::Vector{Task}
    end

    function run_new(text::String)
        return fetch(@async begin
            is_empty = isempty(task_local_storage())
            value = task_local_storage(:name, text)
            storage = task_local_storage()
            return string(is_empty, " ", value, " ", task_local_storage(:name), " ", length(storage), " ", storage === task_local_storage())
        end)::String
    end
    function run_child(text::String)
        return fetch(@async begin
            task_local_storage(:name, text)
            child = @async begin
                is_known = haskey(task_local_storage(), :name)
                task_local_storage(:name, 5)
                task_local_storage(:other, 6)
                return is_known
            end
            has_name = fetch(child)::Bool
            return string(has_name, " ", task_local_storage(:name), " ", haskey(task_local_storage(), :other))
        end)::String
    end
    function run_body(text::String)
        return fetch(@async begin
            inner = task_local_storage(:name, text) do
                first = task_local_storage(:name)
                second = task_local_storage(() -> task_local_storage(:name), :name, nothing)
                return string(first, " ", second === nothing, " ", task_local_storage(:name))
            end
            has_name = haskey(task_local_storage(), :name)
            task_local_storage(:name, 1)
            again = task_local_storage(() -> task_local_storage(:name)::Int + 1, :name, 2)
            return string(inner, " ", has_name, " ", again, " ", task_local_storage(:name))
        end)::String
    end
    function run_throw(text::String)
        return fetch(@async begin
            task_local_storage(:name, text)
            try
                task_local_storage(() -> throw(ArgumentError("stop")), :name, 1)
            catch exception
                return string(exception isa ArgumentError, " ", task_local_storage(:name))
            end
            return "no exception"
        end)::String
    end
    function run_missing(text::String)
        return fetch(@async begin
            try
                return string(task_local_storage(text))
            catch exception
                return string(exception isa KeyError)
            end
        end)::String
    end
    function run_keys(text::String)
        return fetch(@async begin
            place = Place(3)
            task_local_storage(place, "place")
            task_local_storage(1, "number")
            task_local_storage(Int, "type")
            task_local_storage(:a, "symbol")
            return string(task_local_storage(place), task_local_storage(1), task_local_storage(Int), task_local_storage(:a), haskey(task_local_storage(), Place(3)))
        end)::String
    end
    function run_field(text::String)
        task = Task(() -> task_local_storage(:name, text))
        before = task.storage === nothing
        schedule(task)
        wait(task)
        storage = task.storage::IdDict{Any,Any}
        given = Task(() -> task_local_storage(:name))
        given.storage = storage
        schedule(given)
        return string(before, " ", storage[:name], " ", fetch(given)::String)
    end
    function run_other(text::String)
        return fetch(@async begin
            current_task().storage = text
            try
                task_local_storage()
            catch exception
                return string(exception isa TypeError)
            end
            return "no exception"
        end)::String
    end
    function run_sticky(text::String)
        task = Task(() -> 1)
        made = @async 1
        wait(made)
        parts = [task.sticky, made.sticky, current_task().sticky]
        task.sticky = false
        push!(parts, task.sticky)
        object = Any[task][1]
        object.sticky = 1
        push!(parts, object.sticky::Bool)
        try
            object.sticky = 2
        catch exception
            push!(parts, exception isa InexactError)
        end
        object.storage = 5
        return string(parts, " ", task.storage)
    end

    function draw!(play::Play, limit::Int)
        play.seed = rem(play.seed * 1103515245 + 12345, 2147483648)
        return rem(div(play.seed, 65536), limit) + 1
    end
    function show_place(value)
        if value isa Place
            return string("place", value.number)
        end
        return string(value)
    end
    function show_storage(name::Int)
        text = string(name, ":")
        for key in 1:4
            text = string(text, " ", show_place(get(task_local_storage(), key, nothing)))
        end
        return text
    end
    function act!(play::Play, name::Int, depth::Int)
        for index in 1:draw!(play, 6)
            action = draw!(play, 8)
            key = draw!(play, 4)
            if action == 1 && length(play.tasks) < 10
                next = length(play.tasks) + 1
                push!(play.tasks, @async act!(play, next, 0))
            elseif action == 2
                yield()
            elseif action == 3
                delete!(task_local_storage(), key)
            elseif action == 4 && depth < 4
                try
                    task_local_storage(() -> act!(play, name, depth + 1), key, Place(draw!(play, 100)))
                catch exception
                    push!(play.log, string(name, " caught ", exception isa KeyError))
                end
            elseif action == 5 && depth > 0
                task_local_storage(100)
            else
                task_local_storage(key, string("text", draw!(play, 100)))
            end
            push!(play.log, show_storage(name))
        end
        return
    end
    function run_play(text::String)
        play = Play(parse(Int, text), String[], Task[])
        push!(play.tasks, @async act!(play, 1, 0))
        index = 1
        while index <= length(play.tasks)
            wait(play.tasks[index])
            index = index + 1
        end
        return join(play.log, "\\n")
    end
    """

# What only Giulia shows: the first task starts without an entry, and a value goes away with its task.
const LOST_STORAGE_TEXT = """
    mutable struct Place
        number::Int
    end
    function run_first(text::String)
        is_empty = isempty(task_local_storage())
        task_local_storage(:name, text)
        return string(is_empty, " ", task_local_storage(:name))
    end
    function keep_place(number::Int)
        place = Place(number)
        reference = WeakRef(place)
        wait(@async task_local_storage(:place, place))
        return reference
    end
    function run_lost(text::String)
        lost = 0
        for reference in [keep_place(number) for number in 1:100]
            GC.gc()
            if reference.value === nothing
                lost = lost + 1
            end
        end
        return string(lost >= 98)
    end
    """

@testset "the storage of a task" begin
    each_check = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")
    names = [String(m.captures[1]) for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, STORAGE_TEXT) if m.captures[1] != "run_play"]
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    make_plays(numbers) = ["run_play" => string(number) for number in numbers]
    program_module = define_in_julia(STORAGE_TEXT)
    function find_storage_differences(calls; settings...)
        results = run_calls(compile_program(STORAGE_LIBRARY * "\n" * STORAGE_TEXT; settings...), calls)
        return [(call, expected, result) for (call, result) in zip(calls, results) for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)]
    end
    @test length(names) == 9
    @test find_storage_differences([calls; make_plays(1:500)]) == []
    @test find_storage_differences([calls; make_plays(501:550)]; copy_limit = 0) == []
    @test find_storage_differences([calls; make_plays(551:600)]; safety_level = 2) == []
    withenv(() -> (@test find_storage_differences([calls; make_plays(601:650)]) == []), each_check...)
    @test [result.text for result in run_calls(compile_program(STORAGE_LIBRARY * "\n" * LOST_STORAGE_TEXT), ["run_first" => "a", "run_lost" => ""])] == ["true a", "true"]
end

@testset "the fields of a task that a program can not write or read" begin
    find_messages(body) = [error.message for error in check_program(make_program("function f(task::Task)\n $body\n return\nend"))["f(Task)"].errors]
    @test find_messages("task.storage = 5\n task.sticky = false") == []
    @test find_messages("task.result = 5") == ["a program can only read the field result of a Task; `schedule(task, exception; error = true)` ends its wait with an exception"]
    @test find_messages("task.sticky = \"a\"") != []
    @test any(contains("the fields that a program can read are `state`, `result`, `exception`, `storage` and `sticky`"), find_messages("y = task.code"))
end

# The programs give the same with each number of threads. In Julia, a task of `Threads.@spawn` can run on another thread at the same time.
const THREAD_TEXT = """
    mutable struct Box
        task::Task
    end
    function measure_text(text::String)
        return ncodeunits(text)
    end
    function run_spawn(text::String)
        first = Threads.@spawn measure_text(text)
        second = Threads.@spawn :interactive measure_text(text) + 1
        third = Threads.@spawn(:default, measure_text(text) + 2)
        fourth = Threads.@spawn(measure_text(text) + 3)
        fifth = Threads.@spawn :samepool begin
            yield()
            return measure_text(text) + 4
        end
        return string(fetch(first)::Int, fetch(second)::Int, fetch(third)::Int, fetch(fourth)::Int, fetch(fifth)::Int, first.sticky, second.sticky, third.sticky, fourth.sticky, fifth.sticky)
    end
    function run_many(text::String)
        tasks = [Threads.@spawn(sum_to(number)) for number in 1:50]
        total = 0
        for task in tasks
            total += fetch(task)::Int
        end
        return string(total)
    end
    function sum_to(number::Int)
        total = 0
        for index in 1:number
            total += index
        end
        return total
    end
    function run_throw(text::String)
        task = Threads.@spawn throw(ArgumentError(text))
        try
            wait(task)
        catch exception
            return string(exception isa TaskFailedException, (task.exception::ArgumentError).msg)
        end
        return "no exception"
    end
    function run_empty(text::String)
        task_local_storage(:name, text)
        return string(fetch(Threads.@spawn haskey(task_local_storage(), :name)))
    end
    function run_given(text::String)
        box = Box(Task(() -> measure_text(text)))
        box.task.sticky = true
        first = ccall(:jl_set_task_tid, Cint, (Any, Cint), box.task, 0)
        second = ccall(:jl_set_task_tid, Cint, (Any, Cint), box.task, threadid())
        third = ccall(:jl_set_task_tid, Cint, (Any, Cint), box.task, Int32(0))
        thread = threadid()
        ccall(:jl_set_task_tid, Cint, (Any, Cint), box.task, thread - 1) == 1 || error("the task has no thread")
        ccall(:jl_set_task_tid, Int32, (Any, Int32), box.task, thread - 1) == 1 || error("the task has no thread")
        schedule(box.task)
        return string(first, second, third, fetch(box.task)::Int, typeof(first))
    end
    function run_pool(text::String)
        task = Task(() -> 5)
        task.sticky = false
        _spawn_set_thrpool(task, :interactive)
        _spawn_set_thrpool(task, :default)
        try
            _spawn_set_thrpool(task, Symbol(text))
        catch exception
            return string("the text: ", (exception::ArgumentError).msg)
        end
        return "no exception"
    end
    function run_wrong_pool(text::String)
        parts = String[]
        for action in [() -> threadpooltids(Symbol(text)), () -> nthreads(Symbol(text))]
            try
                action()
            catch exception
                push!(parts, (exception::ErrorException).msg)
            end
        end
        return join(parts, " ")
    end
    function run_atomic(text::String)
        count = Atomic{Int}(5)
        parts = Any[atomic_add!(count, 3), atomic_sub!(count, 1), atomic_and!(count, 6), atomic_or!(count, 9), atomic_xor!(count, 5), atomic_max!(count, 7),
            atomic_min!(count, 2), atomic_xchg!(count, 40), atomic_cas!(count, 40, 50), atomic_cas!(count, 40, 60), count[]]
        return join(parts, " ")
    end
    function run_atomic_types(text::String)
        flag = Atomic{Bool}(false)
        number = Atomic{Float64}(1.5)
        small = Atomic{UInt8}(0xff)
        name = Atomic{String}(text)
        empty = Atomic()
        parts = Any[atomic_xchg!(flag, true), flag[], atomic_cas!(flag, false, true), atomic_add!(number, 1), number[], atomic_add!(small, 0x02), small[],
            atomic_xchg!(name, "new"), name[], empty[], Atomic{Int32}()[], Atomic{Int}(3.0)[], atomic_xchg!(empty, 4.0), empty[], atomic_cas!(empty, 4.0, 5), empty[], atomic_fence()]
        return join(parts, " ")
    end
    function run_atomic_error(text::String)
        count = Atomic{Int}(1)
        parts = String[]
        for action in [() -> atomic_xchg!(count, 2.5), () -> atomic_add!(count, 2.5), () -> Atomic{Int}(2.5)]
            try
                action()
                push!(parts, "no exception")
            catch exception
                push!(parts, string(exception isa InexactError, exception isa TypeError))
            end
        end
        return string(join(parts, " "), count[])
    end
    """

# Julia gives these answers with `--threads=1,0`. The process of the tests can have another number.
const ONE_THREAD_TEXT = """
    function run_numbers(text::String)
        return string(threadid(), nthreads(), maxthreadid(), nthreads(:default), nthreads(:interactive), threadpool(), threadpooltids(:default), threadpooltids(:interactive))
    end
    function run_task(text::String)
        return string(fetch(Threads.@spawn threadid())::Int, ccall(:jl_set_task_tid, Cint, (Any, Cint), Task(() -> 1), 1))
    end
    """

@testset "the names of the threads with one thread" begin
    names = [String(m.captures[1]) for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, THREAD_TEXT)]
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    @test length(names) == 10
    program_module = define_in_julia("using Base.Threads: Threads, Atomic, _spawn_set_thrpool, threadpooltids, threadid, nthreads, atomic_add!, atomic_sub!, atomic_and!, atomic_or!, atomic_xor!, " *
                                     "atomic_max!, atomic_min!, atomic_xchg!, atomic_cas!, atomic_fence\n" * THREAD_TEXT)
    for safety_level in (1, 2)
        results = run_calls(compile_program(STORAGE_LIBRARY * "\n" * THREAD_TEXT; safety_level), calls)
        @test [(call, expected, result) for (call, result) in zip(calls, results) for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)] == []
    end
    @test [result.text for result in run_calls(compile_program(STORAGE_LIBRARY * "\n" * ONE_THREAD_TEXT), ["run_numbers" => "", "run_task" => ""])] == ["11110default[1]Int64[]", "10"]
end

@testset "the text of a `@spawn`" begin
    texts = ["y = @spawn g()" => "y = Threads.@spawn g()", "y = Threads.@spawn(:default, g())" => "y = Threads.@spawn :default g()", "y = Threads.@spawn(g()).state" => "y = (Threads.@spawn g()).state",
             "Threads.@spawn :samepool begin\n g()\nend" => "Threads.@spawn :samepool begin\n        g()\n    end", "Threads.@spawn begin\n a = 1\n g()\nend" => "Threads.@spawn begin\n        a = 1\n        g()\n    end",
             "ccall(:jl_set_task_tid, Cint, (Any, Int32), task, 1+2)" => "ccall(:jl_set_task_tid, Cint, (Any, Cint), task, 1 + 2)"]
    @test [(text, shown, format_text("function f(task)\n $text\n return\nend")) for (text, shown) in texts if format_text("function f(task)\n $text\n return\nend") != "function f(task)\n    $shown\n    return\nend\n"] == []
end

const ATOMIC_FIELD_TEXT = """
    mutable struct Work
        name::String
    end
    mutable struct Progress{T}
        @atomic count::Int
        name::String
        "The work of now."
        @atomic work::Union{Work,Nothing}
        @atomic rate::Float64
        @atomic is_done::Bool
        @atomic steps::Vector{Int}
        @atomic given
        @atomic item::T
    end
    function make_progress(text::String)
        return Progress{Int}(1, text, nothing, 2, false, Int[], text, 3)
    end
    function run_fields(text::String)
        progress = make_progress(text)
        @atomic progress.count = ncodeunits(text)
        @atomic progress.count += 2
        size = 5
        @atomic progress.count -= size
        @atomic progress.rate *= 2
        @atomic progress.item += size
        @atomic progress.work = Work(text)
        steps = @atomic progress.steps
        @atomic progress.steps = [steps..., 4]
        isempty(text) || @atomic progress.is_done = true
        @atomic progress.given = 4
        work = @atomic progress.work
        return string(@atomic(progress.count), progress.rate, (@atomic progress.rate) + 1, work === nothing ? "none" : work.name, @atomic(progress.steps)[1], length(steps),
            (@atomic progress.is_done) ? "done" : "open", @atomic(progress.given), progress.item)
    end
    function run_places(text::String)
        items = [make_progress(text), make_progress("other")]
        calls = Int[]
        function find_item(number)
            push!(calls, number)
            return items[number]
        end
        @atomic find_item(1).count += 7
        @atomic items[2].count = 1.0
        @atomic find_item(2).work = Work("given")
        return string(@atomic(items[1].count), @atomic(items[2].count), length(calls), (@atomic find_item(2).work)::Work === items[2].work)
    end
    function run_wrong(text::String)
        progress = make_progress(text)
        try
            @atomic progress.count = 1.5
        catch exception
            return string(exception isa InexactError, @atomic progress.count)
        end
        return "no exception"
    end
    function run_tasks(text::String)
        progress = make_progress(text)
        tasks = [Threads.@spawn(for _ in 1:100
            @atomic progress.count += 1
        end) for _ in 1:4]
        for task in tasks
            wait(task)
        end
        return string(@atomic progress.count)
    end
    function run_general(text::String)
        values = Any[make_progress(text), Progress{String}(1, text, nothing, 2.0, false, Int[], text, "item")]
        total = 0
        for value in values
            progress = value::Progress
            @atomic progress.count += 3
            total += @atomic progress.count
        end
        return string(total, (values[2]::Progress).item)
    end
    # The own methods take no order, so a use with an `@atomic` does not run them.
    mutable struct Counter
        @atomic count::Int
        reads::Int
    end
    function Base.getproperty(counter::Counter, name::Symbol)
        setfield!(counter, :reads, getfield(counter, :reads) + 1)
        return getfield(counter, name)
    end
    function Base.setproperty!(counter::Counter, name::Symbol, given)
        return setfield!(counter, :reads, given)
    end
    function run_own_methods(text::String)
        counter = Counter(ncodeunits(text), 0)
        @atomic counter.count += 3
        @atomic counter.count = @atomic(counter.count) + 2
        before = getfield(counter, :reads)
        counter.count = 10
        return string(before, " ", counter.count, " ", getfield(counter, :reads))
    end
    # A write and an update as a part of a value, in the order of Julia.
    function run_values(text::String)
        progress = make_progress(text)
        steps = Int[]
        note(count) = (push!(steps, count); count)
        first = note(progress.count) + (@atomic progress.count += 2)
        second = isempty(text) ? (@atomic progress.count = first + 1) : 0
        third = note(progress.count) + (@atomic progress.item = let part = note(first)
            part * 2
        end)
        change(factor) = (@atomic progress.count *= factor; @atomic progress.count)
        fourth = change(3) + note(@atomic progress.count)
        while (@atomic progress.count -= 5) > 0
            push!(steps, progress.count)
        end
        return string(first, " ", second, " ", third, " ", fourth, " ", steps, " ", progress.item)
    end
    # Each order gives the same with one thread.
    function run_orders(text::String)
        progress = make_progress(text)
        @atomic :monotonic progress.count = ncodeunits(text)
        @atomic :release progress.is_done = ncodeunits(text) > 1 ? true : false
        @atomic :unordered progress.rate = 2.5
        @atomic :acquire_release progress.count += 4
        @atomic :monotonic progress.count *= 2
        if (@atomic :monotonic progress.count) == 8
            return "empty"
        end
        return string(@atomic(:acquire, progress.count) + 1, " ", @atomic(:unordered, progress.rate), " ", @atomic :sequentially_consistent progress.is_done)
    end
    # A swap gives the value from before. The object and the new value run first.
    function run_swaps(text::String)
        progress = make_progress(text)
        other = make_progress("other")
        steps = String[]
        note(name, value) = (push!(steps, name); value)
        first = @atomicswap progress.count = 7
        second = @atomicswap note("object", progress).count = note("value", (@atomic progress.count) + 1)
        if (@atomicswap :monotonic progress.rate = ncodeunits(text)) !== 0.5
            push!(steps, "changed")
        end
        @atomicswap progress.is_done = true
        work = @atomicswap :acquire_release progress.work = Work("new")
        moved = progress
        third = @atomicswap moved.count = (moved = other; count = 20; count)
        return string(first, " ", second, " ", third, " ", progress.count, " ", other.count, " ", count, " ", progress.rate, " ", progress.is_done, " ", work === nothing ? "none" : work.name, " ",
            (progress.work::Work).name, " ", steps, " ", note("last", (@atomicswap progress.given = text;)), " ", progress.given)
    end
    function run_swap_error(text::String)
        progress = make_progress(text)
        before = progress.count
        try
            @atomicswap progress.count = ncodeunits(text) + 0.5
        catch exception
            return string(exception isa InexactError, progress.count == before)
        end
        return "no error"
    end
    # Only the run knows the struct of each item.
    function run_open(text::String)
        items = Any[make_progress(text), Counter(4, 0)]
        for item in items
            @atomic item.count = ncodeunits(text)
            @atomic item.count += 2
            @atomic item.count = @atomic(item.count) * 3
            @atomic item.count = (@atomicswap item.count = 100)::Int + @atomic(:monotonic, item.count)::Int
        end
        return string(@atomic(items[1].count), " ", @atomic(items[2].count), " ", getfield(items[2], :reads))
    end
    """

@testset "the fields with an `@atomic`" begin
    names = [String(m.captures[1]) for m in eachmatch(r"^function (run_\w+)\(text::String\)"m, ATOMIC_FIELD_TEXT)]
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    @test length(names) == 11
    program_module = define_in_julia(ATOMIC_FIELD_TEXT)
    for settings in ((;), (; safety_level = 2), (; copy_limit = 0))
        results = run_calls(compile_program(STORAGE_LIBRARY * "\n" * ATOMIC_FIELD_TEXT; settings...), calls)
        @test [(call, expected, result) for (call, result) in zip(calls, results) for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)] == []
    end
end

@testset "the errors and the text of an `@atomic`" begin
    make_text(body) = "struct Large\n first::Int\n second::Int\nend\nmutable struct Item\n @atomic count::Int\n size::Int\nend\nfunction f(item::Item, x::Int)\n $body\n return\nend"
    form, field_form, order_form, swap_form = Compiler.ATOMIC_FORM, Compiler.ATOMIC_FIELD_FORM, Compiler.ORDER_FORM, Compiler.SWAP_FORM
    "The messages of the reader, or those of the checker about one definition."
    function list_messages(text, slot)
        try
            return [error.message for error in check_program(make_program(text))[slot].errors]
        catch exception
            exception isa ReadException || rethrow()
            return [error.message for error in exception.errors]
        end
    end
    for (body, message) in (
        "@atomic item.size = 1" => "the field size of Item has no `@atomic` in its struct, so no use of it has one", "y = @atomic item.size" => "the field size of Item has no `@atomic` in its struct, so no use of it has one",
        "@atomic item.size += 1" => "the field size of Item has no `@atomic` in its struct, so no use of it has one",
        "item.count = 1" => "the field count of Item has an `@atomic` in its struct; write it as `@atomic object.count = value`",
        "item.count += 1" => "the field count of Item has an `@atomic` in its struct; write it as `@atomic object.count = value`",
        "setfield!(item, :count, 1)" => "the field count of Item has an `@atomic` in its struct; write it as `@atomic object.count = value`",
        "setproperty!(item, :count, 1)" => "the field count of Item has an `@atomic` in its struct; write it as `@atomic object.count = value`",
        "@atomic item.count += g(x)" => "`@atomic item.count += g(x)`: $form", "@atomic item.count + 1" => "`@atomic item.count + 1`: $form", "y = @atomic x" => "`@atomic x`: $form",
        "y = @atomic" => "`@atomic`: $form", "y = @atomic :release item.count" => "`@atomic :release item.count`: $order_form",
        "@atomic :acquire item.count = 1" => "`@atomic :acquire item.count = 1`: $order_form", "@atomic :unordered item.count += 1" => "`@atomic :unordered item.count += 1`: $order_form",
        "y = @atomicswap :unordered item.count = 1" => "`@atomicswap :unordered item.count = 1`: $order_form", "y = @atomic :other item.count" => "`@atomic :other item.count`: $form",
        "y = @atomicswap item.count" => "`@atomicswap item.count`: $swap_form", "@atomicswap item.count += 1" => "`@atomicswap item.count += 1`: $swap_form",
        "y = @atomicswap item.size = 1" => "the field size of Item has no `@atomic` in its struct, so no use of it has one", "y = @atomic max(item.count, 1)" => "`@atomic max(item.count, 1)`: $form",
        "@atomic x = 1" => "`@atomic x = 1`: $form")
        @test (body, list_messages(make_text(body), "f(Item, Int)")) == (body, [message])
    end
    for body in ("y = item.count", "y = @atomic item.count", "@atomic item.count = x", "@atomic item.count += x", "y = @atomic(item.count) + 1", "y = getfield(item, :count)", "y = @atomicswap item.count = x", "@atomic :monotonic item.count += x")
        @test (body, list_messages(make_text(body), "f(Item, Int)")) == (body, [])
    end
    for (text, message) in ("struct A\n @atomic x::Int\nend" => field_form, "mutable struct A\n @atomic x::Int = 1\nend" => field_form, "mutable struct A\n @atomic(x::Int)\nend" => field_form,
                            "struct B\n x::Int\n y::Int\nend\nmutable struct A\n @atomic x::B\nend" => "an `@atomic` field holds one number or one address, and a value of B is no such value; use a `mutable struct`")
        @test (text, filter(!contains(message), list_messages(text, "A"))) == (text, [])
    end
    texts = ["y = @atomic(a.b)" => "y = @atomic a.b", "y = (@atomic a.b) + 1" => "y = @atomic(a.b) + 1", "@atomic a.b=c" => "@atomic a.b = c", "@atomic a.b+=2" => "@atomic a.b += 2", "@atomic a.b=@atomic(a.b)+d" => "@atomic a.b = @atomic(a.b) + d", "c && @atomic a.b = 1" => "c && @atomic a.b = 1",
             "@atomic f(a).b.c -= d" => "@atomic f(a).b.c -= d", "y = (@atomic a.b).c" => "y = @atomic(a.b).c", "return @atomic a.b" => "return @atomic a.b", "y = [@atomic(a.b), 1]" => "y = [@atomic(a.b), 1]",
             "y = @atomic :monotonic a.b" => "y = @atomic :monotonic a.b", "y = (@atomic :acquire a.b) + 1" => "y = @atomic(:acquire, a.b) + 1", "y = @atomic( :acquire,a.b )" => "y = @atomic :acquire a.b",
             "@atomic :monotonic a.b+=2" => "@atomic :monotonic a.b += 2", "@atomic :sequentially_consistent a.b = c" => "@atomic a.b = c", "y = @atomicswap a.b=f(c)" => "y = @atomicswap a.b = f(c)",
             "y = (@atomicswap :monotonic a.b = c) + 1" => "y = (@atomicswap :monotonic a.b = c) + 1", "@atomicswap a.b = c" => "@atomicswap a.b = c"]
    show_text(text) = format_text("function g(a, c, d)\n $text\nend")
    @test [(text, shown, show_text(text)) for (text, shown) in texts if show_text(text) != "function g(a, c, d)\n    $shown\nend\n"] == []
    struct_text = "mutable struct A{T} <: B\n    \"The count.\"\n    @atomic count::Int\n    # a comment\n    @atomic value\n    @atomic item::T                          # the item\n    size::Int\nend\n"
    @test format_text(struct_text) == struct_text
end
