# A small engine for regular expressions, written as a function of the library of Giulia would be: arrays of numbers, no C function and no
# pointer. It is a probe for part 4.5 of plan/pending/the-language-gets-the-values-of-julia.md, and no part of the library.
#
# `read_pattern(text, flags)` gives a `Pattern`, or throws the error of Julia. `find_match(pattern, text, start)` gives the places of the match
# and of its groups. The rules are those of PCRE2 with the options of Julia: `UTF`, `UCP`, `MATCH_INVALID_UTF` and `ALT_BSUX`.

module OwnRegularExpression

struct PatternError <: Exception
    reason::String
    offset::Int
end

Base.showerror(io::IO, exception::PatternError) = print(io, "PCRE compilation error: ", exception.reason, " at offset ", exception.offset)

struct TooManySteps <: Exception end

# ---- The sets of characters ----

# A class is a set of the categories of Unicode, one bit for each category number of Julia.
const LETTER = Int(0b111110)
const NUMBER = Int(0b111000000000)
const WORD = LETTER | 1 << 6 | NUMBER | 1 << 12          # with the marks without a width and the characters that join, such as `_`
const DIGIT = 1 << 9
const SPACE = 7 << 23
const EACH_CATEGORY = 1 << 31 - 1

# The members below 128 are bits, so a test of an ASCII character reads one bit. The others are ranges and classes.
mutable struct CharacterSet
    low::UInt64
    high::UInt64
    ranges::Vector{Int}          # first, last, first, last, …
    classes::Int
    is_negated::Bool             # for the characters from 128 on; the bits have the negation already
end

make_set() = CharacterSet(0, 0, Int[], 0, false)

# The category of each character as PCRE2 knows it. The library would have a table for `\w` and one for `\d`, which a script writes from the same
# answers. The categories of the functions `isletter` and `isdigit` of Julia are newer: they know 12,500 letters more.
function make_category_table()
    table = zeros(UInt8, 0x110000)
    characters = String([Char(code) for code in 0:0x10ffff if !(0xd800 <= code <= 0xdfff)])
    for (number, name) in enumerate(("Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No", "Pc", "Pd", "Ps", "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk",
                                     "So", "Zs", "Zl", "Zp", "Cc", "Cf", "Cs", "Co"))
        for found in eachmatch(Regex("\\p{$name}+"), characters)
            table[(Int(first(found.match)) + 1):(Int(last(found.match)) + 1)] .= number
        end
    end
    return table
end

const CATEGORIES = make_category_table()

find_category(character::Int) = character == 0x85 || character == 0x180e || 9 <= character <= 13 ? 23 : Int(CATEGORIES[character + 1])

is_in_class(class::Int, character::Int) = (class >> find_category(character)) & 1 == 1
is_word_character(character::Int) = character < 128 ? 48 <= character <= 57 || 65 <= character <= 90 || 97 <= character <= 122 || character == 95 : is_in_class(WORD, character)

function add_character!(set::CharacterSet, character::Int)
    if character < 64
        set.low |= UInt64(1) << character
    elseif character < 128
        set.high |= UInt64(1) << (character - 64)
    else
        push!(set.ranges, character, character)
    end
end

function list_cases(character::Int)
    character > 0x10ffff && return Int[]
    cases = Int[]
    lower = Int(Base.Unicode.lowercase(Char(character)))
    for candidate in (lower, Int(Base.Unicode.uppercase(Char(character))), Int(Base.Unicode.uppercase(Char(lower))), Int(Base.Unicode.titlecase(Char(character))))
        candidate != character && !(candidate in cases) && push!(cases, candidate)
    end
    for group in ((0x4b, 0x6b, 0x212a), (0x53, 0x73, 0x17f), (0xe5, 0xc5, 0x212b))
        if character in group
            for candidate in group
                candidate != character && !(Int(candidate) in cases) && push!(cases, Int(candidate))
            end
        end
    end
    return cases
end

function add_range!(set::CharacterSet, first::Int, last::Int, is_caseless::Bool)
    for character in first:min(last, 127)
        add_character!(set, character)
    end
    last >= 128 && push!(set.ranges, max(first, 128), last)
    if is_caseless
        for character in first:last, other in list_cases(character)
            add_character!(set, other)
        end
    end
end

function add_class!(set::CharacterSet, class::Int)
    for character in 0:127
        is_in_class(class, character) && add_character!(set, character)
    end
    set.classes |= class
end

function negate!(set::CharacterSet)
    set.low = ~set.low
    set.high = ~set.high
    set.is_negated = true
    return set
end

function has_character(set::CharacterSet, character::Int)
    character < 64 && return (set.low >> character) & 1 == 1
    character < 128 && return (set.high >> (character - 64)) & 1 == 1
    return has_wide_character(set, character)
end

function has_wide_character(set::CharacterSet, character::Int)
    is_member = false
    for place in 1:2:length(set.ranges)
        set.ranges[place] <= character <= set.ranges[place + 1] && (is_member = true; break)
    end
    is_member = is_member || set.classes != 0 && is_in_class(set.classes, character)
    return is_member != set.is_negated
end

# ---- The tree of a pattern ----

@enum Kind CHARACTER SET SEQUENCE CHOICE GROUP REPEAT LOOK ATOMIC BACKWARD PLACE LINE_END

const TEXT_START = 1             # ^ and \A
const TEXT_END = 2               # $ and \Z: the end, or before the last \n
const LAST_PLACE = 3             # \z
const LINE_START = 4             # ^ with the flag m
const LINE_STOP = 5              # $ with the flag m
const WORD_EDGE = 6              # \b
const NO_WORD_EDGE = 7           # \B

const GREEDY = 0
const LAZY = 1
const POSSESSIVE = 2

struct Node
    kind::Kind
    number::Int                  # the character, the set, the group, the place, or for a LOOK 1 ahead, 2 not ahead, 3 behind, 4 not behind
    least::Int
    most::Int                    # -1 for no limit
    mode::Int
    parts::Vector{Node}
end
Node(kind::Kind, number::Int) = Node(kind, number, 0, 0, 0, Node[])
Node(kind::Kind, number::Int, parts::Vector{Node}) = Node(kind, number, 0, 0, 0, parts)

mutable struct Reader
    text::String
    place::Int                   # the next byte, from 1
    is_caseless::Bool
    is_multiline::Bool
    has_dot_all::Bool
    is_extended::Bool
    group_count::Int
    names::Vector{Tuple{String,Int}}
    sets::Vector{CharacterSet}
    last_reference::Int
    reference_offset::Int
end

is_at_end(reader::Reader) = reader.place > ncodeunits(reader.text)
peek_byte(reader::Reader) = is_at_end(reader) ? 0 : Int(codeunit(reader.text, reader.place))
starts_with(reader::Reader, part::String) = startswith(SubString(reader.text, reader.place), part)
fail(reader::Reader, reason::String, offset::Int = reader.place - 1) = throw(PatternError(reason, offset))

function read_character!(reader::Reader)
    character = reader.text[reader.place]
    reader.place = nextind(reader.text, reader.place)
    return Int(character)
end

function read_choice!(reader::Reader, depth::Int)
    flags = (reader.is_caseless, reader.is_multiline, reader.has_dot_all, reader.is_extended)
    choices = Node[read_sequence!(reader, depth)]
    while peek_byte(reader) == Int('|')
        reader.place += 1
        push!(choices, read_sequence!(reader, depth))
    end
    reader.is_caseless, reader.is_multiline, reader.has_dot_all, reader.is_extended = flags
    return length(choices) == 1 ? choices[1] : Node(CHOICE, 0, choices)
end

function read_sequence!(reader::Reader, depth::Int)
    parts = Node[]
    while !is_at_end(reader)
        byte = peek_byte(reader)
        byte == Int('|') && break
        if byte == Int(')')
            depth == 0 && fail(reader, "unmatched closing parenthesis", reader.place)
            break
        end
        if reader.is_extended && (byte == 32 || 9 <= byte <= 13)
            reader.place += 1
        elseif reader.is_extended && byte == Int('#')
            while !is_at_end(reader) && read_character!(reader) != 10 end
        elseif starts_with(reader, "\\Q")
            reader.place += 2
            while !is_at_end(reader) && !starts_with(reader, "\\E")
                push!(parts, make_character(reader, read_character!(reader)))
            end
            is_at_end(reader) || (reader.place += 2)
            isempty(parts) || read_repeat!(reader, parts)
        elseif starts_with(reader, "\\E")
            reader.place += 2
        else
            item = read_item!(reader, depth)
            if item !== nothing
                push!(parts, item)
                read_repeat!(reader, parts)
            end
        end
    end
    return length(parts) == 1 ? parts[1] : Node(SEQUENCE, 0, parts)
end

function make_character(reader::Reader, character::Int)
    if reader.is_caseless && !isempty(list_cases(character))
        set = make_set()
        add_range!(set, character, character, true)
        return add_set!(reader, set)
    end
    return Node(CHARACTER, character)
end

function add_set!(reader::Reader, set::CharacterSet)
    push!(reader.sets, set)
    return Node(SET, length(reader.sets))
end

function read_item!(reader::Reader, depth::Int)
    start = reader.place
    character = read_character!(reader)
    character == Int('(') && return read_group!(reader, depth)
    character == Int('[') && return read_set!(reader, start)
    character == Int('\\') && return read_escape!(reader)
    character == Int('^') && return Node(PLACE, reader.is_multiline ? LINE_START : TEXT_START)
    character == Int('$') && return Node(PLACE, reader.is_multiline ? LINE_STOP : TEXT_END)
    if character == Int('.')
        set = make_set()
        reader.has_dot_all || add_character!(set, 10)
        return add_set!(reader, negate!(set))
    end
    if character == Int('*') || character == Int('+') || character == Int('?') || character == Int('{') && find_counts(reader, start) !== nothing
        character == Int('{') && (reader.place = find_counts(reader, start)[3])
        fail(reader, "quantifier does not follow a repeatable item", character == Int('{') ? reader.place - 1 : start)
    end
    return make_character(reader, character)
end

# The numbers of `{2}`, `{2,}`, `{,3}` and `{2,3}`, and the place after them. Another `{` is a character.
function find_counts(reader::Reader, start::Int)
    found = Base.match(r"\G\{[ \t]*(\d*)[ \t]*(,?)[ \t]*(\d*)[ \t]*\}", reader.text, start)      # the library has its own loop here
    found === nothing && return nothing
    isempty(found[1]) && isempty(found[3]) && return nothing
    isempty(found[2]) && !isempty(found[3]) && return nothing
    least = isempty(found[1]) ? 0 : parse(Int, found[1])
    most = isempty(found[2]) ? least : isempty(found[3]) ? -1 : parse(Int, found[3])
    return least, most, start + ncodeunits(found.match)
end

function read_repeat!(reader::Reader, parts::Vector{Node})
    while !is_at_end(reader)
        byte = peek_byte(reader)
        start = reader.place
        if byte == Int('*')
            least, most, next = 0, -1, start + 1
        elseif byte == Int('+')
            least, most, next = 1, -1, start + 1
        elseif byte == Int('?')
            least, most, next = 0, 1, start + 1
        elseif byte == Int('{')
            counts = find_counts(reader, start)
            counts === nothing && return
            least, most, next = counts
            max(least, most) > 65535 && fail(reader, "number too big in {} quantifier", next - 2)
            most != -1 && most < least && fail(reader, "numbers out of order in {} quantifier", next - 2)
        else
            return
        end
        reader.place = next
        mode = GREEDY
        if peek_byte(reader) == Int('?')
            mode = LAZY
            reader.place += 1
        elseif peek_byte(reader) == Int('+')
            mode = POSSESSIVE
            reader.place += 1
        end
        item = pop!(parts)
        if item.kind == PLACE
            fail(reader, "quantifier does not follow a repeatable item", next - 1)
        end
        push!(parts, Node(REPEAT, 0, least, most, mode, Node[item]))
        byte = peek_byte(reader)
        if byte == Int('{') && (counts = find_counts(reader, reader.place)) !== nothing
            counts[2] != -1 && counts[2] < counts[1] && fail(reader, "numbers out of order in {} quantifier", counts[3] - 2)
            fail(reader, "quantifier does not follow a repeatable item", counts[3] - 1)
        end
        (byte == Int('*') || byte == Int('+') || byte == Int('?')) && fail(reader, "quantifier does not follow a repeatable item", reader.place)
        return
    end
end

function read_group!(reader::Reader, depth::Int)
    if peek_byte(reader) != Int('?')
        reader.group_count += 1
        return finish_group!(reader, GROUP, reader.group_count, depth)
    end
    reader.place += 1
    for (sign, kind, number) in ((":", SEQUENCE, 0), ("=", LOOK, 1), ("!", LOOK, 2), ("<=", LOOK, 3), ("<!", LOOK, 4), (">", ATOMIC, 0))
        if starts_with(reader, sign)
            start = reader.place - 2
            reader.place += length(sign)
            node = finish_group!(reader, kind, number, depth)
            number >= 3 && check_behind(reader, node.parts[1], start)
            return node
        end
    end
    if starts_with(reader, "#")
        while !is_at_end(reader) && read_character!(reader) != Int(')') end
        return nothing
    end
    found = Base.match(r"\G(?:P?<|')([A-Za-z_]\w*)[>']", reader.text, reader.place)
    if found !== nothing
        reader.place += ncodeunits(found.match)
        any(entry -> entry[1] == found[1], reader.names) &&
            fail(reader, "two named subpatterns have the same name (PCRE2_DUPNAMES not set)", reader.place - 2)
        reader.group_count += 1
        push!(reader.names, (String(found[1]), reader.group_count))
        return finish_group!(reader, GROUP, reader.group_count, depth)
    end
    return read_flags!(reader, depth)
end

function read_flags!(reader::Reader, depth::Int)
    flags = (reader.is_caseless, reader.is_multiline, reader.has_dot_all, reader.is_extended)
    is_set = true
    while !is_at_end(reader)
        character = read_character!(reader)
        if character == Int('-')
            is_set = false
        elseif character == Int('i')
            reader.is_caseless = is_set
        elseif character == Int('m')
            reader.is_multiline = is_set
        elseif character == Int('s')
            reader.has_dot_all = is_set
        elseif character == Int('x')
            reader.is_extended = is_set
        elseif character == Int(')')
            return nothing                       # the flags hold until the end of the group around them
        elseif character == Int(':')
            node = finish_group!(reader, SEQUENCE, 0, depth)
            reader.is_caseless, reader.is_multiline, reader.has_dot_all, reader.is_extended = flags
            return node
        else
            fail(reader, "unrecognized character after (? or (?-", reader.place - 1)
        end
    end
    fail(reader, "missing closing parenthesis")
end

function finish_group!(reader::Reader, kind::Kind, number::Int, depth::Int)
    inner = read_choice!(reader, depth + 1)
    peek_byte(reader) == Int(')') && !is_at_end(reader) || fail(reader, "missing closing parenthesis")
    reader.place += 1
    return Node(kind, number, Node[inner])
end

function check_behind(reader::Reader, node::Node, start::Int)
    for choice in (node.kind == CHOICE ? node.parts : Node[node])
        compute_width(choice) === nothing && fail(reader, "length of lookbehind assertion is not limited", start)
    end
end

# The count of the characters that each match of a node has, or `nothing`.
function compute_width(node::Node)
    (node.kind == CHARACTER || node.kind == SET) && return 1
    (node.kind == PLACE || node.kind == LOOK) && return 0
    if node.kind == SEQUENCE || node.kind == GROUP || node.kind == ATOMIC
        total = 0
        for part in node.parts
            width = compute_width(part)
            width === nothing && return nothing
            total += width
        end
        return total
    elseif node.kind == CHOICE
        widths = [compute_width(part) for part in node.parts]
        return all(==(widths[1]), widths) ? widths[1] : nothing
    elseif node.kind == REPEAT && node.least == node.most
        width = compute_width(node.parts[1])
        return width === nothing ? nothing : width * node.least
    end
    return nothing
end

function find_class(byte::Int)
    class = byte in (Int('w'), Int('W')) ? WORD : byte in (Int('d'), Int('D')) ? DIGIT : byte in (Int('s'), Int('S')) ? SPACE : 0
    return class != 0 && byte < 97 ? EACH_CATEGORY - class : class
end

const SIMPLE_ESCAPES = Dict(Int('n') => 10, Int('r') => 13, Int('t') => 9, Int('e') => 27, Int('a') => 7, Int('f') => 12)

# The character of an escape that stands for one, or -1.
function read_escaped_character!(reader::Reader, character::Int)
    haskey(SIMPLE_ESCAPES, character) && return SIMPLE_ESCAPES[character]
    count = character == Int('x') ? 2 : character == Int('u') ? 4 : 0
    if count > 0
        stop = reader.place + count - 1
        if stop <= ncodeunits(reader.text) && all(place -> isxdigit(Char(codeunit(reader.text, place))), reader.place:stop)
            number = parse(Int, SubString(reader.text, reader.place, stop); base = 16)
            reader.place = stop + 1
            return number
        end
        return character
    end
    character == Int('U') && return character
    character == Int('0') && return read_octal!(reader)
    is_letter = 65 <= character <= 90 || 97 <= character <= 122
    return is_letter || 48 <= character <= 57 ? -1 : character
end

function read_octal!(reader::Reader)
    number = 0
    for _ in 1:2
        48 <= peek_byte(reader) <= 55 || break
        number = 8 * number + peek_byte(reader) - 48
        reader.place += 1
    end
    return number
end

function read_escape!(reader::Reader)
    is_at_end(reader) && fail(reader, "\\ at end of pattern")
    character = read_character!(reader)
    class = find_class(character)
    if class != 0
        set = make_set()
        add_class!(set, class)
        return add_set!(reader, set)
    end
    character == Int('b') && return Node(PLACE, WORD_EDGE)
    character == Int('B') && return Node(PLACE, NO_WORD_EDGE)
    character == Int('A') && return Node(PLACE, TEXT_START)
    character == Int('Z') && return Node(PLACE, TEXT_END)
    character == Int('z') && return Node(PLACE, LAST_PLACE)
    character == Int('R') && return Node(LINE_END, 0)
    if Int('1') <= character <= Int('9')
        start = reader.place
        number = character - 48
        while 48 <= peek_byte(reader) <= 57
            number = 10 * number + peek_byte(reader) - 48
            reader.place += 1
        end
        if number < 10 || number <= reader.group_count
            reader.last_reference = max(reader.last_reference, number)
            reader.reference_offset = reader.place - 1
            return Node(BACKWARD, number, 0, 0, reader.is_caseless ? 1 : 0, Node[])
        end
        # Another number is the code of a character, with at most three digits from 0 to 7.
        reader.place = start - 1
        character >= Int('8') && (reader.place = start; return make_character(reader, character))
        number = 0
        for _ in 1:3
            48 <= peek_byte(reader) <= 55 || break
            number = 8 * number + peek_byte(reader) - 48
            reader.place += 1
        end
        return make_character(reader, number)
    end
    escaped = read_escaped_character!(reader, character)
    escaped == -1 && fail(reader, "unrecognized character follows \\")
    return make_character(reader, escaped)
end

const NAMED_CLASSES = Dict("alpha" => LETTER, "digit" => DIGIT, "alnum" => LETTER | NUMBER, "upper" => 1 << 1, "lower" => 1 << 2,
                           "space" => SPACE, "word" => WORD)

function read_set!(reader::Reader, start::Int)
    set = make_set()
    is_negated = peek_byte(reader) == Int('^')
    is_negated && (reader.place += 1)
    is_first = true
    while true
        is_at_end(reader) && fail(reader, "missing terminating ] for character class")
        character = read_character!(reader)
        character == Int(']') && !is_first && break
        is_first = false
        if character == Int('[') && peek_byte(reader) == Int(':')
            found = Base.match(r"\G:([a-z]+):\]", reader.text, reader.place)
            if found !== nothing && haskey(NAMED_CLASSES, found[1])
                reader.place += ncodeunits(found.match)
                add_class!(set, NAMED_CLASSES[found[1]])
                continue
            end
        end
        if character == Int('\\')
            is_at_end(reader) && fail(reader, "\\ at end of pattern")
            character = read_character!(reader)
            class = find_class(character)
            if class != 0
                add_class!(set, class)
                if peek_byte(reader) == Int('-') && reader.place < ncodeunits(reader.text) && codeunit(reader.text, reader.place + 1) != UInt8(']')
                    fail(reader, "invalid range in character class", reader.place)
                end
                continue
            end
            character = character == Int('b') ? 8 : read_escaped_character!(reader, character)
            character == -1 && fail(reader, "unrecognized character follows \\")
        end
        last = character
        if peek_byte(reader) == Int('-') && reader.place < ncodeunits(reader.text) && codeunit(reader.text, reader.place + 1) != UInt8(']')
            reader.place += 1
            last = read_character!(reader)
            if last == Int('\\')
                last = read_character!(reader)
                find_class(last) != 0 && fail(reader, "invalid range in character class", reader.place - 1)
                last = last == Int('b') ? 8 : read_escaped_character!(reader, last)
                last == -1 && fail(reader, "unrecognized character follows \\")
            end
            last < character && fail(reader, "range out of order in character class", reader.place - 1)
        end
        add_range!(set, character, last, reader.is_caseless)
    end
    is_negated && negate!(set)
    return add_set!(reader, set)
end

# ---- The program of a pattern ----

const STEP_CHARACTER = 1         # the character
const STEP_SET = 2               # the set
const STEP_CHOICE = 3            # the place of the second way; the first way is the next step
const STEP_JUMP = 4              # the place
const STEP_NOTE = 5              # the slot that gets the place in the text
const STEP_REPEAT = 6            # the set, or -1 - the character; the least, the most, the mode
const STEP_PLACE = 7             # which place
const STEP_LOOK = 8              # the number of the LOOK, the count of the characters before, the place after it
const STEP_ATOMIC = 9            # the place after it
const STEP_BACKWARD = 10         # the group, and 1 when the case has no meaning
const STEP_LINE_END = 11
const STEP_LOOP = 12             # the slot with the place where this pass began, the place of the loop: ends a loop whose pass read nothing
const STEP_END = 13
const STEP_LAZY_CHOICE = 14      # the place of the first way; the second way is the next step

struct Pattern
    text::String
    flags::String
    steps::Vector{Int}
    sets::Vector{CharacterSet}
    group_count::Int
    slot_count::Int
    names::Vector{Tuple{String,Int}}
    is_anchored::Bool
    has_first::Bool              # a match starts with one of the bytes of `first`
    first::NTuple{4,UInt64}
    only_first::Int              # the one byte of ASCII that a match starts with, or -1
    tree::Node
end

mutable struct Writer
    steps::Vector{Int}
    slot_count::Int
end

function read_pattern(text::String, flags::String = "")
    reader = Reader(text, 1, 'i' in flags, 'm' in flags, 's' in flags, 'x' in flags, 0, Tuple{String,Int}[], CharacterSet[], 0, 0)
    tree = read_choice!(reader, 0)
    reader.last_reference > reader.group_count && fail(reader, "reference to non-existent subpattern", reader.reference_offset)
    writer = Writer(Int[], 2 * reader.group_count + 2)
    write_node!(writer, tree)
    push!(writer.steps, STEP_END)
    bytes = UInt64[0, 0, 0, 0]
    can_be_empty = add_first_bytes!(bytes, reader.sets, tree)
    return Pattern(text, flags, writer.steps, reader.sets, reader.group_count, writer.slot_count, reader.names, is_anchored(tree),
                   !can_be_empty, (bytes[1], bytes[2], bytes[3], bytes[4]), can_be_empty ? -1 : find_only_byte(bytes), tree)
end

function find_only_byte(bytes::Vector{UInt64})
    sum(count_ones, bytes) == 1 && bytes[3] == bytes[4] == 0 || return -1
    return bytes[1] != 0 ? trailing_zeros(bytes[1]) : 64 + trailing_zeros(bytes[2])
end

function is_anchored(node::Node)
    node.kind == PLACE && return node.number == TEXT_START
    node.kind == CHOICE && return all(is_anchored, node.parts)
    (node.kind == SEQUENCE || node.kind == GROUP || node.kind == ATOMIC) && return !isempty(node.parts) && is_anchored(node.parts[1])
    return false
end

function add_first_byte!(bytes::Vector{UInt64}, byte::Int)
    bytes[byte >> 6 + 1] |= UInt64(1) << (byte & 63)
end

# Adds each byte that a match of the node can start with. The result says that the node can match an empty text.
function add_first_bytes!(bytes::Vector{UInt64}, sets::Vector{CharacterSet}, node::Node)
    if node.kind == CHARACTER
        add_first_byte!(bytes, Int(codeunit(string(Char(node.number)), 1)))
        return false
    elseif node.kind == SET
        bytes[1] |= sets[node.number].low
        bytes[2] |= sets[node.number].high
        set = sets[node.number]
        if set.is_negated || !isempty(set.ranges) || set.classes != 0
            bytes[3] = bytes[4] = ~UInt64(0)
        end
        return false
    elseif node.kind == LINE_END
        foreach(byte -> add_first_byte!(bytes, byte), 10:13)
        bytes[4] = ~UInt64(0)
        return false
    elseif node.kind == CHOICE
        can_be_empty = false
        for part in node.parts
            can_be_empty |= add_first_bytes!(bytes, sets, part)
        end
        return can_be_empty
    elseif node.kind == REPEAT
        return add_first_bytes!(bytes, sets, node.parts[1]) || node.least == 0
    elseif node.kind == SEQUENCE || node.kind == GROUP || node.kind == ATOMIC
        for part in node.parts
            add_first_bytes!(bytes, sets, part) || return false
        end
        return true
    end
    return true                  # a place, a look, a reference
end

function write_node!(writer::Writer, node::Node)
    steps = writer.steps
    if node.kind == CHARACTER
        push!(steps, STEP_CHARACTER, node.number)
    elseif node.kind == SET
        push!(steps, STEP_SET, node.number)
    elseif node.kind == PLACE
        push!(steps, STEP_PLACE, node.number)
    elseif node.kind == LINE_END
        push!(steps, STEP_LINE_END)
    elseif node.kind == BACKWARD
        push!(steps, STEP_BACKWARD, node.number, node.mode)
    elseif node.kind == SEQUENCE
        foreach(part -> write_node!(writer, part), node.parts)
    elseif node.kind == GROUP
        push!(steps, STEP_NOTE, -node.number)
        write_node!(writer, node.parts[1])
        push!(steps, STEP_NOTE, node.number)
    elseif node.kind == CHOICE
        ends = Int[]
        for (index, part) in enumerate(node.parts)
            if index < length(node.parts)
                push!(steps, STEP_CHOICE, 0)
                next = length(steps)
                write_node!(writer, part)
                push!(steps, STEP_JUMP, 0)
                push!(ends, length(steps))
                steps[next] = length(steps) + 1
            else
                write_node!(writer, part)
            end
        end
        foreach(place -> steps[place] = length(steps) + 1, ends)
    elseif node.kind == LOOK
        choices = node.number >= 3 && node.parts[1].kind == CHOICE ? node.parts[1].parts : node.parts
        push!(steps, STEP_LOOK, node.number, node.number >= 3 ? something(compute_width(choices[1])) : 0, 0)
        after = length(steps)
        write_node!(writer, node.parts[1])
        push!(steps, STEP_END)
        steps[after] = length(steps) + 1
    elseif node.kind == ATOMIC
        push!(steps, STEP_ATOMIC, 0)
        after = length(steps)
        write_node!(writer, node.parts[1])
        push!(steps, STEP_END)
        steps[after] = length(steps) + 1
    else
        write_repeat!(writer, node)
    end
end

function write_repeat!(writer::Writer, node::Node)
    steps = writer.steps
    item = node.parts[1]
    if item.kind == CHARACTER || item.kind == SET
        push!(steps, STEP_REPEAT, item.kind == SET ? item.number : -1 - item.number, node.least, node.most, node.mode)
        return
    end
    if node.mode == POSSESSIVE
        write_node!(writer, Node(ATOMIC, 0, Node[Node(REPEAT, 0, node.least, node.most, GREEDY, node.parts)]))
        return
    end
    choice = node.mode == LAZY ? STEP_LAZY_CHOICE : STEP_CHOICE
    foreach(_ -> write_node!(writer, item), 1:node.least)
    if node.most == -1
        writer.slot_count += 1
        slot = writer.slot_count
        push!(steps, choice, 0)
        start = length(steps) - 1
        push!(steps, STEP_NOTE, 1000 + slot)
        write_node!(writer, item)
        push!(steps, STEP_LOOP, slot, start)
        steps[start + 1] = length(steps) + 1
    else
        ends = Int[]
        for _ in 1:(node.most - node.least)
            push!(steps, choice, 0)
            push!(ends, length(steps))
            write_node!(writer, item)
        end
        foreach(place -> steps[place] = length(steps) + 1, ends)
    end
end

# ---- The search ----

mutable struct Search
    text::String
    slots::Vector{Int}           # the first and the last place of each group, and then the starts of the loops; 0 for none
    stack::Vector{Int}           # three numbers for each way that is left
    count::Int
    step_count::Int
end

const STEP_LIMIT = 10_000_000

# The character at a place and the place after it. The character is -1 at the end and at a byte that is no character.
@inline function read_text(text::String, place::Int)
    place > ncodeunits(text) && return -1, place
    byte = Int(codeunit(text, place))
    byte < 128 && return byte, place + 1
    return read_wide(text, place, byte)
end

function read_wide(text::String, place::Int, byte::Int)
    count = byte >= 0xf0 ? 3 : byte >= 0xe0 ? 2 : 1
    (byte < 0xc2 || byte > 0xf4 || place + count > ncodeunits(text)) && return -1, place + 1
    number = byte & (0x3f >> count)
    for index in 1:count
        next = Int(codeunit(text, place + index))
        next & 0xc0 == 0x80 || return -1, place + 1
        number = number << 6 | next & 0x3f
    end
    (count == 2 && number < 0x800 || count == 3 && number < 0x10000 || number > 0x10ffff || 0xd800 <= number <= 0xdfff) && return -1, place + 1
    return number, place + count + 1
end

# The place of the character before a place, or 0 when there is none.
function find_before(text::String, place::Int)
    start = place - 1
    start < 1 && return 0
    while start > max(1, place - 4) && codeunit(text, start) & 0xc0 == 0x80
        start -= 1
    end
    character, next = read_text(text, start)
    return character == -1 || next != place ? 0 : start
end

function read_before(text::String, place::Int)
    start = find_before(text, place)
    return start == 0 ? -1 : read_text(text, start)[1]
end

function is_at_place(text::String, place::Int, which::Int)
    size = ncodeunits(text)
    which == TEXT_START && return place == 1
    which == TEXT_END && return place == size + 1 || place == size && codeunit(text, place) == 0x0a
    which == LAST_PLACE && return place == size + 1
    which == LINE_START && return place == 1 || codeunit(text, place - 1) == 0x0a && place <= size
    which == LINE_STOP && return place == size + 1 || codeunit(text, place) == 0x0a
    before = read_before(text, place)
    after = read_text(text, place)[1]
    is_edge = (before != -1 && is_word_character(before)) != (after != -1 && is_word_character(after))
    return is_edge == (which == WORD_EDGE)
end

@inline function push_way!(search::Search, first::Int, second::Int, third::Int)
    count = search.count
    count + 3 > length(search.stack) && resize!(search.stack, 2 * length(search.stack))
    search.stack[count + 1] = first
    search.stack[count + 2] = second
    search.stack[count + 3] = third
    search.count = count + 3
end

@inline is_member(sets::Vector{CharacterSet}, item::Int, character::Int) =
    character != -1 && (item < 0 ? character == -1 - item : has_character(sets[item], character))

# Runs the steps from `step` at `place`. The result is the place after the match, or 0. The ways that are left above `base` are dropped.
function run_steps!(search::Search, steps::Vector{Int}, sets::Vector{CharacterSet}, step::Int, place::Int)
    text = search.text
    base = search.count
    while true
        operation = steps[step]
        is_match = true
        if operation == STEP_CHARACTER
            character, next = read_text(text, place)
            is_match = character == steps[step + 1]
            place = next
            step += 2
        elseif operation == STEP_SET
            character, next = read_text(text, place)
            is_match = character != -1 && has_character(sets[steps[step + 1]], character)
            place = next
            step += 2
        elseif operation == STEP_REPEAT
            item, least, most, mode = steps[step + 1], steps[step + 2], steps[step + 3], steps[step + 4]
            count = 0
            limit = mode == LAZY ? least : most
            least_place = place
            while count != limit
                character, next = read_text(text, place)
                is_member(sets, item, character) || break
                place = next
                count += 1
                count == least && (least_place = place)
            end
            search.step_count += count
            is_match = count >= least
            if is_match && mode == LAZY && least != most
                push_way!(search, step, place, most == -1 ? -2 : -2 - (most - least))
            elseif is_match && mode == GREEDY && place > least_place
                push_way!(search, step + 5, least_place, place)
            end
            step += 5
        elseif operation == STEP_NOTE
            number = steps[step + 1]
            slot = number > 1000 ? number - 1000 : number < 0 ? -2 * number + 1 : 2 * number + 2
            if number > 0 && number <= 1000
                # The end of a group. The start waits in the stack form of the slot until the group ends, so an old match of the group stays.
                push_way!(search, -(2 * number + 1), search.slots[2 * number + 1], 0)
                push_way!(search, -slot, search.slots[slot], 0)
                search.slots[2 * number + 1] = search.slots[length(search.slots) - number + 1]
                search.slots[slot] = place
            elseif number < 0
                waiting = length(search.slots) + number + 1
                push_way!(search, -waiting, search.slots[waiting], 0)
                search.slots[waiting] = place
            else
                push_way!(search, -slot, search.slots[slot], 0)
                search.slots[slot] = place
            end
            step += 2
        elseif operation == STEP_CHOICE
            push_way!(search, steps[step + 1], place, -1)
            step += 2
        elseif operation == STEP_LAZY_CHOICE
            push_way!(search, step + 2, place, -1)
            step = steps[step + 1]
        elseif operation == STEP_JUMP
            step = steps[step + 1]
        elseif operation == STEP_LOOP
            step = search.slots[steps[step + 1]] == place ? step + 3 : steps[step + 2]
        elseif operation == STEP_PLACE
            is_match = is_at_place(text, place, steps[step + 1])
            step += 2
        elseif operation == STEP_LOOK
            is_match = look!(search, steps, sets, step, place)
            step = steps[step + 3]
        elseif operation == STEP_ATOMIC
            after = run_steps!(search, steps, sets, step + 2, place)
            is_match = after != 0
            place = after
            step = steps[step + 1]
        elseif operation == STEP_BACKWARD
            first, last = search.slots[2 * steps[step + 1] + 1], search.slots[2 * steps[step + 1] + 2]
            is_match = last != 0
            while is_match && first < last
                wanted, first = read_text(text, first)
                character, place = read_text(text, place)
                is_match = character == wanted || steps[step + 2] == 1 && character != -1 && character in list_cases(wanted)
            end
            step += 3
        elseif operation == STEP_LINE_END
            character, next = read_text(text, place)
            is_match = 10 <= character <= 13 || character == 0x85 || character == 0x2028 || character == 0x2029
            place = character == 13 && read_text(text, next)[1] == 10 ? next + 1 : next
            step += 1
        else
            keep_notes!(search, base)
            return place
        end
        is_match && continue
        step, place = take_way!(search, steps, sets, base)
        step == 0 && return 0
    end
end

# After an atomic part, only the old values of the slots stay in the stack, so a later step back still brings them back.
function keep_notes!(search::Search, base::Int)
    kept = base
    for index in (base + 1):3:search.count
        if search.stack[index] < 0
            search.stack[kept + 1] = search.stack[index]
            search.stack[kept + 2] = search.stack[index + 1]
            search.stack[kept + 3] = search.stack[index + 2]
            kept += 3
        end
    end
    search.count = kept
end

# Takes the last way that is left. The result has the step 0 when there is none.
function take_way!(search::Search, steps::Vector{Int}, sets::Vector{CharacterSet}, base::Int)
    text = search.text
    while search.count > base
        search.step_count += 1
        search.step_count > STEP_LIMIT && throw(TooManySteps())
        search.count -= 3
        first, second, third = search.stack[search.count + 1], search.stack[search.count + 2], search.stack[search.count + 3]
        if first < 0
            search.slots[-first] = second
        elseif third == -1
            return first, second
        elseif third >= 0
            # A repeat of one character gives its last character back.
            place = third - 1
            while codeunit(text, place) & 0xc0 == 0x80
                place -= 1
            end
            if steps[first] == STEP_CHARACTER && steps[first + 1] < 128
                wanted = UInt8(steps[first + 1])
                while place > second && codeunit(text, place) != wanted
                    place -= 1
                end
            end
            place > second && push_way!(search, first, second, place)
            return first, place
        else
            # A lazy repeat reads one character more.
            character, next = read_text(text, second)
            if is_member(sets, steps[first + 1], character)
                third == -2 ? push_way!(search, first, next, -2) : third < -3 && push_way!(search, first, next, third + 1)
                return first + 5, next
            end
        end
    end
    return 0, 0
end

function look!(search::Search, steps::Vector{Int}, sets::Vector{CharacterSet}, step::Int, place::Int)
    number = steps[step + 1]
    start = place
    for _ in 1:steps[step + 2]
        start = find_before(search.text, start)
        start == 0 && return number == 4
    end
    base = search.count
    after = run_steps!(search, steps, sets, step + 4, start)
    if number == 2 || number == 4
        # What a part that must not match noted does not count.
        while search.count > base
            search.count -= 3
            search.stack[search.count + 1] < 0 && (search.slots[-search.stack[search.count + 1]] = search.stack[search.count + 2])
        end
        return after == 0
    end
    return after != 0
end

# The place of the first such byte from `place` on, or the place after the text. The library calls `memchr` too.
function find_byte(text::String, place::Int, byte::Int)
    place > ncodeunits(text) && return place
    start = pointer(text)
    found = GC.@preserve text ccall(:memchr, Ptr{UInt8}, (Ptr{UInt8}, Cint, Csize_t), start + place - 1, byte, ncodeunits(text) - place + 1)
    return found == C_NULL ? ncodeunits(text) + 1 : Int(found - start) + 1
end

# The places of the first match from `start` on: the first place and the place after it, and the same for each group. 0 stands for a group without a match.
# `is_anchored` allows only a match at `start`, and `not_empty` refuses an empty one there.
function find_match(pattern::Pattern, text::String, start::Int, is_anchored::Bool = false, not_empty::Bool = false)
    group_count = pattern.group_count
    search = Search(text, zeros(Int, pattern.slot_count + group_count), Vector{Int}(undef, 48), 0, 0)
    size = ncodeunits(text)
    place = start
    first = pattern.first
    while place <= size + 1
        if pattern.has_first
            if pattern.only_first >= 0
                place = find_byte(text, place, pattern.only_first)
            end
            while place <= size
                byte = Int(codeunit(text, place))
                (first[byte >> 6 + 1] >> (byte & 63)) & 1 == 1 && break
                place = byte < 128 ? place + 1 : read_wide(text, place, byte)[2]
            end
            place > size && return nothing
            is_anchored && place != start && return nothing
        end
        search.count = 0
        after = run_steps!(search, pattern.steps, pattern.sets, 1, place)
        if after != 0 && !(not_empty && after == start)
            search.slots[1] = place
            search.slots[2] = after
            return search.slots
        end
        (is_anchored || pattern.is_anchored) && return nothing
        place = place > size ? place + 1 : read_text(text, place)[2]
    end
    return nothing
end

struct Match
    match::SubString{String}
    captures::Vector{Union{Nothing,SubString{String}}}
    offset::Int
    offsets::Vector{Int}
    pattern::Pattern
end

# The function `match` of the library, with this engine.
function match_text(pattern::Pattern, text::String, start::Int = 1, is_anchored::Bool = false, not_empty::Bool = false)
    slots = find_match(pattern, text, start, is_anchored, not_empty)
    slots === nothing && return nothing
    captures = Union{Nothing,SubString{String}}[]
    offsets = Int[]
    for group in 1:pattern.group_count
        first, after = slots[2 * group + 1], slots[2 * group + 2]
        push!(captures, after == 0 ? nothing : SubString(text, first, prevind(text, after)))
        push!(offsets, after == 0 ? 0 : first)
    end
    return Match(SubString(text, slots[1], prevind(text, slots[2])), captures, slots[1], offsets, pattern)
end

has_match(pattern::Pattern, text::String) = find_match(pattern, text, 1) !== nothing

end
