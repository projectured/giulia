# Tuples whose parts have names: their types, their values, the read of a part, and the same tuples in the places of open types. Each run is compared with stock
# Julia, also where it ends with an error.

load_helpers("LanguageRun", "LanguageText")

const NAMED_TUPLE_FUNCTIONS = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        y::Int
    end
    struct Box
        size::@NamedTuple{width::Int,height::Float64}
        note::@NamedTuple{value,count::Int}
        maybe::Union{Nothing,@NamedTuple{value}}
    end
    mutable struct Cell
        size::@NamedTuple{width::Int,height::Int}
        note::@NamedTuple{value}
        maybe::Union{Nothing,@NamedTuple{value}}
    end
    # The text of a value which is no tuple.
    function show(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value === nothing
            return "nothing"
        elseif value isa UInt8
            return make_number_text(Int(value))
        elseif value isa Float64
            return make_number_text(Int(2.0 * value))
        elseif value isa Point
            return make_number_text(value.x + 10 * value.y)
        end
        return "another value"
    end
    function join_shown(values::Vector{Any})
        texts = String[]
        for value in values
            push!(texts, show(value))
        end
        return join_texts(texts, " ")
    end
    # The same value, for a caller that does not know its type.
    function hide(value)
        return value
    end
    """

"The calls of the functions of a program that get a text."
make_calls(program::String) = [String(m.captures[1]) => argument for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, program) for argument in ("", "abc")]

# ---------------------------------------------------------------------------------------------------------- named tuples whose types the code knows

const KNOWN_NAMED_TUPLES = NAMED_TUPLE_FUNCTIONS * """
    function make_size(text::String)
        return (width = ncodeunits(text), height = 4)
    end
    function find_size(text::String)::Union{Nothing,@NamedTuple{width::Int,height::Int}}
        if ncodeunits(text) > 0
            return (width = ncodeunits(text), height = 7)
        end
        return nothing
    end
    function make_empty()::@NamedTuple{}
        return (;)
    end
    function pick(size::@NamedTuple{width::Int,height::Int})
        return "a size"
    end
    function pick(size::@NamedTuple{height::Int,width::Int})
        return "a turned size"
    end
    function pick(size::@NamedTuple{width::Int})
        return "a width"
    end
    function pick(size::@NamedTuple{width})
        return "a width of any type"
    end
    function pick(size::@NamedTuple{})
        return "no part"
    end
    function pick(size::Tuple{Int,Int})
        return "two numbers"
    end
    function pick(sizes::Vector{@NamedTuple{width::Int}})
        return "widths"
    end
    function pick(size)
        return "another value"
    end

    function run_parts(text::String)
        size = make_size(text)
        width = 9
        deep = (a = (; b = (c = text,), width), d = size, e = nothing)
        short = (; size.height, width, deep.a.b.c)
        return join_texts([show(size.width), show(size.height), show(size[1]), show(size[2]), show(deep.a.b.c), show(deep.a.width), show(deep.d.height), show(deep.e),
            show(short.height), show(short.width), show(short.c), show(length(deep)), show(length((;))), show((a = 1,).a), show(make_size(text).width)], " ")
    end
    # The names are no variables, and the values see the variables as they are before the tuple.
    function run_names(text::String)
        a = 1
        pair = (b = a, a = a + 1, length = 7, text = ncodeunits(text), requires = 8)
        return join_texts([show(a), show(pair.a), show(pair.b), show(pair.length), show(pair.text), show(pair.requires)], " ")
    end
    function run_assignment(text::String)
        width, height = make_size(text)
        size = (width = height, height = width)
        first, = size
        size = (; width = size.height, height)
        return join_texts([show(width), show(height), show(first), show(size.width), show(size.height)], " ")
    end
    function run_loops(text::String)
        total = 0
        sizes = [(width = 1, height = 2), make_size(text)]
        for size in sizes
            total = 10 * total + size.width * size.height
        end
        for (width, height) in sizes
            total = 10 * total + height - width
        end
        for part in make_size(text)
            total = 10 * total + part
        end
        size = make_size(text)
        for index in 1:length(size)
            total = 10 * total + size[index]
        end
        push!(sizes, (width = 5, height = 5))
        sizes[1] = make_size(text)
        return show(total + sizes[3].width + 100 * sizes[1].width)
    end
    function run_equal(text::String)
        size = make_size(text)
        nan = Float64(ncodeunits(text)) * NaN
        return join_texts([show(size == (width = 3, height = 4)), show(size != (width = 3, height = 4)), show(size === (width = 3, height = 4)),
            show(size == (height = 4, width = 3)), show(size === (height = 4, width = 3)), show(size == (3, 4)), show(size === (3, 4)), show(size != (3, 4)),
            show(size == (width = 3,)), show((a = nan,) == (a = nan,)), show((a = nan,) === (a = nan,)), show((a = 0.0,) == (a = -0.0,)),
            show((a = 0.0,) === (a = -0.0,)), show((;) == (;)), show((;) === (;)), show((;) == ()), show((;) === ()), show((a = (b = text,),) == (a = (b = "abc",),)),
            show((a = (b = text,),) == (a = (c = "abc",),)), show((a = Point(1, 2),) === (a = Point(1, 2),)), show((a = 1,) === (a = true,)),
            show((a = text, b = 1) === (a = "abc", b = 1))], " ")
    end
    function run_selection(text::String)
        return join_texts([pick(make_size(text)), pick((height = 1, width = 2)), pick((width = 1,)), pick((width = text,)), pick((; )), pick((1, 2)),
            pick([(width = 1,)]), pick((depth = 1,))], ", ")
    end
    function run_types(text::String)
        size = find_size(text)
        if size === nothing
            return "nothing"
        end
        mixed = (a = 1, b = text)
        return join_texts([show(size.width), show(size.height), show(size isa @NamedTuple{width::Int,height::Int}), show(size isa @NamedTuple{width,height}),
            show(size isa Tuple{Int,Int}), show(mixed isa NamedTuple), show(mixed isa @NamedTuple{a::Int,b::String}), show((1, 2) isa NamedTuple),
            show(typeof(size) === @NamedTuple{width::Int,height::Int}), show(typeof(size) === @NamedTuple{height::Int,width::Int}),
            show(typeof(mixed) === typeof((a = 2, b = ""))), show(typeof((;)) === @NamedTuple{}), show(typeof(make_empty()) === typeof(())),
            show(find_size("") isa Nothing)], " ")
    end
    # A place converts a named tuple into its own type, as Julia does.
    function make_note(text::String)::@NamedTuple{value}
        return (value = text,)
    end
    function make_pair(text::String)::Tuple{@NamedTuple{value},Any}
        return ((value = ncodeunits(text),), text)
    end
    function run_conversions(text::String)
        box = Box((width = 1, height = 2.5), (value = text, count = 3), (value = 4,))
        empty = Box((width = 1, height = 2.5), (value = nothing, count = 3), nothing)
        cell = Cell(make_size(text), (value = 1,), nothing)
        cell.note = (value = text,)
        cell.maybe = (value = 7,)
        notes = @NamedTuple{value}[]
        push!(notes, (value = 1,))
        push!(notes, (value = text,))
        notes[1] = (value = 2.5,)
        note = make_note(text)
        pair = make_pair(text)
        found = Any[]
        for value in (box.size.height, box.note.value, box.note.count, empty.note.value, cell.size.width, cell.note.value, length(notes), note.value, pair[1].value, pair[2])
            push!(found, value)
        end
        for other in notes
            push!(found, other.value)
        end
        maybe = box.maybe
        if maybe !== nothing
            push!(found, maybe.value)
        end
        maybe = cell.maybe
        if maybe isa @NamedTuple{value}
            push!(found, maybe.value)
        end
        push!(found, empty.maybe === nothing)
        push!(found, note === (value = text,))
        push!(found, box.note === (value = text, count = 3))
        push!(found, note === make_note("abc"))
        push!(found, typeof(note) === @NamedTuple{value})
        push!(found, typeof(note) === typeof((value = text,)))
        push!(found, note isa @NamedTuple{value::String})
        push!(found, pick((width = hide(1),)::@NamedTuple{width::Int}))
        return join_shown(found)
    end
    # A branch meets with a tuple of other types.
    function run_joined(text::String)
        size = (a = 1, b = 2)
        if ncodeunits(text) > 1
            size = (a = 3, b = nothing)
        end
        last = size.b
        texts = [show(size.a), show(last), show(size.b === nothing)]
        value = (a = hide(text), b = 1)
        if value.a isa String && value isa @NamedTuple{a::String,b::Int}
            push!(texts, value.a)
        end
        push!(texts, show(value isa @NamedTuple{a,b::Int}))
        push!(texts, show(value isa @NamedTuple{a::Int,b::Int}))
        return join_texts(texts, " ")
    end
    function run_closures(text::String)
        size = make_size(text)
        read = () -> size.width + size.height
        scale = (value::@NamedTuple{width::Int,height::Int}, by::Int) -> (width = value.width * by, height = value.height * by)
        first = read()
        size = scale(size, 3)
        style = (line = 1, fill = (x::Int) -> x + ncodeunits(text))
        fill = style.fill
        return join_texts([show(first), show(read()), show(scale(size, 2).height), show(style.line), show(fill(5)), show((style.fill)(6))], " ")
    end
    # The search for free memory finds what only a named tuple names.
    function run_memory(text::String)
        rows = @NamedTuple{index::Int,numbers::Vector{Int},name::Any}[]
        kept = (a = [0], b = (c = join_texts([text, "x"], "-"), d = 5))
        for index in 1:20000
            row = (index = index, numbers = [index, index], name = join_texts([text, "y"], "-"))
            if rem(index, 1000) == 0
                push!(rows, row)
            end
        end
        total = 0
        for row in rows
            total = total + row.index + row.numbers[2]
            name = row.name
            if name isa String
                total = total + ncodeunits(name)
            end
        end
        return join_texts([show(total), show(kept.a[1]), show(kept.b.c), show(kept.b.d)], " ")
    end
    function fail_index(text::String)
        return show((a = 1, b = 2)[ncodeunits(text) + 1])
    end
    function fail_type(text::String)
        size = (a = hide(text), b = 2)
        return show(size.a::Int)
    end
    """

@testset "named tuples whose types the code knows" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(KNOWN_NAMED_TUPLES, make_calls(KNOWN_NAMED_TUPLES); copy_limit) == []
    end
end

# ------------------------------------------------------------------------------------------------------------------------------------- the errors

const CHECKED_FUNCTIONS = """
    struct Shape
        size::@NamedTuple{width::Int,note}
    end
    abstract type Item end
    function get_size()
        return (width = 1, height = 2)
    end
    function get_open(x::Int)::Any
        return x
    end
    function use(size::@NamedTuple{width::Int})
        return 1
    end
    function use(size::@NamedTuple{width::String})
        return 2
    end
    function make(x::Int)::@NamedTuple{a}
        return (a = x,)
    end
    """

"The type of the result of `f(x::Int)` with a body, or the messages of its errors."
function check_body(body::String)
    program = ask_about("$(CHECKED_FUNCTIONS)function f(x::Int)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [Compiler.show_function_types(message) for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Int)"))
    return program.names.texts[answer.result_type]
end

# The bodies that the checker accepts, with the type that it finds. The type has a limit when only the run knows the type of a part.
const GOOD_BODIES = [
    "return (a = x, b = 1.5)" => "NamedTuple{:a,:b,Tuple{Int,Float64}}",
    "return (; x)" => "NamedTuple{:x,Tuple{Int}}",
    "return (;)" => "NamedTuple{Tuple{}}",
    "return (a = get_open(x),)" => "NamedTuple{:a,<:Tuple{Any}}",
    "return (a = (b = get_open(x),),)" => "NamedTuple{:a,<:Tuple{NamedTuple{:b,<:Tuple{Any}}}}",
    "return make(x)" => "NamedTuple{:a,Tuple{Any}}",
    "return (b = make(x),)" => "NamedTuple{:b,Tuple{NamedTuple{:a,Tuple{Any}}}}",
    "return [make(x)]" => "Vector{NamedTuple{:a,Tuple{Any}}}",
    "return get_size().height" => "Int",
    "return (a = x, b = 1.5)[x]" => "Any",
    "return typeof(make(x)) === @NamedTuple{a}" => "Bool",
    "size = (a = x,)\nif x > 1\nsize = (a = \"a\",)\nend\nreturn size" => "NamedTuple",
    "size = (a = x,)\nif x > 1\nsize = (a = nothing,)\nend\nreturn size" => "NamedTuple{:a,<:Tuple{Union{Nothing,Int}}}",
    "size = (a = x,)\nif x > 1\nsize = (b = x,)\nend\nreturn size" => "NamedTuple",
    "size = make(x)\nif x > 1\nsize = (a = x,)\nend\nreturn size" => "NamedTuple",
    "size = nothing\nif x > 1\nsize = (a = x,)\nelseif x > 2\nsize = (b = x,)\nend\nreturn size" => "Union{Nothing,NamedTuple}",
    "value = get_open(1)\nif value isa @NamedTuple{a}\nreturn value\nend\nreturn make(x)" => "NamedTuple{:a,Tuple{Any}}",
    "return use((; width = x))" => "Int"]

const WRONG_BODIES = [
    "return get_size().depth" => ["@NamedTuple{width::Int,height::Int} has no field depth"],
    "return (a = 1, b = 2)[3]" => ["the value gives @NamedTuple{a::Int,b::Int}, which has no part 3"],
    "return get_size()[:width]" => ["write the part with a name as `size.width`, or as `getfield(size, name)` when `name` is a value"],
    "size = get_size()\nsize.width = 3\nreturn size" => ["@NamedTuple{width::Int,height::Int} is no `mutable struct`, so its fields can not change"],
    "a, b, c = get_size()\nreturn a" => ["get_size() gives @NamedTuple{width::Int,height::Int}, which has fewer than 3 parts"],
    "return Shape((note = 1, width = 2))" => ["field size needs @NamedTuple{width::Int,note}, the value gives @NamedTuple{note::Int,width::Int}"],
    "return Shape((width = \"a\", note = 2))" => ["field size needs @NamedTuple{width::Int,note}, the value gives @NamedTuple{width::String,note::Int}"],
    "return Shape((1, 2))" => ["field size needs @NamedTuple{width::Int,note}, the value gives Tuple{Int,Int}"],
    "return use((width = get_open(x),))" =>
        ["only the run knows whether use(@NamedTuple{width::Any}) fits use(@NamedTuple{width::Int}), and a call selects no method by the types in a tuple yet; " *
         "test value 1 with `isa @NamedTuple{width::Int}` first"],
    "return typeof((a = get_open(x),))" =>
        ["typeof needs a tuple whose parts have exact types, the value gives @NamedTuple{a::Any}; the type of such a tuple is not in the language yet"],
    "return [(a = x,), (a = \"a\",)]" => ["this array needs @NamedTuple{a::Int}, the value gives @NamedTuple{a::String}"],
    "value = (1, 2)\nif x > 1\nvalue = (a = 1, b = 2)\nend\nreturn value" => ["value is Tuple{Int,Int}, the value gives @NamedTuple{a::Int,b::Int}"],
    "return @NamedTuple{a::Tuple{Int,Any}}[]" => ["a part with the type Tuple{Int,Any} in the type of a tuple with names is not in the language yet; write `Any`"],
    "return @NamedTuple{a::Vector{@NamedTuple{b::NamedTuple}}}[]" => ["a part with the type NamedTuple in the type of a tuple with names is not in the language yet; write `Any`"],
    "size = (a = x,)\nreturn (size::@NamedTuple{a}).a" => ["size gives @NamedTuple{a::Int}, which is never a @NamedTuple{a}"],
    "return @NamedTuple{a::Missing}[]" => ["there is no type Missing"]]

@testset "the checker of named tuples" begin
    @test [body => found for (body, expected) in GOOD_BODIES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in WRONG_BODIES for found in [check_body(body)] if found != expected] == []
end
