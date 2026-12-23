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

# ------------------------------------------------------------------------------------------------------- named tuples in the places of open types

const OPEN_NAMED_TUPLES = NAMED_TUPLE_FUNCTIONS * """
    # The reason of the end of the run is the print of this exception.
    struct Shown <: Exception
        value::Any
    end
    struct Holder
        size::NamedTuple
        other::Union{Nothing,NamedTuple}
    end
    struct Tree
        parts::@NamedTuple{first,second}
    end
    function make_note(value)::@NamedTuple{value}
        return (value = value,)
    end
    function make_pair(value)::@NamedTuple{value,count::Int}
        return (value = value, count = 2)
    end
    function make_union(value::Int)::@NamedTuple{value::Union{Int,Nothing}}
        return (value = value,)
    end
    function make_values(text::String)
        count = ncodeunits(text)
        values = Any[]
        push!(values, (width = 3, height = 4))
        push!(values, (height = 4, width = 3))
        push!(values, (width = count, height = 4))
        push!(values, (width = hide(3), height = 4))
        push!(values, (width = text, height = hide(4)))
        push!(values, (3, 4))
        push!(values, (;))
        push!(values, ())
        push!(values, (value = 1,))
        push!(values, make_note(1))
        push!(values, make_note(text))
        push!(values, (value = text,))
        push!(values, make_pair((a = 1, b = make_note(nothing))))
        push!(values, make_union(1))
        push!(values, (value = (a = 1,),))
        push!(values, (value = make_note(1),))
        push!(values, (value = hide(make_note(1)),))
        push!(values, make_note((value = 1,)))
        push!(values, (a = UInt8(1), b = 2, c = UInt8(3), d = [1, 2], e = (1, (x = UInt8(4), y = text))))
        push!(values, (hide((width = 3, height = 4)), 1))
        push!(values, ((width = 3, height = 4), 1))
        push!(values, nothing)
        push!(values, 5)
        return values
    end
    # Which types a value has.
    function describe(value)::String
        texts = String[]
        if value isa NamedTuple
            push!(texts, "names")
        end
        if value isa @NamedTuple{width::Int,height::Int}
            push!(texts, show(value.width + value.height))
        end
        if value isa @NamedTuple{width,height}
            push!(texts, "never")
        end
        if value isa @NamedTuple{width::String,height::Int}
            push!(texts, value.width)
        end
        if value isa @NamedTuple{}
            push!(texts, "empty")
        end
        if value isa @NamedTuple{value}
            push!(texts, "a value of any type")
            push!(texts, show(value.value))
        end
        if value isa Union{Nothing,@NamedTuple{value::Int}}
            push!(texts, "nothing or an Int")
        end
        if value isa @NamedTuple{value::Union{Nothing,Int}}
            push!(texts, "a union")
            push!(texts, show(value.value))
        end
        if value isa @NamedTuple{value::@NamedTuple{value}}
            push!(texts, "deep")
            push!(texts, show(value.value.value))
        end
        if value isa @NamedTuple{value,count::Int}
            push!(texts, show(value.count))
        end
        if value isa Tuple{Any,Any}
            push!(texts, "two")
        end
        if value isa Tuple{NamedTuple,Any}
            push!(texts, "names in a tuple")
        end
        if value isa Tuple{@NamedTuple{width::Int,height::Int},Union{Int,Nothing}}
            push!(texts, show(value[1].height))
        end
        if value isa @NamedTuple{a::UInt8,b::Int,c::UInt8,d::Vector{Int},e::Tuple{Int,@NamedTuple{x::UInt8,y::String}}}
            push!(texts, show(value.c))
            push!(texts, show(value.d[2]))
            push!(texts, value.e[2].y)
        end
        return join_texts(texts, ", ")
    end

    function run_describe(text::String)
        texts = String[]
        for value in make_values(text)
            push!(texts, describe(value))
        end
        return join_texts(texts, "; ")
    end
    function run_identity(text::String)
        values = make_values(text)
        others = make_values(text)
        texts = String[]
        for value in values
            for other in others
                if value === other
                    push!(texts, "1")
                else
                    push!(texts, "0")
                end
            end
        end
        return join_texts(texts, "")
    end
    function run_object_id(text::String)
        values = make_values(text)
        others = make_values(text)
        texts = String[]
        for index in 1:length(values)
            push!(texts, show(objectid(values[index]) == objectid(others[index])))
        end
        size = (width = 4, note = (text, 2.5), other = (name = hide(text),))
        push!(texts, show(objectid(size) == objectid(hide(size))))
        push!(texts, show(objectid(make_pair(text)) == objectid(hide(make_pair(text)))))
        push!(texts, show(objectid((a = 1,)) == objectid(hide((b = 1,)))))
        push!(texts, show(objectid((a = 1,)) == objectid((1,))))
        push!(texts, show(objectid((;)) == objectid(hide((;)))))
        push!(texts, show(objectid((;)) == objectid(())))
        return join_texts(texts, " ")
    end
    # `===` of a value of an open type and a tuple whose types only the run knows.
    function run_mixed_identity(text::String)
        known = (value = 1,)
        open = (value = hide(1),)
        note = make_note(1)
        texts = [show(known === open), show(note === open), show(hide(known) === open), show(hide(note) === open), show(open === hide(open)),
            show(hide(note) === note), show(hide(known) === note), show((open, 1) === (hide(known), 1)), show((open, 1) === (hide(note), 1)), show(hide((open, 1)) === (open, 1))]
        return join_texts(texts, " ")
    end
    function pick(options::NamedTuple)
        return "names"
    end
    function pick(options)
        return "another value"
    end
    function pick(options::NamedTuple, other::Int)
        return "names and a number"
    end
    function pick(options::Union{Nothing,NamedTuple}, other::String)
        return "names or nothing"
    end
    function run_selection(text::String)
        texts = [pick((a = 1,)), pick((a = hide(1),)), pick((1, 2)), pick(make_note(1)), pick((a = 1,), 1), pick(nothing, "")]
        for value in make_values(text)
            push!(texts, pick(value))
        end
        push!(texts, select_again(make_note(text)))
        push!(texts, select_again((;)))
        return join_texts(texts, ", ")
    end
    # The type of the value selects, as in a call.
    function select_again(options::NamedTuple)
        return join_texts([invoke(pick, Tuple{typeof(options)}, options), show(hasmethod(pick, Tuple{typeof(options)})), show(hasmethod(pick, Tuple{typeof(options), String}))], " ")
    end
    function run_places(text::String)
        holder = Holder((a = 1, b = text), nothing)
        other = Holder((;), (a = hide(text),))
        found = NamedTuple[]
        push!(found, holder.size)
        push!(found, (b = 1,))
        push!(found, make_note(2))
        if ncodeunits(text) > 0
            push!(found, other.size)
        end
        last = (a = 1,)
        for value in found
            last = value
        end
        texts = String[]
        for value in found
            push!(texts, describe(value))
        end
        push!(texts, describe(last))
        held = other.other
        if held !== nothing
            push!(texts, show(held === (a = text,)))
        end
        push!(texts, show(holder.other === nothing))
        return join_texts(texts, " ")
    end
    # The search for free memory finds and moves what an open tuple names.
    function run_memory(text::String)
        kept = Any[]
        for index in 1:3000
            value = hide((a = UInt8(rem(index, 200)), b = join_texts([text, "x"], "-"), c = (d = index, e = [index, hide(index)::Int]), f = hide(make_note([index]))))
            if rem(index, 100) == 0
                push!(kept, value)
            end
        end
        total = 0
        for value in kept
            if value isa @NamedTuple{a::UInt8,b::String,c::@NamedTuple{d::Int,e::Vector{Int}},f::@NamedTuple{value}}
                numbers = value.f.value
                if numbers isa Vector{Int}
                    total = total + Int(value.a) + ncodeunits(value.b) + value.c.d + value.c.e[2] + numbers[1]
                end
            end
        end
        return show(total)
    end
    function run_catch(text::String)
        texts = String[]
        for index in 0:3
            try
                push!(texts, show((a = 1, b = text)[index]))
            catch exception
                if exception isa BoundsError
                    push!(texts, describe(exception.a))
                end
            end
        end
        for part in (a = 1, b = text, c = nothing)
            push!(texts, show(part))
        end
        for index in 1:2
            push!(texts, show((a = hide(text), b = 2)[index]))
        end
        return join_texts(texts, " ")
    end
    # The run finds the part by its name.
    function read_parts(options::NamedTuple, name::Symbol)
        first = options.width
        return (first, options.height, getfield(options, :width) === first, getfield(options, name))
    end
    function run_part_names(text::String)
        texts = String[]
        values = NamedTuple[]
        push!(values, (width = 1, height = text))
        push!(values, (height = text, note = 2.5, width = (a = 1, b = [text])))
        push!(values, (width = hide(3), height = UInt8(4)))
        push!(values, (a = UInt8(1), b = UInt8(2), width = nothing, height = (;)))
        push!(values, (a = make_note(1), wid = 1, width = make_pair(text), widths = 3, height = make_union(1)))
        for options in values
            for name in [:width, :height]
                push!(texts, describe(read_parts(options, name)))
            end
        end
        options = (note = 1,)
        push!(texts, show(options.note + getfield(options, :note)))
        for value in make_values(text)
            if value isa NamedTuple && value isa @NamedTuple{value}
                push!(texts, describe(value.value))
                push!(texts, describe(getfield(value, :value)))
            end
        end
        nested = hide((a = (b = (c = text,),),))
        if nested isa NamedTuple
            inner = nested.a
            if inner isa NamedTuple
                push!(texts, describe(getfield(inner.b::NamedTuple, Symbol("c"))))
            end
        end
        return join_texts(texts, "; ")
    end
    # The names of the tuple are known, and the name is a value. When all parts have one type, the part has it.
    function run_chosen_names(text::String)
        size = (width = ncodeunits(text), height = 4, depth = 5)
        total = 0
        for name in [:width, :height, Symbol("depth"), :width]
            total = total * 10 + getfield(size, name)
        end
        texts = [show(total)]
        mixed = (first = text, second = (a = 1, b = text), third = nothing, fourth = hide(5), fifth = make_note(6), sixth = [1])
        for name in [:sixth, :fifth, :fourth, :third, :second, :first]
            push!(texts, describe(getfield(mixed, name)))
        end
        push!(texts, getfield((a = text, b = "b"), Symbol("b")))
        push!(texts, describe(getfield((a = (x = 1, y = text), b = (x = 2, y = "b")), Symbol("a")).y))
        push!(texts, describe(getfield((a = make_union(1), b = make_union(2)), Symbol("b"))))
        push!(texts, show(getfield(mixed, :first) === text))
        push!(texts, show(getfield(size, :height)))
        return join_texts(texts, "; ")
    end
    # The values of the call run from left to right, and each one time.
    function add_text!(texts::Vector{String}, text::String)
        push!(texts, text)
        return texts
    end
    function choose_name!(texts::Vector{String})
        if length(texts) == 2
            push!(texts, "name")
            return :b
        end
        return :c
    end
    function run_order(text::String)
        texts = String[]
        value = getfield((a = add_text!(texts, "first"), b = add_text!(texts, text)), choose_name!(texts))
        return join_texts(value, " ")
    end
    # A search for free memory between two reads moves the parts.
    function run_named_memory(text::String)
        kept = NamedTuple[]
        total = 0
        for index in 1:3000
            options = (name = join_texts([text, "x"], "-"), size = index, rows = [index])
            push!(kept, options)
            other = kept[div(index, 2) + 1]
            total = total + (other.size)::Int + ncodeunits(getfield(other, :name)::String) + (getfield(other, Symbol("rows"))::Vector{Int})[1]
        end
        return show(total)
    end
    function make_options(text::String)::NamedTuple
        return (width = 1, height = text)
    end
    function fail_part_name(text::String)
        return describe(make_options(text).depth)
    end
    function fail_first_letters(text::String)
        return describe(make_options(text).wid)
    end
    function fail_two_names(text::String)
        return describe(getfield(make_options(text), Symbol("width,height")))
    end
    function fail_empty_name(text::String)
        return describe(getfield(make_options(text), Symbol(text)))
    end
    function fail_chosen_name(text::String)
        return show(getfield((width = 1, height = 2), Symbol("depth")))
    end
    function fail_no_part(text::String)
        options = (;)
        if ncodeunits(text) > 5
            options = (a = 1,)
        end
        return describe(options.a)
    end
    # A place with a type changes a tuple with names, and an array can have elements without a value.
    struct Row
        size::@NamedTuple{width::Int,note}
        height::Float64
        function Row(size::Int)
            return new((width = size, note = "own"), size)
        end
        function Row(size::@NamedTuple{width::Int,note}, height::Float64)
            return new(size, height)
        end
    end
    struct Line
        size::@NamedTuple{value}
        width::Float64
    end
    function show_line(line::Line)
        return join_texts([describe(line.size), show(line.width)], " ")
    end
    function run_new_places(text::String)
        notes = @NamedTuple{value}[(value = 1,), (value = text,)]
        push!(notes, (value = hide(2.5),))
        rows = Vector{@NamedTuple{a::Int,b::Float64}}(undef, 2)
        rows[1] = (a = 1, b = 2.5)
        rows[end] = (a = 3, b = 0.5)
        size = (width = 3, name = text, height = 4)
        texts = [describe(size[end]), describe(size[end - 1]), describe(notes[end]), show(rows[1].b + rows[end].a), "\$(size.width) \$(size.name)"]
        for note in notes
            push!(texts, describe(note.value))
        end
        push!(texts, show_line(Line((value = 1,), 2)))
        push!(texts, show_line(Line((value = hide(text),), hide(1)::Int)))
        row = Row(1)
        other = Row(row.size, row.height)
        push!(texts, describe(other.size))
        push!(texts, show(row.size === other.size))
        push!(texts, show((width = 1, note = "own") === row.size))
        return join_texts(texts, "; ")
    end
    function run_mixed_numbers(text::String)
        size = (width = UInt8(3), height = 4)
        texts = [show(size == (width = 3.0, height = UInt32(4))), show(size == (width = 3.5, height = 4)), show(size === (width = 3, height = 4)), show(size[Int(UInt8(2))]), show((UInt8(3), 4)[UInt8(2)])]
        push!(texts, show(getfield(size, :width) + 1.5))
        return join_texts(texts, " ")
    end
    function fail_undefined(text::String)
        notes = Vector{@NamedTuple{name::String,count::Int}}(undef, 2)
        notes[1] = (name = text, count = 1)
        return join_texts([notes[1].name, notes[2].name], " ")
    end
    function fail_show_undefined(text::String)
        notes = Vector{@NamedTuple{name::String,count::Int}}(undef, 3)
        notes[2] = (name = text, count = 1)
        options = Vector{NamedTuple}(undef, 2)
        options[1] = (a = 1,)
        throw(Shown((notes, options, Vector{Union{Nothing,@NamedTuple{a::Int}}}(undef, 1))))
    end
    # The call of a value tests the type of the tuple that it gives.
    function sum_two(size::@NamedTuple{a::Int,b::Int})
        return size.a + size.b
    end
    function call_with(f, value)
        return show(f(value))
    end
    function run_calls_of_values(text::String)
        texts = [call_with(sum_two, (a = 1, b = 2)), call_with(pick, (a = text,)), call_with(pick, 1), call_with((options::NamedTuple) -> 5, (;))]
        return join_texts(texts, " ")
    end
    function add_size(value::Int; size::@NamedTuple{a::Int} = (a = 1,), options::NamedTuple = (;))
        return join_texts([show(value + size.a), describe(options)], " ")
    end
    function run_keywords(text::String)
        return join_texts([add_size(1), add_size(1; size = (a = 5,)), add_size(1; options = (value = 1,)), add_size(1; size = (a = hide(7),), options = make_note(2)),
            invoke(pick, Tuple{Any}, (a = 1,)), invoke(pick, Tuple{NamedTuple}, (a = 1,)), show(hasmethod(sum_two, Tuple{@NamedTuple{a::Int,b::Int}})),
            show(hasmethod(sum_two, Tuple{NamedTuple}))], " ")
    end
    function fail_keyword(text::String)
        return add_size(1; size = (a = hide(text),))
    end
    function fail_call_function(text::String)
        return call_with(sum_two, (b = 1, a = 2))
    end
    function fail_assert(text::String)
        value = hide((a = 1, b = text))
        return show((value::@NamedTuple{a::Int,b::Int}).a)
    end
    function run_assert(text::String)
        value = hide((a = 1, b = text))
        return join_texts([show((value::@NamedTuple{a::Int,b::String}).a), describe(value::NamedTuple)], " ")
    end
    function fail_index(text::String)
        return show((a = 1, b = text)[ncodeunits(text) + 3])
    end

    function fail_show_simple(text::String)
        throw(Shown((a = 1, b = text, c = 'b', d = :c, e = 1.5f0, f = nothing, g = Int, h = [1], i = (x = 2,), j = (;), k = (1, 2), l! = true)))
    end
    function fail_show_small(text::String)
        throw(Shown(((a = UInt8(1), b = true), (a = hide(text), b = hide(UInt8(2))), (a = make_note(true), b = 1), make_union(1), make_pair((true, 1.5f0)), (a = (b = make_note(text),),))))
    end
    function fail_show_arrays(text::String)
        first = [(a = 1, b = 2), (a = 3, b = 4)]
        second = [(a = 1, b = text)]
        third = [(a = UInt8(1), b = 2.0f0)]
        fourth = [(a = true, b = 1)]
        fifth = @NamedTuple{a::Int}[]
        sixth = [(;)]
        seventh = @NamedTuple{a,b::Bool}[]
        push!(seventh, (a = 1, b = true))
        push!(seventh, (a = true, b = true))
        push!(seventh, (a = (a = true, b = true), b = false))
        push!(seventh, (a = hide((a = make_note(true), b = true))::@NamedTuple{a::@NamedTuple{value},b::Bool}, b = false))
        eighth = Union{Nothing,@NamedTuple{a::Bool}}[]
        push!(eighth, nothing)
        push!(eighth, (a = true,))
        ninth = [(a = (b = true,), c = text)]
        tenth = [(a = [(b = true,)], c = 1)]
        eleventh = NamedTuple[]
        push!(eleventh, (a = true, b = 1.5f0))
        push!(eleventh, make_note(true))
        push!(eleventh, (;))
        twelfth = [((a = true,), 1)]
        thirteenth = [(a = nothing,)]
        fourteenth = [(a = (),)]
        fifteenth = Any[]
        push!(fifteenth, (a = true,))
        push!(fifteenth, [((a = 1,),)])
        push!(fifteenth, [make_union(1)])
        throw(Shown((first, second, third, fourth, fifth, sixth, seventh, eighth, ninth, tenth, eleventh, twelfth, thirteenth, fourteenth, fifteenth)))
    end
    function fail_show_any(text::String)
        values = Any[]
        for value in make_values(text)
            if length(values) < 15
                push!(values, value)
            end
        end
        push!(values, Holder((a = true,), (a = true,)))
        push!(values, Box((width = 1, height = 1.5), (value = text, count = 1), (value = true,)))
        push!(values, Tree((first = 1, second = true)))
        throw(Shown(values))
    end
    # An array in a tuple which is in the array.
    function fail_show_circle(text::String)
        values = Any[]
        push!(values, (values = values, text = text))
        push!(values, make_note(values))
        push!(values, Tree((first = values, second = 1)))
        throw(Shown((a = 1, b = values)))
    end
    # Where the print shows the parts of a tuple without their names, Julia looks for the same tuple around it.
    function fail_show_same(text::String)
        inner = make_note(1)
        first = make_note((value = 1,))
        second = make_note(make_note(make_note((1,))))
        third = make_note(((1,), (hide(inner),)))
        throw(Shown(((1,), inner, first, second, third, (inner, (inner, 1)), ((a = 1,), ((a = 1,), 2)))))
    end
    function fail_show_type(text::String)
        throw(Shown((typeof((a = 1, b = text)), @NamedTuple{a,b::Int}, @NamedTuple{}, NamedTuple, typeof((a = (1, 2), b = (c = 1,))), Tuple{@NamedTuple{a::Int}},
            Vector{@NamedTuple{a}}, @NamedTuple{a::Union{Nothing,Int}})))
    end
    function fail_thrown_assert(text::String)
        return show(hide((1, (a = (1, 2), b = hide((c = make_note(1),)))))::Int)
    end
    function fail_equal_types(text::String)
        a = (a = 1,)
        return show(hide((a, a, a, a, a, (b = 1,), (b = 1,), (b = 1,), (b = 1,)))::Int)
    end
    """

@testset "named tuples in the places of open types" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(OPEN_NAMED_TUPLES, make_calls(OPEN_NAMED_TUPLES); copy_limit) == []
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
    function get_options(x::Int)::NamedTuple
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
    "return getfield(get_size(), :height)" => "Int",
    "return getfield((a = x, b = 1.5), :b)" => "Float64",
    "return getfield(get_size(), Symbol(\"height\"))" => "Int",
    "return getfield((a = x, b = 1.5), Symbol(\"b\"))" => "Any",
    "return getfield((a = get_open(x),), :a)" => "Any",
    "return make(x).a" => "Any",
    "return get_options(x).width" => "Any",
    "return getfield(get_options(x), :width)" => "Any",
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
    "return getfield(get_size(), :depth)" => ["@NamedTuple{width::Int,height::Int} has no field depth"],
    "return getfield((;), :depth)" => ["`NamedTuple()` has no part"],
    "return getfield((;), Symbol(\"a\"))" => ["`NamedTuple()` has no part"],
    "return getfield(get_size(), 1)" => ["`getfield` finds a part by its name; write the part with a number as `size[1]`"],
    "return getfield(get_size(), \"width\")" => ["the name of a part needs Symbol, the value gives String"],
    "return getfield(get_size(), get_open(x))" => ["the name of a part needs a value of an exact type, get_open(Int) gives Any; test it with `isa` first"],
    "return getfield((1, 2), 1)" => ["`getfield` needs a tuple with names, the value gives Tuple{Int,Int}; write a part as `pair[1]`"],
    "shape = Shape((width = 1, note = 2))\nreturn getfield(shape, :size)" => ["`getfield` needs a tuple with names, shape gives Shape; write a field as `value.name`"],
    "return getfield(get_open(x), :size)" => ["`getfield` needs a tuple with names, get_open(Int) gives Any; test it with `isa NamedTuple` first"],
    "options = get_options(x)\noptions.width = 3\nreturn 1" => ["the parts of a tuple can not change; make a new tuple"],
    "return get_open(x).width" => ["a value of Any can be no struct with a field width; test a tuple with names with `isa` first"],
    "size = nothing\nif x > 1\nsize = (a = x,)\nend\nreturn size.a" => ["a value of Union{Nothing,@NamedTuple{a::Int}} can be no struct with a field a; test a tuple with names with `isa` first"],
    "return @NamedTuple{a::Float64}[(a = 1,)]" => ["this array needs @NamedTuple{a::Float64}, the value gives @NamedTuple{a::Int}"],
    "return (a = 1, b = 2)[3]" => ["the value gives @NamedTuple{a::Int,b::Int}, which has no part 3"],
    "return get_size()[UInt8(1)]" => ["the index of a tuple with names needs Int, UInt8 gives UInt8"],
    "return get_size()[1.0]" => ["the index of a tuple with names needs Int, the value gives Float64"],
    "return get_size()[get_open(x)]" => ["the index of a tuple with names needs a value of an exact type, get_open(Int) gives Any; test it with `isa` first"],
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
    "size = (a = x,)\nif x > 1\nsize = (b = x,)\nend\nreturn typeof(size)" =>
        ["typeof needs a tuple whose parts have exact types, size gives NamedTuple; the type of such a tuple is not in the language yet"],
    "value = get_open(x)\nif value isa NamedTuple\nreturn use(value)\nend\nreturn 0" =>
        ["only the run knows whether use(NamedTuple) fits use(@NamedTuple{width::Int}), and a call selects no method by the types in a tuple yet; test value 1 with `isa @NamedTuple{width::Int}` first"],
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

# A field that the run finds by its name can hold a tuple with names. In a field with an exact type, the parts lie in the struct, and in a place of an open type, they lie
# behind an address with the names.
const NAMED_FIELD_PROGRAM = """
    mutable struct Knot
        number::Int
    end
    mutable struct Shelf
        size::@NamedTuple{width::Int,height::Int}
        parts::@NamedTuple{small::UInt8,value,inner::@NamedTuple{knot::Knot,rest::@NamedTuple{}},plain::Tuple{Bool,Float64}}
        choice::Union{Nothing,Int,@NamedTuple{value}}
        note::Any
        options::NamedTuple
        kept::@NamedTuple{value}
        empty::@NamedTuple{}
    end
    mutable struct Crate
        size::Int
        parts::Int
        choice::@NamedTuple{value::Int}
        note::@NamedTuple{value}
        options::Tuple{Int,Int}
        kept::@NamedTuple{value}
        empty::Int
    end
    function hide(value)::Any
        return value
    end
    function make_shelf(text::String)
        return Shelf((width = 1, height = 2), (small = UInt8(3), value = text, inner = (knot = Knot(4), rest = (;)), plain = (true, 0.5)), nothing, nothing, (a = 1,), (value = text,), (;))
    end
    function make_crate(text::String)
        return Crate(5, 6, (value = 7,), (value = text,), (8, 9), (value = 10,), 11)
    end
    @noinline function get_size(value)
        return value.size
    end
    @noinline function get_parts(value)
        return value.parts
    end
    @noinline function get_choice(value)
        return value.choice
    end
    @noinline function get_note(value)
        return value.note
    end
    @noinline function get_options(value)
        return value.options
    end
    @noinline function get_kept(value)
        return value.kept
    end
    @noinline function get_empty(value)
        return value.empty
    end
    @noinline function get_mixed(value::Union{Nothing,Crate,@NamedTuple{size::Int}})
        return value.size
    end
    function count_true(tests::Vector{Bool})
        total = 0
        for index in 1:length(tests)
            if tests[index]
                total = total + 1
            else
                total = total + 1000 * index
            end
        end
        return make_number_text(total)
    end
    function run_reads(text::String)
        shelf, crate = make_shelf(text), make_crate(text)
        size, parts, kept = get_size(shelf), get_parts(shelf), get_kept(shelf)
        tests = [size === (width = 1, height = 2), size isa @NamedTuple{width::Int,height::Int}, size isa @NamedTuple{height::Int,width::Int}, size === (1, 2), get_size(crate) === 5]
        push!(tests, parts isa NamedTuple && parts.value === text && parts.small === UInt8(3) && parts.plain === (true, 0.5))
        push!(tests, parts isa @NamedTuple{small::UInt8,value,inner::@NamedTuple{knot::Knot,rest::@NamedTuple{}},plain::Tuple{Bool,Float64}})
        push!(tests, parts isa @NamedTuple{small::UInt8,value::String,inner::@NamedTuple{knot::Knot,rest::@NamedTuple{}},plain::Tuple{Bool,Float64}})
        if parts isa NamedTuple
            inner = parts.inner
            if inner isa NamedTuple
                knot = inner.knot
                if knot isa Knot
                    knot.number = 40
                end
                push!(tests, inner.rest === (;))
            end
        end
        push!(tests, shelf.parts.inner.knot.number == 40)
        push!(tests, get_choice(shelf) === nothing)
        choice = get_choice(crate)
        push!(tests, choice isa @NamedTuple{value::Int} && choice.value == 7)
        push!(tests, get_note(crate) isa @NamedTuple{value})
        push!(tests, get_options(shelf) === (a = 1,))
        push!(tests, get_options(crate) === (8, 9))
        push!(tests, kept isa @NamedTuple{value} && kept.value === text)
        push!(tests, kept === (value = text,))
        push!(tests, kept === shelf.kept)
        push!(tests, get_kept(crate).value === 10)
        push!(tests, get_empty(shelf) === (;))
        push!(tests, get_mixed(crate) === 5)
        push!(tests, objectid(get_size(shelf)) == objectid(shelf.size) && objectid(kept) == objectid(shelf.kept))
        return count_true(tests)
    end
    @noinline function change!(value, place::String, new_value)
        if place == "size"
            value.size = new_value
        elseif place == "parts"
            value.parts = new_value
        elseif place == "choice"
            value.choice = new_value
        elseif place == "note"
            value.note = new_value
        elseif place == "options"
            value.options = new_value
        else
            value.empty = new_value
        end
        return 0
    end
    # All fields with this name have one type, so the code converts the tuple.
    @noinline function keep!(value, number::Int, text::String)
        if number == 1
            value.kept = (value = number,)
        elseif number == 2
            value.kept = (value = text,)
        else
            value.kept = (value = (value = number, name = text),)
        end
        return 0
    end
    function run_writes(text::String)
        shelf, crate, knot = make_shelf(text), make_crate(text), Knot(8)
        change!(shelf, "size", (width = 30, height = 40))
        other = make_shelf("other")
        other.parts = (small = UInt8(5), value = (c = 1, d = text), inner = (knot = knot, rest = (;)), plain = (false, 2.5))
        change!(shelf, "parts", other.parts)
        change!(shelf, "choice", other.kept)
        change!(shelf, "note", (a = (b = text,), c = knot))
        change!(shelf, "options", (value = 1, knot = knot))
        change!(shelf, "empty", (;))
        change!(crate, "choice", (value = 70,))
        change!(crate, "note", other.kept)
        for index in 1:500
            keep!(shelf, rem(index, 3), join_texts([text, "x"], "-"))
        end
        GC.gc()
        tests = [shelf.size === (width = 30, height = 40), shelf.parts === other.parts, shelf.parts.inner.knot === knot, shelf.parts.value === (c = 1, d = text)]
        push!(tests, shelf.choice === other.kept)
        push!(tests, shelf.note === (a = (b = text,), c = knot))
        push!(tests, shelf.options === (value = 1, knot = knot))
        push!(tests, crate.choice.value == 70 && crate.note === other.kept)
        push!(tests, shelf.kept.value === join_texts([text, "x"], "-"))
        keep!(crate, 1, text)
        push!(tests, crate.kept.value === 1)
        keep!(crate, 3, text)
        push!(tests, crate.kept.value === (value = 3, name = text))
        change!(shelf, "choice", 9)
        push!(tests, shelf.choice === 9)
        return count_true(tests)
    end
    # The run ends for each of them, and Julia gives a value or converts one.
    function use_limit(text::String)
        shelf = make_shelf(text)
        if text == "read"
            return describe_size(get_size((width = 1, size = 2)))
        elseif text == "missing"
            return describe_size(get_size((width = 1,)))
        elseif text == "mixed"
            return get_mixed((size = 1,))
        elseif text == "write"
            return change!((width = 1, size = 2), "size", 3)
        elseif text == "type"
            return change!(shelf, "size", (width = 1, height = UInt8(2)))
        elseif text == "written type"
            return change!(shelf, "choice", (value = 1,))
        elseif text == "name"
            return change!(shelf, "size", (width = 1, depth = 2))
        elseif text == "order"
            return change!(shelf, "size", (height = 1, width = 2))
        elseif text == "no names"
            return change!(shelf, "size", (1, 2))
        elseif text == "names"
            return change!(make_crate(text), "options", (a = 8, b = 9))
        end
        return change!(shelf, "options", (1, 2))
    end
    function describe_size(value)
        return 1
    end
    function run_limit(text::String)
        try
            return make_number_text(use_limit(text))
        catch exception
            return "a catch"
        end
    end
    """

@testset "a field that a run finds holds a tuple with names" begin
    runs = [name => argument for name in ("run_reads", "run_writes") for argument in ("", "héllo")]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(TEXT_FUNCTIONS * NAMED_FIELD_PROGRAM, runs; copy_limit) == []
    end
    is_tuple = "the value is a tuple with names; test it with `isa NamedTuple` before the use of its part size"
    size, parts = "the field size of Shelf is @NamedTuple{width::Int64, height::Int64}", "the run does not convert it"
    ends = ["read" => is_tuple, "missing" => is_tuple, "mixed" => is_tuple, "write" => is_tuple,
            "type" => "$size, and the new value is @NamedTuple{width::Int64, height::UInt8}; $parts",
            "written type" => "the field choice of Shelf is Union{Nothing, Int64, @NamedTuple{value}}, and the new value is @NamedTuple{value::Int64}; $parts",
            "name" => "$size, and the new value is @NamedTuple{width::Int64, depth::Int64}; $parts",
            "order" => "$size, and the new value is @NamedTuple{height::Int64, width::Int64}; $parts",
            "no names" => "$size, and the new value is Tuple{Int64, Int64}; $parts",
            "names" => "the field options of Crate is Tuple{Int64, Int64}, and the new value is @NamedTuple{a::Int64, b::Int64}; $parts",
            "tuple" => "the field options of Shelf is NamedTuple, and the new value is Tuple{Int64, Int64}; $parts"]
    results = run_calls(compile_program(TEXT_FUNCTIONS * NAMED_FIELD_PROGRAM), ["run_limit" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# The fields of these structs have tuple types whose values lie in memory in different ways: a part of an exact type lies in the struct, and a part of an open
# type is an address. No type of a tuple with names contains another one, so a use gives `Any` for `pair`, `exact` and `inner`. It gives the type
# `Tuple{NamedTuple,Int}`, which is no open type, for `nested` and `maybe`, and `Tuple{Any,@NamedTuple{a,b::Int8}}` for `last`.
const NAMED_LAYOUT_PROGRAM = """
    abstract type Holder end
    mutable struct Exact <: Holder
        pair::@NamedTuple{a::Int,b::Int}
        exact::@NamedTuple{a::Int,b::Int}
        inner::@NamedTuple{c::@NamedTuple{a::Int,b::Int8},d::Int}
        nested::Tuple{@NamedTuple{a::Int,b::Int8},Int}
        last::Tuple{Int,@NamedTuple{a,b::Int8}}
        maybe::Tuple{@NamedTuple{a::Int,b::Int},Int}
    end
    mutable struct Wide <: Holder
        pair::@NamedTuple{a,b::Int}
        exact::@NamedTuple{a::String,b::Int}
        inner::@NamedTuple{c::@NamedTuple{a,b::Int8},d::Int}
        nested::Tuple{NamedTuple,Int}
        last::Tuple{Any,@NamedTuple{a,b::Int8}}
        maybe::Tuple{NamedTuple,Int}
    end
    struct Empty <: Holder
        maybe::Nothing
    end
    struct Label <: Holder
        maybe::Union{Nothing,Tuple{NamedTuple,Int}}
    end
    function read_part(part::Any)::Int
        if part isa Int
            return part
        elseif part isa Int8
            return Int(part)
        elseif part isa String
            return 1000 * ncodeunits(part)
        elseif part isa NamedTuple
            return read_part(part.a) + 10 * read_part(part.b)
        end
        return 100000
    end
    @noinline function read_pair(value::Any)
        return read_part(value.pair)
    end
    @noinline function read_exact(value::Any)
        return read_part(value.exact)
    end
    @noinline function read_inner(value::Holder)
        inner = value.inner
        if inner isa NamedTuple
            return read_part(inner.c) + read_part(inner.d)
        end
        return 100000
    end
    @noinline function read_nested(value::Holder)
        nested = value.nested
        return read_part(nested[1].a) + 10 * read_part(nested[1].b) + nested[2]
    end
    @noinline function read_last(value::Holder)
        return read_part(value.last[1]) + read_part(value.last[2].a) + 10 * value.last[2].b
    end
    @noinline function read_maybe(value::Holder)
        maybe = value.maybe
        if maybe === nothing
            return 7
        end
        return read_part(maybe[1]) + maybe[2]
    end
    # The new tuples have the types of their values, and the fields of both structs can hold them.
    @noinline function change!(value::Holder, first::Int, text::Any)
        value.nested = ((a = first, b = Int8(2)), 3)
        value.maybe = ((a = first, b = 4), 14)
        value.exact = (a = text, b = 5)
        GC.gc()
        return read_nested(value) + read_maybe(value) + read_exact(value)
    end
    @noinline function copy!(value::Holder, other::Holder)
        value.pair = other.pair
        value.inner = other.inner
        value.nested = other.nested
        value.last = other.last
        GC.gc()
        return read_pair(value) + read_inner(value) + read_nested(value) + read_last(value)
    end
    @noinline function get_exact(value::Exact)
        return value.exact
    end
    @noinline function get_exact(value::Wide)
        return value.exact
    end
    @noinline function get_nested(value::Exact)
        return value.nested
    end
    @noinline function get_nested(value::Wide)
        return value.nested
    end
    @noinline function call_both(value::Any)
        exact, nested = get_exact(value), get_nested(value)
        return read_part(exact) + read_part(nested[1]) + nested[2]
    end
    function make_exact(number::Int)
        return Exact((a = number, b = 4), (a = number, b = 4), (c = (a = 5, b = Int8(6)), d = 1), ((a = 5, b = Int8(6)), 1), (number, (a = number, b = Int8(6))), ((a = 7, b = 8), 9))
    end
    function make_wide(text::String)
        return Wide((a = text, b = 4), (a = text, b = 4), (c = (a = text, b = Int8(6)), d = 2), ((b = Int8(6), a = text), 2), (text, (a = 1, b = Int8(6))), ((a = text, b = 8), 9))
    end
    function run_open_fields(text::String)
        exact, wide = make_exact(3), make_wide(text)
        return make_number_text(read_pair(exact) + read_exact(exact) + read_inner(exact) + 10000 * (read_pair(wide) + read_exact(wide) + read_inner(wide)))
    end
    function run_nested(text::String)
        return make_number_text(read_nested(make_exact(3)) + 10000 * read_nested(make_wide(text)))
    end
    function run_last(text::String)
        return make_number_text(read_last(make_exact(3)) + 10000 * read_last(make_wide(text)))
    end
    function run_maybe(text::String)
        sum = 0
        for value in Holder[make_exact(3), make_wide(text), Empty(nothing), Label(nothing), Label(((a = text, b = 1), 2)), Label(((b = 3, a = 4, c = text), 5))]
            sum = 3 * sum + read_maybe(value)
        end
        return make_number_text(sum)
    end
    function run_changes(text::String)
        exact, wide = make_exact(3), make_wide("old")
        sum = change!(exact, 20, 21) + 10000 * change!(wide, 30, text)
        if exact.nested !== ((a = 20, b = Int8(2)), 3) || wide.nested !== ((a = 30, b = Int8(2)), 3) || exact.exact !== (a = 21, b = 5) || wide.exact !== (a = text, b = 5)
            return "another value"
        end
        return make_number_text(sum)
    end
    function run_copies(text::String)
        exact, wide = make_exact(3), make_wide("old")
        sum = copy!(exact, make_exact(30)) + 10000 * copy!(wide, make_wide(text))
        if exact.pair !== (a = 30, b = 4) || wide.pair !== make_wide(text).pair || exact.last !== make_exact(30).last || wide.last !== make_wide(text).last
            return "another value"
        end
        return make_number_text(sum)
    end
    function run_calls(text::String)
        return make_number_text(call_both(make_exact(3)) + 10000 * call_both(make_wide(text)))
    end
    # Each value has the type that its field gives it, and not only that of its parts.
    @noinline function name_types(value::Any)
        pair, exact, nested, last = value.pair, value.exact, value.nested, value.last
        types = 0
        for test in [pair isa @NamedTuple{a::Int,b::Int}, pair isa @NamedTuple{a,b::Int}, exact isa @NamedTuple{a::Int,b::Int}, exact isa @NamedTuple{a::String,b::Int},
                     nested isa Tuple{@NamedTuple{a::Int,b::Int8},Int}, nested[1] isa @NamedTuple{b::Int8,a::String}, last isa Tuple{Int,@NamedTuple{a,b::Int8}},
                     last isa Tuple{String,@NamedTuple{a,b::Int8}}, last[2] isa @NamedTuple{a::Int,b::Int8}]
            types = 2 * types
            if test
                types = types + 1
            end
        end
        return types
    end
    function run_types(text::String)
        return make_number_text(name_types(make_exact(3)) + 1000 * name_types(make_wide(text)))
    end
    """

@testset "a field of two structs has tuple types with names of two layouts" begin
    names = ("run_open_fields", "run_nested", "run_last", "run_maybe", "run_changes", "run_copies", "run_calls", "run_types")
    @test find_differences(TEXT_FUNCTIONS * NAMED_LAYOUT_PROGRAM, [name => argument for name in names for argument in ("", "abc")]) == []
end

@testset "a name that no part of a tuple has" begin
    program = compile_program(NAMED_TUPLE_FUNCTIONS * """
        function make_options(text::String)::NamedTuple
            return (width = 1, height = text)
        end
        function read_depth(text::String)
            try
                return show(make_options(text).depth)
            catch
                return "caught"
            finally
                text = "the end"
            end
        end
        """)
    # Julia throws a `FieldError`, whose field `type` is a type that only the run knows. The language does not have it, so no `catch` takes the end of the run.
    result = only(run_calls(program, ["read_depth" => "a"]))
    @test (result.outcome, result.text) == (Giulia.stopped, "no part of the tuple has the name depth, its names are width,height")
end
