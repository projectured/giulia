# Computed constants in the servers: which tests an edit runs again, how each command names a constant, the facts of a computation, and a program that runs, an
# instance and an executable. The server in the language and the server in Julia give the same answers.

load_helpers("NewServerUse", "ServerUse")

const CONSTANT_PROGRAM = """
    struct Color
        red::Int
        green::Int
    end

    const SIZE = make_size()

    const WHITE = Color(SIZE * 50, 255)

    const NAMES = make_names()

    const MANY = NAMES

    function make_size()
        return 5
    end

    function make_names()
        return ["a", "b"]
    end

    function add_name!(names::Vector{String})
        push!(names, "c")
        return length(names)
    end

    function test_color()
        return WHITE.red == 250
    end

    function test_names()
        return length(NAMES) == 2 && MANY[1] == "a"
    end

    function test_other()
        return 1 + 1 == 2
    end
    """

@testset "both servers know a computed constant" begin
    with_both_servers() do ask
        find_problems(answer) = [found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"(\w+)\"", answer)]
        find_messages_of(answer) = [found[1] => found[2] for found in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        count_runs(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        answer = ask("set"; input = CONSTANT_PROGRAM)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 3") && count_runs(answer) == 3
        @test ask("show", "WHITE", "MANY") |> contains("const WHITE = Color(SIZE * 50, 255)")
        # A computed constant has a result type and callers, as a method. A constant with a written value has none, because its text says the type.
        @test contains(answer, """{"slot": "WHITE", "change": "added", "result": {"old": null, "new": "Color"}, "callers": ["test_color()"]}""")
        @test ask("show", "SIZE") |> contains("\"result\": \"Int\", \"callers\": [\"WHITE\"]")
        @test ask("list", "--in", "main.gl") |> contains("""{"slot": "NAMES", "kind": "constant", "result": "Vector{String}"}""")
        @test ask("uses", "SIZE") |> contains("""{"slot": "WHITE", "lines": ["const WHITE = Color(SIZE * 50, 255)"]}""")
        # Only `test_color` needs the size, through the value of another constant.
        answer = ask("set"; input = "function make_size()\n    return 6\nend")
        @test count_runs(answer) == 1 && find_problems(answer) == ["test_color()" => "failed"]
        @test ask("explain", "test_color()") |> contains("make_size()")
        # The type stays, so only the method of the constant compiles again.
        answer = ask("set"; input = "const SIZE = 5")
        @test find_problems(answer) == [] && count_runs(answer) == 1
        answer = ask("set"; input = "const SIZE = 2 + 3")
        @test find_problems(answer) == [] && count_runs(answer) == 1
        @test contains(answer, """{"slot": "SIZE", "change": "changed", "result": {"old": null, "new": "Int"}, "callers": ["WHITE"]}""")
        answer = ask("set"; input = "const SIZE = 2.0 + 3")
        @test contains(answer, """{"slot": "SIZE", "change": "changed", "result": {"old": "Int", "new": "Float64"}, "callers": ["WHITE"]}""")
        answer = ask("set"; input = "const SIZE = \"5\"")
        @test find_messages_of(answer) == ["WHITE" => "`*` needs two numbers, it gets String and Int"]
        @test ask("show", "WHITE") |> contains("`*` needs two numbers, it gets String and Int")
        ask("set"; input = CONSTANT_PROGRAM)
        # The errors of a circle, also when no function uses the constants, and they go when the circle goes.
        answer = ask("set"; input = "const FIRST::Int = SECOND + 1\n\nconst SECOND::Int = FIRST + 1")
        @test find_messages_of(answer) == ["FIRST" => "the value of the constant FIRST needs the constant itself through SECOND", "SECOND" => "the value of the constant SECOND needs the constant itself through FIRST"]
        @test ask("set"; input = "const SECOND::Int = 1 + 1") |> contains("\"errors\": []")
        # The error of a constant that no function and no other constant reads.
        @test find_messages_of(ask("set"; input = "const ALONE = \"5\" * 2")) == ["ALONE" => "`*` needs two numbers, it gets String and Int"]
        @test ask("set"; input = "function make_other()\n    return 7\nend") |> contains("`*` needs two numbers, it gets String and Int")
        @test ask("delete", "ALONE") |> contains("\"errors\": []")
        ask("delete", "make_other()")
        answer = ask("set"; input = "function make_size()\n    println(\"loud\")\n    return 5\nend")
        @test find_messages_of(answer) == ["SIZE" => "make_size() can have an effect outside of the program, and nothing says when a constant computes its value"]
        ask("set"; input = CONSTANT_PROGRAM)
        # A report names the constant for the computation of its value.
        ask("set"; input = "struct Checked\n    size::Int\nend\n\nmaintains(Checked, checked -> checked.size > 0)\n\nconst BROKEN = Checked(0)")
        @test find_problems(ask("set"; input = "function test_broken()\n    size = 1\n    return BROKEN.size == size\nend")) == ["test_broken()" => "stopped"]
        answer = ask("explain", "test_broken()")
        @test contains(answer, """"calls": [{"method": "BROKEN", "expression": "Checked(0)"}, {"method": "test_broken()", "expression": "BROKEN"}]""")
        @test contains(answer, """"call": "BROKEN", "expression": "Checked(0)", "callers": [{"call": "test_broken()", "expression": "BROKEN"}]""") && !contains(answer, "value BROKEN")
        foreach(name -> ask("delete", name), ("test_broken()", "BROKEN", "maintains(Checked)", "Checked"))
        # A write in a method that gets the value is a fault of the run.
        answer = ask("set"; input = replace(CONSTANT_PROGRAM, "return length(NAMES) == 2" => "return add_name!(NAMES) == 2"))
        @test find_problems(answer) == ["test_names()" => "stopped"]
        @test ask("explain", "test_names()") |> contains("\"reason\": \"the run changed the value of the constant `NAMES`\"")
        ask("set"; input = CONSTANT_PROGRAM)
        ask("rename", "NAMES", "TITLES")
        text = ask("show")
        @test all(part -> contains(text, part), ("const TITLES = make_names()", "const MANY = TITLES", "length(TITLES) == 2"))
        @test contains(ask("test"), "\"passed\": 3")
        @test unique(first.(find_messages_of(ask("delete", "TITLES")))) == ["MANY", "test_names()"]
    end
end

@testset "the facts of a computed constant" begin
    with_new_server(mktempdir()) do send
        @test first(send("set", "main"; input = """
            const SURE = make_sure(1)

            const OPEN = make_open(Any[() -> 1])

            const NEXT = OPEN + 1

            function make_sure(x::Int)
                return [x, x]
            end

            function make_open(calls::Vector{Any})::Int
                return calls[1]()::Int
            end
            """)) == 0
        read_fact(name, fact) = match(Regex("\"$fact\": {\"value\": \"(\\w+)\""), last(send("explain", "main", name, "--facts")))[1]
        @test [read_fact(name, "same_result") for name in ("SURE", "OPEN")] == ["yes", "yes"]
        @test contains(last(send("explain", "main", "NEXT", "--facts")), """[{"method": "NEXT", "line": 1, "step": "reads the constant OPEN"}, {"method": "OPEN", "line": 1, "step": "calls make_open(Vector{Any})"}""")
    end
end

const CONSTANT_STEP_PROGRAM = """
    struct State
        position::Int
        size::Int
    end

    struct Small
        value::Int
    end

    mutable struct Box
        name::String
        inner::Any
    end

    const STEP = make_step()

    const DOUBLE = STEP * 2

    const NAMES = ["a", "b"]

    const BOX = Box("box", Any[Small(4), NAMES])

    const SIZES = make_sizes(Any["a", 2, 'c'])

    const TYPES = Any[Box, Small]

    function make_step()
        return 1
    end

    function get_size(value)
        return 1
    end

    function get_size(value::String)
        return 2
    end

    function make_sizes(values::Vector{Any})
        sizes = Int[]
        for value in values
            push!(sizes, get_size(value))
        end
        return sizes
    end

    function make_state()
        return State(0, length(SIZES))
    end

    function advance(state::State)
        return State(state.position + DOUBLE, STEP)
    end

    function read_all()
        return string(STEP, " ", DOUBLE, " ", SIZES, " ", BOX.name, " ", length(BOX.inner), " ", TYPES)
    end

    function count_names(names::Vector{String})::Int
        for name in names
            name == "write" && push!(NAMES, name)
        end
        return 10 * length(names) + length(NAMES) + DOUBLE
    end
    """

@testset "a program that runs, an instance and an executable have computed constants" begin
    mktempdir() do folder
        with_new_server(folder) do send
            set(text) = @test contains(last(send("set", "main"; input = text)), "\"errors\": []")
            set(replace(CONSTANT_STEP_PROGRAM, "push!(NAMES, name)" => "add_name!(NAMES, name)") * "\nfunction add_name!(names::Vector{String}, name::String)\n    push!(names, name)\nend\n")
            process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`))
            try
                readline(process)
                read_position() = parse(Int, match(r"\"position\": (\d+)", (while !is_state((line = readline(process);)) end; line))[1])
                @test [read_position() for _ in 1:3] == [0, 2, 4]
                # An edit reaches the values that need the changed function.
                set("function make_step()\n    return 50\nend")
                last_position, position = 4, read_position()
                while position - last_position == 2
                    last_position, position = position, read_position()
                end
                @test position - last_position == 100
            finally
                kill(process)
                wait(process)
            end
            set("function make_step()\n    return 1\nend")

            send("start", "main", "a")
            evaluate(code, name = "a") = replace(match(r"\"(?:value|message|reason)\": \"((?:[^\"\\]|\\.)*)\"[,}]", last(send("evaluate", name, "-"; input = code)))[1], "\\\"" => "\"", "\\" => "")
            update() = last(send("update", "a"))
            compare() = evaluate("string(names === NAMES, sizes === SIZES, box === BOX, types === TYPES)")
            @test evaluate("read_all()") == "\"1 2 [2, 1, 1] box 2 Any[Box, Small]\""
            foreach(evaluate, ("names = NAMES", "sizes = SIZES", "box = BOX", "types = TYPES"))
            @test compare() == "\"truetruetruetrue\"" && evaluate("box.inner[2] === names") == "true"
            @test evaluate("add_name!(names, \"c\")") == "the run changed the value of the constant `NAMES`"
            @test compare() == "\"truetruetruetrue\""
            # Each update drops only the values that need the change, and the object of a variable stays.
            set("function make_step()\n    return 3\nend")
            update()
            @test evaluate("read_all()") == "\"3 6 [2, 1, 1] box 2 Any[Box, Small]\"" && compare() == "\"truetruetruetrue\""
            # A new method of a call that selects in the run.
            set("function get_size(value::Char)\n    return 3\nend")
            update()
            @test evaluate("read_all()") == "\"3 6 [2, 1, 3] box 2 Any[Box, Small]\"" && compare() == "\"truefalsetruetrue\"" && evaluate("sizes") == "[2, 1, 1]"
            # A type gets another description, which the types in an old constant follow.
            set("abstract type Item end\n\nmutable struct Box <: Item\n    name::String\n    inner::Any\nend")
            update()
            @test evaluate("string(types[1] === Box, types[1] <: Item, box isa Item)") == "\"truetruetrue\"" && compare() == "\"truefalsefalsefalse\""
            # A value inside of an old constant has a type that can not stay.
            set("struct Small\n    value::Int\n    more::Int\nend\n\nconst BOX = Box(\"new\", Any[Small(4, 5), NAMES])")
            @test contains(update(), "\"old_values\": [{\"struct\": \"Small\", \"count\": 1, \"places\": [\"box.inner[1]\"]}]")
            @test evaluate("box.name") == "\"box\""
            send("forget", "a", "box")
            @test contains(update(), "\"changed\"") && evaluate("read_all()") == "\"3 6 [2, 1, 3] new 2 Any[Box, Small]\""

            # Without a backup, the next request runs in the process whose run a fault ended.
            send("start", "main", "b", "--no-backup")
            @test evaluate("add_name!(NAMES, \"c\")", "b") == "the run changed the value of the constant `NAMES`"
            @test evaluate("read_all()", "b") == "\"3 6 [2, 1, 3] new 2 Any[Box, Small]\""

            path = joinpath(folder, "count-names")
            @test first(send("build", "main", "count_names(Vector{String})", path)) == 0
            @test [run(ignorestatus(`$path $names`)).exitcode for names in (["a", "b"], ["a"])] == [28, 18]
            # The system gives this process fewer addresses.
            @test run(ignorestatus(`sh -c "ulimit -c 0; ulimit -v 1000000; exec $path a b"`)).exitcode == 28
            errors = IOBuffer()
            @test run(pipeline(ignorestatus(`$path write`); stderr = errors)).exitcode != 0
            @test contains(String(take!(errors)), "the run changed the value of the constant `NAMES`")
        end
    end
end

const PAIR_COUNT = 120

"Pairs of a small constant and one with many objects, whose copy takes more time than their computation."
const PAIRS_PROGRAM = """
mutable struct Part
    value::Int
    next::Any
end

function make_parts(count::Int)
    parts = Part[]
    for index in 1:count
        push!(parts, Part(index, nothing))
    end
    return parts
end

function change!(list::Vector{Int})
    list[1] = 0
    return list[1]
end

function pass_time(count::Int)
    state = 1
    for index in 1:count
        state = (state * 48271) % 2147483647
    end
    return state
end

$(join("const SMALL_$index = [$index, 2, 3]\nconst PARTS_$index = make_parts(100_000)\n\n" for index in 1:PAIR_COUNT))"""

@testset "a run that ends in the middle of a copy leaves no constant that the next run can change" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @test contains(last(send("set", "main"; input = PAIRS_PROGRAM)), "\"errors\": []")
            send("start", "main", "a", "--no-backup")
            evaluate(code, options...) = last(send("evaluate", "a", "-", options...; input = code))
            # The loop takes 0.7 s of the second, so the limit ends the request at one of the pairs.
            count = 100_000_000
            milliseconds = parse(Int, match(r"\"milliseconds\": (\d+)", evaluate("pass_time($count)"))[1])
            count = round(Int, count * 700 / max(milliseconds, 1))
            pairs = join(("SMALL_$index[1] + length(PARTS_$index)" for index in 1:PAIR_COUNT), " + ")
            evaluate("pass_time($count) + $pairs", "--time", "1")
            # An instance without a backup can end when the limit stops a search for free memory. Then each request gives an error.
            for index in 1:PAIR_COUNT
                @test !contains(evaluate("change!(SMALL_$index)"), "\"outcome\": \"passed\"") && !contains(evaluate("SMALL_$index[1]"), "\"value\": \"0\"")
            end
        end
    end
end

@testset "a constant shows, stays and moves as a method does" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            # A field has its number in the text only while the compiler does not know the value before it.
            ask("set", "main"; input = "struct Box\n    size::Int\n    name::String\nend\n\nconst BOX::Box = Box(3, \"a\")\n\nconst COPY = Box(SIZE, BOX.name)")
            @test ask("show", "main", "COPY") |> contains("const COPY = Box(SIZE, BOX.name)")
            ask("set", "main"; input = "const SIZE = make_size(4)")
            ask("set", "main"; input = "function make_size(count::Int)\n    return count\nend")
            @test ask("show", "main", "COPY") |> contains("const COPY = Box(SIZE, BOX.name)")

            # A merge of a constant names the methods that its value needs, also one of an operator.
            ask("branch", "other", "main")
            ask("set", "other"; input = "function make_size(name::String)\n    return ncodeunits(name)\nend\n\nfunction Base.:(+)(first::Box, second::Box)\n    return Box(first.size + second.size, first.name)\nend\n\nconst SUM = (BOX + BOX).size + make_size(\"abc\")")
            ask("branch", "target", "main")
            answer = ask("merge", "other", "target", "--only", "SUM")
            @test contains(answer, "make_size(String)") && contains(answer, "+(Box, Box)")
            @test contains(ask("merge", "other", "target", "--only", "SUM", "--with-used"), "\"errors\": []")

            # The code of a constant stays after a collect, so an edit of a test compiles only the test.
            ask("set", "target"; input = "function test_sum()\n    return SUM == 9 && SIZE == 4\nend")
            ask("collect")
            answer = ask("set", "target"; input = "function test_sum()\n    return SIZE == 4 && SUM == 9\nend")
            @test contains(answer, "\"passed\": 1") && contains(answer, "\"compiled_count\": 1,")

            # A condition of a struct can break in the value of a constant.
            ask("set", "target"; input = "struct Even\n    value::Int\nend\n\nmaintains(Even, even -> even.value % 2 == 0)\n\nconst EVEN = Even(make_size(4))")
            @test contains(ask("explain", "target", "Even", "--facts"), """{"condition": "maintains(Even)", "can_break": [{"method": "EVEN", "line": 1, "step": "makes a value of the type Even"}]}""")
        end
    end
end

# The method with a type parameter has an exact code for the type of the closure. The answer about this code stays in the store when the constant leaves the program.
@testset "a constant whose value comes from a closure leaves the program and comes back" begin
    call = "function call_it(compute::F)::Int where {F}\n    return compute()\nend\n"
    test = "function test_table()\n    return TABLE >= 1\nend\n"
    is_lost(answer) = contains(answer, r"\"errors\": \[{\"slot\": \"test_table\(\)\", \"line\": 2, \"message\": \"TABLE[₀-₉]+ was deleted\"}\], \"blocked_count\": 0, ")
    has_passed(answer) = contains(answer, "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, \"problems\": [], ")
    with_both_servers() do ask
        ask("set"; input = call)
        for value in ("call_it(() -> 1)", "call_it(() -> 2)", "3", "call_it() do\n    add = value -> value + 1\n    return add(3)\nend", "call_it(() -> 1)")
            @test has_passed(ask("set"; input = test * "const TABLE::Int = $value"))
            @test is_lost(ask("delete", "TABLE"))
        end
        # The constant gets an error before it leaves.
        @test has_passed(ask("set"; input = test * "const TABLE::Int = call_it(() -> 1)"))
        @test contains(ask("set"; input = "const TABLE::Int = missing_size"), "\"error_in\": \"TABLE\"")
        @test is_lost(ask("delete", "TABLE"))
        @test has_passed(ask("set"; input = test * "const TABLE::Int = call_it(() -> 1)"))
    end
    mktempdir() do folder
        with_new_server(folder) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            # The error is in the closure.
            @test contains(ask("set", "main"; input = call * test * "const TABLE::Int = call_it(() -> missing_size)"), "\"error_in\": \"TABLE\"")
            @test is_lost(ask("delete", "main", "TABLE"))
            @test has_passed(ask("set", "main"; input = test * "const TABLE::Int = call_it(() -> 1)"))
        end
    end
end
