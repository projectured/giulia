# Random bodies of functions that call the library and the language with collections and texts of many types. Stock Julia runs the same bodies, and `compare_bodies` of `LibraryCalls` compares
# the texts that they give, also of an exception.

const COLLECTION_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl", "eachsplit.gl", "pattern.gl", "match.gl", "replacement.gl", "missing.gl", "flags.gl", "matrix.gl")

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

    function write_keys(io, names...)
        for name in names
            print(io, name, "=", get(io, name, "none"), haskey(io, name) ? " " : "? ")
        end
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

const ZIP_USES = ["collect(items)", "isempty(items)", "first(items)", "last(items)", "length(items)", "string(items)", "eltype(items)", "[items...]", "Tuple(items)", "map(pair -> pair[2], items)", "length(Dict(items))",
                  "[(other, item) for (item, other) in items]", "collect(enumerate(items))", "[(count, pair) for (count, pair) in enumerate(items)]", "any(pair -> pair[1] == pair[2], items)",
                  "count(pair -> pair[1] isa Int, items)", "(1, 1) in items", "collect(pair for pair in items if pair[1] != 2)"]

"""
A use of `zip(…)` with two or three collections as a value. An empty list of another type than an array, and one that a closure makes, get another type than in Julia. So does a list of open items,
when one of the collections is no array. The text of the exception of `last` has the name of the type, which is `Base.Iterators.Zip` in Julia.
"""
function make_zip_body(random)
    items, use = [draw_collection(random, LISTS) for _ in 1:rand(random, [2, 2, 2, 3])], rand(random, ZIP_USES)
    is_limit = contains(use, "eltype") && any(contains(r"^\(\d|\(\(\d"), items) || any(in(EMPTY_LISTS), items) && contains(use, r"collect|map|\[") || any(contains(r"Any\[|Union\{"), items) && (contains(use, "enumerate") || contains(use, "collect") && any(contains(r"^(open_value\()?[(\"S]"), items)) ||
               any(in(EMPTY_LISTS), items) && use == "last(items)" || contains(use, "Dict") && length(items) == 3
    is_limit && return make_zip_body(random)
    return write_value_body("items = zip($(join(items, ", ")))", use)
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

const PART_TEXTS = ["1", "2", "3", "\"x\"", "\"é\"", "2.5", "nothing", "true"]

"Names in names, such as `(a, (b, _))`, and `count` values of this form. A name can stand there two times, when its two values have open types."
function draw_names(random, count, names, can_repeat, depth = 1)
    texts, values = String[], [String[] for _ in 1:count]
    for _ in 1:rand(random, 1:3)
        if depth < 4 && rand(random) < 0.4
            text, inner = draw_names(random, count, names, can_repeat, depth + 1)
            foreach(push!, values, inner)
        else
            text = rand(random) < 0.15 ? "_" : can_repeat && !isempty(names) && rand(random) < 0.1 ? rand(random, names) : string('a' + length(unique(names)))
            text == "_" || push!(names, text)
            part = rand(random, PART_TEXTS)
            foreach(list -> push!(list, rand(random) < 0.7 ? part : rand(random, PART_TEXTS)), values)
        end
        push!(texts, text)
    end
    write_tuple(parts) = "($(join(parts, ", "))$(length(parts) == 1 ? "," : ""))"
    return write_tuple(texts), write_tuple.(values)
end

"A tuple of names with another one in it: in a loop, a list, a rule, an argument of a closure, and before a `=`. The variables around a loop have the same names."
function make_names_body(random)
    form = rand(random, ["for", "enumerate", "zip", "list", "rule", "closure", "do", "=", "text", "local"])
    is_open, names = rand(random, Bool), String[]
    tuple, values = draw_names(random, 3, names, is_open && form in ["for", "enumerate", "zip", "list", "="])
    isempty(names) && return make_names_body(random)
    use = "($(join(unique(names), ", ")),)"
    items = "[$(join(values, ", "))]"
    items = is_open ? "Any$items" : items
    value = is_open ? "open_value($(values[1]))" : values[1]
    outer = "$(names[1]) = 100"
    form == "for" && return write_value_body(outer, "all = Any[]", "for $tuple in $items\n    push!(all, $use)\nend", "($(names[1]), all)")
    form == "enumerate" && return write_value_body(outer, "all = Any[]", "for (place, $tuple) in enumerate($items)\n    push!(all, (place, $use))\nend", "($(names[1]), all)")
    form == "zip" && return write_value_body("all = Any[]", "for ($tuple, place) in zip($items, [4, 5])\n    push!(all, (place, $use))\nend", "all")
    form == "list" && return write_value_body(outer, "all = Any[$use for $tuple in $items if $(names[1]) != 1]", "($(names[1]), all)")
    form == "rule" && return write_value_body("join(string($(join(unique(names), ", "))) for $tuple in $items)")
    form == "closure" && return write_value_body("take = ($tuple,) -> $use", "(take($(values[1])), take(open_value($(values[2]))))")
    form == "do" && return write_value_body("all = Any[]", "foreach($items) do $tuple\n    push!(all, $use)\n    return nothing\nend", "all")
    form == "text" && !endswith(values[1], ",)") && return write_value_body("$tuple = $(chopsuffix(chopprefix(values[1], "("), ")"))", use)
    return write_value_body((form == "local" ? "local " : "") * "$tuple = $value", use)
end

const PATTERN_TEXTS = ["r\"a\"", "r\"[a-c]+\"", "r\"(\\w)(\\d)?\"", "r\"É|b\"i", "r\"\\s+\"", "r\"^x\"m", "r\"\\\"|\\\\\\\\\"", "r\"(?<name>[a-z]+)\"", "r\"\$\"", "r\"\""]
const PATTERN_USES = ["replace(text, P => s\"<\\0>\")", "replace(text, P => \"-\"; count = 1)", "String[found.match for found in eachmatch(P, text)]", "split(text, P)", "occursin(P, text)", "P", "P == Q",
                      "match(P, text)", "P.pattern", "replace(text, P => s\"\\\\\\\"\", Q => s\"\")", "\"\$(P) \$(occursin(P, text))\"", "[occursin(p, text) for p in [P, Q]]"]

"The literals of a pattern and of the text of a change."
function make_pattern_body(random)
    use = replace(rand(random, PATTERN_USES), r"\bP\b" => "($(rand(random, PATTERN_TEXTS)))", r"\bQ\b" => rand(random, PATTERN_TEXTS))
    return write_value_body("text = $(rand(random, ["\"abc a1\"", "\"é B\\nx\"", "\"\"", "\"say \\\"a\\\" \\\\b\""]))", use)
end

"A text or a character with an exponent."
make_repeated_body(random) = write_value_body("$(rand(random, ["\"ab\"", "' '", "'é'", "\"\"", "SubString(\"abcd\", 2, 3)", "open_value(\"ab\")"]))^$(rand(random, ["0", "1", "3", "(ncodeunits(\"\") - 1)", "open_value(2)", "open_value(-1)", "UInt8(2)"]))")

const KEYS = ["1", "2", "\"a\"", "\"b\"", ":a", ":b", "nothing", "(1, 2)"]
const VALUES = ["1", "2.5", "\"x\"", ":d", "nothing", "[1]", "[\"x\"]", "true", "UInt8(3)"]

"A dictionary with entries of the same or of different types. The order of its entries is another one in Julia, so the body sorts their texts."
function make_dictionary_body(random)
    keys, values = rand(random, [KEYS[1:2], KEYS[3:4], KEYS[5:6], KEYS]), rand(random, [VALUES[1:1], VALUES[1:2], VALUES[6:7], VALUES])
    entries = ["$(rand(random, keys)) => $(rand(random, values))" for _ in 1:rand(random, 1:5)]
    return write_value_body("entries = Dict($(join((rand(random) < 0.8 ? entry : "open_value($entry)::Pair" for entry in entries), ", ")))",
                            "(length(entries), $(rand(random, ["string(typeof(entries))", "sort([string(entry) for entry in entries])", "string(get(entries, $(rand(random, keys)), 0))"])))")
end

const TUPLES = ["(1, 2)", "(1, \"a\", 2.5)", "(a = 1, b = 2)", "(a = 1, b = \"x\")", "(1 => 2)"]

"A set with the items of a collection, and `in` with one value."
function make_set_body(random)
    items = draw_collection(random, [LISTS; OTHER_COLLECTIONS; TUPLES])
    rand(random, Bool) && return write_value_body("items = Set($items)", "(length(items), string(typeof(items)), sort(String[string(item) for item in items]))")
    others = draw_collection(random, setdiff(LISTS[1:17], EMPTY_LISTS))
    return write_value_body("test = in($items)", rand(random, ["any(test, $others)", "count(test, $others)", "findfirst(test, collect($others))", "Bool[test(item) for item in $others if test(item) || item == 1]", "(test(1), test(\"a\"))",
                                                              "count(!in($items), $others)", "filter(test, collect($others))"]))
end

const CONTEXTS = ["nothing", ":a => 1", ":b => \"x\"", "(:a => 1, :b => nothing)", "(:a => 1, :a => 2)", "()", "IOContext(IOBuffer(), :a => 3)", "(:c => [1],)"]

"The text of a function with a `context`."
make_context_body(random) = write_value_body("sprint(write_keys, $(join(rand(random, [":a", ":b", ":c"], rand(random, 1:3)), ", ")); context = $(rand(random, CONTEXTS)))")

const PRODUCT_USES = ["[item for item in items]", "length(items)", "size(items)", "isempty(items)", "first(items)", "last(items)", "count(item -> item[1] isa Int, items)", "join(items, \"-\")", "[string(item) for item in items if item[1] != 1]",
                      "[(count, item) for (count, item) in enumerate(items)]", "foldl((text, item) -> string(text, item), items; init = \"\")"]

"The choices of one item of each collection. In Julia, an array from a rule over them has a dimension for each collection, but not when the rule has an `if`."
function make_product_body(random)
    items, use = [draw_collection(random, LISTS) for _ in 1:rand(random, 0:4)], rand(random, PRODUCT_USES)
    is_limit = any(in(EMPTY_LISTS), items) && contains(use, r"first|last|\[") || isempty(items) && contains(use, "item[1]")
    is_limit && return make_product_body(random)
    use = startswith(use, "[") && !contains(use, " if ") ? "[$(use[2:end-1]) if true]" : use
    return write_value_body("items = product($(join(items, ", ")))", use)
end

const PAIRS_USES = ["length(items)", "isempty(items)", "collect(items)", "first(items)", "string(items)", "[string(key, value) for (key, value) in items]", "collect(keys(items))", "values(items)", "items isa AbstractDict", "eltype(items)",
                    "(get(items, KEY, 0), get(() -> 7, items, KEY))", "(haskey(items, 1), haskey(items, :a), haskey(items, 7))", "any(entry -> entry[1] == 2, items)", "items == Dict(items)", "maximum(string(entry[2]) for entry in items)"]

"The items of a list, of a tuple or of a tuple with names, as the entries of a dictionary."
function make_pairs_body(random)
    items, use = draw_collection(random, [LISTS[1:17]; TUPLES[1:4]]), rand(random, PAIRS_USES)
    # The text of the entries of a list has the type of its places, which is a `LinearIndices` in Julia. A `SubArray` has other type parameters there.
    is_limit = items in EMPTY_LISTS && contains(use, r"first|maximum") || use == "string(items)" && !contains(items, "(a") || use == "values(items)" && contains(items, "view")
    is_limit && return make_pairs_body(random)
    use = replace(use, "KEY" => rand(random, contains(items, "(a") ? [":a", ":c"] : ["1", "9"]))
    return write_value_body("items = pairs($items)", use)
end

"A sort that names its way."
make_sort_body(random) = write_value_body("$(rand(random, ["sort", "sortperm"]))($(rand(random, ["[(1, 2), (0, 2), (5, 1)]", "[(3, 1), (3, 1), (2, 1)]", "Tuple{Int,Int}[]"])); by = $(rand(random, ["last", "first", "identity"])), rev = $(rand(random, Bool)), alg = MergeSort)")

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

const LATE_READERS = ["read = () -> later", "read() = later", "read = () -> (() -> later)()", "read = () -> Any[later for _ in 1:2]", "read = function ()\n    text = string(later)\n    return text\nend",
                      "read = (; value = later) -> value", "read = () -> begin\n    next = later\n    return () -> (next, later)\nend"]
const LATE_GIVERS = ["later = V", "later::Any = V", "later, other = V, 1", "if open_value(true)\n    later = V\nelse\n    later = W\nend", "other = (later = V)", "try\n    later = V\ncatch\n    later = W\nend",
                     "later = V\nchange = () -> (later = W)\nshow_value()\nchange()"]
const LATE_SCOPES = ["B", "for index in 1:2\n    B\nend", "let\n    B\nend", "try\n    B\n    error(\"end\")\ncatch\n    push!(results, 1)\nend", "if open_value(true)\n    B\nend", "foreach(1:2) do index\n    B\n    return nothing\nend",
                     "count = 0\nwhile count < 2\n    count += 1\n    B\nend"]
const LATE_VALUES = [["1", "2"], ["2.5", "0.5"], ["\"a\"", "\"b\""], ["[1, 2]", "[3]"], ["(1, \"a\")", "(2, \"b\")"], ["true", "false"], ["open_value(1)", "open_value(\"a\")"], ["open_value(nothing)", "open_value([1])"]]

"""
A closure that stands before the first value of its variable. It runs before this value, when the read throws an exception, and behind each value. The exception has another type in Julia, so the body
only notes that there was one.
"""
function make_late_body(random)
    (value, other), reader = rand(random, LATE_VALUES), rand(random, LATE_READERS)
    show_value = "push!(results, $(contains(reader, "return () ->") ? "read()()" : "read()"))"
    try_value = "try\n    $show_value\ncatch\n    push!(results, \"none\")\nend"
    giver, is_local = replace(rand(random, LATE_GIVERS), r"\bV\b" => value, r"\bW\b" => other, "show_value()" => show_value), rand(random, Bool)
    # A `try` has variables of its own, and the type of a variable stands at its `local`.
    (startswith(giver, "try") && !is_local || contains(giver, "::") && is_local) && return make_late_body(random)
    lines = [reader; rand(random, Bool) ? [try_value] : String[]; giver; show_value; rand(random, Bool) ? ["later = $other", show_value] : String[]]
    block = join(is_local ? ["local later"; lines] : lines, "\n")
    return write_value_body("results = Any[]", replace(rand(random, LATE_SCOPES), r"^( *)B$"m => SubstitutionString(replace(escape_string(block), "\\n" => "\n\\1"))), "results")
end

const VALUE_FUNCTIONS = ["string", "string", "repr", "typeof", "isbits", "ismutable"]
const TYPE_FUNCTIONS = ["nameof", "supertype", "isabstracttype", "isconcretetype", "isstructtype", "ismutabletype", "isbitstype"]
const ASKED_TYPES = ["Int", "Any", "Number", "String", "Symbol", "Nothing", "Function", "Bool", "UInt8"]
const JOINED_VALUES = ["1", "\"a b\"", ":c", "'d'", "2.5", "nothing", "(1, \"x\")", "[1, 2]", "Any[:a]", "Int", "1 => 2", "string", "true"]
const VALUE_USES = ["map(change, items)", "[change(item) for item in items]", "map(item -> open_value(change)(item), items)", "[item |> change for item in items]", "join(map(string ∘ change, items), \" \")",
                    "(writer = IOBuffer(); foreach(item -> print(writer, change(item)), items); String(take!(writer)))"]
const JOINED_USES = ["change(items...)", "change(\"<\", items..., \">\")", "open_value(change)(items...)", "change(open_value(items)...)", "string(map(change, items)...)"]
const PRINTED_USES = ["sprint(change, items[1])", "sprint(io -> change(io, items...))", "sprint(io -> change(io, \"<\", open_value(items)..., 1))", "sprint(io -> foreach(item -> change(io, item), items))"]

"A function of the language as a value, which the compiler knows or not, and a call of `string`, `print` and `println` with a list."
function make_function_body(random)
    form = rand(random, 1:4)
    draw_list(values) = string(rand(random, ["Any[", "["]), join(rand(random, values, rand(random, 1:4)), ", "), "]")
    functions, items, uses = form == 1 ? (VALUE_FUNCTIONS, draw_list(JOINED_VALUES), VALUE_USES) : form == 2 ? (TYPE_FUNCTIONS, draw_list(ASKED_TYPES), VALUE_USES) :
                             form == 3 ? (["string"], draw_list(JOINED_VALUES), JOINED_USES) : (["print", "println"], draw_list(JOINED_VALUES), PRINTED_USES)
    change = rand(random, functions)
    return write_value_body("items = $items", "change = $(rand(random, Bool) ? change : "open_value($change)")", rand(random, uses))
end

const ARRAY_TYPES = ["Vector{Int}", "Vector{Any}", "Vector{Float64}", "Vector{String}", "Vector{Union{Nothing,Int}}", "Vector"]
const ARRAY_VALUES = [["[1, 2]"], ["Any[3, 4]"], ["[1.0, 2.5]"], ["Int[]"], ["Any[]"], ["1:3"], ["[\"a\"]"], ["Any[1, \"a\"]"], ["Union{Nothing,Int}[nothing, 1]"], ["view([1, 2, 3], 2:3)"], String[]]
# Only some types take these values, or none.
const OTHER_VALUES = [["nothing", "2"], ["missing", "1"], ["nothing", "0"], ["nothing", "(-1)"], ["7"], ["\"ab\""], ["[1]", "2"], [":a"], ["2", "nothing"]]
const ARRAY_USES = ["made", "typeof(made)", "(push!(made, first(made)); made)", "append!(made, made)", "[made, made]", "length(made)", "join(map(typeof, made), \" \")"]

"""
A call of an array type such as `Vector{Int}(items)`, by its name or as a value that the compiler does not know. Behind the first line of a `MethodError`, stock Julia names the methods that it has.
"""
function make_vector_body(random)
    type, is_open, use = rand(random, ARRAY_TYPES), rand(random, Bool), rand(random, ARRAY_USES)
    values = rand(random, is_open ? [ARRAY_VALUES; OTHER_VALUES] : ARRAY_VALUES)
    given = join(is_open ? ["open_value($value)" for value in values] : values, ", ")
    forms = ["$type($given)", "open_value($type)($given)"]
    length(values) == 1 && push!(forms, "map($type, [$given])[1]")
    push!(forms, isempty(values) ? "open_value($type)[]" : "$type(($given,)...)")
    # `Vector` without braces has no method with two values, so the edit refuses a call that names it, and only a run that takes the type from a value gives the `MethodError`.
    type == "Vector" && length(values) == 2 && (forms = ["open_value($type)($given)"])
    lines = ["made = $(rand(random, forms))", "result = $use", "return string(typeof(result), \" \", repr(result))"]
    return "try\n    $(join(lines, "\n    "))\ncatch exception\n    return String(first(split(sprint(showerror, exception), '\\n')))\nend"
end

const BODY_MAKERS = [make_parse_body, make_enumerate_body, make_zip_body, make_map_body, make_names_body, make_names_body, make_pattern_body, make_repeated_body, make_dictionary_body, make_set_body, make_context_body,
                     make_product_body, make_pairs_body, make_sort_body, make_order_body, make_late_body, make_function_body, make_vector_body]

"The functions that stock Julia has only in the module `Base.Iterators`."
const ITERATOR_FUNCTIONS = (functions = Module(:IteratorFunctions); Core.eval(functions, :(const product = Base.Iterators.product)); functions)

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
    program, calls = BODY_FUNCTIONS * write_runs(bodies), ["run_$index" => "" for index in eachindex(bodies)]
    differences = find_differences(program, calls; known_text = COLLECTION_LIBRARY, known = ITERATOR_FUNCTIONS, is_direct = true)
    differences = [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
    filter!(difference -> !is_missing_form(difference...), differences)
    for (body, expected, result) in first(differences, 3)
        println("$body gives $(repr(result.text)) in Giulia, and $(repr(expected[2])) in Julia")
    end
    return (; bodies = length(bodies), different = length(differences))
end
