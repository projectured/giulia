# Compares random lists from a rule with stock Julia: `[f(x) for x in items if test(x)]`, with and without a type before the bracket, and the rule without brackets as an argument of the
# functions of the library and before the `...` of a call. The values, the type of the list and the exceptions must be equal. The items have types that the compiler knows, or types that only the run knows.

using Random

load_helpers("GeneratorUse")

const LIST_RULE_DEFINITIONS = GENERATOR_PROGRAM * """
    abstract type Shape end
    struct Point <: Shape
        x::Int
    end
    struct Ring <: Shape
        size::Float64
    end
    struct Box{T}
        value::T
    end
    struct Lists
        text::String
        numbers::Vector{Int}
        halves::Vector{Float64}
        words::Vector{String}
        mixed::Vector{Any}
        optional::Vector{Union{Nothing,Int}}
        shapes::Vector{Shape}
        pairs::Vector{Tuple{Int,String}}
    end
    function gather(rest...; size = 1)
        return (rest, size)
    end
    function make_shape(number::Int)::Shape
        if is_odd(number)
            return Point(number)
        end
        return Ring(number / 2)
    end
    function make_lists(text::String)::Lists
        numbers = read_numbers(text)
        return Lists(text, numbers, Float64[x / 2 for x in numbers], String[string("w", x) for x in numbers], Any[choose(is_odd(x), x, string(x)) for x in numbers],
                     Union{Nothing,Int}[choose(x > 2, x, nothing) for x in numbers], Shape[make_shape(x) for x in numbers], Tuple{Int,String}[(x, string(x)) for x in numbers])
    end
    """
const LIST_RULE_TEXTS = ["1 2 3 4 5", "3", "", "9 1 4 2"]

"The lists of a rule by the type of their items. `Any` stands for each type that the compiler does not know."
const RULE_SOURCES = ["Int" => ["lists.numbers", "1:3", "1:length(lists.numbers)", "(1, 2, 3)", "reverse(lists.numbers)", "take(lists.numbers, 2)", "drop(lists.numbers, 1)", "flatten([lists.numbers, [7]])"],
                      "Float64" => ["lists.halves", "(0.5, 1.5)"], "String" => ["lists.words", "[\"b\", \"a\", \"b\"]"], "Char" => ["lists.text", "\"aéb\""], "Shape" => ["lists.shapes"],
                      "Any" => ["lists.mixed", "open(lists.numbers)", "open(lists.words)", "open(lists.pairs)", "(1, \"a\")", "Any[1, 2.5, nothing]"], "Union{Nothing,Int}" => ["lists.optional"]]

"What makes one random rule: the variables that its next part can read, with their types, and the count of the names. A list in brackets is a loop of the method."
mutable struct RuleGenerator
    const random::MersenneTwister
    const has_brackets::Bool
    variables::Vector{Pair{String,String}}
    count::Int
end

has_chance(generator::RuleGenerator, chance) = rand(generator.random) < chance

"Work with the variables of now, and forget each variable that the work adds."
function keep_variables(work, generator::RuleGenerator)
    variables = copy(generator.variables)
    result = work()
    generator.variables = variables
    return result
end

"A value of a type. `depth` says how many values can stand in it."
function make_typed_value(generator::RuleGenerator, type, depth)
    own = [name for (name, other) in generator.variables if other == type]
    !isempty(own) && has_chance(generator, depth == 0 ? 0.9 : 0.5) && return rand(generator.random, own)
    part(other) = make_typed_value(generator, other, depth - 1)
    if type == "Int"
        depth == 0 && return string(rand(generator.random, 0:4))
        return rand(generator.random, (() -> "($(part("Int")) + $(part("Int")))", () -> "$(part("Int")) * 2", () -> "rem($(part("Int")), 3)", () -> "ncodeunits($(part("String")))", () -> "Int($(part("Char")))",
                                       () -> make_inner_rule(generator, "sum", "Int", "; init = 0")))()
    elseif type == "Float64"
        depth == 0 && return rand(generator.random, ("2.5", "-0.0", "1.0"))
        return rand(generator.random, (() -> "$(part("Int")) / 2", () -> "$(part("Float64")) * 0.5"))()
    elseif type == "String"
        depth == 0 && return rand(generator.random, ("\"a\"", "\"\""))
        return rand(generator.random, (() -> "string($(make_plain_value(generator)))", () -> "uppercase($(part("String")))", () -> "string($(part("Int")), $(part("Char")))"))()
    elseif type == "Char"
        return rand(generator.random, ("'c'", "'é'"))
    elseif type == "Bool"
        depth == 0 && return rand(generator.random, ("true", "false"))
        return rand(generator.random, (() -> "$(part("Int")) > $(rand(generator.random, 0:3))", () -> "is_odd($(part("Int")))", () -> "$(make_open_value(generator)) isa Int", () -> "$(make_any_value(generator, 0)) !== nothing",
                                       () -> "$(part("Int")) > 1 && $(part("Bool"))", () -> make_inner_rule(generator, "any", "Bool", "")))()
    end
    return has_chance(generator, 0.5) ? "Point($(make_typed_value(generator, "Int", max(depth - 1, 0))))" : "Ring($(make_typed_value(generator, "Float64", max(depth - 1, 0))))"
end

"The variables whose type only the run knows."
find_open_names(generator::RuleGenerator) = [name for (name, type) in generator.variables if type in ("Any", "Union{Nothing,Int}")]

const VALUE_TYPES = ["Int", "Float64", "String", "Char", "Bool", "Shape"]

"A value of one of many types: of a known one, one that the run knows alone, a number of a small type, or a value that holds others."
function make_any_value(generator::RuleGenerator, depth)
    names = find_open_names(generator)
    !isempty(names) && has_chance(generator, 0.4) && return rand(generator.random, names)
    depth <= 0 && return make_typed_value(generator, rand(generator.random, VALUE_TYPES), 0)
    part() = make_any_value(generator, depth - 1)
    number() = make_typed_value(generator, "Int", depth - 1)
    return rand(generator.random, (() -> make_typed_value(generator, rand(generator.random, VALUE_TYPES), depth), () -> "nothing", () -> ":b", () -> "open($(part()))", () -> "Float32($(number()))", () -> "Int32($(number()))",
                                   () -> "($(part()), $(part()))", () -> "$(make_typed_value(generator, "String", depth - 1)) => $(part())", () -> "Box($(part()))", () -> "[$(number())]",
                                   () -> "choose($(make_typed_value(generator, "Bool", depth)), $(part()), $(part()))", () -> make_inner_list(generator)))()
end

"A value for a text. Stock Julia writes the name of the module before the name of a struct, so no struct stands in a text."
function make_plain_value(generator::RuleGenerator)
    names = find_open_names(generator)
    return isempty(names) ? make_typed_value(generator, rand(generator.random, ("Int", "Float64", "Char", "Bool")), 0) : rand(generator.random, names)
end

"A value whose type only the run knows. The language refuses a list whose test is known to be false."
function make_open_value(generator::RuleGenerator)
    names = find_open_names(generator)
    return isempty(names) ? "open($(make_any_value(generator, 0)))" : rand(generator.random, names)
end

"A call of a function with a rule over a few numbers in it, and an array of such numbers. The compiler knows each type, so an empty one has the type of Julia too."
make_inner_rule(generator, name, type, rest) =
    keep_variables(() -> "$name($(make_typed_value(generator, type, 0)) for $(make_inner_loop!(generator))$rest)", generator)
make_inner_list(generator) = keep_variables(() -> "[$(make_typed_value(generator, "Int", 0)) for $(make_inner_loop!(generator))]", generator)

function make_inner_loop!(generator::RuleGenerator)
    last = make_typed_value(generator, "Int", 0)
    name = "i$(generator.count += 1)"
    push!(generator.variables, name => "Int")
    return "$name in 1:rem($last, 4)"
end

"The head of one loop, and the test behind it. A list can be a rule without brackets itself."
function make_rule_loop!(generator::RuleGenerator)
    name = "x$(generator.count += 1)"
    if has_chance(generator, 0.1)
        push!(generator.variables, "$(name)a" => "Int", "$(name)b" => "String")
        head = " for ($(name)a, $(name)b) in lists.pairs"
    else
        type, sources = rand(generator.random, RULE_SOURCES)
        source = rand(generator.random, sources)
        if has_chance(generator, 0.1)
            inner = "y$(generator.count += 1)"
            type = "Int"
            source = "$inner + 1 for $inner in lists.numbers$(has_chance(generator, 0.5) ? " if $inner > 1" : "")"
            # A loop of the method takes no rule of the same method.
            source = generator.has_brackets ? "[$source]" : "($source)"
        end
        # Nobody can read `_`.
        has_chance(generator, 0.1) && return add_rule_test(generator, " for _ in $source")
        # A name can hide the one of a loop before it, and each value behind it reads the new one.
        !isempty(generator.variables) && has_chance(generator, 0.1) && (name = first(rand(generator.random, generator.variables)))
        filter!(variable -> first(variable) != name, generator.variables)
        push!(generator.variables, name => type)
        head = " for $name in $source"
    end
    return add_rule_test(generator, head)
end

"The head of a loop, with a random test behind it or without one."
function add_rule_test(generator::RuleGenerator, head)
    has_chance(generator, 0.4) || return head
    condition = make_typed_value(generator, "Bool", 1)
    return "$head if $(has_chance(generator, 0.2) ? "open($condition)" : condition)"
end

"The functions that take a rule, by the type of its values, as the text before the rule and the one behind it. The others take each rule."
const RULE_CALLS = Dict("Bool" => ["any(" => ")", "all(" => ")", "count(" => ")", "sum(" => ")"],
                        "Int" => ["sum(" => ")", "sum(take((" => "), 3))", "sum((" => "); init = 0.5)", "maximum(" => ")", "minimum((" => "); init = 2)", "foldl(-, (" => "))", "count(is_odd, (" => "))", "3 in (" => ")"],
                        "Float64" => ["sum((" => "); init = 0)", "maximum(" => ")", "minimum(" => ")", "reduce(+, (" => "); init = 1)"], "String" => ["maximum(" => ")", "length(Set(" => "))"])
const LIST_CALLS = ["collect(" => ")", "collect(" => ")", "[z for z in open(" => ")]", "unique(" => ")", "first(" => ")", "last(" => ")", "only(" => ")", "isempty(" => ")", "collect(take((" => "), 2))", "append!(Any[0], (" => "))",
                    "join((" => "), \", \")", "Tuple(" => ")", "gather(0, (" => ")...)", "gather((" => ")..., take(lists.numbers, 1)...; size = 2)", "Any[(" => ")..., 1]"]

"A random list from a rule in brackets, or a call that takes the rule."
function make_list_from_rule(random)
    form = rand(random, 1:5)
    generator = RuleGenerator(random, form <= 2, [], 0)
    loops = join(make_rule_loop!(generator) for _ in 1:rand(random, (1, 1, 1, 2, 2, 3)))
    # Most rules read a variable of a loop.
    known = [type for (_, type) in generator.variables if type in VALUE_TYPES]
    type = !isempty(known) && has_chance(generator, 0.4) ? rand(random, known) : has_chance(generator, 0.3) ? rand(random, VALUE_TYPES) : "Any"
    value = type == "Any" ? make_any_value(generator, 2) : make_typed_value(generator, type, 2)
    rule = value * loops
    form == 1 && return "[$rule]"
    form == 2 && return "$(type == "Int" ? rand(random, ("Real", "Float64", "Any", "Int")) : type == "Any" ? "Any" : rand(random, ("Any", type)))[$rule]"
    before, behind = rand(random, form <= 4 && haskey(RULE_CALLS, type) ? RULE_CALLS[type] : LIST_CALLS)
    # Stock Julia has no `last` for a `take` and a `drop`.
    before == "last(" && occursin(r"take\(|drop\(", rule) && (before = "first(")
    return "$before$rule$behind"
end

const NO_ITEMS = "ArgumentError: ArgumentError: reducing over an empty collection"

"The type of the elements that the text of a result shows, such as `Int64` for `Vector{Int64} [3]`, or `nothing` for a value that is no list."
read_element_type(program_module, text) = startswith(text, "Vector{") ? eltype(Core.eval(program_module, first(Meta.parse(text, 1; greedy = false)))) : nothing

"""
The random lists that differ from stock Julia, for each of a few texts. An empty list has the type that the compiler of each language knows for its values, so two empty lists are no
difference, and `empty` counts them. But this type must have room for the elements that the same rule makes for another text. `stopped` counts the calls that end in a fault of the
compiler of stock Julia 1.14: it stops for a few lists with a loop behind a test that is always false. `limited` counts the lists whose nearest type the language does not have, such as
`Pair{String}` for `"a" => 1` and `"a" => nothing`.
"""
compare_list_rules(random, count) = compare_lists(unique(make_list_from_rule(random) for _ in 1:count); is_direct = rand(random, Bool))

function compare_lists(lists; is_direct = false)
    program = LIST_RULE_DEFINITIONS * join("function run_$index(text::String)\n lists = make_lists(text)\n return read_result(() -> $list)\nend\n" for (index, list) in enumerate(lists))
    whole = GENERATOR_LIBRARY * "\n" * program
    compiled = try
        compile_program(whole; is_direct)
    catch exception
        exception isa ErrorException || rethrow()
        println("The language refuses a list: ", exception.msg, "\n", join(("run_$index: $list" for (index, list) in enumerate(lists)), "\n"))
        return (; lists = length(lists), empty = 0, stopped = 0, limited = 0, different = 1)
    end
    julia_text = "using Base.Iterators: take, drop, flatten, countfrom\n" * program
    calls = ["run_$index" => text for index in eachindex(lists) for text in LIST_RULE_TEXTS]
    different = empty = stopped = limited = 0
    for ((name, text), expected, found) in find_differences(compiled, julia_text, calls)
        if is_open_and_empty(expected[2], found.text) || is_empty_value(expected[2]) && is_empty_value(found.text)
            empty += 1
        elseif all(startswith(NO_ITEMS), (expected[2], found.text))
            # Stock Julia has a second text for items whose type it does not know.
            empty += 1
        elseif expected[2] == "TypeError"
            stopped += 1
        elseif startswith(found.text, "an array without a written type") && endswith(found.text, "is not in the language yet")
            limited += 1
        else
            different += 1
            println(lists[parse(Int, chopprefix(name, "run_"))], " with the text ", repr(text), ": Julia gives ", expected[2], ", and Giulia ", found.text)
        end
    end
    for (list, texts) in zip(lists, Iterators.partition([result.text for result in run_calls(compiled, calls; time_limit = 10.0)], length(LIST_RULE_TEXTS)))
        types = [text => read_element_type(JULIA_PROGRAMS[julia_text], text) for text in texts if startswith(text, "Vector{")]
        for (text, type) in types, (other, element) in types
            if is_empty_value(text) && !is_empty_value(other) && typeintersect(type, element) == Union{}
                different += 1
                println(list, ": the empty list ", text, " has no room for the elements of ", other)
            end
        end
    end
    return (; lists = length(lists), empty, stopped, limited, different)
end
