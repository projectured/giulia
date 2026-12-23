# Checks the tables of names of the compiler against those of Julia, and its numbers against those of the run process.

# The constants whose name is not the text itself. A name that only the compiler has starts with a `%`.
const SIGN_TEXTS = Dict(
    "ASSIGN" => "=", "PAIR" => "=>", "QUESTION" => "?", "OR" => "||", "AND" => "&&", "LESS" => "<", "EQUAL" => "==", "SUBTYPE" => "<:",
    "SUPERTYPE" => ">:", "COLON" => ":", "PLUS" => "+", "MINUS" => "-", "TIMES" => "*", "AMPERSAND" => "&", "RATIONAL" => "//", "POWER" => "^",
    "DECLARE" => "::", "ARROW" => "->", "DOTS" => "...", "DOT" => ".", "NOT" => "!", "QUOTE_SIGN" => "'", "DOLLAR" => "\$", "AT" => "@",
    "LEFT_PARENTHESIS" => "(", "RIGHT_PARENTHESIS" => ")", "LEFT_BRACKET" => "[", "RIGHT_BRACKET" => "]", "LEFT_BRACE" => "{", "RIGHT_BRACE" => "}",
    "COMMA" => ",", "SEMICOLON" => ";", "TILDE" => "~", "BAR" => "|", "GREATER" => ">", "GREATER_EQUAL" => ">=", "LESS_EQUAL" => "<=",
    "NOT_EQUAL" => "!=", "SHIFT_LEFT" => "<<", "SHIFT_RIGHT" => ">>>", "PUSH" => "push!", "UNSAFE_STORE" => "unsafe_store!", "SETINDEX" => "setindex!", "POP" => "pop!", "POPFIRST" => "popfirst!", "FIX_ADDRESS" => "fix_address!", "FREE_ADDRESS" => "free_address!", "GC" => "GC.gc", "POINTER" => "Ptr{UInt8}",
    "UINT8" => "UInt8", "UINT16" => "UInt16", "UINT32" => "UInt32", "UINT64" => "UInt64", "NOTHING_TYPE" => "Nothing", "NTUPLE" => "NTuple", "NAMED_TUPLE" => "NamedTuple", "STRING_CALL" => "string", "DATA_TYPE" => "DataType", "TYPE_TYPE" => "Type",
    "ERROR_EXCEPTION" => "ErrorException", "BOUNDS_ERROR" => "BoundsError", "STRING_INDEX_ERROR" => "StringIndexError", "DIVIDE_ERROR" => "DivideError", "STACK_OVERFLOW_ERROR" => "StackOverflowError",
    "INEXACT_ERROR" => "InexactError", "OVERFLOW_ERROR" => "OverflowError", "DOMAIN_ERROR" => "DomainError", "ARGUMENT_ERROR" => "ArgumentError", "METHOD_ERROR" => "MethodError",
    "UNDEF_KEYWORD_ERROR" => "UndefKeywordError", "CODE_POINT_ERROR" => "Base.CodePointError{UInt32}", "INVALID_CHAR_ERROR" => "Base.InvalidCharError{Char}",
    "ABSTRACT_FLOAT" => "AbstractFloat", "ABSTRACT_STRING" => "AbstractString", "ABSTRACT_CHAR" => "AbstractChar",
    "FIELD_ERROR" => "FieldError", "CONDITION_ERROR" => "ConditionError", "WEAK_REFERENCE" => "WeakRef", "SCOPED_VALUE" => "ScopedValue", "FUNCTION_TYPE" => "Function", "TYPE_ERROR" => "TypeError", "UNDEF_REF_ERROR" => "UndefRefError", "BACKTRACE" => "Base.Backtrace",
    "INTERRUPT_EXCEPTION" => "InterruptException", "TASK_FAILED_EXCEPTION" => "TaskFailedException", "CONDITION" => "Base.Condition", "IS_EMPTY" => "Base.isempty", "IO" => "IO", "IO_BUFFER" => "IOBuffer", "IO_CONTEXT" => "IOContext", "TAKE" => "Base.take!", "GET" => "Base.get", "ADD_WAITER" => "Base._wait2", "ASYNC" => "@async",
    "IDENTICAL" => "===", "NOT_IDENTICAL" => "!==", "DIVIDE" => "/", "NAN" => "NaN", "NAN32" => "NaN32", "C_NULL" => "C_NULL")

"The names that no function can have: the types that `Core` and `Base` give to each module, and the two functions of each module."
function find_julia_names()
    types = [string(name) for owner in (Core, Base) for name in names(owner) if isdefined(owner, name) && getglobal(owner, name) isa Type]
    return sort!(unique!([types; "eval"; "include"]))
end

@testset "the names of the compiler" begin
    table = Compiler.make_names()
    constants = [string(name)[6:end] => getglobal(Compiler, name) for name in names(Compiler; all = true) if startswith(string(name), "NAME_")]
    @test length(constants) > 60
    has_text(constant, text) = chopprefix(text, r"%(?=.)") == get(SIGN_TEXTS, constant, lowercase(constant)) || text == titlecase(constant)
    @test [constant => table.texts[number] for (constant, number) in constants if !has_text(constant, table.texts[number])] == []
    @test filter(!isempty, split(Compiler.JULIA_NAMES, ' ')) == find_julia_names()
    # Two operators have the same order as in Julia. `<|` is not in the language, so its rank only has to be close.
    signs = filter(sign -> sign != "<|" && Base.operator_precedence(Symbol(sign)) > 0 && Compiler.get_rank(Compiler.find_number(table, sign)) > 0, table.texts)
    @test length(signs) > 45
    @test all(sign(Compiler.get_rank(Compiler.find_number(table, one)) - Compiler.get_rank(Compiler.find_number(table, other))) ==
              sign(Base.operator_precedence(Symbol(one)) - Base.operator_precedence(Symbol(other))) for one in signs, other in signs)
end

"The constants of the enums of a text in C whose value is a plain number, or the one after the constant before."
function read_enum_numbers(text)
    numbers = Dict{String,Int}()
    for enum in eachmatch(r"\benum\s*\w*\s*\{([^}]*)\}", replace(text, r"//[^\n]*" => ""))
        number = -1
        for item in split(enum[1], ',')
            name, value = match(r"^\s*(\w+)\s*(?:=\s*(.*?))?\s*$"s, item)
            number = value === nothing ? (number === nothing ? nothing : number + 1) : tryparse(Int, value)
            number === nothing || (numbers[name] = number)
        end
    end
    return numbers
end

# The run process has a list of its own for each kind of number that the compiler writes into the code or into a description.
@testset "the run process gives each number the meaning that the compiler gives it" begin
    numbers = read_enum_numbers(read(joinpath(dirname(@__DIR__), "runtime", "Runtime.h"), String))
    shared = filter(name -> isdefined(Compiler, Symbol(name)), sort!(collect(keys(numbers))))
    @test all(start -> any(startswith(start), shared), ("FACT_", "FAULT_", "VALUE_", "DESCRIPTION_", "PART_", "ARGUMENT_"))
    @test [name => numbers[name] for name in shared if numbers[name] != getglobal(Compiler, Symbol(name))] == []
end
