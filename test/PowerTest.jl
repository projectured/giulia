# `x ^ y` with a float as the exponent, `log10(x)` and `exp10(x)`, which the library has: its tables are those of Julia, and random results have the bits of stock Julia.
#
# Stock Julia joins each `muladd` of its power and of `exp10` into one operation on a processor that has it (FMA), and gives other bits for about one power of a million on another
# processor. The library has the bits of the first kind on each processor.

load_helpers("NumberComparison")

"The digits of 64 bits in a table of the library: 13 digits of 5 bits each, from `0` to `O`."
write_table_bits(bits::UInt64) = join('0' + ((bits >> 5place) & 31) for place in 12:-1:0)

"The text of a constant of the library."
read_table(name) = match(Regex("const $name = \"([^\"]*)\""), NUMBER_LIBRARY)[1]

@testset "the tables are those of Julia" begin
    # Each table is one long text in `library/library/power.gl`. This test gives the text for another version of Julia.
    @test read_table("LOG_TABLE") == join(write_table_bits(entry) * write_table_bits(reinterpret(UInt64, rest)) for (entry, rest) in Base.Math.t_log_table_compact)
    @test read_table("EXP_TABLE") == join(write_table_bits(entry) for entry in Base.Math.J_TABLE)
    @test read_table("LOG_STEP_TABLE") == join(write_table_bits(reinterpret(UInt64, value)) for pair in Base.Math.t_log_Float64 for value in pair)
end

# Two random whole numbers of 64 bits become a base and an exponent of a kind.
const HARD_LIST = write_float_list(HARD_FLOATS)
const POWER_BODIES = [
    "two hard values" => "values = $HARD_LIST\nreturn values[Int(reinterpret(UInt64, a) % UInt64($(length(HARD_FLOATS)))) + 1] ^ values[Int(reinterpret(UInt64, b) % UInt64($(length(HARD_FLOATS)))) + 1]",
    "the values of colours" => "return (Float64(a) / 1.8446744073709552e19 + 0.5) ^ (Float64(b) / 1.8446744073709552e18)",
    "a base near 1" => "return (1.0 + Float64(a >> (b & 31)) / 9.223372036854775808e18) ^ (Float64(b) / 1.0e12)",
    "a small base" => "return reinterpret(Float64, reinterpret(UInt64, a) >>> (12 + (b & 31))) ^ (Float64(b) / 4.0e18)",
    "a result near the limits" => """
        power = (a & 31) + 1
        x = reinterpret(Float64, reinterpret(UInt64, 1023 + power) << 52 | (reinterpret(UInt64, a) >>> 22))
        near = Float64(b >> 8) / 3.6028797018963968e16
        if b & 1 == 0
            return x ^ ((1024.0 + near) / Float64(power))
        end
        return x ^ ((-1048.0 + 30.0 * near) / Float64(power))""",
    "a negative base with a whole exponent" => "return (Float64(a) / 1.0e18) ^ Float64(b >> 40)",
    "`fma`" => "return fma(reinterpret(Float64, a), 1.0 / 3.0, reinterpret(Float64, xor(a, b >>> 12)))"]

@testset "random powers have the bits of stock Julia" begin
    cases = [NumberCase(["Int", "Int"], body; result_type = "Float64") for (_, body) in POWER_BODIES]
    differences = compare_numbers(cases, 20261226, 50_000)
    foreach(println, differences)
    @test isempty(differences)
end

const SQUARE_PROGRAM = NUMBER_LIBRARY * """

    function raise(x::Float64, n::Int)::Float64
        return x ^ n
    end
    function raise(x::Float64, y::Float64)::Float64
        return x ^ y
    end
    function raise(x::Float32, n::Int)::Float32
        return x ^ n
    end
    function hide(value)::Any
        return value
    end
    function raise_open(x::Float64, n::Int)::Any
        return hide(x) ^ hide(n)
    end
    function raise_choice(x::Float64, y::Union{Int,Float64})::Float64
        return x ^ y
    end
    function is_same(x, y)::Bool
        return x === y
    end
    function compare_squares(text::String)
        # The squares of these numbers go from below the smallest number to 4.0e-292. Behind that, the error of a square is a number that a float has.
        start = reinterpret(Int, 2.0e-162)
        step = (reinterpret(Int, 2.0e-146) - start) ÷ 20_000
        counts = [0, 0, 0, 0, 0, 0]
        for index in 0:19_999
            x = reinterpret(Float64, start + index * step)
            square = x * x
            with_error = square + fma(x, x, -square)
            single = reinterpret(Float32, Int32(400_000_000 + index * 9_000))
            counts[1] = counts[1] + Int(!is_same(raise(x, 2), square))
            counts[2] = counts[2] + Int(!is_same(raise_open(x, 2), square))
            counts[3] = counts[3] + Int(!is_same(raise(x, 2.0), with_error))
            counts[4] = counts[4] + Int(!is_same(raise_choice(x, 2.0), with_error))
            counts[5] = counts[5] + Int(!is_same(raise(single, 2), single * single))
            counts[6] = counts[6] + Int(is_same(square, with_error))
        end
        x = 2.6883278043121747e-154
        return string(counts, " ", raise(x, 2), " ", raise_open(x, 2), " ", raise(x, 2.0), " ", raise(-1.3e200, 2), " ", raise(-1.3e200, 2.0), " ", raise(NaN, 2.0), " ", raise(-0.0, 1), " ", raise(-0.0, 2.0))
    end
    """

@testset "a square near the smallest numbers: `x ^ 2` is `x * x`, and `x ^ 2.0` has the error of the product" begin
    # These are the bits of Julia 1.14.0. An older Julia gives `x ^ 2` the error too when only the run knows the 2, so the test does not ask it.
    answer = only(run_calls(compile_program(SQUARE_PROGRAM), ["compare_squares" => ""]))
    @test answer.text == "[0, 0, 0, 0, 0, 19894] 7.227106383437918e-308 7.227106383437918e-308 7.227106383437919e-308 Inf Inf NaN -0.0 0.0"
end

const LOGARITHM_BODIES = [
    "a hard value" => "values = $HARD_LIST\nreturn FUNCTION(values[Int(reinterpret(UInt64, a) % UInt64($(length(HARD_FLOATS)))) + 1])",
    "any bits" => "return FUNCTION(reinterpret(Float64, a))",
    "a positive number of any size" => "return FUNCTION(reinterpret(Float64, reinterpret(UInt64, a) >>> 1))",
    "a number near 1" => "return FUNCTION(1.0 + Float64(a) / 9.2e19)",
    "a number near an end of the special case of `log10`" => "ends = [0.9394130628134757, 1.0644944589178595]\nreturn FUNCTION(reinterpret(Float64, reinterpret(Int, ends[(a & 1) + 1]) + b % 1000))",
    "a small number" => "return FUNCTION(reinterpret(Float64, reinterpret(UInt64, a) >>> (12 + (b & 31))))",
    "a power of 10 and its neighbours" => "return FUNCTION(reinterpret(Float64, reinterpret(Int, 10.0 ^ (a % 308)) + b % 3))",
    "each exponent of a result" => "return FUNCTION(Float64(a) / 9.223372036854775808e18 * 330.0)",
    "an exponent near a limit" => "limits = [308.25471555991675, -323.60724533877976, -307.6526555685887, 0.0]\nreturn FUNCTION(limits[(a & 3) + 1] + Float64(b) / 9.0e21)",
    "a whole number" => "return FUNCTION(a >> (b & 63))",
    "a small whole number" => "return FUNCTION(a % 400)"]

@testset "random logarithms and powers of 10 have the bits of stock Julia" begin
    cases = [NumberCase(["Int", "Int"], replace(body, "FUNCTION" => name); result_type = "Float64") for name in ("log10", "exp10") for (_, body) in LOGARITHM_BODIES]
    differences = compare_numbers(cases, 20261226, 50_000)
    foreach(println, differences)
    @test isempty(differences)
end

@testset "each pair of types, with known and with open types" begin
    differences = compare_numbers([NumberCase(types, "", "return a ^ b", "", is_open) for types in POWER_TYPES for is_open in (false, true)], 7, 10_000)
    foreach(println, differences)
    @test isempty(differences)
end

const POWER_PROGRAM = NUMBER_LIBRARY * """

    function hide(value)::Any
        return value
    end
    function raise(x, y)
        return x ^ y
    end
    function raise_choice(x::Float64, y::Union{Int,Float64})
        return x ^ y
    end
    function raise_number(x::Float64, y::Union{Nothing,Float64})
        if y === nothing
            return x
        end
        return x ^ y
    end
    function describe(x, y)::String
        try
            return repr(raise(x, y))
        catch exception
            return repr(typeof(exception))
        end
    end
    function run_powers(text::String)
        power = ^
        lines = [repr(0.5 ^ 2.4), repr(((0.5 + 0.055) / 1.055) ^ 2.4), repr(2 ^ 0.5), repr(power(2.0, 0.5)), describe(2.0, 0.5), describe(hide(2), 3), describe(-8.0, 1 / 3)]
        for y in Union{Int,Float64}[2, 0.5, -3, -0.5]
            push!(lines, repr(raise_choice(3.0, y)))
        end
        push!(lines, repr(raise_number(3.0, 1.5)))
        push!(lines, repr(raise_number(3.0, nothing)))
        result = ""
        for line in lines
            result = string(result, line, " ")
        end
        return result
    end
    """

@testset "a power in other code" begin
    answer = only(run_calls(compile_program(POWER_PROGRAM), ["run_powers" => ""]))
    expected = [0.5^2.4, ((0.5 + 0.055) / 1.055)^2.4, 2^0.5, 2.0^0.5, 2.0^0.5, 8, DomainError, 3.0^2, 3.0^0.5, 3.0^-3, 3.0^-0.5, 3.0^1.5, 3.0]
    @test answer.text == join((repr(value) * " " for value in expected))
end

# The exponent is the first variable of a function, another variable, a field, a computed value, a constant or a number in the text.
const EXPONENT_PROGRAM = """
    struct Angle
        size::Int
    end
    struct Holder
        first::Any
        second::Any
    end
    Base.:(^)(x::Angle, y::Int) = Angle(x.size * 100 + y)
    Base.:(^)(x::Angle, y::Angle) = Angle(x.size * 1000 + y.size)
    const TWO = 2
    const BELOW_ZERO = -1
    hide(value)::Any = value
    raise_first(y) = 2.5 ^ y
    raise_second(x, y) = 2.5 ^ y
    raise_float(y::Float64) = hide(2.5) ^ y
    raise_whole(y::Int) = hide(2) ^ y
    raise_choice(y::Union{Int,Float64}) = 2.5 ^ y
    raise_itself(y) = y ^ y
    raise_again(y) = 2.5 ^ y ^ y
    raise_angle(y) = Angle(3) ^ y
    raise_open_angle(y) = hide(Angle(3)) ^ y
    raise_field(holder::Holder) = 2.5 ^ holder.first
    raise_part(pair::Tuple{Any,Int}) = 2.5 ^ pair[1]
    raise_doubled(y) = 2.5 ^ (2 * y)
    raise_opposite(y) = 2.5 ^ (-y)
    raise_result(y) = 2.5 ^ raise_choice(1)
    raise_list(y) = [2.5 ^ power for power in [y, 1]]
    function raise_in_closure(y)
        first = () -> 2.5 ^ (y + 1)
        second = x -> 2.5 ^ x
        return (first(), second(y))
    end
    function describe(action::Function, y)
        try
            return repr(action(y))
        catch exception
            return repr(typeof(exception))
        end
    end
    function run_exponents(text::String)
        actions = Function[raise_first, y -> raise_second(0, y), y -> raise_float(Float64(y)), y -> raise_whole(Int(y)), y -> raise_choice(y), raise_itself, raise_again, y -> raise_field(Holder(y, 1)),
                           y -> raise_part((y, 1)), raise_doubled, raise_opposite, raise_result, raise_list, raise_in_closure]
        result = ""
        for action in actions, y in Any[0.5, 2, 3.0, 0, -1]
            result = string(result, describe(action, y), " ")
        end
        return result
    end
    function run_angles(text::String)
        result = ""
        for action in Function[raise_angle, raise_open_angle], y in Any[2, 0, -1, Angle(7)]
            result = string(result, describe(action, y), " ")
        end
        return string(result, hide(Angle(3)) ^ 2, Angle(3) ^ 2, hide(Angle(3)) ^ TWO)
    end
    function run_written(text::String)
        return string(hide(2.5) ^ 2, " ", hide(2) ^ 3, " ", hide(2.5) ^ TWO, " ", 2.5 ^ TWO, " ", 2.5 ^ -1, " ", 2 ^ -1, " ", 2.5 ^ BELOW_ZERO, " ", hide(2.5) ^ BELOW_ZERO, " ", 2.5 ^ 0)
    end
    """

@testset "the exponent can be the first variable of a function, and each other value" begin
    for is_direct in (false, true)
        program = compile_program("$NUMBER_LIBRARY\n$EXPONENT_PROGRAM"; is_direct)
        @test find_differences(program, EXPONENT_PROGRAM, [name => "" for name in ("run_exponents", "run_angles", "run_written")]) == []
    end
end

@testset "a program without the library has no power with a float as the exponent" begin
    @test find_errors(ask_about("function f(x::Float64)\n    return x ^ 2.4\nend")) ==
          [("f(Float64)", 2, "there is no method ^(Float64, Float64); `x ^ y` with a float as the exponent needs a method of the program, such as `function Base.:(^)(x::Float64, y::Float64)`, which the library has")]
    refused = "the method of `Base.:(^)` needs an argument that takes only structs and abstract types of the program, or `Function`, so that a call with only types of the language keeps its meaning; " *
              "a method of `Base.:(^)` can also take two numbers, of which the second one is a `Float64` or a `Float32`"
    for arguments in ("x::Float64, y::Int", "x, y::Real", "x::Bool, y::Union{Float64,Bool}")
        @test_throws refused ask_about("function Base.:(^)($arguments)\n    return x\nend")
    end
    # The run names the call that Julia has.
    answer = only(run_calls(compile_program("function hide(value)::Any\n    return value\nend\nfunction f(text::String)\n    return repr(hide(2.0) ^ hide(0.5))\nend"), ["f" => ""]))
    @test answer.outcome != Giulia.passed && contains(answer.text, "Float64")
end
