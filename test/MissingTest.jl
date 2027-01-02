# `missing`, the value of Julia for "nothing is here". Each call is compared with stock Julia. An operation that gives `missing` in Julia ends the run, or it is an error of the edit when the
# compiler knows the types.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const MISSING = """
    const missing = Missing()
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    function Base.:(==)(first::Label, second::Label)
        return first.size == second.size
    end
    function Base.isless(first::Label, second::Label)
        return first.size < second.size
    end
    struct Cell
        value::Union{Missing,Nothing,Float32}
    end
    mutable struct Slot
        value::Union{Missing,Float64}
        other::Any
    end
    struct Box{T}
        value::T
    end
    struct Mark
        size::Int
    end
    function Base.:(==)(first::Mark, second::Missing)
        return true
    end
    function Base.:(==)(first::Missing, second::Mark)
        return false
    end
    function Base.:<(first::Mark, second::Missing)
        return true
    end
    function Base.:+(first::Mark, second::Missing)
        return first.size
    end
    function Base.length(value::Mark)
        return value.size
    end
    mutable struct Empty
        size::Int
        value::Union{Missing,Nothing,Int}
        text::Union{Missing,String}
        function Empty()
            return new(1)
        end
    end
    mutable struct Room{T}
        size::Int
        value::Union{Missing,T}
        function Room{T}() where {T}
            return new{T}(1)
        end
    end
    function make_room(::Type{T}) where {T}
        return Room{T}()
    end
    function make_new_items(::Type{T}) where {T}
        return Vector{T}(undef, 2)
    end
    function hide(value::Any)::Any
        return value
    end
    function pick(value::Missing)
        return "missing"
    end
    function pick(value::Item)
        return "an item"
    end
    function pick(value)
        return "another value"
    end
    function get_or_zero(value::Union{Missing,Int})
        if value === missing
            return 0
        end
        return value + 1
    end
    function find_label(name::String, default = missing)
        if name == "a"
            return Label(1)
        end
        return default
    end
    function find_size(; size::Union{Missing,Int} = missing)
        if size === missing
            return "none"
        end
        return string(size)
    end
    function set_value(value)
        slot = Slot(1, 2)
        slot.value = value
        slot.other = value
        return slot
    end
    function count_missing(items::Vector)
        found = 0
        for item in items
            if item === missing
                found = found + 1
            end
        end
        return found
    end
    function choose(value)
        if value
            return 1
        end
        return 2
    end
    function call_one(action, value)
        return action(value)
    end
    function call_two(action, value, other)
        return action(value, other)
    end
    function give_int(value)::Int
        return value
    end
    function give_maybe(value)::Union{Missing,Float32}
        return value
    end
    function make_choices(value)
        return Union{Missing,Float32}[value, 2, missing]
    end
    function get_maybe(::Type{T}) where {T}
        return Union{T,Missing}
    end
    function find_rest(::Type{T}) where {T}
        return T
    end
    function find_rest(::Type{Union{Missing,T}}) where {T}
        return T
    end
    function find_rest(::Type{Missing})
        return Union{}
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(typeof(exception))
        end
    end
    """

@testset "`missing` is a value" begin
    questions = ["#", "typeof(#)", "string(#)", "string(\"a\", #, 1)", "pick(#)", "get_or_zero(#)", "find_label(\"b\", #)", "find_label(\"a\", #)", "find_size(; size = #)", "# === missing", "# !== missing",
                 "# === nothing", "nothing === #", "# === Missing()", "# isa Missing", "# isa Union{Missing,Int}", "# isa Nothing", "# isa Item", "ismutable(#)", "isbits(#)", "Cell(#)", "Slot(#, #)", "Box(#)", "Box{Any}(#)",
                 "Box{Union{Missing,Int}}(#)", "Box(#) === Box(missing)", "set_value(#)", "set_value(#).value === missing", "Any[#, 1]", "Union{Missing,Int}[#, 1]", "Missing[#]", "[#]", "typeof([#])", "(#, 1)", "(size = #, name = 1)",
                 "(#, 1) === (missing, 1)", "make_choices(#)", "give_maybe(#)", "count_missing(Any[1, #, nothing, #])", "hash(#) == hash(missing)", "hash(#) == hash(nothing)", "hash(#, UInt64(3)) == hash(missing, UInt64(3))",
                 "hash(#, UInt64(3)) == hash(missing)", "hash(Box(#)) == hash(Box(missing))", "hash((#, 1)) == hash((missing, 1))", "hash([#]) == hash([missing])", "Mark(1) == #", "# == Mark(1)", "Mark(1) != #", "Mark(1) < #", "Mark(1) <= #", "# > Mark(1)", "Mark(4) + #"]
    calls = [replace(question, "#" => value) for question in questions for value in ("missing", "Missing()", "hide(missing)", "find_label(\"b\")")]
    others = ["missing", "nothing", "1", "2.5", "\"a\"", "'a'", ":a", "true", "Label(1)", "Mark(1)", "Int", "[1]", "(1, 2)", "pick", "Box(1)"]
    pairs = [(first, second) for other in others for (first, second) in (("missing", other), (other, "missing"), ("hide(missing)", other), (other, "hide(missing)"), ("hide(missing)", "hide($other)"), ("hide($other)", "hide(missing)"))]
    append!(calls, ["isequal($first, $second)" for (first, second) in pairs])
    # `isless` of an open value and a value of a known type needs a method that can fit.
    append!(calls, ["isless($first, $second)" for (first, second) in pairs if contains(first, "hide(") == contains(second, "hide(") || any(in(("1", "2.5", "'a'", "true", "Label(1)")), (first, second))])
    append!(calls, ["isequal([#], [missing])", "isequal([#], [1])", "isequal((#, 1), (missing, 1))", "isequal((#, 1), (missing, 2))", "isequal(Any[1, #], Any[1, missing])", "isequal(Any[1, #], [1])", "isequal(Box(#), Box(missing))",
                    "Any[1, #] == Any[2, missing]", "(1, #) == (2, missing)", "Any[#] == Any[]"] .|> text -> replace(text, "#" => "hide(missing)"))
    append!(calls, ["typeof(missing) === Missing", "Missing <: Any", "Missing <: Item", "Missing <: Union{Missing,Int}", "Union{Missing,Int}", "Union{Int,Missing,Nothing}", "Vector{Missing}", "Vector{Union{Missing,Float64}}", "isconcretetype(Missing)",
                    "isstructtype(Missing)", "ismutabletype(Missing)", "isbitstype(Missing)", "isabstracttype(Missing)", "fieldcount(Missing)", "supertype(Missing)", "Missing[]", "find_size()", "get_or_zero(3)", "set_value(3)", "set_value(hide(3))",
                    "Cell(3)", "Cell(hide(3))", "Cell(nothing)", "make_choices(1.5)", "make_choices(hide(UInt8(2)))", "give_maybe(3)", "give_maybe(hide(3))", "Union{Missing,Nothing,Float32}[1.5, 3, missing, nothing]", "Union{Missing,Float32}[]"])
    # A new array and an empty field have `missing` when no type of the union has an address.
    append!(calls, ["Vector{Union{Missing,Int}}(undef, 2)", "Vector{Union{Int,Nothing,Missing}}(undef, 2)", "Vector{Union{Missing,Nothing}}(undef, 1)", "Vector{Missing}(undef, 2)", "Vector{Union{Missing,Label}}(undef, 1)", "Empty().value", "Room{Int}().value",
                    "make_room(Int).value", "make_room(hide(Int)).value", "make_room(hide(Union{Nothing,Int})).value", "make_new_items(Union{Missing,Int})", "make_new_items(hide(Union{Missing,Int}))",
                    "make_new_items(hide(Union{Missing,Nothing,Int}))", "make_new_items(hide(Union{Nothing,Int}))", "make_new_items(hide(Missing))", "catch_call(() -> Empty().text)", "catch_call(() -> make_room(hide(String)).value)",
                    "Union{Label,Missing}", "Union{Nothing,Missing,Label}", "get_maybe(Int)", "get_maybe(hide(Int))", "get_maybe(hide(Union{Nothing,Int}))", "get_maybe(hide(Missing))", "Vector{Union{Missing,Label}}"])
    types = ["Missing", "Int", "Nothing", "Any", "Item", "Union{Missing,Int}", "Union{Int,Missing}", "Union{Missing,Nothing}", "Union{Missing,Nothing,Int}", "Union{Missing,Item}", "Union{Nothing,Int}", "Vector{Union{Missing,Int}}", "Union{}"]
    append!(calls, ["find_rest($type)" for name in types for type in (name, "hide($name)")])
    @test find_call_differences(MISSING, ["string($call)" for call in calls]) == []
end

const PLACES = """
    const missing = Missing()
    struct Radius
        size::Float64
    end
    function Base.convert(::Type{Radius}, value::Real)
        return Radius(value)
    end
    mutable struct Disc
        radius::Union{Missing,Radius}
        limit::Union{Missing,Nothing,Radius}
    end
    function hide(value::Any)::Any
        return value
    end
    function set_radius(value)
        disc = Disc(1, 2)
        disc.radius = value
        disc.limit = value
        return disc
    end
    function give_radius(value)::Union{Missing,Radius}
        return value
    end
    function make_radii(value)
        return Union{Missing,Radius}[value, 2, missing]
    end
    function push_radius(value)
        radii = Union{Missing,Nothing,Radius}[missing]
        push!(radii, value)
        return radii
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(typeof(exception))
        end
    end
    """

@testset "a method of `convert` changes a value for a place with `Missing`" begin
    values = ["1", "2.5", "true", "missing", "Radius(3)", "hide(1)", "hide(2.5)", "hide(missing)", "hide(Radius(3))", "hide(\"a\")", "hide(nothing)"]
    questions = ["set_radius(#)", "give_radius(#)", "make_radii(#)", "push_radius(#)", "Disc(#, #)", "convert(Union{Missing,Radius}, #)", "convert(Union{Missing,Nothing,Radius}, #)", "convert(hide(Union{Missing,Radius}), #)",
                 "convert(hide(Union{Missing,Nothing,Radius,String}), #)"]
    calls = ["string(catch_call(() -> $(replace(question, "#" => value))))" for question in questions for value in values]
    @test find_call_differences(PLACES, calls) == []
end

const COMPARED = """
    const missing = Missing()
    struct Absent
    end
    const ABSENT = Absent()
    mutable struct Token
    end
    const TOKEN = Token()
    function leave_missing(value::Union{Missing,Int})
        if value === missing
            return 0
        end
        return value
    end
    function leave_left(value::Union{Missing,Int})
        if missing !== value
            return value
        end
        return 0
    end
    function leave_own(value::Union{Absent,String})
        if value === ABSENT
            return "absent"
        end
        return value
    end
    function leave_made(value::Union{Absent,String})
        if !(value !== Absent())
            return "absent"
        end
        return value
    end
    function leave_variable(value::Union{Missing,Int}, other::Missing)
        if value === other
            return 0
        end
        return value
    end
    function call_function(value)
        if value === leave_missing
            return value(3)
        end
        return 0
    end
    function leave_item(items::Vector{T}) where {T}
        for item in items
            item === missing || return item
        end
        return nothing
    end
    function leave_two(value::Union{Missing,Nothing,Int})
        if value === missing || value === nothing
            return 0
        end
        return value
    end
    # Two values of a struct that can change are two values, so another `Token` reaches the end.
    function leave_token(value::Union{Token,Int})
        if value === TOKEN
            return 0
        end
        if value isa Token
            return 1
        end
        return value
    end
    function give_token(value::Union{Token,Int})
        if value === TOKEN
            return 0
        end
        return value
    end
    function give_missing(value)
        if value === missing
            return value
        end
        return missing
    end
    function never_missing(value::Int)
        if value === missing
            return "a text"
        end
        return value
    end
    """

@testset "`===` with the only value of a type tells the type" begin
    calls = ["leave_missing(missing)", "leave_missing(3)", "leave_left(missing)", "leave_left(3)", "leave_own(ABSENT)", "leave_own(Absent())", "leave_own(\"a\")", "leave_made(ABSENT)", "leave_made(\"a\")", "leave_variable(missing, missing)",
             "leave_variable(3, missing)", "call_function(leave_missing)", "call_function(leave_left)", "call_function(3)", "leave_item(Union{Missing,Int}[missing, 3, 4])", "leave_item([missing])", "leave_item([1.5])", "leave_two(missing)", "leave_two(nothing)", "leave_two(3)",
             "leave_token(TOKEN)", "leave_token(Token())", "leave_token(3)", "give_missing(missing)", "give_missing(3)", "never_missing(3)"]
    @test find_call_differences(COMPARED, ["string($call)" for call in calls]) == []
    program = ask_about(COMPARED)
    @test find_errors(program) == []
    types = ["leave_missing(Union{Missing,Int})" => "Int", "leave_left(Union{Missing,Int})" => "Int", "leave_own(Union{Absent,String})" => "String", "leave_made(Union{Absent,String})" => "String", "leave_variable(Union{Missing,Int}, Missing)" => "Int",
             "leave_two(Union{Missing,Nothing,Int})" => "Int", "give_token(Union{Int,Token})" => "Union{Int,Token}", "give_missing(Any)" => "Missing", "call_function(Any)" => "Int", "never_missing(Int)" => "Int"]
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

# Each function compares a value that only the run knows with a local function, or with a value that holds one. The variables of a local function come from the check of the
# method around it, so the comparison can not ask for them there.
const LOCAL_COMPARED = """
    struct Box{T}
        value::T
    end
    function call(f)
        return f()
    end
    function make_word()
        return () -> "a"
    end
    function is_same(item, value)
        if item === value
            return true
        end
        return false
    end
    function compare_plain()
        word() = "a"
        items = Any[word]
        return items[1] === word
    end
    function compare_variable()
        word() = "a"
        items = Any[word, "a"]
        count = 0
        for item in items
            if item === word
                count = count + 1
            end
        end
        return count
    end
    function compare_in_closure()::Bool
        return call() do
            word() = "a"
            items = Any[word]
            if !(items[1] === word)
                error("another function")
            end
            return true
        end
    end
    function compare_outer()::Bool
        word() = "a"
        return call() do
            items = Any[word]
            return items[1] === word
        end
    end
    function compare_captures(size)
        read() = size
        items = Any[read]
        item = items[1]
        if item !== read
            return nothing
        end
        return item()
    end
    function compare_struct()
        word() = "a"
        items = Any[Box(word)]
        item = items[1]
        if item === Box(word)
            return true
        end
        return false
    end
    function compare_tuple()
        word() = "a"
        items = Any[(word, nothing), (run = word,)]
        first, second = items[1], items[2]
        if first === (word, nothing) && second === (run = word,)
            return true
        end
        return false
    end
    function compare_inner()
        word() = "a"
        wrap() = word
        items = Any[wrap]
        item = items[1]
        if item === wrap
            return item() === word
        end
        return false
    end
    function compare_made()
        word = make_word()
        items = Any[word]
        item = items[1]
        if item === word
            return item()
        end
        return ""
    end
    function compare_given()
        word() = "a"
        items = Any[word, (word, 1)]
        return is_same(items[1], word) && is_same(items[2], (word, 1)) && !is_same(items[2], word)
    end
    function compare_in_circle(count::Int)::Any
        if count > 0
            read = () -> count
            other = compare_in_circle(count - 1)
            if other === read
                return read
            end
            return other
        end
        return nothing
    end
    """

@testset "`===` with a local function" begin
    calls = ["compare_plain()", "compare_variable()", "compare_in_closure()", "compare_outer()", "compare_captures(3)", "compare_captures(nothing)", "compare_captures(\"a\")", "compare_struct()", "compare_tuple()",
             "compare_inner()", "compare_made()", "compare_given()", "compare_in_circle(3)"]
    @test find_call_differences(LOCAL_COMPARED, ["string($call)" for call in calls]) == []
    @test find_errors(ask_about(LOCAL_COMPARED)) == []
end

@testset "Julia has no method or another exception for `missing`" begin
    actions = ["length(#)", "#[1]", "copy(#)", "#(1)", "choose(#)", "# << 1", "1 >> #", "# + hide(\"a\")", "# & hide(1.5)", "# + hide(nothing)", "hide(Label(1)) + #",
               "hide([1]) + #", "Int(#)", "Float64(#)", "give_int(#)", "ncodeunits(#)", "push!(#, 1)",
               "pop!(#)", "Label(#)", "set_value(\"a\")", "call_one(length, #)", "call_two(<<, #, 1)", "#.size", "[1, 2][#]", "Int[#]", "#::Int"]
    calls = ["catch_call(() -> $(replace(action, "#" => "hide(missing)")))" for action in actions]
    @test find_call_differences(MISSING, ["string($call)" for call in calls]) == []
end

const COMPARISONS = ["==", "!=", "<", "<=", ">", ">="]

"""
The comparison that gives `missing` first in Julia for a comparison of two values: its name and its types. `a != b` calls `==`, `a <= b` calls `<`, and `a > b` is `b < a`.
"""
function find_first_missing(name, first, second)
    name in (">", ">=") && return "<", second, first
    return (name == "!=" ? "==" : name == "<=" ? "<" : name), first, second
end

@testset "a comparison that gives `missing` in Julia is an error of the edit" begin
    types = ["Missing" => "missing", "Int" => "1", "String" => "\"a\"", "Nothing" => "nothing", "Label" => "Label(1)"]
    pairs = [(first, second) for other in types for (first, second) in ((types[1], other), (other, types[1]))]
    describe(name, first, second) = "`$name` of $first and $second gives `missing` in Julia, and the language does not have this yet; ask first with `=== missing`, or compare with `isequal`"
    # The compiler has a rule for each comparison of two values of the language. Two values of a struct go through `==` and `<`.
    bodies = ["return $value $name $other" => describe(("Label" in (type, other_type) ? find_first_missing(name, type, other_type) : (name, type, other_type))...) for name in COMPARISONS for ((type, value), (other_type, other)) in pairs]
    found = [body => [last(error) for error in find_errors(ask_about("$(MISSING)function run(text::String)\n$body\nend\n"))] for (body, _) in bodies]
    @test found == [body => [message] for (body, message) in bodies]
end

@testset "the run of a method with type parameters ends where a comparison gives `missing` in Julia" begin
    values = ["missing", "1", "2.5", "\"a\"", "'c'", ":s", "nothing", "(1, 2)", "(a = 1,)", "[1]"]
    calls = [(name, first, second) for name in eachindex(COMPARISONS) for value in values for (first, second) in ((value, "missing"), ("missing", value))]
    methods = join("function compare_$index(a::A, b::B) where {A, B}\n    return a $name b\nend\n" for (index, name) in enumerate(COMPARISONS))
    text, runs = make_call_program(MISSING * methods, ["string(catch_call(() -> compare_$name($first, $second)))" for (name, first, second) in calls])
    results = run_calls(compile_program(text), runs)
    @test [call => result.text for (call, result) in zip(calls, results) if result.outcome != Giulia.stopped || !contains(result.text, "gives `missing` in Julia")] == []
end

"The text with which a run ends at an operation that Julia has and the language does not have."
describe_end(name, types...) = "Giulia has no `$name` of $(join(("`$type`" for type in types), " and ")) yet, and Julia has one"

@testset "the run ends where Julia gives `missing`" begin
    describe = describe_end
    ends = Pair{String,String}[]
    for name in COMPARISONS, (type, value) in ("Missing" => "missing", "Int64" => "1", "Float64" => "2.5", "String" => "\"a\"", "Label" => "Label(1)", "Nothing" => "nothing")
        push!(ends, "hide(missing) $name hide($value)" => describe(find_first_missing(name, "Missing", type)...), "hide($value) $name hide(missing)" => describe(find_first_missing(name, type, "Missing")...))
    end
    for (name, called) in ("+" => "+", "-" => "-", "*" => "*", "/" => "/", "^" => "^", "%" => "rem", "÷" => "div")
        push!(ends, "hide(missing) $name 1" => describe(called, "Missing", "Int64"), "hide(2.5) $name hide(missing)" => describe(called, "Float64", "Missing"))
    end
    append!(ends, ["hide(missing) & true" => describe("&", "Missing", "Bool"), "hide(missing) | hide(missing)" => describe("|", "Missing", "Missing"), "xor(hide(missing), 1)" => describe("xor", "Missing", "Int64"),
                   "hide(missing) * hide(\"a\")" => describe("*", "Missing", "String"), "!hide(missing)" => describe("!", "Missing"), "-hide(missing)" => describe("-", "Missing"), "sqrt(hide(missing))" => describe("sqrt", "Missing"),
                   "round(hide(missing))" => describe("round", "Missing"), "Any[1, missing] == Any[1, missing]" => describe("==", "Missing", "Missing"), "(1, hide(missing)) == (1, 2)" => describe("==", "Missing", "Int64"),
                   "call_two(==, missing, 1)" => describe("==", "Missing", "Int64"), "call_one(!, missing)" => describe("!", "Missing"), "catch_call(() -> hide(missing) == 1)" => describe("==", "Missing", "Int64")])
    text, runs = make_call_program(MISSING, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [pair => result.text for (pair, result) in zip(ends, results) if result.text != last(pair)] == []
    @test all(result -> result.outcome == Giulia.stopped, results)
end

"The two sides of a comparison of a value of the type `Union{member,other}` in the three orders, each one with its type in the text and with its value: with a value of the type `other`, and with the same value."
function list_union_sides(member, value, other, other_value)
    union = "Union{$member,$other}"
    return [(union => value, other => other_value), (other => other_value, union => value), (union => value, union => value)]
end

"Whether the language has the comparison `name` for a value of a union with this member. The order of a value of a union needs a number in the union."
can_compare(name, member) = name in ("==", "!=", "isequal") || member in ("Int", "Float64")

"The methods `compare_1` and so on, one for each comparison `name` of two sides."
function write_comparisons(comparisons)
    bodies = [name == "isequal" ? "isequal(a, b)" : "a $name b" for (name, _) in comparisons]
    return join("function compare_$index(a::$(first(left)), b::$(first(right)))\n    return $body\nend\n" for (index, ((_, (left, right)), body)) in enumerate(zip(comparisons, bodies)))
end

# The compiler makes no tree for a comparison when its types have no type of the program, and the run process must then compare each value itself.
@testset "the run ends where Julia gives `missing` for a value of a union" begin
    others = ["Int" => "1", "Float64" => "2.5", "String" => "\"a\"", "Nothing" => "nothing"]
    comparisons = [(name, sides) for name in COMPARISONS for (other, value) in others if can_compare(name, other) for sides in list_union_sides("Missing", "missing", other, value)]
    name_type(value) = Dict("missing" => "Missing", "1" => "Int64", "2.5" => "Float64", "\"a\"" => "String", "nothing" => "Nothing")[value]
    ends = [describe_end(name == "!=" ? "==" : name, name_type(last(left)), name_type(last(right))) for (name, (left, right)) in comparisons]
    calls = ["string(catch_call(() -> compare_$index($(last(left)), $(last(right)))))" for (index, (_, (left, right))) in enumerate(comparisons)]
    # The same comparisons of the items of a list.
    rules = ["string([item $name 1 for item in Union{Missing,Int}[1, missing]])" for name in COMPARISONS]
    append!(calls, rules)
    append!(ends, [describe_end(name == "!=" ? "==" : name, "Missing", "Int64") for name in COMPARISONS])
    text, runs = make_call_program(MISSING * write_comparisons(comparisons), calls)
    results = run_calls(compile_program(text), runs)
    @test [(call, result.outcome, result.text) for (call, result, text) in zip(calls, results, ends) if result.outcome != Giulia.stopped || result.text != text] == []
end

@testset "a value of a union with a struct of the language is compared as in Julia" begin
    definitions = "const FAULT = ErrorException(\"a\")\n"
    values = [("Nothing", "nothing", "Int", "1"), ("ErrorException", "FAULT", "Int", "1"), ("ErrorException", "FAULT", "Float64", "2.5"), ("ErrorException", "FAULT", "Nothing", "nothing")]
    comparisons = [(name, sides) for name in [COMPARISONS; "isequal"] for value in values if can_compare(name, value[3]) for sides in list_union_sides(value...)]
    append!(comparisons, [("isequal", sides) for sides in list_union_sides("Missing", "missing", "Int", "1")])
    # Julia has no order of a weak reference. Its `==` compares the value behind the reference, and the run ends there.
    append!(comparisons, [(name, sides) for name in ("<", "<=", ">", ">=") for sides in list_union_sides("WeakRef", "WeakRef(FAULT)", "Int", "1")])
    calls = ["string(catch_call(() -> compare_$index($(last(left)), $(last(right)))))" for (index, (_, (left, right))) in enumerate(comparisons)]
    @test find_call_differences(MISSING * definitions * write_comparisons(comparisons), calls) == []
end
