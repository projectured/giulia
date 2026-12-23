# Scoped values: the first value, the values of a `with`, and what comes back after it, compared with stock Julia.

load_helpers("Example", "LanguageRun", "LanguageText", "NewServerUse")

const SCOPED_TEXT = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        y::Float64
    end
    struct Empty
    end
    mutable struct Log
        lines::Vector{String}
        outer::Union{Log, Nothing}
    end
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Label <: Shape
        text::String
    end
    struct NotFound <: Exception
        place::Int
    end

    const DEPTH = ScopedValue(0)
    const SCALE = ScopedValue{Float64}(1.5)
    const IS_ON = ScopedValue(false)
    const LETTER = ScopedValue('a')
    const KIND = ScopedValue(:none)
    const TITLE = ScopedValue("no title")
    const LOG = ScopedValue{Union{Log, Nothing}}(nothing)
    const NUMBERS = ScopedValue{Union{Vector{Int}, Nothing}}(nothing)
    const POINT = ScopedValue{Union{Point, Nothing}}(nothing)
    const VALUE = ScopedValue{Any}(7)
    const ACTION = ScopedValue{Union{Function, Nothing}}(nothing)
    const EMPTY = ScopedValue(nothing)
    const SHAPE = ScopedValue{Union{Shape, Nothing}}(nothing)
    const PAIR = ScopedValue{Union{Tuple{Int, String}, Nothing}}(nothing)
    const HELD = ScopedValue{Union{WeakRef, Nothing}}(nothing)

    function show_number(number::Int)
        return make_number_text(number)
    end
    function show_value(value)
        if value isa Int
            return show_number(value)
        elseif value isa String
            return value
        elseif value === nothing
            return "nothing"
        elseif value isa Point
            return combine_texts(["point ", show_number(value.x)])
        elseif value isa Vector{Int}
            return combine_texts(["numbers ", show_number(length(value))])
        elseif value isa Empty
            return "empty"
        end
        return "another value"
    end
    function get_depth()
        return DEPTH[]
    end
    # A large method is no copy in its callers.
    function describe_all()
        texts = [show_number(DEPTH[]), show_number(Int(SCALE[] * 10.0)), show_number(Int(IS_ON[])), show_number(Int(UInt32(LETTER[])))]
        if KIND[] === :none
            push!(texts, "none")
        else
            push!(texts, "some")
        end
        push!(texts, TITLE[])
        push!(texts, show_value(VALUE[]))
        push!(texts, show_value(POINT[]))
        push!(texts, show_value(NUMBERS[]))
        push!(texts, show_value(EMPTY[]))
        return join_texts(texts, " ")
    end

    function run_first(text::String)
        return describe_all()
    end
    function run_with(text::String)
        before = describe_all()
        inside = with(DEPTH => ncodeunits(text), SCALE => 2.5, IS_ON => true, LETTER => 'z', KIND => :some, TITLE => text) do
            return describe_all()
        end
        return join_texts([before, inside, describe_all()], "; ")
    end
    function run_open(text::String)
        numbers = [1, 2, 3]
        inside = with(VALUE => text, POINT => Point(4, 0.5), NUMBERS => numbers) do
            inner = with(describe_all, VALUE => Point(9, 1.0), NUMBERS => nothing)
            return join_texts([describe_all(), inner], ", ")
        end
        other = with(describe_all, VALUE => Empty())
        return join_texts([inside, other, with(describe_all, VALUE => nothing)], "; ")
    end
    function run_nested(text::String)
        texts = String[]
        with(DEPTH => 1) do
            push!(texts, show_number(get_depth()))
            with(DEPTH => DEPTH[] + 1, TITLE => "inner") do
                push!(texts, show_number(get_depth()))
                push!(texts, TITLE[])
                with(() -> push!(texts, show_number(DEPTH[] * 10)), DEPTH => DEPTH[] + ncodeunits(text))
                push!(texts, show_number(get_depth()))
            end
            push!(texts, show_number(get_depth()))
            push!(texts, TITLE[])
        end
        push!(texts, show_number(get_depth()))
        return join_texts(texts, " ")
    end
    # The recursion of the plan: each call gives the next one another value.
    function descend(limit::Int)::Int
        if DEPTH[] >= limit
            return DEPTH[]
        end
        found = with(() -> descend(limit), DEPTH => DEPTH[] + 1)
        return found * 2 + DEPTH[]
    end
    function run_recursion(text::String)
        return show_number(descend(ncodeunits(text) + 5))
    end
    # The values of the pairs come before the call, and they see the values before.
    function run_order(text::String)
        texts = String[]
        note = (name::String, value::Int) -> begin
            push!(texts, combine_texts([name, show_number(DEPTH[])]))
            return value
        end
        make_function = () -> begin
            push!(texts, "function")
            return () -> push!(texts, combine_texts(["call", show_number(DEPTH[])]))
        end
        with(make_function(), DEPTH => note("a", 5)::Int, TITLE => combine_texts(["t", show_number(note("b", 6)::Int)]))
        return join_texts(texts, " ")
    end
    function add_line!(line::String)
        log = LOG[]
        if log !== nothing
            push!(log.lines, line)
        end
    end
    function run_log(text::String)
        log = Log(String[], nothing)
        add_line!("lost")
        with(LOG => log) do
            add_line!("one")
            around = LOG[]
            inner = Log(String[], nothing)
            if around isa Log
                inner.outer = around
            end
            with(LOG => inner) do
                add_line!("two")
                current = LOG[]
                if current isa Log
                    outer = current.outer
                    if outer isa Log
                        push!(outer.lines, "three")
                    end
                end
            end
            add_line!(show_number(length(inner.lines)))
        end
        add_line!("lost")
        return join_texts(log.lines, " ")
    end
    # A closure reads the value at the time of its call, and not the one of the place where it was made.
    function run_closure(text::String)
        read = () -> DEPTH[]
        made = with(DEPTH => 3) do
            return () -> DEPTH[]
        end
        inside = with(DEPTH => 4) do
            return show_number(read() * 10 + made())
        end
        return combine_texts([inside, " ", show_number(read() * 10 + made())])
    end
    function call_action(value::Int)
        action = ACTION[]
        if action === nothing
            return value
        end
        return action(value)::Int
    end
    function run_action(text::String)
        size = ncodeunits(text)
        first = call_action(5)
        second = with(() -> call_action(5), ACTION => (value::Int) -> value * size)
        return show_number(first * 1000 + second)
    end
    function run_effect(text::String)
        count = 0
        with(DEPTH => 2) do
            count = count + DEPTH[]
        end
        with(DEPTH => 3) do
        end
        with(() -> nothing, DEPTH => 3)
        result = with(() -> nothing, DEPTH => 3)
        if result === nothing
            count = count + 100
        end
        return show_number(count + DEPTH[])
    end
    function run_loop(text::String)
        total = 0
        for index in 1:10
            total = total + with(() -> get_depth() * index, DEPTH => index)
        end
        return show_number(total + DEPTH[])
    end
    # A `return` inside of the closure ends the closure, and one around the `with` ends the method after it.
    function find_first(limit::Int)
        for index in 1:10
            found = with(DEPTH => index) do
                if DEPTH[] * DEPTH[] > limit
                    return true
                end
                return false
            end
            if found
                return index * 10 + DEPTH[]
            end
        end
        return 0
    end
    function run_return(text::String)
        return show_number(find_first(ncodeunits(text) * 20))
    end
    function get_size(box::Box)
        return box.size
    end
    function get_size(label::Label)
        return ncodeunits(label.text)
    end
    function run_shape(text::String)
        read = () -> begin
            shape = SHAPE[]
            if shape === nothing
                return 0
            end
            return get_size(shape)
        end
        return show_number(read() * 100 + with(read, SHAPE => Box(3)) * 10 + with(read, SHAPE => Label(text)))
    end
    # A tuple is a value of a scoped value, also in the place of an open type, and a `with` gives a tuple.
    function describe_pair()
        pair = PAIR[]
        value = VALUE[]
        text = "no pair"
        if pair !== nothing
            text = combine_texts([show_number(pair[1]), pair[2]])
        end
        if value isa Tuple{Int, Int}
            return combine_texts([text, " ", show_number(value[1] * value[2])])
        end
        return text
    end
    function run_tuple(text::String)
        size, inside = with(PAIR => (ncodeunits(text), text), VALUE => (3, 4)) do
            return ncodeunits(text) + 1, describe_pair()
        end
        number, word = with(() -> (NUMBERS[], describe_pair()), PAIR => (size, "b"))
        return join_texts([show_number(size), inside, word, describe_pair(), show_number(Int(number === nothing))], "; ")
    end
    # A scoped value holds the weak reference, and nothing holds its object.
    function run_weak(text::String)
        numbers = [ncodeunits(text)]
        found = with(HELD => WeakRef(numbers)) do
            held = HELD[]
            if held isa WeakRef
                value = held.value
                if value isa Vector{Int}
                    return value[1] + 1
                end
            end
            return -1
        end
        return show_number(found + length(numbers))
    end

    # -------------------------------------------------------------------------------------------------------------------------- exceptions

    function throw_at(limit::Int)
        if DEPTH[] == limit
            throw(NotFound(DEPTH[]))
        end
        return DEPTH[]
    end
    function run_catch(text::String)
        texts = String[]
        for limit in 0:4
            try
                with(DEPTH => 1) do
                    push!(texts, show_number(throw_at(limit)))
                    with(DEPTH => 2, TITLE => "two") do
                        push!(texts, show_number(throw_at(limit)))
                        try
                            with(() -> throw_at(limit), DEPTH => 3)
                        catch exception
                            push!(texts, combine_texts(["caught ", show_number(DEPTH[]), " ", TITLE[]]))
                        end
                        push!(texts, show_number(throw_at(limit)))
                    end
                    push!(texts, show_number(throw_at(limit)))
                end
            catch exception
                push!(texts, combine_texts(["outer ", show_number(DEPTH[]), " ", TITLE[]]))
            end
            push!(texts, show_number(DEPTH[]))
        end
        return join_texts(texts, " ")
    end
    function run_finally(text::String)
        texts = String[]
        try
            with(DEPTH => 5) do
                try
                    with(() -> div(1, ncodeunits(text)), DEPTH => 6)
                finally
                    push!(texts, show_number(DEPTH[]))
                end
                push!(texts, "after")
            end
        catch
            push!(texts, combine_texts(["caught ", show_number(DEPTH[])]))
        end
        return join_texts(texts, " ")
    end
    # The `try` and the `with` are in one method, in both orders.
    function run_same_method(text::String)
        found = 0
        try
            found = with(() -> div(10, ncodeunits(text)), DEPTH => 1)
        catch
            found = 100 + DEPTH[]
        end
        with(DEPTH => 7) do
            try
                found = found + div(10, ncodeunits(text)) + DEPTH[]
            catch
                found = found + 1000 * DEPTH[]
            end
            found = found + 10000 * DEPTH[]
        end
        return show_number(found + DEPTH[])
    end
    function fail_inside(text::String)
        return with(DEPTH => 9) do
            if text == ""
                throw(NotFound(DEPTH[]))
            end
            return show_number([1, 2][ncodeunits(text)])
        end
    end

    # ---------------------------------------------------------------------------------------------------------------------------- the memory

    function make_waste(count::Int)
        kept = 0
        for index in 1:count
            kept = kept + length([index, index])
        end
        return kept
    end
    # An array in a page with only dead values, so that the page is free when nothing holds the array.
    function make_alone(first::Int)
        make_waste(2000)
        numbers = [first, 20, 30]
        make_waste(2000)
        return numbers
    end
    function read_numbers()
        GC.gc()
        make_waste(2000)
        numbers = NUMBERS[]
        if numbers === nothing
            return 0
        end
        return numbers[1] + length(numbers)
    end
    # Only the scoped value holds the array while the search runs. The inner `with` takes its place, and then only the run holds the outer array.
    function run_memory(text::String)
        inner = () -> begin
            before = read_numbers()
            inside = with(read_numbers, NUMBERS => make_alone(10))
            return before * 10000 + inside * 100 + read_numbers()
        end
        return show_number(with(inner, NUMBERS => make_alone(ncodeunits(text))))
    end
    """

@testset "scoped values" begin
    names = [String(m.captures[1]) for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, SCOPED_TEXT)]
    @test length(names) > 15
    calls = [name => argument for name in names for argument in ("", "a", "abc")]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(SCOPED_TEXT, calls; copy_limit) == []
    end
    @test find_differences(SCOPED_TEXT, calls; safety_level = 2) == []

    # Stock Julia does not survive a full stack inside of its own `with`. The search for free memory reads the whole stack, so it is rare here.
    @testset "a full stack takes the values of all `with`s back" begin
        program = compile_program(TEXT_FUNCTIONS * """
            const DEPTH = ScopedValue(0)
            function descend_forever(depth::Int)::Int
                return with(() -> descend_forever(depth + 1), DEPTH => depth) + 1
            end
            function run_full_stack(text::String)
                found = with(DEPTH => 4) do
                    try
                        return descend_forever(5)
                    catch
                        return DEPTH[]
                    end
                end
                return make_number_text(found * 10 + DEPTH[])
            end
            """)
        withenv("GIULIA_SEARCH_EACH" => "1000000") do
            @test [result.text for result in run_calls(program, ["run_full_stack" => "" for _ in 1:3])] == ["40", "40", "40"]
        end
    end

    @testset "a read of a scoped value breaks `same_result`" begin
        text = TEXT_FUNCTIONS * """
            const DEPTH = ScopedValue(0)
            function read_depth()
                return DEPTH[]
            end
            function keep_same(action::Function)
                declares(same_result)
                return action()
            end
            function keep_inside(action::Function)
                declares(no_outside_effect)
                declares(reads_only)
                return action()
            end
            function run_same(text::String)
                return make_number_text(keep_same(() -> read_depth())::Int)
            end
            function run_other(text::String)
                return make_number_text(keep_same(() -> with(() -> 5, DEPTH => 3))::Int)
            end
            function run_inside(text::String)
                return make_number_text(keep_inside(() -> read_depth() + 1)::Int)
            end
            """
        calls = [name => "" for name in ("run_same", "run_other", "run_inside")]
        for copy_limit in (Compiler.COPY_LIMIT, 0)
            @test find_differences(text, calls; copy_limit, safety_level = 2) == []
        end
        @test [result.text for result in run_calls(compile_program(text; safety_level = 2), calls)] ==
              ["`keep_same(Function)` declares `same_result`, and its run called the function `getindex(ScopedValue)`", "5", "1"]
    end
end

"The errors of the definition in a slot of a program, or those of the reader."
function find_messages(text, slot)
    try
        return [error.message for error in check_program(make_program(text))[slot].errors]
    catch exception
        exception isa ReadException || rethrow()
        return [error.message for error in exception.errors]
    end
end

const WITH_FORM = ": write `with(NAME => value) do … end` or `with(f, NAME => value)`, where each NAME is a scoped value"
const SCOPED_FORM = ": write a scoped value as `const NAME = ScopedValue(value)` or `const NAME = ScopedValue{Type}(value)`, where the value is a number, `true`, " *
                    "`false`, a character, a symbol, a text or `nothing`"

@testset "the errors of a scoped value" begin
    constants = "const DEPTH = ScopedValue(0)\nconst NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)\nconst LIMIT = 5\n"
    find_method_messages(body) = find_messages(constants * "function f(x::Int)\n $body\nend\nfunction g()\n return 1\nend", "f(Int)")
    needs_index = "DEPTH is a scoped value; `DEPTH[]` is its value"
    for (body, message) in (
        "return DEPTH + 1" => needs_index, "return DEPTH" => needs_index, "return DEPTH[1]" => needs_index, "return isa(DEPTH, Int)" => needs_index,
        "return with(() -> 1, DEPTH => \"a\")" => "the scoped value DEPTH needs Int, the value gives String",
        "return with(() -> 1, DEPTH => nothing)" => "the scoped value DEPTH needs Int, nothing gives Nothing",
        "return with(() -> 1, NAMES => [1])" => "the scoped value NAMES needs Union{Nothing,Vector{String}}, the value gives Vector{Int}",
        "return with(() -> 1, LIMIT => 5)" => "there is no scoped value LIMIT", "return with(() -> 1, OTHER => 1)" => "there is no scoped value OTHER",
        "return with(y -> 1, DEPTH => 5)" => "Closure{1, f(Int)} takes 1 values, the call gives 0", "return with(x, DEPTH => 5)" => "a call needs a function, x gives Int",
        "return LIMIT[]" => "there is no type LIMIT", "return x[]" => "an index needs an array or a text, x gives Int",
        "return with(() -> 1, x => 5)" => "`x => 5`" * WITH_FORM, "return with(() -> 1, DEPTH[] => 5)" => "`DEPTH[] => 5`" * WITH_FORM,
        "return with()" => "`with()`" * WITH_FORM, "return with(() -> 1)" => "`with(() -> 1)`" * WITH_FORM, "return with(() -> 1, 5)" => "`5`" * WITH_FORM,
        "return with(DEPTH => 5)" => "`with(DEPTH => 5)`" * WITH_FORM, "return with(() -> 1; DEPTH => 5)" => "`DEPTH => 5`" * WITH_FORM,
        "return with(() -> 1, DEPTH => 1, DEPTH => 2)" => "`DEPTH => 2`: the `with` gives DEPTH two values", "return ScopedValue(1)" => "`ScopedValue(1)`" * SCOPED_FORM,
        "y = with" => "with is a function of the language, which is no value; write a closure that calls it, such as `value -> with(value)`",
        "DEPTH[] = 5" => "`DEPTH[] = 5`: only a variable, a field or an element can get a value, as `name = value`")
        @test (body, find_method_messages(body)) == (body, [message])
    end
    @test only(find_method_messages("return 1 => 2")) |> startswith("`1 => 2`: the operators are ")
    @test all(isempty ∘ find_method_messages, ("return with(g, DEPTH => 5)", "y = with(() -> x, DEPTH => 5)\n return y + DEPTH[]", "DEPTH = 5\n return DEPTH"))
    for (value, message) in ("{Int}(1.5)" => "the scoped value A needs Int, its first value gives Float64", "{Other}(nothing)" => "there is no type Other",
                             "{Vector{Int}}(nothing)" => "the scoped value A needs Vector{Int}, its first value gives Nothing")
        @test (value, find_messages("const A = ScopedValue$value", "A")) == (value, [message])
    end
    for value in ("()", "(f(1))", "(1, 2)", "{Int}(x)", "([1])", "(nothing, 1)")
        @test find_messages("const A = ScopedValue$value", "A") == ["`const A = ScopedValue$value`" * SCOPED_FORM]
    end
    for (text, slot) in ("function with(x::Int)\n return x\nend" => "with(Int)", "struct ScopedValue\n x::Int\nend" => "ScopedValue", "const with = 1" => "with")
        @test only(find_messages(text, slot)) |> endswith(" is a function of the language")
    end
    @test find_messages("function f(x::ScopedValue)\n return 1\nend", "f(ScopedValue)") == ["there is no type ScopedValue"]
end

const SCOPED_PROGRAM = """
    const DEPTH = ScopedValue(1)

    const NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)

    function read_depth()
        return DEPTH[]
    end

    function add_name!(name::String)
        names = NAMES[]
        if names isa Vector{String}
            push!(names, name)
        end
    end

    function test_first()
        return read_depth() == 1
    end

    function test_with()
        return with(() -> read_depth() + 1, DEPTH => 6) == 7
    end

    function test_names()
        names = String[]
        with(NAMES => names) do
            add_name!("a")
        end
        add_name!("b")
        return length(names) == 1
    end

    function test_other()
        return 1 + 1 == 2
    end
    """

# The run of a test marks the function of a first value only when the test reads the first value.
@testset "both servers know a scoped value" begin
    with_both_servers() do ask
        find_problems(answer) = [match[1] for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"failed\"", answer)]
        find_messages_of(answer) = [match[1] => match[2] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        count_runs(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        answer = ask("set"; input = SCOPED_PROGRAM)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 4") && count_runs(answer) == 4
        # The program comes back as it was written, but for the order of the members of a union, which the store decides.
        @test ask("show", "DEPTH", "test_with") |> contains("return with(() -> read_depth() + 1, DEPTH => 6) == 7")
        @test ask("uses", "DEPTH") |> contains("""{"slot": "read_depth()", "lines": ["return DEPTH[]"]}, {"slot": "test_with()", "lines": ["return with(() -> read_depth() + 1, DEPTH => 6) == 7"]}""")
        @test ask("uses", "NAMES") |> contains("""{"slot": "add_name!(String)", "lines": ["names = NAMES[]"]}, {"slot": "test_names()", "lines": ["with(NAMES => names) do"]}""")
        # Only `test_first` reads the first value of DEPTH, and no code holds a copy of it.
        answer = ask("set"; input = "const DEPTH = ScopedValue(2)")
        @test count_runs(answer) == 1 && contains(answer, "\"compiled_count\": 1") && find_problems(answer) == ["test_first()"]
        @test ask("explain", "test_first()") |> contains(""""first_difference": {"call": "first DEPTH()", "place": "result", "before": "1", "now": "2", "callers": [{"call": "read_depth()", "expression": "DEPTH[]"}, {"call": "test_first()", "expression": "read_depth()"}]}""")
        answer = ask("set"; input = "const NAMES = ScopedValue{Union{Vector{String}, Nothing, Int}}(nothing)")
        @test count_runs(answer) == 0 && find_problems(answer) == ["test_first()"]
        answer = ask("set"; input = "const DEPTH = ScopedValue(1.5)")
        @test find_messages_of(answer) == ["test_first()" => "`==` needs two numbers, two characters, two symbols, two Bool, two texts or two addresses, it gets Float64 and Int",
                                           "test_with()" => "`+` needs two numbers of one type, it gets Float64 and Int", "test_with()" => "the scoped value DEPTH needs Float64, the value gives Int"]
        answer = ask("set"; input = "const DEPTH = 1")
        @test find_messages_of(answer) == ["read_depth()" => "DEPTH is no type", "test_with()" => "DEPTH is no scoped value"]
        # A call in a `with` is another call when the value of the `with` changed. The report compares what the calls with the same values give.
        ask("set"; input = "const DEPTH = ScopedValue(1)")
        ask("set"; input = replace(SCOPED_PROGRAM, "DEPTH => 6" => "DEPTH => 5"))
        @test ask("explain", "test_with()") |> contains(""""first_difference": {"call": "test_with()", "place": "result", "before": "true", "now": "false", "callers": []}, "last_calls": [{"call": "closure 1 of test_with()()", "result": "6"}]""")
        ask("set"; input = replace(SCOPED_PROGRAM, "push!(names, name)" => "push!(names, name)\n            push!(names, name)"))
        @test ask("explain", "test_names()") |> contains(""""first_difference": {"call": "add_name!(\\\"a\\\")", "place": "length(a Vector{String} in the memory)", "before": "1", "now": "2""")
        # The results from before are still in the store.
        ask("set"; input = SCOPED_PROGRAM)
        answer = ask("set"; input = "const DEPTH = ScopedValue{Int}(1)")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 4") && count_runs(answer) == 0
        ask("rename", "DEPTH", "LEVEL")
        text = ask("show")
        @test all(part -> contains(text, part), ("const LEVEL = ScopedValue{Int}(1)", "return LEVEL[]", "LEVEL => 6"))
        @test contains(ask("test"), "\"passed\": 4")
        @test find_messages_of(ask("delete", "LEVEL")) == ["read_depth()" => "LEVEL₁ was deleted", "test_with()" => "LEVEL₁ was deleted"]
    end
end

@testset "the facts of a method that reads a scoped value" begin
    with_new_server(mktempdir()) do send
        @test first(send("set", "main"; input = SCOPED_PROGRAM)) == 0
        read_fact(method, fact) = match(Regex("\"$fact\": {\"value\": \"(\\w+)\"(?:, \"cause\": \\[(.*?)\\]})?"), last(send("explain", "main", method, "--facts")))
        find_steps(cause) = [found[1] for found in eachmatch(r"\"step\": \"([^\"]*)\"", cause)]
        for (method, steps) in ("read_depth()" => ["`DEPTH[]` can give another result each time"], "add_name!(String)" => ["`NAMES[]` can give another result each time"],
                                "test_with()" => ["calls closure 1 of test_with()()", "calls read_depth()", "`DEPTH[]` can give another result each time"])
            value, cause = read_fact(method, "same_result")
            @test (method, value, find_steps(cause)) == (method, "no", steps)
            @test read_fact(method, "no_outside_effect")[1] == "yes"
        end
        # An array of a scoped value is no argument of the method, so the method can change what the compiler does not know.
        value, cause = read_fact("add_name!(String)", "reads_only")
        @test (value, find_steps(cause)) == ("unknown", ["`NAMES[]` gives an object that the compiler does not know"])
        @test read_fact("read_depth()", "reads_only")[1] == read_fact("test_with()", "reads_only")[1] == read_fact("test_other()", "same_result")[1] == "yes"
    end
end

const SCOPED_STEP_PROGRAM = """
    struct State
        position::Int
        depth::Int
    end

    const LIMIT = ScopedValue(100)

    const DEPTH = ScopedValue(0)

    const NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)

    function get_depth()
        return DEPTH[]
    end

    function wrap(x::Int)
        limit = LIMIT[]
        if limit === nothing || x < limit
            return x
        end
        return 0
    end

    function make_state()
        return State(0, 0)
    end

    function advance(state::State)
        return with(() -> State(wrap(state.position + 2), get_depth()), DEPTH => state.position + 1)
    end

    function count_names(names::Vector{String})::Int
        found = String[]
        try
            with(NAMES => found, DEPTH => 3) do
                for name in names
                    list = NAMES[]
                    list isa Vector{String} && push!(list, name)
                    length(names) >= DEPTH[] && error("many names")
                end
            end
        catch exception
            return 100 + 10 * length(found) + DEPTH[]
        end
        return length(found)
    end
    """

@testset "a program that runs, an instance and an executable have scoped values" begin
    mktempdir() do folder
        with_new_server(folder) do send
            set(text) = @test contains(last(send("set", "main"; input = text)), "\"errors\": []")
            set(SCOPED_STEP_PROGRAM)
            process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`))
            try
                @test contains(readline(process), "\"first DEPTH()\", \"first LIMIT()\"")
                read_edit_line() = (while is_state((line = readline(process);)) end; match(r"\"changed\".*(?=})", line).match)
                "The position and the depth of the next state."
                read_state() = parse.(Int, match(r"\"position\": (\d+), \"depth\": (\d+)", readline(process)).captures)
                @test [read_state() for _ in 1:3] == [[0, 0], [2, 1], [4, 3]]
                # An edit of a first value reaches the steps after it, also when the type changes. Each step gives DEPTH its own value.
                set("const LIMIT = ScopedValue(4)")
                @test read_edit_line() == "\"changed\": [\"first LIMIT()\"]"
                read_state()
                @test sort!([read_state() for _ in 1:2]) == [[0, 3], [2, 1]]
                set("const LIMIT = ScopedValue{Union{Int, Nothing}}(nothing)")
                @test contains(read_edit_line(), "\"first LIMIT()\"")
                position = first(read_state())
                @test [read_state() for _ in 1:9] == [[position + 2step, position + 2step - 1] for step in 1:9]
            finally
                kill(process)
                wait(process)
            end

            send("start", "main", "a")
            evaluate(code) = match(r"\"(?:value|message|reason)\": \"(.*?)\"[,}]", last(send("evaluate", "a", "-"; input = code)))[1]
            @test evaluate("inner = with(() -> (() -> DEPTH[]), DEPTH => 7)\nwith(inner, DEPTH => 8) + inner()") == "8"
            @test evaluate("with(DEPTH => 5) do\n    return get_depth() + DEPTH[]\nend") == "10"
            @test evaluate("depth = 9\nwith(() -> error(\"no\"), DEPTH => depth)") == "no"
            @test evaluate("get_depth()") == "0"
            @test evaluate("count_names([\"a\", \"b\", \"c\"])") == "110"
            @test evaluate("DEPTH") == "DEPTH is a scoped value; `DEPTH[]` is its value"
            set("const DEPTH = ScopedValue(4)")
            send("update", "a")
            @test evaluate("get_depth() + inner()") == "8"

            path = joinpath(folder, "count-names")
            @test first(send("build", "main", "count_names(Vector{String})", path)) == 0
            @test [run(ignorestatus(`$path $names`)).exitcode for names in (["a", "b"], ["a", "b", "c", "d"])] == [2, 114]
        end
    end
end
