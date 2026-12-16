# The names that the compiler knows. They have the first numbers in each table of names, in the order
# of `FIXED_NAMES`: the keywords, the types, the functions of the language, the names with a role in one
# place, and the operators by their rank. A test compares each constant `NAME_…` with the list.

const FIXED_NAMES = "baremodule begin break catch const continue do else elseif end export false finally for function global if import let local macro module quote return struct true try using while Int UInt8 Int32 UInt32 UInt64 Bool String Ptr{UInt8} Vector Ptr nothing Cvoid length push! pop! copy codeunit ncodeunits div rem xor error ccall mutable abstract primitive type = += -= *= /= //= \\= ^= %= |= &= \$= <<= >>= >>>= ||= &&= := ~ => ? --> <-- <--> || && < > <= >= == != === !== <: >: in isa <| |> : .. + - | ++ * / % & \\ // << >> >>> ^ :: -> ... . ! ' \$ @ ( ) [ ] { } , ; where -- **"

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

const FIRST_TYPE = 30
const NAME_INT = 30
const NAME_UINT8 = 31
const NAME_INT32 = 32
const NAME_UINT32 = 33
const NAME_UINT64 = 34
const LAST_NUMBER_TYPE = 34
const NAME_BOOL = 35
const NAME_STRING = 36
const NAME_POINTER = 37
const LAST_PLAIN_TYPE = 37
const NAME_VECTOR = 38
const NAME_PTR = 39
const NAME_NOTHING = 40                    # what a function gives that gives no value
const NAME_CVOID = 41                      # what a C function gives that gives no value
const LAST_TYPE = 41

const FIRST_FUNCTION = 42
const NAME_LENGTH = 42
const NAME_PUSH = 43
const NAME_POP = 44
const NAME_COPY = 45
const NAME_CODEUNIT = 46
const NAME_NCODEUNITS = 47
const NAME_DIV = 48
const NAME_REM = 49
const NAME_XOR = 50
const NAME_ERROR = 51
const NAME_CCALL = 52
const LAST_FUNCTION = 52

const NAME_MUTABLE = 53
const NAME_ABSTRACT = 54
const NAME_PRIMITIVE = 55
const NAME_TYPE = 56

const FIRST_SIGN = 57
const NAME_ASSIGN = 57
const LAST_ASSIGNMENT = 75
const NAME_PAIR = 76
const NAME_QUESTION = 77
const LAST_ARROW = 80
const NAME_OR = 81
const NAME_AND = 82
const NAME_LESS = 83
const NAME_GREATER = 84
const NAME_LESS_EQUAL = 85
const NAME_GREATER_EQUAL = 86
const NAME_EQUAL = 87
const NAME_NOT_EQUAL = 88
const NAME_SUBTYPE = 91
const NAME_SUPERTYPE = 92
const LAST_COMPARISON = 94
const LAST_PIPE = 96
const NAME_COLON = 97
const LAST_RANGE = 98
const NAME_PLUS = 99
const NAME_MINUS = 100
const NAME_BAR = 101
const LAST_SUM = 102
const NAME_TIMES = 103
const NAME_AMPERSAND = 106
const LAST_PRODUCT = 107
const NAME_RATIONAL = 108
const NAME_SHIFT_LEFT = 109
const NAME_SHIFT_RIGHT = 111
const LAST_SHIFT = 111
const NAME_POWER = 112
const NAME_DECLARE = 113
const NAME_ARROW = 114
const NAME_DOTS = 115
const NAME_DOT = 116
const NAME_NOT = 117
const NAME_QUOTE_SIGN = 118
const NAME_DOLLAR = 119
const NAME_AT = 120
const NAME_LEFT_PARENTHESIS = 121
const NAME_RIGHT_PARENTHESIS = 122
const NAME_LEFT_BRACKET = 123
const NAME_RIGHT_BRACKET = 124
const NAME_LEFT_BRACE = 125
const NAME_RIGHT_BRACE = 126
const NAME_COMMA = 127
const NAME_SEMICOLON = 128
const NAME_WHERE = 129
const LAST_SIGN = 131

const NAME_TILDE = 75
const NAME_IN = 93
const NAME_ISA = 94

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
