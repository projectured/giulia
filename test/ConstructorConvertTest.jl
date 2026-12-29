# The default constructors of a struct beside its own methods: which one takes a call, and how the value of a field changes with a method of `convert` of the library. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

# Each struct has a method of its own, which calls the default constructor with a value of another type than that of the field.
const OWN_CONSTRUCTOR_PROGRAM = """
    struct Single
        items::Vector{Any}
    end
    function Single()
        return Single([1, 2])
    end
    struct Later
        items::Vector{Float64}
        count::Float64
        parts::Dict{Any,Any}
    end
    function Later(size::Int)
        return Later([size], size, Dict("a" => size))
    end
    mutable struct Kept
        names::Set{Any}
        items::Union{Nothing,Vector{Any}}
    end
    function Kept()
        return Kept(Set([1]), [2, 3])
    end
    mutable struct Bag
        items::Vector{Any}
    end
    struct Holder
        bag::Bag
        name::String
    end
    function Holder()
        return Holder([4, 5], "b")
    end
    struct Couple{T}
        first::Vector{T}
        second::Vector{T}
    end
    function Couple()
        return Couple{Any}([1], Any[2])
    end
    function Base.convert(::Type{Bag}, items::Vector{Int})::Bag
        return Bag([items[1]])
    end
    function hide(value)::Any
        return value
    end
    function describe(values...)
        text = ""
        for value in values
            text = string(text, typeof(hide(value)), " ", value, "; ")
        end
        return text
    end
    function describe_later(later::Later)
        return describe(later.items, later.count, later.parts)
    end
    function describe_kept(kept::Kept)
        return describe(kept.names, kept.items)
    end
    function describe_holder(holder::Holder)
        return describe(holder.bag.items, holder.name)
    end
    function describe_couple(couple)
        return describe(couple.first, couple.second)
    end
    function check_copy_of_own()
        items = Any[1]
        same = Single(items)
        numbers = [1]
        other = Single(numbers)
        push!(items, 2)
        push!(numbers, 2)
        return string(length(same.items), length(other.items))
    end
    """

@testset "the default constructor beside an own method changes its values as in stock Julia" begin
    calls = ["describe(Single().items)", "describe(Single([true]).items)", "describe(Single(Any[1, \"a\"]).items)", "describe_later(Later(7))", "describe_later(Later([1.5], 2.5, Dict{Any,Any}()))", "describe_kept(Kept())",
             "describe_kept(Kept(Set{Any}(), nothing))", "describe_kept(Kept(Set([\"a\"]), [\"b\"]))", "describe_holder(Holder())", "describe_holder(Holder(Bag(Any[1]), \"c\"))", "describe_couple(Couple())",
             "describe_couple(Couple{Float64}([1], [2]))", "check_copy_of_own()"]
    hidden = ["describe(Single(hide([1])).items)", "describe_later(Later(hide([1]), hide(2), hide(Dict(1 => 2))))", "describe_kept(Kept(hide(Set([1])), hide([\"b\"])))", "describe_holder(Holder(hide([4]), \"c\"))",
              "describe_couple(Couple{Any}(hide([1]), hide([2])))", "describe(Single(hide(1)).items)", "describe_holder(Holder(hide([\"a\"]), \"c\"))"]
    @test find_call_differences(OWN_CONSTRUCTOR_PROGRAM, [calls; hidden]; library = CONVERT_LIBRARY) == []
end

# Structs with a method beside their default constructors: the name, the types of the fields, and the arguments and the limits of the method. In stock Julia, the second default constructor takes each
# value for each field and changes it, so it wins against a method such as `Rest(items...)`.
const CONSTRUCTOR_RIVALS = [
    ("Rest", ["Vector{Any}"], "items...", ""), ("Moves", ["Vector{Any}"], "items::Move...", ""), ("Lists", ["Vector{Any}"], "items::Vector...", ""), ("Parts", ["Vector{Any}"], "items::Vector{T}...", " where {T}"),
    ("Either", ["Vector{Any}"], "items::Union{Move,Vector{Move}}...", ""), ("Free", ["Vector{Any}"], "items::T...", " where {T}"), ("Limited", ["Vector{Any}"], "items::T...", " where {T<:Move}"),
    ("Named", ["Vector{Any}"], "items...; size = 1", ""), ("Open", ["Any"], "items...", ""), ("Exact", ["Vector{Int}"], "items::Vector{Int}...", ""), ("Box{T}", ["Vector{T}"], "items...", ""),
    ("Same", ["Vector{Any}"], "items", ""), ("Typed", ["Vector{Any}"], "items::T", " where {T}"), ("Given", ["Vector{Any}"], "items, count = 1", ""),
    ("After", ["Vector{Any}", "Float64"], "first, others...", ""), ("Numbers", ["Vector{Any}", "Float64"], "first::Vector{Int}, others...", ""), ("Counts", ["Vector{Any}", "Float64"], "first, others::Int...", ""),
    ("Pairs", ["Vector{Any}", "Vector{Any}"], "values::T...", " where {T}"), ("Twice", ["Vector{Any}", "Float64"], "first::T, others::T...", " where {T}"), ("Behind", ["Vector{Any}", "Float64"], "first, others::T...", " where {T}"),
    ("Reals", ["Float64", "Float64"], "values::Real...", ""), ("Whole", ["Float64", "Float64"], "first::Int, others...", ""), ("Equal", ["Vector{Any}", "Vector{Any}"], "first::T, second::T", " where {T}"),
    ("Each", ["Vector{Any}", "Int"], "first, second", ""), ("Second", ["Vector{Any}", "Int"], "first, second::Int", "")]

"The text of a struct with its own method, which gives a symbol."
function make_rival(name, types, arguments, limits)
    fields = join(["value$index::$type\n" for (index, type) in enumerate(types)])
    return "struct $name\n$(fields)end\nfunction $(first(split(name, "{")))($arguments)$limits\nreturn :own\nend\n"
end

const RIVAL_PROGRAM = """
    struct Move
        size::Int
    end
    function hide(value)::Any
        return value
    end
    function find_kind(value)::String
        if value isa Symbol
            return "own"
        end
        return string("default ", typeof(hide(getfield(value, 1))))
    end
    """ * join([make_rival(rival...) for rival in CONSTRUCTOR_RIVALS])

const RIVAL_VALUES = ["Move[Move(1)]", "Any[]", "Move(1)", "[1]", "[1.5]", "1", "1.5"]

@testset "the second default constructor and an own method take the values that they take in stock Julia" begin
    lists = [(first(split(name, "{")), values) for (name, types, _, _) in CONSTRUCTOR_RIVALS for values in (length(types) == 1 ? [[value] for value in RIVAL_VALUES] : [[value, other] for value in RIVAL_VALUES for other in RIVAL_VALUES])]
    calls = ["find_kind($name($(join(values, ", "))))" for (name, values) in lists]
    hidden = ["find_kind($name($(join(["hide($value)" for value in values], ", "))))" for (name, values) in lists]
    others = ["Rest()", "Rest(1, 2)", "After(1)", "Given(1, 2)", "Named(Move[Move(1)]; size = 2)", "Rest(Any[1, 2]...)", "Rest(Any[Move[]]...)", "Rest(hide([[1]])...)", "Box{Any}([1])", "Box{Any}(hide([1]))"]
    program = define_in_julia(RIVAL_PROGRAM)
    has_method = map(calls) do call
        try
            Base.invokelatest(() -> Core.eval(program, Meta.parse(call)))
            return true
        catch exception
            # A method of the library takes each array and changes its elements, so only the run throws.
            return !(exception isa MethodError) || call == "find_kind(Exact(Move[Move(1)]))"
        end
    end
    @test find_call_differences(RIVAL_PROGRAM, [calls[has_method]; ["find_kind($call)" for call in others]]; library = CONVERT_LIBRARY) == []
    @test find_call_differences(RIVAL_PROGRAM, hidden; library = CONVERT_LIBRARY) == []
    # The compiler refuses each call for which stock Julia throws a `MethodError`, also when a method such as `Rest(items...)` takes the values.
    refused = calls[.!has_method]
    @test "find_kind(Rest(Move(1)))" in refused
    errors = find_errors(ask_about(CONVERT_LIBRARY * RIVAL_PROGRAM * join(["function run_$index()\nreturn $call\nend\n" for (index, call) in enumerate(refused)])))
    slots = Set(string(slot) for (slot, _, _) in errors)
    @test [call for (index, call) in enumerate(refused) if "run_$index()" ∉ slots] == []
    @test ("run_$(findfirst(==("find_kind(Rest(Move(1)))"), refused))()", 2, "field value1 needs Vector{Any}, Move gives Move") in errors
end
