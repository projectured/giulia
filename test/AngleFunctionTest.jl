# The functions of the library for angles, for the logarithm with the base e and for the third root: random results have the bits of stock Julia. The small functions for the sign and the limits of
# a float.
#
# Stock Julia rounds a `muladd` of these functions one time on a processor that has this operation (FMA). When it compiles such a function into its caller, it can round two times, and then about 30 cosines
# of a million have another last bit. So stock Julia calls each function on its own here. The library rounds one time on each processor.

load_helpers("LibraryCalls", "NumberComparison")

@testset "the table is that of Julia" begin
    table = match(r"const TURN_TABLE = \"([^\"]*)\"", NUMBER_LIBRARY)[1]
    @test table == join(join('0' + ((bits >> 5place) & 31) for place in 12:-1:0) for bits in Base.Math.INV_2PI)
end

# Two random whole numbers of 64 bits become an argument of a kind.
const ANGLE_FLOATS = [HARD_FLOATS; 0.7853981633974483; 0.7853981633974482; 1.5707963267948966; 3.141592653589793; 6.283185307179586; 1.0e-8; 1.4901161193847656e-8; 1.0e22; 1647099.3; 5.319372648326541e255; 30.0; 45.0; 135.0; 200.0;
                      225.0; 270.0; 300.0; 360.0; 720.5]
const ANGLE_LIST = write_float_list(ANGLE_FLOATS)
const ANGLE_ARGUMENTS = [
    "a hard value" => "return FUNCTION($ANGLE_LIST[Int(reinterpret(UInt64, a) % UInt64($(length(ANGLE_FLOATS)))) + 1])",
    "any bits" => "return FUNCTION(reinterpret(Float64, a))",
    "a few turns" => "return FUNCTION(Float64(a) / 9.2e17)",
    "a million turns" => "return FUNCTION(Float64(a) / 2.0e12)",
    "a number of quarter turns and its neighbours" => "return FUNCTION(reinterpret(Float64, reinterpret(Int, Float64(a >> 40) * 1.5707963267948966) + b % 3))",
    "near a few quarter turns" => "return FUNCTION(Float64(a >> 60) * 1.5707963267948966 * (1.0 + Float64(b) / 9.2e24))",
    "degrees" => "return FUNCTION(Float64(a >> 52) * 0.25)",
    "a number near 1" => "return FUNCTION(1.0 + Float64(a) / 9.2e19)",
    "a whole number" => "return FUNCTION(a >> (b & 63))"]
const ANGLE_FUNCTIONS = ["sin", "cos", "atan", "sind", "cosd", "tand", "rad2deg", "deg2rad", "cbrt", "log", "log2", "eps"]
const PAIR_ARGUMENTS = [
    "two hard values" => "values = $ANGLE_LIST\nreturn FUNCTION(values[Int(reinterpret(UInt64, a) % UInt64($(length(ANGLE_FLOATS)))) + 1], values[Int(reinterpret(UInt64, b) % UInt64($(length(ANGLE_FLOATS)))) + 1])",
    "any bits" => "return FUNCTION(reinterpret(Float64, a), reinterpret(Float64, b))",
    "two numbers of one size" => "return FUNCTION(Float64(a) / 1.0e12, Float64(b) / 1.0e12)",
    "a number and a much smaller one" => "return FUNCTION(Float64(a) / 1.0e12, Float64(b) / 1.0e20)"]

const ALONE_IN_JULIA = join("$name(arguments...) = Base.invokelatest(Base.$name, arguments...)::Float64\n" for name in ("sin", "cos", "atan", "sind", "cosd", "tand", "cbrt", "log", "log2", "hypot")) *
    "sincos(angle) = Base.invokelatest(Base.sincos, angle)::Tuple{Float64,Float64}\n"

@testset "random angles have the bits of stock Julia" begin
    cases = [[NumberCase(["Int", "Int"], replace(body, "FUNCTION" => name); result_type = "Float64") for name in ANGLE_FUNCTIONS for (kind, body) in ANGLE_ARGUMENTS if name != "eps" || kind != "a whole number"];
             [NumberCase(["Int", "Int"], string(replace(body, "FUNCTION" => "sincos"), "[", place, "]"); result_type = "Float64") for (_, body) in ANGLE_ARGUMENTS for place in 1:2];
             [NumberCase(["Int", "Int"], replace(body, "FUNCTION" => name); result_type = "Float64") for name in ("atan", "hypot", "copysign") for (_, body) in PAIR_ARGUMENTS];
             [NumberCase(types, "return $name(a, b)"; result_type = "Float64") for name in ("mod", "atan", "hypot") for types in (["Float64", "Int"], ["Int", "Float64"])]]
    differences = compare_numbers(cases, 20261227, 20_000; julia_head = ALONE_IN_JULIA)
    foreach(println, differences)
    @test isempty(differences)
end

const LIMIT_CALLS = [
    ["mul_with_overflow($a, $b)" for a in ("0", "-1", "1", "3037000500", "typemin(Int)", "typemax(Int)") for b in ("0", "-1", "2", "3037000500", "typemin(Int)")];
    ["$name($number)" for name in ("signbit", "iszero", "abs2") for number in ("0.0", "-0.0", "3", "-3", "NaN", "-Inf", "0")];
    ["sincos($number)" for number in ("0.0", "-0.0", "0", "NaN", "Inf", "-Inf")];
    ["clamp($number, $limits)" for number in ("0.0", "-3.75", "300.5", "NaN", "Inf") for limits in ("0, 255", "1, 0")];
    ["eps()", "eps(Float64)", "floatmin(Float64)", "floatmax(Float64)", "iszero(false)"]; ["leading_zeros($number)" for number in (0, 1, -1, 255, 256, 4611686018427387904)]]

@testset "the sign and the limits of a float" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("trigonometry.gl"), "", write_body.(LIMIT_CALLS); julia_head = "using Base: mul_with_overflow\n") == []
end
