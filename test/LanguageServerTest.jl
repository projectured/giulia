# The new parts of the language through the commands of the server: what an edit compiles when small functions are copied
# into their callers, what a C function and a library do to the results that the server keeps, and the state of a program.

"The texts in a list of the answer of `giulia test`, and its problems."
read_tests(answer) = (; compiled = read_list(answer, "compiled"), ran = read_list(answer, "ran"), problems = match(r"\"problems\": (.*), \"blocked\"", answer)[1])

const SMALL_AND_LARGE = """
    function add_small(x::Int)
        return x + 1
    end
    function add_large(x::Int)
        a = x * 2
        b = a * 3
        c = b * 4
        d = c * 5
        e = d * 6
        return a + b + c + d + e
    end
    function test_small()
        return add_small(1) == 2
    end
    function test_large()
        return add_large(1) == 872
    end
    """

# The server finds the library by its name, so a program names one that each machine has.
const C_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBC_abs_is_pure = true
    const LIBC_getppid_is_pure = false
    function get_absolute(x::Int32)
        return ccall((:abs, LIBC), Int32, (Int32,), x)
    end
    function get_parent()
        return ccall((:getppid, LIBC), Int32, ())
    end
    function test_absolute()
        return get_absolute(Int32(0 - 5)) == Int32(5)
    end
    function test_parent()
        return get_parent() != Int32(0)
    end
    """

"Build a library of C with a function that gives a number."
function build_library(path, number)
    write("$path.c", "int get_number(void) { return $number; }")
    run(`cc -shared -fPIC -o $path.new $path.c`)
    mv("$path.new", path; force = true)
end

@testset "the new language through the server" begin
    @testset "an edit of a small function compiles its callers, and an edit of a large one does not" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            ask("set", "main"; input = SMALL_AND_LARGE)
            @test length(read_tests(ask("test", "main")).compiled) == 4
            ask("set", "main"; input = replace(SMALL_AND_LARGE, "x + 1" => "x + 2"))
            answer = read_tests(ask("test", "main"))
            @test (answer.compiled, answer.ran) == (Set(["add_small(Int)", "test_small()"]), Set(["test_small()"]))
            @test answer.problems == """[{"test": "test_small()", "outcome": "failed", "signal": 0, "used": ["add_small(Int)", "test_small()"]}]"""
            ask("set", "main"; input = replace(SMALL_AND_LARGE, "x * 2" => "x * 9"))
            answer = read_tests(ask("test", "main"))
            @test (answer.compiled, answer.ran) == (Set(["add_large(Int)"]), Set(["test_large()"]))      # the small one is back
            @test contains(answer.problems, "\"test\": \"test_large()\", \"outcome\": \"failed\"")
        end
    end

    @testset "a result stays only when each C function that ran is declared to depend on its arguments" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            @test ask("set", "main"; input = C_PROGRAM) != ""
            answer = read_tests(ask("test", "main"))
            @test (answer.problems, answer.ran) == ("[]", Set(["test_absolute()", "test_parent()"]))
            answer = read_tests(ask("test", "main"))
            @test (answer.compiled, answer.ran) == (Set(), Set(["test_parent()"]))
            # The declaration is a part of the program. Without it, the result of the test is not kept.
            ask("set", "main"; input = "const LIBC_abs_is_pure = false")
            ask("test", "main")
            @test read_tests(ask("test", "main")).ran == Set(["test_absolute()", "test_parent()"])
            # It counts again when it comes back, and not when its constant is deleted or gets another name.
            is_kept() = (ask("test", "main"); read_tests(ask("test", "main")).ran == Set(["test_parent()"]))
            ask("set", "main"; input = "const LIBC_abs_is_pure = true")
            @test is_kept()
            ask("rename", "main", "LIBC_abs_is_pure", "abs_is_pure")
            @test !is_kept()
            ask("rename", "main", "abs_is_pure", "LIBC_abs_is_pure")
            @test is_kept()
            ask("delete", "main", "LIBC_abs_is_pure")
            @test !is_kept()
        end
    end

    @testset "a new version of a library runs the tests that used it, and no other test" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            library = joinpath(dirname(server.runtime_path), "libnumber.so")
            ask("set", "main"; input = """
                const NUMBER = "$library"
                const NUMBER_get_number_is_pure = true
                function test_number()
                    return ccall((:get_number, NUMBER), Int32, ()) == Int32(1)
                end
                function test_other()
                    return true
                end
                """)
            answer = read_tests(ask("test", "main"))                                                      # there is no library
            @test contains(answer.problems, "\"test\": \"test_number()\", \"outcome\": \"stopped\"")
            build_library(library, 1)
            answer = read_tests(ask("test", "main"))
            @test (answer.problems, answer.ran) == ("[]", Set(["test_number()"]))
            @test read_tests(ask("test", "main")).ran == Set()
            build_library(library, 2)
            answer = read_tests(ask("test", "main"))
            @test contains(answer.problems, "\"test\": \"test_number()\", \"outcome\": \"failed\"")
            @test (answer.compiled, answer.ran) == (Set(["ccall((:get_number, NUMBER))"]), Set(["test_number()"]))
        end
    end

    @testset "a test that stops gives its reason, and it runs each time" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            ask("set", "main"; input = """
                function read_first(v::Vector{Int})
                    return v[1]
                end
                function test_first()
                    return read_first(Int[]) == 1
                end
                function test_message()::Bool
                    error("a \\"text\\" of the program")
                end
                const LIBC = "libc.so.6"
                function test_library()
                    return ccall((:no_such_function, LIBC), Int32, ()) == Int32(0)
                end
                """)
            for _ in 1:2
                answer = read_tests(ask("test", "main"))
                @test answer.ran == Set(["test_first()", "test_message()", "test_library()"])
                @test contains(answer.problems, """{"test": "test_first()", "outcome": "stopped", "reason": """)
                @test contains(answer.problems, """{"test": "test_message()", "outcome": "stopped", "reason": "a \\"text\\" of the program\"""")
                @test contains(answer.problems, "no_such_function")
            end
        end
    end

    @testset "the state of a program that runs" begin
        with_open_server() do server, send
            text = """
                struct Counter
                    small::UInt8
                    number::Int32
                    is_even::Bool
                    large::UInt64
                end
                const STEP = 3
                function make_state()
                    return Counter(UInt8(250), Int32(0 - 2), true, UInt64(0) - UInt64(1))
                end
                function advance(state::Counter)
                    return Counter(state.small + UInt8(STEP), state.number + Int32(1), !state.is_even, state.large - UInt64(1))
                end
                """
            send("set", "main"; input = text)
            with_run(server, "main", 20) do process
                @test startswith(readline(process), "{\"program\": 2")
                @test readline(process) == """{"step": 0, "state": {"small": 250, "number": -2, "is_even": true, "large": 18446744073709551615}}"""
                @test readline(process) == """{"step": 1, "state": {"small": 253, "number": -1, "is_even": false, "large": 18446744073709551614}}"""
                send("set", "main"; input = "const STEP = 0")
                while is_state((line = readline(process);)) end
                @test contains(line, "\"advance(Counter)\"")
                send("set", "main"; input = "function advance(state::Counter)::Counter\n error(\"no step\")\nend")
                while is_state((line = readline(process);)) || startswith(line, "{\"program\"") end
                @test contains(line, """"fault": "stopped", "reason": "no step\"""")
            end
            for (type, value) in ("Vector{Int}" => "Int[]", "String" => "\"a\"", "M" => "M(1)")
                send("branch", "other-$(type[1])", "main")
                send("set", "other-$(type[1])"; input = "mutable struct M\n x::Int\nend\nfunction make_state()\n return $value\nend\nfunction advance(state::$type)\n return state\nend")
                code, answer = send("run", "other-$(type[1])")
                @test code == 1 && contains(answer, "state")
            end
        end
    end

    @testset "a program that runs takes another library" begin
        with_open_server() do server, send
            libraries = [joinpath(dirname(server.runtime_path), "lib$number.so") for number in 1:2]
            foreach(number -> build_library(libraries[number], number), 1:2)
            text = """
                const NUMBER = "$(libraries[1])"
                function make_state()
                    return 0
                end
                function advance(state::Int)
                    return Int(ccall((:get_number, NUMBER), Int32, ()))
                end
                """
            send("set", "main"; input = text)
            with_run(server, "main", 5) do process
                foreach(_ -> readline(process), 1:2)
                @test readline(process) == """{"step": 1, "state": 1}"""
                send("set", "main"; input = "const NUMBER = \"$(libraries[2])\"")
                while is_state((line = readline(process);)) end
                @test contains(line, "\"changed\": [\"ccall((:get_number, NUMBER))\"]")
                @test endswith(readline(process), "\"state\": 2}")
            end
        end
    end

    @testset "random edits give the same with copies" begin
        counts = with_store(store -> compare_three_systems(MersenneTwister(31), 40; known_store = store))
        @test counts[:different] == counts[:crashed] == 0
        counts = compare_runs(MersenneTwister(32), 1, 20)
        @test counts[:different] == 0
    end
end
