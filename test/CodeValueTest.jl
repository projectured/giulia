# What the parser of Julia takes from `Core` and `Base` for its own values: `GlobalRef`, `Core.svec`, and the types of the large numbers. Stock Julia runs the same calls with its own types.

load_helpers("LibraryCalls")

# The library has no type for a module, so this program gives its own value for `Core` and for `Base`. Stock Julia has the modules.
const CODE_LIBRARY = CALL_LIBRARY * read_groups("operator.gl", "codeunits.gl", "encoding.gl", "iterator.gl", "core.gl") * """
    struct NamedModule
        name::Symbol
    end
    function Base.show(io::IO, mod::NamedModule)::Nothing
        print(io, mod.name)
        return nothing
    end
    function get_module(name::Symbol)::NamedModule
        return NamedModule(name)
    end
    """

const CODE_HEAD = """
    using Core: svec, SimpleVector
    get_module(name) = getfield(Main, name)
    """

"Names of each kind: words, operators, operators that only the syntax has, and names that a program can write only as `var\"...\"`."
const CODE_NAMES = [split("x é in isa var true false mutable abstract public baremodule begin break catch const continue do else elseif end export finally for function global if import let local macro module " *
                          "quote return struct try using while + - * / \\ ^ % & | ! ~ < > <= >= == != === !== => <: >: // << >> >>> .. : ' ÷ ⊻ ∘ √ × +₁ && || = += -= *= /= //= \\= ^= ÷= %= <<= >>= >>>= " *
                          "|= &= ⊻= := . ... -> --> :: ? |> <| \$ \$= 1x @cmd @int128_str"); ["", "a b", "+ -", "a\"b\\", "\\\""]]

const CODE_FUNCTIONS = """
    function describe_names(names::Vector{String})::String
        lines = String[]
        for name in names, dot in ("", ".")
            reference = GlobalRef(get_module(:Core), Symbol(dot, name))
            push!(lines, string(dot, name, " gives ", reference, " and ", repr(reference)))
        end
        return join(lines, "\\n")
    end
    function compare_open_values(one, two)::String
        return string(one == two, one === two, isequal(one, two), hash(one) == hash(two), length(Set(Any[one, two])))
    end
    function count_items(items)::Int
        count = 0
        for item in items
            count += item === nothing ? 1 : 10
        end
        return count
    end
    # Code for each value, as a hook of the parser gives one.
    function hide(value)::Any
        return value
    end
    function take_two(value)::String
        first, second = value
        return string(first, " ", second)
    end
    # Code of C gives the address of a text and its size. Each other value is the text.
    function read_code(code)
        if code isa SimpleVector
            (address, count) = code
            code = String(unsafe_wrap(Array, address, count))
        end
        return code
    end
    function describe_refused_code(code)::String
        try
            return string(read_code(code))
        catch exception
            return string(exception isa MethodError)
        end
    end
    """

const REFERENCE = "GlobalRef(get_module(:Core), :x)"
const LIST = "svec(nothing, 3)"

"Two values that are equal in Julia, or that differ in one part."
const CODE_PAIRS = [REFERENCE => REFERENCE, REFERENCE => "GlobalRef(get_module(:Base), :x)", REFERENCE => "GlobalRef(get_module(:Core), :y)", REFERENCE => ":x", "svec()" => "svec()", LIST => LIST, LIST => "svec(nothing, 4)",
                    LIST => "svec(nothing)", "svec(1, 2)" => "(1, 2)", "svec(1, 2)" => "[1, 2]", "svec(:a, \"b\", 'c')" => "svec(:a, \"b\", 'c')", "svec(svec(:a))" => "svec(svec(:a))",
                    "svec(NaN)" => "svec(NaN)", "svec(0.0)" => "svec(-0.0)"]

const CODE_CALLS = [["string($one == $two)" for (one, two) in CODE_PAIRS]; ["compare_open_values($one, $two)" for (one, two) in CODE_PAIRS];
                    "$REFERENCE.name"; "$REFERENCE.mod"; "[$REFERENCE]"; "($REFERENCE, 1)"; "Dict($REFERENCE => 1)[$REFERENCE]"; "Any[$REFERENCE][1] == $REFERENCE";
                    ["$name($LIST)" for name in ("length", "isempty", "firstindex", "lastindex", "collect", "count_items", "string", "repr", "typeof", "eltype", "keys")];
                    ["$LIST[$place]" for place in ("1", "2", "end", "[2, 1]", "1:1", "2:end", "3:2")];
                    "svec(1, 2) == svec(1.0, 2)"; "svec([1], \"a\") == svec([1], \"a\")"; "svec([1]) === svec([1])"; "isempty(svec())"; "svec()"; "repr(svec(\"a\", 'b', :c, svec(), 1.5, 0x01))";
                    "[$LIST]"; "($LIST, 1)"; "[item for item in $LIST]"; "($LIST...,)"; "svec([1, 2]..., 3)"; "$LIST isa Tuple"; "$LIST isa AbstractVector"]

"Bodies that give the texts of ten values each. So the program has fewer functions, and the test costs less."
write_bodies(calls) = ["return join([$(join(string.("string(", part, ")"), ", "))], \"\\n\")" for part in Iterators.partition(calls, 10)]

"Each body takes the items of a list apart. The first ones know the type of the list, and the others find it in the run."
const TAKEN_LISTS = ["parts, place = svec(Any[:a, 1], 12)\nreturn string(parts, \" \", place)", "one, _, three = svec(1, \"b\", nothing)\nreturn string(one, three)", "list = Any[0, 0]\nlist[2], list[1] = svec(:x, :y)\nreturn string(list)",
                     "parts = svec(1, 2)\ntotal = 0\nfor index in 1:3\none, two = parts\ntotal += one + two * index\nend\nreturn string(total)", "one, two, three = svec(1, 2)\nreturn string(one)",
                     "parts, place = hide(svec(Any[:a, 1], 12))\nreturn string(parts, \" \", place)", "return take_two(svec(1.5, svec()))", "return take_two((1, 'b'))", "return take_two(svec(1))"]

const READ_CODES = ["read_code(\"x\")", "read_code('x')", "describe_refused_code(svec(\"a\", 1))", "describe_refused_code(svec(nothing, nothing))", "describe_refused_code(svec(C_NULL, \"a\"))"]

const CODE_BODIES = ["names = $(repr(String.(CODE_NAMES)))\nreturn describe_names(names)"; write_body("$LIST[0]"); write_body("$LIST[3]"); TAKEN_LISTS; write_bodies([CODE_CALLS; READ_CODES])]

# The type of a list stands in the module `Core` of Julia.
forget_module(text) = replace(text, "Core.SimpleVector" => "SimpleVector")

"Each call makes an array over the memory of C, which Giulia does not have."
const MEMORY_BODIES = ["return read_code(svec(Ptr{UInt8}(C_NULL), 0))", ["return string(unsafe_wrap($type, Ptr{UInt8}(C_NULL), 0))" for type in ("Array", "Vector{UInt8}")]...]

@testset "a GlobalRef, a svec and the code that a svec has" begin
    # Only an array over the memory of C is different from Julia, in both ways of the compile.
    differences = compare_bodies(CODE_LIBRARY, CODE_FUNCTIONS, [CODE_BODIES; MEMORY_BODIES]; julia_head = CODE_HEAD, forget = forget_module)
    @test sort!(first.(differences)) == sort!(repeat(MEMORY_BODIES, 2))
    @test filter(stop -> !startswith(last(last(stop)), "throws `unsafe_wrap` makes an array over the memory of C, which Giulia does not have"), differences) == []
end

const LARGE_LIBRARY = CALL_LIBRARY * read_groups("largenumber.gl")

# The program has a part of the functions that the parser of Julia has for its numbers.
const LARGE_FUNCTIONS = """
    function parse_whole_number(text::String)::Any
        number::Any = tryparse(Int, text)
        if isnothing(number)
            number = tryparse(Int128, text)
            if number === nothing
                number = parse(BigInt, text)
            end
        end
        return number
    end
    function name_large_type(value)::Symbol
        if value isa Union{Int128,UInt128,BigInt}
            return value isa Int128 ? Symbol("@int128_str") : value isa UInt128 ? Symbol("@uint128_str") : Symbol("@big_str")
        end
        return :none
    end
    # The type of the value is open, and most calls make no large number.
    function widen_number(value, count::Int)
        return count <= 22 ? value : count <= 31 ? UInt128(value) : count <= 40 ? Int128(value) : BigInt(value)
    end
    function describe_refused(value, count::Int)::String
        try
            return string(widen_number(value, count))
        catch exception
            return string(exception isa MethodError)
        end
    end
    function add_open_numbers(one::Integer, two::Signed)::Any
        return one + two * 2
    end
    """
const LARGE_CALLS = ["parse_whole_number(\"12\")", "parse_whole_number(\"-9223372036854775808\")", "join([name_large_type(value) for value in Any[1, 0x01, 2.5, \"a\", nothing, true, 'c']])",
                     "(Int128 <: Signed, UInt128 <: Unsigned, BigInt <: Signed, Int128 <: Unsigned, BigInt <: AbstractFloat)", "(Int128, UInt128, BigInt)", "add_open_numbers(Any[0x01][1], Any[2][1])",
                     "(isconcretetype(Int128), isbitstype(UInt128), ismutabletype(BigInt), isbitstype(BigInt))", "Int128[]", "sum([1, 2])", "widen_number(3, 4)", "widen_number(\"a\", 4)", "describe_refused(\"a\", 30)", "describe_refused(\"a\", 40)", "describe_refused(nothing, 50)", "Any[1][1] isa Signed"]
"Each call makes a number with a type that Giulia has no numbers of."
const LARGE_STOPS = ["parse_whole_number(\"9223372036854775808\")", "Int128(5)", "UInt128(0x05)", "BigInt(5)", "Any[BigInt][1](5)", "parse(UInt128, \"0x1ffffffffffffffff\")", "parse(BigInt, \"12\"; base = 8)",
                     "widen_number(3, 30)", "widen_number(2.0, 40)", "widen_number('a', 50)", "tryparse(BigInt, \"12\")", "tryparse(Any[UInt128][1], SubString(\"12\", 1))"]

@testset "no value has a type for numbers with more than 64 bits, and a call that would make one stops" begin
    # Each other call gives what it gives in Julia, so only the calls that stop are different, in both ways of the compile.
    differences = compare_bodies(LARGE_LIBRARY, LARGE_FUNCTIONS, write_body.([LARGE_CALLS; LARGE_STOPS]))
    @test sort!(first.(differences)) == sort!(repeat(write_body.(LARGE_STOPS), 2))
    @test filter(stop -> !occursin(r"^throws `U?(Int128|BigInt)` is a type for numbers with more than 64 bits, which Giulia does not have", last(last(stop))), differences) == []
end
