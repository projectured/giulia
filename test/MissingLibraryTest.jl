# The functions of `library/missing.gl`: `missing`, `ismissing`, `nonmissingtype`, `coalesce` and `skipmissing`. A program calls each of them with random lists, with known and with open types, and
# stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const MISSING_LIBRARY = join(map(read_library_group, ["missing.gl", "pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "order.gl", "number.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "type.gl", "substring.gl"]), "\n")

const MISSING_LIBRARY_PROGRAM = """
    struct Point
        x::Int
        y::Float64
    end
    function hide(value)::Any
        return value
    end
    function read_numbers(text::String)::Vector{Int}
        numbers = Int[]
        number = 0
        for character in text
            if character == ' '
                push!(numbers, number)
                number = 0
            else
                number = number * 10 + (Int(character) - 48)
            end
        end
        return numbers
    end
    # A third of the items is `missing`.
    function make_items(make::F, ::Type{T}, numbers::Vector{Int})::Vector{T} where {F, T}
        items = T[]
        for number in numbers
            if number % 3 == 0
                push!(items, missing)
            else
                push!(items, make(number)::T)
            end
        end
        return items
    end
    function make_open(number::Int)::Any
        kind = number % 5
        if kind == 0
            return nothing
        elseif kind == 1
            return number
        elseif kind == 2
            return string(number)
        elseif kind == 3
            return Point(number, 0.5)
        end
        return Any[missing, number]
    end
    # The item at a place without the items that are `missing`, or why there is none.
    function show_item(items, place)::String
        try
            return string(skipmissing(items)[place])
        catch exception
            if exception isa MissingException
                return string(exception.msg)
            end
            return string(typeof(exception))
        end
    end
    # What each function gives for a list. The list can have an open type.
    function describe(items)
        texts = [string(items), string(skipmissing(items)), string(isempty(skipmissing(items))), string(collect(skipmissing(items))), string(typeof(collect(skipmissing(items)))),
                 string(eltype(skipmissing(items))), string(eltype(typeof(skipmissing(items)))), string(nonmissingtype(eltype(items)))]
        for item in skipmissing(items)
            push!(texts, string(item, ismissing(item)))
        end
        for place in 0:min(length(items) + 1, 6)
            push!(texts, show_item(items, place))
        end
        for item in items
            push!(texts, string(ismissing(item), coalesce(item), coalesce(item, 1), coalesce(item, nothing, 1), coalesce(missing, item, missing, 'a'), coalesce(item, item)))
        end
        return join_texts(texts, "; ")
    end
    function run_lists(text::String)
        numbers = read_numbers(text)
        whole = make_items(number -> number, Union{Missing,Int}, numbers)
        real = make_items(number -> number / 4, Union{Missing,Float64}, numbers)
        texts = make_items(number -> string(number), Union{Missing,Nothing,String}, numbers)
        points = make_items(number -> Point(number, 1.5), Union{Missing,Point}, numbers)
        others = make_items(make_open, Any, numbers)
        parts = [describe(whole), describe(real), describe(texts), describe(points), describe(others), describe(numbers), describe(fill_missing(length(numbers)))]
        for list in Any[whole, real, texts, points, others, numbers, fill_missing(length(numbers))]
            push!(parts, describe(hide(list)))
        end
        return join_texts(parts, "\\n")
    end
    function fill_missing(count::Int)
        items = Missing[]
        for index in 1:count
            push!(items, missing)
        end
        return items
    end
    # A loop over the items that are there knows their type.
    function add_items(items::Vector{Union{Missing,Int}})::Int
        total = 0
        for item in skipmissing(items)
            total = total + item
        end
        return total
    end
    function run_sums(text::String)
        items = make_items(number -> number, Union{Missing,Int}, read_numbers(text))
        total = add_items(items)
        count = 0
        for item in items
            if !ismissing(item)
                count = count + 1
            end
            total = total + coalesce(item, 100)
        end
        push!(items, 7)
        return string(total, " ", count, " ", add_items(items))
    end
    function run_types(text::String)
        types = Type[Missing, Int, Nothing, Any, Point, Union{Missing,Int}, Union{Missing,Nothing}, Union{Missing,Nothing,Int}, Union{Missing,Point}, Union{Nothing,Int}, Vector{Union{Missing,Int}}, Union{}]
        texts = [string(nonmissingtype(Union{Missing,Int})), string(nonmissingtype(Int)), string(nonmissingtype(Missing) === Union{}), string(ismissing(missing), ismissing(nothing), ismissing(hide(missing))),
                 sprint(showerror, MissingException("no value")), string(coalesce()), string(coalesce(missing)), string(coalesce(missing, missing, missing, missing)), string(coalesce(nothing, 1))]
        for type in types
            push!(texts, string(nonmissingtype(type)))
        end
        return join_texts(texts, "; ")
    end
    """

"Random numbers as a text, with a space behind each one."
draw_numbers(random) = join(string(rand(random, 0:rand(random, (5, 40, 1000))), " ") for _ in 1:rand(random, 0:rand(random, (3, 8, 30))))

@testset "the functions give what those of stock Julia give" begin
    random = MersenneTwister(1)
    texts = ["", "0 ", "3 6 ", "1 ", "1 2 3 4 ", "3 1 3 3 2 3 ", (draw_numbers(random) for _ in 1:15)...]
    calls = [name => text for name in ("run_lists", "run_sums", "run_types") for text in texts]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(MISSING_LIBRARY, TEXT_FUNCTIONS, MISSING_LIBRARY_PROGRAM); is_direct), TEXT_FUNCTIONS * MISSING_LIBRARY_PROGRAM, calls) == []
    end
end

@testset "the compiler knows the type of the result" begin
    program = ask_about("$MISSING_LIBRARY\n" * """
        function choose_size(size::Union{Missing,Int})
            return coalesce(size, 400)
        end
        function list_sizes(sizes::Vector{Union{Missing,Int}})
            return collect(skipmissing(sizes))
        end
        function find_name(names::Vector{Union{Missing,String}})
            for name in skipmissing(names)
                return name
            end
            return "none"
        end
        function is_known(size::Union{Missing,Int})
            return !ismissing(size)
        end
        """)
    @test find_errors(program) == []
    types = ["find_name(Vector{Union{Missing,String}})" => "String", "is_known(Union{Missing,Int})" => "Bool",
             "choose_size(Union{Missing,Int})" => "Any", # The run selects the method of `coalesce` for a union, so the result is open.
             "list_sizes(Vector{Union{Missing,Int}})" => "Vector"] # The type of the items comes from a call of `nonmissingtype` in the run.
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

@testset "the smallest and the largest value beside `missing`" begin
    functions = """
        function hide(value)::Any
            return value
        end
        function show_result(run)::String
            try
                return repr(run())
            catch exception
                return string("throws ", typeof(exception))
            end
        end
        """
    # Julia gives `missing`, so the run ends, and no `catch` takes the end.
    ends = ["min(1, missing)", "min(missing, 2.5)", "min(\"a\", missing)", "min(missing, nothing)", "min(hide(1), hide(missing))", "max(1, missing)", "max(missing, \"a\")", "max(hide(missing), hide(2))", "minimum([1, missing])",
            "minimum((1, missing))", "minimum(Any[missing, 3, 1])", "minimum(x -> x === 1 ? missing : x, [1, 2])", "maximum([1, missing])", "extrema([1, missing])", "reduce(min, [1, missing])", "foldl(max, [missing, 1])"]
    # `argmin` gives a place, and `missing` is less than each other value there. An order by `isless` has `missing` as the largest value.
    values = ["argmin([1, missing])", "argmin([missing, 1, missing])", "argmin([1.5, NaN, missing])", "argmin([NaN, missing, NaN])", "argmin([1.5, NaN, 2.5])", "argmin(x -> x, Any[2, missing, 1])", "argmin((3, missing))", "sort([missing, 2, 1])",
              "sort(Union{}[])", "min(missing, missing)", "min(Int8(1), UInt8(2))", "max(1, 2.5)", "min(\"a\", \"b\")", "minimum([missing])"]
    # Julia knows no first number for the type `Union{}`, but it does for the type of each other list without items.
    for list in ("Union{}[]", "hide(Union{}[])", "Any[]", "Int[]", "hide(Bool[])")
        append!(values, ["$call$list)" for call in ("sum(", "sum(identity, ", "sum(abs, ", "reduce(+, ", "reduce(*, ", "foldl(+, ", "foldr(+, ", "mapreduce(abs, +, ", "mapreduce(abs, max, ", "mapreduce(identity, *, ", "maximum(", "reduce(min, ")])
    end
    append!(values, ["prod(Union{}[])", "prod(Int[])", "sum(x for x in Union{}[] if true)", "sum(Set(Union{}[]))", "sum(view(Union{}[], 1:0))", "sum(values(Dict{Int,Union{}}()))", "sum(Union{}[]; init = 0)", "any(Union{}[])", "all(Union{}[])",
                     "count(isodd, Union{}[])", "first(Union{}[])", "last(Union{}[])", "only(Union{}[])", "join(Union{}[], \", \")"])
    texts = [ends; values]
    program = functions * join("function run_$index(text::String)::String\n    return show_result(() -> $text)\nend\n" for (index, text) in enumerate(texts))
    results = run_calls(compile_program(MISSING_LIBRARY * join(map(read_library_group, ["range.gl", "sum.gl", "iterator.gl", "generator.gl", "fold.gl", "some.gl", "power.gl", "search.gl", "trim.gl", "view.gl", "conversion.gl"]), "\n") * program), ["run_$index" => "" for index in eachindex(texts)])
    is_end(result) = result.outcome == Giulia.stopped && (contains(result.text, "gives `missing` in Julia") || contains(result.text, r"^Giulia has no `<` of .*`Missing`.* yet"))
    @test [text => result.text for (text, result) in zip(ends, results) if !is_end(result)] == []
    julia_module = define_in_julia(program)
    expected = [Base.invokelatest(getglobal(julia_module, Symbol("run_$index")), "") for index in length(ends)+1:length(texts)]
    @test [result.text for result in results[length(ends)+1:end]] == expected
end
