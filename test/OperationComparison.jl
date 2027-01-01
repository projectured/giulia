# The operations on values whose types only the run knows. Each operation gets each pair of values, one for each kind of type, and the result or the exception
# is that of stock Julia. For some pairs, Julia has a method and the language has none: the run then ends with a reason that no `catch` takes. The comparison
# checks that this end comes only where Julia has a method, so it never hides a `MethodError`.

load_helpers("LanguageRun")

"The values, as the text of the language that makes each one. No two of them have the same kind of type."
const OPEN_VALUES = ["7", "-3", "true", "UInt8(200)", "Int32(5)", "UInt32(9)", "reinterpret(UInt64, -2)", "Int8(-7)", "Int16(4)", "UInt16(6)", "2.5", "-0.0", "1.5f0",
    "'b'", "\"ab\"", ":ab", "nothing", "Int", "C_NULL", "[1, 2]", "make_items()", "make_colors()", "[1.0, 2.0]", "[\"a\", \"b\"]", "(1, 2)", "(1.0, 2)", "(size = 1, name = \"a\")",
    "make_color(1)", "make_color(2)", "Money(3)", "Coin(3)", "Tag(3)", "Letter(3)", "Word(3)", "Pen(3)", "add_one", "make_adder(3)", "DivideError()", "WeakRef(nothing)",
    "make_pairs()", "make_pairs()[2]", "current_task()", "Base.Condition()", "String[]", "Whole(3)", "Missing()", "Union{}[]"]

"The conditions, the places with a type, the constructors, and the calls of a function of the language as a value."
const PLACE_ACTIONS = ["choose(a)", "count_while(a)", "take_and(a, a)", "take_and(true, a)", "take_or(a, a)", "take_or(false, a)",
    ("give_$name(a)" for name in ("int", "float", "byte", "char", "bool", "text", "symbol", "item", "numbers", "color", "pair", "open_pair"))...,
    "set_width(a)", "set_item(a)", "set_open_width(a)", "set_open_item(a)", "set_element(a)", "add_element(a)", "make_floats(a)", "make_choices(a)", "give_scale(a)",
    "make_row(a)", "make_own_row(a)", "make_own_row(a, 1)", "make_own_row(1, a)", "compare_local(a)",
    ("call_one($name, a)" for name in ("length", "copy", "sqrt", "round", "ncodeunits", "pop!", "-", "!", "+", "*", "xor", "==", "codeunit", "isless", "isequal"))...,
    ("call_two($name, a, b)" for name in ("+", "==", "<", "isless", "isequal", "length"))..., "call_two_only(push!, a, b)", "call_three(+, a, a, a)", "call_three(-, a, a, a)"]

"The operations with one value whose type the compiler knows."
const KNOWN_ACTIONS = ["a < Color(2)", "Color(2) >= a", "a <= Color(2)", "Color(2) > a", "a == Color(2)", "Color(2) != a", "isless(Color(2), a)", "isequal(a, Color(2))", "isequal(2, a)", "a + Color(2)", "Color(2) + a",
    "a + 1", "1.5 * a", "2 < a", "a >= 1.5", "a == [1, 2]", "a == Union{}[]", "isequal(Union{}[], a)", "a[1]", "[1, 2][a]"]

"The operations on `a`, `b` and `c`. After one that changes `a`, the result is `a`."
const OPEN_ACTIONS = ["a + b", "a - b", "a * b", "a / b", "a ^ b", "a & b", "a | b", "xor(a, b)", "a << b", "a >> b", "a >>> b", "a ÷ b", "a % b", "a ∘ b", "a |> b", "a in b", "a == b", "a != b", "a < b",
    "a <= b", "a > b", "a >= b", "isless(a, b)", "isequal(a, b)", "describe_keys(a, b)", "a[b]", "codeunit(a, b)", "round(a, b)", "push!(a, b)",
    "-a", "!a", "a ^ 2", "a ^ 3", "sqrt(a)", "round(a)", "length(a)", "copy(a)", "ncodeunits(a)", "pop!(a)", "popfirst!(a)", "Int(a)", "UInt8(a)", "Int32(a)", "UInt32(a)", "UInt64(a)", "Int8(a)",
    "Int16(a)", "UInt16(a)", "Float64(a)", "Float32(a)", "Char(a)", "Symbol(a)", "ismutable(a)", "isbits(a)", "a[c] = b", "==(a)", "!=(a)", "<(a)", ">=(a)", KNOWN_ACTIONS..., PLACE_ACTIONS...]
count_action_values(action) = occursin("c]", action) ? 3 : occursin(r"\bb\b", action) ? 2 : 1
changes_value(action) = occursin(r"push!|c\]", action)

const OPEN_PROGRAM = """
    # A struct with a method of its own for some operations.
    struct Color
        red::Int
    end
    function Base.:+(a::Color, b::Color)
        return Color(a.red + b.red)
    end
    function Base.:+(a::Color, b::Int)
        return Color(a.red + b)
    end
    function Base.:*(a::Int, b::Color)
        return Color(a * b.red)
    end
    function Base.:-(a::Color)::Color
        return Color(-a.red)
    end
    function Base.:(==)(a::Color, b::Color)::Bool
        return a.red == b.red
    end
    function Base.isless(a::Color, b::Color)::Bool
        return a.red < b.red
    end
    function Base.hash(a::Color, seed::UInt64)
        return hash(a.red, seed)
    end
    function Base.length(a::Color)::Int
        return a.red
    end
    function Base.getindex(a::Color, index::Int)
        return a.red + index
    end
    function Base.copy(a::Color)
        return Color(a.red)
    end
    function Base.Int(a::Color)
        return a.red
    end
    function Base.sqrt(a::Color)
        return 0.5
    end
    # A struct below each abstract type of Julia for which Julia has methods of its own, and one below `Any`.
    struct Money <: Real
        cents::Int
    end
    struct Whole <: Signed
        count::Int
    end
    struct Coin <: Number
        cents::Int
    end
    struct Tag
        number::Int
    end
    struct Letter <: AbstractChar
        number::Int
    end
    struct Word <: AbstractString
        number::Int
    end
    # A struct whose methods take each value at the other place.
    mutable struct Pen
        width::Int
    end
    function Base.:+(a::Pen, b)::Int
        return a.width
    end
    function Base.:-(a, b::Pen)::Int
        return b.width
    end
    function Base.:<(a::Pen, b::Pen)::Bool
        return a.width < b.width
    end
    function Base.:(==)(a::Pen, b::Int)::Bool
        return a.width == b
    end
    # Its method takes each value too, and it changes the pen.
    function Base.push!(a::Pen, b)
        a.width = a.width + 1
        return
    end
    function Base.setindex!(a::Pen, b, c)
        a.width = a.width + 10
        return
    end
    function Base.pop!(a::Pen)::Pen
        a.width = a.width - 1
        return a
    end
    # The comparisons with one value have no meaning in the language, so a method can take each type. These take a part of the types.
    function Base.:(==)(a::Color)
        return a.red + 100
    end
    function Base.:<(a::Union{Pen,Color})::Int
        return 200
    end
    function Base.:(!=)(a::UInt16)::Int
        return a + 800
    end
    # `∘`, `|>` and `in` have no meaning in the language either.
    function Base.:∘(a::Color, b)::Int
        return a.red + 300
    end
    function Base.:∘(a::Int, b::Int)::Int
        return a - b
    end
    function Base.:|>(a, b::Union{Pen,Color})::Int
        return 400
    end
    function Base.:|>(a::Int, b::Int)::Int
        return b - a
    end
    function Base.in(a, b::Color)::Int
        return b.red + 500
    end
    function Base.in(a::Pen, b::Union{Int,String})::Int
        return b + 500
    end
    # The operations on functions. The language has none for them but `==`.
    function Base.:(>=)(a::Function)::Int
        return 300
    end
    function Base.:*(a::Function, b::Function)::Int
        return 400
    end
    function Base.:&(a::Function, b)::Int
        return 500
    end
    function Base.length(a::Function)::Int
        return 600
    end
    function Base.copy(a::Function)::Int
        return 700
    end
    function make_color(red::Int)
        return Color(red)
    end
    function add_one(x::Int)
        return x + 1
    end
    function make_adder(count::Int)
        return x -> x + count
    end
    function make_items()
        items = Any[]
        push!(items, 1)
        push!(items, 2.0)
        return items
    end
    function make_colors()
        items = Any[]
        push!(items, Color(1))
        push!(items, Color(2))
        return items
    end
    # The parts of such an element have another place than those of a `Tuple{Int,Int}`, whose type is below the type of the element.
    function make_pairs()
        pairs = Tuple{Any,Int}[]
        push!(pairs, (1, 2))
        push!(pairs, ("a", 3))
        return pairs
    end
    mutable struct Holder
        width::Float64
        item::Union{Nothing,Int}
    end
    struct Row
        width::Int
        size::Float64
    end
    struct OwnRow
        width::Int
        size::Float64
    end
    function OwnRow(width::Int)
        return OwnRow(width, 0.25)
    end
    const SCALE = ScopedValue(0.5)
    function choose(a)::Int
        if a
            return 1
        end
        return 2
    end
    function count_while(a)::Int
        count = 0
        while a
            count = count + 1
            if count == 3
                return count
            end
        end
        return count
    end
    function take_and(a, b)
        return a && b
    end
    function take_or(a, b)
        return a || b
    end
$(join("    function give_$name(a)::$type\n        return a\n    end\n" for (name, type) in ("int" => "Int", "float" => "Float64", "byte" => "UInt8", "char" => "Char",
        "bool" => "Bool", "text" => "String", "symbol" => "Symbol", "item" => "Union{Nothing,Int}", "numbers" => "Vector{Int}", "color" => "Color",
        "pair" => "Tuple{Int,Int}", "open_pair" => "Tuple{Any,Int}")))    function set_width(a)
        holder = Holder(0.5, 1)
        holder.width = a
        return holder.width
    end
    function set_item(a)
        holder = Holder(0.5, 1)
        holder.item = a
        return holder.item
    end
    function change_open!(holder, is_width::Bool, a)
        if is_width
            holder.width = a
        else
            holder.item = a
        end
    end
    function set_open_width(a)
        holder = Holder(0.5, 1)
        change_open!(holder, true, a)
        return holder.width
    end
    function set_open_item(a)
        holder = Holder(0.5, 1)
        change_open!(holder, false, a)
        return holder.item
    end
    function set_element(a)
        items = [0.5]
        items[1] = a
        return items
    end
    function add_element(a)
        items = [0.5]
        push!(items, a)
        return items
    end
    function make_floats(a)
        return Float64[a, 1]
    end
    function make_choices(a)
        return Union{Nothing,Int}[a][1]
    end
    function give_scale(a)
        return with(() -> SCALE[], SCALE => a)
    end
    function make_row(a)
        row = Row(a, a)
        return Float64[row.width, row.size]
    end
    function make_own_row(a)
        row = OwnRow(a)
        return Float64[row.width, row.size]
    end
    function make_own_row(a, b)
        row = OwnRow(a, b)
        return Float64[row.width, row.size]
    end
    # Whether two values are one key: 0 when they are not equal, 1 when their hashes are equal too, and 2 when they are not. A hash itself is another number than in Julia.
    function describe_keys(a, b)::Int
        if !isequal(a, b)
            return 0
        elseif hash(a) == hash(b) && hash(a, UInt64(3)) == call_two(hash, b, UInt64(3)) && call_one(hash, a) == hash(b)
            return 1
        end
        return 2
    end
    # How many of the values are a local function that uses `a`, or hold it.
    function compare_local(a)::Int
        take() = a
        count = 0
        for item in Any[take, a, (take, 1), nothing]
            if item === take || item === (take, 1)
                count = count + 1
            end
        end
        return count
    end
    function call_one(action, a)
        return action(a)
    end
    function call_two(action, a, b)
        return action(a, b)
    end
    function call_two_only(action, a, b)
        action(a, b)
    end
    function call_three(action, a, b, c)
        return action(a, b, c)
    end
    function make_value(index::Int)::Any
$(join("        if index == $index\n            return $value\n        end\n" for (index, value) in enumerate(OPEN_VALUES)))        return nothing
    end
    function compute(operation::Int, a, b, c)::Any
$(join("        if operation == $index\n            $(changes_value(action) ? "$action\n            return a" : "return $action")\n        end\n" for (index, action) in enumerate(OPEN_ACTIONS)))        return nothing
    end
    function describe(value)::String
        if value isa Int
            return "Int \$value"
        elseif value isa Bool
            return "Bool \$value"
        elseif value isa Float64
            return "Float64 \$value"
        elseif value isa Float32
            return "Float32 \$value"
        elseif value isa UInt8
            return "UInt8 \$value"
        elseif value isa Int32
            return "Int32 \$value"
        elseif value isa UInt32
            return "UInt32 \$value"
        elseif value isa UInt64
            return "UInt64 \$value"
        elseif value isa Int8
            return "Int8 \$value"
        elseif value isa Int16
            return "Int16 \$value"
        elseif value isa UInt16
            return "UInt16 \$value"
        elseif value isa Char
            return "Char \$value"
        elseif value isa Color
            return "Color \$(value.red)"
        elseif value isa Pen
            return "Pen \$(value.width)"
        elseif value isa String
            return "String \$value"
        elseif value isa Symbol
            return "Symbol \$value"
        elseif value isa Vector{Int}
            return describe_all("Vector{Int}", value)
        elseif value isa Vector{Float64}
            return describe_all("Vector{Float64}", value)
        elseif value isa Vector{String}
            return describe_all("Vector{String}", value)
        elseif value isa Vector{Any}
            return describe_all("Vector{Any}", value)
        elseif value isa Vector{Tuple{Any,Int}}
            return describe_all("Vector{Tuple{Any,Int}}", value)
        elseif value isa Tuple{Any,Any}
            return "(\$(describe(value[1])), \$(describe(value[2])))"
        elseif value isa Ptr{Nothing}
            return "Ptr \$(UInt64(value))"
        end
        return "another value"
    end
    function describe_all(start::String, items)::String
        text = start
        index = 1
        while index <= length(items)::Int
            text = "\$text \$(describe(items[index]))"
            index = index + 1
        end
        return text
    end
    function read_numbers(text::String)
        numbers = [0]
        for index in 1:ncodeunits(text)
            byte = Int(codeunit(text, index))
            if byte == 44
                push!(numbers, 0)
            else
                numbers[length(numbers)] = numbers[length(numbers)] * 10 + byte - 48
            end
        end
        return numbers
    end
    function run_action(text::String)
        numbers = read_numbers(text)
        return describe(compute(numbers[1], make_value(numbers[2]), make_value(numbers[3]), make_value(numbers[4])))
    end
    """

"Whether a run ended because the language does not have what Julia does. The limit of the exponent of a float has a kind of fault of its own."
is_limit(result::CallResult) = result.exception == "LimitError" || startswith(result.text, "the exponent ")

"The text of an exception with a task and a condition as Giulia prints them. The print of Julia has the address of a task."
hide_task_addresses(text) = replace(text, r"Task \(\w+, started\) @0x\w+" => "Task(:runnable)", "Condition() of type Condition" => "Base.Condition() of type Base.Condition")

"""
What stock Julia gives for an action, in the form of `run_in_julia`. The print of a `MethodError` is slow, because it searches for near methods, so this function
does not make its text.
"""
function run_action_in_julia(program_module, action, values)
    try
        return Giulia.passed, program_module.describe(program_module.compute(action, values...)), ""
    catch exception
        exception isa MethodError || return Giulia.stopped, hide_task_addresses(describe_in_julia(exception, program_module)), string(nameof(typeof(exception)))
        return Giulia.stopped, "", "MethodError"
    end
end

const ACTION_FUNCTIONS = Dict("describe_keys" => isequal, "==" => ==, "!=" => ==, "<" => isless, "<=" => isless, ">" => isless, ">=" => isless, "a[b]" => getindex, "a[c] = b" => setindex!)

# The types of the places that change an array, a tuple or an address in Julia, and then find no method for an element, for a part or for the next place.
const CHANGED_PLACES = Dict("give_numbers(a)" => Vector{Int}, "give_pair(a)" => Tuple{Int,Int}, "give_open_pair(a)" => Tuple{Any,Int}, "make_row(a)" => Int)

"Whether Julia has a method for the values of an action. The comparisons have a method for each two values that calls `isless`, which has none."
function has_julia_method(action, values)
    called = match(r"^call_\w+\((\S+), ", action)
    called === nothing || return hasmethod(getglobal(Base, Symbol(called[1])), typeof(startswith(action, "call_three") ? ntuple(_ -> values[1], 3) : values[1:count_action_values(action)]))
    haskey(CHANGED_PLACES, action) && return hasmethod(convert, Tuple{Type{CHANGED_PLACES[action]},typeof(values[1])})
    (action in PLACE_ACTIONS || contains(action, "Color(2)")) && return false
    if action in KNOWN_ACTIONS
        expression = Meta.parse(action)
        called, arguments = expression.head == :ref ? (:getindex, expression.args) : (expression.args[1], expression.args[2:end])
        return hasmethod(getglobal(Base, called), Tuple{(argument === :a ? typeof(values[1]) : typeof(eval(argument)) for argument in arguments)...})
    end
    compared = match(r"^([<>=!]+)\(a\)$", action)
    compared === nothing || return hasmethod(getglobal(Base, Symbol(compared[1])), typeof(values[1:1]))
    name = something(match(r"^a (\S+) b$", action), match(r"^([\w!]+)\(", action), match(r"^(-|!|a \^)", action), [action])[1]
    called = get(() -> getglobal(Base, Symbol(name == "a ^" ? "^" : name)), ACTION_FUNCTIONS, name)
    arguments = name == "a ^" ? (values[1], 2) : values[1:count_action_values(action)]
    return hasmethod(called, typeof(arguments))
end

"Whether Julia throws a `MethodError` in place of another exception, because it can not print a struct below `AbstractChar` or `AbstractString` for the message."
is_print_fault(action, values, result) = action in ("a[b]", "[1, 2][a]") && result.exception == "ArgumentError" && values[action == "a[b]" ? 2 : 1] isa Union{AbstractChar,AbstractString}

"""
The actions that differ from stock Julia, as texts, and the number of the limits. A limit is right where Julia goes on, where another exception stops it, or where
it has a method that calls another one which it does not have.
"""
function find_wrong_actions(julia, calls, results)
    wrong, limits = String[], Dict{String,Int}()
    for ((action, places...), result) in zip(calls, results)
        text = OPEN_ACTIONS[action]
        values = map(julia.make_value, Tuple(places))
        expected = run_action_in_julia(julia, action, values)
        if is_limit(result)
            limits[text] = get(limits, text, 0) + 1
            last(expected) == "MethodError" && !has_julia_method(text, map(julia.make_value, Tuple(places))) || continue
        elseif last(expected) == "MethodError" ? result.exception == "MethodError" || is_print_fault(text, values, result) : is_same(expected, result)
            continue
        end
        push!(wrong, "$text for $(join((OPEN_VALUES[place] for place in places[1:count_action_values(text)]), ", ")): $(result.outcome) $(result.text) $(result.exception), and Julia $expected")
    end
    return wrong, limits
end

"Each action with each value at each place. For three values, the first one is mostly an array. The calls of a value have a few second values."
function list_actions()
    calls = NTuple{4,Int}[]
    indexes = [1, 3, 4, 7, 11, 14, 18, 20, 25, 35]
    for (action, text) in enumerate(OPEN_ACTIONS), a in eachindex(OPEN_VALUES)
        count = count_action_values(text)
        count == 3 && !occursin(r"\[|make_[ip]|Pen|7|\(1", OPEN_VALUES[a]) && continue
        others = startswith(text, "call_") ? indexes : eachindex(OPEN_VALUES)
        for b in (count > 1 ? others : 1:1), c in (count > 2 ? indexes : (1:1))
            push!(calls, (action, a, b, c))
        end
    end
    return calls
end

"""
Compare some actions with stock Julia. Return how many there are, how many stopped because the language does not have what Julia has, and how many differ. The direct
code of an executable, which calls the methods of the program itself, must give the same results.
"""
function compare_actions(calls)
    julia = define_in_julia(OPEN_PROGRAM; is_interpreted = true)
    runs = [("run_action", join(call, ",")) for call in calls]
    results, direct_results = (run_calls(compile_program(OPEN_PROGRAM; is_direct), runs; time_limit = 60.0) for is_direct in (false, true))
    wrong, limits = Base.invokelatest(find_wrong_actions, julia, calls, results)
    for (call, result, direct) in zip(calls, results, direct_results)
        (result.outcome, result.text, result.exception) == (direct.outcome, direct.text, direct.exception) ||
            push!(wrong, "$(OPEN_ACTIONS[call[1]]) for $(join((OPEN_VALUES[place] for place in call[2:end]), ", ")): $(result.text), and direct code gives $(direct.outcome) $(direct.text)")
    end
    foreach(println, wrong)
    return (; actions = length(calls), limited = sum(values(limits); init = 0), different = length(wrong))
end

"Compare `count` random actions of all of them."
compare_operations(random, count) = compare_actions(shuffle(random, list_actions())[1:count])
