# What programs do with the exact type of a tuple that only the run knows: the forms of the editor, an operator, a theme, the questions about a type, and the text of a `FieldError`. Each call is
# compared with stock Julia. `TupleTypeTest` has the type itself.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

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
