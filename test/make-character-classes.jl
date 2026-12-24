# Writes `compiler/CharacterClass.gl`: the tables that the print of a symbol in Giulia needs, from those of the run process in `runtime/SymbolText.h`. So run
# `make-symbol-text.jl` first when the version of Julia changes.
#
# One table has all classes of the characters, as a list of borders. The number of a border is the distance from the border before it, less 1, times the count of
# the masks, and then the number of the mask from this code point on. Most of these numbers have one digit with 90 values. A digit from 74 on says that the number
# goes on. A second table finds a place in the first one: it has the code point and the mask of each border with the number 1, 65, 129, …, and the place behind it.
#
# An operator such as `.+` is a dot before another operator, so the list of the operators has only the other ones, and one more list has those that take no dot.

const FOLDER = dirname(@__DIR__)
const SOURCE = read(joinpath(FOLDER, "runtime", "SymbolText.h"), String)

read_table(name) = match(Regex(name * raw"\[\](?:\[2\])? = \{(.*?)\n\};", "s"), SOURCE)[1]
read_ranges(name) = [(parse(Int, found[1]; base = 16), parse(Int, found[2]; base = 16)) for found in eachmatch(r"\{0x([0-9a-f]+), 0x([0-9a-f]+)\}", read_table(name))]

function read_operators()
    operators = Pair{String,Bool}[]
    for found in eachmatch(r"\{\"((?:[^\"\\]|\\.)*)\", (true|false)\}", read_table("operators"))
        push!(operators, unescape_string(replace(found[1], "\\?" => "?")) => found[2] == "true")
    end
    return operators
end

is_wide_character(name) = length(name) == 1 && first(name) > '\x7f'

# For each border, the classes of the characters from it on: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, and 16 takes a suffix.
function find_borders(operators)
    changes = Dict{Int,Int}()
    change!(code, mask) = changes[code] = xor(get(changes, code, 0), mask)
    for (bit, name) in enumerate(["identifier_start_ranges", "identifier_ranges", "operator_suffix_ranges"]), (first, last) in read_ranges(name)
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

function write_file(path)
    operators = read_operators()
    has_name = Dict(operators)
    borders = find_borders(operators)
    masks = sort!(unique(last.(borders)))
    has_dot_form(name) = name[1] == '.' && length(name) > 1 && name[2] != '.' && get(has_name, name[2:end], nothing) == has_name[name]
    listed = [name * (takes_suffix ? "+" : "-") for (name, takes_suffix) in operators if !is_wide_character(name) && !has_dot_form(name)]
    plain = [name for (name, _) in operators if name[1] != '.' && !haskey(has_name, "." * name)]
    steps, starts = write_borders(borders, masks)
    open(path, "w") do file
        println(file, "# The tables of the print of a symbol, which `test/make-character-classes.jl` writes. The functions of `LanguagePrint.gl` read them.")
        println(file)
        println(file, "# For each border, the distance from the border before it, less 1, times the count of the masks, and then the number of the mask from this code point on.")
        println(file, "# A digit has 90 values. One from 74 on says that the number goes on.")
        println(file, "const CLASS_STEPS = ", quote_text(steps))
        println(file, "# For each border with the number 1, 65, 129, …: 4 digits with its code point times the count of the masks, and the number of the mask. Then 2 digits with")
        println(file, "# the place behind this border in `CLASS_STEPS`.")
        println(file, "const CLASS_STARTS = ", quote_text(starts))
        println(file, "# The masks, each one as the byte after `0` with its number: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, 16 takes a suffix.")
        println(file, "const CLASS_MASKS = ", quote_text(join(Char(48 + mask) for mask in masks)))
        println(file, "# The operators with a sign of ASCII, one in each line. A `+` behind one says that it takes a suffix, and a `-` that it takes none.")
        println(file, "const SIGN_OPERATORS = ", quote_text("\n" * join(listed .* "\n")))
        println(file, "# The operators that take no dot before them.")
        println(file, "const DOTLESS_OPERATORS = ", quote_text("\n" * join(plain .* "\n")))
    end
    println(length(borders), " borders, ", length(masks), " masks, ", length(listed), " operators in the list, ", length(steps) + length(starts), " bytes for the borders")
end

write_file(joinpath(FOLDER, "compiler", "CharacterClass.gl"))
