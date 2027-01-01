# The calls of functions for numbers with keywords: `string(x; base = 16, pad = 2)` and `round(x; digits = 2)`. Stock Julia runs the same programs.

using Random

load_helpers("CallComparison", "DottedCalls", "Example", "InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

const WHOLE_TYPES = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8", "Bool"]

"""
Some values of a type of whole numbers, as texts in the language: those near 0, those near the ends of the type, and random ones. With `is_small`, each one has a place
in the type with a sign too.
"""
function list_whole_values(random, type; is_small = false)
    type == "Bool" && return ["false", "true"]
    julia_type = getglobal(Base, Symbol(type))
    values = [typemin(julia_type); typemin(julia_type) + one(julia_type); typemax(julia_type); julia_type.(0:3); julia_type(100); rand(random, julia_type, 6)]
    julia_type <: Signed && append!(values, julia_type[-1, -2, -37])
    is_small && filter!(value -> value <= typemax(signed(julia_type)), values)
    type == "Int" && return [value == typemin(Int) ? "(-9223372036854775807 - 1)" : string(value) for value in values]
    type == "UInt64" && return ["(UInt64($(value >> 1)) << 1 | UInt64($(value & 1)))" for value in values]
    return ["$type($value)" for value in values]
end

"The lines of a `try` that adds the text of `value` to `bytes`, or the name of the exception."
write_tried(value) = """
    try
        append_text!(bytes, $value)
    catch exception
        if exception isa DomainError
            append_text!(bytes, string("DomainError ", exception.val, " ", exception.msg))
        elseif exception isa InexactError
            append_text!(bytes, "InexactError")
        elseif exception isa MethodError
            append_text!(bytes, "MethodError")
        else
            rethrow()
        end
    end
    append_byte!(bytes, 10)
    """

"The first lines that differ between stock Julia and the language, each with the name of its function and its number."
function find_different_lines(program, calls; is_direct)
    lines = []
    for (call, expected, result) in find_differences(program, calls; is_direct)
        texts = (split(expected[2], '\n'), split(result.text, '\n'))
        found = [(first(call), index, first(pair), last(pair)) for (index, pair) in enumerate(zip(texts...)) if first(pair) != last(pair)]
        append!(lines, isempty(found) ? [(first(call), expected[1], result.outcome, result.reason)] : first(found, 5))
    end
    return lines
end

"A function that adds the texts of a call for each value of a list and each pair of two other lists."
write_walk(name, values, first, second, call) = """
    function $name(text::String)::String
        bytes = UInt8[]
        for value in $values
            for first in $first
                for second in $second
                    $(write_tried(call))
                end
            end
        end
        return make_text(bytes)
    end
    """

@testset "a number in another base" begin
    random = Xoshiro(1)
    bases = string([2, 3, 7, 8, 10, 16, 35, 36, 37, 61, 62, 1, 63, 1000])
    # Julia changes a number without a sign into the type with a sign here, and throws an `InexactError` when it does not fit.
    small_bases = string([0, -1, -2, -3, -10, -36, -37, -62, -63])
    pads = string([1, 0, -5, 2, 8, 70])
    parts, calls = String[TEXT_FUNCTIONS], Pair{String,String}[]
    for type in WHOLE_TYPES
        values = "[$(join(list_whole_values(random, type), ", "))]"
        push!(parts, write_walk("write_$type", values, bases, pads, "string(value; base = first, pad = second)"),
              write_walk("write_open_$type", "Any$values", bases, "[1, 9]", "string(value; base = first, pad = second)"))
        small = "[$(join(list_whole_values(random, type; is_small = true), ", "))]"
        push!(parts, write_walk("write_small_$type", small, small_bases, pads, "string(value; base = first, pad = second)"),
              write_walk("write_open_small_$type", "Any$small", small_bases, "[1, 9]", "string(value; base = first, pad = second)"))
        append!(calls, ["write_$type" => "", "write_open_$type" => "", "write_small_$type" => "", "write_open_small_$type" => ""])
    end
    push!(parts, write_walk("write_others", "Any[1.5, 'a', \"a\", :a, nothing, 1.5f0]", "[2, 10]", "[1]", "string(value; base = first)"),
          write_walk("write_one", "[0, 5, -255]", "[2, 16]", "[1, 4]", "string(string(value; base = first), \" \", string(value; pad = second), \" \", string(value, base = 36))"),
          write_walk("write_union", "Union{Nothing,Int}[1, nothing]", "[2, 10]", "[1]", "string(value; pad = first)"), """
        function note(bytes::Vector{UInt8}, number::Int)::Int
            append_byte!(bytes, 48 + number)
            return number
        end
        function write_in_order(text::String)::String
            bytes = UInt8[]
            append_text!(bytes, string(note(bytes, 9); pad = note(bytes, 3), base = note(bytes, 2)))
            append_text!(bytes, string(note(bytes, 9); base = note(bytes, 3), pad = note(bytes, 5)))
            append_text!(bytes, string(note(bytes, 9); pad = note(bytes, 4), base = 2))
            return make_text(bytes)
        end
        """)
    append!(calls, ["write_others" => "", "write_one" => "", "write_union" => "", "write_in_order" => ""])
    for is_direct in (false, true)
        @test find_different_lines(join(parts, "\n"), calls; is_direct) == []
    end
end

"Some floats of a type, as texts in the language: small and large ones, the middles between two results, and random ones."
function list_floats(random, type)
    values = type[0, 1, -1, 0.5, 2.5, -2.5, 0.05, 0.15, 1.005, 2.675, 1234.5678, -9.995, 1e10, floatmax(type), floatmin(type), nextfloat(zero(type)), eps(type), prevfloat(one(type))]
    append!(values, filter(isfinite, reinterpret(type, rand(random, type == Float64 ? UInt64 : UInt32, 12))), round.(1000 .* rand(random, type, 12); digits = 3))
    return ["$type($(Float64(value)))" for value in [values; -zero(type)]]
end

@testset "a float with a count of digits" begin
    random = Xoshiro(2)
    describe(type) = "string(reinterpret($(type == Float64 ? "Int" : "Int32"), "
    parts, calls = String[TEXT_FUNCTIONS], Pair{String,String}[]
    small, large = "[0, 1, 2, 3, 5, 6, 10, 17, 25, -1, -2, -3, -20, $(typemax(Int)), $(-typemax(Int)), (-9223372036854775807 - 1)]", string([-330:-300; -48:48; 300:330; 612:626])
    for type in (Float64, Float32)
        floats = list_floats(random, type)
        # The value over 0 is an infinite one or no number.
        push!(floats, "$type(1.0) / $type(0.0)", "$type(-1.0) / $type(0.0)", "$type(0.0) / $type(0.0)")
        push!(parts, write_walk("round_$type", "[$(join(floats, ", "))]", small, "[1]", "string(round(value; digits = first))"),
              write_walk("round_bits_$type", "[$(join(filter(!contains("/"), floats), ", "))]", large, "[1]", "$(describe(type))round(value; digits = first)))"))
        append!(calls, ["round_$type" => "", "round_bits_$type" => ""])
    end
    # A step above the largest float goes in two halves, and the values near its other end show each bit of the half.
    for (type, name, digits) in ((Float64, "Float64", 307:650), (Float32, "Float32", 37:95))
        tiny = ["$name($(Float64(type(rand(random, 1:10^6)) * nextfloat(zero(type)))))" for _ in 1:6]
        push!(parts, write_walk("round_tiny_$name", "[$(join(tiny, ", "))]", string(collect(digits)), "[1]", "$(describe(type))round(value; digits = first)))"))
        push!(calls, "round_tiny_$name" => "")
    end
    for type in WHOLE_TYPES
        values = "[$(join(list_whole_values(random, type), ", "))]"
        push!(parts, write_walk("round_$type", values, "[0, 2, -1, -2, -5]", "[1]", "string(round(value; digits = first))"))
        push!(calls, "round_$type" => "")
    end
    push!(parts, write_walk("round_open", "Any[1.255, 1.255f0, 15, UInt8(15), Int8(-15), true, UInt64(7), Int32(3), \"a\", 'a', nothing, -0.0f0]", "[1, 2, -1]", "[1]",
                            "string(round(value; digits = first), \" \", typeof(round(value; digits = first)))"))
    push!(calls, "round_open" => "")
    for is_direct in (false, true)
        @test find_different_lines(join(parts, "\n"), calls; is_direct) == []
    end
end

"The first float whose logarithm in Julia is `count` or more. It is near `10.0^count`."
function find_logarithm_start(type, count)
    start = type(10.0^count)
    while log10(prevfloat(start)) >= count
        start = prevfloat(start)
    end
    while log10(start) < count
        start = nextfloat(start)
    end
    return start
end

"The text of the compiler with the distance of each start from its power of 10. When a new Julia has another logarithm, this is the text to write there."
function write_start_distances(type, counts)
    get_place(value) = Int(reinterpret(type == Float64 ? Int64 : Int32, value))
    distances = [get_place(type(10.0^count)) - get_place(find_logarithm_start(type, count)) for count in counts]
    return join(join(Char(48 + digit) for digit in divrem(distance + 1, 40)) for distance in distances)
end

@testset "the starts of the logarithms are those of Julia" begin
    text = read(joinpath(@__DIR__, "..", "compiler", "LanguageText.gl"), String)
    @test occursin("\"$(write_start_distances(Float64, -323:308))\"", text)
    @test occursin("\"$(write_start_distances(Float32, -45:38))\"", text)
end

# `log10` of Julia decides how many digits stand before the point, so the values near its start for a power of 10 show each difference.
@testset "a number with a count of its first digits" begin
    random = Xoshiro(3)
    parts, calls = String[TEXT_FUNCTIONS], Pair{String,String}[]
    counts = string([1:18; 0; -1; -5; 40; typemax(Int); -typemax(Int)])
    for type in (Float64, Float32)
        powers = type == Float64 ? [-323:29:308; -4:23] : [-45:7:38; -4:12]
        starts = [find_logarithm_start(type, power) for power in powers]
        values = [starts; prevfloat.(starts); [move(type(10.0^power), step) for power in powers for (move, step) in ((prevfloat, 1), (prevfloat, 40), (nextfloat, 0), (nextfloat, 1))]]
        floats = ["$type($(Float64(value)))" for value in filter(isfinite, values)]
        append!(floats, list_floats(random, type), ["$type(1.0) / $type(0.0)", "$type(0.0) / $type(0.0)"])
        for (number, part) in enumerate(Iterators.partition(floats, 60))
            push!(parts, write_walk("round_$(type)_$number", "[$(join(part, ", "))]", counts, "[1]", "string(round(value; sigdigits = first))"))
            push!(calls, "round_$(type)_$number" => "")
        end
    end
    for type in WHOLE_TYPES
        near = [value for power in 0:18 for value in (10^power - 1, 10^power) if value <= typemax(getglobal(Base, Symbol(type)))]
        values = "[$(join([list_whole_values(random, type); type == "Bool" ? String[] : "$type(" .* string.(near) .* ")"], ", "))]"
        push!(parts, write_walk("round_$type", values, counts, "[1]", "string(round(value; sigdigits = first))"))
        push!(calls, "round_$type" => "")
    end
    push!(parts, write_walk("round_open", "Any[1.255, 999.9999999999999, 999.99994f0, 0.0012345, 15, 99999, UInt8(15), Int8(-15), true, UInt64(7), Int32(3), \"a\", 'a', nothing, -0.0f0]", "[1, 2, 3, 13, -1]", "[1]",
                            "string(round(value; sigdigits = first), \" \", typeof(round(value; sigdigits = first)))"))
    push!(calls, "round_open" => "")
    for is_direct in (false, true)
        @test find_different_lines(join(parts, "\n"), calls; is_direct) == []
    end
end

@testset "the errors of the calls with keywords" begin
    errors_of(statement) = [message for (_, _, message) in find_errors(ask_about("function f(text::String, x::Int, y::Float64, z::Any)\n $statement\n return x\nend"))]
    for statement in ("a = string(x; base = 16)", "a = string(z; pad = x)", "a = round(y; digits = x)", "a = round(z; digits = 2)", "a = round(x; digits = 2) + 1.5", "a = round(z; sigdigits = x) + round(y; sigdigits = 3)", "a = ncodeunits(string(true; pad = 2))")
        @test (statement, errors_of(statement)) == (statement, [])
    end
    @test only(errors_of("a = string(y; base = 16)")) == "`string` takes the keywords `base` and `pad` only with a whole number, y gives Float64"
    @test only(errors_of("a = string(text; pad = 3)")) == "`string` takes the keywords `base` and `pad` only with a whole number, text gives String"
    @test only(errors_of("a = string(x; base = y)")) == "the keyword `base` of `string` needs Int, y gives Float64"
    @test only(errors_of("a = string(x; base = z)")) == "the keyword `base` of `string` needs a value of an exact type, z gives Any; test it with `isa` first"
    @test only(errors_of("a = round(y; digits = y)")) == "the keyword `digits` of `round` needs Int, y gives Float64"
    @test only(errors_of("a = round(text; digits = 1)")) == "`round` needs a number, text gives String"
    @test only(errors_of("a = round(y; sigdigits = y)")) == "the keyword `sigdigits` of `round` needs Int, y gives Float64"
    # A keyword with an error has no type, so the call gives no error of its own.
    for call in ("round(y; digits = COUNT)", "round(y; sigdigits = COUNT)", "round(z; digits = COUNT)", "round(COUNT; digits = COUNT)", "string(x; base = COUNT)", "string(x; base = 16, pad = COUNT)"),
        value in ("missing_name", "missing_name & 31", "missing_function(x)")
        @test (call, unique(errors_of("a = $(replace(call, "COUNT" => value))"))) == (call, errors_of("a = $value"))
    end
    for values in ("Int, y; digits = 1", "Int, y; sigdigits = 1", "y; base = 2", "y; digits = 1, sigdigits = 1", "; digits = 1", "; base = 2")
        @test only(errors_of("a = round($values)")) == "`round` takes only the keyword `digits` or `sigdigits` with one number, as in `round(x; digits = 2)`"
    end
    for statement in ("a = string(x; width = 2)", "a = string(x, x; base = 2)", "a = string(; base = 2)")
        @test_throws "`string` takes only the keywords `base` and `pad` with one value" errors_of(statement)
    end
    @test_throws "the call gives the keyword base two times" errors_of("a = string(x; base = 2, base = 3)")
    own = """
        struct Angle
            size::Float64
        end
        function Base.round(angle::Angle; digits::Int)::Float64
            return angle.size
        end
        """
    program = own * "function run(argument::String)\n return string(round(Angle(1.25); digits = 1), round(1.25; digits = 1))\nend"
    @test find_differences(program, ["run" => ""]) == []
    # The count of the digits has an open type, or another type of whole numbers than Int. A value that is no whole number throws the error of Julia.
    text = """
        round_digits(size, count) = round(size; digits = count)
        round_first(size, count) = round(size; sigdigits = count)
        round_all(sizes, count) = round.(sizes; digits = count)
        round_small(size::Float64, count::Int8)::Float64 = round(size; digits = count)
        function run_digits(argument::String)
            lines = string(round_small(2.567, Int8(1)), " ", round_all([1.256, 2.345], length(argument)))
            for count in Any[1, -2, Int8(1), Int16(2), Int32(0), 0x02, UInt16(1), UInt32(3), UInt64(4), true, 1.0, "a"], size in Any[1234.5678, 2.5f0, 1234]
                for is_first in (false, true)
                    line = try
                        string(is_first ? round_first(size, count) : round_digits(size, count))
                    catch exception
                        sprint(showerror, exception)
                    end
                    lines = string(lines, "\\n", line)
                end
            end
            return lines
        end
        """
    program = compile_program(DOTTED_LIBRARY * DOTTED_PROGRAM * text; starts = RUN_FUNCTIONS)
    @test find_differences(program, DOTTED_PROGRAM * text, ["run_digits" => "ab"]) == []
    free_program!(program.questions)
    message = only(find_errors(ask_about(own * "function run(angle::Any)\n return round(angle; digits = 1)\nend")))[3]
    @test startswith(message, "the program has a method of `round`, so `round(x; digits = 2)` needs a value whose type the compiler knows, angle gives Any")
    # Behind an error in `make_angle`, the type of the value is not known. So the call can be one of the own method, with other keywords and other types of them than those of the language.
    own = "struct Angle\n    size::Float64\nend\nfunction make_angle()\n    return missing_function()\nend\n"
    method(keyword) = "function Base.round(angle::Angle; $keyword)\n    return angle.size\nend\n"
    list_round_errors(text) = [message for (_, _, message) in find_errors(ask_about(text)) if contains(message, "round")]
    for (keyword, call) in ("places::Int = 1" => "places = 2", "digits::String = \"a\"" => "digits = \"b\"", "digits::Int = 1, places::Int = 1" => "digits = 1, places = 2"),
        (arguments, parameters) in ("" => "", "value::T" => " where {T}")

        user = "function run($arguments)$parameters\n    return round(make_angle(); $call)\nend\n"
        @test list_round_errors(own * method(keyword) * user) == []
        # Without the own method, only the function of the language can take the call, and the error is sure.
        @test length(list_round_errors(own * user)) == 1
    end
    # The type of the value is known, so no own method takes the call.
    user = "function run(size::Float64)\n    return round(size; places = make_angle())\nend\n"
    @test length(list_round_errors(own * method("places::Int = 1") * user)) == 1
end
