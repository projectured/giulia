# The type of a variable. A variable without a written type has a type that takes all its values, and values of two types give a warning that names the form `name::Type = value`. In this form, each value of
# the variable changes into the type, as `convert` of Julia does. Each program is compared with stock Julia.

using Random: MersenneTwister
load_helpers("CallComparison", "LanguageRun", "LanguageText", "LineCallComparison")

const VARIABLE_LIBRARY = string(join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n")

const VARIABLE_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Radius
        size::Float64
    end
    struct Box{T}
        content::T
    end
    struct Absent
    end
    function Base.convert(::Type{Radius}, value::Int)
        return Radius(value)
    end
    function Base.convert(::Type{Shape}, value::Bool)
        return Circle(7)
    end
    @noinline function hide(value)::Any
        return value
    end
    function find_sizes(size::Int)::Union{Nothing,Vector{Int}}
        if size == 0
            return nothing
        end
        return [size]
    end
    function describe(value)
        if value isa Tuple
            return string("a tuple ", value)
        end
        return string(typeof(value), " ", value)
    end
    """

const VARIABLE_TYPES = ["Any", "Shape", "Real", "Float64", "Int", "UInt8", "Bool", "Char", "String", "Radius", "Union{Nothing,Int}", "Union{Nothing,Float64}", "Union{Nothing,Shape}", "Union{Nothing,Radius}",
                        "Union{Int,String}", "Vector", "Vector{Int}", "Vector{Float64}", "Union{Nothing,Vector{Int}}", "Box", "Box{Int}", "Pair{Symbol,Int}", "Tuple{Real,Int}", "Symbol"]

# `convert(Real, 'c')` gives a `UInt32` in Julia, and the run process has no such change yet.
const VARIABLE_VALUES = ["1", "2.5", "3.0", "300", "UInt8(4)", "true", "'c'", "text", "nothing", ":name", "Circle(1)", "Square(2)", "Radius(2.5)", "[1]", "[2.5]", "find_sizes(0)", "find_sizes(2)", "Box(1)", "Box(text)",
                         ":name => 1", "(1, 2)", "(2.5, 1)"]

"The programs that give a variable of a type two values, each with a text that shows the values that the variable has. `x` is the variable, `a` and `b` are the values."
const VARIABLE_FORMS = [
    (type, a, b) -> "    x::$type = $a\n    before = describe(x)\n    x = $b\n    return string(before, \", \", describe(x))\n",
    (type, a, b) -> "    if length(text) > 1\n        x::$type = $a\n    else\n        x = $b\n    end\n    return describe(x)\n",
    (type, a, b) -> "    if length(text) > 5\n        x::$type = $a\n    else\n        x = $b\n    end\n    return describe(x)\n",
    (type, a, b) -> "    x::$type = $a\n    texts = String[]\n    for index in 1:3\n        push!(texts, describe(x))\n        if index == 2\n            x = $a\n        else\n            x = $b\n        end\n    end\n    return join_texts(texts, \", \")\n",
    (type, a, b) -> "    texts = String[]\n    for index in 1:2\n        x::$type = $a\n        push!(texts, describe(x))\n        x = $b\n        push!(texts, describe(x))\n    end\n    return join_texts(texts, \", \")\n",
    (type, a, b) -> "    x::$type = $a\n    function change()\n        x = $b\n        return nothing\n    end\n    before = describe(x)\n    change()\n    return string(before, \", \", describe(x))\n",
    (type, a, b) -> "    x::$type = $a\n    read = () -> describe(x)\n    before = read()\n    x = $b\n    return string(before, \", \", read())\n",
    (type, a, b) -> "    x::$type = $a\n    x, y = $b, 1\n    return string(describe(x), y)\n",
    (type, a, b) -> "    pair = ($b, 1)\n    x::$type = $a\n    x, y = pair\n    return string(describe(x), y)\n",
    (type, a, b) -> "    x::$type = $a\n    try\n        x = $b\n    catch\n        return string(\"kept \", describe(x))\n    end\n    return describe(x)\n",
]

"The same for an argument, which has the value `b` of the call before it gets a value with the type. `change_0` gets the number of its program."
const ARGUMENT_FORMS = [
    (type, a, b) -> "    return change_0($b, text)\nend\nfunction change_0(x, text)\n    before = describe(x)\n    x::$type = $a\n    return string(before, \", \", describe(x))\n",
    (type, a, b) -> "    return change_0($b, text)\nend\nfunction change_0(x, text)\n    if length(text) > 5\n        x::$type = $a\n    end\n    return describe(x)\n",
    (type, a, b) -> "    return change_0($b, text)\nend\nfunction change_0(x, text)\n    texts = String[]\n    for index in 1:3\n        push!(texts, describe(x))\n        x::$type = index == 2 ? x : $a\n        push!(texts, describe(x))\n        x = $b\n    end\n    return join_texts([texts; describe(x)], \", \")\n",
    (type, a, b) -> "    change = (x, y) -> begin\n        before = describe(x)\n        x::$type = $a\n        y = x\n        x = $b\n        return string(before, \", \", describe(y), \", \", describe(x))\n    end\n    return change($b, 1)\n",
    (_, a, b) -> "    return change_0($b, text)\nend\nfunction change_0(x, text)\n    before = describe(x)\n    x::Any = $a\n    read = () -> describe(x)\n    first = read()\n    x = $b\n    return string(before, \", \", first, \", \", read())\n",
    (type, a, b) -> "    return change_0(text; x = $b)\nend\nfunction change_0(text; x = 5)\n    before = describe(x)\n    x::$type = $a\n    return string(before, \", \", describe(x))\n",
]

"Random programs of the forms. With `is_open`, the compiler does not know the types of the values."
function draw_variable_programs(random, count; is_open, forms = VARIABLE_FORMS)
    return map(1:count) do _
        type = rand(random, VARIABLE_TYPES)
        values = type == "Real" ? filter(!=("'c'"), VARIABLE_VALUES) : VARIABLE_VALUES
        a, b = rand(random, values), rand(random, values)
        return is_open ? rand(random, forms)(type, "hide($a)", "hide($b)") : rand(random, forms)(type, a, b)
    end
end

"The programs whose result is not that of stock Julia, with both results, and the errors of those that the compiler refuses, each with the program."
function find_variable_differences(bodies)
    functions = ["run_$index" => replace("function run_$index(text::String)\n$(body)end\n", "change_0" => "change_$index") for (index, body) in enumerate(bodies)]
    errors = find_errors(ask_about(VARIABLE_LIBRARY * VARIABLE_PROGRAM * join(last.(functions))))
    get_body(name) = bodies[parse(Int, match(r"\d+", name).match)]
    refused = [get_body(error[1]) => error[3] for error in errors]
    kept = [(name, text) for (name, text) in functions if get_body(name) ∉ first.(refused)]
    found = find_differences(VARIABLE_PROGRAM * join(last.(kept)), [name => "ab" for (name, _) in kept]; known_text = VARIABLE_LIBRARY, time_limit = 60.0)
    return [(get_body(call[1]), expected[2], result.text) for (call, expected, result) in found], refused
end

# `VARIABLE_PROGRAMS=2000 julia --project test/runtests.jl VariableTypeTest` compares more programs.
const VARIABLE_PROGRAM_COUNT = parse(Int, get(ENV, "VARIABLE_PROGRAMS", "300"))

@testset "a variable with a written type gets the values of stock Julia" begin
    different, _ = find_variable_differences(draw_variable_programs(MersenneTwister(1), VARIABLE_PROGRAM_COUNT; is_open = true))
    @test different == []
    different, refused = find_variable_differences(draw_variable_programs(MersenneTwister(2), 3 * VARIABLE_PROGRAM_COUNT; is_open = false))
    @test different == []
    # The compiler refuses a value that Julia can not change into the type.
    @test all(contains(r"^x is .*, .* gives [^;]*$"), last.(refused))
    julia = define_in_julia(VARIABLE_PROGRAM * join("function run_$index(text::String)\n$(body)end\n" for (index, (body, _)) in enumerate(refused)))
    results = [run_in_julia(julia, "run_$index", "ab") for index in eachindex(refused)]
    @test [body for ((body, _), result) in zip(refused, results) if !(result[3] in ("MethodError", "InexactError")) && !startswith(result[2], "kept ") && !contains(body, "if length(text)")] == []
    for is_open in (true, false)
        different, refused = find_variable_differences(draw_variable_programs(MersenneTwister(3), VARIABLE_PROGRAM_COUNT; is_open, forms = ARGUMENT_FORMS))
        @test different == []
        julia = define_in_julia(VARIABLE_PROGRAM * join(replace("function run_$index(text::String)\n$(body)end\n", "change_0" => "change_$index") for (index, (body, _)) in enumerate(refused)))
        results = [run_in_julia(julia, "run_$index", "ab") for index in eachindex(refused)]
        # A value of a union is an error when one of its members has no `convert` to the type, as in the text `convert(Int, value)`.
        @test [(body, message) for ((body, message), result) in zip(refused, results) if !(result[3] in ("MethodError", "InexactError")) && !contains(body, "if length(text)") && !contains(body, "find_sizes")] == []
        @test !is_open || refused == []
    end
end

@testset "the type of a variable can name a type parameter" begin
    bodies = ["    x::T = value\n    before = describe(x)\n    x = value\n    return string(before, \", \", describe(x))\n",
              "    x::Union{Nothing,T} = nothing\n    before = describe(x)\n    x = value\n    return string(before, \", \", describe(x))\n",
              "    x::Vector{T} = T[]\n    push!(x, value)\n    return describe(x)\n",
              "    x::T = value\n    function change()\n        x = value\n        return nothing\n    end\n    change()\n    return describe(x)\n"]
    methods = join("function give_$index(box::Box{T}, value) where {T}\n$(body)end\n" for (index, body) in enumerate(bodies))
    calls = ["give_$index($box, $value)" for index in eachindex(bodies) for (box, value) in ["Box(1.5)" => "1", "Box(1)" => "2.0", "Box(Radius(1))" => "3", "Box(text)" => "text", "Box(1)" => "2.5", "Box(1)" => "text"]]
    calls = [calls; [replace(call, r"\((Box\(.*\)), (.*)\)$" => s"(hide(\1), hide(\2))") for call in calls]]
    program = VARIABLE_PROGRAM * methods * join("function run_$index(text::String)\n    return $call\nend\n" for (index, call) in enumerate(calls))
    @test find_errors(ask_about(VARIABLE_LIBRARY * program)) == []
    found = find_differences(program, ["run_$index" => "ab" for index in eachindex(calls)]; known_text = VARIABLE_LIBRARY, time_limit = 60.0)
    @test [(calls[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found] == []
end

@testset "a variable without a written type takes a value of a wider type" begin
    bodies = ["    x = [1]\n    x = find_sizes(length(text))\n    return describe(x)\n",
              "    x = find_sizes(0)\n    x = [1]\n    return describe(x)\n",
              # The compiler knows only that the first value is an array.
              "    x = [hide(1)]\n    x = find_sizes(length(text))\n    return describe(x)\n",
              "    x = [hide(1)]\n    for index in 0:3\n        if x === nothing\n            x = [hide(2.5)]\n        else\n            x = find_sizes(index)\n        end\n    end\n    return describe(x)\n",
              "    x = [hide(1)]\n    x = find_sizes(0)\n    if x === nothing\n        return \"no sizes\"\n    end\n    return describe(length(x))\n",
              "    x = Box(hide(1))\n    x = nothing\n    x = Box(2)\n    return describe(x)\n",
              "    x = nothing\n    x = 1\n    return describe(x)\n",
              # A test tells the type of the first value.
              "    size = hide(nothing)::Union{Nothing,Int}\n    if size === nothing\n        x = size\n        x = 0\n        return describe(x)\n    end\n    return describe(size)\n",
              "    size = hide(Absent())::Union{Absent,Int}\n    if size isa Absent\n        x::Union{Absent,Int} = size\n        x = 0\n        return describe(x)\n    end\n    return describe(size)\n",
              "    x = Circle(1)\n    x = hide(Square(2))::Shape\n    return describe(x)\n",
              "    x = hide(Circle(1))::Union{Nothing,Shape}\n    x = Square(2)\n    return describe(x)\n"]
    different, refused = find_variable_differences(bodies)
    @test different == []
    @test refused == []
end

"Bodies whose loop goes through `[a]` in its first pass and through `[b]` in the second one. The compiler sees the type of the second array only behind the loop, and it does not know this type."
const LATER_ITEM_FORMS = [
    (a, b) -> "    for pass in 1:2\n        for x in items\n            push!(texts, describe(x))\n        end\n        items = hide([$b])\n    end\n",
    (a, b) -> "    for pass in 1:2, x in items\n        push!(texts, describe(x))\n        items = hide([$b, $a])\n    end\n",
    (a, b) -> "    while length(texts) < 3\n        for x in items\n            read = () -> describe(x)\n            push!(texts, read())\n        end\n        items = hide(($b, $a))\n    end\n",
    (a, b) -> "    for pass in 1:2\n        append!(texts, [describe(x) for x in items])\n        items = hide([$b])\n    end\n",
    (a, b) -> "    pairs = [(1, $a)]\n    for pass in 1:2\n        for (place, x) in pairs\n            push!(texts, string(describe(place), describe(x)))\n        end\n        pairs = hide([($b, $a)])\n    end\n",
    (a, b) -> "    value = $a\n    for x in [(before = value; value = hide($b); before) for pass in 1:2]\n        push!(texts, describe(x))\n    end\n",
    (a, b) -> "    value = $a\n    for x in [(before = value; try; throw($b); catch value; end; before) for pass in 1:2]\n        push!(texts, describe(x))\n    end\n",
]

@testset "a loop variable has the type of the items, also when this type grows later in the function" begin
    random = MersenneTwister(3)
    bodies = [string("    texts = String[]\n    items = [$a]\n", form(a, b), "    return join_texts(texts, \", \")\n")
              for form in LATER_ITEM_FORMS for (a, b) in [("1", "text"); ("1", "Circle(5)"); [(rand(random, VARIABLE_VALUES), rand(random, VARIABLE_VALUES)) for _ in 1:6]]]
    # The type of an item can grow to one that the program names, and the loop can give the variable a value too.
    append!(bodies, ["    items = [Circle(1)]\n    all = \"\"\n    for pass in 1:2\n        for x in items\n            all = string(all, describe(x))\n        end\n        items = [hide(Square(2))::Shape]\n    end\n    return all\n",
                     "    items = [1]\n    all = \"\"\n    for pass in 1:2\n        for x in items\n            all = string(all, describe(x))\n            x = 5\n            all = string(all, describe(x))\n        end\n        items = hide([text])\n    end\n    return all\n"])
    different, refused = find_variable_differences(bodies)
    @test different == []
    @test refused == []
end

"The errors of a function with some lines."
find_messages(lines) = [error[3] for error in find_errors(ask_about(VARIABLE_LIBRARY * VARIABLE_PROGRAM * "function run(text::String, count::Int)\n    $(join(lines, "\n    "))\nend\n"))]

"The warnings of this function."
find_mixed_warnings(lines) = read_function(ask_about(VARIABLE_LIBRARY * VARIABLE_PROGRAM * "function run(text::String, count::Int)\n    $(join(lines, "\n    "))\nend\n"), "run(String, Int)").warning_messages

@testset "the warning about a variable with values of two types names the form with a type" begin
    for (lines, message) in [["limit = 1", "limit = \"none\"", "return limit"] => "limit is Int, the value gives String, so its type is Any; write `limit::Any = …` at its first value",
                             ["shape = Circle(1)", "shape = Square(1)", "return shape"] => "shape is Circle, Square gives Square, so its type is Shape; write `shape::Shape = …` at its first value",
                             ["limit = nothing", "limit = 1", "limit, other = text, 2", "return other"] => "limit is Union{Nothing,Int}, text gives String, so its type is Any; write `limit::Any = …` at its first value",
                             ["limit = nothing", "limit = 1", "limit = 2.5", "return count"] => "limit is Union{Nothing,Int}, the value gives Float64, so its type is Union{Nothing,Real}; write `limit::Union{Nothing,Real} = …` at its first value",
                             ["size = hide(1)::Union{Absent,Int}", "if size isa Absent", "    first = size", "    first = 0", "end", "return count"] =>
                                 "first is Absent, the value gives Int, so its type is Any; write `first::Any = …` at its first value",
                             ["count = text", "return count"] => "count is Int, text gives String, so its type is Any; give the new value another name",
                             ["for index in 1:3", "    index = text", "end", "return count"] => "index is Int, text gives String, so its type is Any; give the new value another name",
                             # The items get a second type behind the loop, which has no common type with the value of the assignment.
                             ["items = [1]", "for pass in 1:2", "    for item in items", "        item = hide(1)::Union{Int,String}", "    end", "    items = hide([1])::Union{Vector{Int},Vector{Union{Int,Float64}}}", "end", "return count"] =>
                                 "item is Union{Int,String}, the loop gives Union{Float64,Int}, so its type is Any; give the new value another name"]
        @test (lines, find_messages(lines), find_mixed_warnings(lines)) == (lines, [], [message])
        # The written type takes the warning away.
        form = match(r"write `(.* = )…` at its first value", message)
        form === nothing && continue
        name = first(split(form[1], "::"))
        place = findfirst(contains(Regex("^ *$name = ")), lines)
        written = [lines[1:place-1]; replace(lines[place], "$name = " => form[1]); lines[place+1:end]]
        @test (written, find_messages(written), find_mixed_warnings(written)) == (written, [], [])
    end
    @test find_messages(["limit::Float64 = 1", "limit = text", "return limit"]) == ["limit is Float64, text gives String"]
    @test find_messages(["limit::Int = 1", "limit = text", "return limit"]) == ["limit is Int, text gives String"]
    @test find_messages(["limit::Limit = 1", "return limit"]) == ["there is no type Limit"]
    @test find_mixed_warnings(["limit::Any = 1", "limit = \"none\"", "return limit"]) == []
end

"""
Programs with values of two or three types without a written type: of a variable, of the results of a method, of the paths of an `if`, of the last value of a block, of a loop, of a closure, of `&&` and of `||`.
`give_0` and `pick_0` get the number of their program. Each program shows the type and the text of each value that it gets.
"""
const MIXED_FORMS = [
    (a, b, c) -> "    x = $a\n    before = describe(x)\n    x = $b\n    return string(before, \", \", describe(x))\n",
    (a, b, c) -> "    if length(text) > 1\n        x = $a\n    elseif length(text) > 5\n        x = $b\n    else\n        x = $c\n    end\n    return describe(x)\n",
    (a, b, c) -> "    texts = String[]\n    for index in 1:5\n        x = index < 2 ? $a : index < 4 ? $b : $c\n        push!(texts, describe(x))\n    end\n    return join_texts(texts, \", \")\n",
    (a, b, c) -> "    x = $a\n    texts = String[]\n    for index in 1:3\n        push!(texts, describe(x))\n        x = index == 1 ? $b : $c\n    end\n    return join_texts([texts; describe(x)], \", \")\n",
    (a, b, c) -> "    x = $a\n    while describe(x) == describe($a) && length(text) < 9\n        text = string(text, \"abcd\")\n        x = length(text) > 9 ? $b : x\n    end\n    return describe(x)\n",
    (a, b, c) -> "    return string(describe(give_0(1, text)), \", \", describe(give_0(2, text)), \", \", describe(give_0(3, text)))\nend\n" *
                 "function give_0(index, text)\n    index == 1 && return $a\n    if index == 2\n        return $b\n    end\n    return $c\n",
    (a, b, c) -> "    return string(pick_0(give_0(1, text)), pick_0(give_0(2, text)))\nend\nfunction give_0(index, text)\n    return index == 1 ? $a : $b\nend\n" *
                 "pick_0(value::Int) = \"whole\"\npick_0(value::Real) = \"number\"\npick_0(value::Shape) = \"shape\"\npick_0(value::Circle) = \"circle\"\npick_0(value::Nothing) = \"none\"\nfunction pick_0(value)\n    return \"other\"\n",
    (a, b, c) -> "    x = $a\n    change = () -> (x = $b; nothing)\n    before = describe(x)\n    change()\n    return string(before, \", \", describe(x))\n",
    (a, b, c) -> "    give = index -> index == 1 ? $a : $b\n    return string(describe(give(1)), \", \", describe(give(2)))\n",
    (a, b, c) -> "    x, y = $a, $b\n    x, y = y, x\n    return string(describe(x), \", \", describe(y))\n",
    (a, b, c) -> "    x = try\n        length(text) > 1 && error(\"no\")\n        $a\n    catch\n        $b\n    end\n    return describe(x)\n",
    (a, b, c) -> "    return string(describe(length(text) > 1 && $a), \", \", describe(length(text) > 5 && $a), \", \", describe(length(text) > 1 || $b), \", \", describe(length(text) > 5 || $b))\n",
    (a, b, c) -> "    x = begin\n        length(text) > 1 && length(text) > 0 && $a\n    end\n    return string(describe(x), \", \", describe((x, 1)))\n",
    (a, b, c) -> "    x = length(text) > 1 ? $a : $b\n    items = [x]\n    push!(items, x)\n    return string(describe(items[2]), x === items[1], x isa Real, x isa Shape, x === nothing)\n",
    (a, b, c) -> "    pair = length(text) > 1 ? ($a, 1) : ($b, $c)\n    return string(describe(pair), \", \", describe(pair[1]))\n",
    (a, b, c) -> "    return string(give_0(1, $a, text), \", \", give_0(5, $a, text))\nend\nfunction give_0(index, value::T, text) where {T}\n    x = value\n    if index > 2\n        x = $b\n    end\n    return describe(x)\n",
]

@testset "values of two types without a written type are those of stock Julia" begin
    for (seed, is_open) in ((11, false), (12, true))
        random = MersenneTwister(seed)
        bodies = map(1:(VARIABLE_PROGRAM_COUNT ÷ 2)) do index
            values = [rand(random, [VARIABLE_VALUES; "(a = 1,)"; "(a = 2.5,)"; "(b = text,)"; "(1,)"]) for _ in 1:3]
            return replace(MIXED_FORMS[mod1(index, length(MIXED_FORMS))]((is_open ? "hide(" .* values .* ")" : values)...), r"(give|pick)_0" => SubstitutionString("\\1_$(index)"))
        end
        different, refused = find_variable_differences(bodies)
        @test different == []
        @test refused == []
    end
end

@testset "a type stands at the first value of a variable" begin
    message = "limit has a value before this place; write its type at its first value"
    @test find_messages(["limit = 1", "limit::Any = 2", "return limit"]) == [message]
    @test find_messages(["limit::Any = 1", "limit::Any = 2", "return limit"]) == [message]
    @test find_messages(["if count > 1", "    limit::Any = 1", "else", "    limit::Any = 2", "end", "return limit"]) == [message]
    @test find_messages(["limit::Any = 1", "change = () -> begin", "    limit::Any = 2", "    return nothing", "end", "return change()"]) == [message]
    # An argument takes a type at its first assignment. Two types, a place in a tuple and another variable with its name are an error, and so is a closure with the argument and another type than `Any`.
    @test find_messages(["count::Any = text", "return count"]) == find_messages(["count::Float64 = 2", "count += 1", "return count"]) == []
    @test find_messages(["count::Any = 2", "count::Any = 3", "return count"]) == fill(replace(message, "limit" => "count"), 2)
    for lines in (["count = 2", "count::Float64 = 2", "return count"], ["count::Float64 = 2", "count, other = 1, 2", "return count"], ["count::Float64 = 2", "let count = 1", "    count = 2", "end", "return count"],
                  ["count::Float64 = 2", "change = () -> begin", "    count = 5", "    return nothing", "end", "change()", "return count"])
        @test (lines, find_messages(lines)) == (lines, [replace(message, "limit" => "count")])
    end
    # The variables of two loops and of two closures are different ones.
    @test find_messages(["for index in 1:2", "    limit::Any = 1", "end", "for index in 1:2", "    limit::Real = 1", "end", "return count"]) == []
    # A variable of the function is the one of its loops too.
    @test find_messages(["for index in 1:2", "    limit::Any = 1", "end", "limit::Int = 1", "return limit"]) == [message]
    @test find_messages(["first = () -> begin", "    limit::Any = 2", "    return limit", "end", "second = () -> begin", "    limit::Real = 2", "    return limit", "end", "return first() === second()"]) == []
    get_reader_message(line) = sprint(showerror, (@test_throws ErrorException ask_about("function run(text::String)\n    $line\n    return 1\nend\n")).value)
    @test contains(get_reader_message("_::Any = 2"), "a name such as `_` keeps no value, so it has no type")
    @test contains(get_reader_message("limit::text = 2"), "text is a variable here")
end
