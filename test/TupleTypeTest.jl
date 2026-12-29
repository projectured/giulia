# The exact type of a tuple that only the run knows: `typeof` of it, a type parameter whose value is such a tuple, and the `FieldError` for a name that it does not have. A value of an
# open type has only the types of the parts of its tuple, so the run process makes the type. Each call is compared with stock Julia. In a run whose program can change, only a type
# that a text of the program names has a number.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText", "NewServerUse", "OpenStep")
using Random: Xoshiro, shuffle

const TUPLE_TYPES = """
    function hide(value::Any)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    struct Duo{A,B}
        first::A
        second::B
    end
    struct Dot
        x::Int
    end
    struct Named
        name::Int
    end
    struct Held
        pair::Tuple{Int,Any}
        named::@NamedTuple{a::Any,b::Int}
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function make_list(value::T) where {T}
        return [value]
    end
    function make_typed(value::T) where {T}
        return T[value]
    end
    function make_empty(value::T) where {T}
        return T[]
    end
    function make_duo(first::A, second::B) where {A,B}
        return Duo{A,B}(first, second)
    end
    function make_mixed(items::Vector{A}, count::Int, second::B) where {A,B}
        return Duo{Vector{A},B}(items, second)
    end
    function make_reader(value::T) where {T}
        return () -> T
    end
    function make_with_words(value::T; more = 1) where {T}
        return (Box{T}(value), more)
    end
    function make_rest(first::T, others::Int...) where {T}
        return T[]
    end
    function make_default(value::T, more::Int = 2) where {T}
        return Duo{T,Int}(value, more)
    end
    function pass(value::T) where {T}
        return make_box(value)
    end
    function test_type(value::T, other) where {T}
        return other isa T
    end
    function name_kind(kind::Type{T}) where {T}
        return T
    end
    struct Caller{T}
        kept::T
    end
    function (caller::Caller{T})(value::S) where {T,S}
        return (T[], S[value])
    end
    function take_rest(first::T, others...; more = 1) where {T}
        return (T[first], more, length(others))
    end
    function take_after(pair::Tuple, value::T) where {T}
        return T[value]
    end
    function take_box(box::Box{T}, value) where {T}
        return (T[], Box{T}(box.value))
    end
    function take_tuple(value::T) where {T<:Tuple}
        return T[value]
    end
    function take_other(value::T, other = value, last = T) where {T}
        return (T[value], other, last)
    end
    function wrap_often(value::T, depth::Int)::Any where {T}
        if depth == 0
            return T[value]
        end
        return wrap_often(hide((value, depth)), depth - 1)
    end
    function name_boxes(values)
        text = ""
        for value in values
            text = string(text, typeof(Box(value)), ";")
        end
        return text
    end
    function make_pair(value)::Tuple{Int,Any}
        return (1, value)
    end
    function make_named(value)::@NamedTuple{a::Any,b::Int}
        return (a = value, b = 1)
    end
    function make_steps(value)::Tuple
        return (value, value)
    end
    function make_options(value)::NamedTuple
        return (first = value, second = 2)
    end
    function make_numbers(count::Int)::Tuple{Vararg{Int}}
        numbers = ()
        for number in 1:count
            numbers = (numbers..., number)
        end
        return numbers
    end
    function name_steps(steps::Tuple)
        return typeof(steps)
    end
    function name_options(options::NamedTuple)
        return typeof(options)
    end
    function name_list(steps...)
        return typeof(steps)
    end
    function read_name(value)
        return value.name
    end
    function catch_text(action)::String
        try
            return string(action())
        catch exception
            if exception isa FieldError
                return string(exception.type, " has no ", exception.field)
            end
            return "another exception"
        end
    end
    """

# In each form, `V` is a value of an open type, and `S` is a value whose tuple type names a part of an open type.
const VALUE_FORMS = ["typeof(V)", "typeof(V) === typeof(V)", "typeof(make_box(V))", "typeof(make_list(V))", "typeof(make_typed(V))", "typeof(make_empty(V))", "typeof(make_duo(V, 1))", "typeof(make_duo(2.0, V))",
                     "typeof(make_duo(V, V))", "typeof(make_mixed([1], 3, V))", "make_reader(V)()", "make_reader(V) === make_reader(V)", "typeof(make_with_words(V)[1])", "typeof(make_with_words(V; more = V)[1])",
                     "typeof(make_rest(V))", "typeof(make_rest(V, 1, 2))", "typeof(make_default(V))", "typeof(make_default(V, 3))", "typeof(pass(V))", "test_type(V, V)", "test_type(V, hide((3, 4)))",
                     "name_kind(typeof(V))", "make_box(V) === make_box(V)", "make_box(V)", "isbitstype(typeof(V))", "typeof(V) <: Tuple", "typeof(V) == Tuple{Int,Int}", "catch_text(() -> read_name(V))",
                     "nameof(typeof(V))", "typeof(make_box(make_box(V)))", "fieldcount(typeof(V))", "hasfield(typeof(V), :a)", "typeof(Any[V])", "typeof((V, 1))", "typeof((c = V,))",
                     "Caller(V)(V)", "hide(Caller(V))(V)", "take_rest(V, V, 1, V)", "take_rest(V, V; more = V)", "take_after((1, 2), V)", "take_after(hide((1, \"x\")), V)", "take_box(hide(Box(V)), V)", "take_tuple(V)",
                     "take_other(V)", "take_other(V, 1, V)", "wrap_often(V, 2)", "name_boxes(Any[V, 1, V])"]
const OPEN_TUPLE_VALUES = ["(1, 2)", "(left = 1,)", "(1, \"x\")", "((1, 2), 'c')", "(a = (1, 2.0), b = nothing)", "()", "NamedTuple()", "([1], Dot(1))", "(:a, true, UInt8(1), 1.0f0)", "(Dot, Int)", "(Any[1], nothing)",
                           "(x = 0.0, y = 0.0, w = 1.0, h = 1.0)", "(hide, 1)", "Dot(1)", "3"]
const PART_FORMS = ["typeof(S)", "typeof(S) === typeof(S)", "typeof(make_box(S))", "typeof(make_list(S))", "make_box(S)", "fieldcount(typeof(S))", "isbitstype(typeof(S))", "isconcretetype(typeof(S))", "typeof(S) <: Tuple",
                    "typeof(S) == Tuple{Int,Int}", "typeof(S) <: Tuple{Int,Any}", "typeof((S, 1))", "typeof([S])", "ismutabletype(typeof(S))", "nameof(typeof(S))", "hasfield(typeof(S), :a)", "typeof(make_with_words(S)[1])",
                    "typeof(make_duo(S, S))"]
const PART_SOURCES = ["make_pair(hide(V))", "make_named(hide(V))", "make_steps(V)", "make_options(V)", "Held((1, V), (a = V, b = 1)).pair", "Held((1, V), (a = V, b = 1)).named", "(1, hide(V))", "(a = hide(V), b = 2)",
                      "make_numbers(0)", "make_numbers(3)", "((1, hide(V)), (c = hide(V),))"]
const LIST_CALLS = ["name_steps((1, hide(2)))", "name_steps((hide(\"a\"), hide(1.5)))", "name_options((a = hide(1),))", "name_list()", "name_list(1, hide(\"a\"))", "name_list(hide((1, 2)), 3)"]

"Calls of the forms: each one with each value, and each one with each source of a tuple and one value."
function make_type_calls()
    values = ["1", "\"x\"", "(1, 2)", "nothing", "'a'"]
    calls = [replace(form, "V" => "hide($value)") for form in VALUE_FORMS for value in OPEN_TUPLE_VALUES]
    append!(calls, [replace(form, "S" => replace(source, "V" => values[mod1(row + column, length(values))])) for (row, form) in enumerate(PART_FORMS) for (column, source) in enumerate(PART_SOURCES)])
    return ["string($call)" for call in unique([calls; LIST_CALLS])]
end

@testset "`typeof` and a type parameter give the exact type of a tuple that only the run knows" begin
    calls = make_type_calls()
    @test find_call_differences(TUPLE_TYPES, calls) == []
    # The run process searches for free memory at each new value, and it moves each value that can move.
    @test withenv(() -> find_call_differences(TUPLE_TYPES, calls[1:3:end]), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1") == []
end

# A tuple with a part of an open type goes into memory for its type. The run process then finds the type from the parts of the tuple, so the cost follows a type that only the run knows.
const TYPE_FACTS = """
    function type_part(value)
        pair = (1, value)
        return typeof(pair)
    end
    function type_nested(value)
        return typeof(((1, value), 2))
    end
    function has_type(value, count::Int)::Bool
        return typeof((count, value)) === Tuple{Int,Int}
    end
    function box_part(value)
        return make_box((1, value))
    end
    function type_open(value)
        return typeof(value)
    end
    function type_steps(steps::Tuple)
        return typeof(steps)
    end
    function type_union(value::Union{Nothing,Tuple{Int,Int}})
        return typeof(value)
    end
    function type_number(value::Union{Nothing,Int})
        return typeof(value)
    end
    function type_exact(count::Int)
        return typeof((count, 1))
    end
    """

@testset "the facts of a question about the type of a tuple" begin
    program = ask_about(TUPLE_TYPES * TYPE_FACTS)
    @test find_errors(program) == []
    @test find_memory_differences(program) == []
    slots = ["type_part(Any)", "type_nested(Any)", "has_type(Any, Int)", "box_part(Any)", "type_open(Any)", "type_steps(Tuple)", "type_union(Union{Nothing,Tuple{Int,Int}})", "type_number(Union{Nothing,Int})", "type_exact(Int)"]
    makes_nothing(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)).values[Compiler.FACT_MAKES_NOTHING] == Compiler.FACT_YES
    @test makes_nothing.(slots) == [false, false, false, false, true, true, true, true, true]
    @test check_exact_types.(Ref(program), slots) == [(kind, true) for kind in [fill(:open, 7); :exact; :exact]]
    calls = ["string($(replace(form, "V" => "hide((1, 2))")))" for form in VALUE_FORMS]
    @test find_missing_facts(TUPLE_TYPES, calls) == []
end

@testset "the code of the type of a tuple grows with the count of its parts, and not with the square of the count" begin
    program = ask_about(TUPLE_TYPES)
    list_parts(part, count) = "Tuple{$(join(fill(part, count), ","))}"
    read_size(type) = ncodeunits(Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, "type $type")).text)
    @testset "$form" for form in (count -> list_parts("String", count), count -> list_parts("Dot", count), count -> "Vector{$(list_parts("String", count))}")
        @test read_size(form(200)) > 200
        @test read_size(form(400)) < 2.2 * read_size(form(200))
    end
end

"The text of a random tuple, whose parts can be tuples."
function make_random_tuple(random, depth)
    parts = map(1:rand(random, 0:5)) do _
        depth > 0 && rand(random) < 0.3 ? make_random_tuple(random, depth - 1) : rand(random, ["1", "2.5", "\"x\"", "'a'", ":b", "true", "nothing", "Dot(1)", "UInt8(3)", "[1]", "Any[1]", "Int", "hide(1)", "hide(\"y\")", "make_pair(1)"])
    end
    has_names = rand(random, Bool)
    has_names && return "(; $(join(("$name = $part" for (name, part) in zip(shuffle(random, ["a", "b", "ab", "size", "e1"]), parts)), ", ")))"
    return length(parts) == 1 ? "($(only(parts)),)" : "($(join(parts, ", ")))"
end

@testset "the types of random tuples" begin
    random = Xoshiro(622)
    tuples = [make_random_tuple(random, 2) for _ in 1:120]
    @test find_call_differences(TUPLE_TYPES, ["string($(replace(form, "V" => "hide($tuple)")))" for tuple in tuples for form in ("typeof(V)", "typeof(make_box(V))", "make_list(V)")]) == []
end

# A new pass gives the code other tuples. The types have the same numbers each time, so the memory does not grow with the passes.
const TYPE_PASSES = PRIVATE_MEMORY_FUNCTION * TUPLE_TYPES * """
    function count_types(values::Vector{Any}, passes::Int)
        count = 0
        for pass in 1:passes
            for value in values
                if typeof(value) === Tuple{Int,Int} || typeof(make_box(value)) === Box{Tuple{Int,String}} || make_reader(value)() === @NamedTuple{a::Int}
                    count = count + 1
                end
            end
        end
        return count
    end
    function run_passes(text::String)
        values = Any[(1, 2), (1, text), (a = 1,), (1, 2, 3), (b = 1,), 4]
        first = count_types(values, 100)
        before = read_private_memory()
        second = count_types(values, 20000)
        return string(first, " ", second, " ", read_private_memory() - before < 500)
    end
    """

@testset "a loop over tuples of other types finds each type again" begin
    result = only(run_calls(compile_program(TYPE_PASSES), ["run_passes" => "a"]))
    @test (result.outcome, result.text) == (Giulia.passed, "300 60000 true")
end

# Uses of the editor. `=>` makes a `Pair` with a type parameter for the tuple with names, and `push!` changes this pair into the type of the elements of a list. `collect` asks for the
# type of each item, and `cell_type` for the type of a value that can be a tuple.
const EDITOR_USES = """
    struct Rectangle
        name::String
    end
    function hide(value::Any)::Any
        return value
    end
    function find_place(group, is_inside::Bool)
        if is_inside
            return nothing
        end
        return group => (x = 0.0, y = 0.0, w = 1.0, h = 1.0)
    end
    function collect_shared(items)
        found = nothing
        list = Any[]
        for item in items
            if found === nothing
                found = typeof(item)
            elseif typeof(item) !== found
                found = Any
            end
            push!(list, item)
        end
        return string(found, " ", list)
    end
    function walk!(group, rectangle, result)
        push!(result, group => rectangle)
        return result
    end
    function walk_open(group, rectangle)
        result = Pair{Rectangle,NamedTuple}[]
        return walk!(group, rectangle, result)
    end
    function join_bounds(bounds...)
        found = filter(bound -> bound !== nothing, Any[bounds...])
        if isempty(found)
            return nothing
        end
        return (minimum(first, found), maximum(last, found))
    end
    function cell_type(value)::Type
        return cell_type(typeof(value))
    end
    function cell_type(::Type{T})::Type where {T}
        return get_type_without_braces(T)
    end
    """

@testset "the uses of the editor" begin
    calls = ["string(find_place(hide(Rectangle(\"a\")), false))", "string(find_place(Rectangle(\"a\"), true))", "string(typeof(hide(Rectangle(\"a\")) => hide((x = 0.0, y = 1.0))))", "collect_shared(Any[(1.0, 2.0), (3.0, 4.0)])",
             "string(walk_open(Rectangle(\"a\"), (x = 0.0, y = 1.0)))", "string(walk_open(hide(Rectangle(\"a\")), hide((x = 0.0, y = 1.0))))", "string(typeof(walk_open(Rectangle(\"a\"), hide((x = 0.0, y = 1.0)))[1]))",
             "string(walk!(hide(1), hide((x = 0.0, y = 1.0)), hide(Any[])))", "string(join_bounds((0.0, 1.5), nothing, (-1.0, 2.0)))", "string(join_bounds(nothing, nothing, nothing))", "string(join_bounds(hide((1, 2)), hide(nothing)))",
             "string(cell_type((0.5, 1.0)))", "string(cell_type(hide((0.5, 1.0))))", "string(cell_type(hide((a = 0.5,))))", "string(cell_type(hide(Rectangle(\"a\"))))", "string(cell_type(hide([1])))",
             "collect_shared(Any[(1.0, 2.0), nothing])", "collect_shared(hide(Any[(1, 2.0), (1, 2)]))", "collect_shared(((1, 2), (3, 4)))"]
    library = join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl"]), "\n") * "\n"
    @test find_call_differences(EDITOR_USES, calls; library) == []
end

# An operator is a call of its function, so its values follow the rules of each other call.
const OPERATOR_USES = """
    struct Own
        size::Int
    end
    function Base.:(+)(one::Own, other::T) where {T}
        return T[other]
    end
    function Base.:(<)(one::T, other::Own) where {T}
        return T
    end
    function hide(value::Any)::Any
        return value
    end
    function pair_part(value)
        return (value, 1) => 2
    end
    function pair_second(value)
        return 1 => (value, 1)
    end
    function pair_names(value)
        return (a = value,) => (value, "x")
    end
    function pair_inner(value)
        return (1 => (value, 2)) => (value, 3)
    end
    function list_pairs(value)
        return [(value, 1) => 2, (value, 2) => 3]
    end
    function add_part(value)
        return Own(1) + (value, 1)
    end
    function less_part(value)
        return (value, 1) < Own(1)
    end
    function equal_part(value)
        return ((value, 1) => 2) == ((1, 1) => 2)
    end
    function equal_tuple(value)
        return (value, 1) == (1, 1)
    end
    """

@testset "an operator with a tuple whose type only the run knows" begin
    kinds = ["pair_part", "pair_second", "pair_names", "pair_inner", "list_pairs", "add_part", "less_part", "equal_part", "equal_tuple"]
    calls = ["string($kind($value))" for kind in kinds for value in ("1", "hide(\"a\")", "hide((1, 2.0))")]
    types = ["string(typeof($kind($value)))" for kind in kinds for value in ("hide(1)", "hide((a = 1,))")]
    library = join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl"]), "\n") * "\n"
    @test find_call_differences(OPERATOR_USES, [calls; types]; library) == []
end

# The values of a theme of the editor: a cell of the type `NamedTuple` keeps a tuple whose names and types only the run knows. A struct with an own `getproperty` gives a use of an
# open value the type `Any`, so `style.size` takes the part of the tuple.
const THEME_USES = """
    struct Computation
        computation::Function
    end
    struct Constant{V}
        value::V
    end
    struct ThemeCell{T}
        computation::Function
        function ThemeCell{T}(marker::Computation) where {T}
            return new{T}(marker.computation)
        end
        function ThemeCell{T}(value) where {T}
            if value isa T
                found = value
            else
                found = T[value][1]
            end
            kept = Constant(found)
            return new{T}(() -> kept.value)
        end
    end
    struct Record
        values::Dict{Symbol,Any}
    end
    struct Theme
        font::String
        size::Int
        inset::Tuple{Int,Float64}
        role::NamedTuple
    end
    struct Printer{S}
        style::S
    end
    function Base.getproperty(record::Record, name::Symbol)
        return getfield(record, :values)[name]
    end
    function hide(value::Any)::Any
        return value
    end
    function make_theme(size::Int)
        return Theme("mono", size, (size, 0.5), (weight = size, color = ("red", 1)))
    end
    function read_cell(cell::ThemeCell{T}) where {T}
        return cell.computation()::T
    end
    function unwrap(value)
        if value isa ThemeCell
            return read_cell(value)
        end
        return value
    end
    function take_values(theme, names)
        parts = Any[]
        for name in names
            push!(parts, getproperty(theme, name::Symbol))
        end
        return NamedTuple{names}((parts...,))
    end
    function make_theme_cell(::Type{T}, theme, compute) where {T}
        return ThemeCell{T}(Computation(() -> compute(theme)))
    end
    function make_style(type::Type{K}, theme) where {K}
        names = fieldnames(type)
        if theme === nothing
            return take_values(make_theme(12), names)
        end
        return make_theme_cell(NamedTuple, theme, values -> take_values(values, names))
    end
    function describe(printer)
        style = unwrap(printer.style)
        return string(style.font, " ", style.size, " ", style.inset[2], " ", style.role.color, " ", style)
    end
    function get_parameter(::Printer{S}) where {S}
        return S
    end
    function list_same(value::T) where {T}
        return T[value]
    end
    """

@testset "the values of a theme, a tuple with names that only the run knows" begin
    themes = ("make_theme(3)", "nothing", "hide(make_theme(3))", "hide(nothing)")
    calls = [replace(call, "THEME" => theme) for theme in themes for call in ("describe(Printer(make_style(Theme, THEME)))", "string(typeof(Printer(make_style(Theme, THEME))))", "string(get_parameter(Printer(unwrap(make_style(Theme, THEME)))))",
                                                                              "string(typeof(Constant(unwrap(make_style(Theme, THEME)))))", "string(list_same(unwrap(make_style(Theme, THEME))))")]
    values = ("(a = 1, b = (2, 3.0))", "hide((a = 1, b = (2, 3.0)))", "hide((a = (b = 1,), c = \"x\"))", "(a = hide((1, 2)),)", "hide(NamedTuple())")
    cells = [replace(call, "VALUE" => value) for value in values for call in ("string(unwrap(ThemeCell{NamedTuple}(VALUE)))", "string(typeof(ThemeCell{NamedTuple}(VALUE)))", "string(unwrap(ThemeCell{NamedTuple}(Computation(() -> VALUE))))")]
    library = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl"]), "\n") * "\n"
    @test find_call_differences(THEME_USES, [calls; cells]; library) == []
end

# What the editor does with the type of a value that can be a tuple: the constructor of a document has the type of each field in its braces, and a view asks for the names of the fields.
const TYPE_USES = """
    struct Page
        title::Any
        count::Any
    end
    struct Document{A,B}
        first::A
        second::B
        function Document(first, second)
            return new{typeof(first),typeof(second)}(first, second)
        end
    end
    function hide(value::Any)::Any
        return value
    end
    function is_followable(document)
        names = fieldnames(typeof(document))
        return length(names) > 0 && all(name -> getfield(document, name) isa Int, names)
    end
    function has_field(value, name::Symbol)
        return hasfield(typeof(value), name)
    end
    function has_same_type(one, other)
        return typeof(one) === typeof(other)
    end
    function get_kind(value)
        return get_type_kind(typeof(value))
    end
    function get_type_kind(::Type{T}) where {T}
        return "each type"
    end
    function get_type_kind(::Type{<:Tuple})
        return "a tuple"
    end
    function get_type_kind(::Type{<:NamedTuple})
        return "a tuple with names"
    end
    function count_types(values)
        counts = Dict{Type,Int}()
        for value in values
            counts[typeof(value)] = get(counts, typeof(value), 0) + 1
        end
        lines = String[]
        for type in keys(counts)
            push!(lines, string(type, " ", counts[type]))
        end
        return string(sort(lines))
    end
    function find_error_text(value)
        try
            error("no projection for type \$(typeof(value))")
        catch exception
            return exception.msg
        end
    end
    """

@testset "the type of a tuple in the questions of the editor" begin
    values = ("(1, 2)", "hide((1, 2))", "(hide(1), hide(\"a\"))", "hide((1, (2, 3.0)))", "(title = 1, count = hide(2))", "hide((title = 1, count = \"x\"))", "hide(Page(1, 2))")
    questions = ("string(typeof(Document(VALUE, 1)), typeof(Document(nothing, VALUE)))", "string(has_field(VALUE, :title), has_field(VALUE, :size))", "string(has_same_type(VALUE, VALUE), has_same_type(VALUE, hide((1, 2))))", "get_kind(VALUE)",
                 "count_types(Any[VALUE, 1, VALUE])", "find_error_text(VALUE)", "string(fieldcount(typeof(VALUE)), isstructtype(typeof(VALUE)), nameof(typeof(VALUE)))", "string(hash(typeof(VALUE), UInt64(3)) == hash(typeof(VALUE), UInt64(3)))")
    calls = [replace(question, "VALUE" => value) for question in questions for value in values]
    names = ["string(is_followable($value))" for value in values if contains(value, "title") || contains(value, "Page")]
    library = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl", "type.gl"]), "\n") * "\n"
    @test find_call_differences(TYPE_USES, [calls; names]; library) == []
end

# The text of the error starts with the name of the type without its braces. Stock Julia writes the names of the fields behind it, and Giulia does not for any type.
const FIELD_ERRORS = """
    struct Holder
        size::Int
    end
    function get_size(value)
        return value.size
    end
    function names_type(value, name::String)::Bool
        try
            return get_size(value) == 0
        catch exception
            return startswith(sprint(showerror, exception), string("FieldError: type ", name, " has no field `size`"))
        end
    end
    """

@testset "the name of the type in the text of a `FieldError`" begin
    calls = ["string(names_type((1, 2), \"Tuple\"))", "string(names_type((a = 1,), \"NamedTuple\"))", "string(names_type((a = 1, b = (2, \"x\")), \"NamedTuple\"))", "string(names_type(NamedTuple(), \"NamedTuple\"))",
             "string(names_type(\"a\", \"String\"))", "string(names_type((a = 1,), \"@NamedTuple\"))"]
    library = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                            "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl"]), "\n") * "\n" * TEXT_FUNCTIONS
    @test find_call_differences(FIELD_ERRORS, calls; library) == []
end

@testset "the type of a tuple with a `Val` ends the run, and no catch takes this end" begin
    calls = ["catch_text(() -> $call)" for call in ("typeof(hide((Val(:a), 1)))", "make_box(hide((1, Val(2))))", "make_list(hide((Val(:a), 1)))", "[hide((Val(:a), 1))]", "typeof(hide((a = (Val(:a),),)))", "hide((Val(:a), 1)).name")]
    text, runs = make_call_program(TUPLE_TYPES, calls)
    results = run_calls(compile_program(text), runs)
    message = "the type of a tuple with a `Val` whose value only the run knows is not in the language yet"
    @test [call => (result.outcome, result.text) for (call, result) in zip(calls, results) if (result.outcome, result.text) != (Giulia.stopped, message)] == []
end

@testset "a run whose program can change has only the tuple types that a text names" begin
    with_new_server(mktempdir()) do send
        ask(call) = last(send("evaluate", "work", call))
        refusal = "\"outcome\": \"stopped\", \"reason\": \"a type that no text of the program names, in a run whose program can change, is not in the language yet"
        text = "$(TUPLE_TYPES)function show_type(value)\n return string(typeof(value))\nend\nfunction show_box(value)\n return string(typeof(make_box(value)))\nend\nfunction take_name(value)\n return catch_text(() -> value.name)\nend\n"
        named = "function name_types()\n return string(Tuple{Int,Int}, Box{Tuple{Int,Int}})\nend\nfunction main()\n return nothing\nend\n"
        @test first(send("set", "main"; input = text * named)) == 0
        @test first(send("start", "main", "work")) == 0
        @test contains(ask("name_types()"), "Tuple{Int64, Int64}Box{Tuple{Int64, Int64}}")
        @test contains(ask("show_type((1, 2))"), "\\\"Tuple{Int64, Int64}\\\"") && contains(ask("show_box((1, 2))"), "\\\"Box{Tuple{Int64, Int64}}\\\"")
        @test contains(ask("show_type((1, 2, 3, \"a\", :b))"), refusal) && contains(ask("show_box((1, 2, 3, \"a\", :b))"), refusal)
        @test contains(ask("show_type((1, 2))"), "\\\"Tuple{Int64, Int64}\\\"")
        @test contains(ask("take_name((a = 1, b = 2))"), "no part of the tuple has the name name, its names are a,b")
    end
end
