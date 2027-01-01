# The values that Julia has for code: `GlobalRef` and `Core.svec`. Stock Julia runs the same calls with its own types.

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
    using Core: svec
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

const CODE_BODIES = ["names = $(repr(String.(CODE_NAMES)))\nreturn describe_names(names)"; write_body("$LIST[0]"); write_body("$LIST[3]"); write_bodies(CODE_CALLS)]

# The type of a list stands in the module `Core` of Julia.
forget_module(text) = replace(text, "Core.SimpleVector" => "SimpleVector")

@testset "a GlobalRef and a svec" begin
    @test compare_bodies(CODE_LIBRARY, CODE_FUNCTIONS, CODE_BODIES; julia_head = CODE_HEAD, forget = forget_module) == []
end
