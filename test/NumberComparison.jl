# Compares each operation on two numbers with stock Julia: the bits and the type of the result, or the type of the exception. One program text runs in
# both. It makes its random numbers itself, with the limits of each type among them, and gives a number for all results of a case. `x ^ y` with a float as the exponent
# and the functions of angles come from the library, so the program in Giulia has three groups of it, and stock Julia has its own methods.

load_helpers("LanguageRun", "LanguageText")

const NUMBER_LIBRARY = join(map(read_library_group, ["number.gl", "power.gl", "trigonometry.gl"]), "\n")

const WHOLE_NUMBERS = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8"]
const INTEGERS = [WHOLE_NUMBERS; "Bool"]
const FLOATS = ["Float64", "Float32"]
const REAL_NUMBERS = [INTEGERS; FLOATS]
const NUMBERS = [REAL_NUMBERS; "Char"]

count_bits(type) = parse(Int, something(match(r"\d+$", type), (; match = "64")).match)
has_sign(type) = startswith(type, "Int")

"The limits of a type, and the numbers where another type or a float ends, as texts of the language."
function list_number_limits(type)
    type == "Bool" && return ["true", "false"]
    type == "Char" && return ["Char(0)", "'a'", "'~'", "Char(127)", "Char(128)", "Char(233)", "Char(8364)", "Char(55296)", "Char(1114111)", "Char(1114112)",
                                 "make_character(UInt8(255))", "make_character(UInt8(192))"]
    if type in FLOATS
        largest = type == "Float64" ? "reinterpret(Float64, 9218868437227405311)" : "reinterpret(Float32, Int32(2139095039))"
        powers = [string(sign, big(2)^power, ".0") for power in (7, 8, 15, 16, 24, 31, 32, 53, 62, 63, 64) for sign in ("", "-")]
        near = type == "Float64" ? ["9007199254740994.0", "9223372036854774784.0", "18446744073709549568.0"] : ["16777218.0", "9223371487098961920.0", "18446742974197923840.0"]
        texts = ["0.0"; "-0.0"; "1.0"; "-1.0"; "0.5"; "1.5"; "2.5"; "-2.5"; "NaN"; "Inf"; "-Inf"; "1.0e-40"; powers; near]
        return ["$type($text)" for text in texts] |> texts -> [texts; largest]
    end
    bits = count_bits(type)
    numbers = has_sign(type) ? [-big(2)^(bits - 1), -big(2)^(bits - 1) + 1, big(2)^(bits - 1) - 2, big(2)^(bits - 1) - 1, -1, 0, 1] :
              [0, 1, big(2)^(bits - 1) - 1, big(2)^(bits - 1), big(2)^bits - 2, big(2)^bits - 1]
    bits >= 32 && append!(numbers, [big(2)^24 + 1, big(2)^24])
    bits == 64 && append!(numbers, [big(2)^53, big(2)^53 + 1, big(2)^53 + 2, big(2)^62, big(2)^32 - 1])
    # The bits of each number as an `Int`, because a text of the language has no number above the largest one.
    return [write_whole_number(type, number) for number in unique(numbers)]
end

function write_whole_number(type, number)
    type == "Int" && return number == typemin(Int) ? "(-9223372036854775807 - 1)" : string(number)
    type == "UInt64" && number > typemax(Int) && return "reinterpret(UInt64, $(write_whole_number("Int", number - big(2)^64)))"
    return "$type($number)"
end

# Numbers that are hard for a power, a logarithm or an angle: the limits of a float, and the neighbours of 1 and of the places where another rule starts.
const HARD_FLOATS = [0.0, -0.0, 1.0, -1.0, 0.5, -0.5, 2.0, -2.0, 3.0, -3.0, Inf, -Inf, NaN, nextfloat(0.0), -nextfloat(0.0), floatmin(Float64), prevfloat(floatmin(Float64)), floatmax(Float64),
                     -floatmax(Float64), nextfloat(1.0), prevfloat(1.0), 24576.0, 24577.0, -4096.0, -4097.0, -24577.0, 2.0^53 - 1, 1.0 - 2.0^53, 2.0^62, 1.5 * 2.0^62, 2.0^63, -2.0^63, 1e300, -1e300]

"A list with the bits of each float, as a text of the language."
write_float_list(floats) = string("[", join(("reinterpret(Float64, $(write_whole_number("UInt64", reinterpret(UInt64, float))))" for float in floats), ", "), "]")

const NUMBER_FUNCTIONS = """
mutable struct Source
    state::UInt64
end

function take_bits!(source::Source)
    state = source.state
    state = xor(state, state << 13)
    state = xor(state, state >>> 7)
    state = xor(state, state << 17)
    source.state = state
    return state
end

function make_character(byte::UInt8)
    bytes = [byte]
    return String(copy(bytes))[1]
end

function mix_bits(hash::UInt64, type::Int, bits::UInt64)
    mixed = (xor(hash, bits) + UInt64(type)) * UInt64(5871781006564002453)
    return xor(mixed, mixed >>> 29)
end

function mix_exception(hash::UInt64, exception)
    return mix_bits(hash, 100, UInt64(find_kind(exception)))
end

function find_kind(exception)
    if exception isa InexactError
        return 1
    elseif exception isa DivideError
        return 2
    elseif exception isa DomainError
        return 3
    elseif exception isa BoundsError
        return 4
    elseif exception isa StringIndexError
        return 5
    end
    return 6                                 # one of the two exceptions of characters, which a program can not name
end

function write_hash(hash::UInt64, kinds::Vector{Bool})
    bytes = UInt8[]
    for index in 0:15
        push!(bytes, UInt8(97 + Int((hash >>> (4 * index)) & UInt64(15))))
    end
    for index in 1:length(kinds)
        if kinds[index]
            push!(bytes, UInt8(48 + index))
        end
    end
    return String(copy(bytes))
end

function read_numbers(text::String)
    numbers = [0]
    for index in 1:ncodeunits(text)
        byte = Int(codeunit(text, index))
        if byte == 44
            push!(numbers, 0)
        else
            numbers[length(numbers)] = numbers[length(numbers)] * 10 + byte - 48
        end
    end
    return numbers
end
"""
const KIND_NAMES = [["InexactError"], ["DivideError"], ["DomainError"], ["BoundsError"], ["StringIndexError"], ["Base.InvalidCharError{Char}", "Base.CodePointError{UInt32}"]]

"The functions that make a random number of a type, and that put a number of the type into the number of all results."
function make_type_functions(type, place)
    limits = list_number_limits(type)
    tests = join("        if index == $index\n            return $limit\n        end\n" for (index, limit) in enumerate(limits))
    bits, unsigned = count_bits(type), "UInt$(count_bits(type))"
    small = "Int(rem(take_bits!(source), UInt64(17)))"
    part = "take_bits!(source)" * (bits == 64 ? "" : " & UInt64($(big(2)^bits - 1))")
    random = type == "Bool" ? "(take_bits!(source) & UInt64(1)) == UInt64(1)" : type == "Char" ? "Char(rem(take_bits!(source), UInt64(1114112)))" :
             type == unsigned ? (bits == 64 ? part : "$type($part)") : "reinterpret($type, $(bits == 64 ? part : "$unsigned($part)"))"
    near = type == "Bool" ? random : type == "Char" ? "Char(Int(rem(take_bits!(source), UInt64(256))))" :
           type in FLOATS ? "$type($small - 8) / $type(2)" : has_sign(type) ? "$type($small - 8)" : "$type($small)"
    round = type in FLOATS ? "    elseif choice < 6\n        return $type(reinterpret(Int, take_bits!(source)))\n" : ""
    value = type == "Bool" ? "bits = UInt64(0)\n    if value\n        bits = UInt64(1)\n    end" :
            type == "Char" ? "bits = UInt64(99999999)\n    try\n        bits = UInt64(UInt32(value))\n    catch\n        bits = UInt64(99999998)\n    end" :
            type in FLOATS ? "bits = UInt64(7)\n    if value == value\n        bits = UInt64(reinterpret($unsigned, value))\n    end" :
            has_sign(type) ? "bits = UInt64(reinterpret($unsigned, value))" : "bits = UInt64(value)"
    return """

    function make_$(type)!(source::Source)
        choice = Int(rem(take_bits!(source), UInt64(8)))
        if choice < 3
            index = Int(rem(take_bits!(source), UInt64($(length(limits))))) + 1
    $(tests)        return $(last(limits))
        elseif choice < 5
            return $near
    $(round)    end
        return $random
    end

    function mix(hash::UInt64, value::$type)
        $value
        return mix_bits(hash, $place, bits)
    end
    """
end

const NUMBER_TYPE_FUNCTIONS = join(make_type_functions(type, place) for (place, type) in enumerate(NUMBERS))

"A case of the comparison: the types of the arguments `a` and `b`, the result type or \"\", and the body of the function."
struct NumberCase
    types::Vector{String}
    result_type::String
    body::String
    needs::String                            # what must hold for the arguments, or ""
    is_open::Bool                            # whether only the run knows the types of the arguments
end

NumberCase(types, body::String; result_type = "", needs = "") = NumberCase(types, result_type, body, needs, false)

"The types for which the library has `a ^ b` with a float as the exponent."
const POWER_TYPES = [["Float64", "Float64"], ["Int", "Float64"], ["Float32", "Float64"], ["Float64", "Float32"]]

"""
All cases: each operation of two numbers with each pair of types, and each place that changes a number into its type. Each one is there with exact types, and
again with arguments whose types only the run knows. An array or a tuple of such arguments has other types, so it has no second case, and the compiler
refuses a written exponent below 0 there.
"""
function list_number_cases()
    cases = NumberCase[]
    add_pairs!(expression, lefts, rights; options...) = append!(cases, (NumberCase([left, right], "return $expression"; options...) for left in lefts for right in rights))
    for expression in ("a + b", "a - b", "a * b", "a / b", "a ÷ b", "a % b", "a == b", "a != b", "a < b", "a > b", "a <= b", "a >= b", "a === b", "isless(a, b)",
                       "[a, b][1]", "[a, b][2]", "[a] == [b]", "(a, 1) == (b, true)")
        add_pairs!(expression, REAL_NUMBERS, REAL_NUMBERS)
    end
    foreach(expression -> add_pairs!(expression, INTEGERS, INTEGERS), ("a & b", "a | b", "xor(a, b)", "a << b", "a >> b", "a >>> b"))
    for (expressions, types) in ((("+a", "*(a)"), REAL_NUMBERS), (("|(a)", "(&)(a)", "xor(a)"), INTEGERS)), expression in expressions, type in types
        push!(cases, NumberCase([type], "return $expression"))
    end
    add_pairs!("a ^ b", INTEGERS, INTEGERS)
    # Outside of these exponents, Julia computes the power of a float with `log` and `exp`.
    add_pairs!("a ^ b", FLOATS, INTEGERS; needs = "b >= -4096 && b <= 24576")
    # With a float as the exponent, the library has the power.
    foreach(types -> push!(cases, NumberCase(types, "return a ^ b")), POWER_TYPES)
    add_pairs!("a + b", ["Char"], INTEGERS)
    add_pairs!("a + b", INTEGERS, ["Char"])
    add_pairs!("a - b", ["Char"], [INTEGERS; "Char"])
    foreach(expression -> add_pairs!(expression, ["Char"], NUMBERS), ("a == b", "a != b", "a === b"))
    foreach(expression -> add_pairs!(expression, ["Char"], ["Char"]), ("a < b", "a >= b", "isless(a, b)"))
    for from in NUMBERS, to in NUMBERS
        push!(cases, NumberCase([from], "return a"; result_type = to))
        push!(cases, NumberCase([from], "return [Place_$to(a).value, $to[a][1]][2]"))
        push!(cases, NumberCase([from, to], "place = Place_$to(b)\nplace.value = a\nreturn place.value"))
        push!(cases, NumberCase([from, to], "items = $to[b]\nitems[1] = a\npush!(items, a)\nreturn items[2]"))
        for value in ("place = Open_$to(a)\nvalue = place.value", "value = with(() -> SCOPED_$to[], SCOPED_$to => a)")
            push!(cases, NumberCase([from], "$value\nif value isa $to\nreturn value\nend\nreturn $(first(list_number_limits(to)))"))
        end
    end
    for type in REAL_NUMBERS
        append!(cases, (NumberCase([type], "return $expression") for expression in ["-a"; "sqrt(a)"; "round(a)"; ["a ^ $exponent" for exponent in (0, 1, 2, 3, 5, -1, -2, -3)]]))
        append!(cases, (NumberCase([type], "return round($to, a)") for to in WHOLE_NUMBERS))
    end
    for type in WHOLE_NUMBERS
        append!(cases, (NumberCase([type], "return $expression") for expression in ("[10, 20, 30][a]", "\"aé€\"[a]", "codeunit(\"abc\", a)", "(true, false)[a]")))
        push!(cases, NumberCase([type, "Float64"], "items = [10, 20, 30]\nitems[a] = b\nreturn items[a] + items[1]"))
    end
    return [cases; [NumberCase(case.types, case.result_type, case.body, case.needs, true) for case in cases if !occursin(r"^return [\[(]a\b|\^ -", case.body)]]
end

const PLACE_TYPES = join("""

struct Place_$type
    value::$type
end

struct Open_$type
    value::Union{Nothing,$type}
end

const SCOPED_$type = ScopedValue{Union{Nothing,$type}}(nothing)
""" for type in NUMBERS)

"The functions of a case, whose number is part of their names. With a whole number and a float, some floats are the one nearest to the whole number."
function write_number_case(number, case::NumberCase, seed)
    names = ["a", "b"][1:length(case.types)]
    arguments = join((case.is_open ? name : "$name::$type" for (name, type) in zip(names, case.types)), ", ")
    result = isempty(case.result_type) ? "" : "::$(case.result_type)"
    makers = join("        $name = make_$(type)!(source)\n" for (name, type) in zip(names, case.types))
    if length(names) == 2 && case.types[1] in WHOLE_NUMBERS && case.types[2] in FLOATS
        makers *= "        if rem(index, 9) == 0\n            b = $(case.types[2])(a)\n        end\n"
    elseif length(names) == 2 && case.types[2] in WHOLE_NUMBERS && case.types[1] in FLOATS
        makers *= "        if rem(index, 9) == 0\n            a = $(case.types[1])(b)\n        end\n"
    end
    needs = isempty(case.needs) ? "" : " && $(case.needs)"
    return """

    function apply_$number($arguments)$result
        $(replace(case.body, "\n" => "\n    "))
    end

    function run_$number(text::String)
        numbers = read_numbers(text)
        source = Source(UInt64($seed))
        hash = UInt64(0)
        kinds = [false, false, false, false, false, false]
        for index in 1:(numbers[1] + numbers[2] - 1)
    $(makers)        if index >= numbers[1]$needs
                try
                    hash = mix(hash, apply_$number($(join(names, ", "))))
                catch exception
                    hash = mix_exception(hash, exception)
                    kinds[find_kind(exception)] = true
                end
            end
        end
        return write_hash(hash, kinds)
    end
    """
end

"""
Compare cases with stock Julia, each one with `count` random pairs. Return a text for each case that differs: its body, its types, the first pair that
differs, and what Julia gives for it. An exception that the compiler does not know for the function differs too. `julia_head` has what only stock Julia needs before the program.
"""
function compare_numbers(cases, seed, count; julia_head = "")
    text = NUMBER_FUNCTIONS * NUMBER_TYPE_FUNCTIONS * replace(PLACE_TYPES, "struct Place" => "mutable struct Place") *
           join(write_number_case(number, case, seed) for (number, case) in enumerate(cases))
    program = compile_program(NUMBER_LIBRARY * "\n" * text)
    program_module = define_in_julia(julia_head * text)
    results = run_calls(program, ["run_$number" => "1,$count" for number in eachindex(cases)]; time_limit = 60.0)
    differences = String[]
    for (number, (case, result)) in enumerate(zip(cases, results))
        head = "$(case.body) with $(join(case.types, ", "))$(case.is_open ? " in the run" : "")$(isempty(case.result_type) ? "" : " as $(case.result_type)")"
        expected = run_in_julia(program_module, "run_$number", "1,$count")
        thrown = find_thrown_types(program.questions, "apply_$number($(join(case.is_open ? fill("Any", length(case.types)) : case.types, ", ")))")
        # A call with a value of an open type can select a method of the program, so the compiler can know only that it throws a value of the type `Any`.
        unknown = result.outcome == Giulia.passed && !("Any" in thrown) ? filter(names -> isempty(intersect(names, thrown)), [KIND_NAMES[digit-'0'] for digit in result.text[17:end]]) : []
        isempty(unknown) || push!(differences, "$head throws $(join(first.(unknown), ", ")), and the compiler knows only: $(join(thrown, ", "))")
        is_same(expected, result) && continue
        low, high = 1, count                   # the first pair that differs
        while low < high && result.outcome == Giulia.passed
            middle = div(low + high, 2)
            call = "run_$number" => "$low,$(middle - low + 1)"
            if is_same(run_in_julia(program_module, call...), only(run_calls(program, [call]; time_limit = 60.0)))
                low = middle + 1
            else
                high = middle
            end
        end
        push!(differences, "$head: $(Base.invokelatest(describe_number_pair, program_module, number, case, seed, low)), and here: $(result.outcome) $(result.text)")
    end
    return differences
end

"A pair of numbers of a case, and what Julia gives for it."
function describe_number_pair(program_module, number, case, seed, index)
    source = program_module.Source(UInt64(seed))
    values = Any[]
    for pass in 1:index
        values = Any[getglobal(program_module, Symbol("make_", type, "!"))(source) for type in case.types]
        if rem(pass, 9) == 0 && length(values) == 2 && case.types[1] in WHOLE_NUMBERS && case.types[2] in FLOATS
            values[2] = typeof(values[2])(values[1])
        elseif rem(pass, 9) == 0 && length(values) == 2 && case.types[2] in WHOLE_NUMBERS && case.types[1] in FLOATS
            values[1] = typeof(values[1])(values[2])
        end
    end
    result = try
        repr(getglobal(program_module, Symbol("apply_", number))(values...))
    catch exception
        repr(typeof(exception))
    end
    return "pair $index, $(join(repr.(values), " and ")), gives $result in Julia"
end

"Compare some random cases with stock Julia, each one with `count` random pairs. Return how many there are, and how many differ."
function compare_random_numbers(random, case_count, count)
    differences = compare_numbers(shuffle(random, list_number_cases())[1:case_count], rand(random, 1:10^15), count)
    foreach(println, differences)
    return (; cases = case_count, pairs = case_count * count, different = length(differences))
end
