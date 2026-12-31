# The loops over `enumerate(items)` and over `zip(items, others)`. Each program runs in Giulia and in stock Julia, and both give the same text.

load_helpers("CallComparison", "LanguageComparison", "LanguageRun", "LanguageText")

const JOINED_STRUCTS = """
    struct Stack
        values::Vector{Int}
    end
    function Base.iterate(items::Stack, state::Int = 1)
        if state > length(items.values)
            return nothing
        end
        return (items.values[state], state + 1)
    end
    struct Never end
    function Base.iterate(items::Never)
        return nothing
    end
    mutable struct Cell
        value::Int
    end
    mutable struct Holder
        items::Vector{Cell}
        rest::Vector{Any}
    end
    """

"A body with a result: the text `all`, when the body has no `return` at its end."
finish_body(body) = startswith(last(split(body, '\n')), "return ") ? body : "$body\nreturn all"

"The program with one function `run_<place>` for each body, in which `count` is the size of the argument."
make_joined_loops(bodies) =
    JOINED_STRUCTS * join("function run_$place(argument::String)\ncount = ncodeunits(argument)\nall = \"\"\n$(finish_body(body))\nend\n" for (place, body) in enumerate(bodies))

"The bodies that give another result than in stock Julia, for each kind of code."
function find_wrong_bodies(bodies)
    calls = ["run_$place" => "abc" for place in eachindex(bodies)]
    return [(bodies[place], is_direct, found) for is_direct in (false, true) for found in find_differences(make_joined_loops(bodies), calls; is_direct)
            for place in parse(Int, match(r"run_(\d+)", string(found)).captures[1])]
end

"A loop whose passes add the text of the count and of the element. The text of an open value is that of `show`, which is the same in both."
make_loop(values, names = "(index, item)", shown = "index, item") = "for $names in $values\nall = string(all, $shown, \",\")\nend"

@testset "a loop over `enumerate`" begin
    bodies = [
        # Each value that a `for` goes through.
        make_loop("enumerate([count, 5, 2])"),
        make_loop("enumerate(Int[])"),
        make_loop("enumerate([\"a\", argument])"),
        make_loop("enumerate([1.5, 2.5])"),
        make_loop("enumerate([true, false])"),
        make_loop("enumerate(argument)"),
        make_loop("enumerate(\"aé€😀\\xe2\\x82\\xffz\")"),
        make_loop("enumerate((count, 4, 5))"),
        make_loop("enumerate((count, \"a\", 2.5))", "(index, item)", "index, item isa Int, item isa String"),
        make_loop("enumerate((width = count, height = 7))"),
        make_loop("enumerate(())", "(index, item)", "index"),
        make_loop("enumerate(1:count)"),
        make_loop("enumerate(count:-1:1)"),
        make_loop("enumerate(2:1)"),
        make_loop("enumerate(eachindex([4, 5, 6]))"),
        make_loop("enumerate(Stack([count, 7]))"),
        make_loop("enumerate(Never())", "(index, item)", "index"),
        make_loop("enumerate(Any[count, \"a\", 2.5, nothing])", "(index, item)", "index, item isa Int, item isa String, item === nothing"),
        make_loop("enumerate(Union{Int,Nothing}[count, nothing, 4])", "(index, item)", "index, item === nothing"),
        make_loop("enumerate(Any[[count, 4]][1]::Vector{Int})"),
        # Only the run knows whether the loop walks through the value or calls `iterate` for it.
        "for list in Any[[count, 4], Stack([count, 7]), \"ab\", Never(), (7, \"c\"), Any[1, \"b\"]]\n" * make_loop("enumerate(list)", "(index, item)", "index, item isa Int, item isa Char, item isa String") * "\nend",
        "for list in Any[[count, 4, 6], Stack([count, 7, 8])]\nfor (index, item) in enumerate(list)\nif index == 1\ncontinue\nelseif index == 3\nbreak\nend\nall = string(all, index, item isa Int, \",\")\nend\nend",
        "for list in Union{Vector{Int},Vector{String}}[[count, 4], [\"ab\"]]\n" * make_loop("enumerate(list)", "(index, item)", "index, item isa Int") * "\nend",
        make_loop("enumerate(fieldnames(Holder))", "(index, item)", "index, string(item)"),
        make_loop("enumerate([(1, \"a\"), (count, \"b\")])", "(index, item)", "index, item[1], item[2]"),
        # The names of the loop.
        make_loop("enumerate([count, 5])", "pair", "pair[1], pair[2], pair isa Tuple{Int,Int}"),
        make_loop("enumerate([count, 5])", "(_, item)", "item"),
        make_loop("enumerate([count, 5])", "(index, _)", "index"),
        make_loop("enumerate([count, 5])", "(index,)", "index"),
        "index = 7\nitem = \"b\"\n" * make_loop("enumerate([count, 5])") * "\nall = string(all, index, item)",
        # The end of a pass and of the loop, and other loops in the body.
        "for (index, item) in enumerate([4, 5, count, 7])\nif item == 5\ncontinue\nelseif index > count\nbreak\nend\nall = string(all, index, item, \",\")\nend",
        "for (index, item) in enumerate([4, 5, count, 7])\nif item == count\nreturn string(index)\nend\nend",
        "for (index, item) in enumerate([4, count])\nfor (place, other) in enumerate((item, index))\nall = string(all, index, item, place, other, \",\")\nend\nend",
        "for (index, item) in enumerate([4, 5, count])\ntry\nif index == 1\ncontinue\nelseif index == 3\nbreak\nend\nall = string(all, item)\nfinally\nall = string(all, index, \",\")\nend\nend",
        # The body can change the count, the element, the variable of the list and the list itself.
        "for (index, item) in enumerate([4, 5, count])\nindex = index * 2\nitem = item + index\nall = string(all, index, item, \",\")\nend",
        "items = [count, 5]\nfor (index, item) in enumerate(items)\nitems = [7, 8, 9]\nall = string(all, index, item, \",\")\nend",
        "items = [count, 5]\nfor (index, item) in enumerate(items)\nif index < 5\npush!(items, item + 1)\nend\nall = string(all, index, item, \",\")\nend",
        "items = [count, 5, 6]\nfor (index, item) in enumerate(items)\npop!(items)\nall = string(all, index, item, \",\")\nend",
        # Each pass has new variables, also for the closures that share them.
        "adds = Function[]\nfor (index, item) in enumerate([4, 5, count])\npush!(adds, x -> x + index * item)\nend\nreturn string(adds[1](1)::Int, \",\", adds[2](1)::Int, \",\", adds[3](1)::Int)",
        "adds = Function[]\nfor (index, item) in enumerate([4, count])\npush!(adds, x -> x + index * item)\nindex = index + 1\nitem = 0 - item\nend\nreturn string(adds[1](1)::Int, \",\", adds[2](1)::Int)",
        "adds = Function[]\nfor pair in enumerate([4, count])\npush!(adds, x -> x + pair[1] * pair[2])\nend\nreturn string(adds[1](1)::Int, \",\", adds[2](1)::Int)",
        "walk = function (items::Vector{Int})\ntotal = 0\nfor (index, item) in enumerate(items)\ntotal = total + index * item\nend\nreturn total\nend\nreturn string(walk([count, 2]), walk(Int[]))",
        # An element without a value, a tuple with too few parts, and the end of a long loop.
        "items = Vector{String}(undef, 2)\nitems[1] = \"a\"\ntry\n" * make_loop("enumerate(items)") * "\ncatch exception\nreturn string(all, exception isa UndefRefError)\nend",
        "items = Int[]\nwhile length(items) < 5000\npush!(items, length(items))\nend\ntotal = 0\nfor (index, item) in enumerate(items)\ntotal = total + index * item\nend\nreturn string(total)"]
    @test find_wrong_bodies(bodies) == []
end

@testset "a loop over `zip`" begin
    bodies = [
        make_loop("zip([count, 5, 2], [\"a\", \"b\", argument])"),
        # The shortest list ends the loop.
        make_loop("zip([count, 5, 2], [\"a\"])"),
        make_loop("zip([count], [\"a\", \"b\"])"),
        make_loop("zip(Int[], [\"a\", \"b\"])"),
        make_loop("zip([count, 5], String[])"),
        make_loop("zip((), [1, 2])", "(index, item)", "item"),
        make_loop("zip([1, 2], ())", "(index, item)", "index"),
        make_loop("zip([count, 5, 2], [1.5, 2.5], (7, 8, 9))", "(index, item, other)", "index, item, other"),
        make_loop("zip([count, 5, 2], [1.5, 2.5, 4.5], (7,), [1])", "(index, item, other, last)", "index, item, other, last"),
        # The first list is each value that a `for` goes through, and the others are arrays and tuples.
        make_loop("zip(argument, [1, 2, 3, 4])"),
        make_loop("zip((count, \"a\"), [4, 5])", "(index, item)", "index isa Int, item"),
        make_loop("zip([4, 5], (count, \"a\"))", "(index, item)", "index, item isa Int, item isa String"),
        make_loop("zip([4, 5], (width = count, height = 6))"),
        make_loop("zip(Stack([count, 7, 8]), [4, 5])"),
        make_loop("zip(Never(), [4, 5])", "(index, item)", "item"),
        make_loop("zip(Any[count, \"a\"], Any[1.5, nothing, 4])", "(index, item)", "index isa Int, index isa String, item isa Float64, item === nothing"),
        make_loop("zip([1, 2, 3], Union{Int,Nothing}[count, nothing])", "(index, item)", "index, item === nothing"),
        "for list in Any[[count, 4], Stack([count, 7, 8]), \"ab\", Never(), (7, \"c\")]\n" * make_loop("zip(list, [5, 6])", "(index, item)", "index isa Int, index isa Char, item") * "\nend",
        make_loop("zip(fieldnames(Holder), [count, 4])", "(index, item)", "string(index), item"),
        # The names of the loop.
        make_loop("zip([count, 5], [\"a\", \"b\"])", "pair", "pair[1], pair[2], pair isa Tuple{Int,String}"),
        make_loop("zip([count, 5], [\"a\", \"b\"])", "(_, item)", "item"),
        make_loop("zip([count, 5], [\"a\", \"b\"])", "(index,)", "index"),
        "index = 7\n" * make_loop("zip([count, 5], [\"a\", \"b\"])") * "\nall = string(all, index)",
        # The end of a pass and of the loop.
        "for (index, item) in zip([4, 5, count], [1, 2, 3])\nif item == 1\ncontinue\nelseif index == count\nbreak\nend\nall = string(all, index, item, \",\")\nend",
        "for (index, item) in zip([4, count], [1, 2])\nfor (place, other) in zip([item, 9], [index, 8])\nall = string(all, index, item, place, other, \",\")\nend\nend",
        "for (index, item) in zip([4, count], [1, 2])\nfor (place, other) in enumerate([item, index])\nall = string(all, index, item, place, other, \",\")\nend\nend",
        # The loop computes its lists once and in their order, and it sees a change of a list.
        "items = [count, 5]\nothers = [1, 2]\nfor (item, other) in zip(items, others)\nitems = [7, 8, 9]\nothers = Int[]\nall = string(all, item, other, \",\")\nend",
        "items = [count, 5, 6]\nothers = [1]\nfor (item, other) in zip(items, others)\npush!(others, other + 1)\nall = string(all, item, other, \",\")\nend",
        "items = [count, 5, 6]\nothers = [1, 2, 3]\nfor (item, other) in zip(items, others)\npop!(others)\nall = string(all, item, other, \",\")\nend",
        "items = [count]\nfor (item, other) in zip(items, items)\nif item < 6\npush!(items, item + 1)\nend\nall = string(all, item, other, \",\")\nend",
        "log = String[]\nnote = function (name::String, size::Int)\npush!(log, name)\nreturn [size, size]\nend\n" * make_loop("zip(note(\"a\", 1), note(\"b\", 2), note(\"c\", 3))", "(a, b, c)", "a, b, c") * "\nreturn string(all, log[1], log[2], log[3])",
        # Each pass has new variables, also for the closures that share them.
        "adds = Function[]\nfor (index, item) in zip([4, 5], [count, 6, 7])\npush!(adds, x -> x + index * item)\nindex = 0\nend\nreturn string(length(adds), adds[1](1)::Int, \",\", adds[2](1)::Int)",
        # An element without a value is asked for only when each list before has one.
        "items = Vector{String}(undef, 2)\nitems[1] = \"a\"\ntry\n" * make_loop("zip([1, 2], items)") * "\ncatch exception\nreturn string(all, exception isa UndefRefError)\nend",
        "items = Vector{String}(undef, 2)\nitems[1] = \"a\"\ntry\n" * make_loop("zip(items, [1])") * "\ncatch exception\nreturn string(all, exception isa UndefRefError)\nend",
        "items = Vector{String}(undef, 2)\nitems[1] = \"a\"\ntry\n" * make_loop("zip([1], items)") * "\ncatch exception\nreturn string(all, exception isa UndefRefError)\nend"]
    @test find_wrong_bodies(bodies) == []
end

@testset "the errors about `enumerate` and `zip`" begin
    zip_form = "`zip(items, others)` with two values or more stands only behind the `in` of a `for`, as in `for (item, other) in zip(items, others)`; it is no value yet"
    in_method(body) = "function f(a, b)\n    $body\n    return 1\nend"
    list_uses(call) = ("x = $call", "x = f($call, 1)", "x = [$call]", "x = y -> $call", "for i in f($call, 1)\n end", "for i in enumerate($call)\n end", "for i in zip($call, a)\n end", "while $call\n end")
    for body in list_uses("zip(a, b)")
        @test any(contains(zip_form), find_messages(in_method(body)))
    end
    # An `enumerate` is a value, and its method is the one of the library.
    for body in list_uses("enumerate(a)")
        @test find_messages(in_method(body)) == []
    end
    @test only(find_messages(in_method("for i in enumerate()\n end"))) |> contains("`enumerate` needs a value")
    @test only(find_messages("function zip(a::Int)\n return 1\nend")) == "zip is a function of the language"
    @test only(find_messages("function enumerate(a::Int)\n return 1\nend")) |> endswith("enumerate is a function of the language; a method of it for a struct has the name `Base.enumerate`")
    @test only(find_messages("function Base.zip(a::Int)\n return 1\nend")) |> contains("`zip` of Julia takes no method of a program here")
    @test only(find_messages("function Base.enumerate(a::Int)\n return 1\nend")) |> contains("a method of `Base.enumerate` has one argument for each value")
    for body in ("for i in zip()\n end", "for i in zip(a)\n end")
        @test any(contains(zip_form), find_messages(in_method(body)))
    end
    @test only(find_messages(in_method("for i in zip(a, b; c = 1)\n end"))) == "`c = 1`: `zip` takes no keyword"
    for name in ("enumerate", "zip")
        @test only(find_messages(in_method("for i in $name(a...)\n end"))) |> contains("the call of `$name` with a list is not in the language yet; give it each value")
    end

    find_first_errors(text) = unique(last.(find_errors(ask_about(JOINED_STRUCTS * text))))
    make_method(values, names = "(index, item)"; arguments = "items") = "function f($arguments)\n    for $names in $values\n    end\n    return 0\nend"
    @test find_first_errors(make_method("enumerate(5)")) == ["`for` needs an array or a text, the value gives Int"]
    @test only(find_first_errors(make_method("enumerate([1], 2)"))) |> startswith("there is no method enumerate(Vector{Int}, Int); `enumerate(items)` as a value needs a method of the program")
    @test find_first_errors(make_method("enumerate([1]; c = 1)")) == ["`enumerate` takes a keyword only with a method of the program"]
    @test find_first_errors(make_method("enumerate(Cell(1))")) == ["there is no method iterate(Cell); `for` calls it for the first element, so write `Base.iterate`"]
    @test find_first_errors(make_method("enumerate(missing_name)")) == ["there is no variable or constant missing_name"]
    @test find_first_errors(make_method("enumerate([1])", "(index, item, other)")) == ["each pass of the loop gives Tuple{Int,Int}, which has fewer than 3 parts"]
    @test find_first_errors(make_method("zip([1], [2.5])", "(index, item, other)")) == ["each pass of the loop gives Tuple{Int,Float64}, which has fewer than 3 parts"]
    @test find_first_errors(make_method("zip(5, [1])")) == ["`for` needs an array or a text, the value gives Int"]
    @test find_first_errors(make_method("zip(items, [1])"; arguments = "items::Int")) == ["`for` needs an array or a text, items gives Int"]
    @test find_first_errors(make_method("zip([1], items)"; arguments = "items::Int")) == ["`zip` takes an array or a tuple behind its first list, items gives Int"]
    @test find_first_errors(make_method("zip([1], \"ab\")")) == ["`zip` takes an array or a tuple behind its first list, the value gives String"]
    @test find_first_errors(make_method("zip([1], [2], Stack([1]))")) == ["`zip` takes an array or a tuple behind its first list, Stack gives Stack"]
    @test find_first_errors(make_method("zip([1], items)")) == ["`zip` needs a value of an exact type, items gives Any; test it with `isa` first"]
    # The variables have the types of the count and of the elements.
    add(values, body) = "function f(items::Vector{String}, sizes::Vector{Int})\n    for (index, item) in $values\n        x = $body\n    end\n    return 0\nend"
    @test find_first_errors(add("enumerate(items)", "index + item")) == ["`+` needs two numbers, it gets Int and String"]
    @test find_first_errors(add("zip(items, sizes)", "item + index")) == ["`+` needs two numbers, it gets Int and String"]
    @test find_first_errors(add("enumerate(items)", "item")) == find_first_errors(add("zip(sizes, items)", "index + 1")) == []
end

@testset "a loop over `enumerate` and `zip` in a method with type parameters" begin
    text = JOINED_STRUCTS * """
        function add_places(items::Vector{T}) where {T}
            total = 0
            for (index, item) in enumerate(items)
                total = total + index
            end
            return total
        end
        function count_all(items::T) where {T}
            count = 0
            for (index, _) in enumerate(items)
                count = index
            end
            return count
        end
        function take_three(items::T) where {T}
            count = 0
            for (index, item, other) in enumerate(items)
                count = index
            end
            return count
        end
        function find_pair(items::Vector{T}, others::S)::Union{Tuple{T,Int},Nothing} where {T,S}
            for (item, other) in zip(items, others)
                if other isa Int && other > 2
                    return (item, other)
                end
            end
            return nothing
        end
        function run(argument::String)
            found = find_pair(["a", argument], [1, 5])
            other = find_pair([1.5, 2.5], (1, 2, 3))
            return string(add_places(["a", argument]), add_places([1.5]), count_all([1, 2, 3]), count_all(argument), count_all((1, 2.5)), count_all(Stack([1])), found === nothing, other === nothing)
        end
        function run_int(argument::String)
            return string(count_all(:a))
        end
        function run_cell(argument::String)
            return string(count_all(Cell(1)))
        end
        function run_three(argument::String)
            return string(take_three([1]))
        end
        function run_none(argument::String)
            return string(take_three(Int[]))
        end
        function run_text(argument::String)
            return string(find_pair([1], argument) === nothing)
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "abcd", "run_none" => "", "run_three" => ""]; is_direct) == []
        results = run_calls(compile_program(text; is_direct), ["run_int" => "", "run_cell" => "", "run_three" => "", "run_text" => "abc"])
        @test getproperty.(results, :exception) == ["MethodError", "MethodError", "BoundsError", "ErrorException"]
        # The language is stricter than Julia here, so the run ends with the reason.
        @test results[4].text == "`zip` takes an array or a tuple behind its first list, others gives String"
    end
end

@testset "the facts of a loop over `enumerate` and `zip`" begin
    keep(head, words, body = "count = count + 1"; arguments = "items::Vector{Int}, others::Vector{Int}") =
        last.(find_errors(ask_about(JOINED_STRUCTS * "function check($arguments)\n    keeps($words)\n    count = 0\n    for (a, b) in $head\n        $body\n    end\n    return count\nend\n")))
    all_words = "reads_only, no_outside_effect, same_result, throws_nothing, ends, makes_nothing, keeps_nothing, exact_types"
    # A loop over the array alone has the same facts.
    for head in ("enumerate(items)", "enumerate(1:5)", "zip(items, others)", "zip(items, others, others)", "zip(items, (1, 2))", "zip((1, 2), others)")
        @test (head, keep(head, all_words)) == (head, [])
    end
    @test keep("enumerate(items)", "exact_types", "count = count + a * b") == keep("zip(items, others)", "exact_types", "count = count + a * b") == []
    # An element of a list is a part of the list.
    cells = "items::Vector{Cell}, others::Vector{Cell}"
    for (head, body, changed) in (("enumerate(items)", "b.value = 1", "items"), ("zip(items, others)", "a.value = 1", "items"), ("zip(items, others)", "b.value = 1", "others"), ("zip(items, [1], others)", "count = b", ""))
        messages = keep(head, "reads_only", body; arguments = cells)
        @test (head, body, messages) == (head, body, changed == "" ? [] : ["`check(Vector{Cell}, Vector{Cell})` keeps `reads_only`, and this assignment changes $changed"])
    end
    @test contains(only(keep("enumerate(items)", "throws_nothing"; arguments = cells)), "UndefRefError")
    @test contains(only(keep("zip([1, 2], others)", "throws_nothing"; arguments = cells)), "UndefRefError")
    @test contains(only(keep("enumerate(items)", "ends", "push!(items, b)")), "ends")
    @test keep("enumerate(items)", "ends"; arguments = "items::Stack") == ["`check(Stack)` keeps `ends`, and a `for` that calls `iterate` has no known last pass"]
    # The result can hold an element.
    fresh(head, result) = last.(find_errors(ask_about(JOINED_STRUCTS * "function check(items::Vector{Cell}, others::Vector{Cell})\n    keeps(fresh_result)\n    for pair in $head\n        return $result\n    end\n    return Cell(1)\nend\n")))
    @test length(fresh("enumerate(items)", "pair[2]")) == length(fresh("zip(items, others)", "pair[1]")) == length(fresh("zip(items, others)", "pair[2]")) == 1
    @test fresh("enumerate(items)", "Cell(pair[1])") == []
end

@testset "a pass of a loop over `enumerate` and `zip` makes no value" begin
    make_method(name, head, body) = "function $name(items::Vector{Int}, others::Vector{Int})\n    total = 0\n    for (a, b) in $head\n        total = total + $body\n    end\n    return total\nend\n"
    text = make_method("add_counts", "enumerate(items)", "a * b") * make_method("add_pairs", "zip(items, others)", "a * b") * make_method("make_cells", "enumerate(items)", "Cell(a).value")
    slots = ["$name(Vector{Int}, Vector{Int})" for name in ("add_counts", "add_pairs", "make_cells")]
    @test read_made_bytes(ask_about(JOINED_STRUCTS * text), slots) == [0, 0, nothing]
end
