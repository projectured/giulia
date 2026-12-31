# A tuple whose type only the run knows: in small programs, with operators, in an instance, in an executable, and in calls. Stock Julia gives the results.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CallComparison", "CaseComparison", "ExecutableComparison", "InstanceUse", "LanguageRun", "LanguageText")

const HIDE_START = """
    function hide(value::Any)::Any
        return value
    end
    """

# OperatorWithOpenTuple
#
# An operator takes a tuple whose type only the run knows, such as `own + (x, 1)` with `x::Any` (fault 256). Each case has a struct `Own` of its own with own methods for the operator or for a comparison of
# the parts. All cases are in one program, because a method for `+` or `==` changes much of the library, so in the program the names of a case have its number, such as `Own3`. Stock Julia gives the
# results. A stop with "not in the language yet" is no fault.

const OPERATOR_START = """
    function show_result(value)::String
        return string(typeof(value), " ", value)
    end
    """

const OWN_STRUCT = "struct Own{T}\n value::T\nend\n"

const PLUS = "function Base.:(+)(first::Own, second::T) where {T}\n return T[second]\nend\n"
const EQUAL = "function Base.:(==)(first::Own, second::Own)::Bool\n return first.value == second.value\nend\n"
const LESS = "function Base.isless(first::Own, second::Own)::Bool\n return isless(second.value, first.value)\nend\n"

# The name, the methods, and the expressions. `x`, `y` and `z` have the type `Any`: a number, a number, and a text.
const OPERATOR_CASES = [
    ("a method for each type, an operator as a value, an assignment of its result, and a pair", PLUS * "function add_to_list(value)\n own = Any[Own(1)]\n own[1] = own[1] + value\n return own\nend\nfunction add_to_variable(value)\n total = 1\n total = total + value\n return total\nend\n",
     ["Own(1) + (x, 1)", "Own(1) + (z, 1)", "Own(1) + (x, z)", "Own(1) + (x, (y, z))", "Own(1) + (a = x,)", "Own(1) + (hide((x, 1)), 1)", "Own(1) + (hide(nothing), 1)", "Own(1) + ()", "Own(1) + x", "2 + x", "(Own(1) + (x, 1))[1][1] + y",
      "[Own(1) + pair for pair in [(x, 1), (x, 2)]]", "[Own(1) + pair for pair in Any[(x, 1), (z, 2)]]", "foldl((own, pair) -> Own(1) + pair, [(x, 1), (x, 2)]; init = Own(1))",
      "add_to_list((x, 1))", "add_to_list((z, 1))", "add_to_variable(x)",
      "(x, 1) => y", "x => (y, 1)", "(x, 1) => (z, 1)", "((x, 1) => y) == ((1, 1) => 2)", "Dict((x, 1) => (z, 1))", "[(x, 1) => y, (y, 2) => x]", "((x, 1) => (z, 1)).first[1]", "((x, 1) => (z, 1)) isa Pair{Tuple{Int,Int},Tuple{String,Int}}"]),
    ("a second method for an own value and one for a number", PLUS * "function Base.:(+)(first::Own, second::Own)\n return second\nend\nfunction Base.:(+)(first::Own, second::Int)\n return second\nend\n",
     ["Own(1) + (x, 1)", "Own(1) + hide(Own(1))", "Own(1) + (hide(Own(1)), 1)", "Own(1) + Own((x, 1))", "Own(1) + x", "Own(1) + z", "Own(1) + (x, 1)[1]"]),
    ("the tuple is first and second", PLUS * "function Base.:(+)(first::T, second::Own) where {T}\n return Own{T}(first)\nend\n", ["(x, 1) + Own(1)", "Own(1) + (x, 1)", "(x, z) + Own(z)", "((x, 1) + Own(1)).value[1]", "typeof((x, 1) + Own(1)) === Own{Tuple{Int,Int}}", "(((x, 1) + Own(1)).value, z) + Own(2)"]),
    ("other operators and an own pair", "function Base.:(^)(first::T, second::Own) where {T}\n return T[first]\nend\nfunction Base.:(%)(first::Own, second::T) where {T}\n return Own{T}(second)\nend\nfunction Base.:(|)(first::Own, second::T) where {T}\n return T\nend\nfunction Base.:(&)(first::T, second::Own) where {T}\n return T\nend\n" * "function Base.:(-)(first::Own, second::T) where {T}\n return T[]\nend\nfunction Base.:(*)(first::Own, second::T) where {T}\n return T[second, second]\nend\nfunction Base.:(/)(first::T, second::Own) where {T}\n return T[first]\nend\n" * "function Base.:(=>)(first::Own, second::T) where {T}\n return T[second]\nend\n",
     ["(x, 1) ^ Own(1)", "(z, 1) ^ Own(1)", "x ^ Own(1)", "Own(1) % (x, z)", "Own(1) | (x, (y, z))", "(a = z,) & Own(1)", "3 ^ 2", "7 % 4", "5 | 2", "5 & 4",
      "Own(1) - (x, 1)", "Own(1) * (x, z)", "(x, 1) / Own(2)", "length(Own(1) * (x, z))", "x - y", "x * 2", "x / y",
      "Own(1) => (x, 1)", "(x, 1) => Own(1)", "1 => (x, 1)"]),
    ("the parts have an own equality and an own hash", EQUAL * "function Base.hash(value::Own, seed::UInt64)\n return hash(value.value, seed)\nend\n", ["(Own(x), 1) == (Own(1), 1)", "(hide(Own(1)), x) == (Own(1.0), 1)", "(hide(Own(1)), x) != (Own(2), 1)", "isequal((hide(Own(1)), x), (hide(Own(1)), y))", "(hide(Own(1)), x) in [(Own(1), 1)]", "(hide(Own(1)), x) in Any[2, (Own(1.0), 1)]", "(x, 1) == (y, 1)", "(x, 1) == (x, 1.0)", "(x, 1) == z",
        "(a = x,) == (a = 1,)", "(a = x,) == (b = 1,)", "(hide(Own(1)), x) === (Own(1), 1)",
        "hash((x, 1)) == hash((1, 1))", "hash((hide(Own(1)), x)) == hash((Own(1), 1))", "hash((a = x,)) == hash((a = 1,))", "hash((x, z), UInt64(3)) == hash((1, \"a\"), UInt64(3))", "length(Set(Any[(x, 1), (1, 1), (hide(Own(1)), 1), (Own(1), 1)]))",
        "Dict((x, 1) => 2)[(1, 1)]", "Dict{Any,Int}((hide(Own(1)), x) => 2)[(Own(1), 1)]", "haskey(Dict((x, 1) => 2), (y, 1))", "hash((x, 1)) == hash((1.0, 1))"]),
    ("the parts have an own order", LESS * EQUAL, ["(hide(Own(1)), x) < (hide(Own(2)), y)", "(hide(Own(2)), x) < (hide(Own(1)), y)", "isless((x, hide(Own(2))), (1, hide(Own(1))))", "(x, 1) < (y, 1)", "(z, 1) > (\"b\", 1)", "(x, 1) <= (x, 1)", "(x, 1) >= (y, 0)", "cmp((x, 1), (y, 2))", "sort([(x, z), (y, z), (0, z)])", "isless((x,), (x, 1))"]),
    ("an own equality for each type", "function Base.:(==)(first::Own, second::T)::Bool where {T}\n return T === Tuple{Int,Int}\nend\nfunction Base.:(==)(first::Own, second::Own)::Bool\n return false\nend\n",
     ["Own(1) == (x, 1)", "Own(1) != (x, 1)", "Own(1) == (z, 1)", "Own(1) == x", "Own(1) in [(x, 1)]", "Own(1) in Any[(x, 1), 2]", "(Own(1), x) == ((1, 1), 1)", "(Own(1), 1) == ((x, 1), 1)", "isequal(Own(1), (x, 1))", "(x, 1) == (y, 1)", "Own(1) == hide((x, 1))"]),
    ("an own order for each type", "function Base.:(<)(first::Own, second::T) where {T}\n return T\nend\nfunction Base.isless(first::T, second::Own)::Bool where {T}\n return T === Tuple{Int,Int}\nend\n", ["Own(1) < (x, 1)", "(x, 1) > Own(1)", "(x, 1) < Own(1)", "isless((x, 1), Own(1))", "isless((z, 1), Own(1))", "Own(1) > (x, 1)", "(x, 1) < (y, 1)", "x < y"]),
    ("an own `in`", "function Base.in(item::T, list::Own)::Bool where {T}\n return T === Tuple{Int,Int}\nend\n", ["(x, 1) in Own(1)", "(z, 1) in Own(1)", "!((x, 1) in Own(1))", "(x, 1) in [(1, 1)]", "x in Own(1)"]),
    ("a comparison of two own values with a tuple in braces", "function Base.:(<)(first::Own{T}, second::Own{T}) where {T}\n return T\nend\nfunction Base.:(<)(first::Own, second::Own)\n return false\nend\n", ["Own((x, 1)) < Own((y, 1))", "Own((x, 1)) < Own((z, 1))", "Own((x, 1)) < Own((1, 1))", "Own((x, 1)) > Own((z, 1))"]),
]

"The text of a case, in which the names of the case have its number."
number_names(text, number) = replace(text, r"\b(Own|add_to_list|add_to_variable)\b" => SubstitutionString("\\g<1>$number"))

@testset "an operator takes a tuple whose type only the run knows" begin
    text = HIDE_START * OPERATOR_START
    calls = Dict{String,Tuple{Int,String}}()
    for (number, (_, methods, expressions)) in enumerate(OPERATOR_CASES)
        text *= number_names(OWN_STRUCT * methods, number)
        for (index, expression) in enumerate(expressions)
            text *= "function run_$(number)_$index(text::String)::String\n    x = hide(1)\n    y = hide(2)\n    z = hide(\"a\")\n    try\n        return show_result($(number_names(expression, number)))\n    catch exception\n        return string(\"throws \", exception isa MethodError)\n    end\nend\n"
            calls["run_$(number)_$index"] = (number, expression)
        end
    end
    differences = with_library_case((send, _) -> compare_case(send, text, sort!(collect(keys(calls)))).differences, "OperatorWithOpenTuple")
    @testset "$name" for (number, (name, _, _)) in enumerate(OPERATOR_CASES)
        # A stop with a clear limit is no fault.
        @test [(last(calls[run]), expected, given) for (run, expected, given) in differences if first(calls[run]) == number && !contains(given, "not in the language yet")] == []
    end
end

# OpenTupleInPrograms
#
# The exact type of a tuple that only the run knows, in small programs as a person writes them. Each call gives the result of stock Julia.

const PROGRAM_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "array.gl", "function.gl", "list.gl", "range.gl", "text.gl", "character.gl", "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl", "deepcopy.gl", "eachsplit.gl", "task.gl", "pattern.gl", "match.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

const OPEN_TUPLE_PROGRAM = """
    function hide(value::Any)::Any
        return value
    end
    function catch_kind(action)::String
        try
            return string(action())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end

    # A cache whose types come from its first key and value.
    mutable struct Cache{K,V}
        keys::Vector{K}
        values::Vector{V}
        hits::Int
    end
    function start_cache(key::K, value::V) where {K,V}
        return Cache{K,V}(K[key], V[value], 0)
    end
    function find_in!(cache::Cache{K,V}, key, default) where {K,V}
        for index in 1:length(cache.keys)
            if cache.keys[index] == key
                cache.hits = cache.hits + 1
                return cache.values[index]
            end
        end
        if key isa K && default isa V
            push!(cache.keys, key)
            push!(cache.values, default)
        end
        return default
    end
    function use_cache(key, value, other)::String
        cache = start_cache(key, value)
        find_in!(cache, key, value)
        find_in!(cache, other, value)
        find_in!(cache, other, 1.5)
        return string(typeof(cache), " ", length(cache.keys), " ", cache.hits)
    end

    # A table of rows with names.
    struct Table{R}
        rows::Vector{R}
    end
    function make_table(first::R, rest...) where {R}
        table = Table{R}(R[first])
        for row in rest
            if row isa R
                push!(table.rows, row)
            end
        end
        return table
    end
    function describe_table(table::Table{R})::String where {R}
        return string(R, " ", length(table.rows), " ", R <: NamedTuple)
    end

    # A list of nodes, and events with a value of each type.
    struct Node{T}
        value::T
        next::Union{Nothing,Node{T}}
    end
    function put_first(list::Union{Nothing,Node{T}}, value::T) where {T}
        return Node{T}(value, list)
    end
    abstract type Message end
    struct Changed{T} <: Message
        old::T
        new::T
    end
    struct Added{T} <: Message
        value::T
    end
    function make_message(old::T, new::T) where {T}
        return Changed{T}(old, new)
    end
    function make_message(old::Nothing, new::T) where {T}
        return Added{T}(new)
    end
    function make_message(old, new)
        return Changed{Any}(old, new)
    end

    # A value with a rule, and closures that use the type.
    mutable struct Watched{T}
        value::T
        rule::Function
    end
    function watch(value::T, limit::Int = 3; name = "w") where {T}
        count = 0
        return Watched{T}(value, other -> begin
            count = count + 1
            return other isa T && count <= limit
        end)
    end
    function update!(watched::Watched{T}, value)::Bool where {T}
        if watched.rule(value)
            watched.value = value
            return true
        end
        return false
    end
    function make_checks(value::T) where {T}
        checks = Function[]
        for depth in 1:2
            push!(checks, other -> (depth, other isa T, T))
        end
        return checks
    end
    function call_all(checks::Vector{Function}, value)::String
        text = ""
        for check in checks
            text = string(text, check(value), ";")
        end
        return text
    end

    # Lists of arguments whose count only the run knows.
    function name_first(first::T, others...) where {T}
        return (T, length(others))
    end
    function name_middle(first::A, second::B, others...; last = 0) where {A,B}
        return (A, B, last, length(others))
    end

    # Unions, fields and results with a part of an open type.
    struct Slot
        content::Union{Nothing,Tuple{Int,Any}}
        size::Int
    end
    function type_content(slot::Slot)
        return typeof(slot.content)
    end
    function type_union(value::Union{Int,Tuple{Any,Int}})
        return typeof(value)
    end
    function choose(is_first::Bool, value)
        if is_first
            pair = (1, value)
        else
            pair = (value, "b", 2)
        end
        return typeof(pair)
    end
    function type_captured(value)
        pair = (value, 1)
        read = () -> typeof(pair)
        pair = (value, 2)
        return read()
    end
    function type_loop(values::Vector{Any})::String
        text = ""
        state = (0, nothing)
        for value in values
            text = string(text, typeof(state), ";")
            state = (state[1] + 1, value)
        end
        return string(text, typeof(state))
    end
    function sum_kinds(values::Vector{Any})
        kinds = Dict{Any,Int}()
        for value in values
            kinds[typeof(value)] = get(kinds, typeof(value), 0) + 1
        end
        return kinds
    end
    function group_types(value::T, other::S) where {T,S}
        return (T === S, T == S, T <: S, Union{T,Nothing}, Tuple{T,S}, Vector{Vector{T}}, Dict{T,S})
    end
    function fill_dictionary(key::K, value::V) where {K,V}
        dictionary = Dict{K,V}()
        dictionary[key] = value
        return dictionary
    end
    function make_options(value::T) where {T}
        items = Union{T,Nothing}[nothing, value]
        return items
    end
    function convert_to(value::T, other) where {T}
        return convert(T, other)
    end
    function sort_types(value::T) where {T<:NamedTuple}
        return (T, fieldnames(T), fieldcount(T))
    end
    function read_type(value::T, name::Symbol) where {T}
        return (hasfield(T, name), fieldtype(T, name))
    end
    function get_missing(value)
        return value.hits
    end
    function kind_of_error(value)::String
        try
            return string(get_missing(value))
        catch exception
            if exception isa FieldError
                return string(exception.type, " ", exception.field)
            end
            return "another exception"
        end
    end
    function read_dynamic(value, name::Symbol)
        return getfield(value, name)
    end
    struct Shape{T}
        kind::T
        function Shape(kind::T) where {T}
            return new{T}(kind)
        end
        function Shape{T}(kind, extra) where {T}
            return new{T}(kind)
        end
    end
    function make_again(shape::Shape{T}) where {T}
        return Shape{T}(shape.kind, 1)
    end
    function apply(action, value)
        return action(value)
    end
    function make_shape(value)
        return Shape(value)
    end
    function wrap(value::T, wraps::Int)::Any where {T}
        if wraps == 0
            return Added{T}(value)
        end
        return wrap((value, wraps), wraps - 1)
    end
    """

const OPEN_VALUES = ["(1, 2)", "(1, \"x\")", "(name = \"a\", size = 2)", "()", "((1, 'c'), [1])", "(a = (b = 1,),)", "(1, nothing)", "(Int, :a)", "7"]
const PROGRAM_CALLS = ["use_cache(hide(V), 1, hide(V))", "use_cache(hide(V), hide(V), hide((3, 4)))", "use_cache((1, hide(V)), hide(V), (1, 2))", "describe_table(make_table(hide(V)))", "describe_table(make_table(hide(V), hide(V), 1, hide((5, 6))))",
    "describe_table(make_table((hide(V), 1), (V, 1)))", "typeof(put_first(nothing, hide(V)))", "put_first(put_first(nothing, hide(V)), hide(V)).next.value == V", "typeof(make_message(hide(V), hide(V)))", "typeof(make_message(nothing, hide(V)))",
    "typeof(make_message(hide(V), hide((3, 4))))", "typeof(watch(hide(V)).value)", "update!(watch(hide(V)), hide(V))", "update!(watch(hide(V), 0; name = hide(V)), hide(V))", "update!(watch(hide(V)), hide((9, 9)))",
    "call_all(make_checks(hide(V)), hide(V))", "call_all(make_checks((hide(V), 1)), hide((V, 1)))", "name_first(hide(V), hide(V), 1)", "name_middle(1, hide(V), hide(V), 2; last = hide(V))", "name_middle(hide(V), (hide(V), 1))", "name_first(1, hide(V))", "type_content(Slot((1, hide(V)), 2))", "type_content(Slot(nothing, 2))",
    "type_union((hide(V), 2))", "choose(true, hide(V))", "choose(false, hide(V))", "type_captured(hide(V))", "type_loop(Any[V, 1, V])", "length(sum_kinds(Any[V, V, 1, (V, 1), (V, 1)]))", "sum_kinds(Any[V, V, 1])[typeof(V)]", "get(sum_kinds(Any[1, V]), typeof(hide(V)), 0)",
    "group_types(hide(V), hide(V))", "group_types(hide(V), 1)", "group_types((1, hide(V)), hide((1, V)))", "typeof(fill_dictionary(hide(V), 1))", "fill_dictionary(hide(V), hide(V))[V] == V", "typeof(make_options(hide(V)))", "make_options(hide(V))[2] == V",
    "convert_to(hide(V), hide(V)) == V", "catch_kind(() -> convert_to(hide((1.5, 2)), hide((1, 2))))", "catch_kind(() -> convert_to(hide(V), hide(\"no\")))", "catch_kind(() -> sort_types(hide(V)))", "catch_kind(() -> read_type(hide(V), :size))", "kind_of_error(hide(V))", "kind_of_error((a = hide(V), b = 1))",
    "catch_kind(() -> read_dynamic(hide(V), :missing_name))", "typeof(Shape(hide(V)))", "typeof(make_again(Shape(hide(V))))", "typeof(apply(make_shape, hide(V)))", "typeof(apply(Shape, hide(V)))", "typeof(apply(value -> Shape(value), (1, hide(V))))", "typeof(wrap(hide(V), 2))", "typeof(wrap((hide(V), 1), 0))",
    "hide(V) isa typeof(hide(V))", "typeof(hide(V)) === typeof(V)", "hash(typeof(hide(V))) == hash(typeof(V))", "objectid(typeof(hide(V))) == objectid(typeof(V))", "typeof(hide(V)) in (Int, typeof(V))", "repr(typeof(hide(V)))", "typeof([(hide(V), 1), (hide(V), 2)])",
    "typeof(hide(V) => 1)", "typeof(Some(hide(V)))", "typeof(Some((1, hide(V))))", "typeof(Set([hide(V)]))", "typeof((hide(V)..., 1))", "typeof((; a = hide(V), b = 2))", "typeof(merge((a = hide(V),), (b = 1,)))",
    "typeof(copy(Any[(1, hide(V))])[1])", "typeof(reverse((1, hide(V))))", "typeof(fill(hide(V), 2))", "typeof(fill((hide(V), 1), 2))", "typeof(vcat([(hide(V), 1)], [(hide(V), 2)]))",
    "eltype(typeof([hide(V)]))", "eltype([(1, hide(V))])", "isempty(make_options(hide(V)))", "string(fill_dictionary(hide(V), 1))", "repr(Shape(hide(V)))"]

# A stop with a clear limit is no fault, because the language gives the result of Julia or an error.
has_limit(result) = result.outcome != Giulia.passed && (contains(result.text, "not in the language yet") || contains(result.text, "Giulia has no call of a type that only the run knows yet"))

"The calls whose result is not that of stock Julia, with both results, and the count of the calls that a limit of the language stops."
function find_faults(program, text, calls)
    names = ["run_$index" => "a" for index in eachindex(calls)]
    differences = find_differences(program, text, names)
    faults = [(calls[parse(Int, chopprefix(call, "run_"))], expected, result.text) for ((call, _), expected, result) in differences if !has_limit(result)]
    return faults, length(differences) - length(faults)
end

@testset "programs with tuples that only the run knows" begin
    calls = unique(["string($(replace(call, "V" => value)))" for call in PROGRAM_CALLS for value in OPEN_VALUES])
    text, _ = make_call_program(OPEN_TUPLE_PROGRAM, calls)
    @test find_errors(ask_about(PROGRAM_LIBRARY * text)) == []
    program = compile_program(PROGRAM_LIBRARY * text)
    faults, limit_count = find_faults(program, text, calls)
    @test faults == []
    # More than three of four calls give a value, so the test is no list of limits.
    @test 4 * limit_count < length(calls)
    # The run process searches for free memory at each new value, moves each value that can move, and checks the memory.
    strict_faults, _ = withenv(() -> find_faults(program, text, calls), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")
    @test strict_faults == []
end

# DeepcopyOfNamedTuple
#
# `deepcopy` of a tuple with names gives a tuple with parts of its own (fault 255). A tuple with names is no `Tuple`, so it needs its own method of
# `deepcopy_internal`.

const COPY_PROGRAM = """
    struct Options
        names::Vector{String}
        limits::@NamedTuple{low::Int, high::Int}
    end
    function copy_tuple()::Int
        return deepcopy((1, 2))[2]
    end
    function copy_names()::Int
        return deepcopy((a = 1, b = 2)).b
    end
    # The copy has a list of its own.
    function copy_list()::Int
        first = (a = 1, b = [2])
        second = deepcopy(first)
        push!(second.b, 3)
        return length(first.b) * 10 + length(second.b)
    end
    function copy_in_list()::Int
        items = Any[(a = 1,), 2]
        return length(deepcopy(items))
    end
    function copy_in_struct()::Int
        return deepcopy(Options(["a"], (low = 1, high = 2))).limits.high
    end
    """

@testset "deepcopy of a tuple with names" begin
    calls = ["copy_tuple()", "copy_names()", "copy_list()", "copy_in_list()", "copy_in_struct()"]
    differences = with_library_case((send, _) -> compare_case(send, COPY_PROGRAM * make_text_functions(calls), ["run_$index" for index in eachindex(calls)]).differences, "DeepcopyOfNamedTuple")
    @test differences == []
end

# OpenCallWithNamedTuple
#
# An open call does not take a method for a tuple with names whose part is an abstract type (fault 316). `@NamedTuple{a::Dot}` is not below `@NamedTuple{a::Kind{T}}
# where {T}`, because the types in braces must be equal, so stock Julia throws a `MethodError`:
#
#     find(y::Int, x::@NamedTuple{a::Kind{T}}) where {T} = y;  find(hide(1), (a = Dot(1),))

const NAMED_START = """
    abstract type Kind{A} end
    struct Dot <: Kind{Int}
        size::Int
    end
    abstract type Shape end
    struct Line <: Shape
        size::Int
    end
    struct Box{A}
        value::A
    end
    function hide(value)::Any
        return value
    end
    """

# The type of the second argument, and a value for it.
const NAMED_ARGUMENTS = ["@NamedTuple{a::Kind{T}}" => "(a = Dot(1),)", "@NamedTuple{a::Kind{Int}}" => "(a = Dot(1),)", "@NamedTuple{a::Kind}" => "(a = Dot(1),)", "@NamedTuple{a::Shape}" => "(a = Line(1),)", "@NamedTuple{a::T}" => "(a = Dot(1),)", "@NamedTuple{a::Real}" => "(a = 1,)",
                         "@NamedTuple{a::Kind{T}, b::T}" => "(a = Dot(1), b = 1)", "@NamedTuple{a::Vector{T}}" => "(a = [1],)", "@NamedTuple{a::Vector{Kind{T}}}" => "(a = [Dot(1)],)", "Tuple{Kind{T},Int}" => "(Dot(1), 1)", "Tuple{@NamedTuple{a::Kind{T}},Int}" => "((a = Dot(1),), 1)",
                         "Vector{Kind{T}}" => "[Dot(1)]", "Box{Kind{T}}" => "Box(Dot(1))", "Box{@NamedTuple{a::Kind{T}}}" => "Box((a = Dot(1),))", "Vector{@NamedTuple{a::Kind{T}}}" => "[(a = Dot(1),)]", "Union{Nothing,@NamedTuple{a::Kind{T}}}" => "(a = Dot(1),)", "@NamedTuple{a::Box{T}}" => "(a = Box(1),)", "@NamedTuple{a::Box{Kind{T}}}" => "(a = Box(Dot(1)),)"]

@testset "an open call with a tuple with names" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    texts, names = String[], String[]
    for (index, (type, value)) in enumerate(NAMED_ARGUMENTS), (kind, call) in enumerate(["find_$index(1, $value)", "find_$index(hide(1), $value)", "find_$index(1, hide($value))", "find_$index(hide(1), hide($value))"])
        kind == 1 && push!(texts, "function find_$index(y::Int, x::$type)::Int$(contains(type, r"\bT\b") ? " where {T}" : "")\n return y\nend\n")
        push!(texts, "function use_$(index)_$kind()::String\n return string($call)\nend\nfunction try_$(index)_$kind(text::String)::String\n try\n  return use_$(index)_$kind()\n catch exception\n  exception isa MethodError && return \"MethodError\"\n  return \"another exception\"\n end\nend\n")
        push!(names, "$(index)_$kind")
    end
    text = NAMED_START * join(texts)
    refused = Set{String}()
    for (slot, line, message) in find_errors(ask_about(text))
        println(report, "error\t", slot, " line ", line, "\t", first(split(message, '\n')))
        found = match(r"^(?:use|try)_(\d+_\d)\(", slot)
        found === nothing ? foreach(kind -> push!(refused, "$(match(r"^find_(\d+)\(", slot)[1])_$kind"), 1:4) : push!(refused, found[1])
    end
    bad_methods = [index for index in eachindex(NAMED_ARGUMENTS) if all(kind -> "$(index)_$kind" in refused, 1:4)]
    is_taken(part) = !any(found -> found[1] in refused || parse(Int, split(found[1], '_')[1]) in bad_methods, eachmatch(r"^function (?:use|try)_(\d+_\d)\("m, part)) && !any(index -> startswith(part, "function find_$index("), bad_methods)
    taken = filter(name -> !(name in refused), names)
    differences = find_differences(NAMED_START * join(filter(is_taken, texts)), ["try_$name" => "" for name in taken])
    for ((slot, _), expected, result) in differences
        index, kind = parse.(Int, split(chopprefix(slot, "try_"), '_'))
        println(report, "DIFFERENT\t", NAMED_ARGUMENTS[index], " call ", kind, "\tJulia: ", expected, "\tGiulia: ", result.outcome, " ", first(split(result.text, '\n')))
    end
    println(report, length(taken) - length(differences), " same of ", length(names))
    report === devnull || close(report)
    @test filter(difference -> !contains(last(difference).text, "not in the language yet"), differences) == []
end

# ExecutableWithOpenTuple
#
# A file of `giulia build` makes the exact types of tuples that only the run knows. The output is the one of stock Julia.

const TYPE_PROGRAM = """
    struct Box{T}
        value::T
    end
    mutable struct Cache{K,V}
        keys::Vector{K}
        values::Vector{V}
    end
    struct Dot
        x::Int
    end
    struct Holder
        size::Int
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function start_cache(key::K, value::V) where {K,V}
        return Cache{K,V}(K[key], V[value])
    end
    function add!(cache::Cache{K,V}, key, value)::Bool where {K,V}
        if key isa K && value isa V
            push!(cache.keys, key)
            push!(cache.values, value)
            return true
        end
        return false
    end
    function read_value(word::String)::Any
        if word == "pair"
            return (1, word)
        elseif word == "names"
            return (name = word, count = 2)
        elseif word == "nested"
            return ((1, 2.5), (a = nothing,))
        elseif word == "empty"
            return ()
        elseif word == "dot"
            return Dot(3)
        elseif word == "holder"
            return Holder(4)
        end
        return ncodeunits(word)
    end
    function read_size(value)::String
        try
            return string(value.size)
        catch exception
            if exception isa FieldError
                return string(exception.type, " ", exception.field)
            end
            return "another"
        end
    end
    function make_often(value, count::Int)::Any
        kept = Any[]
        for index in 1:count
            push!(kept, make_box((value, index)))
        end
        return kept[count]
    end
    function main(words::Vector{String})::Int
        for word in words
            value = read_value(word)
            println(typeof(value))
            println(typeof(make_box(value)), " ", make_box(value))
            println(typeof(make_box((word, value))), " ", typeof((value, value)))
            println(typeof(Any[value]), " ", typeof([value]), " ", typeof((left = value,)))
            cache = start_cache(value, (value, 1))
            println(typeof(cache), " ", add!(cache, value, (value, 2)), " ", add!(cache, "no", (value, 2)), " ", length(cache.keys))
            println(read_size(value))
            println(typeof(make_often(value, 20000)))
            println(typeof(value) === typeof(read_value(word)), " ", typeof(value) <: Tuple, " ", read_value(word) isa typeof(value))
        end
        return 0
    end
    """

@testset "an executable makes the types of tuples that only the run knows" begin
    words = ["pair", "names", "nested", "empty", "dot", "holder", "other", "pair"]
    program_module = Module()
    Core.eval(program_module, Meta.parseall(TYPE_PROGRAM))
    path, file = mktemp()
    redirect_stdout(() -> Base.invokelatest(program_module.main, words), file)
    close(file)
    # Julia writes the module of a type of the program, and Giulia has no modules.
    expected = replace(read(path, String), r"(Main\.)?(var\"[^\"]*\"|anonymous)\." => "", "$program_module." => "")
    with_case("ExecutableWithOpenTuple") do send, folder
        code, answer = send("set", "main", "--whole"; input = "# group main.gl\n\n" * TYPE_PROGRAM)
        @test code == 0 && contains(answer, "\"errors\": []")
        for level in ("0", "2")
            path = joinpath(folder, "types$level")
            code, answer = send("build", "main", "main(Vector{String})", path, "--safety", level)
            @test code == 0
            code == 0 || (println(answer); continue)
            @test run_executable(path, words...) == (0, expected, "")
        end
    end
end

# InstanceWithOpenTuple
#
# An instance keeps tuples, and structs whose types come from a tuple that only the run knows, while the program gets new methods for these types and while a
# `collect` runs. Stock Julia gives each answer.

const INSTANCE_PROGRAM = """
    struct Small
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Cache{K,V}
        keys::Vector{K}
        values::Vector{V}
    end
    function hide(value::Any)::Any
        return value
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function start_cache(key::K, value::V) where {K,V}
        return Cache{K,V}(K[key], V[value])
    end
    function add!(cache::Cache{K,V}, key, value)::Bool where {K,V}
        if key isa K && value isa V
            push!(cache.keys, key)
            push!(cache.values, value)
            return true
        end
        return false
    end
    function name_kind(value)::String
        return "another"
    end
    # An instance makes only types that a code of its run names, so its first request calls this function.
    function list_types()::Vector{Any}
        return Any[Box{Tuple{Int,String}}, Box{Tuple{Int,Int}}, Box{@NamedTuple{a::Int, b::Small}}, Box{Tuple{Small,Tuple{Int,Int}}}, Box{Tuple{}}, Cache{Tuple{Int,Small},Tuple{Int}}, Tuple{Int,Small}, Tuple{Int}, Tuple{Int,String}]
    end
    function name_kinds(values::Vector{Any})::String
        text = ""
        for value in values
            text = string(text, name_kind(value), ";")
        end
        return text
    end
    """

const KEPT_VALUES = ["types = list_types()", "x = hide(1)", "small = hide(Small(3))", "pair = hide((x, \"a\"))", "box = make_box(pair)", "names = hide((a = x, b = small))", "cache = start_cache((x, small), (x,))", "tuple_type = typeof((x, small))",
                     "boxes = Any[box, make_box((x, x)), make_box(names), make_box((small, (x, 1))), make_box(()), pair, 5]"]

const INSTANCE_REQUESTS = ["typeof(pair) === Tuple{Int,String}", "typeof(box) === Box{Tuple{Int,String}}", "typeof(box) === typeof(make_box((2, \"b\")))", "string(typeof(cache))", "tuple_type === typeof((2, Small(4)))", "tuple_type === Tuple{Int,Small}",
                           "add!(cache, (hide(2), Small(1)), (x,))", "add!(cache, (hide(\"a\"), Small(1)), (x,))", "length(cache.keys)", "cache.keys[end] isa tuple_type", "string(typeof(boxes[3]))", "string(typeof(boxes[4]))", "typeof(boxes[5]) === Box{Tuple{}}",
                           "name_kind(box)", "name_kinds(boxes)", "pair == (1, \"a\")", "names == (a = 1, b = Small(3))", "string(boxes)", "hash(pair) == hash((1, \"a\"))", "(x, small) isa tuple_type"]

const INSTANCE_STEPS = ["a method for a tuple in braces" => "function name_kind(value::Box{Tuple{Int,String}})::String\n    return \"number and text\"\nend\n", "collect" => "",
                        "a method with type parameters for the parts" => "function name_kind(value::Box{Tuple{A,B}})::String where {A,B}\n    return \"a pair in braces\"\nend\n",
                        "a method for the names" => "function name_kind(value::Box{@NamedTuple{a::A, b::Small}})::String where {A}\n    return \"names\"\nend\n",
                        "a method for the tuple" => "function name_kind(value::Tuple)::String\n    return string(typeof(value))\nend\n", "collect" => "",
                        "another struct with the tuple" => "struct Pocket\n    place::Tuple{Int,Any}\nend\n", "a changed method" => "function name_kind(value)::String\n    return string(\"another \", typeof(value))\nend\n"]

@testset "an instance keeps tuples while its program changes" begin
    program_module = Module(:Program)
    Core.eval(program_module, Meta.parseall(INSTANCE_PROGRAM))
    find_expected(request) = replace(repr(Core.eval(program_module, Meta.parse(request))), r"(Main\.)?Program\." => "")
    foreach(request -> Core.eval(program_module, Meta.parse(request)), KEPT_VALUES)
    # This case has a server of its own, because `collect` works on the whole store.
    mktempdir() do folder
        with_new_server(joinpath(folder, "store"); seed = 9) do send
            code, answer = send("set", "main"; input = INSTANCE_PROGRAM)
            @test code == 0 && contains(answer, "\"errors\": []")
            @test first(send("start", "main", "worker")) == 0
            for request in KEPT_VALUES
                code, answer = send("evaluate", "worker", request)
                @test code == 0
                code == 0 || println(request, ": ", answer)
            end
            function ask_all(step)
                found = []
                for request in INSTANCE_REQUESTS
                    answer = ask_json(send, "evaluate", "worker", request)
                    given = (answer["code"], get(answer, "value", get(answer, "message", answer)))
                    expected = (0, find_expected(request))
                    given == expected || push!(found, (step, request, given, expected))
                end
                return found
            end
            @test ask_all("start") == []
            for (step, text) in INSTANCE_STEPS
                if step == "collect"
                    @test first(send("collect")) == 0
                else
                    code, answer = send("set", "main"; input = text)
                    @test code == 0 && contains(answer, "\"errors\": []")
                    code, answer = send("update", "worker")
                    @test code == 0
                    code == 0 || println(step, ": ", answer)
                    Core.eval(program_module, Meta.parseall(text))
                end
                @test ask_all(step) == []
            end
        end
    end
end

close_case_server()
