# Keywords in the call of a value, `draw(shape; size = 2)` where `draw` is a variable, and closures with keywords. Each run is compared with stock Julia: once with a function that
# the compiler knows, and once with one that only the run knows.

load_helpers("LanguageRun", "LanguageText")

const VALUE_START = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    function get_first_line(text::String)::String
        for index in 1:ncodeunits(text)
            if codeunit(text, index) == 10
                return get_text_part(text, 1, index - 1)
            end
        end
        return text
    end
    # The first line of the text of an exception. Julia numbers the names of the closures in another way, so each of them is left out.
    function describe_error(exception)::String
        io = IOBuffer()
        showerror(io, exception)
        text = get_first_line(String(Base.take!(io)))
        for index in 1:(ncodeunits(text) - 3)
            if codeunit(text, index) == 40 && codeunit(text, index + 1) == 58
                place = ncodeunits(text)
                while place > index && codeunit(text, place) != 40
                    place = place - 1
                end
                return string(typeof(exception), " ", get_text_part(text, 1, index), get_text_part(text, place, ncodeunits(text)))
            end
        end
        return string(typeof(exception), " ", text)
    end
    """

# The lists of the calls below. Each one is a variable in the method with the call.
const VALUE_LISTS = ["O" => "(size = 10,)", "E" => "(;)", "T" => "(1, 2)", "W" => "(size = \"x\",)", "Z" => "(other = 4, size = 5)"]

"A method for each closure and each call, which gives the text of the result or of the exception. `F` is the function in a call."
function make_value_runs(functions, calls)
    texts, labels = String[], String[]
    for (name, statements) in functions, call in calls, value in ("draw", "hide(draw)")
        push!(labels, "$name, $(replace(call, r"\bF\b" => value))")
        lists = join("    $name = $list\n" for (name, list) in VALUE_LISTS if contains(call, Regex("\\b$name\\.\\.\\.")))
        push!(texts, "function run_$(length(labels))(text::String)::String\n$statements\n    F = $value\n$lists    try\n        return string($call)\n    catch exception\n" *
                     "        return describe_error(exception)\n    end\nend\n")
    end
    return texts, labels
end

"The calls whose text or exception is another one in stock Julia. A call that the check refuses is left out, and `refused` gets it with its message."
function find_call_differences(methods, functions, calls; refused = Pair{String,String}[])
    texts, labels = make_value_runs(functions, calls)
    numbers = Set(eachindex(labels))
    for (slot, _, message) in find_errors(ask_about(VALUE_START * methods * join(texts)))
        found = match(r"^run_(\d+)\(", string(slot))
        found === nothing && return [(string(slot), message, "")]
        number = parse(Int, found[1])
        number in numbers && push!(refused, labels[number] => message)
        delete!(numbers, number)
    end
    differences = find_differences(VALUE_START * methods * join(texts[sort!(collect(numbers))]), ["run_$number" => "" for number in sort!(collect(numbers))])
    return [(labels[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
end

# Only a call of a known function can be refused, because only the run knows an open one.
is_open_call(label) = contains(label, "hide(draw)")

# ------------------------------------------------------------------------------------------------------------------------- functions and structs

const KEYWORD_METHODS = """
    struct Adder
        n::Int
    end
    function (a::Adder)(x)
        return a.n + x
    end
    function (a::Adder)(x, y; scale = 1)
        return a.n + x * scale
    end
    function plain(x)
        return x
    end
    function sized(x::Int; size = 1)
        return (x, size)
    end
    function typed(x; size::Int = 1, name::String = "n")
        return string(x, " ", size, " ", name)
    end
    function needs(x; size, other = size)
        return (x, size, other)
    end
    function rest(x, y = x; size = y, options...)
        return (x, y, size, length(options), (; options...))
    end
    function many(x::Int; size = 1)
        return ("Int", x, size)
    end
    function many(x::String; size = 2, other = 3)
        return ("String", x, size, other)
    end
    function many(x::Bool)
        return ("Bool", x)
    end
    function list(first, others...; size = 1)
        return (first, length(others), size)
    end
    function all_need(others...; size)
        return (length(others), size)
    end
    function only_keys(; size = 1, other = size)
        return (size, other)
    end
    """

const KEYWORD_FUNCTIONS = ["plain" => "    draw = plain", "sized" => "    draw = sized", "typed" => "    draw = typed", "needs" => "    draw = needs", "rest" => "    draw = rest",
    "many" => "    draw = many", "list" => "    draw = list", "all_need" => "    draw = all_need", "only_keys" => "    draw = only_keys", "a struct" => "    draw = Adder(3)", "a number" => "    draw = 5"]

const KEYWORD_CALLS = ["F(1)", "F(1; size = 2)", "F(1, size = 2)", "F(\"a\"; size = 2)", "F(1; other = 2)", "F(1; other = 2, size = 3)", "F(1, 2; size = 2)", "F(1, 2; scale = 2)", "F(1; size = \"x\")",
    "F(1; name = \"x\", size = 5)", "F(true; size = 1)", "F(1; size = hide(5))", "F(1, 2, 3; size = 1)", "F(; size = 1)", "F(; other = 5, size = 2)"]

const LIST_CALLS = ["F(1; O...)", "F(1; E...)", "F(1; W...)", "F(1; Z...)", "F(1; size = 5, O...)", "F(1; O..., other = hide(2))", "F(T...; size = 3)", "F(T...; O...)", "F(; O...)"]

@testset "a function and a struct as a value take keywords" begin
    refused = Pair{String,String}[]
    @test find_call_differences(KEYWORD_METHODS, KEYWORD_FUNCTIONS, KEYWORD_CALLS; refused) == []
    @test !any(is_open_call ∘ first, refused)
    empty!(refused)
    @test find_call_differences(KEYWORD_METHODS, KEYWORD_FUNCTIONS, LIST_CALLS; refused) == []
    @test !any(is_open_call ∘ first, refused)
end

# All callable structs of the program have keywords here, and a function or a closure without keywords can still be the value.
@testset "a list of keywords that only the run knows can be empty" begin
    methods = """
        struct Pen
            n::Int
        end
        function (pen::Pen)(others...; width = 1)
            return (pen.n, length(others), width)
        end
        function plain(x)
            return x
        end
        function hide_names(names::NamedTuple)::NamedTuple
            return names
        end
        """
    functions = ["plain" => "    draw = plain", "a closure" => "    kept = \"kept \"\n    function draw()\n        return string(kept, 1)\n    end", "a struct" => "    draw = Pen(2)",
                 "a closure with keywords" => "    draw = (x = 5; width = 2) -> (x, width)", "a number" => "    draw = 5"]
    calls = ["F($(arguments)hide_names($names)...)" for arguments in ("; ", "1; ") for names in ("(;)", "(width = 3,)", "(other = 3,)")]
    refused = Pair{String,String}[]
    @test find_call_differences(methods, functions, calls; refused) == []
    @test !any(is_open_call ∘ first, refused)
end

# --------------------------------------------------------------------------------------------------------------------------------------- closures

const KEYWORD_CLOSURES = ["one" => "    draw = (x; size = 1) -> (x, size)", "types" => "    draw = (x; size::Int = 1, name::String = \"n\") -> string(x, size, name)",
    "needs" => "    draw = (x; size, other = size) -> (x, size, other)",
    "keeps a variable" => "    kept = length(text) + 7\n    draw = (x; size = kept, other = size + kept) -> (x, size, other, kept)",
    "a local function" => "    kept = 5\n    function draw(x, y = 2; size = y + kept)\n        return (x, y, size, kept)\n    end",
    "changes a variable" => "    total = 0\n    function draw(x; size = total)\n        total = total + 1\n        return (total, size)\n    end\n    draw(1)",
    "calls itself" => "    function draw(x; size::Int = 3)::String\n        size > 0 || return \"end\"\n        return string(size, draw(x; size = size - 1))\n    end",
    "options" => "    draw = (x; size = 1, options...) -> (x, size, length(options), (; options...))", "no values" => "    draw = (; size = 1, other = size) -> (size, other)",
    "parts" => "    draw = ((a, b); size = 1) -> (a, b, size)", "no keywords" => "    draw = x -> x"]

@testset "a closure takes keywords" begin
    refused = Pair{String,String}[]
    @test find_call_differences("", KEYWORD_CLOSURES, [KEYWORD_CALLS; "F((1, 2); size = 3)"]; refused) == []
    @test !any(is_open_call ∘ first, refused)
    empty!(refused)
    @test find_call_differences("", KEYWORD_CLOSURES, LIST_CALLS; refused) == []
    @test !any(is_open_call ∘ first, refused)
end

"The message of the check for the call of a closure."
find_closure_message(closure, call) = only(message for (_, _, message) in find_errors(ask_about("function f(x::Int)\n    draw = $closure\n    return $call\nend\n")))

@testset "the check knows the keywords of a closure" begin
    @test contains(find_closure_message("(x; size = 1) -> x", "draw(x; other = 2)"), "has no keyword other")
    @test contains(find_closure_message("(x; size) -> x", "draw(x)"), "needs the keyword size")
    @test contains(find_closure_message("(x; size::Int = 1) -> x", "draw(x; size = \"a\")"), "needs Int, the call gives String")
    @test contains(find_closure_message("(x; size::Int = \"a\") -> x", "draw(x)"), "size")
end

# ------------------------------------------------------------------------------------------------------------------------------------ other places

@testset "a field, a list and a function of the program call a value with keywords" begin
    methods = """
        struct Painter
            draw::Function
        end
        function paint(painter::Painter, x; size = 2)
            return painter.draw(x; size = size + 1)
        end
        function paint_all(draws::Vector{Any}, x)
            texts = String[]
            for draw in draws
                push!(texts, string(draw(x; size = 4)))
            end
            return join_texts(texts, " ")
        end
        function make_sized(kept::Int)
            return (x; size = kept, scale::Int = 2) -> (x, size, scale)
        end
        function apply(change::Function, x; options...)
            return change(x; options...)
        end
        function count_order(steps::Vector{String}, name::String)
            push!(steps, name)
            return length(steps)
        end
        # The values run from left to right.
        function list_order(draw)
            steps = String[]
            draw(count_order(steps, "x"); other = count_order(steps, "y"), size = count_order(steps, "z"))
            return join_texts(steps, " ")
        end
        """ * KEYWORD_METHODS
    calls = ["make_sized(5)(1; size = 3)", "make_sized(5)(1)", "hide(make_sized(5))(1; scale = 7)", "make_sized(5)(1; scale = hide(\"x\"))",
             "paint(Painter(F), 1)", "paint(Painter(F), 1; size = 7)", "paint_all(Any[F, (x; size) -> x + size, F], 1)", "apply(F, 1; size = 3)", "apply(F, 1)", "apply(F, 1; other = 3, size = 4)",
             "list_order(F)"]
    @test find_call_differences(methods, [KEYWORD_FUNCTIONS[[2, 4, 5, 6]]; KEYWORD_CLOSURES[[1, 4, 8]]], calls) == []
end

@testset "the call of a constant takes keywords" begin
    methods = KEYWORD_METHODS * """
        const PAINT = (x; size = 1) -> (x, size)
        const PAINT_REST = (x; size::Int = 1, options...) -> (x, size, length(options), (; options...))
        const PAINT_NEEDS = (x; size) -> (x, size)
        const PAINT_TYPED = (x; options...) -> typed(x; options...)
        const PAINT_OPEN = Any[sized, PAINT][2]
        """
    names = ["PAINT", "PAINT_REST", "PAINT_NEEDS", "PAINT_TYPED", "PAINT_OPEN"]
    calls = [replace(call, "F" => value) for name in names for value in (name, "hide($name)")
             for call in ("F(1)", "F(1; size = 2)", "F(1, size = 2)", "F(1; other = 2)", "F(1; size = \"x\")", "F(1; O...)", "F(1; size = 5, E...)", "F(T...; size = 3)")]
    @test find_call_differences(methods, ["a constant" => "    draw = text"], calls) == []
end

@testset "a method that takes a function by its type has keywords" begin
    methods = """
        function double(value)
            return 2 * value
        end
        function half(value)
            return div(value, 2)
        end
        function describe(::typeof(double), x; size = 1)
            return ("double", x, size)
        end
        function describe(::typeof(half), x; size::Int = 2, options...)
            return ("half", x, size, length(options))
        end
        function describe(change::Function, x; size)
            return ("another", x, size)
        end
        function change_by(x; change::typeof(double) = double, other::Function = half)
            return (change(x), other(x))
        end
        # Whether a call does not take the function `change` for its keyword.
        function refuses(draw, change)
            try
                draw(4; change)
                return false
            catch exception
                return exception isa TypeError
            end
        end
        """
    functions = ["describe" => "    draw = describe", "change_by" => "    draw = change_by", "a closure" => "    draw = (x; change::typeof(double) = double, other = change) -> (change(x), other(x))"]
    calls = ["F(double, 1; size = 3)", "F(half, 1)", "F(half, 1; other = 2, size = 3)", "F(length, 1; size = 3)", "F(length, 1)", "F(hide(half), 1; size = 5)", "F(4)", "F(4; change = double)",
             "F(4; change = 1)", "F(4; change = hide(1))", "refuses(F, half)", "refuses(F, double)", "F(4; other = double)", "F(4; O...)"]
    refused = Pair{String,String}[]
    @test find_call_differences(methods, functions, calls; refused) == []
    @test !any(is_open_call ∘ first, refused)
end
