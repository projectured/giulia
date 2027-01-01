# The call of a value with a list of more than 12 values, such as `type(values...)` with a struct of 14 fields: it has the results and the exceptions of stock Julia, as a shorter list has. Up to 12
# values, the code has a branch for each count, and a longer list goes to the entry of the value for each count.

load_helpers("CallComparison", "LibraryCalls")

const LONG_LIST_CALLERS = """
    function open_value(value)::Any
        return value
    end
    function make_items(count::Int)
        return Any[index for index in 1:count]
    end
    function make_wide_items(last)
        return Any[make_items(13)..., last]
    end
    function call_list(call, items)
        return call(items...)
    end
    function call_first(call, first, items)
        return call(first, items...)
    end
    function call_marked(call, items)
        return call(items...; mark = "+")
    end
    """

const WIDE_DEFINITIONS = LONG_LIST_CALLERS * """
    struct Plain
        a::Int
        b::Int
        c::Int
        d::Int
        e::Int
        f::Int
        g::Int
        h::Int
        i::Int
        j::Int
        k::Int
        l::Int
        m::Int
        n::Float64
    end
    mutable struct Changed
        a::Int
        b::Int
        c::Int
        d::Int
        e::Int
        f::Int
        g::Int
        h::Int
        i::Int
        j::Int
        k::Int
        l::Int
        m::Int
        n::Float64
    end
    struct Listed{T,S}
        first::T
        a::Int
        b::Int
        c::Int
        d::Int
        e::Int
        f::Int
        g::Int
        h::Int
        i::Int
        j::Int
        k::Int
        l::Int
        m::Int
        n::Float64
        last::S
    end
    struct Own
        size::Int
        text::String
        function Own(a, b, c, d, e, f, g, h, i, j, k, l, m, n, o)
            return new(a + n + o, "fifteen")
        end
        function Own(a, b)
            return new(a - b, "two")
        end
    end
    function add_known(a::Int, b::Int, c::Int, d::Int, e::Int, f::Int, g::Int, h::Int, i::Int, j::Int, k::Int, l::Int, m::Int, n::Int)
        return a + n
    end
    function add_default(a, b, c, d, e, f, g, h, i, j, k, l, m = 1000, n = 2000)
        return string(a, " ", m, " ", n)
    end
    function add_named(a, b, c, d, e, f, g, h, i, j, k, l, m, n; mark = "-")
        return string(a, mark, n)
    end
    struct Adder
        size::Int
    end
    function (adder::Adder)(a, b, c, d, e, f, g, h, i, j, k, l, m, n)
        return adder.size + n
    end
    function make_closure(size)
        return (a, b, c, d, e, f, g, h, i, j, k, l, m, n) -> size + n
    end
    function make_marked_closure(size)
        return (a, b, c, d, e, f, g, h, i, j, k, l, m, n; mark = "-") -> string(size, mark, n)
    end
    function make_default_closure(size)
        return (a, b, c, d, e, f, g, h, i, j, k, l, m, n = 50, rest...) -> size + n + length(rest)
    end
    function count_all(items...)
        return length(items)
    end
    function name_all(first, items...; mark = "-")
        return string(first, mark, length(items), mark, items[end])
    end
    function with_last(object, value)
        T = typeof(object)
        values = Any[]
        for name in fieldnames(T)
            push!(values, name == :n ? value : getfield(object, name))
        end
        return T(values...)
    end
    """

const WIDE_FUNCTIONS = ["Plain", "Changed", "Own", "add_known", "add_default", "add_named", "Adder(5)", "open_value(Plain)", "open_value(Own)"]

const WIDE_CALLS = [
    ["call_list($call, make_items($count))" for call in WIDE_FUNCTIONS for count in (2, 12, 13, 14, 15, 40)];
    ["call_first($call, 1, make_items($count))" for call in ("Plain", "Own", "add_default", "Adder(5)", "count_all", "name_all") for count in (11, 12, 13, 14)];
    ["call_marked($call, make_items($count))" for call in ("Plain", "add_known", "add_named", "name_all") for count in (13, 14)];
    ["call_list($call, make_items($count))" for call in ("count_all", "name_all") for count in (13, 300)];
    ["call_list(make_closure(7), make_items(14))", "call_list(make_marked_closure(7), make_items(14))", "call_marked(make_marked_closure(7), make_items(14))"];
    ["call_list(make_default_closure(7), make_items($count))" for count in (13, 14, 17)];
    ["call_list(Plain, make_wide_items($value))" for value in ("2.5", "\"a\"", "nothing")];
    ["call_list(add_known, make_wide_items($value))" for value in ("2.5", "\"a\"", "nothing")];
    ["call_list(Plain, Any[1.5, make_items(13)...])", "call_list(add_known, (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14))", "call_list(Listed{Int,String}, Any[0, make_items(14)..., \"z\"])",
     "call_list(Listed, Any[0, make_wide_items(1.5)..., \"z\"])", "call_list(Listed, Any[0, make_items(14)..., \"z\"])",
     "call_list(typeof(Listed(\"a\", 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14.0, 'c')), Any[\"b\", make_wide_items(1.5)..., 'd'])",
     "with_last(Plain(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14), 5)", "with_last(open_value(Listed(\"a\", 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14.0, 'c')), 5)", "call_list(length, make_items(13))"]]

@testset "a call with a list of more than 12 values" begin
    # Julia writes the closest methods behind the first line of a `MethodError`.
    differences = compare_bodies(CALL_LIBRARY, WIDE_DEFINITIONS, ["return repr(open_value($call))" for call in WIDE_CALLS]; forget = text -> replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1"))
    @test differences == []
end

# The name of a closure in the text of Julia is another one, so this compares only the values.
@testset "the exception of a call with a longer list has all its values" begin
    get_values = "(exception isa MethodError) ? string(length(exception.args), exception.args[end]) : \"another\""
    calls = ["call_list($call, make_items($count))" for call in ("make_closure(7)", "Plain", "5") for count in (12, 13, 15, 40) if call != "5" || count != 15]
    @test compare_bodies(CALL_LIBRARY, WIDE_DEFINITIONS, ["try\n $call\n catch exception\n return $get_values\n end\n return \"no exception\"" for call in calls]) == []
end
