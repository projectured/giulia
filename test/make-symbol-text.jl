# Writes `runtime/SymbolText.h`: the tables that `show` of a `Symbol` needs, from the parser of Julia. The characters that start a name and
# those that continue it come from `jl_id_start_char` and `jl_id_char`, the characters after an operator from `jl_op_suffix_char`, and the
# operators from `jl_is_operator`. Run it with the version of Julia that the tests compare with.

using Random

is_identifier_start(code_point) = ccall(:jl_id_start_char, Cint, (UInt32,), code_point) != 0
is_identifier_part(code_point) = ccall(:jl_id_char, Cint, (UInt32,), code_point) != 0
is_operator_suffix(code_point) = ccall(:jl_op_suffix_char, Cint, (UInt32,), code_point) != 0
is_operator(text) = ccall(:jl_is_operator, Cint, (Cstring,), text) != 0

function make_ranges(predicate)
    ranges = Tuple{UInt32,UInt32}[]
    for code_point in UInt32(0):UInt32(0x10ffff)
        predicate(code_point) || continue
        if !isempty(ranges) && ranges[end][2] == code_point - 1
            ranges[end] = (ranges[end][1], code_point)
        else
            push!(ranges, (code_point, code_point))
        end
    end
    return ranges
end

has_suffix_character(text) = any(c -> isvalid(c) && is_operator_suffix(UInt32(c)), text)

# The parser of Julia keeps each symbol that it sees in a binary tree that it does not balance. So the texts that it gets must come in a
# random order, or the tree becomes a chain.
filter_operators(random, texts) = filter(is_operator, shuffle!(random, texts))

# The operators without a suffix. Each one is a dot or nothing, then a character from U+0080 on or nothing, then signs of ASCII: five at
# most without the character, and two with it, such as `.−%=`.
function find_operators(random)
    signs = [string(Char(byte)) for byte in 0x21:0x7e if is_operator(string(Char(byte)))]
    candidates = [string(Char(code_point)) for code_point in 0x80:0x10ffff if !(0xd800 <= code_point <= 0xdfff) && !is_operator_suffix(code_point)]
    characters = filter_operators(random, candidates)
    operators = String[]
    tails = [""]
    all_tails = String[]
    for count in 1:5
        tails = [tail * sign for tail in tails for sign in signs]
        append!(all_tails, tails)
    end
    short_tails = [""; filter(tail -> ncodeunits(tail) <= 2, all_tails)]
    for dot in ("", ".")
        append!(operators, filter_operators(random, [dot * tail for tail in all_tails]))
        append!(operators, filter_operators(random, [dot * character * tail for character in characters for tail in short_tails]))
    end
    return sort!(unique!(operators); by = codeunits)
end

# `operator?` of the parser of Julia, from the tables: the text up to its first suffix character, when the operator before it takes a suffix.
function is_listed_operator(text, operators, takes_suffix)
    bytes = [codeunits(text); zeros(UInt8, 8)]
    place = 1
    while bytes[place] != 0
        next = place
        size = (0x00 <= bytes[next] <= 0xbf ? 1 : bytes[next] <= 0xdf ? 2 : bytes[next] <= 0xef ? 3 : bytes[next] <= 0xf7 ? 4 : bytes[next] <= 0xfb ? 5 : 6)
        code_point = UInt32(0)
        for _ in 1:size
            code_point = (code_point << 6) + bytes[next]
            next += 1
        end
        code_point -= (0x00000000, 0x00003080, 0x000e2080, 0x03c82080, 0xfa082080, 0x82082080)[size]
        if 0xa1 <= code_point <= 0x10ffff && is_operator_suffix(code_point)
            break
        end
        place = next
    end
    stripped = bytes[place] == 0 || place == 1 ? text : String(bytes[1:place - 1])
    index = searchsortedfirst(operators, stripped; by = codeunits)
    is_known = index <= length(operators) && operators[index] == stripped
    # No operator holds a suffix character, so a text with one is an operator only through the operator before it.
    return is_known && (stripped == text || takes_suffix[index])
end

function check_operators(operators, takes_suffix)
    random = MersenneTwister(1)
    suffixes = [Char(code_point) for code_point in 0xa1:0x10ffff if !(0xd800 <= code_point <= 0xdfff) && is_operator_suffix(code_point)]
    letters = [collect("ab_1.=+-<>!~:'%"); collect("−÷⊻→√∘"); suffixes[1:20]; ['\xff', '\xc3']]
    differences = 0
    for operator in operators, suffix in rand(random, suffixes, 3)
        text = operator * suffix * rand(random, ["", "a", "+", string(rand(random, suffixes))])
        differences += is_listed_operator(text, operators, takes_suffix) != is_operator(text)
    end
    for _ in 1:2_000_000
        text = String(rand(random, letters, rand(random, 1:6)))
        differences += is_listed_operator(text, operators, takes_suffix) != is_operator(text)
    end
    return differences
end

function write_ranges(file, name, ranges)
    println(file, "static const uint32_t $(name)[][2] = {")
    for chunk in Iterators.partition(ranges, 6)
        println(file, "    ", join(("{0x$(string(first, base = 16)), 0x$(string(last, base = 16))}," for (first, last) in chunk), " "))
    end
    println(file, "};")
end

operators = find_operators(MersenneTwister(2))
any(has_suffix_character, operators) && error("an operator holds a character that can follow an operator")
takes_suffix = [is_operator(operator * "′") for operator in operators]
differences = check_operators(operators, takes_suffix)
differences == 0 || error("the tables give another answer than `jl_is_operator` for $differences texts")

open(joinpath(dirname(@__DIR__), "runtime", "SymbolText.h"), "w") do file
    println(file, "// The tables of `show` of a `Symbol` in Julia $(VERSION.major).$(VERSION.minor), which `test/make-symbol-text.jl` makes from the parser of Julia:")
    println(file, "// the code points that start a name and those that continue it, the code points that can follow an operator, and the operators")
    println(file, "// without such a code point, in the order of their bytes, each with whether a suffix can follow it.")
    write_ranges(file, "identifier_start_ranges", make_ranges(is_identifier_start))
    write_ranges(file, "identifier_ranges", make_ranges(is_identifier_part))
    write_ranges(file, "operator_suffix_ranges", make_ranges(is_operator_suffix))
    println(file, "typedef struct {")
    maximum(ncodeunits, operators) <= 6 || error("an operator has more than 6 bytes, so the text of an entry needs more room")
    println(file, "    char text[7];                       // in the entry, because a pointer needs 24 more bytes in the file for its correction at the start")
    println(file, "    bool takes_suffix;")
    println(file, "} Operator;")
    println(file, "static const Operator operators[] = {")
    c_text(text) = string('"', replace(text, "\\" => "\\\\", "\"" => "\\\"", "?" => "\\?"), '"')
    entries = [string("{", c_text(operator), ", ", takes_suffix[index], "},") for (index, operator) in enumerate(operators)]
    line = "   "
    for entry in entries
        if ncodeunits(line) + 1 + ncodeunits(entry) > 140
            println(file, line)
            line = "   "
        end
        line = string(line, " ", entry)
    end
    println(file, line)
    println(file, "};")
end
println(length(operators), " operators, ", sum(takes_suffix), " of them with a suffix")
