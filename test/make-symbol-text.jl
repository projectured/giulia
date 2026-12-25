# Writes `runtime/SymbolText.h` and `compiler/CharacterClass.gl`: the tables that the print of a `Symbol` needs, from the parser of Julia. The run process and the
# print in Giulia have the same tables. The characters that start a name and those that continue it come from `jl_id_start_char` and `jl_id_char`, the
# characters after an operator from `jl_op_suffix_char`, and the operators from `jl_is_operator`. Run it with the version of Julia that the tests compare with.
#
# One table has all classes of the characters, as a list of borders. The number of a border is the distance from the border before it, less 1, times the count of
# the masks, and then the number of the mask from this code point on. Most of these numbers have one digit with 90 values. A digit from 74 on says that the number
# goes on. A second table finds a place in the first one: it has the code point and the mask of each border with the number 1, 65, 129, …, and the place behind it.
#
# An operator such as `.+` is a dot before another operator, so the list of the operators has only the other ones, and one more list has those that take no dot.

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

is_wide_character(name) = length(name) == 1 && first(name) > '\x7f'

# For each border, the classes of the characters from it on: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, and 16 takes a suffix.
function find_borders(operators)
    changes = Dict{Int,Int}()
    change!(code, mask) = changes[code] = xor(get(changes, code, 0), mask)
    for (bit, predicate) in enumerate([is_identifier_start, is_identifier_part, is_operator_suffix]), (first, last) in make_ranges(predicate)
        change!(first, 1 << (bit - 1))
        change!(last + 1, 1 << (bit - 1))
    end
    for (name, takes_suffix) in operators
        if is_wide_character(name)
            change!(Int(only(name)), takes_suffix ? 24 : 8)
            change!(Int(only(name)) + 1, takes_suffix ? 24 : 8)
        end
    end
    borders = Pair{Int,Int}[]
    mask = 0
    for code in sort!(collect(keys(changes)))
        changes[code] == 0 && continue
        mask = xor(mask, changes[code])
        push!(borders, code => mask)
    end
    return borders
end

const DIGITS = [character for character in '#':'~' if character != '\\' && character != '$']

const LAST_DIGITS = 74       # the digits that can end the number of a border
const GROUP_SIZE = 64        # one of so many borders is in the second table

# A number with a fixed count of digits.
function write_number(number, count)
    text = ""
    for _ in 1:count
        number, digit = divrem(number, length(DIGITS))
        text = DIGITS[digit + 1] * text
    end
    number == 0 || error("a number does not fit into $count digits")
    return text
end

# A number of the first table: digits from 74 on for the part above, and one digit below 74 at the end.
function write_step(number)
    number, digit = divrem(number, LAST_DIGITS)
    text = string(DIGITS[digit + 1])
    while number > 0
        number, digit = divrem(number, length(DIGITS) - LAST_DIGITS)
        text = DIGITS[LAST_DIGITS + digit + 1] * text
    end
    return text
end

# The two tables of the borders. The first border is the code point 0 with no class.
function write_borders(borders, masks)
    steps, starts = "", ""
    before = -1
    for (index, (code, mask)) in enumerate([0 => 0; borders])
        number = findfirst(==(mask), masks) - 1
        steps *= write_step((code - before - 1) * length(masks) + number)
        rem(index, GROUP_SIZE) == 1 && (starts *= write_number(code * length(masks) + number, 4) * write_number(length(steps) + 1, 2))
        before = code
    end
    return steps, starts
end

quote_text(text) = string('"', replace(text, "\\" => "\\\\", "\"" => "\\\"", "\$" => "\\\$", "\n" => "\\n"), '"')

# A text of C in lines of 150 bytes. A `?` gets a backslash, because C reads two of them and one more sign as another sign.
function quote_c_text(text)
    parts = String[]
    line = ""
    for character in text
        written = character == '\n' ? "\\n" : character in ('\\', '"', '?') ? string('\\', character) : string(character)
        if ncodeunits(line) + ncodeunits(written) > 150
            push!(parts, line)
            line = ""
        end
        line *= written
    end
    push!(parts, line)
    return join(("\n    \"" * part * "\"" for part in parts))
end

# Each table: its name in C and in Giulia, its text, and what it has.
function make_tables(operators, takes_suffix)
    pairs = collect(zip(operators, takes_suffix))
    has_name = Dict(pairs)
    borders = find_borders(pairs)
    masks = sort!(unique(last.(borders)))
    has_dot_form(name) = name[1] == '.' && length(name) > 1 && name[2] != '.' && get(has_name, name[2:end], nothing) == has_name[name]
    listed = [name * (takes_suffix ? "+" : "-") for (name, takes_suffix) in pairs if !is_wide_character(name) && !has_dot_form(name)]
    plain = [name for (name, _) in pairs if name[1] != '.' && !haskey(has_name, "." * name)]
    steps, starts = write_borders(borders, masks)
    println(length(borders), " borders, ", length(masks), " masks, ", length(listed), " operators in the list, ", length(steps) + length(starts), " bytes for the borders")
    return [
        ("CLASS_STEPS", steps, ["For each border, the distance from the border before it, less 1, times the count of the masks, and then the number of the mask from this code point on.",
                                "A digit has 90 values. One from 74 on says that the number goes on."]),
        ("CLASS_STARTS", starts, ["For each border with the number 1, 65, 129, …: 4 digits with its code point times the count of the masks, and the number of the mask. Then 2 digits with",
                                  "the place behind this border in `CLASS_STEPS`."]),
        ("CLASS_MASKS", join(Char(48 + mask) for mask in masks),
         ["The masks, each one as the byte after `0` with its number: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, 16 takes a suffix."]),
        ("SIGN_OPERATORS", "\n" * join(listed .* "\n"),
         ["The operators with a sign of ASCII, one in each line. A `+` behind one says that it takes a suffix, and a `-` that it takes none."]),
        ("DOTLESS_OPERATORS", "\n" * join(plain .* "\n"), ["The operators that take no dot before them."]),
    ]
end

function write_files(folder, tables)
    open(joinpath(folder, "compiler", "CharacterClass.gl"), "w") do file
        println(file, "# The tables of the print of a symbol, which `test/make-symbol-text.jl` writes. The functions of `LanguagePrint.gl` read them.")
        println(file)
        for (name, text, comment) in tables
            foreach(line -> println(file, "# ", line), comment)
            println(file, "const ", name, " = ", quote_text(text))
        end
    end
    open(joinpath(folder, "runtime", "SymbolText.h"), "w") do file
        println(file, "// The tables of the print of a symbol, as `show` of Julia $(VERSION.major).$(VERSION.minor) has it, which `test/make-symbol-text.jl` writes. The functions of")
        println(file, "// `Print.c` read them. `compiler/CharacterClass.gl` has the same tables.")
        println(file)
        for (name, text, comment) in tables
            foreach(line -> println(file, "// ", replace(line, "`CLASS_STEPS`" => "`class_steps`")), comment)
            println(file, "static const char ", lowercase(name), "[] =", quote_c_text(text), ";")
        end
    end
end

operators = find_operators(MersenneTwister(2))
any(has_suffix_character, operators) && error("an operator holds a character that can follow an operator")
takes_suffix = [is_operator(operator * "′") for operator in operators]
differences = check_operators(operators, takes_suffix)
differences == 0 || error("the tables give another answer than `jl_is_operator` for $differences texts")

println(length(operators), " operators, ", sum(takes_suffix), " of them with a suffix")
write_files(dirname(@__DIR__), make_tables(operators, takes_suffix))
