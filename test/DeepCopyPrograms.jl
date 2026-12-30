# The library groups and the types of the programs that copy values with `deepcopy`, for `DeepCopyTest.jl` and `DeepCopyStructTest.jl`.

load_helpers("LibraryCalls")

const COPY_LIBRARY = CALL_LIBRARY * read_groups("eachsplit.gl", "deepcopy.gl", "task.gl", "pattern.gl", "match.gl")

const COPY_TYPES = """
    mutable struct Thing
        items::Vector{Int}
        size::Int
    end
    function deepcopy_internal(value::Thing, copies::IdDict)
        if haskey(copies, value)
            return copies[value]::Thing
        end
        result = Thing(deepcopy_internal(value.items, copies), value.size)
        copies[value] = result
        return result
    end
    function open_value(value)::Any
        return value
    end
    """

# These structs have no method, so the copy takes the type and the fields of the value.
const FIELD_TYPES = COPY_TYPES * """
    mutable struct Ring
        name::String
        next::Union{Nothing,Ring}
    end
    mutable struct Owner
        first::Any
        second::Any
        number::Int
        small::UInt8
        ratio::Float64
        maybe::Union{Nothing,Int}
    end
    mutable struct Late
        size::Int
        items::Vector{Int}
        others::Vector{Int}
        maybe::Union{Nothing,Int}
        function Late(size::Int)
            return new(size)
        end
    end
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    struct Filled
        items::Vector{Int}
        function Filled(items::Vector{Int})
            if length(items) == 0
                error("no items")
            end
            return new(items)
        end
    end
    struct Label
        name::String
        size::Int
    end
    struct Outer
        inner::Filled
        label::Label
        size::Int
    end
    struct Empty
    end
    mutable struct Changing
        value::Int
    end
    function deepcopy_internal(value::Changing, copies::IdDict)
        return value.value
    end
    """
