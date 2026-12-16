# The names that the compiler knows. They have the first numbers in each table of names, in the order
# of `FIXED_NAMES`: the keywords, the types, the names with a role in one place, and the operators by
# their rank. A test compares each constant `NAME_…` with the list.

const FIXED_NAMES = "baremodule begin break catch const continue do else elseif end export false finally for function global if import let local macro module quote return struct true try using while Int Bool mutable abstract primitive type = += -= *= /= //= \\= ^= %= |= &= \$= <<= >>= >>>= ||= &&= := ~ => ? --> <-- <--> || && < > <= >= == != === !== <: >: in isa <| |> : .. + - | ++ * / % & \\ // << >> >>> ^ :: -> ... . ! ' \$ @ ( ) [ ] { } , ; where -- **"

const NAME_BAREMODULE = 1
const NAME_BEGIN = 2
const NAME_BREAK = 3
const NAME_CATCH = 4
const NAME_CONST = 5
const NAME_CONTINUE = 6
const NAME_DO = 7
const NAME_ELSE = 8
const NAME_ELSEIF = 9
const NAME_END = 10
const NAME_EXPORT = 11
const NAME_FALSE = 12
const NAME_FINALLY = 13
const NAME_FOR = 14
const NAME_FUNCTION = 15
const NAME_GLOBAL = 16
const NAME_IF = 17
const NAME_IMPORT = 18
const NAME_LET = 19
const NAME_LOCAL = 20
const NAME_MACRO = 21
const NAME_MODULE = 22
const NAME_QUOTE = 23
const NAME_RETURN = 24
const NAME_STRUCT = 25
const NAME_TRUE = 26
const NAME_TRY = 27
const NAME_USING = 28
const NAME_WHILE = 29
const LAST_KEYWORD = 29

const NAME_INT = 30
const NAME_BOOL = 31
const NAME_MUTABLE = 32
const NAME_ABSTRACT = 33
const NAME_PRIMITIVE = 34
const NAME_TYPE = 35

const FIRST_SIGN = 36
const NAME_ASSIGN = 36
const LAST_ASSIGNMENT = 54
const NAME_PAIR = 55
const NAME_QUESTION = 56
const LAST_ARROW = 59
const NAME_OR = 60
const NAME_AND = 61
const NAME_LESS = 62
const NAME_EQUAL = 66
const NAME_SUBTYPE = 70
const NAME_SUPERTYPE = 71
const LAST_COMPARISON = 73
const LAST_PIPE = 75
const NAME_COLON = 76
const LAST_RANGE = 77
const NAME_PLUS = 78
const NAME_MINUS = 79
const LAST_SUM = 81
const NAME_TIMES = 82
const NAME_AMPERSAND = 85
const LAST_PRODUCT = 86
const NAME_RATIONAL = 87
const LAST_SHIFT = 90
const NAME_POWER = 91
const NAME_DECLARE = 92
const NAME_ARROW = 93
const NAME_DOTS = 94
const NAME_DOT = 95
const NAME_NOT = 96
const NAME_QUOTE_SIGN = 97
const NAME_DOLLAR = 98
const NAME_AT = 99
const NAME_LEFT_PARENTHESIS = 100
const NAME_RIGHT_PARENTHESIS = 101
const NAME_LEFT_BRACKET = 102
const NAME_RIGHT_BRACKET = 103
const NAME_LEFT_BRACE = 104
const NAME_RIGHT_BRACE = 105
const NAME_COMMA = 106
const NAME_SEMICOLON = 107
const NAME_WHERE = 108
const LAST_SIGN = 110

const NAME_TILDE = 54
const NAME_IN = 72
const NAME_ISA = 73

const RANK_ASSIGNMENT = 1
const RANK_PAIR = 2
const RANK_CONDITIONAL = 3
const RANK_ARROW = 4
const RANK_OR = 5
const RANK_AND = 6
const RANK_COMPARISON = 7
const RANK_PIPE = 8
const RANK_RANGE = 9
const RANK_SUM = 10
const RANK_PRODUCT = 11
const RANK_RATIONAL = 12
const RANK_SHIFT = 13
const RANK_POWER = 14

# A table of names with the fixed names in it.
function make_names()
    names = make_text_table()
    first = 1
    for index in 1:(ncodeunits(FIXED_NAMES) + 1)
        if index > ncodeunits(FIXED_NAMES) || get_byte(FIXED_NAMES, index) == 32
            get_number!(names, get_text_part(FIXED_NAMES, first, index - 1))
            first = index + 1
        end
    end
    return names
end

# The rank of an operator between two values, or 0 for each other name. A higher rank binds first.
function get_rank(name::Int)
    if name < FIRST_SIGN || name > NAME_POWER
        return 0
    elseif name <= LAST_ASSIGNMENT
        return RANK_ASSIGNMENT
    elseif name == NAME_PAIR
        return RANK_PAIR
    elseif name == NAME_QUESTION
        return RANK_CONDITIONAL
    elseif name <= LAST_ARROW
        return RANK_ARROW
    elseif name == NAME_OR
        return RANK_OR
    elseif name == NAME_AND
        return RANK_AND
    elseif name <= LAST_COMPARISON
        return RANK_COMPARISON
    elseif name <= LAST_PIPE
        return RANK_PIPE
    elseif name <= LAST_RANGE
        return RANK_RANGE
    elseif name <= LAST_SUM
        return RANK_SUM
    elseif name <= LAST_PRODUCT
        return RANK_PRODUCT
    elseif name == NAME_RATIONAL
        return RANK_RATIONAL
    elseif name <= LAST_SHIFT
        return RANK_SHIFT
    end
    return RANK_POWER
end
