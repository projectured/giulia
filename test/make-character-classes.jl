# Writes `compiler/CharacterClass.gl`: the tables that the print of a symbol in Giulia needs, from those of the run process in `runtime/SymbolText.h`. So run
# `make-symbol-text.jl` first when the version of Julia changes.
#
# One table has all classes of the characters: each border has 4 digits with 90 values, which are the code point times the count of the masks, and the number of
# the mask from this code point on. An operator such as `.+` is a dot before another operator, so the list of the operators has only the other ones, and one more
# list has those that take no dot.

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

function write_number(number)
    text = ""
    for _ in 1:4
        number, digit = divrem(number, length(DIGITS))
        text = DIGITS[digit + 1] * text
    end
    number == 0 || error("a border does not fit into 4 digits")
    return text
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
    open(path, "w") do file
        println(file, "# The tables of the print of a symbol, which `test/make-character-classes.jl` writes. The functions of `LanguagePrint.gl` read them.")
        println(file)
        println(file, "# For each border, 4 digits with 90 values: the code point times the count of the masks, and the number of the mask from this code point on.")
        println(file, "const CHARACTER_CLASSES = ", quote_text(join(write_number(code * length(masks) + findfirst(==(mask), masks) - 1) for (code, mask) in borders)))
        println(file, "# The masks, each one as the byte after `0` with its number: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, 16 takes a suffix.")
        println(file, "const CLASS_MASKS = ", quote_text(join(Char(48 + mask) for mask in masks)))
        println(file, "# The operators with a sign of ASCII, one in each line. A `+` behind one says that it takes a suffix, and a `-` that it takes none.")
        println(file, "const SIGN_OPERATORS = ", quote_text("\n" * join(listed .* "\n")))
        println(file, "# The operators that take no dot before them.")
        println(file, "const DOTLESS_OPERATORS = ", quote_text("\n" * join(plain .* "\n")))
    end
    println(length(borders), " borders, ", length(masks), " masks, ", length(listed), " operators in the list")
end

write_file(joinpath(FOLDER, "compiler", "CharacterClass.gl"))
