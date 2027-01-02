# The ways to a general code that makes types when the program runs: keywords, default values, constructors, closures, struct values and functions as values. Each call is compared with stock Julia.

load_helpers("CallComparison", "MadeTypePrograms")

using Random: Xoshiro, shuffle

# The other ways to a method with type parameters: keywords, default values, constructors, closures, the call of a struct value, a function as a value and `hasmethod`. Some of the
# functions use a type parameter as a value.
const OTHER_WAYS = SHOWN_TYPES * """
    struct Held{T}
        value::T
        size::Int
        function Held{T}(value::T) where {T}
            return new{T}(value, 1)
        end
        function Held{T}(values::Vector{T}, size::Int) where {T}
            return new{T}(values[1], size)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.size, ")")
    end
    function keep(value::T; other::T = value, count::Int = 2) where {T}
        return string(show_value(other), count)
    end
    function keep_result(value::T; other = value)::T where {T}
        return other
    end
    function keep_array(value::T; others::Vector{T} = T[]) where {T}
        push!(others, value)
        return show_value(others)
    end
    function keep_type(value::T; type = T) where {T}
        return string(type === T)
    end
    # Each default value fits only for some types.
    function keep_count(value::T; count::Int = value) where {T}
        return string("count ", count)
    end
    function keep_same(value::T; same::T = 1)::String where {T}
        return show_value(same)
    end
    function keep_ones(value::T; count::Int = 1, others::Vector{T} = [1]) where {T}
        return string(count, show_value(others))
    end
    function use_count(value, other)
        return string(keep_count(value; count = 2), keep_count(value))
    end
    function use_same(value, other)
        return string(keep_same(value; same = value), keep_same(value))
    end
    function use_ones(value, other)
        return keep_ones(value; count = 2)
    end
    function use_keywords(value::T, other) where {T}
        return string(keep(value), keep(value; count = 3), keep(value; other = value), keep_array(value), keep_array(value; others = [value]), keep_type(value),
                      keep_type(value; type = Int))
    end
    function use_other_keyword(value, other)
        return keep(value; other = other)
    end
    function use_kept_result(value, other)
        # Another value than a number changes into no other type of the list.
        if value isa Number && other isa Number
            return string(show_value(keep_result(value)), show_value(keep_result(value; other = other)))
        end
        return string(show_value(keep_result(value)), show_value(keep_result(value; other = value)))
    end
    function give(value::T, item::T = value, count::Int = 2) where {T}
        return string(show_value(item), count)
    end
    function use_defaults(value::T, other) where {T}
        return string(give(value), give(hide(value), value), give(value, value, 3))
    end
    function use_other_default(value, other)
        return give(value, other)
    end
    function use_constructors(value, other)
        return string(show_value(Box(value)), show_value(Cell(value, 1)), show_value(Box(Box(other))))
    end
    function use_item_constructor(value::T, other) where {T}
        return show_value(Items(T[value], other))
    end
    function use_braces(value::T, other) where {T}
        return string(show_value(Held{T}(value)), show_value(Held{T}([value], 5)))
    end
    function use_other_braces(value::T, other) where {T}
        return show_value(Held{T}(other))
    end
    function run_action(action::Function, value)
        return action(value)
    end
    function close(value::T, other) where {T}
        test = item -> item isa T
        make = () -> Box{T}(value)
        outer = item -> (last -> last isa T && item isa T)
        run_again = run_action(test, other)
        return string(test(value), test(other), run_again === test(other), show_value(make()), outer(value)(other), outer(value)(value))
    end
    function make_test(value::T) where {T}
        return item -> item isa T
    end
    function close_later(value, other)
        first = make_test(value)
        second = make_test(other)
        return string(first(value) === true, first(other) === true, second(value) === true, hide(first) === hide(make_test(value)), hide(first) === hide(second))
    end
    function (box::Box{T})(item::T) where {T}
        return show_value(item)
    end
    function (cell::Cell{T})(item) where {T}
        return string(item isa T, cell.size)
    end
    function call_values(value, other)
        return string(hide(Box(value))(value)::String, hide(Cell(value, 3))(other)::String)
    end
    function call_other_value(value, other)
        return hide(Box(value))(other)::String
    end
    function make_held(value::T) where {T}
        return Held{T}(value)
    end
    function Nested{T,S}(value::T) where {T,S}
        return Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[], 1), nothing)
    end
    function use_own_constructor(value::T, other::S) where {T,S}
        return string(show_value(Nested{T,S}(value)), show_value(Nested{T,S}(Box{T}(value), Cell{Vector{S}}([other], 2), Box{S}(other))))
    end
    function use_functions(value, other)
        return string(show_value(run_action(make_held, value)), show_value(hide(make_held)(other)))
    end
    function accept(value::Int)
        return 1
    end
    function accept(values::Vector{T}, value::T) where {T}
        return 2
    end
    function has_methods(value::T, other::S) where {T,S}
        return string(hasmethod(accept, Tuple{T}), hasmethod(accept, Tuple{T,S}), hasmethod(accept, Tuple{Vector{T},S}))
    end
    function find_type(value::T) where {T}
        return T
    end
    function is_int(type)
        return type === Int
    end
    function use_type(value::T, other) where {T}
        type = T
        return string(type === T, type === Int, is_int(T), T == Int, find_type(value) === T, find_type(other) === T)
    end
    """
const OTHER_FUNCTIONS = ("use_keywords", "use_other_keyword", "use_kept_result", "use_defaults", "use_other_default", "use_constructors", "use_item_constructor", "use_braces", "use_other_braces",
                         "use_own_constructor", "close", "close_later", "call_values", "call_other_value", "use_functions", "has_methods", "use_type", "use_count", "use_same", "use_ones")
const OTHER_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(OTHER_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(100 + index), MADE_PAIRS)[1:40]]]

@testset "each way to a method with type parameters runs its general code" begin
    @test find_call_differences(OTHER_WAYS, OTHER_CALLS) == []
end

# A constructor calls a type in braces with a value of the type `Any`: `Held{T}(value)` with the `T` of the constructor itself, of the method around the call, and with an exact type.
const HELD_VALUES = SHOWN_TYPES * """
    abstract type AbstractHeld end
    mutable struct Held{T} <: AbstractHeld
        value::T
        count::Int
        function Held{T}(value) where {T}
            return new{T}(value, 0)
        end
    end
    mutable struct Late{T} <: AbstractHeld
        value::Any
        make::Function
        function Late{T}(make::Function) where {T}
            return new{T}(nothing, make)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.count, ")")
    end
    struct Row
        label::Held{Any}
        size::Held{Int}
        function Row(label, size)
            return new(Held{Any}(label), Held{Int}(size))
        end
    end
    struct Column{T}
        held::Held{T}
        function Column{T}(value) where {T}
            return new{T}(Held{T}(value))
        end
    end
    struct Table{T}
        held::Held{T}
        label::Held{Any}
        size::Int
        function Table(value::T, label; size = 1) where {T}
            return new{T}(Held{T}(value), Held{Any}(label), size)
        end
    end
    function make_row(value, other)
        row = Row(value, other)
        return string(show_value(row.label), show_value(row.size))
    end
    function make_number_column(value, other)
        return string(show_value(Column{Int}(value).held), show_value(Column{Any}(other).held), show_value(Column{Item}(Label(3)).held))
    end
    function make_column(value::T, other) where {T}
        return show_value(Column{T}(other).held)
    end
    function make_same_column(value::T, other) where {T}
        return show_value(Column{T}(value).held)
    end
    function make_table(value, other)
        table = Table(value, other; size = 3)
        return string(show_value(table.held), show_value(table.label), table.size)
    end
    function make_late(value::T, other) where {T}
        late = Late{T}(() -> other)
        return string(late isa Late{T}, show_value(late.make()), late.value === nothing)
    end
    """
const HELD_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(("make_row", "make_number_column", "make_column", "make_same_column", "make_table", "make_late"))
                    for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); [(value, "1") for value in MADE_VALUES]; shuffle(Xoshiro(200 + index), MADE_PAIRS)[1:30]]]

@testset "a constructor calls a type in braces with a value whose type only the run knows" begin
    differences = find_call_differences(HELD_VALUES, HELD_CALLS)
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 10
end

# The braces of each call give the type parameters of the constructor, and only the run knows the type of the value. So the value of the call has the exact type that the call names, and
# it can stand in a tuple with a written type. The value of `make_wrong` can not have its second field, so each call there throws, and `make_ordered` shows that `new` changes each value before it
# computes the next one.
const EXACT_VALUES = SHOWN_TYPES * """
    struct Wide{T}
        items::Vector{T}
        Wide{T}(items) where {T} = new{T}(items)
    end
    struct Kept{T}
        value::T
        size::Int
        Kept{T}(value::T; size = 1) where {T} = new{T}(value, size)
    end
    struct Two{T,S}
        first::T
        second::S
        Two{T,S}(first::T) where {T,S} = new{T,S}(first, first)
        Two{T,S}(values::Vector{T}) where {T,S} = new{T,S}(values[1], values[end])
        Two{T,S}(first::T, second) where {T,S<:Union{Int,String}} = new{T,S}(first, second)
    end
    function add_note(value::T, text::String, notes::Vector{String}) where {T}
        push!(notes, text)
        return value
    end
    struct Ordered{T,S}
        first::T
        second::S
        Ordered{T,S}(value::S, notes::Vector{String}) where {T,S} = new{T,S}(add_note(value, "first", notes), add_note(value, "second", notes))
        Ordered{T,S}(value::T, other, notes::Vector{String}) where {T,S} = new{T,S}(add_note(value, "first", notes), add_note(value, "second", notes))
    end
    struct Open{T}
        value::T
        Open{T}(value::T, other::S) where {T,S} = new{T}(value)
    end
    function make_wide(value, other)
        pair::Tuple{Symbol,Wide{Int}} = (:wide, Wide{Int}(value))
        return string(pair[1], show_value(pair[2].items))
    end
    function make_wide_label(value, other)
        pair::Tuple{Wide{Label},Int} = (Wide{Label}(value), 3)
        return string(show_value(pair[1].items), pair[2])
    end
    function make_kept(value, other)
        pair::Tuple{Kept{Int},Symbol} = (Kept{Int}(value), :kept)
        return string(show_value(pair[1].value), pair[1].size, pair[2])
    end
    function make_kept_tuple(value, other)
        pair::Tuple{Int,Kept{Tuple{Int,String}}} = (5, Kept{Tuple{Int,String}}(value; size = 2))
        return string(pair[1], pair[2].value[1], pair[2].value[2], pair[2].size)
    end
    function make_kept_size(value, other)
        pair::Tuple{Kept{String},Int} = (Kept{String}(value; size = other), 1)
        return string(pair[1].value, pair[1].size, pair[2])
    end
    function make_two(value, other)
        pair::Tuple{Two{Int,Int},Int} = (Two{Int,Int}(value), 1)
        return string(pair[1].first, pair[1].second, pair[2])
    end
    function make_two_values(value, other)
        pair::Tuple{Two{Float64,String},Int} = (Two{Float64,String}(value, other), 1)
        return string(pair[1].first, pair[1].second, pair[2])
    end
    function make_wrong(value, other)
        pair::Tuple{Two{Float64,String},Int} = (Two{Float64,String}(value), 1)
        return string(pair[1].first, pair[1].second, pair[2])
    end
    make_known_wrong(value, other) = Two{Float64,String}(2.5).second
    function make_ordered(value, other)
        notes = String[]
        try
            push!(notes, string(Ordered{String,Float64}(value, notes).second))
        catch exception
            push!(notes, exception isa MethodError ? "no method" : "another")
        end
        try
            push!(notes, string(Ordered{Float64,String}(value, other, notes).first))
        catch exception
            push!(notes, exception isa MethodError ? "no method" : "another")
        end
        text = ""
        for note in notes
            text = string(text, note, " ")
        end
        return text
    end
    function make_open(value, other)
        return show_value(Open{Int}(value, other).value)
    end
    """
const EXACT_PAIRS = [[(value, "1") for value in [MADE_VALUES; "(1, \"a\")"; "(\"a\", 1)"; "[1, 2]"; "[1.0]"; "Int[]"]]; ("\"a\"", "2.0"); ("\"a\"", "2.5"); ("2.5", "\"b\""); ("2.5", "1")]
const EXACT_CALLS = ["$name(hide($value), hide($other))"
                     for name in ("make_wide", "make_wide_label", "make_kept", "make_kept_tuple", "make_kept_size", "make_two", "make_two_values", "make_wrong", "make_known_wrong", "make_ordered", "make_open") for (value, other) in EXACT_PAIRS]

@testset "a constructor makes a value of the type in the braces of its call, also for a value whose type only the run knows" begin
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of `Vector{"), find_call_differences(EXACT_VALUES, EXACT_CALLS)) == []
end

# No `catch` takes the error here, so the run ends with the `MethodError`. As at each stop of an exact code, its reason is the text of the compiler. `new` changes an `Int` into a `Float64`, so only a
# value without such a change stops.
@testset "a value that does not fit its field in `new` throws a `MethodError`" begin
    text = """
        struct Two{T,S}
            first::T
            second::S
            Two{T,S}(value::T) where {T,S} = new{T,S}(value, value)
        end
        struct Changed{T,S}
            first::T
            second::S
            Changed{T,S}(value::S) where {T,S} = new{T,S}(value, value)
        end
        const HELD = Any[2.5, "a", 1]
        make_open(text::String) = string(Two{Float64,String}(HELD[1]).second)
        make_known(text::String) = string(Two{Float64,String}(2.5).second)
        make_right(text::String) = string(Two{String,String}(HELD[2]).second)
        change_open(text::String) = (made = Changed{Float64,Int}(HELD[3]); string(made.first, " ", made.second))
        change_known(text::String) = (made = Changed{Float64,Int}(1); string(made.first, " ", made.second))
        """
    program = compile_program(text)
    results = run_calls(program, [("make_open", "a"), ("make_known", "a")])
    reason = "field second needs String, value gives Float64"
    @test [(result.outcome, result.exception, result.text) for result in results] == fill((Giulia.stopped, "MethodError", reason), 2)
    @test find_differences(program, text, ["make_right" => "a", "change_open" => "a", "change_known" => "a"]) == []
end

# A constant with a written type of a tuple takes the value only when the type of each part is known.
const EXACT_CONSTANTS = """
    struct Wide{T}
        items::Vector{T}
        Wide{T}(items) where {T} = new{T}(items)
    end
    struct Sized{T}
        items::Vector{T}
        size::Int
        Sized{T}(items; size = 1) where {T} = new{T}(items, size)
    end
    make_wide(items::AbstractVector{String}) = Wide{String}(items)
    make_sized(items::AbstractVector{String}) = Sized{String}(items; size = 3)
    const PAIRS::@NamedTuple{first::Tuple{Symbol,Wide{String}}} = (first = (:neutral, make_wide(["a"])),)
    const SIZED::Tuple{Sized{String},Int} = (make_sized(["a", "b"]), 2)
    show_pairs(text::String) = string(typeof(PAIRS.first[2]) === Wide{String}, length(PAIRS.first[2].items), SIZED[1].size, typeof(SIZED[1]) === Sized{String})
    """

@testset "the compiler knows the type in the braces of a call, also when only the run knows the type of a value" begin
    @test find_errors(ask_about(EXACT_CONSTANTS)) == []
    @test find_differences(compile_program(EXACT_CONSTANTS), EXACT_CONSTANTS, ["show_pairs" => "a"]) == []
end

@testset "the compiler finds the facts of each general code behind a way" begin
    @test find_missing_facts(OTHER_WAYS, OTHER_CALLS[1:7:end]) == []
    @test find_missing_facts(HELD_VALUES, HELD_CALLS[1:7:end]) == []
end
