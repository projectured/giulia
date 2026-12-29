# Compares calls with keywords from a value, as `f(1; a = 2, options...)`, with stock Julia. The functions have random keywords, and some of them take each other keyword. The names in a
# list are known to the compiler, or only the run knows them, or they are values in the code. A method gives its number and all its values. Some calls are those of a value: the function in
# a variable, which the compiler or only the run knows, a struct with the same methods, or a local function with keywords.

using Random

load_helpers("LanguageRun", "LanguageText")

const KEYWORD_LIST_DEFINITIONS = TEXT_FUNCTIONS * """
    function hide(value)::Any
        return value
    end
    function hide_names(names::NamedTuple)::NamedTuple
        return names
    end
    function keep(value)
        return value
    end
    function name_error(exception)
        if exception isa MethodError
            return "stopped: MethodError"
        elseif exception isa UndefKeywordError
            return string("stopped: UndefKeywordError ", exception.var)
        elseif exception isa TypeError
            io = IOBuffer()
            showerror(io, exception)
            return string("stopped: ", String(Base.take!(io)))
        end
        return string("stopped: ", typeof(exception))
    end
    """
const KEYWORD_NAMES = ["a", "b", "c", "d", "e"]
const KEYWORD_VALUES = ["1" => "Int", "2" => "Int", "\"x\"" => "String", "nothing" => "Nothing", "2.5" => "Float64", "(1, 2)" => "Tuple"]
const KEYWORD_TYPES = ["Any" => first.(KEYWORD_VALUES), "Any" => first.(KEYWORD_VALUES), "Int" => ["1", "2"], "String" => ["\"x\""], "Union{Int,Nothing}" => ["1", "nothing"], "Real" => ["1", "2.5"]]
const POSITION_TYPES = ["Any", "Any", "Int", "String", "Real"]

"One keyword of a method: with a type or without one, and with a default value, with the value of a keyword before it, or without a default value."
function make_keyword(random, name, others)
    type, values = rand(random, KEYWORD_TYPES)
    typed = type == "Any" && rand(random, Bool) ? name : "$name::$type"
    choice = rand(random)
    choice < 0.15 && return typed
    type == "Any" && choice < 0.4 && !isempty(others) && return "$typed = $(rand(random, others))"
    return "$typed = $(rand(random, values))"
end

"Up to `count` methods of a function with other types before the `;`. Some of them have no keyword."
function make_keyword_methods(random, name, count)
    methods, seen = String[], Set{Vector{String}}()
    for _ in 1:count
        types = rand(random, POSITION_TYPES, rand(random, 0:2))
        repeats = rand(random) < 0.2
        key = repeats ? [types; "..."] : types
        # Two methods where none wins for some values are an error of another kind, which `list-arguments` compares.
        any(other -> length(filter(!=("..."), other)) == length(types) || "..." in key || "..." in other, seen) && continue
        push!(seen, key)
        names = rand(random) < 0.25 ? String[] : sort!(shuffle(random, KEYWORD_NAMES)[1:rand(random, 0:3)])
        keywords = [make_keyword(random, name, names[1:(place-1)]) for (place, name) in enumerate(names)]
        takes_others = rand(random) < 0.4
        takes_others && push!(keywords, "options...")
        arguments = ["x$place::$type" for (place, type) in enumerate(types)]
        values = [["x$place" for place in eachindex(types)]; names]
        repeats && (push!(arguments, "rest..."); push!(values, "rest"))
        takes_others && push!(values, "(; options...)", "length(options)")
        push!(methods, "function $name($(join(arguments, ", "))$(isempty(keywords) ? "" : "; " * join(keywords, ", ")))\n return string($(join([string(length(methods) + 1); values], ", \" \", ")))\nend\n")
    end
    return methods
end

"Some parts of a tuple with names or keywords of a call, each name one time."
write_named(random, names) = ["$name = $(rand(random) < 0.2 ? "hide($value)" : value)" for name in names for value in (first(rand(random, KEYWORD_VALUES)),)]

"A tuple whose names are values, such as `NamedTuple{(:a, hide(:b))}(Any[1, 2])`. A few tuples have two equal names or another count of values."
function make_computed_names(random)
    is_wrong = rand(random) < 0.05
    names = is_wrong ? rand(random, KEYWORD_NAMES, 2) : shuffle(random, KEYWORD_NAMES)[1:rand(random, 0:3)]
    values = first.(rand(random, KEYWORD_VALUES, is_wrong ? rand(random, 1:3) : length(names)))
    write_list(parts) = "($(join(parts, ", "))$(length(parts) == 1 ? "," : ""))"
    name_list = write_list([rand(random) < 0.3 ? "hide(:$name)" : ":$name" for name in names])
    value_list = rand(random, Bool) ? write_list(values) : "Any[$(join(values, ", "))]"
    return "NamedTuple{$(rand(random) < 0.3 ? "hide($name_list)" : name_list)}($(rand(random) < 0.3 ? "hide($value_list)" : value_list))"
end

"A list with keywords: a written tuple with names, one that `map` makes from it, one whose names only the run knows or are values, or one with a list in it."
function make_name_list(random)
    rand(random) < 0.2 && return "$(make_computed_names(random))..."
    parts = write_named(random, shuffle(random, KEYWORD_NAMES)[1:rand(random, 0:2)])
    tuple = isempty(parts) ? "(;)" : "(; $(join(parts, ", ")))"
    rand(random) < 0.3 && (tuple = "map($(rand(random, ["keep", "value -> value", "hide(keep)"])), $tuple)")
    choice = rand(random)
    choice < 0.35 && return "$tuple..."
    choice < 0.85 && return "hide_names($tuple)..."
    return "(; $(rand(random, KEYWORD_NAMES)) = 1, $(rand(random, Bool) ? tuple : "hide_names($tuple)")...)..."
end

function make_keyword_call(random, name)
    values = [rand(random) < 0.3 ? "hide($value)" : value for value in first.(rand(random, KEYWORD_VALUES[1:3], rand(random, 0:2)))]
    rand(random) < 0.2 && (values = rand(random, Bool) ? ["($(join(values, ", "))$(length(values) == 1 ? "," : ""))..."] : ["Any[$(join(values, ", "))]..."])
    written = write_named(random, shuffle(random, KEYWORD_NAMES)[1:rand(random, 0:2)])
    keywords = shuffle(random, [written; [make_name_list(random) for _ in 1:rand(random, 1:2)]])
    return "$name($(join(values, ", ")); $(join(keywords, ", ")))"
end

"A local function with random keywords, which uses a variable around it."
function make_local_function(random)
    while true
        text = only(make_keyword_methods(random, "draw", 1))
        contains(text, "rest...") || return " kept = \"kept \"\n $(replace(text, "return string(" => "return string(kept, "))"
    end
end

"""
The statements before a call, and the call. In four of ten calls, the function is a value, which the compiler or only the run knows: a function with a name, a struct with the same methods, or a
local function. Only the call of a known struct takes a list whose count only the run knows.
"""
function make_value_call(random, call)
    choice = rand(random)
    name = match(r"^f\d+", call).match
    0.35 < choice < 0.38 && return "", replace(call, name => "$(uppercase(name))()"; count = 1)
    (choice > 0.42 || contains(call, "Any[")) && return "", call
    choice > 0.35 && return "", replace(call, name => "hide($(uppercase(name))())"; count = 1)
    choice < 0.15 && return "", replace(call, name => "hide($name)"; count = 1)
    choice < 0.2 && return " draw = $name\n", replace(call, name => "draw"; count = 1)
    return make_local_function(random), replace(call, name => choice < 0.28 ? "draw" : "hide(draw)"; count = 1)
end

"The struct `F1` whose call has the methods of the function `f1`."
write_called_struct(name, methods) = "struct $(uppercase(name))\nend\n" * replace(join(methods), "function $name(" => "function (::$(uppercase(name)))(")

"""
The calls of `count` random functions whose result or exception is another one than in stock Julia. A call that always throws is an error of the checker when it knows the names.
"""
function compare_keyword_lists(random, count)
    functions = Dict("f$index" => make_keyword_methods(random, "f$index", rand(random, 1:4)) for index in 1:count)
    named_calls = unique(make_keyword_call(random, "f$index") for index in 1:count for _ in 1:10)
    calls = [make_value_call(random, call) for call in named_calls]
    called_structs = Set(parse(Int, found[1]) for (_, call) in calls for found in (match(r"^(?:hide\()?F(\d+)\(\)", call),) if found !== nothing)
    get_function(index) = functions[match(r"^f\d+", named_calls[index]).match]
    write_run(index) = "function run_$index(text::String)::String\n$(calls[index][1]) try\n  return string($(calls[index][2]))\n catch exception\n  return name_error(exception)\n end\nend\n"
    write_program(indexes) = KEYWORD_LIST_DEFINITIONS * join(join(functions["f$index"]) * (index in called_structs ? write_called_struct("f$index", functions["f$index"]) : "") for index in 1:count) * join(write_run(index) for index in indexes)
    refused = Dict{Int,String}()
    differences = String[]
    for (slot, _, message) in find_errors(ask_about(write_program(eachindex(calls))))
        found = match(r"^run_(\d+)\(", slot)
        found === nothing ? push!(differences, "$slot: $message") : (refused[parse(Int, found[1])] = message)
    end
    expected = define_in_julia(write_program(eachindex(calls)))
    show_difference(index, found) = push!(differences, "$(join(get_function(index)))$(join(calls[index])): Julia gives $(run_in_julia(expected, "run_$index", "")[2]), and Giulia $found")
    stopped = 0
    for (index, message) in refused
        is_expected = contains(message, r"there is no |has no keyword|needs the keyword|the keyword \w+ of .* needs|closure 1 of .* takes|the value \d+ of closure") && startswith(run_in_julia(expected, "run_$index", "")[2], "stopped: ")
        is_expected ? (stopped += 1) : show_difference(index, message)
    end
    kept = filter(index -> !haskey(refused, index), eachindex(calls))
    isempty(differences) || return (; report_keyword_differences(differences)..., compared = 0)
    for ((name, _), _, result) in find_differences(write_program(kept), ["run_$index" => "" for index in kept])
        show_difference(parse(Int, chopprefix(name, "run_")), result.text)
    end
    return (; report_keyword_differences(differences)..., compared = length(kept), stopped)
end

function report_keyword_differences(differences)
    foreach(println, differences)
    return (; different = length(differences))
end
