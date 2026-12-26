# The command `giulia explain`: the first call that gives something else than in the last program where the test passed.

load_helpers("Example", "NamedProgram", "NewServerUse", "OpenValueProgram", "ServerUse")

"""
Give a server each of some edits of one branch, run the tests after each one, and ask for the report of a test. An edit is a program, or a command with
one or more names, such as `"delete" => "area(Ring)"`.
"""
function explain_edits(test, edits...; time_limit = 1.0)
    with_server(; time_limit) do server
        ask(arguments...; input = "") = ask_server(server, arguments...; input).text
        for edit in edits
            answer = edit isa Pair ? ask(first(edit), "main", vcat(last(edit))...) : ask("set", "main"; input = edit)
            contains(answer, "\"errors\": []") || error(answer)
            ask("test", "main")
        end
        return chomp(ask("explain", "main", test))
    end
end

"The first difference after one edit."
explain_edit(test, program, edit; options...) = read_difference(explain_edits(test, program, edit; options...))

const TABLE_PROGRAM = """
    mutable struct Table
        names::Vector{String}
        counts::Vector{Int}
        last::String
    end
    function find_place(table::Table, name::String)
        for index in 1:length(table.names)
            if table.names[index] == name
                return index
            end
        end
        return 0
    end
    function count_name!(table::Table, name::String)
        place = find_place(table, name)
        if place == 0
            push!(table.names, name)
            push!(table.counts, 0)
            place = length(table.names)
        end
        table.counts[place] = table.counts[place] + 1
        table.last = name
    end
    function make_table(names::Vector{String})
        table = Table(String[], Int[], "")
        for name in names
            count_name!(table, name)
        end
        return table
    end
    function test_count()
        table = make_table(["a", "b", "a", "c"])
        return length(table.names) == 3 && table.counts[1] == 2 && table.counts[2] == 1 && table.counts[3] == 1
    end
    function test_place()
        table = make_table(["a", "b", "a", "c"])
        return find_place(table, "b") == 2 && table.last == "c"
    end
    """

const DEEP_PROGRAM = """
    function add_up(count::Int)::Int
        if count == 0
            return 0
        end
        return div(2 * add_up(count - 1), 2) + count
    end
    function halve(number::Int)
        while number > 10
            number = div(number, 2)
        end
        return number
    end
    function test_sum()
        return add_up(10) == 55
    end
    function test_large_sum()
        return add_up(20) == 210
    end
    function test_half()
        return halve(40) == 10
    end
    """

# `use_queue!` lets the array grow after `drop_items!`, so both runs of a report must ask for the same memory there.
const DROP_PROGRAM = """
    function drop_items!(queue::Vector{Int}, count::Int)
        for index in 1:count
            popfirst!(queue)
        end
    end
    function use_queue!(queue::Vector{Int}, count::Int)
        for number in 1:count
            push!(queue, number)
            push!(queue, number + 100)
            popfirst!(queue)
        end
        return copy(queue)
    end
    function sum_items(items::Vector{Int})
        sum = 0
        for item in items
            sum = sum + item
        end
        return sum
    end
    function run_queue()
        queue = [5, 6, 7, 8, 9]
        drop_items!(queue, 3)
        return 1000 * queue[1] + sum_items(use_queue!(queue, 30))
    end
    function test_queue()
        return run_queue() == 10320
    end
    """

const LETTER_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBC_abs_is_pure = true
    struct Pair
        first::Vector{Int}
        second::Vector{Int}
    end
    function add_letters!(bytes::Vector{UInt8}, count::Int)
        for index in 1:count
            push!(bytes, UInt8(97 + rem(index, 26)))
        end
    end
    function write_letters(count::Int)
        bytes = UInt8[]
        add_letters!(bytes, count)
        return String(copy(bytes))
    end
    function test_letters()
        text = write_letters(200)
        return codeunit(text, 100) == UInt8(119) && ncodeunits(text) == 200
    end
    function make_pair()
        array = [1, 2]
        return Pair(array, array)
    end
    function test_pair()
        pair = make_pair()
        push!(pair.first, 3)
        return length(pair.second) == 3
    end
    function get_absolute(number::Int32)
        return ccall((:abs, LIBC), Int32, (Int32,), number)
    end
    function test_absolute()
        return get_absolute(Int32(0 - 5)) == Int32(5)
    end
    """

# C writes the exponent of the number into the `Ref`.
const SPLIT_PROGRAM = """
    const LIBM = "libm.so.6"
    mutable struct Ref{T}
        x::T
    end
    function split_number!(exponent::Ref{Cint}, number::Float64)
        ccall((:frexp, LIBM), Cdouble, (Cdouble, Ptr{Cint}), number, exponent)
        return nothing
    end
    function test_exponent()
        declares(outside_effect)
        exponent = Ref{Cint}(0)
        split_number!(exponent, 40.0)
        return exponent.x == Cint(6)
    end
    """

const STEP_PROGRAM = """
    mutable struct Log
        steps::Vector{Int}
    end
    function add_step!(log::Log, step::Int)
        push!(log.steps, step)
        yield()
        push!(log.steps, step + 1)
    end
    function get_last(steps::Vector{Int})
        return steps[length(steps)]
    end
    function add_last!(log::Log)
        last = get_last(log.steps)
        yield()
        push!(log.steps, last)
    end
    function run_steps()
        log = Log(Int[])
        tasks = Task[]
        for start in 1:3
            task = Task(() -> add_step!(log, 10 * start))
            push!(tasks, task)
            schedule(task)
        end
        for task in tasks
            wait(task)
        end
        return log.steps
    end
    function test_steps()
        steps = run_steps()
        return length(steps) == 6 && steps[1] == 10 && steps[4] == 11 && steps[6] == 31
    end
    function test_last()
        log = Log([4, 5])
        schedule(Task(() -> push!(log.steps, 9)))
        add_last!(log)
        return log.steps[4] == 5
    end
    """

# The box is empty at the start and at the end of `fill_box!`. Only the other task sees the value.
const BOX_PROGRAM = """
    mutable struct Box
        value::Int
    end
    function fill_box!(box::Box, value::Int)
        box.value = value + 1
        yield()
        box.value = 0
        return nothing
    end
    function empty_box!(box::Box, results::Vector{Int})
        while box.value == 0
            yield()
        end
        push!(results, box.value)
        return nothing
    end
    function run_box()
        box = Box(0)
        results = Int[]
        consumer = Task(() -> empty_box!(box, results))
        producer = Task(() -> fill_box!(box, 4))
        schedule(consumer)
        schedule(producer)
        wait(consumer)
        wait(producer)
        return results[1]
    end
    function test_box()
        return run_box() == 5
    end
    """

const NOTICE_PROGRAM = """
    function send(condition::Base.Condition, value::Int)
        if value > 2
            notify(condition, value * 2)
        end
        return nothing
    end
    function run_send(value::Int)
        condition = Base.Condition()
        schedule(Task(() -> send(condition, value)))
        return wait(condition)::Int
    end
    function test_send()
        return run_send(5) == 10
    end
    """

const START_PROGRAM = """
    function start_work!(results::Vector{Int}, count::Int)
        amount = count * 2
        task = Task(() -> push!(results, amount))
        schedule(task)
        return nothing
    end
    function wait_for_one(first::Task, second::Task)
        wait(first)
        return nothing
    end
    function add_late!(steps::Vector{Int})
        yield()
        push!(steps, 2)
    end
    function test_start()
        results = Int[]
        start_work!(results, 3)
        yield()
        return results[1] == 6 && length(results) == 1
    end
    function test_wait()
        steps = Int[]
        first = Task(() -> push!(steps, 1))
        second = Task(() -> add_late!(steps))
        schedule(first)
        schedule(second)
        wait_for_one(first, second)
        return length(steps) == 1
    end
    """

# An edit of a program with tasks, and the first difference that the report names.
const TASK_CASES = [
    ("test_steps()", STEP_PROGRAM, "step + 1" => "step + 2", ("add_step!(Log(Int[]), 10)", "log.steps[4]", "11", "12")),
    ("test_steps()", STEP_PROGRAM, "log.steps, step)" => "log.steps, step + 5)", ("add_step!(Log(Int[]), 10)", "log.steps[1]", "10", "15")),
    ("test_steps()", STEP_PROGRAM, "    yield()\n" => "", ("add_step!(Log(Int[]), 10)", nothing, "the call gives way to another task", "nothing")),
    ("test_steps()", STEP_PROGRAM, "10 * start" => "11 * start", ("closure 1 of run_steps()()", "log.steps[1]", "10", "11")),
    # Both functions change. The wrong value of the first one shows only after the wait of the second one.
    ("test_last()", STEP_PROGRAM, ["steps[length(steps)]" => "steps[1]", "last = get_last(log.steps)" => "last = 0 + get_last(log.steps)"], ("get_last([4, 5])", "result", "5", "4")),
    ("test_box()", BOX_PROGRAM, "value + 1" => "value + 2", ("fill_box!(Box(0), 4)", "box.value", "5", "6")),
    # The first change has no effect, and only the second one matters.
    ("test_box()", BOX_PROGRAM, ["box.value = value + 1" => "sum = 1 + value\n    box.value = sum", "results[1]" => "results[1] + 1"], ("run_box()", "result", "5", "6")),
    ("test_send()", NOTICE_PROGRAM, "value * 2" => "value * 3", ("send(Base.Condition(), 5)", "the values that the tasks get[1]", "10", "15")),
    ("test_send()", NOTICE_PROGRAM, "value > 2" => "value > 7", ("send(Base.Condition(), 5)", "the number of the tasks that can run", "1", "0")),
    ("test_start()", START_PROGRAM, "count * 2" => "count * 3", ("start_work!(Int[], 3)", "a Task in the memory.code.amount", "6", "9")),
    ("test_start()", START_PROGRAM, "schedule(task)" => "schedule(task)\n    schedule(Task(() -> push!(results, 1)))",
     ("start_work!(Int[], 3)", "the number of the tasks that can run", "1", "2")),
    ("test_wait()", START_PROGRAM, "    wait(first)" => "    wait(second)",
     ("wait_for_one(Task(:runnable), Task(:runnable))", "what the call waits for", "Task(:runnable)", "Task(:runnable) in another object"))]

@testset "the report of a test that does not pass" begin
    @testset "the first call, the place, both values, and the calls around it" begin
        @test explain_edits("test_advance()", EXAMPLE, replace(EXAMPLE, "position < 100" => "position < 7")) == string(
            "{\"test\": \"test_advance()\", \"outcome\": \"failed\", \"passed_in\": 2, \"first_difference\": {\"call\": \"wrap(7)\", ",
            "\"place\": \"result\", \"before\": \"7\", \"now\": \"0\", \"callers\": [",
            "{\"call\": \"advance(State(5, 2))\", \"expression\": \"wrap(state.position + state.speed)\"}, ",
            "{\"call\": \"test_advance()\", \"expression\": \"advance(State(5, 2))\"}]}}")
        @test explain_edits("test_advance()", EXAMPLE) == "{\"test\": \"test_advance()\", \"outcome\": \"passed\"}"
    end

    @testset "a place in an object that the call changed" begin
        explain(edit) = explain_edit("test_count()", TABLE_PROGRAM, replace(TABLE_PROGRAM, edit))
        @test explain("table.counts[place] + 1" => "table.counts[1] + 1") ==
              ("count_name!(Table([\\\"a\\\"], [1], \\\"a\\\"), \\\"b\\\")", "table.counts[2]", "1", "2")
        @test explain("push!(table.counts, 0)" => "push!(table.counts, 0)\n push!(table.counts, 7)")[2:4] == ("length(table.counts)", "1", "2; element 2 is 7")
        @test explain("Table(String[], Int[], \"\")" => "Table([\"x\"], [1], \"\")") ==
              ("make_table([\\\"a\\\", \\\"b\\\", \\\"a\\\", \\\"c\\\"])", "result.names[1]", "\\\"a\\\"", "\\\"x\\\"")
        @test explain("table.last = name" => "table.last = \"x\"") == (nothing, nothing, nothing, nothing)       # the test still passes
        @test explain_edit("test_place()", TABLE_PROGRAM, replace(TABLE_PROGRAM, "table.last = name" => "table.last = \"x\""))[2:4] ==
              ("table.last", "\\\"a\\\"", "\\\"x\\\"")
    end

    @testset "a field of a struct with a type parameter, whose fields have another order in memory" begin
        program = """
            mutable struct Cell{T}
                value::T
                size::Int8
                next::Union{Nothing,Cell{T}}
                place::Int
            end
            function change_cell!(cell::Cell, place::Int)
                cell.place = place + 1
                cell.size = 3
                return nothing
            end
            function test_cell()
                cell = Cell{Tuple{Int8,Int}}((Int8(1), 2), Int8(0), nothing, 5)
                change_cell!(cell, 7)
                return cell.place == 8 && cell.size == 3 && cell.value === (Int8(1), 2)
            end
            """
        call = "change_cell!(Cell{Tuple{Int8,Int}}((Int8(1), 2), Int8(0), nothing, 5), 7)"
        @test explain_edit("test_cell()", program, replace(program, "place + 1" => "place + 2")) == (call, "cell.place", "8", "9")
        @test explain_edit("test_cell()", program, replace(program, "size = 3" => "size = 4")) == (call, "cell.size", "Int8(3)", "Int8(4)")
        # The struct has another order in memory in each of the two programs.
        @test explain_edit("test_cell()", program, replace(program, "value::T" => "value::Tuple{Int8,Int}", "place + 1" => "place + 2"))[2:4] == ("cell.place", "8", "9")
    end

    @testset "a value that C wrote into a `Ref`" begin
        edit = replace(SPLIT_PROGRAM, "number, exponent)" => "number * 2.0, exponent)")
        @test explain_edit("test_exponent()", SPLIT_PROGRAM, edit) == ("split_number!(Ref{Int32}(Int32(0)), 40.0)", "exponent.x", "Int32(6)", "Int32(7)")
    end

    @testset "a text, a list of bytes, and an object with two names" begin
        explain(test, edit) = explain_edit(test, LETTER_PROGRAM, replace(LETTER_PROGRAM, edit))
        call, place, before, now = explain("test_letters()", "rem(index, 26)" => "rem(index, 25)")
        @test (call, place) == ("add_letters!(UInt8[], 200)", "bytes, at byte 25")
        @test startswith.((before, now), ("b\\\"bcdefghijklmnopqrstuvwxyzabc", "b\\\"bcdefghijklmnopqrstuvwxyabcd")) == (true, true)
        @test all(text -> endswith(text, "\\\"…"), (before, now))
        call, place, before, now = explain("test_letters()", "return String(copy(bytes))" => "bytes[150] = UInt8(48)\n pop!(bytes)\n return String(copy(bytes))")
        @test (call, place) == ("write_letters(200)", "result, at byte 150")
        @test startswith.((before, now), ("…\\\"", "…\\\"")) == (true, true)
        @test explain("test_pair()", "Pair(array, array)" => "Pair(array, copy(array))") == ("make_pair()", "result.second", "[1, 2]", "[1, 2] in another object")
    end

    @testset "an array that dropped its first elements" begin
        explain(edits...) = explain_edit("test_queue()", DROP_PROGRAM, replace(DROP_PROGRAM, edits...))
        # The array has the same elements in another way, so only the function after it gives something else.
        in_another_way = "popfirst!(queue)\n    end\nend\nfunction use" => "for place in 2:length(queue)\n queue[place - 1] = queue[place]\n end\n pop!(queue)\n    end\nend\nfunction use"
        @test explain(in_another_way, "sum = 0" => "sum = 1") == ("sum_items([15, 115, 16, 116, 17, 117, 18, 118, … 24 more])", "result", "2320", "2321")
        # The array of the old program dropped 7 elements, and that of the new one 3.
        long_program = replace(DROP_PROGRAM, "[5, 6, 7, 8, 9]" => "[-2, -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]", "drop_items!(queue, 3)" => "drop_items!(queue, 7)", "10320" => "7561")
        in_two_ways = replace(last(in_another_way), "for place" => "if index <= 3\n popfirst!(queue)\n else\n for place", "pop!(queue)\n    end" => "pop!(queue)\n end\n    end")
        @test explain_edit("test_queue()", long_program, replace(long_program, first(in_another_way) => in_two_ways, "sum = 0" => "sum = 1")) ==
              ("sum_items([113, 14, 114, 15, 115, 16, 116, 17, … 27 more])", "result", "2561", "2562")
        @test explain("popfirst!(queue)\n    end\nend" => "pop!(queue)\n    end\nend") == ("drop_items!([5, 6, 7, 8, 9], 3)", "queue[1]", "8", "5")
        @test explain("return copy(queue)" => "queue[1] = 0\n return copy(queue)") == ("use_queue!([8, 9], 30)", "queue[1]", "15", "0")
    end

    # A run for a report has no search, so each weak reference still names its value there.
    @testset "a value behind a weak reference" begin
        program = """
            mutable struct Knot
                number::Int
            end
            function set_number!(reference::WeakRef, number::Int)
                knot = reference.value
                if knot isa Knot
                    knot.number = number + 1
                end
            end
            function test_reference()
                knot = Knot(1)
                set_number!(WeakRef(knot), 4)
                return knot.number == 5
            end
            """
        @test explain_edit("test_reference()", program, replace(program, "number + 1" => "number + 2")) ==
              ("set_number!(WeakRef(Knot(1)), 4)", "reference.value.number", "5", "6")
    end

    @testset "the innermost call of a recursion" begin
        @test explain_edit("test_sum()", DEEP_PROGRAM, replace(DEEP_PROGRAM, "return 0" => "return 1")) == ("add_up(0)", "result", "0", "1")
        answer = explain_edits("test_sum()", DEEP_PROGRAM, replace(DEEP_PROGRAM, "return div(2 * add_up" =>
                                                                   "if count == 7\n return 1\n end\n return div(2 * add_up"))
        @test read_difference(answer) == ("add_up(7)", "result", "28", "1")
        @test !contains(answer, "more_callers") && count("\"call\": \"add_up(", answer) == 4 && contains(answer, "{\"call\": \"test_sum()\", \"expression\": \"add_up(10)\"}]")
    end

    @testset "a long list of calls has a limit" begin
        edit = replace(DEEP_PROGRAM, "return 0" => "return 1")
        answer = explain_edits("test_large_sum()", DEEP_PROGRAM, edit)
        @test contains(answer, "{\"call\": \"add_up(9)\", \"expression\": \"add_up(count - 1)\"}], \"more_callers\": 12}")
        many = "function test_many()\n for number in 1:20\n halve(number)\n end\n return false\nend"
        @test contains(explain_edits("test_many()", DEEP_PROGRAM * many), "\"last_calls\": [{\"call\": \"halve(11)\", \"result\": \"5\"}, ")
        @test endswith(explain_edits("test_many()", DEEP_PROGRAM * many), "{\"call\": \"halve(20)\", \"result\": \"10\"}], \"more_calls\": 10}")
    end

    @testset "a value of an open type, and a call that selects its method" begin
        # `NewServerTest` has all cases, with both servers. Here are the two whose callers this test knows.
        answers = [explain_edits(test, programs...) for (test, programs, _) in OPEN_VALUE_CASES[[1, end]]]
        # A call that waits for the method that it selects is no caller of its own.
        @test contains(first(answers), "\"callers\": [{\"call\": \"total([Box(2), Ring(1)])\", \"expression\": \"area(shape)\"}, " *
                                       "{\"call\": \"test_total()\", \"expression\": \"total(make_shapes())\"}]")
        @test contains(last(answers), "\"callers\": [{\"call\": \"area(Ring(1))\", \"expression\": \"triple(ring.size)\"}, " *
                                      "{\"call\": \"total([Box(2), Ring(1)])\", \"expression\": \"area(shape)\"}, " *
                                      "{\"call\": \"test_total()\", \"expression\": \"total(make_shapes())\"}]")
    end

    @testset "a call with keywords has two calls in the report, and the expressions of its method" begin
        answer = explain_edits("test_grow()", KEYWORD_PROGRAM, replace(KEYWORD_PROGRAM, "+ halve(by)" => "- halve(by)"))
        @test read_difference(answer) == ("grow(1, 5, 0)", "result", "8", "4")
        @test contains(answer, "\"callers\": [{\"call\": \"grow(1, 5)\", \"expression\": null}, {\"call\": \"test_grow()\", \"expression\": \"grow(1; by = 5)\"}]")
        answer = explain_edits("test_grow()", KEYWORD_PROGRAM, replace(KEYWORD_PROGRAM, "sizes[2]" => "sizes[3]"))
        @test contains(answer, "\"call\": \"grow(1, 5, 0)\", \"expression\": \"sizes[3]\"")
        shrink = "function shrink(size::Int, by::Int = 4)\n    return size - by\nend\nfunction test_shrink()\n    return shrink(9) == 5\nend\n"
        answer = explain_edits("test_shrink()", shrink, replace(shrink, "size - by" => "size + by"))
        @test read_difference(answer) == ("shrink(9, 4)", "result", "5", "13")
        @test contains(answer, "\"callers\": [{\"call\": \"shrink(9)\", \"expression\": null}, ")
    end

    @testset "a call that passes on that a block gave no value" begin
        program = """
            function call_around(action::Function, lines::Vector{String})
                push!(lines, "before")
                return action()
            end
            function test_around()
                lines = String[]
                call_around(() -> push!(lines, "inside"), lines)
                return lines[length(lines)] == "inside" && length(lines) == 2
            end
            """
        # Both runs come back from the call without a value, and the array differs.
        answer = explain_edits("test_around()", program, replace(program, "push!(lines, \"before\")" => "push!(lines, \"before\")\npush!(lines, \"again\")"))
        @test read_difference(answer)[2:4] == ("length(lines)", "2", "3; element 3 is \\\"inside\\\"")
        # Only one of them gives a value.
        answer = explain_edits("test_around()", program, replace(program, "return action()" => "return length(lines)"))
        @test read_difference(answer)[2:4] == ("result", "no value", "1")
    end

    @testset "an element that only one run wrote is `#undef` in the other one" begin
        for (type, value, text) in (("String", "\"one\"", "\\\"one\\\""), ("Any", "1", "1"), ("Vector{Int}", "[1]", "[1]"))
            program = """
                function fill_places()
                    places = Vector{$type}(undef, 2)
                    places[1] = $value
                    return places
                end
                function read_place(places::Vector{$type})
                    return places[1]
                end
                function test_places()
                    read_place(fill_places())
                    return true
                end
                """
            answer = explain_edits("test_places()", program, replace(program, "places[1] = " => "places[2] = "))
            @test read_difference(answer) == ("fill_places()", "result[1]", text, "#undef")
        end
    end

    @testset "a field that only one run wrote is `#undef` in the other one" begin
        program = """
            struct Point
                x::Int
                label::String
            end
            mutable struct Cell
                count::Int
                value::String
                point::Point
                function Cell()
                    cell = new()
                    cell.count = 1
                    return cell
                end
            end
            function fill_cell()
                cell = Cell()
                cell.value = "one"
                return cell
            end
            function has_value_alone(cell::Cell)
                return isdefined(cell, :value) && !isdefined(cell, :point)
            end
            function test_cell()
                return has_value_alone(fill_cell())
            end
            """
        answer = explain_edits("test_cell()", program, replace(program, "cell.value = \"one\"" => "cell.point = Point(2, \"b\")"))
        @test read_difference(answer) == ("fill_cell()", "result.value", "\\\"one\\\"", "#undef")
        answer = explain_edits("test_cell()", program, replace(program, "cell.value = \"one\"" => "cell.value = \"one\"\ncell.point = Point(2, \"b\")"))
        @test read_difference(answer) == ("fill_cell()", "result.point", "#undef", "Point(2, \\\"b\\\")")
    end

    @testset "an invoke is a call of the method that its types select" begin
        answer = explain_edits("test_next()", change_shapes("return area(shape)" => "return 2 * area(shape)")...)
        @test contains(answer, "\"callers\": [{\"call\": \"add_area(Ring(1), 1)\", \"expression\": \"invoke(add_area, Tuple{Shape, Any}, ring, item)\"}, " *
                               "{\"call\": \"test_next()\", \"expression\": \"add_area(shape, 1)\"}]")
    end

    @testset "an argument without a name, and a type as a value" begin
        with_both_servers() do ask
            ask("set"; input = """
                struct Holder
                    type::Type
                end
                function pick(::Int, y::Int)
                    return y
                end
                function name_type(type::Type, count::Int)
                    return string(type, count)
                end
                function count_items(::Type{T}, holder::Holder) where {T}
                    if holder.type === T
                        return 1
                    end
                    return 0
                end
                function get_tone(::Val{K}, count::Int) where {K}
                    return count
                end
                function make_tone(count::Int)
                    return Val(:dark)
                end
                function test_made_tone()
                    return string(make_tone(1)) == "Val{:dark}()"
                end
                function test_tone()
                    return get_tone(Val(:dark), 3) == 3
                end
                function test_pick()
                    return pick(1, 2) == 2
                end
                function test_name()
                    return name_type(String, 3) == "String3"
                end
                function test_count()
                    return count_items(Int, Holder(Int)) == 1
                end
                """)
            answer = ask("set"; input = "function pick(::Int, y::Int)\n    return y + 1\nend\nfunction name_type(type::Type, count::Int)\n    return string(count, type)\nend\n" *
                                        "function count_items(::Type{T}, holder::Holder) where {T}\n    if holder.type === T\n        return 2\n    end\n    return 0\nend\n" *
                                        "function get_tone(::Val{K}, count::Int) where {K}\n    return count + 1\nend\nfunction make_tone(count::Int)\n    return Val(:light)\nend\n")
            @test contains(answer, "\"errors\": []")
            @test contains(ask("explain", "test_pick()"), "\"first_difference\": {\"call\": \"pick(1, 2)\", \"place\": \"result\", \"before\": \"2\", \"now\": \"3\"")
            @test contains(ask("explain", "test_name()"), "\"first_difference\": {\"call\": \"name_type(String, 3)\", \"place\": \"result\"")
            @test contains(ask("explain", "test_count()"), "\"first_difference\": {\"call\": \"count_items(Int, Holder(Int))\", \"place\": \"result\", \"before\": \"1\", \"now\": \"2\"")
            @test contains(ask("explain", "test_tone()"), "\"first_difference\": {\"call\": \"get_tone(Val{:dark}(), 3)\", \"place\": \"result\", \"before\": \"3\", \"now\": \"4\"")
            @test contains(ask("explain", "test_made_tone()"), "\"first_difference\": {\"call\": \"make_tone(1)\", \"place\": \"result\", \"before\": \"Val{:dark}()\", \"now\": \"Val{:light}()\"")
        end
    end

    @testset "an exception of the language as an argument" begin
        program = """
            function get_code(exception::Any)
                return 1
            end
            function test_codes()
                zero = 0
                try
                    div(1, zero)
                catch exception
                    return get_code(exception) + get_code(BoundsLike(DomainError(3, "far"), 5)) == 2
                end
                return false
            end
            struct BoundsLike
                exception::DomainError
                place::Int
            end
            """
        @test explain_edit("test_codes()", program, replace(program, "return 1" => "return 7")) == ("get_code(DivideError())", "result", "1", "7")
        changed = replace(program, "return 1" => "if exception isa BoundsLike\n return exception.place\n end\n return 1", "== 2" => "== 6")
        @test explain_edit("test_codes()", changed, replace(changed, "return exception.place" => "return 0")) ==
              ("get_code(BoundsLike(DomainError(3, \\\"far\\\"), 5))", "result", "5", "0")
    end

    @testset "a run that gives no result" begin
        answer = explain_edits("test_count()", TABLE_PROGRAM, replace(TABLE_PROGRAM, "1:length(table.names)" => "0:length(table.names)"))
        reason = "the index 0 is outside, the number of elements is 0"
        @test read_difference(answer) == ("find_place(Table(String[], Int[], \\\"\\\"), \\\"a\\\")", nothing, "0", reason)
        @test contains(answer, "\"ended\": {\"exception\": \"BoundsError\", \"reason\": \"$reason\", \"call\": \"find_place(Table(String[], Int[], \\\"\\\"), \\\"a\\\")\", \"expression\": \"table.names[index]\"")
        # The call that stops can be another one than the call that differs.
        answer = explain_edits("test_count()", TABLE_PROGRAM, replace(TABLE_PROGRAM, "return 0" => "return 5"))
        @test read_difference(answer)[2:4] == ("result", "0", "5")
        @test contains(answer, "\"ended\": {\"exception\": \"BoundsError\", \"reason\": \"the index 5 is outside, the number of elements is 0\", \"call\": \"count_name!(")

        answer = explain_edits("test_half()", DEEP_PROGRAM, replace(DEEP_PROGRAM, "div(number, 2)" => "div(number, 1)"); time_limit = 0.1)
        @test startswith(answer, "{\"test\": \"test_half()\", \"outcome\": \"time_over\", \"passed_in\": 2")
        @test read_difference(answer) == ("halve(40)", nothing, "10", "the run did not end in its time")
        @test contains(answer, "\"call\": \"halve(40)\", \"expression\": \"number ÷ 1\"")
        answer = explain_edits("test_half()", DEEP_PROGRAM, replace(DEEP_PROGRAM, "div(number, 2)" => "number + 0"); time_limit = 0.1)
        @test contains(answer, "\"call\": \"halve(40)\", \"expression\": null")
        answer = explain_edits("test_sum()", DEEP_PROGRAM, replace(DEEP_PROGRAM, "if count == 0" => "if count == 11"))
        @test contains(answer, "\"outcome\": \"stack_full\"") && contains(answer, "\"exception\": \"StackOverflowError\", \"reason\": \"the stack is full\"")
        @test read_difference(answer) == ("add_up(0)", nothing, "0", "the stack is full")
        # The C function `abort` is an effect outside of the program, so the test declares it.
        letters = replace(LETTER_PROGRAM, "function test_absolute()\n" => "function test_absolute()\n    declares(outside_effect)\n")
        answer = explain_edits("test_absolute()", letters, replace(letters, "    return ccall((:abs" => "    ccall((:abort, LIBC), Cvoid, ())\n    return ccall((:abs"))
        @test contains(answer, "\"outcome\": \"crashed\"")
        @test read_difference(answer) == ("get_absolute(Int32(-5))", nothing, "Int32(5)", "Aborted")
    end

    @testset "a run that ends in a method with a keyword" begin
        # The body of such a method has a slot of its own, and the report has the text of the method. The code for a call without the keyword is
        # one that the compiler makes, so it has no text.
        program = """
            function read_at(values::Vector{Int}; place::Int = 5)
                next = place + 1
                return values[next]
            end
            function test_read()
                return read_at([1, 2]) == 1
            end
            """
        answer = explain_edits("test_read()", program)
        @test contains(answer, "\"ended\": {\"exception\": \"BoundsError\", \"reason\": \"the index 6 is outside, the number of elements is 2\", \"call\": \"read_at(")
        @test contains(answer, "\"expression\": \"values[next]\"")
        @test contains(answer, "{\"call\": \"test_read()\", \"expression\": \"read_at([1, 2])\"}")
    end

    @testset "only the edit that matters is in the report" begin
        # Other edits make more objects, give a name to a part, and add a field and a function. None of them changes a result.
        harmless = replace(TABLE_PROGRAM, "table = Table(String[], Int[], \"\")" => "other = [1, 2, 3]\n table = Table(String[], Int[], \"\", other)",
                           "last::String\n" => "last::String\n other::Vector{Int}\n", "return 0" => "return give(0)",
                           "place = length(table.names)" => "count = length(table.names)\n place = count") * "function give(x::Int)\n return x\n end\n"
        @test explain_edits("test_count()", TABLE_PROGRAM, harmless) == "{\"test\": \"test_count()\", \"outcome\": \"passed\"}"
        answer = explain_edit("test_count()", TABLE_PROGRAM, replace(harmless, "counts[place] + 1" => "counts[place] + 2"))
        @test answer[2:4] == ("table.counts[1]", "1", "2") && startswith(answer[1], "count_name!(")
        # The first edit makes a difference without an effect, and the second one does not.
        both = replace(TABLE_PROGRAM, "push!(table.counts, 0)" => "push!(table.counts, 9)\n table.counts[length(table.counts)] = 0",
                       "return index\n" => "return 1\n")
        @test explain_edit("test_place()", TABLE_PROGRAM, both)[[1, 2, 4]] == ("find_place(Table([\\\"a\\\", \\\"b\\\", \\\"c\\\"], [2, 1, 1], \\\"c\\\"), \\\"b\\\")", "result", "1")
    end

    # The server in Julia holds one program at a time in the memory of the compiler, and a report compares two. In the second case a field has another place, and
    # in the third one all structs `Part` have another supertype. So the report must read the code of the functions that did not change.
    @testset "the changes between the two programs do not depend on the number of the functions" for (edits, call) in (
            ["function add_1(x::Int)\n    return x + 2\nend"] => "add_1(",
            ["function add_1(x::Int)\n    return x + 2\nend", "struct Item\n    note::Int\n    size::Int\nend"] => "get_size(",
            ["abstract type Thing <: Near end"] => "is_near(")
        count_changes(count) = with_server() do server
            ask(arguments...; input = "") = (answer = ask_server(server, arguments...; input).text; contains(answer, "\"errors\": []") ? answer : error(answer))
            calls = join(" + add_$index(x)" for index in 1:count)
            ask("set", "main"; input = """
                abstract type Near end
                abstract type Thing end
                struct Item
                    size::Int
                    note::Int
                end
                function get_size(value::Any)
                    return value.size
                end
                function is_near(value::Any)
                    return value isa Near
                end
                function compute_sum(x::Int)
                    return x$calls
                end
                function test_sum()
                    return compute_sum(get_size(Item(1, 2))::Int) == $(1 + count + count * (count + 1) ÷ 2)
                end
                """ * join("""
                struct Part$index <: Thing
                    size::Int
                end
                function add_$index(x::Int)
                    if is_near(Part$index(x))
                        return x
                    end
                    return x + $index
                end
                """ for index in 1:count))
            foreach(edit -> ask("set", "main"; input = edit), edits)
            questions = server.branches["main"].checked.questions
            before = questions.change_count
            @test contains(ask_server(server, "explain", "main", "test_sum()").text, call)
            return questions.change_count - before
        end
        @test count_changes(20) == count_changes(5)
    end

    @testset "a test that never passed, and a test that changed" begin
        wrong = "function test_new()\n return advance(make_state()).position == 3\nend\n"
        answer = explain_edits("test_new()", EXAMPLE, wrong)
        @test contains(answer, "\"passed_in\": null, \"last_calls\": [{\"call\": \"make_state()\", \"result\": \"State(0, 2)\"}, " *
                               "{\"call\": \"advance(State(0, 2))\", \"result\": \"State(2, 2)\"}]")
        answer = explain_edits("test_new()", EXAMPLE, replace(wrong, "3" => "2"), wrong)
        @test read_difference(answer) == ("test_new()", "result", "true", "false")
        @test contains(answer, "\"last_calls\": [{\"call\": \"make_state()\"")
    end

    @testset "a broken condition, with the names of now" begin
        program = """
            function get_share(part::Int, whole::Int)
                requires(0 <= part && part <= whole)
                provides(share -> 0 <= share && share <= 100)
                return div(part * 100, whole)
            end
            function test_report()
                return get_share(500, 100) == 5
            end
            """
        answer = explain_edits("test_report()", program)
        @test contains(answer, "\"reason\": \"the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`\", " *
                               "\"calls\": [{\"method\": \"get_share(Int, Int)\", \"expression\": \"requires(0 <= part && part <= whole)\"}, " *
                               "{\"method\": \"test_report()\", \"expression\": \"get_share(500, 100)\"}], \"passed_in\": null, " *
                               "\"ended\": {\"exception\": \"ConditionError\", \"reason\": \"the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`\", " *
                               "\"call\": \"get_share(500, 100)\", \"expression\": \"requires(0 <= part && part <= whole)\", " *
                               "\"callers\": [{\"call\": \"test_report()\", \"expression\": \"get_share(500, 100)\"}]}")
        wrong = replace(program, "return div(part * 100, whole)" => "if part > 40\n    return 500\nend\nreturn div(part * 100, whole)",
                        "get_share(500, 100) == 5" => "get_share(50, 100) == 50")
        answer = explain_edits("test_report()", wrong)
        @test contains(answer, "\"ended\": {\"exception\": \"ConditionError\", \"reason\": \"`get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500\", " *
                               "\"call\": \"get_share(50, 100)\", \"expression\": \"provides(share -> 0 <= share && share <= 100)\", " *
                               "\"callers\": [{\"call\": \"test_report()\", \"expression\": \"get_share(50, 100)\"}]}")
        # A fault in a condition names this condition.
        second = """
            function get_second(values::Vector{Int}, place::Int)
                requires(place >= 1)
                requires(values[place] > 0)
                return values[place]
            end
            function test_second()
                return get_second([50], 2) == 50
            end
            """
        answer = explain_edits("test_second()", second)
        @test contains(answer, "\"ended\": {\"exception\": \"BoundsError\", \"reason\": \"the index 2 is outside, the number of elements is 1, in the `requires` `values[place] > 0` " *
                               "of `get_second(Vector{Int}, Int)`\", \"call\": \"get_second([50], 2)\", \"expression\": \"values[place]\"")
        # A new name compiles nothing, and the next reason has it.
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            number = match(r"\"program\": (\d+)", ask("set", "main"; input = program))[1]
            ask("test", "main")
            ask("rename", "main", "--from", number, "get_share", "compute_share")
            answer = ask("test", "main")
            @test contains(answer, "\"reason\": \"the caller broke `0 <= part && part <= whole` of `compute_share(Int, Int)`\"")
            @test contains(answer, "\"compiled\": []")
        end
    end

    @testset "a broken condition of a struct" begin
        program = """
            mutable struct List
                items::Vector{Int}
                count::Int
            end
            maintains(List, list -> list.count <= length(list.items))
            function add!(list::List)
                push!(list.items, 7)
                list.count = list.count + 1
                return list.count
            end
            function test_add()
                return add!(List([5], 1)) == 2
            end
            """
        reason(method, value) = "`$method` broke `list.count <= length(list.items)` of `List`, with list = List($value)"
        # The traced run of the good program checks the same values as the traced run of the other one, and none of them is broken.
        answer = explain_edits("test_add()", program, replace(program, "+ 1" => "+ 2"))
        @test contains(answer, "\"exception\": \"ConditionError\", \"reason\": \"$(reason("add!(List)", "[5, 7], 3"))\"")
        # The check runs at the end of the method, so the call has the values from there, and no expression.
        @test contains(answer, "\"ended\": {\"exception\": \"ConditionError\", \"reason\": \"$(reason("add!(List)", "[5, 7], 3"))\", " *
                               "\"call\": \"add!(List([5, 7], 3))\", \"expression\": null")
        # The call of the struct has an expression.
        answer = explain_edits("test_add()", program, replace(program, "[5], 1" => "[5], 2"))
        @test contains(answer, "\"reason\": \"$(reason("test_add()", "[5], 2"))\", \"call\": \"test_add()\", \"expression\": \"List([5], 2)\"")
    end

    @testset "a merge of two branches that pass" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            ask("set", "main"; input = EXAMPLE)
            ask("test", "main")
            ask("branch", "a", "main")
            ask("branch", "b", "main")
            ask("set", "a"; input = replace(EXAMPLE, "State(0, 2)" => "State(98, 2)"))
            ask("set", "b"; input = "function test_start()\n return advance(make_state()).position == 2\nend")
            @test !contains(ask("test", "a") * ask("test", "b"), "failed")
            ask("merge", "a", "main")
            ask("merge", "b", "main")
            answer = ask("explain", "main", "test_start()")
            @test read_difference(answer) == ("make_state()", "result.position", "0", "98")
        end
    end

    @testset "a program with tasks" begin
        change(program, edits) = replace(program, (edits isa Pair ? (edits,) : edits)...)
        answers = [explain_edits(test, program, change(program, edits)) for (test, program, edits, _) in TASK_CASES]
        @test [read_difference(answer) for answer in answers] == [expected for (_, _, _, expected) in TASK_CASES]
        # The calls of a task start with the function of the task.
        @test contains(first(answers), "\"callers\": [{\"call\": \"closure 1 of run_steps()()\", \"expression\": \"add_step!(log, 10 * start)\"}]}}")
        # When each task waits, the report says where the test itself waits.
        answer = explain_edits("test_send()", NOTICE_PROGRAM, replace(NOTICE_PROGRAM, "value > 2" => "value > 7"))
        @test contains(answer, "\"ended\": {\"reason\": \"each task waits for another one\", \"call\": \"run_send(5)\", \"expression\": \"wait(condition)\", " *
                               "\"callers\": [{\"call\": \"test_send()\", \"expression\": \"run_send(5)\"}]}")
        # The function of a task has no caller, so the report has the calls of the test in the new program. The run goes to its end, also through a task that did
        # not run in the old program.
        answer = explain_edits("test_more()", NEW_TASK_PROGRAM, NEW_TASK_EDIT)
        @test !contains(answer, "\"ended\"")
        @test contains(answer, "{\"call\": \"add_more!([4])\", \"result\": \"nothing\"}]")
        # An exception ends the run in the task.
        answer = explain_edits("test_send()", NOTICE_PROGRAM, replace(NOTICE_PROGRAM, "    if value > 2" => "    value > 4 && error(\"too large\")\n    if value > 2"))
        @test read_difference(answer) == ("send(Base.Condition(), 5)", nothing, "nothing", "too large")
    end

    @testset "a C function that gives something else each time" begin
        program = """
            const LIBC = "libc.so.6"
            const LIBC_clock_is_pure = false
            const LIMIT = 0
            function test_time()
                declares(outside_effect)
                return ccall((:clock, LIBC), Int, ()) > LIMIT
            end
            """
        answer = explain_edits("test_time()", program, replace(program, "LIMIT = 0" => "LIMIT = 4611686018427387904"))
        @test read_difference(answer) == ("test_time()", "result", "true", "false")
        # `rand` gives the next number of the process to the second run.
        program = """
            const LIBC = "libc.so.6"
            const LIBC_rand_is_pure = false
            function is_first(number::Int32)
                return number == Int32(1804289383)
            end
            function test_random()
                declares(outside_effect)
                return is_first(ccall((:rand, LIBC), Int32, ()))
            end
            """
        answer = explain_edits("test_random()", program, replace(program, "1804289383" => "1"))
        @test contains(answer, "\"first_difference\": null, \"note\": \"the two runs differ, and no changed function did it; " *
                               "these functions of C can give something else each time: ccall((:rand, LIBC))\"")
    end
end
