# gen.jl <seed> <count> <file>: random methods whose types are tuples, calls whose tuples only the run knows, and a chain of edits of the methods. Each line of the file is a program in JSON
# with the results of stock Julia for each state.
using Random
const R = MersenneTwister(parse(Int, ARGS[1]))
const HEAD = """
abstract type Shape end

abstract type Round <: Shape end

struct Circle <: Round
    size::Int
end

struct Square <: Shape
    size::Int
end

struct Box{T}
    item::T
end

struct Keep
    value::Any
end

struct Reader
    size::Int
end

struct Crate
    log::String
    first::Int
    second::Int
end

mutable struct Board
    log::String
end

mutable struct Walker
    states::Vector{Any}
    place::Int
end

function give_next(walker::Walker, text::String)::Union{Nothing,Tuple{String,Any}}
    if walker.place >= length(walker.states)
        return nothing
    end
    walker.place += 1
    return (text, walker.states[walker.place])
end

function Base.iterate(walker::Walker)::Union{Nothing,Tuple{String,Any}}
    return give_next(walker, "start")
end

function walk(states::Vector{Any})::String
    text = ""
    for item in Walker(states, 0)
        text = string(text, item, ";")
    end
    return text
end

function hide(value)::Any
    return value
end

function name_type(type)::String
    return string(type)
end

function ask_method(value)::String
    return string(hasmethod(pick, Tuple{typeof(value)}))
end

function ask_two(value, other)::String
    return string(hasmethod(pick, Tuple{typeof(value),typeof(other)}))
end

function pick_later(size::Int, value = (size, 1))::Any
    return pick(value)
end

function apply(action, value)::Any
    return action(value)
end

function apply_two(action, value, other)::Any
    return action(value, other)
end
"""
choose(items...) = rand(R, collect(Any, items))
chance(part) = rand(R) < part
# A type is a leaf, or a list with its kind before its parts.
const VALUES = Dict("Any" => ["1", "\"a\"", "Circle(1)", "nothing", "Box(1)", "2.5", "Int", "[1]"], "Int" => ["1", "2"], "Integer" => ["1", "true"], "Real" => ["1", "2.5", "true"], "Bool" => ["true"], "String" => ["\"a\""], "Nothing" => ["nothing"],
    "Shape" => ["Circle(1)", "Square(2)"], "Round" => ["Circle(1)"], "Circle" => ["Circle(1)"], "Square" => ["Square(2)"], "Box{Int}" => ["Box(1)"], "Box" => ["Box(1)", "Box(\"b\")", "Box(Circle(3))"], "Box{<:Shape}" => ["Box(Circle(3))"],
    "Union{Nothing,Int}" => ["nothing", "1"], "Union{Int,String}" => ["1", "\"a\""], "Type{Int}" => ["Int"], "Type{<:Shape}" => ["Circle", "Shape"], "Type" => ["Int", "Shape", "Box"], "DataType" => ["Int", "Circle"], "Vector{Int}" => ["[1]"], "Symbol" => [":a"])
const WIDER = Dict("Int" => ["Integer", "Real", "Any", "Union{Nothing,Int}", "Union{Int,String}"], "Bool" => ["Integer", "Real", "Any"], "Integer" => ["Real", "Any"], "Real" => ["Any"], "String" => ["Any", "Union{Int,String}"], "Nothing" => ["Any", "Union{Nothing,Int}"],
    "Circle" => ["Round", "Shape", "Any"], "Square" => ["Shape", "Any"], "Round" => ["Shape", "Any"], "Shape" => ["Any"], "Box{Int}" => ["Box", "Any"], "Box{<:Shape}" => ["Box", "Any"], "Box" => ["Any"], "Type{Int}" => ["Type", "DataType", "Any"],
    "Type{<:Shape}" => ["Type", "Any"], "DataType" => ["Type", "Any"], "Type" => ["Any"], "Vector{Int}" => ["Any"], "Symbol" => ["Any"], "Union{Nothing,Int}" => ["Any"], "Union{Int,String}" => ["Any"])
const NARROWER = Dict{String,Vector{String}}()
for (type, others) in WIDER, other in others; push!(get!(Vector{String}, NARROWER, other), type); end
const LEAVES = ["Any", "Any", "Int", "Int", "Int", "Integer", "Real", "Bool", "String", "Nothing", "Shape", "Shape", "Round", "Circle", "Circle", "Square", "Box{Int}", "Box", "Box{<:Shape}", "Union{Nothing,Int}", "Union{Int,String}", "Type{Int}", "Type{<:Shape}", "Type", "DataType", "Vector{Int}", "Symbol"]
const PLAIN = filter(!startswith(r"Type|DataType"), LEAVES); const TYPED = Ref(false)      # a type as a part of a tuple only in some programs
const EXACT_TYPES = ["Type{Int}", "Type{<:Shape}"]      # only a complete argument of a function of the program can have such a type
leaf() = rand(R, filter(!in(EXACT_TYPES), TYPED[] ? LEAVES : PLAIN))
const WHOLE = Ref(true)
part(depth) = depth > 0 && chance(0.2) ? tuple_type(depth - 1) : leaf()
function tuple_type(depth)
    r = rand(R)
    r < 0.68 && return Any[:tuple, part(depth), part(depth)]
    r < 0.72 && return Any[:tuple, part(depth)]
    r < 0.79 && return Any[:rest, part(depth), leaf()]
    r < 0.82 && return Any[:rest, leaf()]
    r < 0.84 && return "Tuple"
    r < 0.92 && return Any[:named, chance(0.2) ? Any[:tuple, "Int", rand(R, ["Int", "Circle"])] : leaf(), leaf()]
    r < 0.94 && return "NamedTuple"
    r < 0.98 && return Any[:union, "Nothing", Any[:tuple, part(depth), part(depth)]]
    return Any[:union, Any[:tuple, part(depth), part(depth)], Any[:tuple, part(depth)]]
end
write_type(type::String) = type
function write_type(type::Vector)
    texts = write_type.(type[2:end])
    type[1] == :tuple && return string("Tuple{", join(texts, ","), "}")
    type[1] == :rest && return string("Tuple{", join([texts[1:end-1]; string("Vararg{", texts[end], "}")], ","), "}")
    type[1] == :named && return string("@NamedTuple{", join([string("ab"[i], "::", t) for (i, t) in enumerate(texts)], ","), "}")
    return string("Union{", join(texts, ","), "}")
end
# The same type with one part wider or narrower, or with another part.
function change(type)
    if type isa String
        type in ("Tuple", "NamedTuple") && return tuple_type(1)
        others = filter(other -> (TYPED[] || other in PLAIN) && !(other in EXACT_TYPES), [get(WIDER, type, String[]); get(NARROWER, type, String[])])
        return isempty(others) || chance(0.15) ? leaf() : rand(R, others)
    end
    chance(0.06) && return type[1] == :named ? "NamedTuple" : "Tuple"
    chance(0.05) && type[1] == :tuple && return Any[:rest, type[2:end]...]
    copied = copy(type); place = rand(R, 2:length(type)); copied[place] = type[1] == :union && type[place] == "Nothing" ? "Nothing" : change(type[place])
    return copied
end
any_type() = chance(0.75) ? tuple_type(1) : TYPED[] && WHOLE[] && chance(0.4) ? rand(R, EXACT_TYPES) : leaf()
# The types with a type parameter: the text, and the shape of a value with `T` for a value of one type.
const OPEN = [Any[:tuple, "T", "T"], Any[:tuple, "T", "T"], Any[:tuple, "T", "Int"], Any[:tuple, "T", "Any"], Any[:tuple, "Any", "T"], Any[:tuple, "Box{T}", "T"], Any[:rest, "T", "T"], Any[:rest, "T"], Any[:tuple, Any[:tuple, "T", "Int"], "T"], Any[:named, "T", "T"], Any[:named, "T", "Int"],
    Any[:union, "Nothing", Any[:tuple, "T", "T"]], Any[:tuple, "T", "Box{<:T}"]]
# The types with a second type parameter, which is the limit of the first one or has it as its limit.
const OPEN_TWO = [Any[:tuple, "T", "S"], Any[:tuple, "S", "T"], Any[:tuple, "T", "Vector{S}"], Any[:tuple, "Box{S}", "T"], Any[:tuple, "T", "S", "T"], Any[:rest, "S", "T"], Any[:tuple, Any[:tuple, "T", "Int"], "S"], Any[:named, "T", "S"]]
function make_types(count, older)
    if chance(0.1)
        limit = choose("S, T<:S", "T, S<:T", "S<:Shape, T<:S", "T, S", "S<:Integer, T"); one = rand(R, OPEN_TWO)
        count == 1 && return (Any[one], limit)
        return (choose(Any["T", "Vector{S}"], Any["T", "S"], Any[Any[:tuple, "T", "Int"], "S"], Any["Box{S}", Any[:tuple, "T", "T"]], Any[one, "T"], Any["S", one], Any[one, "Any"]), limit)
    end
    if chance(0.3)
        limit = choose("T", "T", "T", "T", "T<:Shape", "T<:Integer", "T<:Real", "T<:Tuple", "T<:Tuple{Any,Any}", "T<:Union{Int,String}")
        one = rand(R, OPEN)
        count == 1 && return (Any[one], limit)
        two = choose("T", "T", Any[:tuple, "T", "T"], "Box{T}", "Vector{T}", "Any", Any[:tuple, "T", "Any"], any_type(), TYPED[] && WHOLE[] ? "Type{T}" : "T")
        chance(0.2) && (one = two = "T")
        TYPED[] && WHOLE[] && chance(0.3) && (one = "Type{T}"; two = choose("T", "Vector{T}", Any[:tuple, "T", "Any"], Any[:rest, "T"]))
        return (chance(0.5) ? Any[one, two] : Any[two, one], limit)
    end
    plain = [types for (types, limit) in older if limit == ""]
    if !isempty(plain) && chance(0.7)
        types = copy(rand(R, plain)); place = rand(R, 1:count); types[place] = change(types[place])
        return (types, "")
    end
    return (Any[any_type() for _ in 1:count], "")
end
const SAMES = [["1", "2"], ["\"a\"", "\"b\""], ["Circle(1)", "Circle(2)"], ["true", "false"], ["Circle(1)", "Square(2)"], ["1", "true"], ["(1, 2)", "(2, 3)"]]
const TYPES_OF = Dict(SAMES[1] => ["Int"], SAMES[2] => ["String"], SAMES[3] => ["Circle", "Shape"], SAMES[4] => ["Bool"], SAMES[5] => ["Shape", "Circle"], SAMES[6] => ["Integer", "Int"], SAMES[7] => ["Tuple{Int,Int}", "Tuple"])
# A value of a type; `hidden` hides each part with a chance.
function value_of(type, hidden, same)
    hide_it(text) = hidden && chance(0.6) ? string("hide(", text, ")") : text
    if type isa String
        type = replace(type, r"\bS\b" => "T")
        type == "T" && return hide_it(rand(R, same)); type == "Box{T}" && return hide_it(string("Box(", rand(R, same), ")")); type == "Box{<:T}" && return hide_it(string("Box(", rand(R, same), ")"))
        type == "Vector{T}" && return hide_it(string("[", rand(R, same), "]")); type == "Type{T}" && return hide_it(chance(0.7) ? rand(R, get(TYPES_OF, same, ["Int"])) : choose("Int", "Circle", "String", "Any", "Shape"))
        type == "Tuple" && return value_of(tuple_type(0), hidden, same)
        type == "NamedTuple" && return value_of(Any[:named, leaf(), leaf()], hidden, same)
        return hide_it(rand(R, VALUES[chance(0.06) ? leaf() : type]))
    end
    type[1] == :union && return value_of(type[rand(R, 2:length(type))], hidden, same)
    parts = [value_of(t, hidden, same) for t in type[2:end]]
    if type[1] == :rest
        last = pop!(parts); append!(parts, [value_of(type[end], hidden, same) for _ in 1:rand(R, 0:2)])
    end
    type[1] == :named && chance(0.95) && return string("(", join([string("ab"[i], " = ", t) for (i, t) in enumerate(parts)], ", "), ")")
    isempty(parts) && return "()"
    return string("(", join(parts, ", "), length(parts) == 1 ? ",)" : ")")
end
# One value of a call: the text before the call, and the value.
function make_value(name, type, same)
    r = rand(R); plain() = value_of(type, false, same)
    r < 0.3 && return ("", string("hide(", plain(), ")"))
    r < 0.62 && return ("", value_of(type, true, same))
    r < 0.68 && return (string(name, "::Any = ", plain(), "\n        "), name)
    r < 0.74 && return (string(name, " = Any[", plain(), ", 0]\n        "), string(name, "[1]"))
    r < 0.80 && return (string(name, " = Keep(", plain(), ")\n        "), string(name, ".value"))
    r < 0.86 && type isa Vector && type[1] in (:tuple, :rest) && return (string(name, " = Tuple[", plain(), "]\n        "), string(name, "[1]"))
    r < 0.92 && type isa Vector && type[1] in (:tuple, :rest) && return (string(name, " = hide(", plain(), ")\n        if !(", name, " isa Tuple)\n            return \"no tuple\"\n        end\n        "), name)
    return ("", plain())
end
const INVOKED = Any[]        # the types of the method that the values of this call come from
function write_call(style, before, texts)
    count = length(texts); r = rand(R); one = texts[1]; all = join(texts, ", ")
    style == "has" && return (before, string(count == 1 ? "ask_method(" : "ask_two(", all, ")"))
    style == "invoke" && return (before, string("invoke(pick, Tuple{", join([chance(0.2) ? "Any" : replace(write_type(t), r"\b[TS]\b" => rand(R, ["Int", "Int", "Circle", "Any", "Integer", "String", "Shape"])) for t in INVOKED], ","), "}, ", all, ")"))
    style == "struct" && return (before, string("Reader(1)(", all, ")"))
    style == "index" && return (before, string("Reader(1)[", one, "]"))
    style == "operator" && return (before, string("Reader(1) + ", one))
    style == "keyword" && return (before, string("pick(", all, chance(0.5) ? ")" : "; more = 2)"))
    style == "closure" && return (before, count == 1 ? string("apply(x -> pick(x), ", one, ")") : string("apply_two((x, y) -> pick(x, y), ", all, ")"))
    style == "default" && return (before, string("pick_later(1, ", one, ")"))
    style == "constructor" && return (before, string("Crate(", one, ").log"))
    style == "convert" && return chance(0.5) && !haskey(ENV, "NO_VARIABLE") ? (string(before, "crate::Crate = ", one, "\n        "), "crate.log") : (before, string("Crate[", one, "][1].log"))
    style == "iterate" && return (before, string("walk(Any[", one, ", ", one, "])"))
    style == "property" && return (string("board = Board(\"start\")\n        ", before, "board.other = ", one, "\n        "), "board.log")
    style == "write" && return (string("board = Board(\"start\")\n        ", before, "board[", texts[2], "] = ", one, "\n        "), "board.log")
    r < 0.12 && return (before, count == 1 ? string("apply(pick, ", one, ")") : string("apply_two(pick, ", all, ")"))
    r < 0.18 && return (before, string("hide(pick)(", all, ")"))
    r < 0.30 && return (before, string("pick(Any[", all, "]...)"))
    count == 2 && r < 0.38 && return (before, string("pick(hide((", all, "))...)"))
    count == 2 && r < 0.42 && return (before, string("pick(", one, ", Any[", texts[2], "]...)"))
    return (before, string("pick(", all, ")"))
end
function make_call(style, count, types)
    empty!(INVOKED); append!(INVOKED, types)
    same = rand(R, SAMES)
    values = [make_value(string("v", k), types[k], same) for k in 1:count]
    return write_call(style, join(first.(values)), last.(values))
end
const END_OF_CALL = "\n    catch exception\n        if exception isa MethodError\n            return \"none\"\n        end\n        return \"other\"\n    end\nend\n"
# One place of a call gets many values in one run, so a row that the first value left must not decide for a later one.
function write_sweep(style, count, older)
    lists = [[value_of(first(rand(R, older))[k], false, rand(R, SAMES)) for _ in 1:(count == 1 ? 12 : 5)] for k in 1:count]
    before, call = write_call(style == "invoke" ? "call" : style, "", count == 1 ? ["x"] : ["x", "y"])
    one = string("function call_one(", count == 1 ? "x" : "x, y", ")::String\n    try\n        ", before, "return ", call, END_OF_CALL)
    loops = count == 1 ? "for x in items\n            text = string(text, call_one(x), \",\")\n        end" : "for x in items\n            for y in others\n                text = string(text, call_one(x, y), \",\")\n            end\n        end"
    return string(one, "\nfunction call_all(items::Vector{Any}, others::Vector{Any})::String\n    text = \"\"\n    for round in 1:2\n        ", loops, "\n    end\n    return text\nend\n"), string("call_all(Any[", join(lists[1], ", "), "], Any[", count == 1 ? "" : join(lists[2], ", "), "])")
end
json(text) = string("\"", escape_string(text), "\"")
json(items::Vector) = string("[", join(json.(items), ","), "]")
json(number::Int) = string(number)
const KIND = get(ENV, "KIND", "")     # the way to call: "" for a name, "all" for each of the others
# A method with some arguments, whose result is a text, for each way to call.
function write_method(style, arguments, where_text, result)
    style in ("call", "closure", "default", "has", "invoke") && return "function pick($arguments)::String$where_text\n    return $result\nend\n"
    style == "struct" && return "function (reader::Reader)($arguments)::String$where_text\n    return $result\nend\n"
    style == "index" && return "function Base.getindex(reader::Reader, $arguments)::String$where_text\n    return $result\nend\n"
    style == "operator" && return "function Base.:+(reader::Reader, $arguments)::String$where_text\n    return $result\nend\n"
    style == "keyword" && return "function pick($arguments; more::Int = 1)::String$where_text\n    return string($result, more)\nend\n"
    style == "constructor" && return "function Crate($arguments)::Crate$where_text\n    return Crate($result, 0, 0)\nend\n"
    style == "convert" && return "function Base.convert(::Type{Crate}, $arguments)::Crate$where_text\n    return Crate($result, 0, 0)\nend\n"
    style == "property" && return "function Base.setproperty!(board::Board, name::Symbol, $arguments)$where_text\n    setfield!(board, :log, $result)\n    return nothing\nend\n"
    style == "iterate" && return "function Base.iterate(walker::Walker, $arguments)::Union{Nothing,Tuple{String,Any}}$where_text\n    return give_next(walker, $result)\nend\n"
    style == "write" && return "function Base.setindex!(board::Board, $arguments)$where_text\n    setfield!(board, :log, $result)\n    return nothing\nend\n"
    error(style)
end
open(ARGS[3], "w") do io
    k = 0
    while k < parse(Int, ARGS[2])
        TYPED[] = chance(0.35); style = KIND == "" ? "call" : KIND == "all" ? choose("struct", "index", "operator", "keyword", "constructor", "convert", "property", "write", "closure", "default", "iterate") : KIND
        count = style in ("convert", "constructor", "property", "index", "operator", "default", "iterate") ? 1 : style == "write" ? 2 : choose(1, 1, 2); size = rand(R, 2:5)
        WHOLE[] = style in ("call", "struct", "keyword", "closure", "default", "constructor")
        methods = Pair{String,String}[]; keys = Set{Any}()
        base = Module(); include_string(base, HEAD)
        older = Any[]
        for m in 1:(size + 2)
            trees, limit = make_types(count, older); types = write_type.(trees)
            sig = string("(", join([string("x", i, "::", t) for (i, t) in enumerate(types)], ", "), ")")
            where_text = limit == "" ? "" : string(" where {", limit, "}")
            # Two methods with equal types are one method.
            key = Core.eval(base, Meta.parse(string("Tuple{", join(types, ","), "}", where_text)))
            any(other -> other == key, keys) && continue
            push!(keys, key); push!(older, (trees, limit))
            slot = sig; uses = limit != "" && !contains(sig, "Union") && !contains(replace(sig, "Vararg{T}" => ""), r"^(?!.*\bT\b)") && chance(0.75)
            result = uses ? string("string(\"m", m, " \", name_type(T))") : string("\"m", m, "\"")
            limit != "" && !uses && chance(0.5) && (result = string("\"m", m, "\""))
            push!(methods, slot => write_method(style, sig[2:end-1], where_text, result))
        end
        length(methods) < 3 && continue
        calls = [make_call(style, count, first(rand(R, older))) for _ in 1:10]
        sweep, last_call = write_sweep(style, count, older); push!(calls, ("", last_call))
        text = string(sweep, "\n", join([string("function call_", c, "()::String\n    try\n        ", before, "return ", call, END_OF_CALL) for (c, (before, call)) in enumerate(calls)], "\n"))
        # The states: the first ones without the last methods, then each edit adds or deletes one method.
        present = collect(1:max(1, length(methods) - 2)); states = [copy(present)]; edits = String["start"]; numbers = Int[0]
        for _ in 1:4
            absent = setdiff(1:length(methods), present)
            if !isempty(absent) && (length(present) < 2 || rand(R) < 0.6)
                m = rand(R, absent); push!(present, m); push!(edits, "add")
            else
                m = rand(R, present); setdiff!(present, m); push!(edits, "delete")
            end
            push!(states, copy(present)); push!(numbers, m)
        end
        any(isempty, states) && continue
        results = Vector{String}[]
        for state in states
            space = Module(); include_string(space, HEAD)
            style in ("call", "keyword", "closure", "default", "has", "invoke") && Core.eval(space, :(function pick end))
            foreach(m -> include_string(space, methods[m].second), state); include_string(space, text)
            push!(results, [replace(try Base.invokelatest(() -> Base.invokelatest(getglobal(space, Symbol("call_", c)))) catch e; string("THROWS ", typeof(e)) end, r"Main\.(var\"[^\"]*\"|anonymous)\." => "") for c in 1:length(calls)])
        end
        k += 1
        println(io, "{\"head\":", json(HEAD), ",\"calls\":", json(text), ",\"methods\":", json(last.(methods)), ",\"slots\":", json(first.(methods)), ",\"edits\":", json(edits), ",\"numbers\":", json(numbers), ",\"start\":", json(states[1]), ",\"states\":[", join(json.(states), ","), "],\"results\":[", join(json.(results), ","), "]}")
    end
end
