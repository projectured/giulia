# The functions that make closures from the same places of a text, and the part of the library that the comparisons of these closures need.

load_helpers("LanguageText")

const CLOSURE_PLACE_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

const CLOSURE_PLACE_PROGRAM = """
    struct Held{F}
        action::F
    end
    struct HeldTwo{F, G}
        action::F
        other::G
    end
    struct HeldAny
        action
    end
    struct Sized
        size::Int
    end
    function Base.getproperty(sized::Sized, name::Symbol)
        return item -> item + getfield(sized, :size)
    end
    function hide(value)::Any
        return value
    end
    function make_plain(value::T) where {T}
        return other -> other + 1
    end
    function through_plain(value)
        return make_plain(value)
    end
    function make_sized(size::Int, value::T) where {T}
        return item -> item + size
    end
    function make_value(value::T) where {T}
        return () -> value
    end
    function through_value(value)
        return make_value(value)
    end
    function make_typed(value::T) where {T}
        return () -> T[]
    end
    function make_both(value::T) where {T}
        return () -> (T[], value)
    end
    function make_second(first::A, second::B) where {A, B}
        return () -> B[]
    end
    function make_two(value::T) where {T}
        return ((() -> value), (() -> value))
    end
    function make_count(value::T) where {T}
        count = 0
        return () -> begin
            count = count + 1
            return value
        end
    end
    function make_nested(value::T) where {T}
        inner = () -> value
        return () -> inner
    end
    function make_held(value::T) where {T}
        return Held(() -> value)
    end
    function make_held_plain(value::T) where {T}
        return Held(other -> other + 1)
    end
    function make_held_any(value::T) where {T}
        return HeldAny(() -> value)
    end
    function make_held_two(value::T) where {T}
        return HeldTwo(() -> value, other -> other + 1)
    end
    function make_argument(value::T) where {T}
        return (other::T) -> 1
    end
    function make_result(value::T) where {T}
        function give(other)::T
            return other
        end
        return give
    end
    function make_default(value::T) where {T}
        return (other = T) -> 1
    end
    function make_inner(value::T) where {T}
        return () -> (() -> T[])
    end
    function make_tuple(value::T) where {T}
        return (() -> value, 1)
    end
    function make_named(value::T) where {T}
        return (action = () -> value, size = 1)
    end
    function tell_pair(first, second)::String
        text = string(first === second, " ", first !== second, " ", first == second, " ", isequal(first, second), " ", objectid(first) == objectid(second), " ", hash(first) == hash(second))
        names = Dict{Any, Int}()
        names[first] = 1
        names[second] = 2
        text = string(text, " ", length(names), " ", names[first], " ", haskey(names, second))
        items = Set{Any}()
        push!(items, first)
        text = string(text, " ", second in items)
        push!(items, second)
        text = string(text, " ", length(items), " ", (first, 1) === (second, 1), " ", (a = first,) === (a = second,), " ", Any[first] == Any[second], " ", HeldAny(first) === HeldAny(second))
        return string(text, " ", objectid((first, 1)) == objectid((second, 1)), " ", objectid(HeldAny(first)) == objectid(HeldAny(second)))
    end
    """
