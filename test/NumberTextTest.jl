# `parse` and `tryparse`: the types that they take, their place in the facts, and the number, the exception or the `nothing` that stock Julia gives for a text.

load_helpers("Example", "InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

const NUMBER_TYPES = ["Int", "UInt8", "Int32", "UInt32", "UInt64", "Int8", "Int16", "UInt16", "Float64", "Float32", "Bool"]

# The bits of a float, which its text can hide.
const FLOAT_BITS = Dict("Float64" => "reinterpret(Int, number)", "Float32" => "reinterpret(Int32, number)")

# For each type, `read_all_<type>` reads each text of a list, with a byte 1 after each one. A line has the bits of the number, or the exception with its message, and
# then what `tryparse` gives.
const NUMBER_PROGRAM = TEXT_FUNCTIONS * join("""
    function read_$type(text::String)::String
        found = tryparse($type, text)
        try
            number = parse($type, text)
            return "\$number \$($(get(FLOAT_BITS, type, "number"))) \$(found === number)"
        catch exception
            if exception isa ArgumentError
                return "ArgumentError \$(exception.msg) \$(found === nothing)"
            elseif exception isa OverflowError
                return "OverflowError \$(exception.msg) \$(found === nothing)"
            end
            rethrow()
        end
    end

    function read_all_$type(texts::String)::String
        lines = UInt8[]
        bytes = UInt8[]
        for index in 1:ncodeunits(texts)
            byte = codeunit(texts, index)
            if byte == 1
                append_text!(lines, read_$type(String(copy(bytes))))
                push!(lines, UInt8(10))
                bytes = UInt8[]
            else
                push!(bytes, byte)
            end
        end
        return String(copy(lines))
    end

    function parse_$type(text::String)::String
        return string(parse($type, text))
    end
    """ for type in NUMBER_TYPES) * """
    function parse_again(text::String)::String
        try
            return string(parse(Int, text))
        catch exception
            throw(exception)
        end
    end
    """

# Each text whose result section 3 of the plan names, the ends of the types, each space of Julia, and texts that the C library reads in its own way.
const NUMBER_TEXTS = [
    "3", "+3", " 3 ", "\t3\n", "00012", "- 3", "0x10", "0b11", "0o17", "", " ", "-", "+", "3x", "1 2", "0x", "0b", "0o", "0x ", "0b2", "0o8", "0xg", "0xFf", "0X1", "-0x80", "--1", "+-1",
    "127", "128", "-128", "-129", "255", "256", "32767", "32768", "-32768", "-32769", "65535", "65536", "2147483647", "2147483648", "-2147483648", "-2147483649", "4294967295", "4294967296",
    "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809", "18446744073709551615", "18446744073709551616", "99999999999999999999x",
    "1e3", " 1e3 ", ".5", "5.", ".", "e5", "1.5x", "1.5f0", "1e999", "-1e999", "1e-999", "4.9e-324", "2e-324", "1e-45", "1e-46", "3.4028235e38", "3.5e38", "inf", "-Infinity", "nan", "-nan", "nan(1)",
    "0x1p3", "0x1.8", "0x1p-1080", "1,5", "1.5 2", "1\v\f\r", "1\0", "\0", "1_000", "\"\$3\\\"", "é", "3é", "3\xff", "\xc0\xa0", "3\u2028", "3\u200b", "3\xe0\x82\xa0", "３", "😀 1",
    "true", "false", " true ", "\tfalse\n", "True", "TRUE", "tru", "truee", "true x", "t", "f", "+1", "1 ", " 1", "01", "2", "0x1", "0x2", "0b0", "1x", "true\0", "\u3000true\ua0", "٣",
    ["$(space)7$space" for space in ("\u85", "\ua0", "\u1680", "\u2000", "\u200a", "\u2029", "\u202f", "\u205f", "\u3000", "\xe0\x80\xa0", "\xf0\x80\x82\xa0")]...]

const NUMBER_SPACES = [" ", "  ", "\t", "\n", "\u85", "\ua0", "\u2003", "\u3000"]
const WRONG_CHARACTERS = ["x", "e", "g", "Z", ".", "-", "+", " ", "_", ",", "\"", "\$", "\\", "\0", "\e", "\x7f", "é", "€", "😀", "\u200b", "\u2028", "\xff", "\xc0", "\xe2\x82", "0x", "9", "99999999"]

"A random text of a number of a type, and in half of the cases with one to three random changes."
function make_random_number_text(random, type)
    if startswith(type, "Float")
        choice = rand(random, 1:6)
        digits = join(rand(random, '0':'9') for _ in 1:rand(random, 1:rand(random, (3, 20, 60))))
        place = rand(random, 0:length(digits))
        text = choice == 1 ? string(reinterpret(Float64, rand(random, UInt64))) : choice == 2 ? string(reinterpret(Float32, rand(random, UInt32))) :
               choice == 3 ? rand(random, ("inf", "Inf", "NaN", "infinity", "0x$(string(rand(random, UInt32); base = 16))p$(rand(random, -1080:1000))")) :
               "$(digits[1:place]).$(digits[place + 1:end])" * (choice == 4 ? "" : "$(rand(random, ("e", "E")))$(rand(random, choice == 5 ? (-5:5) : (-340:320)))")
        text = rand(random, ("", "", "-", "+")) * text
    elseif type == "Bool"
        text = rand(random, ("true", "false", "1", "0", "01", "0x1", "0b0", "2"))
    else
        # Each size of a number comes as often as each other one, and some numbers lie near an end of the type.
        limits = (typemin(getglobal(Base, Symbol(type))), typemax(getglobal(Base, Symbol(type))))
        value = rand(random, Bool) ? BigInt(rand(random, limits)) + rand(random, -2:2) : BigInt(rand(random, UInt128) >>> rand(random, 60:127)) * rand(random, (1, -1))
        base = rand(random, (10, 10, 10, 16, 8, 2))
        sign = value < 0 ? "-" : rand(random, ("", "", "", "+"))
        text = sign * rand(random, ("", "", "", " ")) * (base == 10 ? "" : base == 16 ? "0x" : base == 8 ? "0o" : "0b") * "0"^rand(random, (0, 0, 0, 1, 30)) * string(abs(value); base)
    end
    text = rand(random, ("", "", rand(random, NUMBER_SPACES))) * text * rand(random, ("", "", rand(random, NUMBER_SPACES)))
    if rand(random, Bool)
        for _ in 1:rand(random, 1:3)
            place = rand(random, 0:ncodeunits(text))
            rest = place + (rand(random, Bool) && place < ncodeunits(text))
            text = String([codeunits(text)[1:place]; codeunits(rand(random, (rand(random, WRONG_CHARACTERS), ""))); codeunits(text)[rest + 1:end]])
        end
    end
    return text
end

@testset "the number in a text" begin
    @testset "a call needs a type of numbers and a text" begin
        errors_of(statement) = [(line, message) for (_, line, message) in
                                find_errors(ask_about("function f(text::String, x::Int, y::Union{Nothing,String}, T::DataType)\n $statement\n return x\nend"))]
        for name in ("parse", "tryparse")
            for type in NUMBER_TYPES
                @test (type, errors_of("z = $name($type, text)")) == (type, [])
            end
            for type in ("Char", "String", "T", "Vector{Int}", "x")
                @test (type, errors_of("z = $name($type, text)")) == (type, [(2, "`$name` needs a type of numbers first, such as `$name(Int, x)`")])
            end
            @test only(errors_of("z = $name(Int, x)")) == (2, "$name needs String, x gives Int")
            @test first(only(errors_of("z = $name(Int, y)"))) == 2
            @test_throws "`$name` needs 2 values" errors_of("z = $name(text)")
            @test contains(last(only(errors_of("z = $name(Int, text; base = 16)"))), "needs the group `library/parse.gl` of the library")
            @test_throws "$name is a function of the language" ask_about("function $name(x::Int)\n return x\nend")
        end
        @test errors_of("z = parse(Int, text) + 1") == []
        @test errors_of("z = tryparse(Int, text)\n if z === nothing\n  return 0\n end\n x = z + 1") == []
    end

    @testset "an operation takes the number of `tryparse` without a test, and `nothing` has no method" begin
        program = compile_program("function add_one(text::String)::String\n return string((tryparse(Int, text) + 1)::Int)\nend")
        number, nothing_there = run_calls(program, ["add_one" => "41", "add_one" => "3x"])
        @test (number.outcome, number.text) == (Giulia.passed, "42")
        @test (nothing_there.outcome, nothing_there.exception) == (Giulia.stopped, "MethodError")
    end

    @testset "the facts of a method that reads a number" begin
        program = ask_about("""
            function read_number(text::String)
                return parse(Int, text)
            end
            function read_float(text::String)
                return parse(Float64, text)
            end
            function find_number(text::String)
                return tryparse(Int, text)
            end
            """)
        @test sort(find_thrown_types(program, "read_number(String)")) == ["ArgumentError", "OverflowError"]
        @test find_thrown_types(program, "read_float(String)") == ["ArgumentError"]
        @test find_thrown_types(program, "find_number(String)") == []
        declared(name, facts...) = [message for (_, _, message) in find_errors(ask_about("function f(text::String)\n $(join("declares($fact)\n " for fact in facts))return $name(Int, text)\nend"))]
        @test declared("parse", "no_outside_effect", "same_result", "makes_nothing") == []
        @test declared("tryparse", "no_outside_effect", "same_result", "throws_nothing") == []
        # The number gets a box, because the place of the result can also hold `nothing`.
        @test only(declared("tryparse", "makes_nothing")) |> contains("puts a value of the type `Int` into a box")
        @test find_errors(ask_about("function f(text::String)\n requires(tryparse(Int, text) !== nothing)\n return parse(Int, text)\nend")) == []
    end

    @testset "each text gives the number, the exception and the `nothing` of stock Julia" begin
        random = MersenneTwister(20261223)
        program, program_module = compile_program(NUMBER_PROGRAM), define_in_julia(NUMBER_PROGRAM)
        texts = Dict(type => [NUMBER_TEXTS; [make_random_number_text(random, type) for _ in 1:10_000]] for type in NUMBER_TYPES)
        calls = ["read_all_$type" => join(text * "\x01" for text in texts[type]) for type in NUMBER_TYPES]
        for (type, call, result) in zip(NUMBER_TYPES, calls, run_calls(program, calls))
            _, expected, _ = run_in_julia(program_module, call...)
            @test (type, result.outcome) == (type, Giulia.passed)
            rows = collect(zip(texts[type], split(result.text, '\n'), split(expected, '\n')))
            @test (type, length(rows), first([row for row in rows if !isequal(row[2], row[3])], 3)) == (type, length(texts[type]), [])
            # Each kind of an end is there. In a small type, most numbers are too large.
            wrong = count(row -> contains(row[3], "Error "), rows)
            @test (type, 0.3 < wrong / length(rows) < 0.9) == (type, true)
            messages = startswith(type, "Float") ? ["cannot parse"] : type == "Bool" ? ["input string is empty", "only contains whitespace", "invalid Bool representation"] :
                       ["input string is empty", "premature end", "invalid base 10", "invalid base 16", "extra characters", "overflow parsing"]
            @test (type, filter(message -> !any(row -> contains(row[3], message), rows), messages)) == (type, [])
        end
    end

    @testset "without a `catch`, the message is the reason, also after a second throw" begin
        program = compile_program(NUMBER_PROGRAM)
        for name in ("parse_Int", "parse_again"), (text, exception, message) in (("3x", "ArgumentError", "invalid base 10 digit 'x' in \"3x\""), ("", "ArgumentError", "input string is empty or only contains whitespace"),
                                                                                  ("9223372036854775808", "OverflowError", "overflow parsing \"9223372036854775808\""))
            result = only(run_calls(program, [name => text]))
            @test (name, result.outcome, result.exception, result.text) == (name, Giulia.stopped, exception, message)
        end
        result = only(run_calls(program, ["parse_Float32" => "1.5x"]))
        @test (result.exception, result.text) == ("ArgumentError", "cannot parse \"1.5x\" as Float32")
        # The message has the whole text.
        long = "1"^100_000
        @test only(run_calls(program, ["parse_Int" => long])).text == "overflow parsing \"$long\""
    end

    @testset "the towers of Hanoi are the program of stock Julia, line by line" begin
        text = read(joinpath(@__DIR__, "..", "example", "hanoi.gl"), String)
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_json(send, "set", "main"; input = text)["errors"] == []
                path, source = joinpath(folder, "hanoi"), joinpath(folder, "hanoi.jl")
                @test first(send("build", "main", "solve_hanoi(Vector{String})", path)) == 0
                write(source, text * "foreach(count -> solve_hanoi([string(count)]), 1:10)\n")
                expected = read(`$(Base.julia_cmd()) --startup-file=no -O0 --compile=min $source`, String)
                @test join(read(`$path $count`, String) for count in 1:10) == expected && count(==('\n'), expected) == sum(2^count - 1 for count in 1:10)
                errors = IOBuffer()
                process = run(pipeline(ignorestatus(`$path 3x`); stdout = devnull, stderr = errors))
                @test process.exitcode == 1 && startswith(String(take!(errors)), "hanoi: invalid base 10 digit 'x' in \"3x\"\n")
            end
        end
    end
end
