# The ranges of each type of whole numbers, such as `UInt32(2):UInt32(5)` and `5:-1:UInt32(3)`, as a value, in a loop and as the places of a list or a text. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const RANGE_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "flags.gl", "matrix.gl", "fold.gl", "pattern.gl", "match.gl", "eachsplit.gl", "dotted.gl")

const RANGE_FUNCTIONS = """
    function u(x)::UInt32
        return UInt32(x)
    end
    function hide(value)::Any
        return value
    end
    # The first items of a loop with their types.
    function show_loop(items::I)::String where {I}
        parts = Any[]
        for item in items
            push!(parts, item)
            length(parts) > 9 && break
        end
        return string(parts)
    end
    function get_byte_range(first_byte::UInt32, count::UInt32)
        return first_byte:(first_byte + count - UInt32(1))
    end
    function name_places(count)::String
        return string(typeof(1:count), typeof(UnitRange(1, count)), [place for place in 1:count])
    end
    function name_starts(start)::String
        return string(typeof(start:2), [place for place in start:2])
    end
    function convert_range(range)::UnitRange{UInt32}
        return convert(UnitRange{UInt32}, range)
    end
    function describe_steps(make)::String
        try
            range = make()
            return string(range, " ", typeof(range), " ", length(range), show_loop(range))
        catch exception
            return sprint(showerror, exception)
        end
    end
    function count_back(size::UInt32)::String
        total = 0
        for i in 5:-1:size
            total = 10 * total + i
        end
        return string(total, typeof(total))
    end
    function count_up(start::UInt8)::String
        parts = DataType[]
        for i in start:3:9
            push!(parts, typeof(i))
        end
        return string(parts)
    end
    function has_text_before(text::AbstractString, place::UInt32)
        return thisind(text, place) > 1
    end
    """

const NUMBER_TYPES = ["Int8", "Int16", "Int32", "UInt8", "UInt16", "UInt32", "UInt64"]
"The smallest and the largest number of some types, which end a loop."
const NUMBER_ENDS = [("Int8", "Int8(-128)", "Int8(127)"), ("Int32", "Int32(-2147483648)", "Int32(2147483647)"), ("UInt8", "0x00", "0xff"), ("UInt32", "0x00000000", "0xffffffff"), ("UInt64", "UInt64(0)", "0xffffffffffffffff")]

# The length of a range of `UInt64` is a `UInt64` in Julia, and here an `Int`.
const RANGE_VALUES = [
    ["r = $T(2):$T(5)\nreturn string(r, first(r), last(r), step(r), Int(length(r)), isempty(r), r[2], r[end], $T(3) in r, 3 in r, 9 in r, 2.5 in r, eltype(r))" for T in NUMBER_TYPES];
    ["return string(show_loop($T(2):$T(5)), show_loop($T(3):$T(2)), collect($T(2):$T(5)), typeof($T(2):$T(5)), typeof(hide($T(2)):hide($T(5))), [x for x in $T(1):$T(3)], map(x -> x, $T(1):$T(3)))" for T in NUMBER_TYPES];
    ["return string(show_loop($largest - $T(1):$largest), show_loop($least:$least + $T(1)), $least:$least - $T(1), length($largest - $T(1):$largest), show_loop(hide($T(2):$T(5))))" for (T, least, largest) in NUMBER_ENDS];
    ["r = $first(2):$last(5)\nreturn string(typeof(r), r, show_loop(r))" for (first, last) in zip(NUMBER_TYPES, circshift(NUMBER_TYPES, 3))];
    ["r = $first(2):$last(5)\nreturn string(typeof(r), r, show_loop(r))" for (first, last) in [[(T, "Int") for T in NUMBER_TYPES[1:6]]; [("Int", T) for T in NUMBER_TYPES[1:6]]; ("Int8", "UInt8"); ("UInt32", "Int32")]];
    ["r = hide($T(2):$T(5))\nreturn string(r[2], first(r), last(r), r[2:3], isempty(r), $T(3) in r, 3 in r, r == 2:5, collect(r))" for T in NUMBER_TYPES];
    "return string(false:true, show_loop(false:true), typeof(false:true), length(false:true), show_loop(true:false), typeof(1:true), 1:true, typeof(true:0x02), (false:true)[2], true in false:true, show_loop(hide(false:true)))";
    "return string(length(Int8(-128):Int8(127)), (Int8(-128):Int8(127))[256], (Int8(-128):Int8(127))[200:256], length(Int32(-2147483648):Int32(2147483647)), length(u(0):0xffffffff))";
    "return string((0xfffffffffffffff0:0xffffffffffffffff)[3], (0xfffffffffffffff0:0xffffffffffffffff)[2:3])";
    ["return string($call)" for call in ("Int8(-1):UInt64(1)", "UInt64(1):Int8(-1)", "u(1):Int8(-1)", "Int8(-1):u(1)", "(u(2):u(5))[9]", "(u(2):u(5))[2:9]", "(u(0):u(5))[1:0]", "UnitRange{UInt32}(1, -1)", "convert_range(-1:3)")];
    "return string((u(2):u(5))[2:3], (u(3):u(5))[1:0], (0x00:0x05)[3:2], (u(0):u(5))[2:1])";
    "return string(UnitRange{UInt32}(1, 3), UnitRange(u(1), 3), UnitRange(u(1), u(3)), typeof(UnitRange(u(1), 3)), UnitRange{UInt32}(1, 0))";
    "return string(convert_range(1:3), convert_range(u(1):u(2)), convert_range(eachindex([1, 2])), convert(UnitRange{Int}, u(1):u(2)))";
    "return string(u(1):u(3) == 1:3, u(1):u(3) == u(1):u(4), u(3):u(2) == 1:0, isequal(u(1):u(3), 1:3), hash(u(1):u(3)) == hash(1:3), u(1):u(3) == [1, 2, 3])";
    "return string(minimum(u(2):u(5)), maximum(u(2):u(5)), findfirst(x -> x == 3, u(2):u(5)), lastindex(u(2):u(5)))";
    "r = get_byte_range(u(3), u(2))\nreturn string(r, typeof(r), get_byte_range(u(3), u(0)), isempty(get_byte_range(u(3), u(0))))";
    "n = 0\nfor i in u(1):u(3)\nn += i\nend\nfor i in hide(u(1)):hide(u(3))\nn += i\nend\nfor i in 1:0x03\nn += i\nend\nreturn string(n)";
    "return string(name_places(3), name_places(0x03), name_places(true), name_starts(0x01), name_starts(-1))";
    "return string('a' in u(2):u(5), \"a\" in u(2):u(5), hide(3) in u(2):u(5), hide(u(3)) in hide(1:4))"]

# A range with a step from or to an `Int`, with another number at the other end. Each item is an `Int`, also when the number is unsigned and the start is below 0.
const STEP_RANGES = [(start, step, stop) for start in ("5", "-1", "3", "u(5)", "0x05", "Int8(-1)", "true") for step in ("-1", "1", "2", "-3", "0") for stop in ("3", "-4", "u(3)", "u(0)", "0x09", "Int16(-4)", "true")
                     if contains(start * " " * stop, r"(^| )-?\d( |$)")]
const STEP_VALUES = [
    ["return string([$(join(("describe_steps(() -> $start:$step:$stop)" for (start, step, stop) in part), ", "))])" for part in Iterators.partition(STEP_RANGES, 20)];
    ["return string([$(join(("describe_steps(() -> hide($start):hide($step):hide($stop))" for (start, step, stop) in part), ", "))])" for part in Iterators.partition(STEP_RANGES, 20)];
    "return string(count_back(u(3)), count_back(u(0)), count_back(u(9)), count_up(0x02), count_up(0x0a))"]

const PLACE_CALLS = [
    ["return string($call)" for call in ("[10, 20, 30, 40, 50][u(2):u(4)]", "[10, 20][u(3):u(2)]", "(1:6)[u(2):u(4)]", "UInt8[1, 2, 3][u(1):2]", "[1, 2, 3][u(2):u(5)]", "[1, 2, 3][u(0):u(2)]", "\"abc\"[0x01:0x02]", "\"aéb\"[u(2):u(4)]",
                                         "\"aéb\"[u(3):u(2)]", "\"aéb\"[u(2):u(3)]", "\"aéb\"[u(2):u(9)]", "\"aéb\"[u(3):u(4)]", "SubString(\"xaéb\", 2)[0x02:0x04]", "thisind(\"aé\", u(9))", "nextind(\"aé\", u(9))",
                                         "prevind(\"aé\", u(0))")];
    "return string(thisind(\"aé\", u(3)), nextind(\"aé\", u(2)), prevind(\"aé\", u(3)), has_text_before(\"éa\", u(2)), has_text_before(SubString(\"aéa\", 2), u(3)), thisind(\"aé\", hide(u(3))))";
    "return string(nextind(UInt8[1, 2, 3], 2), nextind([1, 2], 9), nextind([1, 2], u(1)), prevind([1, 2], 2), prevind([1, 2], u(0)), nextind(1:3, 2), nextind(view([1, 2], 1:1), 1), nextind(hide([1]), hide(1)))"]

# The places of a list can be a list of numbers too. A number that is no `Int`, such as the largest `UInt64`, is a place outside of the list.
const LIST_CALLS = [
    ["return string([10, 20, 30][$T[3, 1, 1]], [10, 20][$T[]], (4:9)[$T[2, 1]], [\"a\", \"b\"][hide($T[2])], hide([1.5, 2.5])[hide($T[2, 2])], checkbounds(Bool, [1, 2], $T[2, 3]))" for T in NUMBER_TYPES];
    ["return string($call)" for call in ("[10, 20][UInt32[1, 3]]", "[10, 20][0x00:0x01]", "[10, 20][UInt8[0]]", "[10][Int8[-1]]", "[10][[0xffffffffffffffff]]", "hide([10])[hide(UInt16[2])]")]]

# An operator with a dot gives a range too, with items of the type of the sum.
const DOTTED_CALLS = ["r = $call\nreturn string(r, typeof(r), length(r))" for call in
                      ("(u(1):u(2)) .+ u(3)", "(u(1):u(2)) .+ 3", "(1:2) .+ u(3)", "u(3) .+ (1:2)", "3 .+ (0x01:0x03)", "(0x01:0x03) .- 5", "(0xfa:0xfc) .+ 0x05", "(Int8(1):Int8(3)) .- 0x02", "(true:true) .+ 1", "(1:3) .+ true",
                       "(false:true) .+ true", "(UInt64(1):UInt64(2)) .+ 1", "(u(1):u(0)) .+ u(3)", "(u(1):u(0)) .- u(1)", "hide(u(1):u(2)) .+ hide(0x03)", "hide(1) .+ hide(Int16(1):Int16(2))", "hide(0x04:0x05) .- hide(true)")]

@testset "a range of each type of whole numbers" begin
    @test compare_bodies(RANGE_LIBRARY, RANGE_FUNCTIONS, [RANGE_VALUES; STEP_VALUES; PLACE_CALLS; LIST_CALLS; DOTTED_CALLS]) == []
end
