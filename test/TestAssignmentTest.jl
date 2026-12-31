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
        # The text has the digit of the count and the digit of the limit.
        function run_all(place::String)::String
            count = Int(codeunit(place, 1)) - 48
            limit = Int(codeunit(place, 2)) - 48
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
    @test find_errors(ask_about(text)) == []
    # `behind_a_guard` and `behind_a_loop` read their variable only where the test gave it a value.
    @test find_differences(text, ["run_all" => "$count$limit" for count in 0:4 for limit in 0:3]) == []
end

# The bodies of a function `use_…(item::Item, limit::Int)::Int`. A run reads `size` also where the second value did not run.
const READS_WITHOUT_A_VALUE = [
    "behind_and" => "if limit > 0 && (size = find_size(item); size > limit)\n    return 1\nend\nreturn size",
    "in_else" => "if limit > 0 && (size = find_size(item); size > limit)\n    return 1\nelse\n    return size\nend",
    "in_or" => "if limit > 0 || (size = find_size(item); size > limit)\n    return size\nend\nreturn 1",
    "in_not" => "if !(limit > 0 && (size = find_size(item); size > limit))\n    return size\nend\nreturn 1",
    "behind_break" => "while limit > 9 || (size = find_size(item); size < limit)\n    limit == 5 && break\n    limit = limit + 1\nend\nreturn size",
    "behind_value" => "is_more = limit > 0 && (size = find_size(item); size > limit)\nreturn size",
    "behind_while" => "while limit > 0 && (size = find_size(item); size > limit)\n    limit = limit - 1\nend\nreturn size",
]

@testset "a read where the second value did not run is an `UndefVarError`, as in Julia" begin
    functions = join("function use_$name(item::Item, limit::Int)::Int\n$body\nend\nfunction run_$name(item::Item, limit::Int)::String\n    try\n        return string(use_$name(item, limit))\n" *
                     "    catch exception\n        return exception isa UndefVarError && exception.var === :size ? \"no size\" : \"other\"\n    end\nend\n" for (name, body) in READS_WITHOUT_A_VALUE)
    calls = join("    push!(texts, run_$name(item, limit))\n" for (name, _) in READS_WITHOUT_A_VALUE)
    text = TEST_ASSIGNMENT_HEAD * functions * """
        # The text has the digit of the count and the digit of the limit.
        function run_all(place::String)::String
            item = Item("item", Any[1 for _ in 1:(Int(codeunit(place, 1)) - 48)])
            limit = Int(codeunit(place, 2)) - 48
            texts = String[]
        $calls    return join_texts(texts, ", ")
        end
        """
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, ["run_all" => "$count$limit" for count in 0:4 for limit in 0:3]) == []
end
