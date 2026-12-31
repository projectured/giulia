# The key `:compact` of an output: a float then has at most 6 digits. Stock Julia runs each program too, and gives the same texts.

load_helpers("LibraryCalls")

# The rule for the last digit of a short float has two repairs in Julia 1.14.0-rc2 (pull requests 65637 and 65657 of Julia). An older Julia gets them, so that each Julia gives the texts of the newest one.
sprint(print, 8.022725e16; context = :compact => true) == "8.02272e16" || let text = read(joinpath(Sys.BINDIR, Base.DATAROOTDIR, "julia", "base", "ryu", "shortest.jl"), String)
    repairs = ["((v % UInt32) -% 5 *% div(v, 5)) == 0" => "v % 5 == 0", "a_mod10 != 0 && (maxsignif === nothing || b < maxsignif)" => "a_mod10 != 0",
               "if maxsignif !== nothing && b > maxsignif\n            # reduce" => "if maxsignif !== nothing && b > maxsignif\n            b_allzero &= b_lastdigit == 0\n            # reduce"]
    Base.include_string(Base.Ryu, replace(text, repairs...))
end

const COMPACT_TYPES = """
    struct Point
        x::Float64
        y::Float32
    end

    mutable struct Reading
        value::Any
        limit::Union{Nothing,Float64}
        others::Vector{Float32}
    end

    # Its print asks for the key.
    struct Angle
        degrees::Float64
    end

    function Base.show(io::IO, angle::Angle)
        if Base.get(io, :compact, false)::Bool
            print(io, angle.degrees, " deg")
        else
            print(io, angle.degrees, " degrees")
        end
    end

    # Its print sets the key for one part, and writes the other as it finds it.
    struct Pair3
        short::Float64
        full::Float64
    end

    function Base.show(io::IO, pair::Pair3)
        print(io, "<", pair.short, "|")
        print(IOContext(io, :compact => true), pair.short, ' ', pair)
        print(IOContext(io, :compact => false), "|", pair.full, ">")
    end

    # A text with a `\$` has no output, so its numbers have all their digits.
    struct Label
        size::Float32
    end

    function Base.print(io::IO, label::Label)
        print(io, "\$(label.size)", string(label.size), repr(label.size), label.size)
    end

    function hide(value::Any)::Any
        return value
    end

    function hide_output(io::IO)::IO
        return io
    end

    function show_float(io::IO, value::Float64)
        show(io, value)
    end

    function show_float(io::IO, value::Float32)
        show(io, value)
    end

    function show_general(io::I, value::T) where {I<:IO, T}
        show(io, value)
        print(io, value, value)
    end
    """

# The values whose prints the test compares.
const COMPACT_VALUES = [
    "1.23456789", "1.23456789f0", "0.1", "0.1f0", "1.0", "1.0f0", "1.0e10", "1.0f10", "-0.0", "-0.0f0", "NaN", "NaN32", "Inf", "-Inf32", "123456.0", "123456.7", "999999.4", "999999.5", "999999.5f0",
    "1234567.0", "9.9999949e-5", "9.999995e-5", "0.00012345678", "5.0e-324", "1.7976931348623157e308", "1.0f-45", "3.4028235f38", "123456789", "true", "'a'", "\"1.23456789\"", ":name", "nothing",
    "Point(1.23456789, 9.87654321f0)", "Reading(1.23456789, 9.87654321, [1.23456789f0])", "Reading(9.87654321f0, nothing, Float32[])", "Angle(1.23456789)", "[Angle(1.23456789)]", "Label(1.23456789f0)",
    "[1.23456789, 2.0]", "[1.23456789f0, 2.0f0]", "Any[1.23456789, 9.87654321f0, 1, nothing]", "Union{Nothing,Float32}[1.23456789f0, nothing]", "Union{Float64,Float32}[1.23456789f0, 1.23456789]",
    "[[1.23456789], [2.5]]", "[Point(1.23456789, 2.0f0)]", "(1.23456789, 9.87654321f0)", "(1.23456789,)", "(a = 1.23456789, b = [9.87654321f0])", "collect_floats(25)",
    "Any[collect_floats(3), 1.23456789]"]

# Those whose types the library has.
const LIBRARY_VALUES = ["1.23456789 => 9.87654321f0", "[1.23456789 => 1]", "Any[1.23456789 => 1]", "Dict(1.23456789 => 9.87654321f0)", "Set([1.23456789])", "1.23456789:0.5:3.3", "view([1.23456789, 2.0], 1:1)",
                        "make_table([1.23456789, 2.0, 9.999995, 1.0e10])", "make_table([1.23456789f0, 2.0f0, 3.0f0, 1.0f10])", "make_table(Any[1.23456789, 1.23456789f0, 1, \"a\"])"]
# The language has no form such as `[1.5 2.5; 3.5 4.5]` yet, so a function makes the matrix.
const MAKE_TABLE = """
    function make_table(items::Vector{T})::Matrix{T} where {T}
        table = Matrix{T}(undef, 2, 2)
        for place in 1:4
            table[place] = items[place]
        end
        return table
    end
    """
const COMPACT_LIBRARY = CALL_LIBRARY * read_groups("fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl", "trigonometry.gl", "floatrange.gl") * "\n"

"The types above, and for each value a function that prints it in each way."
make_compact_program(values) = string(COMPACT_TYPES, """

    function collect_floats(count::Int)::Vector{Float64}
        floats = Float64[]
        for number in 1:count
            push!(floats, number / 7)
        end
        return floats
    end

    """, (string("""
    function run_""", index, """(text::String)::String
        value = """, value, """

        io = IOBuffer()
        short = IOContext(io, :compact => true)
        print(short, value)
        println(short, " ", value, 1.23456789, ' ', 1.23456789f0)
        show(short, value)
        show(short, hide(value))
        print(short, hide(value), hide(value))
        full = IOContext(short, :compact => false)
        print(full, value)
        show(full, hide(value))
        show(IOContext(io, :limit => true), value)
        output = hide_output(IOContext(io, :limit => true, :compact => true))
        print(output, value, "\\n", hide(value))
        show(output, value)
        show_general(output, value)
        show_general(io, value)
        return string(String(Base.take!(io)), repr(value; context = short), repr(hide(value); context = IOContext(io, :compact => true)), "\\n", value, repr(value))
    end

    """) for (index, value) in enumerate(values))...)

# Prints random floats: each count of bits, and numbers near the places where the count of the digits or the form changes.
const RANDOM_FLOATS = string(COMPACT_TYPES, """

    function mix(state::UInt64)::UInt64
        state = xor(state, state << 13)
        state = xor(state, state >> 7)
        return xor(state, state << 17)
    end

    function run(text::String)::String
        state = parse(UInt64, text)
        io = IOBuffer()
        short = IOContext(io, :compact => true)
        for number in 1:2000
            state = mix(state)
            large = reinterpret(Float64, state)
            small = reinterpret(Float32, UInt32(state >> 32))
            print(short, large, ' ', small, ' ')
            show_float(short, large)
            show_float(short, small)
            println(io)
            # A number with few digits, and its neighbour.
            power = 10.0 ^ (Int(state % 14) - 6)
            large = Float64(state % 10000001) * power
            print(short, large, ' ', reinterpret(Float64, reinterpret(Int, large) + 1), ' ', Float32(large), ' ')
            show_float(short, reinterpret(Float32, reinterpret(Int32, Float32(large)) + Int32(1)))
            println(io)
        end
        return String(Base.take!(io))
    end
    """)

"The calls of a program whose text is another one in stock Julia, with both texts of the first ones. With `is_direct`, the program is
compiled as an executable compiles it."
function list_different(program, calls; library = "", rounds = (false, true))
    different = String[]
    for is_direct in rounds
        differences = find_differences(compile_program(library * program; is_direct), program, calls; is_interpreted = true)
        foreach(((call, expected, result),) -> println(call, "\n", expected[2], "\n---- the language gives ", result.outcome, " ", result.exception, "\n", result.text), first(differences, 5))
        append!(different, (first(call) for (call, _, _) in differences))
    end
    return different
end

@testset "the key :compact" begin
    @testset "each kind of value passes the key on to its floats" begin
        @test list_different(make_compact_program(COMPACT_VALUES), ["run_$index" => "" for index in eachindex(COMPACT_VALUES)]) == []
    end

    @testset "each struct of the library passes the key on" begin
        @test list_different(MAKE_TABLE * make_compact_program(LIBRARY_VALUES), ["run_$index" => "" for index in eachindex(LIBRARY_VALUES)]; library = COMPACT_LIBRARY, rounds = (false,)) == []
    end

    @testset "only the digits that go away decide the last digit" begin
        program = """
            function run(text::String)::String
                io = IOBuffer()
                short = IOContext(io, :compact => true)
                print(short, 8.022725e16, ' ', 1.7562091489257724e16, ' ', 6.0325976f7, ' ', 6.0326056f7, ' ')
                show(short, 9.434266f9)
                return String(Base.take!(io))
            end
            """
        for is_direct in (false, true)
            @test only(run_calls(compile_program(program; is_direct), ["run" => ""])).text == "8.02272e16 1.75621e16 6.0326e7 6.03261e7 9.43427f9"
        end
    end

    @testset "the text of a random float is that of Julia" begin
        @test list_different(RANDOM_FLOATS, ["run" => string(seed) for seed in (1, 987654321, 0x123456789abcdef0)]) == []
    end
end
