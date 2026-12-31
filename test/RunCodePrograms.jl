# A program that gets texts of code while it runs, and runs each one with `run_code`. It takes the function from the branch `giulia-compiler`, whose names do not meet the names of the program.

load_helpers("NewServerUse")

"Definitions that mean the same in both languages."
const RUN_CODE_THINGS = """
    struct Point{T}
        x::T
        y::T
    end

    struct Hidden{T}
        value::T
    end

    primitive type Shade 16 end

    primitive type Stamp{T} 64 end

    function make_shade(number::Int)
        return reinterpret(Shade, UInt16(number))
    end

    # The type of the result is one that only the run makes, when the type of the value is one.
    function hide(value::T) where {T}
        return Hidden{T}(value)
    end

    function double(x)
        return x * 2
    end

    function point_of(deep)
        return deep.value.value
    end

    function ignore(x)
        return
    end

    function make_scale(factor)
        return x -> x * factor
    end

    function greet(name::String)
        println("hello ", name)
    end

    function sum_with(f, count::Int)
        total = 0.0
        for index in 1:count
            total = total + f(index)
        end
        return total
    end

    function apply_all(f, items)
        found = Any[]
        for item in items
            push!(found, f(item))
        end
        return found
    end

    # A call changes the list, so the list shows how often the code calls it.
    function next_number(numbers::Vector{Int})
        push!(numbers, length(numbers) + 1)
        return length(numbers)
    end

    function next_index(numbers::Vector{Int})
        return 1 + rem(next_number(numbers), 2)
    end

    # A loop without an end that no new code compiles.
    function count_up(place::Point{Int})
        total = place.x
        while true
            total = total + 1
        end
    end

    # The recursions fill the stack. No code of the program calls them, so their machine code comes while the program runs.
    function call_deep(left::Int)::Int
        if left < 1
            return end_deep(-left)
        end
        return call_deep(left - 1) + call_deep(-1)
    end

    function end_deep(left::Int)::Int
        if left < 1
            return 1
        end
        return end_deep(left - 1) + end_deep(left - 2)
    end

    # The same two functions with other names, so the first call of `end_late` can come at each depth.
    function call_late(left::Int)::Int
        if left < 1
            return end_late(-left)
        end
        return call_late(left - 1) + call_late(-1)
    end

    function end_late(left::Int)::Int
        if left < 1
            return 1
        end
        return end_late(left - 1) + end_late(left - 2)
    end

    function fits_stack(left::Int)
        try
            call_deep(left)
            return true
        catch
            return false
        end
    end

    # Calls `end_late` for the first time when no function of the run process has enough stack, at ten depths down to the last bytes. Gives how many of these calls throw.
    function count_full_stacks()
        low = 0
        high = 1000000
        while high - low > 1
            middle = (low + high) ÷ 2
            if fits_stack(middle)
                low = middle
            else
                high = middle
            end
        end
        count = 0
        for place in 0:9
            try
                call_late(low - place)
            catch exception
                if exception isa StackOverflowError
                    count = count + 1
                end
            end
        end
        return count
    end

    const LIMIT = 40

    # The compiler has a struct and a function with these names too.
    struct Node
        name::String
    end

    function get_text(node::Node, count::Int)
        return string(node.name, count)
    end
    """

const GIVEN_NAMES = """(; rho = 0.8, small = 1.5f0, count = 3, byte = UInt8(200), name = "pipe", letter = 'é', flag = true, kind = :round, nil = nothing, T = Int, point = Point{Int}(1, 2),
    deep = hide(hide(Point{Float64}(1.5, 2.0))), list = [1.5, 2.5], mixed = Any[1, "b", 'c'], pair = (1, "b"), named = (; size = 2, tag = "x"), triple = double, closure = x -> x + 1, value = Val(3), pi = 3,
    LIMIT2 = 1, given_values = 7, shout = x -> println("<", x, ">"), scale = make_scale(3), functions = Any[double, ignore], throw_text = () -> error("own"), numbers = Int[],
    print = x -> println("[", x, "]"), sleep = x -> x * 2, length = 5, tools = (; double, greet),
    make = Point{Int}, say = greet, Family = Point, Maybe = Union{Int,Nothing}, Row = @NamedTuple{size::Int}, hidden_type = typeof(hide(Point{Float64}(1.5, 2.0))), shade = make_shade(5))"""

"""
A program that reads texts, each with a byte 4 behind it, and writes for each one what it gives, or the type of the exception and its text. A text with a byte 5 at its start is one of Julia,
and `convert_julia_code` gives its code.
"""
const RUN_CODE_PROGRAM = """
    $RUN_CODE_THINGS
    # The value of `list[end] += 1` needs this method, which the library has.
    function Base.lastindex(items::Vector{T})::Int where {T}
        return length(items)
    end

    function read_next_text()
        bytes = UInt8[]
        byte = compiler_make_bytes(1)
        while compiler_read_bytes!(0, byte, 1, 1) == 1 && byte[1] != 4
            push!(bytes, byte[1])
        end
        return compiler_make_text(bytes)
    end

    function describe_exception(exception::Any)
        io = IOBuffer()
        showerror(io, exception)
        return string("! ", nameof(typeof(exception)), " ", String(Base.take!(io)))
    end

    function answer_text(text::String, names::NamedTuple)
        if text == "forget"
            compiler_forget_program!(compiler_get_new_code())
            return "forgotten"
        end
        try
            if ncodeunits(text) > 0 && compiler_get_byte(text, 1) == 5
                return repr(run_code(convert_julia_code(parse_written_code(compiler_get_text_part(text, 2, ncodeunits(text)))), names))
            end
            return repr(run_code(parse_code(text), names))
        catch exception
            return describe_exception(exception)
        end
    end

    function answer_texts()
        names = $GIVEN_NAMES
        while true
            text = read_next_text()
            if text == ""
                return
            elseif text == "lists"
                println(repr(run_code(parse_code("a - b"), [:b, :a, :unused], Any[1, 3.5, "c"])), " ", repr(run_code(5)), " ", repr(run_code(parse_code("run_code(6)"))))
                f = run_code(parse_code("G -> G * sqrt(2 * G)"))
                println(f(0.5), " ", repr(run_code(parse_code("f(2) + f(0.5)"), (; f))))
                try
                    run_code(parse_written_code("1 < 2 < 3"))
                catch exception
                    println(describe_exception(exception))
                end
            elseif text == "arena"
                sum = run_in_arena(() -> run_code(parse_code("count + 1"), (; count = 3)))
                items = run_in_arena(() -> run_code(parse_code("[hide(string(count, name)), 2]"), names))::Vector{Any}
                println(repr(sum), " ", repr(items))
            elseif text == "hook"
                for code in ["while true\\n    x = 1\\nend", "try\\n    count_up(place)\\nfinally\\n    println(name)\\nend", "begin\\n    count = 0\\n    while count < 10\\n        count = count + 1\\n    end\\n    count\\nend"]
                    calls = Any[]
                    hook = () -> begin
                        push!(calls, 1)
                        if length(calls) == 4
                            throw(InterruptException())
                        end
                    end
                    try
                        println(repr(run_code(parse_code(code), (; name = "end", place = Point{Int}(1, 2)); hook)), " ", length(calls) < 4)
                    catch exception
                        println(describe_exception(exception), " ", length(calls))
                    end
                end
            else
                println(answer_text(text, names))
            end
            print("\\x04")
            ccall((:fflush, COMPILER_LIBC), Int32, (Int,), 0)
        end
    end
    """

"""
Make the program of `RUN_CODE_PROGRAM` in a new store and start it. `check` gets a function that sends a text to the program and gives its answer, a function that sends a command to the
server, and the path of the executable. The program ends after `check`.
"""
function with_run_code_program(check)
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        mkdir(store)
        # Only the server searches less often. The program with the new code has the settings of the tests.
        with_new_server(store; search_each = get_search_of_large_server()) do send
            code, answer = send("set", "main"; input = RUN_CODE_PROGRAM, limit = 120)
            @test code == 0 && contains(answer, "there is no function or struct run_code; `giulia merge giulia-compiler <branch> --only run_code parse_code showerror --with-used` brings it into a branch")
            code, answer = send("merge", "giulia-compiler", "main", "--only", "run_code", "parse_code", "parse_written_code", "convert_julia_code", "showerror", "--with-used"; limit = 120)
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            code == 0 || (println(answer); return)
            # `ParseCodeTest` checks the same number in the branch `giulia-parser`. So a program can take things from both branches.
            @test read_struct_number(store, find_branch_program(send, "giulia-compiler"), "Code") == "~mpczwxw0sc"
            code, answer = send("build", "main", "answer_texts()", path; limit = 120)
            @test code == 0
            code == 0 || (println(answer); return)

            program = open(`$path`, "r+")
            ask(text) = (write(program, text, '\x04'); flush(program); chop(with_time_limit(() -> readuntil(program, '\x04'; keep = true), program)))
            # Each later text uses the compiler that this one starts, after the end of the arena.
            @testset "the compiler can start in an arena" begin
                @test ask("arena") == "4 Any[Hidden{String}(\"3pipe\"), 2]\n"
            end
            check(ask, send, path)
            close(program)
        end
    end
end
