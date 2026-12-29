# `run_code` runs a `Code` in the process of a program: each text gives what stock Julia gives, an error leaves the program in work, and a `collect` of the store does not hurt a program that runs.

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

    # The type of the result is one that only the run makes, when the type of the value is one.
    function hide(value::T) where {T}
        return Hidden{T}(value)
    end

    function double(x)
        return x * 2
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

    const LIMIT = 40
    """

const GIVEN_NAMES = """(; rho = 0.8, small = 1.5f0, count = 3, byte = UInt8(200), name = "pipe", letter = 'é', flag = true, kind = :round, nil = nothing, T = Int, point = Point{Int}(1, 2),
    deep = hide(hide(Point{Float64}(1.5, 2.0))), list = [1.5, 2.5], mixed = Any[1, "b", 'c'], pair = (1, "b"), named = (; size = 2, tag = "x"), triple = double, closure = x -> x + 1, value = Val(3), pi = 3,
    LIMIT2 = 1, given_values = 7)"""

"A program that reads texts, each with a byte 4 behind it, and writes for each one what it gives, or the type of the exception and its text."
const RUN_CODE_PROGRAM = join(("# group $path\n" * read(joinpath(dirname(@__DIR__), path), String)
                               for path in [readlines(joinpath(dirname(@__DIR__), "server", "groups")); "parser/" .* ["Code.gl", "CodeWriter.gl", "NewCode.gl", "RunCode.gl"]]), "\n") * """

    # group main.gl
    $RUN_CODE_THINGS
    function read_next_text()
        bytes = UInt8[]
        byte = make_bytes(1)
        while read_bytes!(0, byte, 1, 1) == 1 && byte[1] != 4
            push!(bytes, byte[1])
        end
        return make_text(bytes)
    end

    function describe_exception(exception::Any)
        io = IOBuffer()
        showerror(io, exception)
        return combine_texts(["! ", string(nameof(typeof(exception))), " ", String(Base.take!(io))])
    end

    function answer_text(text::String, names::NamedTuple)
        if text == "forget"
            forget_program!(get_new_code())
            return "forgotten"
        end
        try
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
            else
                println(answer_text(text, names))
            end
            print("\\x04")
            ccall((:fflush, LIBC), Int32, (Int,), 0)
        end
    end
    """

module RunCodeInJulia end
include_string(RunCodeInJulia, RUN_CODE_THINGS)
Core.eval(RunCodeInJulia, :(const GIVEN = $(Meta.parse(GIVEN_NAMES))))

"What stock Julia gives for a text, with the output of the text before it."
function run_in_julia(text)
    names = keys(RunCodeInJulia.GIVEN)
    code = Expr(:let, Expr(:block, (:($name = GIVEN.$name) for name in names)...), Meta.parse(text))
    mktemp() do path, file
        value = redirect_stdout(() -> repr(Core.eval(RunCodeInJulia, code); context = :module => RunCodeInJulia), file)
        close(file)
        return read(path, String) * value * "\n"
    end
end

"Texts whose value is that of stock Julia."
const SAME_TEXTS = ["rho * 2", "1000.0 * rho / 12", "count * rho / (1 - (1 + rho)^(-count))", "sqrt(rho)", "1 + 1", "name", "count", "letter", "kind", "nil", "T", "small + byte", "pi * 2", "LIMIT + 2", "LIMIT2 + LIMIT",
    "double(rho)", "triple(rho)", "closure(3)", "point.x + point.y", "deep.value.value.x", "hide(deep).value.value.value.y", "Point{Int}(3, 4)", "sum_with(x -> x * rho, 3)", "greet(name)", "println(count)", "x = 5",
    "begin\n    x = 5\n    x * count\nend", "if count > 5\n    \"large\"\nelse\n    \"small\"\nend", "if count > 5\n    \"large\"\nend", "if count > 1\n    \"large\"\nend", "if count > 1\n    println(count)\nelse\n    count + 1\nend",
    "for i in 1:3\n    println(i)\nend", "while true\n    x = 1\n    break\nend", "try\n    error(\"no\")\ncatch e\n    e.msg\nend", "try\n    count\nfinally\n    println(name)\nend", "(count, name)", "(; count, b = 2)", "[1, 2, count]",
    "nil === nothing", "list[2]", "list[end]", "mixed[2]", "mixed[1] = 7", "point === Point{Int}(1, 2)", ":size", "count > 1 && count < 4", "flag || error(\"no\")", "flag && println(name)", "flag && name", "count > 5 && name", "\"count is \$count\"", "pair[2]", "named.size", "value", "given_values + 1",
    "(a, b) = (1, 2)", "begin\n    greet(name)\n    greet(\"b\")\nend", "typeof(rho)", "point isa Point{Int}", "'a'", "-count", "x -> x"]

"Texts that throw an exception, and what the program says about it."
const WRONG_TEXTS = ["foo + 1" => "! UndefVarError UndefVarError: `foo` not defined", "foo(count)" => "! UndefVarError UndefVarError: `foo` not defined",
    "count + \"a\"" => "! CodeException CodeException(1, \"`+` needs two numbers, it gets Int and String\")", "count(4)" => "! CodeException CodeException(1, \"a call needs a function, count gives Int\")",
    "1 + println(count)" => "! CodeException CodeException(1, \"`println(count)`: this call gives no value\")", "error(\"no\")" => "! ErrorException no", "!flag || error(\"no\")" => "! ErrorException no", "x::Int = 3" => "! CodeException CodeException(1, \"a variable of the instance has the type of its last value, so write no type here\")", "mixed[9]" => "! BoundsError ",
    "greet(count)" => "! CodeException CodeException(1, \"there is no greet(Int); greet exists as greet(String)\")",
    "function f(x)\n    return x\nend" => "! CodeException CodeException(1, \"`run_code` can not run a definition, and this code has a `function`\")",
    "begin\n    const A = 1\n    A\nend" => "! CodeException CodeException(1, \"`run_code` can not run a definition, and this code has a `const`\")"]

@testset "run_code" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        mkdir(store)
        with_new_server(store) do send
            code, answer = send("set", "main"; input = RUN_CODE_PROGRAM, limit = 120)
            @test code == 0
            code == 0 || (println(last(split(answer, "\"errors\""))); return)
            code, answer = send("build", "main", "answer_texts()", path; limit = 120)
            @test code == 0
            code == 0 || (println(answer); return)

            program = open(`$path`, "r+")
            ask(text) = (write(program, text, '\x04'); flush(program); chop(with_time_limit(() -> readuntil(program, '\x04'; keep = true), program)))
            @testset "a text gives what stock Julia gives" begin
                for text in SAME_TEXTS
                    text == "x -> x" && continue
                    @test (text, ask(text)) == (text, run_in_julia(text))
                end
                @test startswith(ask("x -> x"), "closure ")
            end
            @testset "a text with an error leaves the program in work" begin
                for (text, start) in WRONG_TEXTS
                    @test startswith(ask(text), start) || (println(text, "\n", ask(text)); false)
                    @test ask("count + 1") == "4\n"
                end
            end
            @testset "the names can come in a list, and a value of one code can go into another one" begin
                @test ask("lists") == "2.5 5 6\n0.5 $(repr(2 * sqrt(4) + 0.5))\n"
            end
            @testset "the compiler can forget the program, and the store can change" begin
                @test ask("forget") == "forgotten\n" && ask("hide(deep).value.value.value.x + LIMIT") == "41.5\n" && ask("closure(4)") == "5\n"
                @test first(send("set", "main"; input = "const LIMIT = 50")) == 0
                @test first(send("collect")) == 0
                @test ask("LIMIT + 3") == "43\n" && ask("sum_with(x -> double(x), 4)") == "20.0\n"
            end
            close(program)
        end
    end
end
