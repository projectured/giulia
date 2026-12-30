# Compares pairs of closures with stock Julia. Random methods with type parameters make them, and each value goes to the exact code of a method, or as a value of an open type to its general
# code. The result of a pair says what `===`, `==`, `isequal`, `objectid`, `hash`, the keys of a `Dict` and of a `Set`, and `===` of the two types give.

using Random

load_helpers("LanguageRun", "LanguageText")

const CLOSURE_PAIR_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

const CLOSURE_PAIR_DEFINITIONS = """
    struct Held{F}
        action::F
    end
    struct HeldTwo{F, G}
        action::F
        other::G
    end
    struct HeldAny
        action
        size::Int
    end
    function hide(value)::Any
        return value
    end
    # Two values that are the same must have one number. Two other values can have one number too, but in Julia they seldom do.
    function tell_numbers(is_same::Bool, have_one::Bool)::String
        if is_same == have_one
            return "right"
        end
        if have_one
            return "one number"
        end
        return "two numbers"
    end
    function tell_same(first, second)::String
        names = Dict{Any, Int}()
        names[first] = 1
        names[second] = 2
        items = Set{Any}()
        push!(items, first)
        return string(first === second, second === first, first == second, isequal(first, second), " ", tell_numbers(first === second, objectid(first) == objectid(second)), " ",
                      tell_numbers(isequal(first, second), hash(first) == hash(second)), " ", length(names), names[first],
                      second in items, " ", (first, 1) === (second, 1), HeldAny(first, 1) === HeldAny(second, 1))
    end
    """
const CLOSURE_VALUES = ["1", "1", "2", "\"a\"", "1.5", "nothing", ":a", "(1, \"a\")", "Int", "true"]
const CLOSURE_PARTS = ["1", "first", "second", "S[]", "T[]", "(T[], first)", "(second, S === Int)", "() -> first", "() -> T[]", "first === second"]
const CLOSURE_WRAPS = ["\$", "\$", "\$", "\$", "Held(\$)", "Held(Held(\$))", "HeldTwo(\$, 1)", "HeldTwo(first, \$)", "HeldAny(\$, 1)", "(\$, 1)", "(action = \$, size = 1)", "() -> kept"]

"A method that gives a closure, or a value that holds one. The local variable `kept` has the closure."
function make_closure_method(random, name)
    parts = [rand(random, CLOSURE_PARTS) for _ in 1:rand(random, 1:2)]
    argument = rand(random, ["", "other", "other::Int"])
    result = replace(rand(random, CLOSURE_WRAPS), "\$" => "kept")
    types = rand(random, ["first::S, second::T", "first::S, second::T", "first::S, second", "first, second::T"])
    # A type parameter without an argument would have no type.
    parameters = [parameter for parameter in ("S", "T") if contains(types, "::$parameter")]
    parts = [any(parameter -> contains(part, parameter) && !(parameter in parameters), ("S", "T")) ? "second" : part for part in parts]
    return "function $name($types) where {$(join(parameters, ", "))}\n kept = ($argument) -> ($(join(parts, ", ")),)\n return $result\nend\n" *
           "function through_$name(first, second)\n return $name(first, second)\nend\n"
end

"A call of the method with an index, whose arguments can be closures of the methods before it. An argument of such a call is a plain value, because the language has at most 8 types inside each other."
function make_closure_call(random, index; is_argument = false)
    values = map(1:2) do _
        value = !is_argument && index > 1 && rand(random) < 0.3 ? make_closure_call(random, rand(random, 1:index-1); is_argument = true) : rand(random, CLOSURE_VALUES)
        rand(random) < 0.4 ? "hide($value)" : value
    end
    return "$(rand(random) < 0.2 ? "through_" : "")make_$index($(join(values, ", ")))"
end

"The same call with other codes: each value goes to the exact code or to the general one, and sometimes one value is another one."
function change_closure_call(random, call)
    changed = rand(random) < 0.5 ? replace(call, r"hide\((\d|\"a\"|1\.5|nothing|:a|Int|true)\)" => s"\1") : replace(call, r"(?<=[(\s])(\d|1\.5|nothing|:a|Int|true)(?=[,)])" => s"hide(\1)")
    rand(random) < 0.5 && (changed = startswith(changed, "through_") ? chopprefix(changed, "through_") : "through_$changed")
    # A value stands behind a parenthesis or a space, and the number in the name of a method is no value.
    old = replace(rand(random, CLOSURE_VALUES), r"[().]" => s"\\\0")
    return rand(random) < 0.3 ? replace(changed, Regex("(?<=[( ])$old(?=[,)])") => rand(random, CLOSURE_VALUES); count = 1) : String(changed)
end

"The pairs of closures of `count` random methods whose comparison is not that of stock Julia. The language refuses two types of closures that only their values tell apart. `one_number` counts the
other pairs of closures that are not the same and have one `objectid` or one `hash`."
function compare_closure_pairs(random, count)
    definitions = CLOSURE_PAIR_DEFINITIONS * join(make_closure_method(random, "make_$index") for index in 1:count)
    pairs = map(1:10count) do _
        call = make_closure_call(random, rand(random, 1:count))
        (call, rand(random) < 0.8 ? change_closure_call(random, call) : make_closure_call(random, rand(random, 1:count)))
    end
    write_run(index, text) = "function run_$index(text::String)::String\n return $text\nend\n"
    results = [text for (first, second) in pairs for text in ("tell_same($first, $second)", "string($first === $second, $first !== $second, $first == $second, tell_numbers($first === $second, objectid($first) == objectid($second)))",
                                                              "string(typeof($first) === typeof($second), typeof(hide($first)) === typeof(hide($second)))")]
    text = definitions * join(write_run(index, result) for (index, result) in enumerate(results))
    refused = find_errors(ask_about(CLOSURE_PAIR_LIBRARY * text))
    if !isempty(refused)
        foreach(((slot, _, message),) -> println("$slot: $message"), refused)
        return (; different = length(refused), compared = 0)
    end
    not_yet, one_number, different = 0, 0, 0
    for ((name, _), expected, result) in find_differences(text, ["run_$index" => "" for index in eachindex(results)]; known_text = CLOSURE_PAIR_LIBRARY)
        if contains(result.text, "a comparison of the types of two closures")
            not_yet += 1
        elseif replace(result.text, "one number" => "right") == expected[2]
            one_number += 1
        else
            different += 1
            call = results[parse(Int, chopprefix(name, "run_"))]
            println("$call: Julia gives $(expected), and Giulia $(result.text)\n",
                    join(found.match for found in eachmatch(r"^function (make_\d+)\(.*?^end\n"ms, definitions) if contains(call, "$(found[1])(")))
        end
    end
    return (; different, compared = length(results), not_yet, one_number)
end
