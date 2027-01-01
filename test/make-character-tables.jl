# Writes the tables of characters of the library. Those of `library/character.gl` come from the functions of Julia: which characters are letters, which ones have no width or a
# double width, the other case of a character, which ones are large or small letters, which ones a name can have, and the category of each one. Those of `library/pattern.gl` come from the regular expressions of Julia, whose
# library PCRE2 has other tables: the kind of each character, and which characters are equal without the case. That of `library/grapheme.gl` comes from `isgraphemebreak!` of Julia: which
# characters belong to the letter before them. Those of `library/normalform.gl` come from `Unicode.normalize` and from utf8proc. That of `library/operator.gl` comes from the parser of Julia: how strong each operator binds. Run it with the version of Julia that the tests compare with, and give the output to the
# branch `library` of a store:
#
#   julia test/make-character-tables.jl | store/giulia set library --from <program>
#
# The test of the library compares each character with Julia, so it fails when a new version of Julia has other tables.

using Unicode: normalize

# `Char(code)` exists up to this number. The last code point of Unicode is lower, and Julia answers for each number.
const LAST_CODE = 0x1fffff

# The last code point of Unicode.
const LAST_UNICODE = 0x10ffff

"A number as 5 digits. A digit is one of the 32 characters from `0` to `O`, so it needs no table to read it."
write_number(number) = join('0' + (number >> shift & 31) for shift in 20:-5:0)

"The numbers where the answer of a predicate changes: where a range starts, and where the numbers after it start, in turns."
function make_borders(predicate)
    borders = [code for code in 0:LAST_CODE if predicate(Char(code)) != (code > 0 && predicate(Char(code - 1)))]
    return join(write_number(border) for border in borders)
end

"""
The ranges of characters with another case. An entry has the first and the last character, the distance between two characters of the range, which
is 1 or 2, and the other case of the first one. Each character of a range is as far from its other case as the first one.
"""
function make_case_ranges(change)
    ranges = Tuple{Int,Int,Int,Int}[]
    for code in 0:LAST_CODE
        other = Int(change(Char(code)))
        other == code && continue
        if !isempty(ranges)
            first, last, distance, first_other = ranges[end]
            step = code - last
            if other - code == first_other - first && step <= 2 && (first == last || step == distance)
                ranges[end] = (first, code, step, first_other)
                continue
            end
        end
        push!(ranges, (code, code, 1, other))
    end
    return join(string(write_number(first), write_number(last), distance, write_number(other)) for (first, last, distance, other) in ranges)
end

"The category of the characters from a code point on: each code point where it changes, with a digit for the category from there on."
function make_categories()
    categories = Base.Unicode.category_code.(0:0x10ffff)
    return join(string(write_number(code), '0' + categories[code+1]) for code in 0:0x10ffff if code == 0 || categories[code+1] != categories[code])
end

"Whether a character has the other case of one kind only: a large letter has a lowercase and is its own uppercase."
has_only(change, other, character) = change(character) != character && other(character) == character

"The kind of each character for the regular expressions, by its code plus one. The kinds are the numbers of `CharacterSet.kinds` in `library/pattern.gl`."
function find_kinds()
    kinds = zeros(UInt8, 0x110000)
    characters = String([Char(code) for code in 0:0x10ffff if !(0xd800 <= code <= 0xdfff)])
    for (kind, class) in ((3, "L"), (1, "Lu"), (2, "Ll"), (4, "Mn"), (6, "N"), (5, "Nd"), (7, "Pc")), found in eachmatch(Regex("\\p{$class}+"), characters)
        kinds[Int(first(found.match))+1:Int(last(found.match))+1] .= kind
    end
    foreach(found -> kinds[Int(only(found.match))+1] = 8, eachmatch(r"\s", characters))
    return kinds
end

"""
The table of the kinds: for each row of characters with one kind the number `16 * first + kind`. The kind 9 is a row where uppercase and lowercase letters stand in turns. It counts
only for three characters or more, because it saves nothing for two.
"""
function make_kind_table()
    kinds, entries, place = find_kinds(), Int[], 1
    find_row_end(is_in_row) = something(findnext(index -> !is_in_row(index), 1:length(kinds)+1, place + 1), length(kinds) + 2) - 1
    while place <= length(kinds)
        last = find_row_end(index -> index <= length(kinds) && kinds[index] in (1, 2) && kinds[index] == 3 - kinds[index-1])
        has_turns = kinds[place] == 1 && last - place >= 2
        has_turns || (last = find_row_end(index -> index <= length(kinds) && kinds[index] == kinds[place]))
        push!(entries, 16 * (place - 1) + (has_turns ? 9 : kinds[place]))
        place = last + 1
    end
    return join(write_number(entry) for entry in entries)
end

"""
The characters that a regular expression without the case takes as equal, where the case tables of `library/character.gl` give others. An entry has a character and one other, or two times the
character when it has none.
"""
function make_other_cases()
    is_cased(character) = lowercase(character) != character || uppercase(character) != character
    characters = [Char(code) for code in 0:0x10ffff if !(0xd800 <= code <= 0xdfff)]
    cased = join(character for character in characters if is_cased(character) || occursin(r"\p{Cased}|\p{CWCM}|\p{CWCF}", string(character)))
    entries = String[]
    for character in cased
        others = [only(found.match) for found in eachmatch(Regex(string(character), "i"), cased) if only(found.match) != character]
        others == filter(!=(character), unique([lowercase(character), uppercase(character)])) && continue
        append!(entries, (write_number(Int(character)) * write_number(Int(other)) for other in (isempty(others) ? [character] : others)))
    end
    return join(entries)
end

"The class of the operators of one character that is not ASCII: each code point where the class changes, with a digit for the class from there on. `0` is no operator."
function make_operator_classes()
    get_class(code) = code > 127 && isvalid(Char, code) ? Base.operator_precedence(Symbol(Char(code))) : 0
    classes = map(get_class, 0:0x1ffff)
    return join(string(write_number(code), '0' + classes[code+1]) for code in 1:0x1ffff if classes[code+1] != classes[code])
end

"""
The classes of the characters for `isgraphemebreak!`: each code point where the class changes, with a digit for the class from there on. The state behind `a` and a character has the class and 256 times the part
in the scripts of India. The digit is the class and 20 times this part. The Korean syllables have the class of most characters here, because a rule gives theirs.
"""
function make_grapheme_classes()
    function get_digit(code)
        state = Ref(Int32(0))
        0xac00 <= code <= 0xd7a3 || Base.Unicode.isgraphemebreak!(state, 'a', Char(code))
        return state[] == 0 ? 1 : (state[] & 255) + 20 * (state[] >> 8)
    end
    digits = map(get_digit, 0:LAST_CODE)
    return join(string(write_number(code), '0' + digits[code+1]) for code in 0:LAST_CODE if code == 0 || digits[code+1] != digits[code])
end

"The class of a mark behind a letter, or 0 for each other character: the second number of 16 bits in the properties of utf8proc."
find_mark_class(code) = Int(unsafe_load(Ptr{Int16}(ccall(:utf8proc_get_property, Ptr{Cvoid}, (Int32,), code)), 2))

"""
The tables of `normalize`: the parts of each character, the characters that two parts give, and the classes of the marks. The parts of a Korean syllable are no entries, because the
library computes them. Julia gives only all parts of a character, so the first part is the character that has all of them without the last one.
"""
function make_normal_form_tables()
    all_parts = Dict(code => normalize(string(Char(code)), :NFD) for code in 0x80:LAST_UNICODE if isvalid(Char(code)) && !(0xac00 <= code <= 0xd7a3))
    filter!(((code, parts),) -> parts != string(Char(code)), all_parts)
    codes = sort!(collect(keys(all_parts)))
    first_codes = Dict(all_parts[code] => code for code in reverse(codes))
    entries = map(codes) do code
        parts = all_parts[code]
        length(parts) == 1 && return (code, Int(only(parts)), 0)
        start = normalize(chop(parts), :NFC)
        return (code, length(start) == 1 ? Int(only(start)) : first_codes[chop(parts)], Int(last(parts)))
    end
    joined = [(one, other, place)
              for (place, (code, one, other)) in enumerate(entries) if other != 0 && normalize(string(Char(one), Char(other))) == string(Char(code))]
    classes = [(code, find_mark_class(code)) for code in 0:LAST_UNICODE+1 if code == 0 || find_mark_class(code) != find_mark_class(code - 1)]
    return (join(write_number(number) for entry in entries for number in entry), join(write_number(last(pair)) for pair in sort!(joined)),
            join(write_number(number) for entry in classes for number in entry))
end

const CANONICAL_PARTS, JOINED_PARTS, MARK_CLASSES = make_normal_form_tables()

print("""
    # group library/character.gl

    # Where a range of letters starts, and where the characters after it start, in turns.
    const LETTER_BORDERS = "$(make_borders(isletter))"

    # The same for the characters without a width, such as an accent that stands on the letter before it.
    const NO_WIDTH_BORDERS = "$(make_borders(character -> textwidth(character) == 0))"

    # The same for the characters that take two columns, such as those of Chinese.
    const DOUBLE_WIDTH_BORDERS = "$(make_borders(character -> textwidth(character) == 2))"

    # The ranges of the characters with a lowercase. An entry has the first and the last character, the distance of two characters, and the lowercase of the first one.
    const LOWERCASE_RANGES = "$(make_case_ranges(lowercase))"

    # The same for the characters with an uppercase.
    const UPPERCASE_RANGES = "$(make_case_ranges(uppercase))"

    # The characters for which the two case tables do not give the answer of `isuppercase`, in the form of the letters: those with a large form for
    # titles, and the large letters without a small one.
    const OTHER_UPPERCASE_BORDERS = "$(make_borders(character -> isuppercase(character) != has_only(lowercase, uppercase, character)))"

    # The same for `islowercase`: the small letters without a large one.
    const OTHER_LOWERCASE_BORDERS = "$(make_borders(character -> islowercase(character) != has_only(uppercase, lowercase, character)))"

    # The characters that the start of a name can have, and that are no letters, or that are letters and that it can not have. In the form of the letters.
    const OTHER_NAME_START_BORDERS = "$(make_borders(character -> Base.is_id_start_char(character) != isletter(character)))"

    # The characters that a name can have only behind its first one.
    const NAME_REST_BORDERS = "$(make_borders(character -> Base.is_id_char(character) && !Base.is_id_start_char(character)))"

    # Where the category of the characters changes. An entry has 5 digits for a code point and one digit for the category of the characters from there on, in the numbers of `category_code`.
    const CATEGORIES = "$(make_categories())"

    # group library/grapheme.gl

    # Where the class of the characters for `isgraphemebreak!` changes. An entry has 5 digits for a code point and one digit for the characters from there on: the class, and 20 times their part in the scripts of India.
    # `test/make-character-tables.jl` writes the table from the answers of Julia.
    const GRAPHEME_CLASSES = "$(make_grapheme_classes())"

    # group library/normalform.gl

    # The parts of each character that Unicode also writes with other characters, such as `e` and an accent for `é`. An entry has the character, its first part, and the second one or 0. The first part can have parts too.
    # `test/make-character-tables.jl` writes the three tables from the answers of Julia.
    const CANONICAL_PARTS = "$CANONICAL_PARTS"

    # The characters that two parts give, in the order of the two parts. An entry is the number of the entry of the character in `CANONICAL_PARTS`.
    const JOINED_PARTS = "$JOINED_PARTS"

    # Where the class of the marks changes, and the class from there on. Marks with other classes stand at other sides of their letter, so their order has no meaning. A character that is no such mark has the class 0.
    const MARK_CLASSES = "$MARK_CLASSES"

    # group library/pattern.gl

    # The kinds of the characters as PCRE2 knows them. An entry has the number `16 * first + kind`, and its kind counts up to the first character of the next entry.
    # `test/make-character-tables.jl` writes the table from the answers of stock Julia. The kinds have the numbers of `CharacterSet.kinds`.
    const CHARACTER_KINDS = "$(make_kind_table())"

    # The characters that are equal to more than one other character when the case has no meaning, as PCRE2 knows them, and those that have another case only in `LOWERCASE_RANGES` or `UPPERCASE_RANGES`. An entry
    # has a character and one of the others, or two times the character when it has none.
    const OTHER_CASES = "$(make_other_cases())"

    # group library/operator.gl

    # The class of the operators of one character that is not ASCII. An entry has 5 digits for a code point and a digit for the class of the characters from there on, or `0` for no operator.
    # `test/make-character-tables.jl` writes the table from the answers of Julia.
    const OPERATOR_CLASSES = "$(make_operator_classes())"
    """)
