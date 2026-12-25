# The conditions, the measures and the declarations of a method with type parameters, in its exact codes and in its general code. Each call runs two times: with values of exact types, and
# with values whose types only the run knows. Both runs come to the same end, with the same text.

load_helpers("LanguageRun", "LanguageText")

const HIDDEN_VALUES = TEXT_FUNCTIONS * """
    function hide(value)::Any
        return value
    end
    """

"The result of a run, with one text for the methods of an exact code and of a general code."
get_end(result) = (result.outcome, replace(result.text, r" with [\w#]+ = [^`]*`" => "`", " for a call that selects in the run`" => "`"), result.exception)

"""
The ends of some calls, each a name with its values as texts. Each one runs with the values themselves and with `hide(…)` around each value, and a difference between the two runs is a
failure of the test.
"""
function run_both_ways(definitions, calls)
    texts = map(enumerate(calls)) do (index, (name, values))
        hidden = join(("hide($value)" for value in values), ", ")
        "function run_exact_$index(text::String)::String\n return make_number_text($name($(join(values, ", "))))\nend\n" *
        "function run_hidden_$index(text::String)::String\n return make_number_text($name($hidden))\nend\n"
    end
    program = compile_program(HIDDEN_VALUES * definitions * join(texts); safety_level = 2)
    results = run_calls(program, ["run_$(kind)_$index" => "abc" for kind in ("exact", "hidden") for index in eachindex(calls)])
    ends = get_end.(results)
    count = length(calls)
    @test [calls[index] => (ends[index], ends[count+index]) for index in 1:count if ends[index] != ends[count+index]] == []
    return [(text, exception) for (_, text, exception) in ends[1:count]]
end

@testset "a requires and a provides of a general code" begin
    ends = run_both_ways("""
        mutable struct Queue{T}
            values::Vector{T}
            size::Int
        end
        function has_size(values::Vector{T}, size::Int)::Bool where {T}
            return length(values) == size
        end
        function get_sized(values::Vector{T}, size::Int) where {T}
            requires(has_size(values, size))
            return length(values)
        end
        function put!(queue::Queue{T}, value::T, count::Int) where {T}
            requires(length(queue.values) + count <= queue.size)
            provides(result -> result <= 3)
            for index in 1:count
                push!(queue.values, value)
            end
            return length(queue.values)
        end
        function find_first(values::Vector{T}, test::F)::Int where {T,F}
            requires(length(values) > 0 && test(values[1]))
            return length(values)
        end
        """, [("get_sized", ["[1.5]", "1"]), ("get_sized", ["[1.5]", "2"]), ("put!", ["Queue{Int}([1], 9)", "2", "1"]), ("put!", ["Queue{String}([\"a\"], 1)", "\"b\"", "1"]),
              ("put!", ["Queue{Int}([1], 9)", "2", "3"]), ("find_first", ["[2]", "(value::Int) -> value > 1"]), ("find_first", ["[1]", "(value::Int) -> value > 1"]),
              ("find_first", ["Int[]", "(value::Int) -> value > 1"])])
    first = "the caller broke `length(values) > 0 && test(values[1])` of `find_first(Vector{T}, F)`"
    @test ends == [("1", ""), ("the caller broke `has_size(values, size)` of `get_sized(Vector{T}, Int)`", "ConditionError"), ("2", ""),
                   ("the caller broke `length(queue.values) + count <= queue.size` of `put!(Queue{T}, T, Int)`", "ConditionError"),
                   ("`put!(Queue{T}, T, Int)` broke its `result <= 3`, with result = 4", "ConditionError"), ("1", ""), (first, "ConditionError"), (first, "ConditionError")]
end

@testset "the condition of a struct in a general code" begin
    # `Box` has one condition for all its types, `Pile` has one for some of them, and `Case` has a limit.
    ends = run_both_ways("""
        mutable struct Box{T}
            items::Vector{T}
            count::Int
        end
        maintains(Box, box -> box.count <= length(box.items))
        struct Pile{T}
            items::Vector{T}
        end
        maintains(Pile{Int}, pile -> length(pile.items) < 3)
        maintains(Pile{String}, pile -> length(pile.items) < 4)
        struct Case{T<:Number}
            items::Vector{T}
            count::Int
        end
        maintains(Case, box -> box.count <= length(box.items))
        struct Held{T}
            value::T
            size::Int
        end
        maintains(Held, held -> held.value == held.value && held.size > 0)
        struct Filter{T,F}
            values::Vector{T}
            test::F
        end
        maintains(Filter, filter -> length(filter.values) == 0 || filter.test(filter.values[1]))
        function add!(box::Box{T}, item::T, count::Int) where {T}
            push!(box.items, item)
            box.count = box.count + count
            return box.count
        end
        function make_box(items::Vector{T}, count::Int) where {T}
            return Box{T}(items, count).count
        end
        function make_pile(items::Vector{T}) where {T}
            return length(Pile{T}(items).items)
        end
        function grow!(pile::Pile{T}, item::T) where {T}
            push!(pile.items, item)
            return length(pile.items)
        end
        function make_case(items::Vector{T}, count::Int) where {T<:Integer}
            return Case{T}(items, count).count
        end
        function drop!(box::Case{T}) where {T<:Integer}
            pop!(box.items)
            return length(box.items)
        end
        function wrap(value::T, size::Int) where {T}
            return Held{T}(value, size).size
        end
        function make_filter(values::Vector{T}, test::F)::Int where {T,F}
            return length(Filter{T,F}(values, test).values)
        end
        """, [("add!", ["Box{String}([\"a\"], 1)", "\"b\"", "1"]), ("add!", ["Box{Int}([1], 1)", "2", "2"]), ("make_box", ["[1]", "1"]), ("make_box", ["[1]", "2"]),
              ("make_pile", ["[1, 2]"]), ("make_pile", ["[1, 2, 3]"]), ("make_pile", ["[\"a\", \"b\", \"c\"]"]), ("make_pile", ["[1.5, 2.5, 3.5, 4.5]"]),
              ("grow!", ["Pile{Int}([1])", "2"]), ("grow!", ["Pile{Int}([1, 2])", "3"]), ("grow!", ["Pile{Float64}([1.5, 2.5, 3.5])", "3.5"]),
              ("make_case", ["[1]", "1"]), ("make_case", ["[1]", "2"]), ("drop!", ["Case{Int}([1, 2], 1)"]), ("drop!", ["Case{Int}([1], 1)"]),
              ("wrap", ["\"a\"", "1"]), ("wrap", ["\"a\"", "0"]), ("make_filter", ["[2]", "(value::Int) -> value > 1"]), ("make_filter", ["Int[]", "(value::Int) -> value > 1"])])
    @test first.(ends[[1, 2, 7, 11]]) == ["2", "`add!(Box{T}, T, Int)` broke `box.count <= length(box.items)` of `Box`, with box = Box{Int64}([1, 2], 3)", "3", "4"]
    @test findall(==("ConditionError"), last.(ends)) == [2, 4, 6, 10, 13, 15, 17]
    @test count(==(""), last.(ends)) == 12
end

@testset "the measures and the declarations of a general code" begin
    ends = run_both_ways("""
        function count_down(values::Vector{T}, count::Int)::Int where {T}
            declares(ends, measure = length(values) + count)
            if count <= 0
                return length(values)
            end
            return count_down(values, count - 1)
        end
        function count_same(values::Vector{T}, count::Int)::Int where {T}
            declares(ends, measure = length(values))
            if count <= 0
                return length(values)
            end
            return count_same(values, count - 1)
        end
        function drain!(values::Vector{T}, step::Int) where {T}
            while length(values) > 0
                declares(ends, measure = length(values))
                if step > 0
                    pop!(values)
                end
            end
            return length(values)
        end
        """, [("count_down", ["[1.5]", "3"]), ("count_same", ["[1.5]", "0"]), ("count_same", ["[1.5]", "1"]), ("drain!", ["[1, 2]", "1"]), ("drain!", ["[1, 2]", "0"])])
    @test last.(ends) == ["", "", "DeclarationError", "", "DeclarationError"]
end

# Only the run finds the method `change!`, so the general code has no error, and nothing is known about what its condition changes. Each exact code has the error.
@testset "a general code runs a condition that it can not check" begin
    change = "function change!(values::Vector{Int})\n push!(values, 1)\n return true\nend\n"
    use(body) = HIDDEN_VALUES * change * "function use(text::String)\n return make_number_text($body)\nend\n"
    open = "function count_all(values::Vector{T}) where {T}\n requires(change!(values))\n return length(values)\nend\n"
    program = compile_program(open * use("count_all(hide([1]))"); safety_level = 2)
    @test only(run_calls(program, ["use" => ""])).text == "2"
    summary = Compiler.read_summary(get_answer(ask_about(open * use("count_all(hide([1]))")), Compiler.ASK_SUMMARY, "count_all(Vector) where {*}"))
    @test summary.values[[Compiler.FACT_READS_ONLY, Compiler.FACT_NO_OUTSIDE_EFFECT, Compiler.FACT_SAME_RESULT, Compiler.FACT_ENDS]] == fill(Compiler.FACT_UNKNOWN, 4)
    error = "a `requires` keeps `reads_only` of `condition`, and this call can change values: in change!(Vector{Int}), `push!` changes a value"
    @test_throws error compile_program(open * use("count_all([1])"))
    declared = "function read_all(values::Vector{T}) where {T}\n declares(reads_only)\n change!(values)\n return length(values)\nend\n"
    program = compile_program(declared * use("read_all(hide([1]))"); safety_level = 2)
    @test only(run_calls(program, ["use" => ""])).exception == "DeclarationError"
    # The type of `others` is exact in each code of the method, so the general code has the error too.
    sure = "function count_all(values::Vector{T}, others::Vector{Int}) where {T}\n requires(change!(others))\n return length(values)\nend\n"
    @test_throws replace(error, "change values" => "change others") compile_program(sure * use("count_all(hide([1]), [1])"))
end

# The code asks for the facts of the method when it gives an array of a struct with a condition to another method. The new array has no element whose size the facts could count.
@testset "a general code with `$body` checks the condition of a struct" for body in ("list = T[]", "pile.items = T[]", "list = T[3]", "list = Vector{T}(undef, 0)")
    make_program(condition) = """
        mutable struct Pile{T}
            items::Vector{T}
        end
        maintains($condition)
        function change!(pile::Pile{T}) where {T}
            push!(pile.items, 3)
            $body
            return length(pile.items)
        end
        function hide(value)::Any
            return value
        end
        function use(text::String)
            return string(change!(hide(Pile([1]))))
        end
        """
    for (condition, text) in ["Pile{Int}, pile -> length(pile.items) < 9" => body == "pile.items = T[]" ? "0" : "2", "Pile, pile -> length(pile.items) < 9" => body == "pile.items = T[]" ? "0" : "2"]
        @test only(run_calls(compile_program(make_program(condition); safety_level = 2), ["use" => ""])).text == text
    end
    body == "pile.items = T[]" && continue
    @test contains(only(run_calls(compile_program(make_program("Pile{Int}, pile -> length(pile.items) < 2"); safety_level = 2), ["use" => ""])).text, "broke `length(pile.items) < 2`")
end
