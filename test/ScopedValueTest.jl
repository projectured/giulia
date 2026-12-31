# Scoped values: the first value, the values of a `with`, and what comes back after it, compared with stock Julia.

load_helpers("Example", "LanguageRun", "LanguageText")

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
    const WHOLE = ScopedValue{Integer}(1)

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
    # A scoped value in an index, in a step and in the count of a new array, and one with a type above the numbers.
    function run_small_forms(text::String)
        numbers = with(DEPTH => 2, WHOLE => UInt8(3)) do
            values = Vector{Int}(undef, DEPTH[] * 2)
            for index in length(values):-1:1
                values[index] = index * DEPTH[]
            end
            whole = WHOLE[]
            if whole isa UInt8
                values[end - DEPTH[]] = Int(whole)
            end
            for index in 1:DEPTH[]:4
                values[index] = values[index] + ncodeunits(text)
            end
            return Int[values[DEPTH[]], values[end], values[1], values[end - DEPTH[] + 1]]
        end
        texts = String[]
        for number in numbers
            push!(texts, show_number(number))
        end
        if WHOLE[] isa Int
            push!(texts, "Int")
        end
        return join_texts(texts, " \\x2d ")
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
    # A text reads the scoped values when the program makes it.
    function run_joined_text(text::String)
        describe = () -> "\$(DEPTH[]) \$(SCALE[]) \$(IS_ON[]) \$(LETTER[]) \$(KIND[]) \$(TITLE[]) \$(EMPTY[])"
        inside = with(describe, DEPTH => ncodeunits(text), SCALE => 2.5, LETTER => 'z', TITLE => "<\$text>")
        return string(describe(), "; ", inside, "; ", with(() -> "\$text \$(DEPTH[] + 1)", DEPTH => 4))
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

    # A `with` changes a number into the type of its scoped value, after the values of all pairs and before the call.
    function run_changed(text::String)
        size = ncodeunits(text)
        read = () -> combine_texts([describe_all(), " ", show_number(DEPTH[] * size)])
        first = with(read, DEPTH => Float64(size) + 1.0, SCALE => size, IS_ON => 1.0, LETTER => UInt8(97))
        return join_texts([first, with(read, SCALE => Float32(0.5), DEPTH => 'a', IS_ON => 0)], "; ")
    end
    function run_unchanged(text::String)
        texts = String[]
        note = (value::Float64) -> begin
            push!(texts, show_number(DEPTH[]))
            return value
        end
        for value in [2.0, 2.5, NaN]
            try
                with(() -> push!(texts, combine_texts(["call ", show_number(DEPTH[]), " ", show_number(Int(SCALE[] * 2.0))])), DEPTH => value, SCALE => note(0.5))
            catch exception
                if exception isa InexactError
                    push!(texts, combine_texts(["inexact ", show_number(DEPTH[]), " ", show_number(Int(SCALE[] * 2.0))]))
                end
            end
        end
        return join_texts(texts, " ")
    end
    function fail_changed(text::String)
        return show_number(with(() -> DEPTH[], DEPTH => ncodeunits(text) + 0.5))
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
    # Only the run knows which function a `with` calls here, and whether it gives a value.
    function call_deeper(action::Function)
        return with(action, DEPTH => DEPTH[] + 1)
    end
    function add_deep_name()
        push!(NUMBERS[]::Vector{Int}, DEPTH[])
        return
    end
    function run_unknown_function(text::String)
        numbers = Int[]
        values = Any[]
        push!(values, get_depth)
        push!(values, () -> DEPTH[] + ncodeunits(text))
        push!(values, () -> call_deeper(get_depth))
        total = 0
        for value in values
            total = total * 10 + call_deeper(value::Function)::Int + with(value, DEPTH => 2, TITLE => text)::Int
        end
        push!(values, add_deep_name)
        with(values[4], NUMBERS => numbers)
        with(values[4]::Function, NUMBERS => numbers, DEPTH => 8)
        if call_deeper(() -> nothing) === nothing
            total = total + 1
        end
        return show_number(total * 100 + numbers[1] * 10 + numbers[2] + length(numbers))
    end
    function fail_unknown_function(text::String)
        values = Any[]
        push!(values, () -> DEPTH[])
        push!(values, text)
        push!(values, call_deeper)
        push!(values, 5)
        return show_number(with(values[ncodeunits(text) + 1], DEPTH => 3)::Int)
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

# A first value that the program computes, one time at the first read that finds no `with`.
const COMPUTED_FIRST_TEXT = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Empty <: Shape
    end
    struct Box <: Shape
        size::Int
    end
    struct Radius
        size::Int
    end
    function Base.convert(::Type{Radius}, size::Int)
        return Radius(size * 10)
    end
    mutable struct Log
        lines::Vector{String}
    end
    function get_size(shape::Empty)
        return 0
    end
    function get_size(shape::Box)
        return shape.size
    end
    function make_box(size::Int)
        return Box(size * 2)
    end
    function make_names()
        names = String[]
        for index in 1:20
            push!(names, combine_texts(["name ", make_number_text(index)]))
        end
        return names
    end
    # The same call for each scoped value that a method with an open call can reach.
    function call_quietly(action::Function)
        declares(reads_only)
        return action()
    end
    function sum_quietly()
        return call_quietly(() -> 1 + 2)::Int
    end

    const WIDTH = 2 + 3
    const SHAPE = ScopedValue{Shape}(Empty())
    const BOX = ScopedValue(make_box(4))
    const MAYBE = ScopedValue{Union{Box, Nothing}}(make_box(WIDTH))
    const NAMES = ScopedValue(make_names())
    const LOG = ScopedValue{Union{Log, Nothing}}(Log(["first"]))
    const SUM = ScopedValue(1 + 2)
    const QUIET = ScopedValue{Int}(sum_quietly())
    const SCALE = ScopedValue{Float64}(1 + 2)
    const HALF = ScopedValue{Float64}(1)
    const BYTE = ScopedValue{Union{UInt8, Nothing}}(7)
    const LETTER = ScopedValue{Char}(97)
    const RADIUS = ScopedValue{Radius}(1 + 1)
    const TITLE = ScopedValue("size \$WIDTH")
    const ACTION = ScopedValue{Function}(x::Int -> x * WIDTH)
    const PAIR = ScopedValue((WIDTH, "pair"))
    const ANY = ScopedValue{Any}([1, 2, 3])
    const COUNT = ScopedValue(length(make_names()))

    function show_shape()
        return make_number_text(get_size(SHAPE[]) + 10 * BOX[].size)
    end
    function show_numbers()
        byte = BYTE[]
        number = 0
        if byte isa UInt8
            number = Int(byte)
        end
        return join_texts([make_number_text(SUM[]), make_number_text(QUIET[]), make_number_text(Int(SCALE[] * 2.0)), make_number_text(Int(HALF[] * 2.0)), make_number_text(number),
                           make_number_text(Int(UInt32(LETTER[]))), make_number_text(RADIUS[].size), make_number_text(COUNT[])], " ")
    end
    function run_first(text::String)
        return combine_texts([show_shape(), ", ", show_numbers(), ", ", TITLE[], ", ", PAIR[][2]])
    end
    function run_with(text::String)
        inside = with(SHAPE => Box(3), BOX => Box(ncodeunits(text))) do
            return show_shape()
        end
        numbers = with(show_numbers, SUM => 5, SCALE => 4, HALF => 0.5, BYTE => nothing, LETTER => 'z', RADIUS => 7, COUNT => 1)
        return join_texts([show_shape(), inside, show_shape(), numbers, show_numbers()], "; ")
    end
    # The same object at each read, also after a `with`.
    function run_same(text::String)
        names = NAMES[]
        is_same = with(() -> NAMES[] === names, NAMES => String["other"])
        waste = 0
        for index in 1:3000
            waste = waste + length([index, index])
        end
        return combine_texts([make_number_text(Int(names === NAMES[]) + 2 * Int(is_same) + 4 * Int(ANY[] === ANY[])), names[20], NAMES[][1]])
    end
    function run_union(text::String)
        box = MAYBE[]
        size = 0
        if box !== nothing
            size = box.size
        end
        return make_number_text(size + 100 * Int(with(() -> MAYBE[] === nothing, MAYBE => nothing)))
    end
    function run_action(text::String)
        return make_number_text((ACTION[](3)::Int) + 100 * (with(() -> ACTION[](3)::Int, ACTION => (x::Int) -> x)))
    end
    # A value that a `with` gives can change, as each other value.
    function run_log(text::String)
        log = Log(String[])
        with(LOG => log) do
            current = LOG[]
            if current isa Log
                push!(current.lines, text)
            end
        end
        first = LOG[]
        if first isa Log
            return combine_texts([log.lines[1], first.lines[1]])
        end
        return "no log"
    end
    function run_task(text::String)
        task = with(() -> Task(() -> get_size(SHAPE[]) + SUM[]), SHAPE => Box(20))
        schedule(task)
        return make_number_text(fetch(task)::Int)
    end
    """

@testset "a computed first value" begin
    names = [String(found[1]) for found in eachmatch(r"^function (run_\w+)\(text::String\)"m, COMPUTED_FIRST_TEXT)]
    @test length(names) == 7
    calls = [name => argument for name in names for argument in ("", "abc")]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(COMPUTED_FIRST_TEXT, calls; copy_limit) == []
    end
    program = compile_program(COMPUTED_FIRST_TEXT; safety_level = 2)
    for each in ("1", "100")
        withenv("GIULIA_SEARCH_EACH" => each) do
            @test find_differences(program, COMPUTED_FIRST_TEXT, calls) == []
        end
    end

    # Stock Julia keeps the change of a first value for each later read. Here nothing can change the value of a constant, and no `catch` takes the end of the run.
    program = compile_program(COMPUTED_FIRST_TEXT * """
        function fail_write(text::String)
            try
                push!(NAMES[], text)
            catch
                return "caught"
            end
            return "no fault"
        end
        """)
    @test [result.text for result in run_calls(program, ["fail_write" => "", "run_same" => ""])] == ["the run changed the value of the constant `NAMES`", "5name 20name 1"]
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
const SCOPED_FORM = ": write a scoped value as `const NAME = ScopedValue(value)` or `const NAME = ScopedValue{Type}(value)`"

@testset "the errors of a scoped value" begin
    constants = "const DEPTH = ScopedValue(0)\nconst NAMES = ScopedValue{Union{Vector{String}, Nothing}}(nothing)\nconst LIMIT = 5\n"
    find_method_messages(body) = find_messages(constants * "function f(x::Int)\n $body\nend\nfunction g()\n return 1\nend", "f(Int)")
    needs_index = "DEPTH is a scoped value; `DEPTH[]` is its value"
    for (body, message) in (
        "return DEPTH + 1" => needs_index, "return DEPTH" => needs_index, "return DEPTH[1]" => needs_index, "return isa(DEPTH, Int)" => needs_index,
        "return \"\$DEPTH\"" => needs_index, "return string(DEPTH)" => needs_index,
        "return with(() -> 1, DEPTH => \"a\")" => "the scoped value DEPTH needs Int, the value gives String",
        "return with(() -> 1, DEPTH => [1])" => "the scoped value DEPTH needs Int, the value gives Vector{Int}",
        "return with(() -> 1, DEPTH => nothing)" => "the scoped value DEPTH needs Int, nothing gives Nothing",
        "return with(() -> 1, NAMES => [1])" => "the scoped value NAMES needs Union{Nothing,Vector{String}}, the value gives Vector{Int}",
        "return with(() -> 1, LIMIT => 5)" => "there is no scoped value LIMIT", "return with(() -> 1, OTHER => 1)" => "there is no scoped value OTHER",
        "return with(y -> 1, DEPTH => 5)" => "Closure {1, f(Int)} takes 1 values, the call gives 0", "return with(x, DEPTH => 5)" => "a call needs a function, x gives Int",
        "return LIMIT[]" => "there is no type LIMIT", "return x[]" => "an index needs an array or a text, x gives Int",
        "return with(() -> 1, x => 5)" => "`x => 5`" * WITH_FORM, "return with(() -> 1, DEPTH[] => 5)" => "`DEPTH[] => 5`" * WITH_FORM,
        "return with()" => "`with()`" * WITH_FORM, "return with(() -> 1)" => "`with(() -> 1)`" * WITH_FORM, "return with(() -> 1, 5)" => "`5`" * WITH_FORM,
        "return with(DEPTH => 5)" => "`with(DEPTH => 5)`" * WITH_FORM, "return with(() -> 1; DEPTH => 5)" => "`DEPTH => 5`" * WITH_FORM,
        "return with(() -> 1, DEPTH => 1, DEPTH => 2)" => "`DEPTH => 2`: the `with` gives DEPTH two values", "return ScopedValue(1)" => "`ScopedValue(1)`" * SCOPED_FORM,
        "y = with" => "with is a function of the language, which is no value; write a closure that calls it, such as `value -> with(value)`",
        "DEPTH[] = 5" => "`DEPTH[] = 5`: only a variable, a field or an element can get a value, as `name = value`")
        @test (body, find_method_messages(body)) == (body, [message])
    end
    @test only(find_method_messages("return 1 => 2")) |> startswith("there is no method =>(Int, Int); `a => b` needs a method of the program, ")
    @test all(isempty ∘ find_method_messages, ("return with(g, DEPTH => 5)", "y = with(() -> x, DEPTH => 5)\n return y + DEPTH[]", "DEPTH = 5\n return DEPTH"))
    for (value, message) in ("{Int}(\"a\")" => "the scoped value A needs Int, its first value gives String", "{Other}(nothing)" => "there is no type Other",
                             "{Vector{Int}}(nothing)" => "the scoped value A needs Vector{Int}, its first value gives Nothing")
        @test (value, find_messages("const A = ScopedValue$value", "A")) == (value, [message])
    end
    # The errors of a computed first value are those of a computed constant.
    functions = "function f(x::Int)\n println(x)\n return x\nend\nfunction get_size()\n return OTHER[]\nend\nfunction get_own()::Int\n return A[]\nend\nconst OTHER = ScopedValue(1)\n"
    for (value, message) in (
        "(1 + \"a\")" => "`+` needs two numbers, it gets Int and String", "(x)" => "there is no variable or constant x", "{Other}(f(1))" => "there is no type Other",
        "{Vector{Int}}(1 + 1)" => "the type of the constant A is Vector{Int}, the value gives Int",
        "(f(1))" => "f(Int) can have an effect outside of the program, and nothing says when a constant computes its value",
        "(get_size())" => "get_size() can give another result each time, and the value of a constant never changes",
        "(OTHER)" => "OTHER is a scoped value; `OTHER[]` is its value", "(A)" => "A is a scoped value; `A[]` is its value")
        @test (value, find_messages("$(functions)const A = ScopedValue$value", "A")) == (value, [message])
    end
    @test find_messages("$(functions)const A = ScopedValue(get_own())", "A") == ["the value of the constant A needs the constant itself", "get_own() can give another result each time, and the value of a constant never changes"]
    @test all(value -> isempty(find_messages("$(functions)const A = ScopedValue$value", "A")), ("([1])", "{Float64}(1)", "{Union{Nothing,UInt8}}(5)", "{Int}(0::Int)", "(\"a \$(1)\")", "{Any}(get_text)\nconst get_text = x -> x"))
    for value in ("()", "(1, 2)", "(nothing, 1)", "(0::Int)", "(size = 1)", "{Int}(size = 1)")
        @test find_messages("const A = ScopedValue$value", "A") == ["`const A = ScopedValue$value`" * SCOPED_FORM]
    end
    for (text, slot) in ("function with(x::Int)\n return x\nend" => "with(Int)", "struct ScopedValue\n x::Int\nend" => "ScopedValue", "const with = 1" => "with")
        @test only(find_messages(text, slot)) |> endswith(" is a function of the language")
    end
    @test find_messages("function f(x::ScopedValue)\n return 1\nend", "f(ScopedValue)") == ["there is no type ScopedValue"]
end

const SCOPED_ITEMS = """
    mutable struct Item
        name::String
    end
    const CURRENT = ScopedValue{Union{Item, Nothing}}(nothing)
    function read_size()::Int
        item = CURRENT[]
        if item isa Item
            return ncodeunits(item.name)
        end
        return 0
    end
    function rename_current!()
        item = CURRENT[]
        if item isa Item
            item.name = "other"
        end
    end
    function rename_in_scope!(item::Item)
        with(rename_current!, CURRENT => item)
    end
    function get_current()::Item
        declares(reads_only)
        item = CURRENT[]
        if item isa Item
            return item
        end
        return Item("new")
    end
    function rename_result!(item::Item)
        found = with(get_current, CURRENT => item)
        found.name = "other"
    end
    function make_task(item::Item)::Task
        return with(() -> Task(() -> nothing), CURRENT => item)
    end
    const OTHER = ScopedValue{Union{Item, Nothing}}(nothing)
    function rename_both!()
        rename_current!()
        other = OTHER[]
        if other isa Item
            other.name = "other"
        end
    end
    function rename_new()
        with(rename_current!, CURRENT => Item("new"))
    end
    function rename_nothing()
        with(rename_current!, CURRENT => nothing)
    end
    function rename_other!()
        with(rename_both!, CURRENT => Item("new"))
    end
    function rename_two_new()
        with(rename_both!, OTHER => Item("new"), CURRENT => Item("new"))
    end
    function rename_two_scopes()
        with(rename_other!, OTHER => Item("new"))
    end
    """

@testset "a method can change and keep the objects of a scoped value" begin
    program = ask_about(SCOPED_ITEMS)
    @test isempty(find_errors(program))
    read_method(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    places = (1 => "the item", 32 => "its parts", Compiler.SCOPED_OBJECT => "a scoped value", Compiler.SCOPED_PARTS => "the parts of a scoped value")
    describe(objects) = [name for (object, name) in places if Compiler.has_object(objects, object)]
    current, other = "first CURRENT()", "first OTHER()"
    # The last list has the scoped values that the method can reach. A `with` gives a new item, `nothing` or an argument, so its call reaches no object that the
    # caller has in this scoped value.
    for (slot, value, changed, scoped) in (("read_size()", Compiler.FACT_YES, [], [current]), ("rename_current!()", Compiler.FACT_NO, ["a scoped value"], [current]),
                                           ("rename_in_scope!(Item)", Compiler.FACT_NO, ["the item"], []), ("get_current()", Compiler.FACT_YES, [], [current]),
                                           ("rename_result!(Item)", Compiler.FACT_NO, ["the item"], []), ("rename_both!()", Compiler.FACT_NO, ["a scoped value"], [current, other]),
                                           ("rename_new()", Compiler.FACT_YES, [], []), ("rename_nothing()", Compiler.FACT_YES, [], []),
                                           ("rename_other!()", Compiler.FACT_NO, ["a scoped value"], [other]), ("rename_two_new()", Compiler.FACT_YES, [], []),
                                           ("rename_two_scopes()", Compiler.FACT_YES, [], []))
        summary = read_method(slot)
        @test (slot, summary.values[Compiler.FACT_READS_ONLY], describe(summary.changed), summary.scoped) == (slot, value, changed, scoped)
    end
    # The task holds what each scoped value has where it is made. CURRENT has the item of the `with`.
    @test describe(read_method("make_task(Item)").held) == last.(collect(places))
    @test read_method("make_task(Item)").scoped == [other]
    # A condition can not change the object of a scoped value, also when it gets the object from a method that declares `reads_only`.
    find_condition_messages(call) = find_messages(SCOPED_ITEMS * """
        function is_renamed(item::Item)::Bool
            $call(item)
            return true
        end
        function get_size(item::Item)::Int
            requires(is_renamed(item))
            return ncodeunits(item.name)
        end
        """, "get_size(Item)")
    for (call, way) in ("rename_in_scope!" => "which calls rename_current!(), where an assignment changes a value", "rename_result!" => "where an assignment changes a value")
        @test find_condition_messages(call) == ["a `requires` keeps `reads_only` of `condition`, and this call can change item: is_renamed(Item) calls $call(Item), $way"]
    end
end

# The compiler does not know the method that `describe(shape)` selects. So `count_shape!` can also put the object of a scoped value into the counter.
const COUNTED_SHAPES = """
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Steps
        last::Int
    end
    function Base.iterate(items::Steps, state::Int = 1)
        if state > items.last
            return nothing
        end
        return (state, state + 1)
    end
    mutable struct Counter
        total::Int
        items::Vector{Int}
    end
    function describe(shape::Box)
        return shape.size
    end
    function count_shape!(shape::Shape, counter::Counter)
        declares(writes, counter)
        counter.total = counter.total + describe(shape)
        return counter.total
    end
    function add_shape!(shape::Shape, counter::Counter)
        declares(writes, Counter.total)
        counter.total = counter.total + describe(shape)
        return counter.total
    end
    function count_box!(box::Box, counter::Counter)
        return count_shape!(box, counter)
    end
    """

@testset "a method about which the compiler knows only its declaration can reach the scoped values with an object" begin
    call = "count_box!(box, counter)"
    # The body of a method whose counter is its own, and the body of one with the counter of its caller.
    one_call = "    $call\n"
    two_calls = one_call * one_call
    loops = ["    for step in 1:count\n        $call\n    end\n", "    while counter.total < count\n        $call\n    end\n", "    for step in Steps(count)\n        $call\n    end\n"]
    write_own(body) = "function f(box::Box, count::Int)\n    declares(reads_only)\n    counter = Counter(0, Int[])\n$(body)    return counter.total\nend\n"
    write_given(body) = "function f(box::Box, counter::Counter, count::Int)\n    declares(writes, counter)\n$(body)    return counter.total\nend\n"
    refused = "count_box!(Box, Counter) can change an object of a scoped value, and "
    own_end, given_end = "the method declares `reads_only`", "the `writes` of the method does not have it"
    without_object = ["", "const DEPTH = ScopedValue(0)\nconst LABEL = ScopedValue(\"a\")\n"]
    with_object = "const CURRENT = ScopedValue{Union{Counter, Nothing}}(nothing)\n"
    find_all(text) = last.(find_errors(ask_about(COUNTED_SHAPES * text)))
    for start in without_object, body in [one_call; two_calls; loops], write_method in (write_own, write_given)
        @test (start, find_all(start * write_method(body))) == (start, [])
    end
    # What a call itself puts into the counter is not there when it starts. The next call can change it, and so can the same call in the next pass of a loop.
    for (write_method, ending) in (write_own => own_end, write_given => given_end)
        @test find_all(with_object * write_method(one_call)) == []
        @test find_all(with_object * write_method(two_calls)) == fill(refused * ending, 2)
        for body in loops
            @test (body, find_all(with_object * write_method(body))) == (body, [refused * ending])
        end
    end
    # A `with` around the call gives it another object.
    @test find_all(with_object * write_own(replace(two_calls, call => "with(() -> $call, CURRENT => nothing)"))) == []
    # The exception of a `catch` can be each object that the method reaches.
    read_given(body) = Compiler.read_summary(get_answer(ask_about(COUNTED_SHAPES * with_object * """
        function f(box::Box)
            try
                $body
                describe(box) > 1 && error("no")
            catch exception
                return exception
            end
            return nothing
        end
        """), Compiler.ASK_SUMMARY, "f(Box)")).given & Compiler.get_scoped_bits()
    @test (read_given("count = 1"), read_given("current = CURRENT[]")) == (0, Compiler.get_scoped_bits())
    # A declared field can be in each object that the method reaches.
    read_changes(start) = Compiler.read_summary(get_answer(ask_about(COUNTED_SHAPES * start), Compiler.ASK_SUMMARY, "add_shape!(Shape, Counter)")).changed
    @test all(start -> read_changes(start) & Compiler.get_scoped_bits() == 0, without_object)
    @test read_changes(with_object) & Compiler.get_scoped_bits() == Compiler.get_scoped_bits()
end
