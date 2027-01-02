# Keywords from a value: `(; width = 3, options...)`, `draw(text; options...)` and `function draw(text; options...)`. Each run is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText", "CallComparison", "LibraryCalls")

const KEYWORDS_START = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    function hide_names(names::NamedTuple)::NamedTuple
        return names
    end
    function name_error(exception)
        if exception isa MethodError
            return "MethodError"
        elseif exception isa UndefKeywordError
            return string("UndefKeywordError ", exception.var)
        elseif exception isa TypeError
            io = IOBuffer()
            showerror(io, exception)
            return String(Base.take!(io))
        end
        return string(typeof(exception))
    end
    """

# The lists of the values below. Each one is a variable in the method with the value.
const LISTS = ["O" => "(a = 10,)", "M" => "(b = 5, a = 6, z = 7)", "E" => "(;)", "T" => "(b = \"text\", c = 1.5)", "U" => "(z = 1,)", "X" => "(a = \"x\",)", "Y" => "(z = 1, a = \"x\")"]

"A method `run_1`, `run_2` and so on for each value, which gives the text of the value or the name of its exception."
function make_runs(values)
    return join(map(enumerate(values)) do (index, value)
        lists = join("    $name = $list\n" for (name, list) in LISTS if contains(value, Regex("\\b$name\\b")))
        "function run_$index(text::String)::String\n$lists    try\n        return string($value)\n    catch exception\n        return name_error(exception)\n    end\nend\n"
    end)
end

"The values of a list whose text or exception is another one in stock Julia."
function find_value_differences(methods, values)
    differences = find_differences(KEYWORDS_START * methods * make_runs(values), ["run_$index" => "" for index in eachindex(values)])
    return [(values[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
end

"The errors of the reader in a text, each with the text of its place."
find_text_errors(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages

"The errors of the program with one method more, without the slot and the line."
find_body_errors(body, methods) = [message for (_, _, message) in find_errors(ask_about(KEYWORDS_START * methods * "function f(x::Int, o::@NamedTuple{a::Int}, u::NamedTuple)\n$body\nend\n"))]

"The values, where only the run knows the names in each list."
hide_lists(values) = [replace(value, r"\b([A-Z])\.\.\." => s"hide_names(\1)...") for value in values]

# ------------------------------------------------------------------------------------------------------------------------- a tuple with names

const NAMED_LISTS = [
    "(; O...)", "(; E...)", "(; E..., E...)", "(; O..., M...)", "(; M..., O...)", "(; M..., T...)", "(; T..., M...)", "(; b = 1, M...)", "(; M..., b = 1)", "(; b = 1, M..., c = 2)",
    "(; b = \"x\", M..., T...)", "(; O..., d = hide(3))", "(; d = hide(3), M..., a = hide(\"x\"))", "(; (a = 1, b = 2)..., O...)", "(; (; O..., b = 1)..., a = 3)", "(; O...).a", "(; M..., O...).a",
    "(; M..., O..., d = 1).d", "length((; M..., T...))", "(; O...) === O", "(; M..., a = 1) == (b = 5, a = 1, z = 7)"]

@testset "a tuple with names from lists" begin
    @test find_value_differences("", [NAMED_LISTS; hide_lists(NAMED_LISTS)]) == []
    @test find_value_differences("", ["(; hide(O)...)", "(; hide(M)..., a = 1)", "typeof((; O..., b = 2.5))"]) == []
end

# ------------------------------------------------------------------------------------------------------------- the call with keywords from a value

const CALLED_METHODS = """
    function none(x)
        return "none"
    end
    function both(x)
        return "no keywords"
    end
    function both(x::Int; a = 1)
        return string("keywords ", a)
    end
    function draw(x; a = 1, b = 2)
        return (x, a, b)
    end
    function typed(x; a::Int = 1, b::String = "b")
        return (a, b)
    end
    function needs(x; a, b = a)
        return (a, b)
    end
    function fill_up(x, y = 2; a = 3, b::Union{Int,Nothing} = nothing)
        return (x, y, a, b)
    end
    function fill_plain(x, y = 2)
        return (x, y)
    end
    function fill_plain(x::Int, y::Int; a = 3)
        return "both values"
    end
    function gather(x, items::Int...; a = 3, b = length(items))
        return (x, items, a, b)
    end
    function gather(x::String)
        return "a text"
    end
    function keep(value::T; a::T = value, b::Vector{T} = T[]) where {T}
        return (value, a, length(b))
    end
    function call_later(; action = value -> value, a = 2)
        return action(a)
    end
    struct Point
        x::Int
    end
    function Point(; x = 3)
        return Point(x)
    end
    function show_nothing(log::Vector{Int}; a = 1)
        push!(log, a)
        return
    end
    function list_shown(names::NamedTuple)
        log = Int[]
        show_nothing(log; names...)
        return log
    end
    function show_plain(log::Vector{Int})
        push!(log, 5)
        return
    end
    function list_plain(names::NamedTuple)
        log = Int[]
        try
            show_plain(log; names...)
        catch exception
            push!(log, 6)
        end
        return log
    end
    # The order of the values and of the default values.
    function note(log::Vector{String}, name::String, value)
        push!(log, name)
        return value
    end
    function note(log::Vector{String}, name::String, value::Int)
        push!(log, name)
        return value
    end
    function noted(x, log::Vector{String}; a = note(log, "da", 1), b::Int = note(log, "db", 2), c = note(log, "dc", 3))
        return (a, b, c)
    end
    function list_order(names::NamedTuple)
        log = String[]
        try
            noted(note(log, "x", 1), log; a = note(log, "a", 2), note(log, "list", names)..., b = note(log, "b", 4))
            noted(note(log, "x", 1), log; names...)
        catch exception
            push!(log, name_error(exception))
        end
        return string(log)
    end
    """

const LIST_KEYWORD_CALLS = [
    "none(1; E...)", "both(1; E...)", "both(1; O...)", "both(\"s\"; E...)", "both(hide(1); O...)", "both(hide(\"s\"); E...)", "both(hide(\"s\"); O...)", "both(hide(1); E...)", "draw(1; E...)",
    "draw(1; O...)", "draw(1; b = 3, O...)", "draw(1; O..., b = 3)", "draw(1; O..., a = 3)", "draw(1; a = 3, O...)", "draw(hide(1); O..., b = hide(\"c\"))", "typed(1; O...)", "typed(1; X..., a = 2)",
    "typed(1; (a = hide(3),)...)", "typed(1; (b = \"q\",)..., O...)", "needs(1; O...)", "needs(1; O..., b = 4)", "fill_up(1; E...)", "fill_up(1; O...)", "fill_up(1, 5; O..., b = 6)",
    "fill_up(1; O..., b = nothing)", "fill_plain(1; E...)", "fill_plain(1, 2; O...)", "gather(1; O...)", "gather(1, 2, 3; O...)", "gather(\"a\"; E...)", "gather(\"a\"; O...)",
    "gather(\"a\", 1; E...)", "gather((1, 2, 3)...; O...)", "gather((\"a\",)...; O...)", "gather((\"a\",)...; E...)", "keep(1; O...)", "keep(1; E...)", "keep(\"y\"; X..., b = [\"z\"])",
    "keep(hide(1); O...)", "call_later(; O...)", "call_later(; O..., action = value -> value + 1)", "call_later(; (action = value -> value * 2,)..., O...)", "Point(; E...).x",
    "Point(; (x = 5,)...).x", "Point(4; E...).x", "list_shown(O)", "list_shown(E)", "list_plain(O)", "list_plain(E)", "list_order(E)", "list_order((b = \"x\",))", "list_order((c = 5,))", "list_order(U)"]

# The compiler refuses these calls when it knows the names.
const REFUSED_LIST_KEYWORD_CALLS = [
    "none(1; O...)", "both(\"s\"; O...)", "draw(1; U...)", "draw(1; M...)", "typed(1; X...)", "typed(1; Y...)", "needs(1; E...)", "needs(1; U...)", "fill_up(1; U...)", "fill_plain(1; O...)",
    "fill_plain(\"a\"; O...)", "keep(1; X...)", "Point(4; O...).x"]

@testset "a call with keywords from a value" begin
    @test find_value_differences(CALLED_METHODS, LIST_KEYWORD_CALLS) == []
    @test find_value_differences(CALLED_METHODS, hide_lists([LIST_KEYWORD_CALLS; REFUSED_LIST_KEYWORD_CALLS])) == []
end

# The method of each count has other keywords. A keyword that one of them does not have is an error of the call only when it is one for each count.
const COUNTED_METHODS = """
    function by_count(x; a = 1)
        return ("one", a)
    end
    function by_count(x, y; b)
        return ("two", b)
    end
    function by_count(x::Int, y::Int, rest::Int...; c::Int = 2)
        return ("more", rest, c)
    end
    function by_count(x::String, y, z, rest...)
        return ("without keywords", rest)
    end
    """

const COUNTED_KEYWORD_CALLS = [
    "by_count(Any[1]...; a = 2)", "by_count(Any[1, \"b\"]...; a = 2)", "by_count(Any[1, 2, 3]...; a = 2)", "by_count(Any[\"a\", 2, 3]...; a = 2)", "by_count(Any[1]...; b = 2)",
    "by_count(Any[1, \"b\"]...; b = 2)", "by_count(Any[1, 2, 3]...; b = 2)", "by_count(Any[1, 2, 3]...; c = 3)", "by_count(Any[1, 2, 3]...; c = hide(\"x\"))", "by_count(Any[1, \"b\"]...)", "by_count(Any[1]...)",
    "by_count(Any[1, 2]...)", "by_count(Any[\"a\", 2, 3, 4]...)", "by_count(Any[\"a\", 2, 3, 4]...; O...)", "by_count(Any[1]...; O...)", "by_count(Any[1, 2, 3]...; O...)",
    "by_count(Any[]...; a = 2)", "by_count(Int[1, 2, 3]...; a = 2)", "by_count(Int[1]...; a = 2)", "by_count(Int[1, 2]...; c = 4)"]

# The method for one count needs a keyword, and the call gives none. Only a list with this count throws for it, also when a method for each count can fit.
const NEEDED_KEYWORD_METHODS = """
    struct Color{T}
        red::T
        green::T
    end
    function Color{Int}(red, green = 1)
        return Color(red, green)
    end
    function Color{Int}(args...; options...)
        return Color(args...; options...)
    end
    function Color(; red, green = 1)
        return Color(red, green)
    end
    function Color{Int}(; red, green = 1)
        return Color(red, green)
    end
    function make_color(values)
        color = Color{Int}(values...)
        return (color.red, color.green)
    end
    function pick_count(red, green = 1)
        return (red, green)
    end
    function pick_count(; red, green = 1)
        return ("keywords", red, green)
    end
    function pick_rest(red, green; size)
        return ("two", red, green, size)
    end
    function pick_rest(items...)
        return ("all", items)
    end
    """

const NEEDED_KEYWORD_CALLS = [
    "make_color([1, 2])", "make_color([3])", "make_color(Int[])", "make_color([1, 2, 3])", "make_color(Any[1, 2])", "make_color(Any[])", "pick_count([1, 2]...)", "pick_count([1]...)", "pick_count(Int[]...)",
    "pick_count([1, 2, 3]...)", "pick_count(Any[1, \"b\"]...)", "pick_count(Any[]...)", "pick_count(Any[1, 2, 3]...)", "pick_count(Any[]...; red = 5)", "pick_rest([1, 2]...)", "pick_rest([1]...)",
    "pick_rest(Int[]...)", "pick_rest(Any[1, 2, 3]...)", "pick_rest(Any[1, 2]...)", "pick_rest(Any[1, 2]...; size = 3)"]

@testset "a call with a list whose method needs a keyword for one count" begin
    @test find_value_differences(NEEDED_KEYWORD_METHODS, NEEDED_KEYWORD_CALLS) == []
    methods = replace(NEEDED_KEYWORD_METHODS, "values..." => "(2 * value for value in values)...")
    values = ["string(make_color($list))" for list in ("[1, 2]", "[3]", "Int[]", "[1, 2, 3]", "Any[1, 2]", "Any[]")]
    @test find_call_differences(methods, values; library = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")) == []
end

@testset "a call whose methods have other keywords for each count" begin
    @test find_value_differences(COUNTED_METHODS, [COUNTED_KEYWORD_CALLS; hide_lists([filter(contains("O..."), COUNTED_KEYWORD_CALLS); "by_count(Any[1]...; O..., b = 2)"])]) == []
    find_count_errors(body) = [message for (_, _, message) in find_errors(ask_about(KEYWORDS_START * COUNTED_METHODS * "function f(items::Vector{Any})\n    return $body\nend\n"))]
    @test find_count_errors("by_count(items...; d = 2)") == ["by_count(Any) has no keyword d"]
    @test find_count_errors("by_count(items...; c = \"x\")") == ["by_count(Any) has no keyword c"]
end

# One method of each function has the keyword. The other one has none, and it has a default value or takes each number of values, so no call with a keyword selects it.
const BARE_METHODS = """
    function with_default(x::Int, others...; k = 1)
        return ("numbers", k, others)
    end
    function with_default(x::String = "a")
        return "a text"
    end
    function with_rest(x::Int, others...; k = 1)
        return ("numbers", k, others)
    end
    function with_rest(texts::String...)
        return ("texts", texts)
    end
    function with_count(x::Int, y::Int; k = 1)
        return ("two numbers", k)
    end
    function with_count(x::String = "a")
        return "a text"
    end
    function with_two(x::Int, others...; k::Int = 1)
        return ("numbers", k, others)
    end
    function with_two(x::String, y = 1)
        return ("a text", y)
    end
    function with_other(x::Int, others...; k = 1)
        return ("numbers", k, others)
    end
    function with_other(x::String = "a"; z = 1)
        return ("a text", z)
    end
    """

@testset "a call with a list and a keyword that a method of default values does not have" begin
    calls = ["$name($values$keywords)" for name in ("with_default", "with_rest", "with_count", "with_two", "with_other")
             for values in ("Int[1, 2]...", "Any[1, 2]...", "Any[]...", "Any[\"a\"]...", "Any[\"a\", \"b\"]...", "hide((1, 2))...")
             for keywords in ("", "; k = 7", "; k = hide(7)", "; k = hide(\"x\")", "; hide((k = 7,))...")]
    @test find_value_differences(BARE_METHODS, calls) == []
end

# Lists of values whose count only the run knows, with a list of keywords.
const OPEN_KEYWORD_CALLS = [
    "both(Any[1]...; O...)", "both(Any[1]...; E...)", "both(Any[\"s\"]...; O...)", "both(Any[\"s\"]...; E...)", "none(Any[1]...; E...)", "draw(Any[1]...; O...)", "gather(Any[1, 2, 3]...; O...)",
    "gather(Any[1, 2, 3]...; E...)", "gather(Any[\"a\"]...; E...)", "gather(Any[\"a\"]...; O...)", "gather(Any[\"a\", 1]...; O..., b = 3)", "gather(Any[1, \"a\"]...; O...)",
    "fill_up(Any[1]...; O...)", "fill_up(Any[1, 2]...; O...)", "fill_up(Any[1, 2, 3]...; O...)", "needs(Any[1]...; O...)"]

# The compiler refuses these calls when it knows the names.
const REFUSED_OPEN_KEYWORD_CALLS = [
    "none(Any[1]...; O...)", "draw(Any[1]...; M...)", "needs(Any[1]...; E...)"]

@testset "a call with a list of values and a list of keywords" begin
    @test find_value_differences(CALLED_METHODS, OPEN_KEYWORD_CALLS) == []
    @test find_value_differences(CALLED_METHODS, hide_lists([OPEN_KEYWORD_CALLS; REFUSED_OPEN_KEYWORD_CALLS])) == []
end

const KEYWORD_LIST_ERRORS = [
    "return draw(1; o..., j = 1)" => ["draw(Any) has no keyword j"],
    "return typed(1; (a = \"x\",)...)" => ["the keyword a of typed(Any) needs Int, the call gives String"],
    "return needs(1; (b = 1,)...)" => ["needs(Any) needs the keyword a"],
    "return none(1; o...)" => ["none(Any) has no keyword a"],
    "return draw(1; x...)" => ["`...` behind a `;` needs a tuple with names or a list of pairs, x gives Int"],
    "return (; x...)" => ["`...` behind a `;` needs a tuple with names or a list of pairs, x gives Int"]]

@testset "the errors of a call with keywords from a value" begin
    @test [body => found for (body, expected) in KEYWORD_LIST_ERRORS for found in [find_body_errors(body, CALLED_METHODS)] if found != expected] == []
    @test find_text_errors("function f(names::NamedTuple)\n    return length(\"a\"; names...)\nend\n") == ["`names...`: the call of `length` with keywords from a value is not in the language yet; write each keyword"]
end

# ----------------------------------------------------------------------------------------------------------- a method that takes each other keyword

const OTHER_KEYWORD_METHODS = """
    function count_others(x; options...)
        return length(options)
    end
    function keep_others(x; a = 1, options...)
        return (a, (; options...))
    end
    function keep_typed(x; a::Int = 1, b = a, options...)
        return (a, b, (; options...))
    end
    function keep_needed(; name, options...)
        return (name, (; options...))
    end
    function keep_named(x; options...)
        return (; c = 1, options..., d = 2)
    end
    function pass(x; options...)
        return keep_others(x; options...)
    end
    function pass_with(x; b = 2, options...)
        return keep_others(x; z = 0, options..., b)
    end
    function pass_all(items...; options...)
        return choose(items...; options...)
    end
    function choose(x)
        return "no keywords"
    end
    function choose(x, y; a = 1)
        return ("two", a)
    end
    function choose(x::Int; options...)
        return ("a number", (; options...))
    end
    function choose(items...; a = 2, options...)
        return ("all", items, a, (; options...))
    end
    function later(x; options...)
        return call_now(() -> keep_others(x; options...))
    end
    function call_now(action)
        return action()
    end
    function fill_up(x, y = 2; options...)
        return (x, y, (; options...))
    end
    function keep(value::T; a::T = value, options...) where {T}
        return (value, a, (; options...))
    end
    function call_action(; action, options...)
        return (action(1), length(options))
    end
    function pass_action(; options...)
        return call_action(; options...)
    end
    # A constructor gives its keywords to the next one, as those of `SyntaxLeaf` in the editor.
    struct Leaf
        open::Union{String,Nothing}
        value::Any
        size::Int
    end
    function Leaf(; open = nothing, value, size = 12)
        return Leaf(open, value, size)
    end
    function Leaf(value; open = nothing, options...)
        return Leaf(; open = read_open(open), value, options...)
    end
    function Leaf(value::String; options...)
        return Leaf((value, 1); options...)
    end
    function read_open(open)
        if open isa String && open != ""
            return open
        end
        return nothing
    end
    function show_leaf(leaf::Leaf)
        return string(leaf.open, " ", leaf.value, " ", leaf.size)
    end
    """

const OTHER_KEYWORD_CALLS = [
    "count_others(1)", "count_others(1; a = 1)", "count_others(1; options = 1, a = 1)", "count_others(1; M...)", "count_others(1; E...)", "count_others(hide(1); M..., q = 1)", "keep_others(1)",
    "keep_others(1; a = 2)", "keep_others(1; z = 1)", "keep_others(1; z = 1, a = 2, y = 3)", "keep_others(1; O...)", "keep_others(1; M...)", "keep_others(1; M..., z = 9)",
    "keep_others(1; options = 3)", "keep_others(1; z = hide(\"q\"))", "keep_others(1; a = (1, 2), c = [1])", "keep_typed(1; c = 3)", "keep_typed(1; M...)", "keep_typed(1; a = hide(\"x\"), c = 3)",
    "keep_typed(1; T..., a = hide(\"x\"))", "keep_needed(; name = 1)", "keep_needed(; name = 1, a = 2)", "keep_needed(; O..., name = \"n\")", "keep_named(1)", "keep_named(1; c = 3)",
    "keep_named(1; T...)", "pass(1)", "pass(1; a = 3)", "pass(1; M...)", "pass_with(1)", "pass_with(1; b = 4)", "pass_with(1; z = 5, y = 6)", "pass_with(1; M...)", "pass_all(1)", "pass_all(\"s\")",
    "pass_all(1; O...)", "pass_all(\"s\"; O...)", "pass_all(\"s\"; q = 1)", "pass_all(1, 2)", "pass_all(1, 2; O...)", "pass_all(1, 2; q = 1)", "pass_all(1, 2, 3; M...)", "pass_all(; O...)",
    "pass_all()", "choose(\"s\"; E...)", "choose(\"s\"; O...)", "choose(1; E...)", "choose(1; O...)", "later(1)", "later(1; M...)", "fill_up(1)", "fill_up(1; O...)", "fill_up(1, 3; q = 2)",
    "keep(1; q = 2)", "keep(1; O..., q = 3)", "call_action(; action = x -> x + 1)", "call_action(; action = x -> x + 1, other = x -> x)", "pass_action(; action = x -> x + 1, other = x -> x, O...)",
    "show_leaf(Leaf(\"a\"))", "show_leaf(Leaf(\"a\"; size = 3))", "show_leaf(Leaf(\"a\"; open = \"(\"))", "show_leaf(Leaf(\"a\"; open = \"\", E...))", "show_leaf(Leaf(hide(\"a\"); size = 3))", "show_leaf(Leaf(5; size = 3))",
    "show_leaf(Leaf(; value = 5))", "show_leaf(Leaf(\"a\"; O...))", "show_leaf(Leaf(\"a\"; size = \"b\"))",
    # The value of a keyword is a tuple with names, and only the run knows the type of one of its parts.
    "pass(1; w = (p = \"a\", q = hide(3)), M...)", "pass(1; w = (q = hide(nothing),), v = hide(\"z\"), O...)", "later(1; w = (q = hide([1]),), M...)", "fill_up(1; w = (q = hide(1.5),), T...)"]

# The compiler refuses these calls when it knows the names.
const REFUSED_OTHER_KEYWORD_CALLS = [
    "keep_needed(; O...)", "keep(\"a\"; O...)"]

@testset "a method that takes each other keyword" begin
    @test find_value_differences(OTHER_KEYWORD_METHODS, OTHER_KEYWORD_CALLS) == []
    @test find_value_differences(OTHER_KEYWORD_METHODS, hide_lists([filter(contains("..."), OTHER_KEYWORD_CALLS); REFUSED_OTHER_KEYWORD_CALLS])) == []
end

# The value of `options` is the `Base.Pairs` of the keywords.
const KEYWORD_PAIRS_METHODS = """
    function find_size(; options...)
        return haskey(options, :size) ? options[:size] : length(options)
    end
    function list_keywords(x; a = 1, options...)
        found = []
        for (name, value) in options
            push!(found, (name, value))
        end
        return (found, [name for name in keys(options)], values(options), isempty(options), get(options, :b, 0))
    end
    function give_keywords(; options...)
        return options
    end
    function keep_keywords(; options...)
        return (; options)
    end
    function pass_keywords(; options...)
        return find_width(; options, options...)
    end
    function find_width(; options, width = 0)
        return (width, options[:width], options == pairs((; width)))
    end
    function find_later(; options...)
        find = name -> get(options, name, nothing)
        return (find(:a), find(:b), map(options -> options + 1, [1, 2]), [options for options in 1:2])
    end
    function use_closure(action)
        return action(; a = 1, b = "two")
    end
    function pass_in_order(; options...)
        return string(options..., "!")
    end
    """

@testset "the other keywords as a value" begin
    values = ["find_size()", "find_size(; size = 3)", "find_size(; a = 3, b = 4)", "list_keywords(1)[1]", "list_keywords(1)[3]", "list_keywords(1)[4]", "list_keywords(1)[5]", "list_keywords(1; b = 2)", "list_keywords(1; a = 3)[1]", "list_keywords(1; a = 3)[4]", "list_keywords(1; c = \"c\", a = 3, b = 2.5)", "give_keywords(; a = 1, b = 2) isa AbstractDict{Symbol,Int}",
              "give_keywords(; a = 1, b = 2)[:b]", "give_keywords(; a = 1)[:b]", "length(give_keywords())", "string(give_keywords(; a = 1))", "keep_keywords(; a = 1).options[:a]", "pass_keywords(; width = 4)",
              "find_later(; b = 3)", "use_closure((; options...) -> sum(length(string(name, value)) for (name, value) in options))", "pass_in_order(; a = 1, b = 2)", "pass_in_order()"]
    @test find_call_differences(KEYWORD_PAIRS_METHODS, ["string($value)" for value in values]; library = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")) == []
end

const KEPT_KEYWORDS = "`options`: options has the other keywords of the call and keeps them, so give the new value another name"

@testset "the errors of a method that takes each other keyword" begin
    for statement in ["options = 1", "options = (; options...)", "options, place = (1, 2)", "find = () -> (options = 1; 2)"]
        @test find_text_errors("function f(x; options...)\n    $statement\n    return 1\nend\n") == [KEPT_KEYWORDS]
    end
    @test find_text_errors("function f(x; options..., a = 1)\n    return 1\nend\n") == ["`options...`: a keyword with `...` takes each other keyword of a call, so write it as the last one"]
end

# ----------------------------------------------------------------------------------------------------------- a new keyword compiles no caller

@testset "a new keyword changes no caller with a list" begin
    program = """
        function draw(x; a = 1)
            return (x, a)
        end
        function call_open(names::NamedTuple)
            return draw(1; names...)
        end
        function call_known(x::Int)
            names = (a = x,)
            return draw(1; names...)
        end
        """
    function find_code(text)
        compiler = ask_about(text)
        return [get_answer(compiler, Compiler.ASK_FUNCTION, slot) for slot in ("call_open(NamedTuple)", "call_known(Int)")]
    end
    @test find_code(program) == find_code(replace(program, "a = 1)" => "a = 1, b = 2)"))
end

# ------------------------------------------------------------------------------------------------------------- a keyword without a `;` before it

const NAMED_METHODS = """
    const width = 3
    struct Item
        width::Int
    end
    function Item(; width::Int = 1)::Item
        return Item(width)
    end
    function get_width(numbers::Int...; width::Int = 1, length::Int = 1)::Int
        return width * length + 100 * count_values(numbers...)
    end
    function count_values(numbers::Int...)::Int
        return length(numbers)
    end
    function apply(action::Function, number::Int)::Int
        return action(number)
    end
    """

@testset "the name of a keyword is no variable of the function" begin
    values = ["get_width(width = width)", "get_width(width = 4) + width", "width + get_width(width = 4)", "get_width(length = 4) + length([1, 2])", "length([1, 2]) + get_width(length = 4)",
              "get_width(width = width, length = width)", "get_width(width = get_width(width = width) + 1) + width", "get_width(7, width = width) + width", "get_width((1, 2)..., width = width) + width",
              "Item(width = width).width", "Item(width = 4).width + width", "(width = width,).width + width", "(width = 4, length = width).width + width",
              "apply(number -> get_width(width = width) + number, 2)", "apply(width -> get_width(width = width), 5) + width", "get_width(; width = width) + width"]
    @test find_value_differences(NAMED_METHODS, values) == []
end
