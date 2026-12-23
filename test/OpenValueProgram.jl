# Programs with values of open types, calls that select their method and addresses of C, and edits of them, for the report of a test that does not pass.

const SHAPE_PROGRAM = """
    abstract type Shape end
    struct Box <: Shape
        side::Int
    end
    struct Ring <: Shape
        size::Int
    end
    function area(box::Box)
        return box.side * box.side
    end
    function area(ring::Ring)
        return 3 * ring.size
    end
    function area(shape::Shape)
        return 5
    end
    function total(shapes::Vector{Shape})
        sum = 0
        for shape in shapes
            sum = sum + area(shape)
        end
        return sum
    end
    function make_shapes()
        shapes = Shape[]
        push!(shapes, Box(2))
        push!(shapes, Ring(1))
        return shapes
    end
    function test_total()
        return total(make_shapes()) == 7
    end
    function pick(shapes::Vector{Shape}, index::Int)::Shape
        return shapes[index]
    end
    function test_pick()
        return pick(make_shapes(), 2) === Ring(1)
    end
    function kind_of(shapes::Vector{Shape}, index::Int)
        return typeof(shapes[index])
    end
    function test_kind()
        return kind_of(make_shapes(), 2) === typeof(Ring(1))
    end
    mutable struct Holder
        item::Shape
    end
    function choose!(holder::Holder, shapes::Vector{Shape})
        holder.item = shapes[2]
        return holder
    end
    function test_choose()
        holder = Holder(Box(0))
        choose!(holder, make_shapes())
        return holder.item === Ring(1)
    end
    function mark!(holder::Holder, shape::Shape)
        holder.item = shape
        return 0
    end
    function mark!(holder::Holder, box::Box)
        holder.item = box
        return 0
    end
    function test_mark()
        holder = Holder(Box(0))
        mark!(holder, make_shapes()[2])
        return holder.item === Ring(1)
    end
    function corner(ring::Ring)
        return 1
    end
    function count_corners(shapes::Vector{Shape})
        count = 0
        for shape in shapes
            if hasmethod(corner, Tuple{typeof(shape)})
                count = count + 1
            end
        end
        return count
    end
    function test_corners()
        return count_corners(make_shapes()) == 1
    end
    function grow(shape::Shape; by::Int = 1)
        return by
    end
    function grow(ring::Ring; by::Int = 1, more::Int = 2)
        return ring.size + by + more
    end
    function test_grow()
        shapes = make_shapes()
        return grow(shapes[1]; by = 4) + grow(shapes[2]; by = 5) == 12
    end
    function add_area(shape::Shape, item::Any)
        return area(shape)
    end
    function add_area(ring::Ring, item::Int)
        return item + invoke(add_area, Tuple{Shape, Any}, ring, item)
    end
    function test_next()
        shape = make_shapes()[2]
        return add_area(shape, 1) + invoke(add_area, Tuple{typeof(shape), Any}, shape, 1) == 7
    end
    function make_items()
        items = Any[]
        push!(items, 1)
        push!(items, "a")
        return items
    end
    function test_items()
        return make_items()[1] === 1
    end
    """

# `area(Ring(1))` gives 5 without its own method.
const SHAPE_PROGRAM_WITHOUT_RING = replace(SHAPE_PROGRAM, "function area(ring::Ring)\n    return 3 * ring.size\nend\n" => "")

# A method that a call selects calls a changed function.
const TRIPLE_PROGRAM = replace(SHAPE_PROGRAM, "return 3 * ring.size" => "return triple(ring.size)") * """
    function triple(number::Int)
        return 3 * number
    end
    struct Dot <: Shape
        size::Int
    end
    """

# Addresses that a program makes from `C_NULL`, so their numbers are the same in each run.
const ADDRESS_PROGRAM = """
    struct Pair
        first::Cint
        next::Ptr{Pair}
    end
    function find_place(start::Ptr{Cvoid}, count::Int)
        return Pair(Cint(count), Ptr{Pair}(start + 8 * count))
    end
    function test_place()
        return Int(find_place(C_NULL, 2).next) == 16
    end
    """

# A call with keywords whose method the server knows. The default value of a keyword calls a function.
const KEYWORD_PROGRAM = """
    function halve(size::Int)
        return div(size, 2)
    end
    function grow(size::Int; by::Int = 1, more::Int = halve(size))
        sizes = [size, by]
        return sizes[2] + size + halve(by) + more
    end
    function test_grow()
        return grow(1; by = 5) == 8
    end
    """

# Tuples whose types the code knows, and the same tuples in places of open types.
const TUPLE_TEST_PROGRAM = """
    mutable struct Counter
        total::Int
    end
    function split_number(number::Int)
        return (div(number, 10), rem(number, 10))
    end
    function test_split()
        high, low = split_number(47)
        return high == 4 && low == 7
    end
    function make_items(text::String)
        items = Any[]
        push!(items, (UInt8(1), text, (2, 3.5)))
        push!(items, ())
        return items
    end
    function test_items()
        return make_items("a")[1] === (UInt8(1), "a", (2, 3.5))
    end
    function add_first!(pairs::Vector{Tuple{Counter,Int}})
        for (counter, number) in pairs
            counter.total = counter.total + number
        end
        return length(pairs)
    end
    function test_first()
        counter = Counter(1)
        add_first!([(counter, 2)])
        return counter.total == 3
    end
    function add_open!(items::Vector{Any}, number::Int)
        pair = items[1]
        if pair isa Tuple{Int,Counter}
            pair[2].total = number
        end
        return nothing
    end
    function test_open()
        counter = Counter(1)
        items = Any[]
        push!(items, (5, counter))
        add_open!(items, 4)
        return counter.total == 4
    end
    """

# Tuples with names whose types the code knows, and tuples with names in places of `NamedTuple` and of `Any`.
const NAMED_TUPLE_TEST_PROGRAM = """
    mutable struct Counter
        total::Int
    end
    function make_size(number::Int)
        return (width = number, height = 2 * number)
    end
    function test_size()
        size = make_size(3)
        return size.width == 3 && size.height == 6
    end
    function make_options(text::String)
        options = NamedTuple[]
        push!(options, (name = text, size = (width = 1, height = 2.5)))
        push!(options, (;))
        return options
    end
    function test_options()
        options = make_options("a")
        return options[1] === (name = "a", size = (width = 1, height = 2.5)) && options[2] === (;)
    end
    function make_note(value)::@NamedTuple{value}
        return (value = value,)
    end
    function make_notes()
        notes = Any[]
        push!(notes, make_note(1))
        return notes
    end
    function test_notes()
        return make_notes()[1] isa @NamedTuple{value}
    end
    function add_steps!(rows::Vector{@NamedTuple{counter::Counter,step::Int}})
        for row in rows
            row.counter.total = row.counter.total + row.step
        end
        return length(rows)
    end
    function test_steps()
        counter = Counter(1)
        add_steps!([(counter = counter, step = 2)])
        return counter.total == 3
    end
    function add_open!(items::Vector{Any}, number::Int)
        item = items[1]
        if item isa @NamedTuple{step::Int,counter::Counter}
            item.counter.total = number
        end
        return nothing
    end
    function test_open()
        counter = Counter(1)
        items = Any[]
        push!(items, (step = 5, counter = counter))
        add_open!(items, 4)
        return counter.total == 4
    end
    function hold_value(value)
        return (first = value, second = 1)
    end
    function test_hold()
        return hold_value(Counter(4)).second == 1
    end
    """

change_shapes(edit) = (SHAPE_PROGRAM, replace(SHAPE_PROGRAM, edit))
change_tuples(edit) = (TUPLE_TEST_PROGRAM, replace(TUPLE_TEST_PROGRAM, edit))
change_named_tuples(edit) = (NAMED_TUPLE_TEST_PROGRAM, replace(NAMED_TUPLE_TEST_PROGRAM, edit))

"""
For each test: the test, its programs, and the first difference that the report gives: the call, the place, and the value before and now, as they
stand in the answer. A program is a text, or a command with a name, such as `"delete" => "area(Ring)"`.
"""
const OPEN_VALUE_CASES = [
    # A changed method that a call selects.
    ("test_total()", change_shapes("3 * ring.size" => "4 * ring.size"), ("area(Ring(1))", "result", "3", "4")),
    # A result of an open type with another type, and an element of an open type with another value.
    ("test_pick()", change_shapes("return shapes[index]" => "return shapes[1]"), ("pick([Box(2), Ring(1)], 2)", "result", "Ring(1)", "Box(2)")),
    ("test_total()", change_shapes("push!(shapes, Ring(1))" => "push!(shapes, Ring(2))"), ("make_shapes()", "result[2].size", "1", "2")),
    # A field of an open type that the call writes.
    ("test_choose()", change_shapes("holder.item = shapes[2]" => "holder.item = shapes[1]"),
     ("choose!(Holder(Box(0)), [Box(2), Ring(1)])", "holder.item", "Ring(1)", "Box(2)")),
    # A number and a text in a box.
    ("test_items()", change_shapes("push!(items, 1)" => "push!(items, 2)"), ("make_items()", "result[1]", "1", "2")),
    ("test_items()", change_shapes("push!(items, 1)" => "push!(items, \"1\")"), ("make_items()", "result[1]", "1", "\\\"1\\\"")),
    # A type as a value.
    ("test_kind()", change_shapes("typeof(shapes[index])" => "typeof(shapes[1])"), ("kind_of([Box(2), Ring(1)], 2)", "result", "Ring", "Box")),
    # A method that is gone, and a new method that wins.
    ("test_total()", (SHAPE_PROGRAM, "delete" => "area(Ring)"), ("area(Ring(1))", "result", "3", "5")),
    # A place in an argument of a call that selects, which a new method that wins writes.
    ("test_mark()", (SHAPE_PROGRAM, SHAPE_PROGRAM * "function mark!(holder::Holder, ring::Ring)\n    holder.item = Box(1)\n    return 0\nend\n"),
     ("mark!(Holder(Box(0)), Ring(1))", "argument 1.item", "Ring(1)", "Box(1)")),
    # A call with a keyword selects a changed method, and a new method.
    ("test_grow()", change_shapes("ring.size + by + more" => "ring.size + by - more"), ("grow(Ring(1), 5, 2)", "result", "8", "4")),
    ("test_grow()", (SHAPE_PROGRAM, SHAPE_PROGRAM * "function grow(box::Box; by::Int = 1)\n    return 2 * by\nend\n"), ("grow(Box(2), 4)", "result", "4", "8")),
    # A changed function that a default value calls, and a run that ends in the body of a function with keywords.
    ("test_grow()", (KEYWORD_PROGRAM, replace(KEYWORD_PROGRAM, "div(size, 2)" => "div(size + 4, 2)")), ("halve(1)", "result", "0", "2")),
    ("test_grow()", (KEYWORD_PROGRAM, replace(KEYWORD_PROGRAM, "sizes[2]" => "sizes[3]")),
     ("grow(1, 5, 0)", nothing, "8", "the index 3 is outside, the number of elements is 2")),
    # A method that an `invoke` names, and a new method that an `invoke` with `typeof` of a value of an open type selects.
    ("test_next()", change_shapes("return area(shape)" => "return 2 * area(shape)"), ("add_area(Ring(1), 1)", "result", "3", "6")),
    ("test_next()", (SHAPE_PROGRAM, SHAPE_PROGRAM * "function add_area(ring::Ring, item::Any)\n    return 9\nend\n"), ("add_area(Ring(1), 1)", "result", "3", "9")),
    # A new method that changes the answer of `hasmethod` in the run.
    ("test_corners()", (SHAPE_PROGRAM, SHAPE_PROGRAM * "function corner(box::Box)\n    return 4\nend\n"),
     ("count_corners([Box(2), Ring(1)])", "result", "1", "2")),
    ("test_total()", (replace(SHAPE_PROGRAM_WITHOUT_RING, "== 7" => "== 9"), replace(SHAPE_PROGRAM, "== 7" => "== 9")), ("area(Ring(1))", "result", "5", "3")),
    # An address as an argument, and in a field of a result.
    ("test_place()", (ADDRESS_PROGRAM, replace(ADDRESS_PROGRAM, "8 * count" => "4 * count")),
     ("find_place(Ptr{Nothing}(0x0000000000000000), 2)", "result.next", "Ptr{Pair}(0x0000000000000010)", "Ptr{Pair}(0x0000000000000008)")),
    # A part of a tuple in a result, and a tuple as an argument.
    ("test_split()", change_tuples("rem(number, 10)" => "rem(number, 9)"), ("split_number(47)", "result[2]", "7", "2")),
    ("test_first()", change_tuples("counter.total + number" => "number"), ("add_first!([(Counter(1), 2)])", "pairs[1][1].total", "3", "2")),
    # A part of a tuple in a place of an open type, a tuple with another count of parts, and an object that such a tuple holds.
    ("test_items()", change_tuples("(2, 3.5)))\n" => "(2, 4.5)))\n"), ("make_items(\\\"a\\\")", "result[1][3][2]", "3.5", "4.5")),
    ("test_items()", change_tuples("text, (2, 3.5)))\n" => "text))\n"),
     ("make_items(\\\"a\\\")", "result[1]", "(UInt8(1), \\\"a\\\", (2, 3.5))", "(UInt8(1), \\\"a\\\")")),
    ("test_open()", change_tuples("total = number" => "total = number + 1"), ("add_open!([(5, Counter(1))], 4)", "items[1][2].total", "4", "5")),
    # The same for tuples with names. A tuple with other names, a tuple without parts and a tuple with another written type of a part are other values.
    ("test_size()", change_named_tuples("height = 2 * number" => "height = 3 * number"), ("make_size(3)", "result.height", "6", "9")),
    ("test_steps()", change_named_tuples("+ row.step" => "+ 1"), ("add_steps!([(counter = Counter(1), step = 2)])", "rows[1].counter.total", "3", "2")),
    ("test_options()", change_named_tuples("height = 2.5)))\n    push!" => "height = 4.5)))\n    push!"), ("make_options(\\\"a\\\")", "result[1].size.height", "2.5", "4.5")),
    ("test_options()", change_named_tuples("(name = text" => "(title = text"),
     ("make_options(\\\"a\\\")", "result[1]", "(name = \\\"a\\\", size = (width = 1, height = 2.5))", "(title = \\\"a\\\", size = (width = 1, height = 2.5))")),
    ("test_options()", change_named_tuples("push!(options, (;))" => "push!(options, (a = text,))"), ("make_options(\\\"a\\\")", "result[2]", "NamedTuple()", "(a = \\\"a\\\",)")),
    ("test_notes()", change_named_tuples("make_note(1))" => "(value = 1,))"), ("make_notes()", "result[1].value", "1", "1 of another type")),
    ("test_open()", change_named_tuples("total = number" => "total = number + 1"), ("add_open!([(step = 5, counter = Counter(1))], 4)", "items[1].counter.total", "4", "5")),
    ("test_hold()", change_named_tuples("second = 1)" => "second = 2)"), ("hold_value(Counter(4))", "result.second", "1", "2")),
    # A new method changes the call that selects, and the method that it selects calls a changed function.
    ("test_total()", (TRIPLE_PROGRAM, replace(TRIPLE_PROGRAM, "3 * number" => "4 * number") * "function area(dot::Dot)\n    return 0\nend\n"),
     ("triple(1)", "result", "3", "4")),
]
