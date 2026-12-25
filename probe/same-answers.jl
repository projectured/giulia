# Does one program give the same answers in each store, whatever numbers its things have? The plan is plan/pending/the-compiler-names-all-and-never-picks-one.md.
#
#   julia --project probe/same-answers.jl examples                    the small programs of this file, each in 20 new stores
#   julia --project probe/same-answers.jl circles 500                 500 random programs in which methods with open types call each other without a written type
#   julia --project probe/same-answers.jl language 500                500 random programs of the tests, most of them with some errors
#   julia --project probe/same-answers.jl circles 1 --seed 1017       one of these programs, with its text
#   julia --project probe/same-answers.jl text <file.gl> --stores 3   the program in a file
#
# Each store has another value of `GIULIA_SEED`, so the things of a program have other long numbers, and the compiler reads them in another order. Each program is on a branch of its own. The probe
# compares each part of the answers of `set`, `test`, `show` and `uses`. A difference of the kind `order` goes away when each list has the order of the alphabet. One of the kind `content` stays.
# The table at the end has one line for each form of a difference, with the smallest program that shows it. The exit code is 1 when a content differs.
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("InstanceUse", "LanguageText", "NamedProgram", "NewServerUse", "RandomLanguageProgram", "ServerUse")

"A program with a name, which the probe puts on one branch of each store."
struct Case
    name::String
    text::String
end

# ---------------------------------------------------------------------------------------------------------------- the small programs

const SHAPES = """
    abstract type Shape end
    struct Box <: Shape
        inner::Any
    end
    struct Ring <: Shape
        inner::Any
    end
    struct Tube <: Shape
        inner::Any
    end
    function hide(x)::Any
        return x
    end
    """

"Small programs. Each one has one place where the numbers of the things can decide the answer. The controls have no such place."
const EXAMPLES = [
    "control: one method has an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function show_area(shape::Box)
            return area(shape)
        end
        """,
    "a call that waits for two methods with an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)
            missing_function(shape)
            return 2
        end
        function show_area(shape::Union{Box,Ring})
            return area(shape)
        end
        function test_area()
            return show_area(Box(1)) == 1
        end
        """,
    "a call of an open value that waits for two methods with an error" => """
        function area(shape::Box)
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)
            missing_function(shape)
            return 2
        end
        function show_area(shape)
            return area(shape)
        end
        function test_area()
            return show_area(Box(1)) == 1
        end
        """,
    "a test that reaches two methods with an error" => """
        function area(shape::Box)::Int
            missing_function(shape)
            return 1
        end
        function area(shape::Ring)::Int
            missing_function(shape)
            return 2
        end
        function test_area()
            return area(hide(Box(1))) == 1
        end
        """,
    "a run with three methods without a winner" => """
        function pick(x::Union{Box,Nothing})
            return 1
        end
        function pick(x::Union{Ring,Nothing})
            return 2
        end
        function pick(x::Union{Tube,Nothing})
            return 3
        end
        function test_pick()
            return pick(hide(nothing)) == 1
        end
        """,
    "a warning about two calls without a winner" => """
        function join_two(x::Box, y)
            return 1
        end
        function join_two(x, y::Ring)
            return 2
        end
        function join_two(x::Tube, y)
            return 3
        end
        function test_join()
            return join_two(hide(Box(1)), hide(Box(1))) == 1
        end
        """,
    "an exact call without a winner" => """
        function join_two(x::Box, y)
            return 1
        end
        function join_two(x, y::Ring)
            return 2
        end
        function join_two(x::Shape, y::Shape)
            return 3
        end
        function test_join()
            return join_two(Box(1), Ring(1)) == 1
        end
        """,
    "three methods in a circle" => """
        function draw(shape::Union{Box,Ring})
            return draw_part(shape)
        end
        function draw_part(shape::Box)
            return draw(shape.inner)
        end
        function draw_part(shape::Ring)
            return draw(shape.inner)
        end
        """,
    "a circle of exact calls" => """
        function count_down(x::Int)
            return count_up(x - 1)
        end
        function count_up(x::Int)
            return count_down(x + 1)
        end
        """,
    "two circles with one method in both" => """
        function start(x::Int)
            return go_left(x) + go_right(x)
        end
        function go_left(x::Int)
            return start(x)
        end
        function go_right(x::Int)
            return start(x)
        end
        """,
    "a circle beside a method with an error" => """
        function get_part(x::Box)
            missing_function(x)
            return 1
        end
        function get_part(x::Ring)
            return get_part(x.inner)
        end
        function test_part()
            return get_part(Ring(1)) == 1
        end
        """,
    "a call that no method fits, with three methods" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function area(shape::Tube)
            return 3
        end
        function show_area()
            return area(1)
        end
        """,
    "two results of the methods of an open call" => """
        function make_part(shape::Box)
            return 1
        end
        function make_part(shape::Ring)
            return "a"
        end
        function make_part(shape::Tube)
            return nothing
        end
        function show_part(shape)
            return make_part(shape)
        end
        function count_part(shape)
            return show_part(shape) + 1
        end
        """,
    "a result that no place takes, with two methods" => """
        function make_part(shape::Box)
            return
        end
        function make_part(shape::Ring)
            return
        end
        function show_part(shape)
            x = make_part(shape)
            return x
        end
        """,
    "a declaration that two methods break" => """
        function make_part(shape::Box)
            println("box")
            return 1
        end
        function make_part(shape::Ring)
            println("ring")
            return 2
        end
        function show_part(shape)
            declares(no_outside_effect)
            return make_part(shape)
        end
        """,
    "a declaration that a circle breaks" => """
        function make_part(shape::Box)::Int
            return make_part(shape.inner)
        end
        function make_part(shape::Ring)::Int
            println("ring")
            return make_part(shape.inner)
        end
        function make_part(shape::Tube)::Int
            println("tube")
            return make_part(shape.inner)
        end
        function show_part(shape)::Int
            declares(no_outside_effect)
            return make_part(shape)
        end
        """,
    "a keyword that two methods do not have" => """
        function area(shape::Box)
            return 1
        end
        function area(shape::Ring)
            return 2
        end
        function show_area(shape)
            return area(shape; scale = 2)
        end
        """]

list_examples() = [Case(name, SHAPES * text) for (name, text) in EXAMPLES]

# ---------------------------------------------------------------------------------------------------------------- the random programs

const CIRCLE_TYPES = """
    abstract type Shape end
    abstract type Flat <: Shape end
    struct A1 <: Flat
        v::Any
    end
    struct A2 <: Flat
        v::Any
    end
    struct A3 <: Shape
        v::Any
    end
    struct P1{T} <: Shape
        v::Any
        w::T
    end
    function hide(x)::Any
        return x
    end
    """
const CIRCLE_ARGUMENTS = ["x::A1" => "x.v", "x::A2" => "x.v", "x::A3" => "x.v", "x::P1" => "x.v", "x::P1{T}" => "x.v", "x::P1{Int}" => "x.v", "x::Flat" => "x.v", "x::Shape" => "x.v", "x::Union{A1,A2}" => "x.v",
                          "x::Union{A1,Nothing}" => "x", "x::Union{A3,Nothing}" => "x", "x::Int" => "x", "x::Vector{Int}" => "x[1]", "x" => "x"]

"""
A random program in which methods with open types call each other. Most methods have no written result type. Some have an error of their own, and some have a second argument, so two methods can fit
a call without a winner.
"""
function make_circle_program(random)
    names = ["f$index" for index in 1:rand(random, 1:4)]
    texts = Dict{String,String}()
    for _ in 1:rand(random, 3:9)
        name, (argument, value) = rand(random, names), rand(random, CIRCLE_ARGUMENTS)
        second = rand(random) < 0.15 ? rand(random, (", y", ", y::A1", ", y::Shape")) : ""
        result = rand(random) < 0.2 ? rand(random, ("::Any", "::Int")) : ""
        bound = contains(argument, "{T}") ? " where {T}" : ""
        call() = (other = rand(random, names); rand(random) < 0.2 ? "$other($value, hide($value))" : rand(random) < 0.3 ? "$other(hide($value))" : "$other($value)")
        lines = String[]
        rand(random) < 0.15 && push!(lines, rand(random, ("missing_function(x)", "x.missing", "println(\"text\")", "hide(x, x)")))
        for _ in 1:rand(random, 0:2)
            push!(lines, rand(random, ("y1 = $(call())", call(), "x isa Int && return $(call())", "action = z -> $(call())\n    action(1)")))
        end
        push!(lines, "return " * (result == "::Int" ? "1" : rand(random, ("1", "\"a\"", "nothing", call(), call(), call(), call()))))
        texts["$name($argument$second"] = "function $name($argument$second)$result$bound\n    $(join(lines, "\n    "))\nend\n"
    end
    text = CIRCLE_TYPES * join(texts[key] for key in sort!(collect(keys(texts))))
    for index in 1:rand(random, 1:3)
        value = rand(random, ("A1(A2(1))", "A2(1)", "A3(nothing)", "P1{Int}(A1(1), 2)", "nothing", "1", "[1]"))
        text *= "function test_$index()\n    x = $(rand(random, names))($(rand(random, (value, "hide($value)"))))\n    return x === nothing || x !== nothing\nend\n"
    end
    return text
end

"A random program of the tests. Most programs get calls of a function that is not there, so some of their methods have an error, and each second one gets tests that run it."
function make_damaged_program(random)
    text, runs = make_language_program(random)
    heads = [found.offset + ncodeunits(found.match) for found in eachmatch(r"^function [^\n]*\n"m, text)]
    chosen = rand(random) < 0.8 ? sort!(rand(random, heads, rand(random, 1:4)); rev = true) : Int[]
    for (index, place) in enumerate(chosen)
        text = text[1:prevind(text, place)] * "    missing_function_$index()\n" * text[place:end]
    end
    if rand(random, Bool)
        text *= join("function test_$name()\n    return $name(\"3 14 15\") != \"\"\nend\n" for name in runs)
    end
    return TEXT_FUNCTIONS * text
end

# ---------------------------------------------------------------------------------------------------------------- the answers

"The text of a value of an answer. With `is_sorted`, each list, also the ones in the text of a message, has the order of the alphabet."
function write_part(value, is_sorted)
    value isa AbstractDict && return "{" * join(("$key: $(write_part(value[key], is_sorted))" for key in sort!(collect(keys(value)))), ", ") * "}"
    if value isa AbstractVector
        parts = [write_part(part, is_sorted) for part in value]
        return "[" * join(is_sorted ? sort!(parts) : parts, ", ") * "]"
    end
    return is_sorted ? sort_selection_names(string(value)) : string(value)
end

"The name of an entry of a list: the definition, the test or the thing that it is about, or `nothing`."
function find_entry_name(value)
    value isa AbstractDict || return nothing
    for key in ("slot", "test", "thing")
        haskey(value, key) && return string(value[key])
    end
    return nothing
end

# The numbers of the programs, and the numbers of the compiled functions, which show only what the store had before.
const LEFT_OUT = ("program", "code", "compiled", "compiled_count", "newer")

"Put each part of an answer into a list, as its place and its value. An entry of a list that is about a definition has the place of this definition."
function list_parts!(parts, place, value)
    if value isa AbstractDict
        foreach(key -> key in LEFT_OUT || list_parts!(parts, "$place.$key", value[key]), sort!(collect(keys(value))))
    elseif value isa AbstractVector && !isempty(value) && all(entry -> find_entry_name(entry) !== nothing, value)
        names = find_entry_name.(value)
        push!(parts, "$place, the order" => names)
        for name in unique(names)
            entries = [filter(pair -> !(first(pair) in ("slot", "test", "thing")), entry) for entry in value[names .== name]]
            length(entries) == 1 ? list_parts!(parts, "$place[$name]", only(entries)) : push!(parts, "$place[$name]" => entries)
        end
    else
        push!(parts, place => value)
    end
    return parts
end

"The parts of all answers about one program, which the probe puts on a new branch."
function ask_all(send, branch, case)
    parts = Pair{String,Any}[]
    send("branch", branch, "main")
    answer = ask_json(send, "set", branch, "--all"; input = "# group a.gl\n\n" * case.text)
    haskey(answer, "changes") || return list_parts!(parts, "set", answer)
    slots = [entry["slot"] for entry in answer["changes"] if entry["slot"] != "a.gl"]
    list_parts!(parts, "set", answer)
    list_parts!(parts, "test", ask_json(send, "test", branch, "--all"))
    list_parts!(parts, "uses", ask_json(send, "uses", branch, unique(first.(split.(slots, '(')))..., "--all"))
    _, shown = send("show", branch, slots...)
    for line in split(chomp(shown), '\n')
        list_parts!(parts, "show[$(something(match(r"\"slot\": \"((?:[^\"\\]|\\.)*)\"", line), ("?",))[1])]", read_json_answer((0, String(line))))
    end
    return parts
end

"For each program and each place of its answers, the values with the stores that gave them."
const Variants = Dict{Tuple{Int,String},Dict{String,Vector{Int}}}

"Give all programs to one new store after the other."
function compare_stores(cases, stores)
    found = Dict{Bool,Variants}(false => Variants(), true => Variants())
    for store in stores
        seconds = @elapsed mktempdir() do folder
            # The seeds of two stores have a distance that is larger than the number of programs in one store, so no two programs get the same numbers.
            with_new_server(folder; seed = 1_000_000 * store) do send
                for (index, case) in enumerate(cases)
                    for (place, value) in ask_all(send, "case$index", case), is_sorted in (false, true)
                        push!(get!(() -> Int[], get!(() -> Dict{String,Vector{Int}}(), found[is_sorted], (index, place)), write_part(value, is_sorted)), store)
                    end
                end
            end
        end
        println("store $store: ", round(seconds; digits = 1), " s")
        flush(stdout)
    end
    return found
end

"The form of a place or of a value: each name of a definition is `·`, and each number is `#`."
function find_form(text)
    text = replace(text, r"\"(?:[^\"\\]|\\.)*\"" => "\"…\"")
    text = replace(text, r"[\w!.#]+(\{[^()]*?\})?\((?:[^()]|\([^()]*\))*\)( where \{[^}]*\})?" => "·")
    text = replace(text, r"·(, ·)+" => "·, …")
    return first(replace(text, r"\b\d+\b" => "#"), 260)
end

"The place of a part without the names in it."
find_place_form(place) = replace(place, r"\[(?:[^\[\]]|\[[^\]]*\])*\]" => "[·]")

"Print one line for each form of a difference, with its count and the smallest program that shows it. Return the number of the programs with a difference of the content."
function report(cases, found, stores)
    all_stores = length(stores)
    is_different(values) = length(values) > 1 || length(only(Base.values(values))) < all_stores
    content = Dict(key => values for (key, values) in found[true] if is_different(values))
    order = Dict(key => values for (key, values) in found[false] if is_different(values) && !haskey(content, key))
    for (kind, differences) in ("content" => content, "order" => order)
        forms = Dict{String,Vector{Tuple{Int,String}}}()
        for (index, place) in keys(differences)
            push!(get!(() -> Tuple{Int,String}[], forms, find_place_form(place)), (index, place))
        end
        println("\n$kind: $(length(unique(first.(keys(differences))))) of $(length(cases)) programs, $(length(differences)) parts")
        for (form, places) in sort!(collect(forms); by = pair -> -length(unique(first.(last(pair)))))
            index, place = argmin(((index, place),) -> (ncodeunits(cases[index].text), place), places)
            println("  $form: $(length(unique(first.(places)))) programs. The smallest one is $(cases[index].name), $place")
            for (value, seen) in sort!(collect(differences[(index, place)]); by = pair -> -length(last(pair)))
                println("      ", lpad(length(seen), 3), " stores: ", first(value, 400))
            end
            missing_count = all_stores - sum(length, values(differences[(index, place)]))
            missing_count > 0 && println("      ", lpad(missing_count, 3), " stores: the answer does not have this part")
        end
    end
    messages = Dict{String,Int}()
    for ((_, place), values) in content
        contains(place, ".errors[") && foreach(form -> messages[form] = get(messages, form, 0) + 1, unique(find_form.(keys(values))))
    end
    isempty(messages) || println("\nthe forms of the errors that some stores give and others do not:")
    foreach(((form, count),) -> println("  ", lpad(count, 5), "  ", form), sort!(collect(messages); by = pair -> -last(pair)))
    return length(unique(first.(keys(content))))
end

function main(arguments)
    options = Dict("--stores" => "20", "--seed" => "1", "--first-store" => "1", "--write" => "")
    names = String[]
    while !isempty(arguments)
        argument = popfirst!(arguments)
        startswith(argument, "--") ? (options[argument] = popfirst!(arguments)) : push!(names, argument)
    end
    kind, count = names[1], length(names) > 1 && names[1] != "text" ? parse(Int, names[2]) : 1
    seed, first_store = parse(Int, options["--seed"]), parse(Int, options["--first-store"])
    stores = first_store:(first_store + parse(Int, options["--stores"]) - 1)
    make(make_text) = [Case("$kind $number", make_text(MersenneTwister(number))) for number in seed:(seed + count - 1)]
    cases = kind == "examples" ? list_examples() : kind == "circles" ? make(make_circle_program) : kind == "language" ? make(make_damaged_program) :
            [Case(basename(names[2]), read(names[2], String))]
    count == 1 && kind in ("circles", "language") && println(only(cases).text)
    found = compare_stores(cases, stores)
    println("$(length(cases)) programs, $(length(stores)) stores, $(length(found[true])) parts of the answers")
    return report(cases, found, stores) == 0 ? 0 : 1
end

exit(main(copy(ARGS)))
