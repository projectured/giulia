# Writes the tables of characters of `library/character.gl` from the functions of Julia: which characters are letters, which ones have no width or a
# double width, the other case of a character, which ones are large or small letters, and which ones a name can have. Run it with the version of Julia that the tests compare with, and give the output to the
# branch `library` of a store:
#
#   julia test/make-character-tables.jl | store/giulia set library --from <program> library/character.gl
#
# The test of the library compares each character with Julia, so it fails when a new version of Julia has other tables.

# `Char(code)` exists up to this number. The last code point of Unicode is lower, and Julia answers for each number.
const LAST_CODE = 0x1fffff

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

"Whether a character has the other case of one kind only: a large letter has a lowercase and is its own uppercase."
has_only(change, other, character) = change(character) != character && other(character) == character

print("""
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
    """)
