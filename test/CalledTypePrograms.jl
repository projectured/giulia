# The types and the functions of the tests that call a type as a value, and the comparison of these calls with stock Julia.

load_helpers("CallComparison", "LibraryCalls")

"The calls whose text is not the one of stock Julia. An open result makes each value one that only the run knows."
compare_type_calls(definitions, calls; library = "") = find_call_differences(definitions, ["repr(open_value($call))" for call in calls]; library)

"The same calls as bodies that give the text of the exception too, also in a program that is compiled as an executable does."
compare_type_bodies(definitions, calls) = compare_bodies(CALL_LIBRARY, definitions, ["return repr(open_value($call))" for call in calls])

const TYPE_CALLERS = """
    function open_value(value)::Any
        return value
    end
    function make(type)
        return type()
    end
    function make(type, first)
        return type(first)
    end
    function make(type, first, second)
        return type(first, second)
    end
    """

const PLAIN_STRUCTS = TYPE_CALLERS * """
    abstract type Item end
    struct Label <: Item
        text::String
    end
    struct Size <: Item
        count::Int
    end
    struct Title <: Item
        text::String
        level::Int
        function Title(text)
            return new(text, 1)
        end
        function Title(text, level)
            return new(text, level)
        end
    end
    struct Entry <: Item
        name::String
        size::Int
    end
    function Entry(name::String)
        return Entry(name, 0)
    end
    struct Loose <: Item
        text::String
    end
    function Loose(value::Int)
        return string("no Loose: ", value)
    end
    struct Empty <: Item
    end
    mutable struct Counted
        count::Int
    end
    abstract type Shape end
    function Shape(count::Int)
        return count + 1
    end
    struct Keyed
        text::String
        size::Int
    end
    function Keyed(; text, size = 1)
        return Keyed(text, size)
    end
    function Keyed(text::Symbol; size)
        return Keyed(string(text), size)
    end
    struct Refused
        size::Int
        function Refused()
            error("no Refused")
        end
    end
    function make_keyed(type, values...; options...)
        return type(values...; options...)
    end
    function make_item(type::Type{<:Item}, value)::Item
        return type(value)
    end
    function make_same(value, other)
        return typeof(value)(other)
    end
    function make_all(types, value)
        texts = ""
        for type in types
            texts = string(texts, repr(type(value)), " ")
        end
        return texts
    end
    """
