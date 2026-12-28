# `print` and `println`: the values that they take, their place in the facts and the declarations, and where the text goes: the standard output of an
# executable, the field `output` of `evaluate` and of `explain`, a line of `run`, and nowhere in a test for `set` and `test`.

load_helpers("Example", "InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

const PRINT_PROGRAM = """
    const LIBC = "libc.so.6"

    abstract type Source end

    struct Fixed <: Source
        count::Int
    end

    struct Shown <: Source
        count::Int
    end

    struct Parent <: Source
        count::Int
    end

    function read_source(source::Fixed)
        return source.count
    end

    function read_source(source::Shown)
        println("read \$(source.count)")
        return source.count
    end

    function read_source(source::Parent)
        return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.count
    end

    function make_source(kind::Int)::Source
        if kind == 1
            return Fixed(1)
        elseif kind == 2
            return Shown(2)
        end
        return Parent(3)
    end

    function read_quietly(source::Source)
        declares(no_outside_effect)
        return read_source(source)
    end

    function read_same(source::Source)
        declares(same_result)
        return read_source(source)
    end

    # Print the lines `from` to `to`, and return their count.
    function show_lines(from::Int, to::Int)
        for index in from:to
            println("line ", index)
        end
        return to - from + 1
    end

    # Print `count` times `part`.
    function show_copies(part::String, count::Int)
        for index in 1:count
            print(part)
        end
        return count
    end

    function crash_late()
        println("before the crash")
        return ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
    end

    function fail_late()
        println("before the \\"error\\"")
        error("too late")
    end

    function loop_late()
        println("before the loop")
        total = 0
        while total >= 0
            total = rem(total + 1, 1000)
        end
        return total
    end

    function test_lines()
        return show_lines(1, 3) == 3
    end

    mutable struct Tally
        total::Int
    end

    # Its `show` prints a line of its own.
    struct Talker
        tally::Tally
    end

    function Base.show(io::IO, talker::Talker)
        println("shown")
        return print(io, "talker ", talker.tally.total)
    end

    function add!(tally::Tally)
        tally.total = tally.total + 1
        return tally.total
    end

    function show_changes()
        tally = Tally(0)
        print(tally, " ", add!(tally), "\n")
        println("\$tally ", tally, " ", add!(tally), "|", string(tally, add!(tally)))
        println(Talker(tally), " ", add!(tally))
        return tally.total
    end
    """

@testset "print" begin
    @testset "a print takes each value, and gives no value" begin
        errors_of(statement) = [(line, message) for (_, line, message) in
                                find_errors(ask_about("struct State\n x::Int\nend\nfunction f(x::Int, state::State, y::Union{Nothing,Int})\n $statement\n return x\nend"))]
        for name in ("print", "println")
            for values in ("", "x", "UInt8(x), Int8(x)", "1.5, 1.5f0", "'a', :a, x < 1, \"a\", nothing", "\"\$x\", string(x)", "state.x", "1, state", "1, [x]", "1, (x, x)", "y")
                @test (values, errors_of("$name($values)")) == (values, [])
            end
            @test_throws "line 5: `$name(x)`: this call gives no value" errors_of("z = $name(x)")
        end
    end

    @testset "a test without a statement can print, and a promise of a method can not" begin
        errors_of(text) = [(slot, line, message) for (slot, line, message) in find_errors(ask_about(PRINT_PROGRAM * text))]
        @test errors_of("") == []
        for declared in ("no_outside_effect", "same_result")
            @test errors_of("function f()\n declares($declared)\n println(1)\n return 1\nend") ==
                  [("f()", 3, "`println` has an effect outside of the program, and the method declares `$declared`")]
            @test errors_of("function f()\n declares($declared)\n return show_lines(1, 2)\nend") ==
                  [("f()", 3, "show_lines(Int, Int) can have an effect outside of the program, and the method declares `$declared`")]
        end
        @test errors_of("function f(x::Int)\n requires(show_lines(1, x) == x)\n return x\nend") ==
              [("f(Int)", 2, "a `requires` keeps `no_outside_effect` of `condition`, and this call can have an effect outside of the program: in show_lines(Int, Int), `println` has an effect outside of the program")]
        # The text of a print is no value of the program, and a text with a value in it is none when the print takes it. Another text with a value is one.
        @test errors_of("function f(x::Int)\n declares(makes_nothing)\n println(x, \"a\", 1.5)\n print()\n return x\nend") == []
        for values in ("\"\$x\"", "\"a \$x b\", x", "string(x, \"a\")", "\"\$(string(x, \"\$x\"))\", \"\"")
            @test (values, errors_of("function f(x::Int)\n declares(makes_nothing)\n println($values)\n return x\nend")) == (values, [])
        end
        @test errors_of("function f(x::Int)\n declares(makes_nothing)\n text = \"\$x\"\n println(text)\n return x\nend") ==
              [("f(Int)", 3, "this makes a value of the type `String`, and the method declares `makes_nothing`")]
        # A test that reaches a C function has the error of before, also when it prints first.
        @test errors_of("function test_f()\n println(1)\n return read_source(Parent(3)) == 3\nend") |> only |> last |> contains("read_source(Parent)")
        @test errors_of("function test_f()\n println(1)\n return show_lines(1, 2) == 2\nend") == []
        # The call of a struct has the effect of its method.
        greeting = "struct Greeting\n word::String\nend\nfunction (greeting::Greeting)(name::String)\n println(greeting.word, \" \", name)\n return 1\nend\n"
        @test errors_of(greeting * "function test_f()\n return Greeting(\"Hello\")(\"you\") == 1\nend") == []
        @test errors_of(greeting * "function f(greeting::Greeting)\n declares(no_outside_effect)\n return greeting(\"you\")\nend") ==
              [("f(Greeting)", 3, "::(Greeting, String) can have an effect outside of the program, and the method declares `no_outside_effect`")]
        # A statement that the test does not need gets a warning.
        declared = PRINT_PROGRAM * "function test_f()\n declares(outside_effect)\n println(1)\n return true\nend"
        @test find_errors(ask_about(declared)) == []
        @test [warning.message for warning in check_program(make_program(declared))["test_f()"].warnings] ==
              ["the compiler finds only a print, which each test can have, so this `declares` is not needed"]
    end

    @testset "at level 2, a print in a call that selects its method breaks the declaration of a method, and not that of a test" begin
        text = PRINT_PROGRAM * TEXT_FUNCTIONS * """
            function read_small(source::Source)
                declares(makes_nothing)
                return read_source(source)
            end
            function run_small(text::String)
                return make_number_text(read_small(make_source(ncodeunits(text))))
            end
            function run_quiet(text::String)
                return make_number_text(read_quietly(make_source(ncodeunits(text))))
            end
            function run_same(text::String)
                return make_number_text(read_same(make_source(ncodeunits(text))))
            end
            function run_free(text::String)
                return make_number_text(read_source(make_source(ncodeunits(text))))
            end
            function run_after(text::String)
                return make_number_text(read_quietly(Fixed(1)) + read_source(make_source(ncodeunits(text))))
            end
            """
        calls = [name => text for name in ("run_quiet", "run_same", "run_free", "run_after", "run_small") for text in ("a", "ab", "abc")]
        passed(numbers...) = [(Giulia.passed, string(number)) for number in numbers]
        broken(method, declared, name) = (Giulia.stopped, "`$method(Source)` declares `$declared`, and its run called the function `$name`")
        for copy_limit in (100, 0)
            program = compile_program(text; copy_limit)
            @test [(result.outcome, result.text) for result in run_calls(program, calls)] ==
                  [passed(1); broken("read_quietly", "no_outside_effect", "println"); broken("read_quietly", "no_outside_effect", "getppid");
                   passed(1); broken("read_same", "same_result", "println"); broken("read_same", "same_result", "getppid"); passed(1, 2, 3); passed(2, 3, 4);
                   passed(1, 2, 3)]
            @test find_differences(program, text, calls) == []
        end
        for safety_level in (1, 0)
            @test [(result.outcome, result.text) for result in run_calls(compile_program(text; safety_level), calls)] == [passed(1, 2, 3); passed(1, 2, 3); passed(1, 2, 3); passed(2, 3, 4); passed(1, 2, 3)]
        end
    end

    @testset "at level 2, a test can print, and a C function and a write of the memory of C still end it" begin
        # Each call of `read_source` selects its method when the program runs, so the compiler can not say what it reaches, and only the run can stop the test.
        program = PRINT_PROGRAM * """
            struct Writer <: Source
                address::Ptr{Int}
            end
            function read_source(source::Writer)
                unsafe_store!(source.address, 1)
                return 4
            end
            function test_shown()
                return read_source(make_source(2)) == 2
            end
            function test_parent()
                return read_source(make_source(3)) == 3
            end
            function test_writer()
                sources = Source[]
                push!(sources, Writer(Ptr{Int}(C_NULL)))
                return read_source(sources[1]) == 4
            end
            """
        reason(name, function_name) = "the test `$name()` has no effect outside of the program unless it declares `outside_effect`, and its run called the function `$function_name`"
        mktempdir() do folder
            with_new_server(folder) do send
                @test contains(last(send("set", "main"; input = program)), "\"errors\": []")
                answer = last(send("test", "main"))
                stopped = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
                @test stopped == Dict("test_parent()" => reason("test_parent", "getppid"), "test_writer()" => reason("test_writer", "unsafe_store!"))
                @test contains(answer, "\"passed\": 2")
            end
        end
    end

    @testset "the server shows what a request printed, and runs a test that prints" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = ask_json(send, arguments...; input)
                @test ask("set", "main"; input = PRINT_PROGRAM)["errors"] == []
                # A test that prints has a kept result, and its text goes nowhere.
                code, answer = send("test", "main")
                @test code == 0 && contains(answer, "\"passed\": 1") && !contains(answer, "output") && !contains(answer, "line 1")
                answer = last(send("test", "main"))
                @test contains(answer, "\"passed\": 1") && endswith(answer, "\"ran\": []}\n")

                facts = last(send("explain", "main", "show_lines", "--facts"))
                for fact in ("no_outside_effect", "same_result")
                    @test contains(facts, Regex("\"$fact\": \\{\"value\": \"no\", \"cause\": \\[\\{[^}]*\"line\": 4, [^}]*`println` has an effect outside of the program"))
                end

                send("start", "main", "first")
                evaluate(code, options...) = ask("evaluate", "first", code, options...)
                answer = evaluate("show_lines(1, 2)")
                @test (answer["outcome"], answer["value"], answer["output"]) == ("passed", "2", "line 1\nline 2\n")
                # All values of a print come first, and then their texts. An own `show` that prints a line itself does so before the text of the call goes out.
                answer = evaluate("show_changes()")
                @test (answer["value"], answer["output"]) == ("4", "Tally(1) 1\nTally(1) Tally(3) 2|Tally(3)3\nshown\ntalker 4 4\n")
                @test !haskey(evaluate("1 + 1"), "output")                                                  # the text is that of one request
                @test evaluate("test_lines()")["output"] == "line 1\nline 2\nline 3\n"
                @test evaluate("print(1, \"é\\t\", 'x', 2.0, :a, true, nothing, 1.5f0)\nprintln()\nprint()")["output"] == "1é\tx2.0atruenothing1.5\n"
                # The start and the end of a long text, cut between two characters. The text comes from many prints and from one.
                for (part, count) in (("ab", 5_000), ("ab", 5_001), ("é", 7_777), ("x€", 40_000), ("0123456789" ^ 1_500, 1), ("é" ^ 9_000, 3))
                    @test (part, count, evaluate("show_copies(\"$part\", $count)")["output"]) == (part, count, cut_answer_text(part ^ count))
                end
                # A request that stops, one that ends its process, and one that takes too long.
                answer = evaluate("fail_late()")
                @test (answer["outcome"], answer["reason"], answer["output"]) == ("stopped", "too late", "before the \"error\"\n")
                answer = evaluate("crash_late()")
                @test (answer["outcome"], answer["output"]) == ("crashed", "before the crash\n")
                answer = evaluate("loop_late()", "--time", "1")
                @test (answer["outcome"], answer["output"]) == ("time_over", "before the loop\n")
                @test evaluate("println(3)")["output"] == "3\n"                                              # the instance lives on
                # A copy of an instance has a text of its own.
                send("copy-instance", "first", "second")
                @test ask("evaluate", "second", "println(\"second\")")["output"] == "second\n"
                @test evaluate("println(\"first\")")["output"] == "first\n"
                # A name that the program changed stands in the text as the program printed it.
                @test evaluate("println(:show_lines)")["output"] == "show_lines\n"
                # The run of a request says which method broke its promise.
                answer = evaluate("read_quietly(make_source(2))")
                @test (answer["outcome"], answer["reason"]) ==
                      ("stopped", "`read_quietly(Source)` declares `no_outside_effect`, and its run called the function `println`")
                @test !haskey(answer, "output")
                foreach(name -> send("stop", name), ("first", "second"))
            end
        end
    end

    @testset "a line with open values and names of types among its plain parts is that of stock Julia" begin
        long_row = join(1:16, ", \" \", ")
        values = ["1", "-2.5", "1.5f0", "'x'", "true", "\"text\"", ":name", "nothing", "UInt8(7)", "Int32(9)", "[1, 2]", "show_all"]
        tuples = ["(1, 'a')", "(first = 2.5, second = \"b\")", "(show_all, :c)", "((1, 2), (inner = nothing,))"]
        # Each value stands beside other ones, so several parts of a line need memory for their text.
        calls = [["println(show_values($value, $other, $count))" for shift in (0, 1, 5) for (count, (value, other)) in enumerate(zip(values, circshift(values, shift)))];
                 ["println(show_tuples($value, $other))" for value in tuples for other in [tuples; values]]]
        program = """
            function show_values(value::Any, other::Any, count::Int)
                println("a ", value, " b ", count)
                println(value, count, other)
                println(count, ' ', typeof(value), " ", 1.5)
                println(typeof(count), typeof(other), "\$(typeof(value)) \$value")
                println($long_row, " ", value, " ", typeof(other))
                println(value, " ", typeof(value), " ", $long_row)
                return string(count, " ", value, " ", typeof(value), " ", repr(value), "\$other \$(typeof(other))", $long_row, typeof(value), other)
            end
            function show_tuples(value::Any, other::Any)
                println("a ", value, " b ", other, 1)
                println($long_row, value, other)
                return string(value, " ", repr(value), " ", other, repr(other), $long_row, value)
            end
            function show_all(arguments::Vector{String})
                $(join(calls, "\n    "))
                return 0
            end
            """
        stock, printed = Module(:Stock), IOBuffer()
        Base.eval(stock, :(println(parts...) = Base.println($printed, parts...)))
        Base.include_string(stock, program)
        Base.include_string(stock, "show_all(String[])")
        lines = split(replace(String(take!(printed)), "Main.Stock." => "", "Stock." => ""), '\n')
        mktempdir() do folder
            path = joinpath(folder, "show")
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["errors"] == []
                @test first(send("build", "main", "show_all(Vector{String})", path)) == 0
            end
            # A search for free memory can come while a part of a line gets its text, and the parts before it must stay.
            normal = [name => nothing for name in ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY")]
            each_value = [name => "1" for (name, _) in normal]
            for settings in (normal, each_value)
                @test split(read(addenv(`$path`, settings...), String), '\n') == lines
            end
        end
    end

    @testset "`explain` shows what the test printed in the program of now" begin
        program = """
            function get_step()
                return 2
            end
            function show_steps(count::Int)
                sum = 0
                for index in 1:count
                    sum = sum + get_step()
                    println("sum ", sum)
                end
                return sum
            end
            function test_steps()
                sum = show_steps(3)
                println("the test gives ", sum)
                return sum == 6
            end
            function test_quiet()
                return get_step() == 2
            end
            """
        # The report of the first program has no program where the test passed, and that of the second one has.
        broken = replace(program, "return 2" => "return 3")
        fixed = replace(program, "sum == 6" => "sum == 7")
        stopped = replace(program, "return 2" => "return div(2, 0)")
        ask_all(ask) = [(ask("set", "main"; input = text); ask("test", "main"); [ask("explain", "main", test) for test in ("test_steps()", "test_quiet()")])
                        for text in (fixed, program, broken, stopped)]
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> last(send(arguments...; input)))
                @test answers == julia_answers
                outputs = [get(first(read_json_value(answer)), "output", nothing) for pair in answers for answer in pair]
                @test outputs == ["sum 2\nsum 4\nsum 6\nthe test gives 6\n", nothing, nothing, nothing, "sum 3\nsum 6\nsum 9\nthe test gives 9\n", nothing, nothing, nothing]
                @test contains(answers[3][1], "\"first_difference\"") && endswith(chomp(answers[3][1]), "\"output\": \"sum 3\\nsum 6\\nsum 9\\nthe test gives 9\\n\"}")
            end
        end
    end

    @testset "`run` writes a line for each print before the line of the state" begin
        program = """
            struct State
                position::Int
            end
            function make_state()
                println("start")
                return State(0)
            end
            function advance(state::State)
                print("from ", state.position)
                println(" \\"to\\"\\té", String(copy(UInt8[0, 255])))
                return State(state.position + 1)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["errors"] == []
                process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`))
                lines = with_time_limit(() -> [readline(process) for _ in 1:9], process)
                kill(process)
                wait(process)
                @test startswith(lines[1], "{\"program\": 2, ")
                step(number) = ["{\"step\": $number, \"output\": \"from $(number - 1)\"}", "{\"step\": $number, \"output\": \" \\\"to\\\"\\u0009é\\u0000\\ufffd\\n\"}",
                                "{\"step\": $number, \"state\": {\"position\": $number}}"]
                @test lines[2:end] == ["{\"step\": 0, \"output\": \"start\\n\"}"; "{\"step\": 0, \"state\": {\"position\": 0}}"; step(1); step(2)]
            end
        end
    end

    @testset "tasks print whole lines in the order in which they run, and a print gives no other task a turn" begin
        program = PRINT_PROGRAM * """
            function show_steps(name::String, count::Int)
                for index in 1:count
                    println(name, " ", index)
                    yield()
                end
            end
            function show_tasks()
                first = @async show_steps("a", 2)
                second = @async begin
                    print("b", 1)
                    println(" and 2")
                end
                third = @async println("c")
                println("main 1")
                println("main 2")
                wait(first)
                wait(second)
                wait(third)
                println("end")
                return 3
            end
            function show_open_task()
                task = @async show_steps("open", 2)
                yield()
                return 1
            end
            # The task has the declaration of the method that makes it, also when this method ended.
            function start_quietly(source::Source)
                declares(no_outside_effect)
                return @async read_source(source)
            end
            function test_tasks()
                return show_tasks() == 3
            end
            function test_quiet_task()
                return fetch(start_quietly(make_source(2)))::Int == 2
            end
            function test_parent_task()
                task = @async read_source(make_source(3))
                return fetch(task)::Int == 3
            end
            function start_all(arguments::Vector{String})::Int
                return show_tasks()
            end
            """
        text = "main 1\nmain 2\na 1\nb1 and 2\nc\na 2\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["errors"] == []
                answer = last(send("test", "main"))
                reasons = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
                @test contains(answer, "\"passed\": 2") && reasons ==
                      Dict("test_quiet_task()" => "`start_quietly(Source)` declares `no_outside_effect`, and its run called the function `println`",
                           "test_parent_task()" => "the test `test_parent_task()` has no effect outside of the program unless it declares `outside_effect`, and its run called the function `getppid`")
                send("start", "main", "first")
                answer = ask_json(send, "evaluate", "first", "show_tasks()")
                @test (answer["outcome"], answer["value"], answer["output"]) == ("passed", "3", text)
                # A request whose task did not end fails, and its answer has the text until then.
                answer = ask_json(send, "evaluate", "first", "show_open_task()")
                @test (answer["outcome"], answer["reason"], answer["output"]) == ("stopped", "1 task of the request did not end", "open 1\n")
                send("stop", "first")
                # `explain` shows the text of all tasks of a test that does not pass.
                @test ask_json(send, "set", "main"; input = "function test_tasks()\n    return show_tasks() == 4\nend")["errors"] == []
                send("test", "main")
                @test ask_json(send, "explain", "main", "test_tasks()")["output"] == text
                # Stock Julia has this order when its output is a file. A print to a terminal or to a pipe lets the other tasks run there.
                path, source, output = joinpath(folder, "start_all"), joinpath(folder, "program.jl"), joinpath(folder, "output")
                @test first(send("build", "main", "start_all(Vector{String})", path)) == 0
                write(source, replace(program, r"declares\(.*?\)" => "") * "exit(start_all(ARGS))\n")
                for command in (`$path`, `$(Base.julia_cmd()) --startup-file=no -O0 --compile=min $source`)
                    @test run(pipeline(ignorestatus(command); stdout = output)).exitcode == 3
                    @test read(output, String) == text
                end
            end
        end
    end

    @testset "an executable prints what stock Julia prints for the same program" begin
        program = """
            function show_values(count::Int)
                println()
                print()
                println("text é ⋯ |", 'c', 'é', '\\n', :name, Symbol("two words"), true, false, nothing)
                println(1, ' ', -7, ' ', UInt8(200), ' ', Int8(-3), ' ', -9223372036854775807 - 1, ' ', UInt64(0) - UInt64(1))
                println(1.0, ' ', -0.0, ' ', 1.0e100, ' ', 0.1, ' ', 1.0f0 / 3.0f0, ' ', 1.0f-7, ' ', 0.0 / 0.0, ' ', -1.0 / 0.0)
                print(String(copy(UInt8[255, 65])), "\\n")
                for index in 1:count
                    println("line \$index of ", count)
                end
                return count
            end

            # The values of a line run in their order, and each one before the line comes out. An exception in a value leaves nothing of the line.
            function get_shown(number::Int)::Int
                println("value \$number")
                number < 0 && error("no value")
                return number
            end

            function add_number!(numbers::Vector{Int})::Int
                push!(numbers, 1)
                return length(numbers)
            end

            function show_parts()
                numbers = Int[]
                println("\$(length(numbers)) \$(add_number!(numbers)) \$(length(numbers))")
                println("a ", "b \$(get_shown(1)) c", ' ', string("d", get_shown(2), "e \$(string(3, 'x'))"), "", true)
                print("no line end", "\$("")", string())
                println("\$(get_shown(4))")
                try
                    println("before \$(get_shown(5)) and \$(get_shown(-1)) behind")
                catch
                    println("no line")
                end
            end

            function start_values(arguments::Vector{String})::Int
                show_values(length(arguments))
                show_parts()
                for index in 1:length(arguments)
                    println(index, ": ", arguments[index])
                end
                return 3
            end

            # Print numbers until nobody reads them.
            function start_endless(arguments::Vector{String})::Int
                number = 0
                while true
                    number = number + 1
                    println(number)
                end
            end

            # One text of 400,000 bytes, which is larger than a pipe.
            function start_large(arguments::Vector{String})::Int
                bytes = UInt8[]
                for index in 1:400_000
                    push!(bytes, UInt8(97 + rem(index, 26)))
                end
                print(String(copy(bytes)))
                return 0
            end

            function start_fault(arguments::Vector{String})::Int
                println("before")
                error("stop")
            end
            """
        "What a command writes to its standard output, with its exit code and its error output. The process gets the writing end of a pipe that `read_pipe` reads."
        function run_piped(command, read_pipe; is_async = false)
            pipe, errors = Pipe(), IOBuffer()
            Base.link_pipe!(pipe; reader_supports_async = true, writer_supports_async = is_async)
            process = run(pipeline(ignorestatus(command); stdout = pipe.in, stderr = errors); wait = false)
            close(pipe.in)
            text = with_time_limit(() -> read_pipe(pipe), process)
            wait(process)
            return (process.termsignal != 0 ? -process.termsignal : process.exitcode, text, remove_fault_calls(String(take!(errors))))
        end
        read_all(pipe) = read(pipe, String)
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["errors"] == []
                build(name) = (file = joinpath(folder, name); @test first(send("build", "main", "$name(Vector{String})", file)) == 0; file)
                source = joinpath(folder, "program.jl")
                write(source, program * "exit(start_values(ARGS))\n")
                arguments = ["a", "two words", "é"]
                expected = run_piped(`$(Base.julia_cmd()) --startup-file=no -O0 --compile=min $source $arguments`, read_all)
                @test first(expected) == 3 && contains(last(split(expected[2], "line 1 of 3")), "2: two words\n")
                @test run_piped(`$(build("start_values")) $arguments`, read_all) == expected
                large = String([UInt8(97 + rem(index, 26)) for index in 1:400_000])
                path = build("start_large")
                # A slow reader, of a pipe with a wait and of one without.
                read_slowly(pipe) = (sleep(0.05); read(pipe, String))
                @test all(is_async -> run_piped(`$path`, read_slowly; is_async) == (0, large, ""), (false, true))
                # Nobody reads the rest of the text: the signal of the pipe ends the process, as a program in C.
                @test run_piped(`$(build("start_endless"))`, pipe -> (text = join(readline(pipe) for _ in 1:3); close(pipe); text)) == (-Base.SIGPIPE, "123", "")
                made = "made from program 2 of main\n"
                @test run_piped(`$(build("start_fault"))`, read_all) == (1, "before\n", "start_fault: stop\nstart_fault: $made")
                errors = IOBuffer()
                process = run(pipeline(ignorestatus(`$path`); stdout = "/dev/full", stderr = errors))
                @test (process.exitcode, String(take!(errors))) == (1, "start_large: cannot write the output: No space left on device\nstart_large: $made")
            end
        end
    end

    @testset "an executable keeps its output in a buffer when no terminal reads it" begin
        program = """
            const LIBC = "libc.so.6"

            function print_numbers()
                for number in 1:10_000
                    println(number)
                end
            end

            # The text comes out before the process waits.
            function start_sleep()
                print_numbers()
                sleep(100.0)
            end

            # The texts of the program and of `puts` have one buffer.
            function start_order()
                println("first")
                ccall((:puts, LIBC), Int32, (Ptr{UInt8},), "second")
                println("third")
                ccall((:puts, LIBC), Int32, (Ptr{UInt8},), "fourth")
            end

            function start_loop()
                println("before")
                number = 0
                while true
                    number = number + 1
                end
            end

            function start_abort()
                println("before")
                ccall((:abort, LIBC), Cvoid, ())
            end

            # A read at the address 8, which no process has.
            function start_crash()
                println("before")
                println(ccall((:strlen, LIBC), Int, (Int,), 8))
            end

            function start_exit()
                println("before")
                ccall((:exit, LIBC), Cvoid, (Int32,), Int32(4))
            end
            """
        "The numbers of a process in a file of `/proc`, such as the count of its writes."
        read_process(process, file) = read("/proc/$(getpid(process))/$file", String)
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = program)["errors"] == []
                build(name) = (file = joinpath(folder, name); @test first(send("build", "main", "$name()", file)) == 0; file)
                "Start a file with a pipe as its output, call the function with the pipe and the process, and give the end of the process with the rest of the text."
                function follow_process(follow, name)
                    pipe = Pipe()
                    process = run(pipeline(ignorestatus(`$(build(name))`); stdout = pipe, stderr = devnull); wait = false)
                    close(pipe.in)
                    text = with_time_limit(() -> (follow(pipe, process); read(pipe, String)), process)
                    wait(process)
                    return (process.termsignal != 0 ? -process.termsignal : process.exitcode, text)
                end
                wait_for_end(pipe, process) = nothing
                numbers, writes = String[], 0
                sleeping = follow_process("start_sleep") do pipe, process
                    append!(numbers, readline(pipe) for _ in 1:10_000)
                    writes = parse(Int, match(r"syscw: (\d+)", read_process(process, "io"))[1])
                    kill(process, Base.SIGTERM)
                end
                @test sleeping == (-Base.SIGTERM, "")
                @test numbers == string.(1:10_000)
                # 48,894 bytes fit into one buffer.
                @test writes == 1
                @test follow_process(wait_for_end, "start_order") == (0, "first\nsecond\nthird\nfourth\n")
                # The loop runs when the process used some processor time, and its text is still in the buffer.
                looping = follow_process("start_loop") do pipe, process
                    while parse(Int, split(last(split(read_process(process, "stat"), ") ")))[12]) < 5
                        sleep(0.01)
                    end
                    kill(process, Base.SIGTERM)
                end
                @test looping == (-Base.SIGTERM, "before\n")
                # `SIGABRT` and `SIGSEGV`.
                @test follow_process(wait_for_end, "start_abort") == (-6, "before\n")
                @test follow_process(wait_for_end, "start_crash") == (-11, "before\n")
                @test follow_process(wait_for_end, "start_exit") == (4, "before\n")
                # The error of a full disk comes at the end of the run, when the text goes out.
                errors = IOBuffer()
                process = run(pipeline(ignorestatus(`$(joinpath(folder, "start_order"))`); stdout = "/dev/full", stderr = errors))
                @test process.exitcode == 1 && startswith(String(take!(errors)), "start_order: cannot write the output: No space left on device\n")
            end
        end
    end
end
