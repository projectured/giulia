# The own methods of the operators on functions and with one value: `==(x)` gives a test, and `!test` gives the opposite one, as text of a program. Each run
# is compared with stock Julia, which has these methods in `Base`.

load_helpers("LanguageRun", "LanguageText")

"The six comparisons, as in Julia: a method with one argument for each of them."
const WAITING_TEXT = """
    struct Waiting <: Function
        compare::Function
        x::Any
    end
    function (waiting::Waiting)(value)
        return waiting.compare(value, waiting.x)
    end
    """ * join("function Base.:($sign)(value)\n    return Waiting($sign, value)\nend\n" for sign in ("==", "!=", "<", "<=", ">", ">="))

const OPPOSITE_TEXT = """
    struct Composed <: Function
        outer::Function
        inner::Function
    end
    function (composed::Composed)(value)
        return composed.outer(composed.inner(value))
    end
    function Base.:!(test::Function)
        if test isa Composed && test.outer === !
            return test.inner
        end
        return Composed(!, test)
    end
    """

"A text of all values of an array, with the value of each number and each `Bool`."
const SHOW_TEXT = """
    function show_all(values::Vector{Any})
        line = ""
        for value in values
            if value isa Bool
                line = string(line, value, " ")
            elseif value isa Int
                line = string(line, value, " ")
            else
                line = string(line, "another value ")
            end
        end
        return line
    end
    """

const SHORT_FORM_TEXT = WAITING_TEXT * OPPOSITE_TEXT * SHOW_TEXT * """
    struct Color
        red::Int
    end
    function Base.:(==)(first::Color, second::Color)
        return rem(first.red, 10) == rem(second.red, 10)
    end
    function Base.isless(first::Color, second::Color)
        return first.red < second.red
    end
    function is_short(text::String)
        return ncodeunits(text) < 2
    end
    function find_first(test::Function, items::Vector{Any})
        for index in 1:length(items)
            if test(items[index])::Bool
                return index
            end
        end
        return 0
    end
    function call_with(f, value)
        return f(value)
    end
    function make_items(text::String)
        items = Any[1, 2.5, text, "b", Color(12), nothing, :a]
        push!(items, items)
        return items
    end
    function find_all(text::String)
        items = make_items(text)
        return show_all(Any[find_first(==(text), items), find_first(==("b"), items), find_first(==(2), items), find_first(==(Color(2)), items), find_first(==(:a), items),
                      find_first(!=(1), items), find_first(==(nothing), items), find_first(==(items[2]), items), find_first(!(==(1)), items)])
    end
    function compare_known(text::String)
        count = ncodeunits(text)
        return show_all(Any[==(2)(count), !=(2)(count), <(2)(count), <=(2)(count), >(2)(count), >=(2)(count), (==(count).compare) === ==, ==(text).x === text])
    end
    function compare_colors(text::String)
        color = Color(ncodeunits(text))
        return show_all(Any[<(Color(1))(color), <=(Color(1))(color), >(Color(1))(color), >=(Color(1))(color), ==(Color(11))(color), !=(Color(11))(color)])
    end
    function call_open(text::String)
        items = make_items(text)
        texts = String[]
        for compare in [==, !=, <, >=]
            test = call_with(compare, items[1])
            push!(texts, show_all(Any[call_with(test, 1), call_with(test, 2.5)]))
            opposite = call_with(!, test)
            push!(texts, show_all(Any[call_with(opposite, 1), call_with(!, call_with(opposite, 2.5))]))
        end
        return string(texts[1], texts[2], texts[3], texts[4], texts[5], texts[6], texts[7], texts[8])
    end
    function oppose(text::String)
        test = !is_short
        items = Any[is_short, true, test]
        same = (!test) === is_short && (!(!test)) == test
        return show_all(Any[test(text), (!(!test))(text), same, (!items[1])(text)::Bool, !items[2], (!items[3])(text)::Bool])
    end
    function oppose_struct(text::String)
        test = !(<(2))
        opposite = !(<(2)).compare
        return show_all(Any[test(ncodeunits(text)), (!test)(ncodeunits(text)), opposite(false)])
    end
    function compare_wrong(text::String)
        return show_all(Any[<(2)(text)])
    end
    function compare_nothing(text::String)
        items = make_items(text)
        return show_all(Any[call_with(<(items[6]), 1)::Bool])
    end
    function oppose_wrong(text::String)
        items = make_items(text)
        return show_all(Any[(!ncodeunits)(text), items[1]])
    end
    function oppose_number(text::String)
        items = make_items(text)
        return show_all(Any[!items[1]])
    end
    function call_empty(text::String)
        test = call_with(==, 1)
        return show_all(Any[test()])
    end
    """
const SHORT_FORM_CALLS = [name => text for name in ("find_all", "compare_known", "compare_colors", "call_open", "oppose", "oppose_struct", "compare_wrong", "compare_nothing",
                                                    "oppose_wrong", "oppose_number") for text in ("", "a", "bc")]

"Own methods of operations with an argument that is a function. `Base` has no method for these values, but the fallback of `==`."
const FUNCTION_OPERATION_TEXT = SHOW_TEXT * """
    struct Chain <: Function
        steps::Vector{Function}
    end
    struct Holder
        action::Function
        maybe::Union{Nothing,Function}
        value::Any
    end
    function (chain::Chain)(value)
        for step in chain.steps
            value = step(value)
        end
        return value
    end
    function Base.:(+)(first::Function, second::Function)
        return Chain(Function[first, second])
    end
    function Base.:(*)(count::Int, step::Function)
        steps = Function[]
        for index in 1:count
            push!(steps, step)
        end
        return Chain(steps)
    end
    function Base.length(step::Function)
        return 1
    end
    function Base.length(chain::Chain)
        return length(chain.steps)
    end
    function Base.getindex(chain::Chain, index::Int)
        return chain.steps[index]
    end
    function Base.:(==)(first::Chain, second::Function)
        return length(first) == 1 && first[1] === second
    end
    function Base.push!(items::Vector{Int}, make::Function)
        push!(items, make(length(items))::Int)
        return items
    end
    function add_one(value)
        return value + 1
    end
    function double(value::Int)
        return value * 2
    end
    function add_names(text::String)
        count = ncodeunits(text)
        chain = add_one + double
        return show_all(Any[chain(count), (double + add_one)(count), length(chain), length(double), chain[2](count)])
    end
    function add_closures(text::String)
        count = ncodeunits(text)
        chain = (x -> x * count) + (3 * add_one)
        return show_all(Any[chain(5), length(chain), length(chain[2]), length(x -> x), length(0 * double)])
    end
    function add_fields(text::String)
        holder = Holder(double, add_one, 2 * double)
        maybe = holder.maybe
        found = 0
        if maybe !== nothing
            found = length(maybe) + (holder.action + maybe)(ncodeunits(text))
        end
        chain = holder.action + holder.action
        return show_all(Any[found, chain(ncodeunits(text)), length(holder.action), length(holder.value)])
    end
    function add_open(text::String)
        items = Any[double, 1 * double, 4, ncodeunits(text)]
        chain = items[1] + items[2]
        return show_all(Any[chain(items[4]), (items[3] * items[1])(items[4]), items[3] + items[4], length(items[2]), length(items)])
    end
    function compare_functions(text::String)
        items = Any[double, 1 * double, 1 * add_one]
        found = 0
        for first in items
            for second in items
                found = found * 2
                if first == second
                    found = found + 1
                end
                if first != second
                    found = found + 1000000
                end
            end
        end
        return show_all(Any[found, double == double, double == add_one, 1 * double == double, double == 1 * double, double != 1 * double])
    end
    function compare_lists(text::String)
        chain = 1 * double
        items = Any[chain, ncodeunits(text)]
        return show_all(Any[[chain] == [double], [double] == [chain], Function[chain] == Function[double], items == Any[double, 1], items != Any[chain, 1], (chain, 1) == (double, ncodeunits(text))])
    end
    function push_values(text::String)
        items = [ncodeunits(text)]
        push!(items, 7)
        push!(items, add_one)
        push!(items, x -> x * 10)
        return show_all(Any[items[1], items[2], items[3], items[4], length(items)])
    end
    function add_wrong(text::String)
        items = Any[double, text]
        return show_all(Any[length(items[1] + items[2])])
    end
    function add_maybe(text::String)
        holder = Holder(double, nothing, 1)
        maybe = holder.maybe
        return show_all(Any[length(double + maybe)])
    end
    """
const FUNCTION_OPERATION_CALLS = [name => text for name in ("add_names", "add_closures", "add_fields", "add_open", "compare_functions", "compare_lists", "push_values", "add_wrong", "add_maybe") for text in ("", "a", "bc")]

"Do something with programs that write methods of `Base` for all values, and then give `Base` its own methods again."
function with_own_methods(action)
    try
        return action()
    finally
        for sign in (:(==), :!=, :<, :<=, :>, :>=)
            Core.eval(Base, :($sign(x) = Fix2($sign, x)))
        end
        Core.eval(Base, :(!(f::Function) = (!) ∘ f))
        Core.eval(Base, :(!(f::ComposedFunction{typeof(!)}) = f.inner))
    end
end

@testset "a comparison with one value and the opposite of a function are calls of methods" begin
    with_own_methods() do
        for is_direct in (false, true)
            @test find_differences(SHORT_FORM_TEXT, SHORT_FORM_CALLS; is_direct) == []
        end
    end
end

@testset "an own method of an operation takes a function" begin
    for is_direct in (false, true)
        @test find_differences(FUNCTION_OPERATION_TEXT, FUNCTION_OPERATION_CALLS; is_direct) == []
    end
end
