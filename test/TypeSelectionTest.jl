# A type that selects a method: `describe(::Type{Label})` takes only the type `Label`, `describe(::Type{<:Item})` each type below `Item`, and `make(::Type{T}) where {T}` gives `T` the type.
# Each call is compared with stock Julia, with a type in the text and with a type that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "TypeParameterComparison")

using Random: Xoshiro

const TYPE_METHODS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    struct Box{T}
        value::T
    end
    struct Limit
        size::Int
    end
    struct Row
        type::DataType
        count::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function keep(type::DataType)::DataType
        return type
    end
    function show_type(type::DataType)::String
        return string(type)
    end
    function describe(::Type{Label})
        return "the label"
    end
    function describe(::Type{<:Item})
        return "an item"
    end
    function describe(::Type{Vector{T}}) where {T}
        return string("an array of ", show_type(T))
    end
    function describe(::Type{<:Box{T}}) where {T<:Item}
        return string("a box of the item ", show_type(T))
    end
    function describe(::Type{<:Union{Int,String}})
        return "a number or a text"
    end
    function describe(::Type{T}) where {T}
        return string("the type ", show_type(T))
    end
    function describe(value)
        return string("a value of ", typeof(value))
    end
    function read_type(type::DataType)
        return string("read ", type)
    end
    function choose(type::DataType)
        return string("data ", type)
    end
    function choose(type::Type{Int})
        return string("int ", type, type === Int, type isa DataType)
    end
    function choose(type::Int)
        return "one"
    end
    function choose_open(type::Type)
        return string("type ", type)
    end
    function choose_open(type)
        return string("value ", type)
    end
    function get_own(value::T) where {T}
        return T
    end
    function get_same(first::T, second::T) where {T}
        return string("same ", show_type(T))
    end
    function get_same(first, second)
        return "different"
    end
    function make(::Type{T}, value) where {T}
        return T[]
    end
    function make(::Type{T}, value::T) where {T}
        return T[value]
    end
    function make(::Type{Any}, value::Int)
        return Any[value, value]
    end
    function find_place(::Type{T}, values::Vector) where {T}
        for index in 1:length(values)
            if values[index] isa T
                return index
            end
        end
        return 0
    end
    function measure(theme::Union{Label,Type{Label}})
        if theme isa Label
            return "a label"
        end
        return "its type"
    end
    function measure(theme::Union{Nothing,Type{<:Tag},Type{Int}})
        if theme === nothing
            return "nothing"
        end
        return string("one of two ", theme)
    end
    function count_down(type::Type{Int}, count::Int)::String
        if count == 0
            return string("end of ", type)
        end
        return count_down(type, count - 1)
    end
    function count_down(type::Type{T}, count::Int)::String where {T}
        if count == 0
            return string("the end of ", show_type(T))
        end
        return count_down(T, count - 1)
    end
    function fill_type(type::Type{T}, count::Int = 2; mark::String = "x") where {T<:Item}
        return string(show_type(T), count, mark)
    end
    function fill_type(type::Type{Label}, count::Int; mark::String = "y")
        return string("label ", count, mark)
    end
    function Limit(::Type{T}) where {T<:Item}
        if T === Label
            return Limit(1)
        end
        return Limit(2)
    end
    function Limit(::Type{Int}, more::Int)
        return Limit(more)
    end
    function (limit::Limit)(::Type{T}) where {T}
        return string(limit.size, show_type(T))
    end
    function (limit::Limit)(::Type{Int})
        return string(limit.size, " for Int")
    end
    function (limit::Limit)(value::Int)
        return "a number"
    end
    function describe_each(describe_one, values::Vector)
        text = ""
        for value in values
            text = string(text, describe_one(value), ", ")
        end
        return text
    end
    function read_message(run)
        try
            return run()
        catch exception
            io = IOBuffer()
            showerror(io, exception)
            return get_first_line(String(Base.take!(io)))
        end
    end
    function get_first_line(text::String)
        bytes = UInt8[]
        for index in 1:ncodeunits(text)
            if codeunit(text, index) == 10
                break
            end
            push!(bytes, codeunit(text, index))
        end
        return String(copy(bytes))
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(exception isa MethodError)
        end
    end
    function only_label(::Type{Label})
        return "only a label"
    end
    """

const TYPE_VALUES = ["Label", "Tag", "Item", "Int", "String", "Vector{Int}", "Vector{Label}", "Box{Label}", "Box{Int}", "Box{Vector{Label}}", "Any", "Nothing", "Bool", "Tuple{Int,Int}", "DataType"]
const OTHER_VALUES = ["1", "\"x\"", "nothing", "Label(1)", "Tag(\"a\")", "[1]"]

@testset "a type selects its method, in the text and in the run" begin
    calls = String[]
    for value in [TYPE_VALUES; OTHER_VALUES], change in (value in TYPE_VALUES ? ("", "hide", "keep") : ("", "hide"))
        argument = "$change($value)"
        append!(calls, ["describe($argument)", "choose_open($argument)", "string(get_own($argument))"])
        append!(calls, ["get_same($argument, Label)", "get_same($argument, hide(Int))", "get_same($argument, 1)", "get_same(hide(2), $argument)"])
        # The compiler refuses a call that no method takes.
        value in TYPE_VALUES || value == "1" || change == "hide" && append!(calls, ["catch_call(() -> Limit(3)($argument))"])
        value in TYPE_VALUES || value == "1" || continue
        append!(calls, ["Limit(3)($argument)", "hide(Limit(3))($argument)"])
        value in TYPE_VALUES || continue
        append!(calls, ["read_type($argument)", "choose($argument)", "string(typeof(make($argument, 3)), length(make($argument, 3)))", "string(typeof(make($argument, hide(\"x\"))))",
                        "string(find_place($argument, Any[1, \"x\", Label(1), Int, nothing]))", "count_down($argument, 3)", "string(Row($argument, 1).type)"])
    end
    for type in ("Label", "Tag"), change in ("", "hide", "keep")
        argument = "$change($type)"
        append!(calls, ["measure($argument)", "fill_type($argument)", "fill_type($argument, 3)", "fill_type($argument; mark = \"z\")", "fill_type($argument, hide(4); mark = \"z\")", "string(Limit($argument).size)"])
    end
    append!(calls, ["measure($argument)" for argument in ("Label(1)", "nothing", "Int", "hide(Label(1))", "hide(nothing)", "hide(Int)", "keep(Int)")])
    append!(calls, ["string(Limit(Int, 3).size)", "string(Limit(keep(Int), 3).size)", "string(Limit(hide(Int), hide(3)).size)", "describe_each(describe, Any[Label, Tag, 1, Int])",
                    "describe_each(describe, [Label, Tag, Int])", "describe_each(type -> describe(type), Any[Label, Vector{Label}, Box{Tag}])"])
    @test find_call_differences(TYPE_METHODS, calls) == []
end

@testset "a call that no method takes names the type that is the value" begin
    # Julia 1.14 writes `Core.TypeEgal{Tag}` for the type of the value `Tag`.
    texts = ["only_label(hide(Tag))" => "only_label(::Type{Tag})", "only_label(keep(Vector{Int}))" => "only_label(::Type{Vector{Int64}})", "only_label(hide(1))" => "only_label(::Int64)",
             "fill_type(hide(Int), 1)" => "fill_type(::Type{Int64}, ::Int64)", "fill_type(Tag, hide(\"x\"))" => "fill_type(::Type{Tag}, ::String)",
             "Limit(1)(hide(\"x\"))" => "(::Limit)(::String)", "count_down(hide(Int), hide(Int))" => "count_down(::Type{Int64}, ::Type{Int64})"]
    text, runs = make_call_program(TYPE_METHODS, ["read_message(() -> $call)" for (call, _) in texts])
    @test [result.text for result in run_calls(compile_program(text), runs)] == ["MethodError: no method matching $shown" for (_, shown) in texts]
end

@testset "a question about the type `DataType` or `Type` gives the answer of Julia" begin
    names = ("describe", "choose", "choose_open", "only_label", "read_type", "measure", "get_own")
    calls = ["string(hasmethod($name, Tuple{$type}))" for name in names for type in ("DataType", "Type", "Any", "Label", "Int")]
    append!(calls, ["ask_$name($value)" for name in names for value in ("Label", "hide(Int)", "1", "nothing", "Label(1)")])
    questions = join("function ask_$name(value)\n return string(hasmethod($name, Tuple{typeof(value)}))\nend\n" for name in names)
    append!(calls, ["invoke(describe, Tuple{Any}, Label)", "invoke(describe, Tuple{Any}, hide(Label))", "invoke(describe, Tuple{DataType}, Tag)", "invoke(describe, Tuple{Type}, Tag)",
                    "invoke(choose_open, Tuple{Type}, Int)", "invoke(choose_open, Tuple{Any}, Int)", "invoke(choose, Tuple{DataType}, Int)", "invoke(choose, Tuple{DataType}, hide(Int))",
                    "invoke(read_type, Tuple{DataType}, keep(Tag))"])
    @test find_call_differences(TYPE_METHODS * questions, calls) == []
end

const FAMILY_METHODS = """
    struct Label
        size::Int
    end
    struct Kinds
        type::UnionAll
        any_type::Type
    end
    function hide(value::Any)::Any
        return value
    end
    function pick(type::DataType)
        return string("data ", type)
    end
    function pick(type::UnionAll)
        return string("family ", type)
    end
    function pick(::Type{Label})
        return "the label"
    end
    function name(type::DataType)
        return string("data ", type)
    end
    function name(::Type{NamedTuple})
        return "the tuples with names"
    end
    function name(type)
        return "another value"
    end
    function show_kind(type::UnionAll)
        return string("family ", type)
    end
    function show_kind(::Type{NamedTuple})
        return "the tuples with names"
    end
    function show_kind(::Type{Label})
        return "the label"
    end
    function take(::Type{T}) where {T<:NamedTuple}
        return "below"
    end
    function take(::Type)
        return "a type"
    end
    function take_one(::Union{Type{Label},UnionAll})
        return "a label or a family"
    end
    function take_one(::Type)
        return "a type"
    end
    function data_only(type::DataType)
        return "data"
    end
    function data_only(::Type{Label})
        return "the label"
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(exception isa MethodError)
        end
    end
    function double(value::Int)
        return 2 * value
    end
    function own(::Type{T}) where {T}
        return string("own ", T === typeof(double), T === Label)
    end
    function own(type::DataType)
        return "data"
    end
    function other(::Type{Label})
        return "the label"
    end
    function other(type::DataType)
        return string("data ", type === typeof(double))
    end
    function ask_types(value::T) where {T}
        return string(own(T), ", ", other(T))
    end
    """

@testset "`NamedTuple` selects as a `UnionAll`, and the type of a function as a `DataType`" begin
    calls = ["$name($change($type))" for name in ("pick", "name", "show_kind", "take", "take_one", "other") for change in ("", "hide")
             for type in ("NamedTuple", "Label", "Int", "typeof((a = 1,))") if type == "Label" || name != "show_kind" && name != "other" || name == "show_kind" && type == "NamedTuple"]
    append!(calls, ["other(hide(NamedTuple))", "other(Int)", "other(hide(Int))"])
    append!(calls, ["catch_call(() -> data_only(hide($type)))" for type in ("NamedTuple", "Label", "Int")])
    append!(calls, ["$name(Kinds(NamedTuple, $type).$field)" for name in ("name", "take", "take_one") for field in ("type", "any_type") for type in ("NamedTuple", "Label")])
    append!(calls, ["pick(Kinds(NamedTuple, Label).type)", "show_kind(Kinds(NamedTuple, Label).type)", "pick(Kinds(NamedTuple, Label).any_type)"])
    append!(calls, ["ask_types($change($value))" for change in ("", "hide") for value in ("double", "Label(1)", "1")])
    push!(calls, "ask_types((a = 1,))")
    append!(calls, ["$name($change(typeof(double)))" for name in ("own", "other") for change in ("", "hide")])
    @test find_call_differences(FAMILY_METHODS, calls) == []
end

@testset "random methods with types as values" begin
    differences, counts = compare_random_selections(Xoshiro(1), 300; takes_types = true)
    @test differences == []
    @test counts["a method"] > 1000 && counts["types"] > 500
    differences, counts = compare_run_selections(Xoshiro(1), 60; takes_types = true)
    @test differences == []
    @test counts["a call"] - counts["no winner"] > 300
end

@testset "`Type{…}` is refused in the limit of a type parameter, also behind a name for it" begin
    message = "the type Type{Label}" * Compiler.NOT_CHECKED_YET
    label = "struct Label\n    size::Int\nend\nconst LabelType = Type{Label}\n"
    for limit in ("Type{Label}", "LabelType")
        @test last.(find_errors(ask_about(label * "function take(value::S) where {S<:$limit}\n    return 1\nend\n"))) == [message]
    end
    methods = "function take(kind::LabelType)\n    return \"the type\"\nend\nfunction hide(value)::Any\n    return value\nend\nfunction pass(value)\n    return take(value)\nend\n"
    calls = ["$name($value)" for name in ("take", "pass") for value in ("Label", "Int", "Label(1)", "hide(Label)", "hide(Int)", "hide(Label(1))")]
    @test find_call_differences(label * methods * "function take(kind)\n    return \"another value\"\nend\n", calls) == []
    @test find_call_differences(label * methods, filter(call -> contains(call, "hide(") || contains(call, "(Label)"), calls)) == []
end

# The run process reads a type in a value of an open type as the word of a type, and not as the number of a tuple type.
@testset "a type and a `Val` that only the run knows, beside a method with a tuple type" begin
    program = """
        struct Reader
            size::Int
        end
        function hide(value::Any)::Any
            return value
        end
        function (reader::Reader)(kind::Type{Int})
            return "the type Int"
        end
        function (reader::Reader)(pair::Tuple{T,T}) where {T}
            return "a pair"
        end
        function (reader::Reader)(value::Any)
            return "a value"
        end
        """
    text, runs = make_call_program(program, ["hide(Reader(1))(hide($value))" for value in ("Int", "String", "Vector{Int}", "Val(1)", "5", "\"a\"")])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end

# The error of the method stops each usual way to the code of the call. The server asks for this code in a walk over all functions, when a code that the compiler made still has an error of an
# older program.
@testset "a call that selects its method in the run has no code for a result type without a layout: $result" for (result, value) in [("Type{Int}", "Int"), ("Val{:plan}", "Val(:plan)"), ("Tuple{Int,Type{Int}}", "(value, Int)")]
    program = ask_about("function get_kind(value::Int)::$result\n    return $value\nend\nfunction use_kind(item)\n    return get_kind(item)\nend\n")
    @test "the type $(result == "Val{:plan}" ? result : "Type{Int}") is not in the language yet" in first.(split.(last.(find_errors(program)), ": step"))
    @test [get_answer(program, kind, "select get_kind(Any)") for kind in (Compiler.ASK_CODE, Compiler.ASK_TRACED_CODE, Compiler.ASK_DIRECT_CODE)] == ["", "", ""]
end

# Stock Julia prefers `Type{<:Item}` to `Type{<:Union{Item,String}}`, but it does not prefer a union with `Type{<:Item}` as a member for this reason. For some unions, as the one with `DataType`, it takes the
# other method. The language refuses each such call.
@testset "two constructors beside a limit `$limit` that names a type parameter in two members" for limit in ("Union{AbstractVector{K},Bag{K}}", "Union{Duo{K,Int},Duo{Int,K}}", "Union{Nothing,Vector{K},Duo{K,Int}}", "Union{AbstractVector{K},Vector{K}}")
    definitions = """
        abstract type Bag{T} end
        struct Duo{A,B}
            first::A
            second::B
        end
        struct Pack{K, KS<:$limit}
            items::KS
        end
        function Pack{K}(item) where {K}
            return "one value"
        end
        function Pack{K}(item::Duo) where {K}
            return "one pair"
        end
        function Pack{K}(item::Duo{K,Int}) where {K}
            return "one pair with its type"
        end
        function count_packs(packs::Vector{Vector{<:Union{Vector{K},Duo{K,Int}}}}, item::K) where {K}
            return "packs of its type"
        end
        function count_packs(packs, item)
            return "other packs"
        end
        """
    values = ["Duo(\"a\", 1)", "Duo(1, \"a\")", "Duo(2, 1)", "1"]
    packs = ["Vector{Vector{<:Union{Vector{$type},Duo{$other,Int}}}}(undef, 0)" for type in ("Int", "String") for other in ("Int", "String")]
    calls = [["Pack{$type}($value)" for type in ("String", "Int") for value in [values; "hide(" .* values .* ")"]];
             ["count_packs($pack, $item)" for pack in [packs; "hide(" .* packs .* ")"] for item in ("1", "\"a\"", "hide(1)")]]
    @test find_call_differences(TYPE_METHODS * definitions, calls) == []
end

@testset "a type parameter in a limit in two braces has the type that stands there" begin
    definitions = """
        abstract type Bag{T} end
        struct Duo{A,B}
            first::A
            second::B
        end
        function find_type(packs::Vector{Vector{<:Vector{K}}}, item) where {K}
            return K
        end
        function find_type(packs::Vector{Vector{<:AbstractVector{K}}}, item::K) where {K}
            return K
        end
        function find_type(packs::Vector{Vector{<:Union{Bag{K},Duo{K,Int}}}}, item::K) where {K}
            return K
        end
        function find_type(packs, item)
            return "other packs"
        end
        function find_limit(packs::Vector{Vector{<:K}}, item::K) where {K}
            return K
        end
        function find_limit(packs, item)
            return "other packs"
        end
        function find_two(packs::Vector{Vector{<:K}}, others::Vector{Vector{<:K}}) where {K<:Number}
            return "one type"
        end
        function find_two(packs, others)
            return "other packs"
        end
        """
    packs = "Vector{Vector{<:" .* ["Vector{Int}", "Vector{Any}", "AbstractVector{Int}", "AbstractVector{String}", "Union{Bag{Int},Duo{Int,Int}}", "Union{Bag{Int},Duo{String,Int}}", "Int", "Integer", "Any", "String"] .* "}}(undef, 0)"
    calls = [["string($name($pack, $item))" for name in ("find_type", "find_limit") for pack in [packs; "hide(" .* packs .* ")"] for item in ("1", "\"a\"", "hide(1)")]; ["find_two(hide($pack), $other)" for pack in packs[7:end] for other in packs[7:end]]]
    @test find_call_differences(TYPE_METHODS * definitions, calls) == []
end

@testset "a union with `Type{<:Item}` does not win against `Type{<:Union{Item,String}}`" begin
    get_methods(name, member; more = "") = "function $name(::Union{$member,Type{<:Item}}$more)\n    return \"the union\"\nend\nfunction $name(::Type{<:Union{Item,String}}$more)\n    return \"an item or a text\"\nend\n"
    methods = string(TYPE_METHODS, get_methods("find_union", "Nothing"), get_methods("find_data", "DataType"), get_methods("find_both", "Nothing"; more = ", count::Int"),
        "function find_exact(::Union{Nothing,Type{Label}})\n    return \"Label\"\nend\nfunction find_exact(::Type{<:Union{Item,String}})\n    return \"an item or a text\"\nend\n")
    calls = ["$name($change($value)$more)" for (name, values, more) in [("find_union", ("nothing", "String"), ""), ("find_data", ("Int",), ""), ("find_both", ("nothing", "String"), ", 1"),
             ("find_exact", ("nothing", "Label", "Tag", "String"), "")] for value in values for change in ("", "hide")]
    @test find_call_differences(methods, calls) == []
    for (call, slot, first, second) in [("find_union(Label)", "find_union(Type{Label})", "find_union(Type{<:Union{Item,String}})", "find_union(Union{Nothing,Type{<:Item}})"),
            ("find_data(Label)", "find_data(Type{Label})", "find_data(Type{<:Union{Item,String}})", "find_data(Union{DataType,Type{<:Item}})"),
            ("find_data(String)", "find_data(Type{String})", "find_data(Type{<:Union{Item,String}})", "find_data(Union{DataType,Type{<:Item}})"),
            ("find_both(Tag, 1)", "find_both(Type{Tag}, Int)", "find_both(Type{<:Union{Item,String}}, Int)", "find_both(Union{Nothing,Type{<:Item}}, Int)")]
        run_call = "function run(text::String)\n    return $call\nend\n"
        @test last.(find_errors(ask_about(methods * run_call))) == ["the call $slot fits $first and $second, and none of them accepts fewer types; write a method for $slot, or make one of them narrower"]
        # The method that the error names is the way out, for a call with a known type and for one with a type that only the run knows.
        own_method = "function $(replace(slot, "(" => "(::", ", " => ", ::"))\n    return \"the own method\"\nend\n"
        @test find_call_differences(methods * own_method, [call, replace(call, r"\((\w+)" => s"(hide(\1)")]) == []
    end
end

# The same holds for each type that is below the other one only because a union in the braces of the other one has more members. Another narrower part lets the union win.
@testset "a union with `$member` beside `$other`" for (member, other, value, other_value, has_winner) in [
        ("Box{<:Item}", "Box{<:Union{Item,String}}", "Box(Label(1))", "Box(\"a\")", false), ("Vector{<:Item}", "Vector{<:Union{Item,String}}", "[Label(1)]", "[\"a\"]", false),
        ("AbstractVector{<:Item}", "AbstractVector{<:Union{Item,String}}", "[Label(1)]", "[\"a\"]", false), ("Box{<:Vector{<:Item}}", "Box{<:Vector{<:Union{Item,String}}}", "Box([Label(1)])", "Box([\"a\"])", false),
        ("Tuple{Item,Int}", "Tuple{Union{Item,String},Int}", "(Label(1), 1)", "(\"a\", 1)", false), ("Tuple{Vararg{Item}}", "Tuple{Vararg{Union{Item,String}}}", "(Label(1), Label(2))", "(\"a\",)", false),
        ("Box{<:Integer}", "Box{<:Union{Real,String}}", "Box(1)", "Box(\"a\")", true), ("Box{Label}", "Box{<:Union{Item,String}}", "Box(Label(1))", "Box(\"a\")", true),
        ("Vector{<:Item}", "AbstractVector{<:Union{Item,String}}", "[Label(1)]", "[\"a\"]", true), ("Tuple{Item,Int}", "Tuple{Union{Item,String},Integer}", "(Label(1), 1)", "(\"a\", 1)", true)]
    methods = "$(TYPE_METHODS)function pick(::Union{Nothing,$member})\n    return \"the union\"\nend\nfunction pick(::$other)\n    return \"the other\"\nend\n"
    values = has_winner ? ["nothing", other_value, value] : ["nothing", other_value]
    # No call selects a method by the types in a tuple that only the run knows.
    changes = startswith(member, "Tuple") ? [""] : ["", "hide"]
    @test find_call_differences(methods, ["pick($change($value))" for value in values for change in changes]) == []
    messages = last.(find_errors(ask_about("$(methods)function run(text::String)\n    return pick($value)\nend\n")))
    @test length(messages) == (has_winner ? 0 : 1) && all(contains("and none of them accepts fewer types"), messages)
end

# The run process reads a type in a value of an open type as the word of a type, and not as the number of a tuple type.
@testset "a type and a `Val` that only the run knows, beside a method with a tuple type" begin
    program = """
        struct Reader
            size::Int
        end
        function hide(value::Any)::Any
            return value
        end
        function (reader::Reader)(kind::Type{Int})
            return "the type Int"
        end
        function (reader::Reader)(pair::Tuple{T,T}) where {T}
            return "a pair"
        end
        function (reader::Reader)(value::Any)
            return "a value"
        end
        """
    text, runs = make_call_program(program, ["hide(Reader(1))(hide($value))" for value in ("Int", "String", "Vector{Int}", "Val(1)", "5", "\"a\"")])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end
