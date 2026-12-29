# A run of the tests that waits for the machine code of a function at its first call. `LateCodeComparison.jl` compares random programs.

using Random: MersenneTwister

load_helpers("InstanceUse", "LateCodeComparison", "NewServerUse", "StoreUse")

"The answers of a server that makes all code before the tests, and of one that makes it late: the edit, and all tests again."
function run_both_ways(input; options...)
    return map((nothing, 0)) do late_code
        mktempdir() do folder
            with_new_server(folder; seed = 1, late_code, options...) do send
                first_answer = ask_json(send, "set", "main"; input)
                # The second run finds each block that the first one kept.
                return (first_answer, ask_json(send, "test", "main", "--again"), length(read_blocks(folder)))
            end
        end
    end
end

@testset "a run finds each type of the program, also one that only a late function names" begin
    # General code makes the vector, so the run needs the number of `Vector{Label}`. Only `is_label_list` names this type, and no test called it yet. No function has a copy in its caller.
    whole, late = run_both_ways("""
        struct Label
            text::String
        end
        function make_list(value::T) where {T}
            return T[value]
        end
        function is_label_list(list)
            return list isa Vector{Label}
        end
        function test_list_of_labels()
            values = Any[Label("a")]
            return is_label_list(make_list(values[1]))
        end
        """; settings = "copy limit=0")
    @test all(answers -> answers[1]["tests"]["passed"] == answers[2]["passed"] == 1, (whole, late))
end

@testset "the store gets only the functions that a test called" begin
    input = """
        abstract type Shape end
        struct Circle <: Shape
            radius::Int
        end
        struct Square <: Shape
            side::Int
        end
        function get_size(shape::Circle)
            return 2 * shape.radius
        end
        function get_size(shape::Square)
            return shape.side
        end
        function test_size_of_a_circle()
            shapes = Shape[Circle(2)]
            return get_size(shapes[1]) == 4
        end
        """
    whole, late = run_both_ways(input; settings = "copy limit=0")
    @test whole[2]["passed"] == late[2]["passed"] == 1
    # No test called `get_size(Square)`, and also not the code that opens a value for it.
    @test late[3] == whole[3] - 2
    @test late[2]["compiled"] == []
    # An edit that needs few functions makes all of them before the tests.
    mktempdir() do folder
        with_new_server(send -> send("set", "main"; input), folder; seed = 1, late_code = 100, settings = "copy limit=0")
        @test length(read_blocks(folder)) == whole[3]
    end
end

const PROCESS_PROGRAM = """
    const LIBC = "libc.so.6"
    @noinline function get_first(index::Int)
        return index + 1
    end
    @noinline function get_second(index::Int)
        return index + 2
    end
    @noinline function get_third(index::Int)
        return index + 77003
    end
    # Calls the functions in an order that depends on the process.
    function add_all(number::Int)
        if number % 2 == 0
            return get_first(number) + get_second(number) + get_third(number) - 77000
        end
        return get_third(number) + get_second(number) + get_first(number) - 77000
    end
    function test_processes()
        declares(outside_effect)
        processes = Int32[]
        for number in 1:8
            process = ccall((:fork, LIBC), Int32, ())
            if process == Int32(0)
                ccall((:_exit, LIBC), Cvoid, (Int32,), Int32(add_all(number)))
            end
            push!(processes, process)
        end
        sum = 0
        for process in processes
            status = [Int32(0)]
            ccall((:waitpid, LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
            sum = sum + div(Int(status[1]), 256)
        end
        return sum == 156
    end
    function test_good()
        return get_first(1) == 2
    end
    """

@testset "each process that a test makes can call a late function" begin
    whole, late = run_both_ways(PROCESS_PROGRAM)
    @test all(answers -> answers[1]["tests"]["passed"] == answers[2]["passed"] == 2, (whole, late))
end

@testset "a test is blocked when a process that it made calls a function without machine code" begin
    mktempdir() do folder
        with_new_server(send -> send("set", "main"; input = PROCESS_PROGRAM), folder)
        # No known program gives a text that LLVM refuses, so the test writes one into the store.
        run_store_query(folder, "UPDATE texts SET text = replace(text, '77003', '77003x') WHERE number IN (SELECT answer FROM states WHERE question % 64 = ?)", Giulia.CompilerInJulia.ASK_CODE)
        run_store_query(folder, "DELETE FROM code")
        with_new_server(folder; late_code = 0) do send
            answer = ask_json(send, "test", "main", "--again")
            @test answer["passed"] == 1 && [(entry["test"], entry["error_in"]) for entry in answer["blocked"]] == [("test_processes()", "get_third(Int)")]
            @test contains(answer["error"], r"^a fault in the server: the machine code of get_third\(Int\): .*LLVM: "s)
        end
    end
end

@testset "a late call keeps its arguments, and it needs no signal and no stack of the run" begin
    # `SIG_IGN` is 1, and 11 is the number of `SIGSEGV`. The arguments of `add_all` fill all registers of a call, and more of them are on the stack. `test_end_of_stack`
    # finds the deepest call that the stack has room for, and `get_second` is late at this place.
    input = """
        const LIBC = "libc.so.6"
        @noinline function add_all(a::Int, b::Int, c::Int, d::Int, e::Int, f::Int, g::Int, h::Int, i::Float64, j::Float64, k::Float64, l::Float64, m::Float64, n::Float64, o::Float64, p::Float64, q::Float64)
            whole = a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h
            return Float64(whole) + i + 2.0 * j + 3.0 * k + 4.0 * l + 5.0 * m + 6.0 * n + 7.0 * o + 8.0 * p + 9.0 * q
        end
        function test_without_signal()
            declares(outside_effect)
            ccall((:signal, LIBC), Int, (Int32, Int), Int32(11), 1)
            return add_all(1, 2, 3, 4, 5, 6, 7, 8, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0) == 489.0
        end
        @noinline function get_first()
            return 1
        end
        @noinline function get_second()
            return 1
        end
        @noinline function count_calls(depth::Int, is_first::Bool)::Int
            if depth == 0
                if is_first
                    return get_first()
                end
                return get_second()
            end
            return 0 - count_calls(depth - 1, is_first)
        end
        @noinline function has_room(depth::Int, is_first::Bool)
            try
                return count_calls(depth, is_first) != 0
            catch
                return false
            end
        end
        function test_end_of_stack()
            low = 1
            high = 10000000
            while high - low > 1
                middle = div(low + high, 2)
                if has_room(middle, true)
                    low = middle
                else
                    high = middle
                end
            end
            return low > 1000 && has_room(low, false)
        end
        """
    whole, late = run_both_ways(input; settings = "copy limit=0")
    @test all(answers -> answers[1]["tests"]["passed"] == answers[2]["passed"] == 2, (whole, late))
end

@testset "the steady clock of a test stands still while it waits for a function" begin
    # Both clocks run at the same speed. The wait needs a compile process and LLVM, so the time of the system goes on for longer.
    input = """
        @noinline function get_late(index::Int)
            return index + 1
        end
        function test_clock()
            declares(outside_effect)
            system_start = time()
            start = time_ns()
            value = get_late(1)
            steady = Int(time_ns() - start)
            system = (time() - system_start) * 1.0e9
            return value == 2 && 0 <= steady && 2.0 * Float64(steady) < system
        end
        """
    mktempdir() do folder
        with_new_server(folder; late_code = 0) do send
            @test ask_json(send, "set", "main"; input)["tests"]["passed"] == 1
        end
    end
end

@testset "random programs give the same answers and the same store as with all code before the tests" begin
    counts = compare_late_code(MersenneTwister(7), 5)
    @test counts.different == 0 && counts.uncalled > 0
end
