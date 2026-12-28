# The open arenas in an instance: the variables stay whole after a request that ended in a block, and after each other way to end a block.

using Random: Xoshiro

load_helpers("InstanceRequest", "LanguageRun", "LanguageText")

const ARENA_INSTANCE_PROGRAM = TEXT_FUNCTIONS * """
    const DEEP = 100000000
    mutable struct Item
        name::String
        number::Int
        next::Union{Item, Nothing}
        value::Any
    end
    mutable struct Store
        items::Vector{Item}
        names::Vector{String}
        last::Union{Item, Nothing}
        kept::Any
        tasks::Vector{Task}
        changed::Base.Condition
    end
    function make_store()
        return Store(Item[], String[], nothing, 0, Task[], Base.Condition())
    end
    function make_item(number::Int)
        return Item(string("item-", number), number, nothing, string(number))
    end
    function make_garbage(count::Int)
        total = 0
        for number in 1:count
            total = total + length([number, number + 1])
        end
        return total
    end
    function add_by_copy(store::Store, number::Int)
        run_in_arena() do
            push!(store.names, string("name-", number))
            store.kept = string("kept-", number)
            make_garbage(200)
        end
        return length(store.names)
    end
    function add_by_join(store::Store, number::Int)
        run_in_arena() do
            item = make_item(number)
            push!(store.items, item)
            item.next = store.last
            store.last = item
            make_garbage(200)
            item.value = [string("late-", number)]
        end
        return length(store.items)
    end
    function add_result(store::Store, number::Int)
        item = run_in_arena() do
            make_garbage(200)
            new = make_item(number)
            new.next = make_item(number + 1)
            return new
        end
        push!(store.items, item)
        return length(store.items)
    end
    function add_beside(store::Store, number::Int)
        run_in_arena() do
            name = string("beside-", number)
            make_beside(store) do
                item = make_item(number)
                item.value = name
                push!(store.items, item)
            end
            push!(store.names, place_beside(store, string("place-", number)))
            make_garbage(200)
        end
        return length(store.items)
    end
    function add_from_task(store::Store, number::Int)
        run_in_arena() do
            task = @async add_by_join(store, number)
            make_garbage(200)
            wait(task)
            push!(store.names, string("task-", number))
        end
        return length(store.items)
    end
    function show_part(value)
        if value isa String
            return value
        elseif value isa Vector{String}
            return join_texts(value, "+")
        end
        return "none"
    end
    function show_store(store::Store)
        parts = String[]
        for item in store.items
            next = item.next
            next_name = "-"
            if next !== nothing
                next_name = next.name
            end
            push!(parts, string(item.name, ":", item.number, ":", next_name, ":", show_part(item.value)))
        end
        return string(join_texts(parts, " "), " | ", join_texts(store.names, " "), " | ", show_part(store.kept))
    end
    function is_whole(store::Store)
        for item in store.items
            item.name == string("item-", item.number) || return false
            part = show_part(item.value)
            part == string(item.number) || part == string("late-", item.number) || return false
        end
        for name in store.names
            ncodeunits(name) > 5 && codeunit(name, 1) == UInt8('n') && codeunit(name, 5) == UInt8('-') || return false
        end
        return true
    end
    function go_deep(count::Int)::Int
        count == 0 && return 1
        return 0 - go_deep(count - 1)
    end
    function fill_memory()
        kept = Vector{Int}[]
        while true
            push!(kept, [1, 2, 3])
        end
    end
    function stop_in_arena(store::Store, way::Int)
        run_in_arena() do
            push!(store.names, string("name-", way))
            run_in_arena() do
                item = make_item(way)
                push!(store.items, item)
                if way == 1
                    error(string("no ", length(store.items)))
                elseif way == 2
                    item.number = go_deep(DEEP)
                elseif way == 3
                    fill_memory()
                elseif way == 4
                    make_garbage(100000000000)
                elseif way == 5
                    make_beside(() -> error(string("beside ", length(store.items))), store)
                end
            end
        end
        return 0
    end
    function stop_deep(store::Store, way::Int, depth::Int)::Int
        depth == 0 && return stop_in_arena(store, way)
        return 0 - stop_deep(store, way, depth - 1)
    end
    function catch_error()
        try
            error("caught")
        catch
            return 1
        end
    end
    function change_forever(store::Store)
        number = 0
        while true
            number = number + 1
            add_by_copy(store, number)
            add_by_join(store, number)
            if length(store.items) > 50
                store.items = Item[]
                store.names = String[]
                store.last = nothing
            end
        end
    end
    function leave_waiting(store::Store)
        run_in_arena() do
            push!(store.tasks, @async run_in_arena() do
                names = [string("name-", 7)]
                wait(store.changed)
                push!(store.names, names[1])
            end)
            yield()
            push!(store.names, string("name-", 8))
        end
        return length(store.tasks)
    end
    """

@testset "the open arenas in an instance" begin
    compiled = compile_program(ARENA_INSTANCE_PROGRAM)
    julia_module = define_in_julia(ARENA_INSTANCE_PROGRAM)

    @testset "the variables stay after a request that ended in a block" begin
        random = Xoshiro(1)
        for setting in (["GIULIA_SEARCH_EACH" => "100"], ["GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing], ["GIULIA_JOIN_EACH" => "2"], ["GIULIA_ARENAS" => "0"]), has_backup in (true, false)
            instance = withenv(() -> start_instance(compiled; has_backup), setting...)
            evaluate!(instance, "store = make_store()")
            store = @invokelatest julia_module.make_store()
            differences = []
            for number in 1:25
                name = rand(random, (:add_by_copy, :add_by_join, :add_result, :add_beside, :add_from_task))
                answer = evaluate!(instance, "$name(store, $number)\nshow_store(store)")
                @invokelatest getfield(julia_module, name)(store, number)
                expected = repr(@invokelatest julia_module.show_store(store))
                answer.text == expected || push!(differences, (number, name, answer, expected))
            end
            @test (setting, has_backup, differences) == (setting, has_backup, [])
            stop_instance(instance)
        end
    end

    @testset "a request can open an arena, also when the program has none" begin
        for program in (compiled, compile_program("function get_one()\n return 1\nend"))
            instance = start_instance(program)
            @test evaluate!(instance, "names = [\"a\"]\nnumber = run_in_arena() do\n push!(names, string(\"b\", length(names)))\n return length(names)\nend").text == "2"
            @test evaluate!(instance, "run_in_arena(() -> push!(names, string(\"c\", number)))\nnames").text == "[\"a\", \"b1\", \"c2\"]"
            stop_instance(instance)
        end
    end

    @testset "each way to end a request inside of two blocks leaves the variables whole" begin
        for has_backup in (true, false)
            instance = start_instance(compiled; has_backup, memory_limit = 2^26)
            evaluate!(instance, "store = make_store()\nadd_by_join(store, 9)")
            for (way, outcome, reason) in ((1, Giulia.stopped, "no 2"), (2, Giulia.stack_full, "the stack is full"), (3, Giulia.stopped, "the run used"), (4, Giulia.time_over, ""), (5, Giulia.stopped, "beside "))
                answer = evaluate!(instance, "stop_deep(store, $way, 100)"; time_limit = outcome == Giulia.time_over ? 0.1 : 5.0)
                @test (way, answer.outcome, startswith(answer.text, reason), answer.changed) == (way, outcome, true, [])
                # No block of the request is open any more. Else the exception of the next request, which has its `try` further out in the stack, would free the value.
                @test evaluate!(instance, "item = make_item($way)\ncatch_error()\nmake_garbage(5000)\nitem.name").text == "\"item-$way\""
                @test evaluate!(instance, "make_garbage(5000)\nis_whole(store)").text == "true"
            end
            @test evaluate!(instance, "(length(store.items), length(store.names))").text == (has_backup ? "(1, 0)" : "(6, 5)")
            @test evaluate!(instance, "add_by_join(store, 10)\nadd_by_copy(store, 10)").text == (has_backup ? "1" : "6")
            stop_instance(instance)
        end
    end

    @testset "a time limit at any place of a block leaves an instance without a backup whole" begin
        instance = start_instance(compiled; has_backup = false)
        process = evaluate!(instance, "store = make_store()").process
        for round in 1:30
            answer = evaluate!(instance, "change_forever(store)"; time_limit = 0.003 + 0.0007 * round)
            @test answer !== nothing && answer.outcome == Giulia.time_over
            answer === nothing && break
            answer = evaluate!(instance, "make_garbage(5000)\nis_whole(store)")
            @test answer !== nothing && (answer.text, answer.process) == ("true", process)
            answer === nothing && break
        end
        process_running(instance.process) && stop_instance(instance)
    end

    @testset "a copy of an instance has the values of its blocks" begin
        instance = start_instance(compiled)
        evaluate!(instance, "store = make_store()\nadd_by_join(store, 1)\nadd_by_copy(store, 1)")
        _, copy = copy_instance!(instance, "copy")
        connect_again!(instance)
        evaluate!(copy, "add_by_join(store, 2)")
        @test evaluate!(copy, "make_garbage(5000)\n(length(store.items), is_whole(store))").text == "(2, true)"
        @test evaluate!(instance, "make_garbage(5000)\n(length(store.items), is_whole(store))").text == "(1, true)"
        stop_instance(copy)
        stop_instance(instance)
    end

    @testset "a task that waits in its arena ends with the request" begin
        for has_backup in (true, false)
            instance = start_instance(compiled; has_backup)
            evaluate!(instance, "store = make_store()")
            answer = evaluate!(instance, "leave_waiting(store)")
            @test (answer.outcome, answer.text) == (Giulia.stopped, "1 task of the request did not end")
            @test evaluate!(instance, "make_garbage(5000)\n(length(store.tasks), length(store.names), is_whole(store))").text == (has_backup ? "(0, 0, true)" : "(1, 1, true)")
            @test evaluate!(instance, "add_by_join(store, 3)").text == "1"
            stop_instance(instance)
        end
    end

    @testset "a copy and an update directly after a request that stopped in its blocks" begin
        for (code, count) in (("stop_deep(store, 4, 100)", 1), ("leave_waiting(store)", 0), ("leave_waiting(store)\nstop_deep(store, 1, 100)", 1), ("own = current_task()\npush!(store.tasks, own)\nstop_deep(store, 5, 100)", 1))
            instance = start_instance(compiled; has_backup = false)
            evaluate!(instance, "store = make_store()")
            @test evaluate!(instance, code; time_limit = 0.1).outcome != Giulia.passed
            _, copy = copy_instance!(instance, "copy")
            connect_again!(instance)
            @test first(update!(instance, 5; old = ["Missing"])) == 0
            for process in (copy, instance)
                @test evaluate!(process, "make_garbage(5000)\n(length(store.items), is_whole(store))").text == "($count, true)"
                @test evaluate!(process, "add_by_join(store, 3)").text == string(count + 1)
                stop_instance(process)
            end
        end
    end
end
