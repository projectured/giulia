# Random bodies of functions that call the library and the language with collections and texts of many types. Stock Julia runs the same bodies, and `compare_bodies` of `LibraryCalls` compares
# the texts that they give, also of an exception.

const COLLECTION_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl", "eachsplit.gl", "missing.gl", "flags.gl", "matrix.gl")

"The functions that the bodies call."
const BODY_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end

    function describe_item(item)::String
        return string("<", item, ">")
    end

    function describe_items(first, second)::String
        return string(first, "/", second)
    end

    function make_matrix(columns::Int)::Matrix{Int}
        items = Matrix{Int}(undef, 2, columns)
        for index in 1:length(items)
            items[index] = index
        end
        return items
    end

    """

const NUMBER_PIECES = ["1", "22", "-3", "+7", "0", "0x1f", "0b11", "9223372036854775807", "9223372036854775808", "300", "1.5", "-0.25", "1e3", "1e999", "true", "false", "inf", "x", "é", "-", " ", ""]

"A `parse` or a `tryparse` of a text of the type `String` or `SubString{String}`, which is known to the compiler or not."
function make_parse_body(random)
    text = join(rand(random, NUMBER_PIECES, rand(random, 1:3)), rand(random, ["", " "]))
    first = rand(random, collect(eachindex(text * " ")))
    last = rand(random, [prevind(text, first); collect(eachindex(text))])
    part = rand(random, [repr(text), "SubString($(repr(text)), $first, $last)", "strip($(repr(text)))", "split($(repr(text)), ' ')[end]"])
    type = rand(random, ["Int", "UInt8", "Int32", "Float64", "Bool"])
    value = rand(random, [part, "open_value($part)::AbstractString"])
    return "return repr($(rand(random, ["parse", "tryparse"]))($type, $value))"
end

const LISTS = ["[3, 1, 2]", "Int[]", "[]", "[1, 2.5]", "[\"a\", \"bc\", \"d\"]", "Any[1, \"a\", nothing]", "Union{Nothing,Int}[1, nothing]", "Any[1, 2]", "[(1, 2), (3, 4)]", "[true, false]", "[[1], Int[]]",
               "1:3", "2:1", "3:-1:1", "view([4, 5, 6], 2:3)", "(1, 2)", "(1, \"a\", 2.5)", "\"aéb\"", "\"\"", "SubString(\"abcd\", 2, 3)"]
# These have no `length`, or a text with other names than in Julia. A set and a dictionary have one item, because their order is another one in Julia.
const EMPTY_LISTS = ["Int[]", "[]", "2:1", "\"\""]
const OTHER_COLLECTIONS = ["Set([5])", "Dict(1 => \"a\")", "keys(Dict(2 => 3))", "values(Dict(2 => 3))", "(x * 2 for x in [1, 2])", "(x for x in [1, 2, 3] if x > 1)", "enumerate([\"a\", \"b\"])",
                           "enumerate(\"xy\")", "eachsplit(\"a b\", ' ')"]
const NUMBERS = ["5", "2.5", "0x03"]
# `map` over two or three collections of these gives another form than a flat list: a tuple with names, a number or an array with a shape.
const SHAPED_COLLECTIONS = ["(a = 1, b = \"x\")", "(a = 2.5, b = nothing)", "(b = 1, a = 2)", "(a = 1,)", "make_matrix(2)", "make_matrix(3)", "'a'", "'é'", NUMBERS...]

"A collection whose type is known to the compiler or not. The list that an open collection without items gives has the type that the compiler knows, which is not always the one of Julia."
draw_collection(random, collections) = (items = rand(random, collections); rand(random) < 0.7 || items in EMPTY_LISTS ? items : "open_value($items)")

"The body that gives the type and the text of a value."
write_value_body(statements...) = join([statements[1:end-1]..., "result = $(last(statements))", "return string(typeof(result), \" \", repr(result))"], '\n')

const ENUMERATE_USES = ["collect(items)", "isempty(items)", "first(items)", "eltype(items)", "[items...]", "Tuple(items)", "sum(first, items)", "count(item -> item[1] > 1, items)", "any(item -> item[2] == 1, items)",
                        "(1, 1) in items", "join(items, \"-\")", "map(item -> item[2], items)", "collect(enumerate(items))", "foldl((sum, item) -> sum + item[1], items; init = 0)", "Dict(items)[1]",
                        "collect(item for item in items if item[1] != 2)"]
const ENUMERATE_USES_OF_LISTS = ["length(items)", "last(items)", "string(items)", "isempty(items.itr)", "[item for item in items]", "[count for (count, _) in items]"]

"A use of `enumerate(…)` as a value."
function make_enumerate_body(random)
    is_list = rand(random, Bool)
    items, use = draw_collection(random, is_list ? LISTS : [LISTS; OTHER_COLLECTIONS]), rand(random, is_list ? ENUMERATE_USES_OF_LISTS : ENUMERATE_USES)
    # The library has no `eltype` of a tuple. The list of an `enumerate` over another collection than an array has the nearest type above its items, and a closure gives an empty list no type.
    is_limit = contains(use, "eltype") && contains(items, r"^\(\d|\(\(\d") || contains(use, "enumerate") && (contains(items, "Union{") || items in EMPTY_LISTS) || contains(use, "map") && items in EMPTY_LISTS
    is_limit && return make_enumerate_body(random)
    return write_value_body("items = enumerate($items)", use)
end

const CLOSURES = ["x -> x", "x -> (x, 1)", "x -> string(x)", "x -> x isa Int ? x + 1 : 0.5", "x -> x isa Int ? nothing : x", "x -> nothing", "x -> [x]", "x -> x isa Int && x > 1 ? error(string(\"no \", x)) : true"]
const PAIR_CLOSURES = ["(x, y) -> (x, y)", "(x, y) -> string(x, y)", "(x, y) -> x isa Int ? x : y", "(x, y) -> x == y"]

"""
A `map` over one, two or three collections, with a closure, a `do` or a function that has a name. The compiler knows the type of a list without items only for a function
with a name and for collections of a known type. A text needs characters as results.
"""
function make_map_body(random)
    count = rand(random, [1, 1, 1, 2, 2, 3])
    count > 1 && rand(random) < 0.4 && return make_shaped_map_body(random, count)
    items = count == 1 ? [draw_collection(random, [LISTS; OTHER_COLLECTIONS; NUMBERS; "()"])] : [draw_collection(random, LISTS) for _ in 1:count]
    is_empty = any(in(EMPTY_LISTS), items)
    is_empty && (items = [startswith(item, "open_value(") ? item[12:end-1] : item for item in items])
    if count == 1 && contains(only(items), r"^(open_value\()?(SubString\()?\"")
        change = rand(random, ["uppercase", "character -> character == 'b' ? 'é' : character", "character -> 1"])
    elseif count == 1
        change = is_empty ? "describe_item" : rand(random, ["describe_item", "describe_item", CLOSURES...])
    elseif count == 2
        change = is_empty ? "describe_items" : rand(random, ["describe_items", PAIR_CLOSURES...])
    else
        change = "(x, y, z) -> string(x, y, z)"
        is_empty && return make_map_body(random)
    end
    lists = join(items, ", ")
    parts = split(change, " -> ")
    length(parts) == 2 && rand(random) < 0.3 && return write_value_body("map($lists) do $(strip(parts[1], ['(', ')']))\n    return $(parts[2])\nend")
    return write_value_body("map($change, $lists)")
end

"A `map` over `count` collections, most of them with a shape or with names."
function make_shaped_map_body(random, count)
    is_same_form = rand(random, Bool)
    form = rand(random, [r"^\(", r"^make", r"^'", r"^[0-9]"])
    items = [draw_collection(random, is_same_form ? filter(contains(form), SHAPED_COLLECTIONS) : rand(random) < 0.8 ? SHAPED_COLLECTIONS : ["[3, 1, 2]", "[\"a\", \"bc\"]", "(1, 2)", "1:3"]) for _ in 1:count]
    change = count == 3 ? "(x, y, z) -> string(x, y, z)" : rand(random, ["describe_items", PAIR_CLOSURES...])
    return write_value_body("map($change, $(join(items, ", ")))")
end

# The lists with `missing`, or whose items have no type that a value can have.
const ORDERED_LISTS = ["[1, missing]", "[missing, 1]", "[missing]", "[missing, missing]", "Any[missing, 3, 1]", "[2.5, missing, NaN]", "[NaN, 1.5]", "[\"b\", missing, \"a\"]", "Union{Missing,Int}[2, 1]", "Union{Missing,Int}[]",
                       "Union{}[]", "[3, 1, 2]", "[2, 0.5]", "(1, missing)", "(3, 1)", "Any[0x02, -1]", "[true, missing]"]
const ORDER_USES = ["minimum(items)", "maximum(items)", "extrema(items)", "argmin(items)", "argmax(x -> x, items)", "reduce(min, items)", "reduce(max, items)", "foldl(min, items)", "reduce(min, items; init = items[end])",
                    "foldl(max, items; init = missing)", "minimum(x -> x, items)", "maximum(x -> x === 1 ? missing : x, items)", "min(items[1], items[end])", "max(items[end], items[1])", "open_value(items) == items",
                    "isequal(items, items)", "isequal(items, Union{}[])", "count(ismissing, items)", "any(x -> x === missing, items)", "isempty(items)"]
const ORDER_USES_OF_LISTS = ["sort(items)", "sort(items; rev = true)", "sortperm(items)", "issorted(items)", "[items...]", "unique(items)", "items == Union{}[]", "hash(items) == hash(Union{}[])"]

"A use of the order or the equality of the items of a list with `missing`, or of a list whose items have no type that a value can have."
function make_order_body(random)
    items = rand(random, ORDERED_LISTS)
    uses = startswith(items, "(") ? ORDER_USES : [ORDER_USES; ORDER_USES_OF_LISTS]
    return write_value_body("items = $(rand(random) < 0.7 ? items : "open_value($items)")", rand(random, uses))
end

const BODY_MAKERS = [make_parse_body, make_enumerate_body, make_map_body, make_order_body]

"Whether the run of a body ended because the library or the language does not have what stock Julia gives: an operation with the value `missing`, or an array with a shape."
function is_missing_form(body, expected, result)
    result.outcome == Giulia.stopped || return false
    contains(result.text, "over two collections with one shape") && return contains(expected[2], r"^(Matrix|Array)\{|DimensionMismatch")
    # `==` of two lists with `missing` is `false` in Julia when two other items at one place are not equal. Here, the run ends at the first `missing`.
    return contains(result.text, r"gives `missing` in Julia|^Giulia has no .* yet") && (contains(expected[2], r"missing|Missing") || contains(body, "missing") && contains(body, " == items"))
end

"""
Compare the texts that `count` random bodies give in Giulia with those of stock Julia. Return how many bodies there are, and how many of them have another text. They run in an executable: an
instance stops a call that needs a type which no code of its run names, and the items of an open collection give such types.
"""
function compare_random_collections(random, count)
    bodies = unique([rand(random, BODY_MAKERS)(random) for _ in 1:count])
    calls = ["run_$index" => "" for index in eachindex(bodies)]
    differences = find_differences(BODY_FUNCTIONS * write_runs(bodies), calls; known_text = COLLECTION_LIBRARY, is_direct = true)
    differences = [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
    filter!(difference -> !is_missing_form(difference...), differences)
    for (body, expected, result) in first(differences, 3)
        println("$body gives $(repr(result.text)) in Giulia, and $(repr(expected[2])) in Julia")
    end
    return (; bodies = length(bodies), different = length(differences))
end
