# A look at the branch `type-of-an-open-tuple` 211f8ff4d, before its land: the exact type of a tuple that only the run knows, in small programs as a person writes them. Each call is compared with stock Julia.
#
#   julia --project test/runtests.jl test/adversarial/OpenTupleInPrograms.jl

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const PROGRAM_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "array.gl", "function.gl", "list.gl", "range.gl", "text.gl", "character.gl", "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl", "deepcopy.gl", "eachsplit.gl", "task.gl", "pattern.gl", "match.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

const TUPLE_PROGRAM = """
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
    text, _ = make_call_program(TUPLE_PROGRAM, calls)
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
