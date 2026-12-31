# Scoped values in the servers: which tests an edit runs again, how each command names a scoped value, the facts of a method that reads one, and a
# program that runs, an instance and an executable. The server in the language and the server in Julia give the same answers.

load_helpers("NewServerUse", "ServerUse")

const SCOPED_PROGRAM = """
    const DEPTH = ScopedValue(1)

    const NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)

    function read_depth()
        return DEPTH[]
    end

    function add_name!(name::String)
        names = NAMES[]
        if names isa Vector{String}
            push!(names, name)
        end
    end

    function test_first()
        return read_depth() == 1
    end

    function test_with()
        return with(() -> read_depth() + 1, DEPTH => 6) == 7
    end

    function test_names()
        names = String[]
        with(NAMES => names) do
            add_name!("a")
        end
        add_name!("b")
        return length(names) == 1
    end

    function test_other()
        return 1 + 1 == 2
    end
    """

# The run of a test marks the function of a first value only when the test reads the first value.
@testset "both servers know a scoped value" begin
    with_both_servers() do ask
        find_problems(answer) = [match[1] for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"failed\"", answer)]
        find_messages_of(answer) = [match[1] => match[2] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        count_runs(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        answer = ask("set"; input = SCOPED_PROGRAM)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 4") && count_runs(answer) == 4
        # The program comes back as it was written, but for the order of the members of a union, which the store decides.
        @test ask("show", "DEPTH", "test_with") |> contains("return with(() -> read_depth() + 1, DEPTH => 6) == 7")
        @test ask("uses", "DEPTH") |> contains("""{"slot": "read_depth()", "lines": ["return DEPTH[]"]}, {"slot": "test_with()", "lines": ["return with(() -> read_depth() + 1, DEPTH => 6) == 7"]}""")
        @test ask("uses", "NAMES") |> contains("""{"slot": "add_name!(String)", "lines": ["names = NAMES[]"]}, {"slot": "test_names()", "lines": ["with(NAMES => names) do"]}""")
        # Only `test_first` reads the first value of DEPTH, and no code holds a copy of it.
        answer = ask("set"; input = "const DEPTH = ScopedValue(2)")
        @test count_runs(answer) == 1 && contains(answer, "\"compiled_count\": 1") && find_problems(answer) == ["test_first()"]
        @test ask("explain", "test_first()") |> contains(""""first_difference": {"call": "first DEPTH()", "place": "result", "before": "1", "now": "2", "callers": [{"call": "read_depth()", "expression": "DEPTH[]"}, {"call": "test_first()", "expression": "read_depth()"}]}""")
        answer = ask("set"; input = "const NAMES = ScopedValue{Union{Vector{String}, Nothing, Int}}(nothing)")
        @test count_runs(answer) == 0 && find_problems(answer) == ["test_first()"]
        answer = ask("set"; input = "const DEPTH = ScopedValue(1.5)")
        @test contains(answer, "\"errors\": []") && find_problems(answer) == ["test_first()"]
        answer = ask("set"; input = "const DEPTH = ScopedValue(\"a\")")
        @test find_messages_of(answer) == ["test_with()" => "`+` needs two numbers, it gets String and Int", "test_with()" => "the scoped value DEPTH needs String, the value gives Int"]
        answer = ask("set"; input = "const DEPTH = 1")
        @test find_messages_of(answer) == ["read_depth()" => "DEPTH is no type", "test_with()" => "DEPTH is no scoped value"]
        # A call in a `with` is another call when the value of the `with` changed. The report compares what the calls with the same values give.
        ask("set"; input = "const DEPTH = ScopedValue(1)")
        ask("set"; input = replace(SCOPED_PROGRAM, "DEPTH => 6" => "DEPTH => 5"))
        @test ask("explain", "test_with()") |> contains(""""first_difference": {"call": "test_with()", "place": "result", "before": "true", "now": "false", "callers": []}, "last_calls": [{"call": "closure 1 of test_with()()", "result": "6"}]""")
        ask("set"; input = replace(SCOPED_PROGRAM, "push!(names, name)" => "push!(names, name)\n            push!(names, name)"))
        @test ask("explain", "test_names()") |> contains(""""first_difference": {"call": "add_name!(\\\"a\\\")", "place": "length(a Vector{String} in the memory)", "before": "1", "now": "2""")
        ask("set"; input = replace(SCOPED_PROGRAM, "push!(names, name)" => "error(\"no\")"))
        @test ask("explain", "test_names()") |> contains(""""calls": [{"method": "add_name!(String)", "expression": "error(\\"no\\")"}, {"method": "closure 1 of test_names()()", "expression": "add_name!(\\"a\\")"}, """ *
                                                         """{"method": "test_names()", "expression": "with(NAMES => names) do …"}]""")
        # The results from before are still in the store.
        ask("set"; input = SCOPED_PROGRAM)
        answer = ask("set"; input = "const DEPTH = ScopedValue{Int}(1)")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 4") && count_runs(answer) == 0
        ask("rename", "DEPTH", "LEVEL")
        text = ask("show")
        @test all(part -> contains(text, part), ("const LEVEL = ScopedValue{Int}(1)", "return LEVEL[]", "LEVEL => 6"))
        @test contains(ask("test"), "\"passed\": 4")
        @test find_messages_of(ask("delete", "LEVEL")) == ["read_depth()" => "LEVEL₁ was deleted", "test_with()" => "LEVEL₁ was deleted"]
    end
end

@testset "the facts of a method that reads a scoped value" begin
    with_new_server(mktempdir()) do send
        @test first(send("set", "main"; input = SCOPED_PROGRAM)) == 0
        read_fact(method, fact) = match(Regex("\"$fact\": {\"value\": \"(\\w+)\"(?:, \"changes\": \\[[^]]*\\])?(?:, \"cause\": \\[(.*?)\\]})?"), last(send("explain", "main", method, "--facts")))
        find_steps(cause) = [found[1] for found in eachmatch(r"\"step\": \"([^\"]*)\"", cause)]
        for (method, steps) in ("read_depth()" => ["`DEPTH[]` can give another result each time"], "add_name!(String)" => ["`NAMES[]` can give another result each time"],
                                "test_with()" => ["calls closure 1 of test_with()()", "calls read_depth()", "`DEPTH[]` can give another result each time"])
            value, cause = read_fact(method, "same_result")
            @test (method, value, find_steps(cause)) == (method, "no", steps)
            @test read_fact(method, "no_outside_effect")[1] == "yes"
        end
        # The scoped values are one more argument of the method, so the method changes an object of its caller.
        value, cause = read_fact("add_name!(String)", "reads_only")
        @test (value, find_steps(cause)) == ("no", ["`push!` changes a value"])
        @test occursin("\"changes\": [\"an object of a scoped value\"]", last(send("explain", "main", "add_name!(String)", "--facts")))
        @test read_fact("read_depth()", "reads_only")[1] == read_fact("test_with()", "reads_only")[1] == read_fact("test_other()", "same_result")[1] == "yes"
    end
end

# A call of `count_box!` can leave the object of a scoped value in the counter, and the compiler knows this from the list of the scoped values.
@testset "a new scoped value with an object can break the declaration of another method" begin
    with_new_server(mktempdir()) do send
        "The errors of an answer, without its warnings."
        find_messages(answer) = [match[1] => match[2] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", match(r"\"errors\": \[.*?\], \"blocked_count\""s, last(answer)).match)]
        set(text) = find_messages(send("set", "main"; input = text))
        @test set("""
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            mutable struct Counter
                total::Int
                items::Vector{Int}
            end
            function describe(shape::Box)
                return shape.size
            end
            function count_shape!(shape::Shape, counter::Counter)
                declares(writes, counter)
                counter.total = counter.total + describe(shape)
            end
            function count_box!(box::Box, counter::Counter)
                count_shape!(box, counter)
            end
            function count_twice(box::Box)
                declares(reads_only)
                counter = Counter(0, Int[])
                count_box!(box, counter)
                count_box!(box, counter)
                return counter.total
            end
            """) == []
        @test set("const CURRENT = ScopedValue(1)") == []
        refused = "count_twice(Box)" => "count_box!(Box, Counter) can change an object of a scoped value, and the method declares `reads_only`"
        @test set("const CURRENT = ScopedValue{Union{Counter, Nothing}}(nothing)") == [refused, refused]
        @test set("const CURRENT = ScopedValue(\"a\")") == []
        @test set("const OTHER = ScopedValue{Union{Counter, Nothing}}(nothing)") == [refused, refused]
        @test find_messages(send("delete", "main", "OTHER")) == []
    end
end

const SCOPED_STEP_PROGRAM = """
    struct State
        position::Int
        depth::Int
    end

    const LIMIT = ScopedValue(100)

    const DEPTH = ScopedValue(0)

    const NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)

    function get_depth()
        return DEPTH[]
    end

    function wrap(x::Int)
        limit = LIMIT[]
        if limit === nothing || x < limit
            return x
        end
        return 0
    end

    function make_state()
        return State(0, 0)
    end

    function advance(state::State)
        return with(() -> State(wrap(state.position + 2), get_depth()), DEPTH => state.position + 1)
    end

    function count_names(names::Vector{String})::Int
        found = String[]
        try
            with(NAMES => found, DEPTH => 3) do
                for name in names
                    list = NAMES[]
                    list isa Vector{String} && push!(list, name)
                    length(names) >= DEPTH[] && error("many names")
                end
            end
        catch exception
            return 100 + 10 * length(found) + DEPTH[]
        end
        return length(found)
    end
    """

@testset "a program that runs, an instance and an executable have scoped values" begin
    mktempdir() do folder
        with_new_server(folder) do send
            set(text) = @test contains(last(send("set", "main"; input = text)), "\"errors\": []")
            set(SCOPED_STEP_PROGRAM)
            process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`))
            try
                @test contains(readline(process), "\"first DEPTH()\", \"first LIMIT()\"")
                read_edit_line() = (while is_state((line = readline(process);)) end; match(r"\"changed\".*(?=})", line).match)
                "The position and the depth of the next state."
                read_state() = parse.(Int, match(r"\"position\": (\d+), \"depth\": (\d+)", readline(process)).captures)
                @test [read_state() for _ in 1:3] == [[0, 0], [2, 1], [4, 3]]
                # An edit of a first value reaches the steps after it, also when the type changes. Each step gives DEPTH its own value.
                set("const LIMIT = ScopedValue(4)")
                @test read_edit_line() == "\"changed\": [\"first LIMIT()\"]"
                read_state()
                @test sort!([read_state() for _ in 1:2]) == [[0, 3], [2, 1]]
                set("const LIMIT = ScopedValue{Union{Int, Nothing}}(nothing)")
                @test contains(read_edit_line(), "\"first LIMIT()\"")
                position = first(read_state())
                @test [read_state() for _ in 1:9] == [[position + 2step, position + 2step - 1] for step in 1:9]
            finally
                kill(process)
                wait(process)
            end

            send("start", "main", "a")
            evaluate(code, name = "a") = match(r"\"(?:value|message|reason)\": \"(.*?)\"[,}]", last(send("evaluate", name, "-"; input = code)))[1]
            @test evaluate("inner = with(() -> (() -> DEPTH[]), DEPTH => 7)\nwith(inner, DEPTH => 8) + inner()") == "8"
            @test evaluate("with(DEPTH => 5) do\n    return get_depth() + DEPTH[]\nend") == "10"
            @test evaluate("depth = 9\nwith(() -> error(\"no\"), DEPTH => depth)") == "no"
            @test evaluate("get_depth()") == "0"
            @test evaluate("count_names([\"a\", \"b\", \"c\"])") == "110"
            # Without a backup, the next request runs in the process whose run a fault ended inside of a `with`.
            send("start", "main", "b", "--no-backup")
            @test [evaluate(code, "b") for code in ("with(() -> error(\"no\"), DEPTH => 9)", "get_depth()")] == ["no", "0"]
            @test evaluate("DEPTH") == "DEPTH is a scoped value; `DEPTH[]` is its value"
            set("const DEPTH = ScopedValue(4)")
            send("update", "a")
            @test evaluate("get_depth() + inner()") == "8"

            path = joinpath(folder, "count-names")
            @test first(send("build", "main", "count_names(Vector{String})", path)) == 0
            @test [run(ignorestatus(`$path $names`)).exitcode for names in (["a", "b"], ["a", "b", "c", "d"])] == [2, 114]
        end
    end
end

const COMPUTED_FIRST_PROGRAM = """
    abstract type Shape end

    struct Box <: Shape
        size::Int
    end

    struct State
        position::Int
        size::Int
    end

    const SHAPE = ScopedValue{Shape}(make_box())

    const NAMES = ScopedValue(["a", "b"])

    function make_box()
        return Box(5)
    end

    function get_size(box::Box)
        return box.size
    end

    function read_size()
        return get_size(SHAPE[])
    end

    function add_name!(name::String)
        push!(NAMES[], name)
        return length(NAMES[])
    end

    function make_state()
        return State(0, 0)
    end

    function advance(state::State)
        return State(state.position + read_size(), with(read_size, SHAPE => Box(1)))
    end

    function count_names(names::Vector{String})::Int
        for name in names
            name == "write" && add_name!(name)
        end
        return 10 * length(names) + with(() -> add_name!("c"), NAMES => names) + read_size()
    end
    """

const COMPUTED_FIRST_TESTS = """

    function test_first()
        return read_size() == 5
    end

    function test_with()
        return with(() -> read_size() + 1, SHAPE => Box(6)) == 7
    end

    function test_names()
        return with(() -> add_name!("c"), NAMES => String[]) == 1 && length(NAMES[]) == 2
    end
    """

@testset "both servers know a computed first value" begin
    with_both_servers() do ask
        find_problems(answer) = [found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"(\w+)\"", answer)]
        find_messages_of(answer) = [found[1] => found[2] for found in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        count_runs(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        text = COMPUTED_FIRST_PROGRAM * COMPUTED_FIRST_TESTS
        answer = ask("set"; input = text)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 3") && count_runs(answer) == 3
        @test ask("show", "SHAPE", "NAMES") |> contains("const SHAPE = ScopedValue{Shape}(make_box())")
        @test ask("uses", "SHAPE") |> contains("""{"slot": "read_size()", "lines": ["return get_size(SHAPE[])"]}""")
        @test ask("uses", "make_box") |> contains("""{"slot": "SHAPE", "lines": ["const SHAPE = ScopedValue{Shape}(make_box())"]}""")
        # Only `test_first` reads the first value, also through a function that computes it.
        answer = ask("set"; input = "function make_box()\n    return Box(6)\nend")
        @test count_runs(answer) == 1 && find_problems(answer) == ["test_first()" => "failed"]
        @test ask("explain", "test_first()") |> contains("""{"call": "make_box()", "place": "result.size", "before": "5", "now": "6", "callers": [{"call": "SHAPE", "expression": "make_box()"}""")
        answer = ask("set"; input = "const SHAPE = ScopedValue{Shape}(Box(2 + 3))")
        @test count_runs(answer) == 1 && find_problems(answer) == []
        # From a computed first value to a literal and back, and to a constant.
        answer = ask("set"; input = "const SHAPE = ScopedValue{Union{Nothing,Shape}}(nothing)")
        @test find_messages_of(answer) == [] && find_problems(answer) == ["test_first()" => "stopped"]
        answer = ask("set"; input = "const SHAPE = make_box()")
        @test find_messages_of(answer) == ["advance(State)" => "SHAPE is no scoped value", "read_size()" => "SHAPE is no type", "test_with()" => "SHAPE is no scoped value"]
        answer = ask("set"; input = "const SHAPE = ScopedValue{Shape}(3)")
        @test find_messages_of(answer) == ["SHAPE" => "the scoped value SHAPE needs Shape, its first value gives Int"]
        answer = ask("set"; input = "const SHAPE = ScopedValue{Shape}(2 + 1)")
        @test find_messages_of(answer) == ["SHAPE" => "the type of the constant SHAPE is Shape, the value gives Int"]
        @test ask("show", "SHAPE") |> contains("the type of the constant SHAPE is Shape, the value gives Int")
        answer = ask("set"; input = "const SHAPE = ScopedValue{Shape}(make_loud())\n\nfunction make_loud()\n    println(1)\n    return Box(5)\nend")
        @test find_messages_of(answer) == ["SHAPE" => "make_loud() can have an effect outside of the program, and nothing says when a constant computes its value"]
        ask("delete", "make_loud()")
        # The report of an exception in the computation.
        ask("set"; input = replace(text, "return Box(5)" => "return Box([1, 2][length(\"abc\")])"))
        @test find_problems(ask("test")) == ["test_first()" => "stopped"]
        @test ask("explain", "test_first()") |> contains("""{"method": "SHAPE", "expression": "make_box()"}, {"method": "read_size()", "expression": "SHAPE[]"}""")
        # A write into the first value ends the run.
        answer = ask("set"; input = replace(text, "with(() -> add_name!(\"c\"), NAMES => String[]) == 1" => "add_name!(\"c\") == 3"))
        @test find_problems(answer) == ["test_names()" => "stopped"]
        @test ask("explain", "test_names()") |> contains("\"reason\": \"the run changed the value of the constant `NAMES`\"")
        ask("set"; input = text)
        ask("rename", "SHAPE", "FORM")
        text = ask("show")
        @test all(part -> contains(text, part), ("const FORM = ScopedValue{Shape}(make_box())", "return get_size(FORM[])", "FORM => Box(6)"))
        @test contains(ask("test"), "\"passed\": 3")
        @test unique(first.(find_messages_of(ask("delete", "FORM")))) == ["advance(State)", "read_size()", "test_with()"]
    end
end

@testset "a program that runs, an instance and an executable have a computed first value" begin
    mktempdir() do folder
        with_new_server(folder) do send
            set(text) = @test contains(last(send("set", "main"; input = text)), "\"errors\": []")
            set(COMPUTED_FIRST_PROGRAM)
            process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`))
            try
                readline(process)
                read_state() = parse.(Int, match(r"\"position\": (\d+), \"size\": (\d+)", (while !is_state((line = readline(process);)) end; line)).captures)
                @test [read_state() for _ in 1:3] == [[0, 0], [5, 1], [10, 1]]
                # An edit reaches the first value that needs the changed function.
                set("function make_box()\n    return Box(100)\nend")
                last_position, position = 10, first(read_state())
                while position - last_position == 5
                    last_position, position = position, first(read_state())
                end
                @test position - last_position == 100
            finally
                kill(process)
                wait(process)
            end
            set("function make_box()\n    return Box(5)\nend")

            send("start", "main", "a")
            evaluate(code) = match(r"\"(?:value|message|reason)\": \"((?:[^\"\\]|\\.)*)\"[,}]", last(send("evaluate", "a", "-"; input = code)))[1]
            @test evaluate("read_size() + 10 * with(read_size, SHAPE => Box(7))") == "75"
            @test evaluate("names = NAMES[]\nnames === NAMES[]") == "true"
            @test evaluate("add_name!(\"c\")") == "the run changed the value of the constant `NAMES`"
            @test evaluate("names === NAMES[] && length(names) == 2") == "true"
            set("function make_box()\n    return Box(6)\nend")
            send("update", "a")
            @test evaluate("read_size()") == "6" && evaluate("names === NAMES[]") == "true"
            # An update of an instance refuses a first value whose type changed only while a variable has it.
            set("struct Box <: Shape\n    size::Int\n    more::Int\nend\n\nfunction make_box()\n    return Box(3, 4)\nend\n\n" *
                "function advance(state::State)\n    return State(state.position + read_size(), with(read_size, SHAPE => Box(1, 2)))\nend")
            send("update", "a")
            @test evaluate("read_size()") == "3"

            path = joinpath(folder, "count-names")
            @test first(send("build", "main", "count_names(Vector{String})", path)) == 0
            @test [run(ignorestatus(`$path $names`)).exitcode for names in (["a", "b"], ["a"])] == [26, 15]
            errors = IOBuffer()
            @test run(pipeline(ignorestatus(`$path write`); stderr = errors)).exitcode != 0
            @test contains(String(take!(errors)), "the run changed the value of the constant `NAMES`")
        end
    end
end
