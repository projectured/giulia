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
