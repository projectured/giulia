# A variable that the second value of `&&` or `||` gives a value, as in `if is_open && (size = find_size(); size > 0)`. It has a value where the test says that this second value ran. Each run is
# compared with stock Julia.

load_helpers("KeptObjects", "LanguageRun", "LanguageText", "LanguageComparison")

const TEST_ASSIGNMENT_HEAD = TEXT_FUNCTIONS * """
    struct Item
        name::String
        parts::Vector{Any}
    end
    function find_size(item::Item)::Int
        return length(item.parts)
    end
    """

# The bodies of a function `run_…(item::Item, limit::Int)::String`.
const TEST_ASSIGNMENTS = [
    "and" => "if limit > 0 && (size = find_size(item); size > limit)\n    return string(\"more \", size)\nend\nreturn \"none\"",
    "or" => "if limit > 2 || (size = find_size(item); size > limit)\n    return \"right\"\nelse\n    return string(\"wrong \", size)\nend",
    "end_of_block" => "limit > 2 || (size = find_size(item); size > limit) || return string(\"not more \", size)\nreturn \"right\"",
    "behind_a_guard" => "if !(limit > 0 && (size = find_size(item); size > limit))\n    return \"wrong\"\nend\nreturn string(\"more \", size)",
    "third_value" => "if (limit > 0 && (size = find_size(item); size > limit)) && size < 4\n    return string(\"between \", size)\nend\nreturn \"outside\"",
    "or_behind_and" => "if !(limit > 0) || (size = find_size(item); size == limit) || size > 3\n    return \"right\"\nend\nreturn string(\"wrong \", size)",
    "both_ways" => "if (limit > 1 && (size = 1; true)) || (size = find_size(item); size > limit)\n    return string(\"right \", size)\nend\nreturn string(\"wrong \", size)",
    "value" => "is_more = (limit > 1 && (size = 1; true)) || (size = find_size(item); true)\nreturn string(is_more, size)",
    "choice" => "return limit > 0 && (size = find_size(item); size > limit) ? string(\"more \", size) : \"none\"",
    "loop" => "count = 0\nwhile count < limit && (next = count + 1; next < 3)\n    count = next\nend\nreturn string(count)",
    "behind_a_loop" => "count = 0\nwhile count > limit || (next = count + 1; next < 3)\n    count = count + 1\n    count > 5 && return \"far\"\nend\nreturn string(count, \" \", next)",
    "open_value" => "if length(item.parts) == 2 && (first = item.parts[1]; first isa Item && length(first.parts) <= limit)\n    return first.name\nend\nreturn \"no item\"",
    "two_values" => "if limit > 0 && ((size, name) = (find_size(item), item.name); size > limit) && (last = item.parts[size]; last isa Int)\n    return string(name, size, last + 1)\nend\nreturn \"none\"",
]

@testset "a variable of a test has a value where the test says so, as in Julia" begin
    functions = join("function run_$name(item::Item, limit::Int)::String\n$body\nend\n" for (name, body) in TEST_ASSIGNMENTS)
    calls = join("    push!(texts, run_$name(item, limit))\n" for (name, _) in TEST_ASSIGNMENTS)
    text = TEST_ASSIGNMENT_HEAD * functions * """
        function run_all(count::Int, limit::Int)::String
            parts = Any[]
            count > 0 && push!(parts, Item("inner", Any[1]))
            for number in 2:count
                push!(parts, number)
            end
            item = Item("outer", parts)
            texts = String[]
        $calls    return join_texts(texts, ", ")
        end
        """
    @test isempty(find_errors(ask_about(text)))
    stock = Module()
    Base.include_string(stock, text)
    places = [(count, limit) for count in 0:4 for limit in 0:3]
    results = run_calls(compile_program(text), ["run_all" => place for place in places])
    for (place, result) in zip(places, results)
        # `behind_a_guard` and `behind_a_loop` read their variable only where the test gave it a value.
        @test (place, result.text) == (place, Base.invokelatest(stock.run_all, place...))
    end
end

@testset "a read where the second value can stay without a run is an error" begin
    find_messages(body) = read_text("function use(item::Item, limit::Int)::Int\n$body\nend\n").error_messages
    for body in (
            "if limit > 0 && (size = find_size(item); size > limit)\n    return 1\nend\nreturn size",
            "if limit > 0 && (size = find_size(item); size > limit)\n    return 1\nelse\n    return size\nend",
            "if limit > 0 || (size = find_size(item); size > limit)\n    return size\nend\nreturn 1",
            "if !(limit > 0 && (size = find_size(item); size > limit))\n    return size\nend\nreturn 1",
            "while limit > 9 || (size = find_size(item); size < limit)\n    limit == 5 && break\n    limit = limit + 1\nend\nreturn size",
            "is_more = limit > 0 && (size = find_size(item); size > limit)\nreturn size",
            "while limit > 0 && (size = find_size(item); size > limit)\n    limit = limit - 1\nend\nreturn size")
        @test find_messages(body) == ["a path reads size before it has a value"]
    end
end
