# Scoped values: the first value, the values of a `with`, and what comes back after it, compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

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
            inner = Log(String[], LOG[])
            with(LOG => inner) do
                add_line!("two")
                outer = LOG[].outer
                if outer !== nothing
                    push!(outer.lines, "three")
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
        return show_number(found * 10 + DEPTH[])
    end

    # ---------------------------------------------------------------------------------------------------------------------------- the memory

    function make_waste(count::Int)
        kept = 0
        for index in 1:count
            kept = kept + length([index, index])
        end
        return kept
    end
    # Only the scoped value holds the array while the search for free memory runs.
    function run_memory(text::String)
        read = () -> begin
            make_waste(1000)
            GC.gc()
            make_waste(1000)
            numbers = NUMBERS[]
            if numbers === nothing
                return 0
            end
            return numbers[1] + length(numbers)
        end
        inner = () -> read() + with(read, NUMBERS => copy([10, 20, 30])) * 10 + read()
        return show_number(with(inner, NUMBERS => copy([ncodeunits(text), 2])))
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
end
