# The operations on values whose types only the run knows: each operation with each value, and with a part of the pairs of values. The comparison `operations` of
# `run-comparisons.jl` takes all pairs.

load_helpers("OperationComparison")

@testset "the operations on values of open types" begin
    actions = list_actions()
    # Each value stands at each place of each operation some times, because the length of the step has no divisor in common with the number of the values.
    chosen = [call for (index, call) in enumerate(actions) if count_action_values(OPEN_ACTIONS[call[1]]) == 1 || rem(index, 16) == 0]
    (; limited, different) = compare_actions(chosen)
    @test different == 0
    @test limited > 0
end

# Julia compares two arrays by their own size and elements, so a method `length` or `getindex` of the program for one of its types has no part in it.
@testset "a comparison of two arrays or tuples calls no `length` and no `getindex` of the program" begin
    text = """
        struct Box
            size::Int
        end
        function Base.length(box::Box, count::Int = 1)
            count > 0 || error("no box")
            return
        end
        function Base.getindex(box::Box, index::Int)
            return
        end
        function Base.getindex(box::Any, index::Box)
            return "none"
        end
        function Base.:(==)(box::Box, other::Box)
            return box.size == other.size + 1
        end
        function is_equal(value::Any, other::Any)::Bool
            return value == other
        end
        function run(argument::String)
            boxes, numbers = [Box(2), Box(3)], [1, 2]
            return string(is_equal(boxes, [Box(1), Box(2)]), is_equal(boxes, [Box(1), Box(3)]), is_equal(boxes, [Box(1)]), is_equal(numbers, [1.0, 2.0]),
                          is_equal((Box(2), argument), (Box(1), argument)), is_equal((1, argument), (1, "other")))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a"]; is_direct) == []
    end
end

# A call of the function as a value reaches the own method only when the program runs, so the error about the keyword is one of the run.
@testset "an own method that misses a keyword has the exception of Julia when its function is a value" begin
    text = """
        struct Mark
            size::Int
        end
        function Base.xor(mark::Mark, count::Int = 1; level::Int)
            return mark.size + count + level
        end
        function call_one(action, value)
            return action(value)
        end
        function call_two(action, value, other)
            return action(value, other)
        end
        function run_one(argument::String)
            if call_one(xor, Mark(1)) === nothing
                return "none"
            end
            return argument
        end
        function run_two(argument::String)
            if call_two(xor, Mark(1), 2) === nothing
                return "none"
            end
            return argument
        end
        function run_numbers(argument::String)
            return string(call_two(xor, 1, 3)::Int, argument)
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run_one" => "a", "run_two" => "a", "run_numbers" => "a"]; is_direct) == []
    end
end

# A call that selects its method has the type above the results of all methods. Two tuples of one size join part by part, so each part that all methods agree on keeps its type.
@testset "the results of the methods of an open call are tuples" begin
    text = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Line <: Shape end
        struct Dot <: Shape end
        function get_pair(box::Box)
            return (box.size, "box")
        end
        function get_pair(line::Line)
            return (2, 1.5)
        end
        function get_pair(dot::Dot)
            return (3, (dot, 'a'))
        end
        function find_pair(box::Box)::Union{Nothing,Tuple{Int,Tuple{Int,String}}}
            if box.size > 1
                return nothing
            end
            return (4, (5, "a"))
        end
        function find_pair(line::Line)
            return (6, (7, 'b'))
        end
        function find_pair(dot::Dot)
            return nothing
        end
        # Two sizes, and one of them has no part.
        function get_parts(shape::Shape)
            return ()
        end
        function get_parts(box::Box)
            return (box.size, box.size)
        end
        function describe(value)
            if value isa String
                return value
            elseif value isa Float64
                return "real"
            end
            return string(value isa Tuple{Dot,Char}, value isa Char)
        end
        function run(argument::String)
            count, all, texts = 0, 0, ""
            for shape in Shape[Box(1), Line(), Dot(), Box(2)]
                pair = get_pair(shape)
                count = count + pair[1]
                size, note = pair
                all = all * 10 + size
                texts = string(texts, describe(note), ";")
                found = find_pair(shape)
                if found !== nothing
                    texts = string(texts, found[1] + found[2][1], describe(found[2][2]), ";")
                end
                parts = get_parts(shape)
                if parts isa Tuple{Int,Int}
                    texts = string(texts, parts[1] + parts[2], ";")
                end
            end
            return string(count, ";", all, ";", texts)
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a"]; is_direct) == []
    end
end

# The object of an index can be a variable or a call. A call runs one time, also when the index has an `end`.
@testset "an `end` in an index of a value of an open type is the last index of this value" begin
    text = """
        struct Own
            value::Int
        end
        struct Word <: AbstractString
            value::String
        end
        function hide(value::Any)::Any
            return value
        end
        function choose(is_list::Bool)::Union{Vector{Int},String}
            if is_list
                return [1, 5]
            end
            return "abé"
        end
        function note_list(calls::Vector{Int}, values::Vector{Int})::Any
            push!(calls, 1)
            return values
        end
        mutable struct Place
            value::Int
        end
        function note_exact_list(calls::Vector{Int}, values::Vector{Int})::Vector{Int}
            push!(calls, 1)
            return values
        end
        function note_place(calls::Vector{Int}, place::Place)::Any
            push!(calls, 1)
            return place
        end
        function note_exact_place(calls::Vector{Int}, place::Place)::Place
            push!(calls, 1)
            return place
        end
        function note_index(calls::Vector{Int}, index::Int)::Int
            push!(calls, 2)
            return index
        end
        function get_same(index::Int)::Int
            return index
        end
        function make_list(count::Int)::Vector{Int}
            list = Int[]
            for number in 1:count
                push!(list, number * 7)
            end
            return list
        end
        function run_variable(argument::String)
            list, parts, word, named = hide([1, 2]), hide((1, 2, 7)), hide(argument), hide((first = 1, last = 9))
            return string(list[end]::Int, " ", parts[end]::Int, " ", word[end]::Char, " ", named[end]::Int, " ", list[end - 1]::Int)
        end
        function run_call(argument::String)
            return string(hide([1, 2])[end]::Int, " ", hide((1, 2, 7))[end]::Int, " ", hide(argument)[end]::Char, " ", hide((first = 1, last = 9))[end]::Int, " ",
                          hide([1, 2, 3])[end - 1]::Int)
        end
        function run_union(argument::String)
            return string(choose(true)[end]::Int, choose(false)[end]::Char)
        end
        function run_part_of_character(argument::String)
            word = hide(String(copy(UInt8[65, 226, 130])))
            return string(ncodeunits(string(word[end]::Char)))
        end
        function run_later_index(argument::String)
            values = [10, 20, 30]
            first, second = values[end], make_list(3)[end]
            return string(first, " ", second, " ", hide([1, 2, 3, 4, 5])[end]::Int, " ", hide([6, 7])[end]::Int)
        end
        function run_loop(argument::String)
            text = argument
            for count in 1:3
                text = string(text, " ", hide(make_list(count))[end]::Int)
            end
            return text
        end
        function run_inner(argument::String)
            return string(hide([4, 5, 6])[get_same(end)]::Int, hide([4, 5, 6])[hide([1, 2])[end]]::Int, hide([4, 5, 6])[hide([1, 2, 3])[end - 1] + end - 3]::Int,
                          (hide([[1, 2], [3, 4, 5]])[end]::Vector{Int})[end])
        end
        function run_read_one_time(argument::String)
            calls = Int[]
            last = note_list(calls, [1, 2, 3])[end]::Int
            return string(length(calls), " ", last)
        end
        function run_write_one_time(argument::String)
            calls, values = Int[], [1, 2, 3]
            note_list(calls, values)[end] = 9
            return string(length(calls), " ", values[2], " ", values[3])
        end
        function run_write_forms(argument::String)
            calls, values, place = Int[], [1, 2, 3], Place(1)
            note_exact_list(calls, values)[end] = 9
            count = length(calls)
            note_list(calls, values)[note_index(calls, 1)] = 8
            note_exact_list(calls, values)[note_index(calls, end - 1)] = 7
            note_list(calls, values)[note_index(calls, end - 1)] = values[end - 1] + 1
            other_count = length(calls)
            note_place(calls, place).value = 5
            first = place.value
            note_exact_place(calls, place).value = 6
            return string(count, other_count, length(calls), " ", values[1], values[2], values[3], " ", first, place.value)
        end
        function run_write_inside(argument::String)
            calls, values = Int[], [1, 2, 3]
            note_place_list(calls, [Place(1), Place(2)])[end].value = length(calls)
            lists = Any[[1, 2], values]
            note_lists(calls, lists)[end][end] = 4
            return string(length(calls), values[3])
        end
        function note_place_list(calls::Vector{Int}, places::Vector{Place})::Any
            push!(calls, 1)
            return places
        end
        function note_lists(calls::Vector{Int}, lists::Vector{Any})::Any
            push!(calls, 1)
            return lists
        end
        function run_write(argument::String)
            values = [1, 2, 3]
            list = hide(values)
            list[end] = 9
            hide(values)[end - 1] = 8
            (hide(values)[end - 2], other) = (7, 6)
            return string(values[1], values[2], values[3], other)
        end
        function add_last(count::Int, first::Int = make_list(count)[end]; other::Int = hide([first, 5])[end - 1]::Int, more::Int = make_list(other)[end] + make_list(count)[end])::Int
            return first * 10000 + other * 1000 + more
        end
        function run_default(argument::String)
            return string(add_last(1), " ", add_last(2, 3), " ", add_last(1; other = 2))
        end
        function give_last(count::Int)::Int
            requires(make_list(count)[end] >= count)
            provides(last -> last == make_list(count)[end] && last > make_list(count)[end - 1])
            list = make_list(count)
            return list[end]
        end
        function run_condition(argument::String)
            return string(give_last(3))
        end
        function run_closure(argument::String)
            get = count -> make_list(count)[end]
            return string(get(4))
        end
        struct Shelf
            size::Int
        end
        function Base.getindex(shelf::Shelf, index::Int)::Int
            return index
        end
        function choose_shelf(is_list::Bool)::Union{Vector{Int},Shelf}
            if is_list
                return [1, 5]
            end
            return Shelf(2)
        end
        function run_shelf(argument::String)
            return string(choose_shelf(true)[end], choose_shelf(false)[1], choose_shelf(false)[end])
        end
        function run_empty(argument::String)
            return string(hide(Int[])[end]::Int)
        end
        function run_empty_text(argument::String)
            return string(hide("")[end]::Char)
        end
        function run_symbol(argument::String)
            return string(hide(:a)[end]::Int)
        end
        function run_nothing(argument::String)
            return string(hide(nothing)[end]::Int)
        end
        function run_own(argument::String)
            return string(hide(Own(1))[end]::Int)
        end
        function run_own_text(argument::String)
            return string(hide(Word("a"))[end]::Char)
        end
        function run_number(argument::String)
            return string(hide(5)[end]::Int)
        end
        """
    calls = [String(found[1]) => "aé" for found in eachmatch(r"function (run_\w+)", text) if !(found[1] in ("run_own_text", "run_number"))]
    for is_direct in (false, true)
        @test find_differences(text, calls; is_direct) == []
    end
    @test [(result.outcome, result.text) for result in run_calls(compile_program(text), ["run_own_text" => "", "run_number" => ""])] ==
          [(Giulia.stopped, "Giulia has no `lastindex` of `Word` yet, and Julia has one"),
           (Giulia.stopped, "Giulia has no `getindex` of `Int64` and `Int64` yet, and Julia has one")]
end

# Only an own method takes two indexes. The place of an `end` among them says which dimension it is in, and an array has one element in each dimension after the first.
@testset "an `end` in the second index of an array is 1, as in Julia" begin
    text = """
        struct Own
            value::Int
        end
        function Base.getindex(items::Vector{Int}, own::Own, index::Int)
            return index * 10 + own.value
        end
        function Base.getindex(items::Vector{Int}, index::Int, own::Own)
            return index * 100 + own.value
        end
        function Base.getindex(items::Vector{Int}, own::Own, index::Int, other::Int)
            return index * 1000 + other
        end
        function Base.setindex!(items::Vector{Int}, value::Int, own::Own, index::Int)
            items[index] = value
            return
        end
        function make_list(calls::Vector{Int})::Vector{Int}
            push!(calls, 1)
            return calls
        end
        function run_variable(argument::String)
            items = [5, 6, 7]
            return string(items[Own(1), end], " ", items[end, Own(2)], " ", items[Own(3), end + 1], " ", items[Own(4), end, end + items[end]])
        end
        function run_call(argument::String)
            calls = [5, 6]
            return string(make_list(calls)[Own(1), end], " ", make_list(calls)[end, Own(2)], " ", length(calls))
        end
        function run_write(argument::String)
            calls = [5, 6]
            make_list(calls)[Own(1), end] = 9
            return string(calls[1], calls[2], calls[3], length(calls))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run_variable" => "", "run_call" => "", "run_write" => ""]; is_direct) == []
    end
    for object in ("hide([1, 2])", "\"ab\"", "(1, 2)")
        type = object == "\"ab\"" ? "String" : object == "(1, 2)" ? "Tuple{Int,Int}" : "Any"
        wrong = text * "function hide(value::Any)::Any\n    return value\nend\nfunction run_wrong(argument::String)\n    return $object[Own(1), end]\nend\n"
        @test_throws "an `end` with two or more indexes needs an array, $(startswith(object, "hide") ? "hide(Any)" : "the value") gives $type" compile_program(wrong)
    end
end
