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

# `get_size` finds a field by its name, and `put_item!` writes one.
const NAMED_FIELD_PROGRAM = """
    struct Box
        size::Int
        weight::Int
    end
    struct Ring
        size::Int
    end
    mutable struct Holder
        item::Any
    end
    function get_size(value)
        return value.size
    end
    function put_item!(holder, item)
        holder.item = item
        return 0
    end
    function test_sizes()
        return get_size(Ring(5)) + get_size(Box(1, 2)) == 6
    end
    function test_put()
        holder = Holder(1)
        put_item!(holder, Box(3, 4))
        return holder.item === Box(3, 4)
    end
    function corner(ring::Ring)
        return ring.size
    end
    function has_corner(value)
        return hasmethod(corner, Tuple{typeof(value)})
    end
    function test_corner()
        return has_corner(Ring(5)) && !has_corner(Box(1, 2))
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
    function add_counter(counters::Tuple{Vararg{Counter}}, counter::Counter)::Tuple{Vararg{Counter}}
        return (counters..., counter)
    end
    function test_counters()
        return add_counter((Counter(1), Counter(2)), Counter(3))[3].total == 3
    end
    function catch_index(numbers::Vector{Int}, index::Int)
        try
            return numbers[index]
        catch exception
            return exception
        end
    end
    function test_index()
        exception = catch_index([1, 2], 3)
        return exception isa BoundsError && exception.i === (3,)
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

# After the change of `start_writer`, `add_more!` starts a task that did not run before.
const NEW_TASK_PROGRAM = """
    function start_writer(steps::Vector{Int}, count::Int)
        task = Task(() -> push!(steps, count))
        schedule(task)
        return task
    end
    function add_more!(steps::Vector{Int})
        if steps[1] > 3
            extra = Task(() -> push!(steps, 0))
            schedule(extra)
            wait(extra)
        end
        return nothing
    end
    function test_more()
        steps = Int[]
        wait(start_writer(steps, 3))
        add_more!(steps)
        return length(steps) == 1
    end
    """
const NEW_TASK_EDIT = replace(NEW_TASK_PROGRAM, "push!(steps, count)" => "push!(steps, count + 1)")

change_shapes(edit) = (SHAPE_PROGRAM, replace(SHAPE_PROGRAM, edit))
change_tuples(edit) = (TUPLE_TEST_PROGRAM, replace(TUPLE_TEST_PROGRAM, edit))
change_named_tuples(edit) = (NAMED_TUPLE_TEST_PROGRAM, replace(NAMED_TUPLE_TEST_PROGRAM, edit))

"""
For each test: the test, its programs, and the first difference that the report gives: the call, the place, and the value before and now, as they
stand in the answer. A program is a text, or a command with one or more names, such as `"delete" => "area(Ring)"`.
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
    # The same in a function whose copy the test holds.
    ("test_corner()", (NAMED_FIELD_PROGRAM, "function corner(box::Box)\n    return 4\nend"), ("has_corner(Box(1, 2))", "result", "false", "true")),
    ("test_total()", (replace(SHAPE_PROGRAM_WITHOUT_RING, "== 7" => "== 9"), replace(SHAPE_PROGRAM, "== 7" => "== 9")), ("area(Ring(1))", "result", "5", "3")),
    # An address as an argument, and in a field of a result.
    ("test_place()", (ADDRESS_PROGRAM, replace(ADDRESS_PROGRAM, "8 * count" => "4 * count")),
     ("find_place(Ptr{Nothing}(0x0000000000000000), 2)", "result.next", "Ptr{Pair}(0x0000000000000010)", "Ptr{Pair}(0x0000000000000008)")),
    # A new name of a field changes no code, and the test holds a copy of the function that finds the field by its name.
    ("test_sizes()", (NAMED_FIELD_PROGRAM, "rename" => ["Box.size", "width"]), ("get_size(Box(1, 2))", nothing, "1", "a value of Box has no field size")),
    ("test_sizes()", (NAMED_FIELD_PROGRAM, "rename" => ["Box.size", "width"], "rename" => ["Box.weight", "size"]), ("get_size(Box(1, 2))", "result", "1", "2")),
    # A write into a field that the run finds by its name.
    ("test_put()", (NAMED_FIELD_PROGRAM, replace(NAMED_FIELD_PROGRAM, "holder.item = item" => "holder.item = item.size")),
     ("put_item!(Holder(1), Box(3, 4))", "holder.item", "Box(3, 4)", "3")),
    # A part of a tuple in a result, and a tuple as an argument.
    ("test_split()", change_tuples("rem(number, 10)" => "rem(number, 9)"), ("split_number(47)", "result[2]", "7", "2")),
    ("test_first()", change_tuples("counter.total + number" => "number"), ("add_first!([(Counter(1), 2)])", "pairs[1][1].total", "3", "2")),
    # A part of a tuple in a place of an open type, a tuple with another count of parts, and an object that such a tuple holds.
    ("test_items()", change_tuples("(2, 3.5)))\n" => "(2, 4.5)))\n"), ("make_items(\\\"a\\\")", "result[1][3][2]", "3.5", "4.5")),
    ("test_items()", change_tuples("text, (2, 3.5)))\n" => "text))\n"),
     ("make_items(\\\"a\\\")", "result[1]", "(UInt8(1), \\\"a\\\", (2, 3.5))", "(UInt8(1), \\\"a\\\")")),
    ("test_open()", change_tuples("total = number" => "total = number + 1"), ("add_open!([(5, Counter(1))], 4)", "items[1][2].total", "4", "5")),
    # A tuple whose count of parts only the run knows, the tuple in a field of an exception, and a tuple that the run throws.
    ("test_counters()", change_tuples("(counters..., counter)" => "(counters..., Counter(4))"), ("add_counter((Counter(1), Counter(2)), Counter(3))", "result[3]", "Counter(3)", "Counter(4)")),
    ("test_index()", change_tuples("numbers[index]" => "numbers[index + 1]"), ("catch_index([1, 2], 3)", "result.i[1]", "3", "4")),
    ("test_split()", change_tuples("return (div(number, 10)" => "if number > 40\n throw((number, \"a\"))\n end\n return (div(number, 10)"), ("split_number(47)", nothing, "(4, 7)", "(47, \\\"a\\\")")),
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
    # The function of a task gives something else, and then a function without a change starts a task that only the new program runs.
    ("test_more()", (NEW_TASK_PROGRAM, NEW_TASK_EDIT), ("closure 1 of start_writer(Vector{Int}, Int)()", "steps[1]", "3", "4")),
    # A new method changes the call that selects, and the method that it selects calls a changed function.
    ("test_total()", (TRIPLE_PROGRAM, replace(TRIPLE_PROGRAM, "3 * number" => "4 * number") * "function area(dot::Dot)\n    return 0\nend\n"),
     ("triple(1)", "result", "3", "4")),
]

# `test_box` and `test_ring` read the field `size` by its name, and `test_put` writes the field `item` by its name.
const FOUND_FIELD_PROGRAM = """
    abstract type Shape end
    abstract type Round <: Shape end
    struct Box <: Shape
        size::Int
        weight::Int
    end
    struct Ring <: Round
        size::Int
    end
    mutable struct Holder
        item::Shape
        count::Int
    end
    # The two fields `item` take each value together, so the compiler accepts the write in `put_item!`.
    mutable struct Basket
        item::Any
    end
    function get_size(value)
        return value.size
    end
    function put_item!(holder, item)
        holder.item = item
        return 0
    end
    function test_box()
        return get_size(Box(2, 3)) == 2
    end
    function test_ring()
        return get_size(Ring(1)) == 1
    end
    function test_put()
        holder = Holder(Ring(1), 0)
        put_item!(holder, Box(4, 5))
        return holder.item isa Box
    end
    """

"""
Edits of `FOUND_FIELD_PROGRAM`, one after the other: the command with its input, then how many slots compiled, how many tests ran, and the tests that did
not pass. A test runs again only when what it found by a name changed, and no code of a method changes.
"""
const FOUND_FIELD_EDITS = [
    # The two fields have one type, so no code changes, and the name finds the other number.
    (["set", "main"], "struct Box <: Shape\n    weight::Int\n    size::Int\nend\n") => (0, 1, ["test_box()"]),
    (["set", "main"], "struct Box <: Shape\n    size::Int\n    weight::Int\nend\n") => (0, 0, []),
    (["rename", "main", "Box.size", "width"], "") => (0, 1, ["test_box()"]),
    (["rename", "main", "Box.width", "size"], "") => (0, 0, []),
    # No test has a value of the new struct.
    (["set", "main"], "struct Cube <: Shape\n    size::Int\nend\n") => (0, 0, []),
    # Only the write reads the abstract types above `Box`.
    (["set", "main"], "struct Box <: Round\n    size::Int\n    weight::Int\nend\n") => (1, 1, []),
    (["set", "main"], "struct Box\n    size::Int\n    weight::Int\nend\n") => (1, 1, ["test_put()"]),
    (["set", "main"], "struct Box <: Shape\n    size::Int\n    weight::Int\nend\n") => (0, 0, [])]

# After a new name, two fields of `Box` have the name `size`, so a use by this name does not say which one it means.
const MORE_FIELDS_EDIT = ["rename", "main", "Box.weight", "size"]

"""
Send an edit, and return what its answer says about the tests, in the form of `FOUND_FIELD_EDITS`. The answer to `rename` says nothing about them, so the
answer to `test` follows it.
"""
function send_tested_edit(send, arguments, input)
    code, answer = send(arguments...; input)
    code == 0 || error("the edit is refused: $answer")
    contains(answer, "\"tests\"") || (answer = last(send("test", "main")))
    function read_count(name)
        count = match(Regex("\"$(name)_count\": (\\d+)"), answer)
        return count === nothing ? count_matches(match(Regex("\"$name\": \\[(.*?)\\]"), answer)[1]) : parse(Int, count[1])
    end
    count_matches(list) = length(collect(eachmatch(r"\"[^\"]*\"", list)))
    return read_count("compiled"), read_count("ran"), [found[1] for found in eachmatch(r"\"test\": \"([^\"]*)\"", answer)]
end

"""
A program where `count` functions read the field `size` of an `Item` by its number and `count` others find it by its name. Each one has a test, and `make_item`
makes each value.
"""
make_field_use_program(count) = """
    struct Item
        size::Int
        weight::Int
    end
    struct Other
        size::Int
    end
    function make_item(size::Int)
        return Item(size, 0)
    end
    """ * join("""
    function read_$index(item::Item)
        return item.size + $index
    end
    function find_$index(item)
        return item.size === $index
    end
    function test_read_$index()
        return read_$index(make_item(1)) == $(index + 1)
    end
    function test_find_$index()
        return find_$index(make_item($index))
    end
    """ for index in 1:count)

"""
Edits of this program, one after the other: the command with its input, and how many slots compile and how many tests run. Each function that takes an `Item`
as one, `make_item`, and each test, which holds a copy of `make_item`, compile when the struct has another size. The type itself is a slot too.
"""
make_field_use_edits(count) = [
    # A new name of the field compiles nothing, and repeats the tests that found it. The old name gives the old results.
    (["rename", "main", "Item.size", "width"], "") => (0, count),
    (["rename", "main", "Item.width", "size"], "") => (0, 0),
    # A new field at the end and one before the others compile no function that finds the field by its name.
    (["set", "main"], "struct Item\n    size::Int\n    weight::Int\n    height::Int\nend\nfunction make_item(size::Int)\n    return Item(size, 0, 0)\nend\n") =>
        (3count + 2, 2count),
    (["set", "main"], "struct Item\n    depth::Int\n    size::Int\n    weight::Int\n    height::Int\nend\nfunction make_item(size::Int)\n    return Item(0, size, 0, 0)\nend\n") =>
        (3count + 2, 2count),
    # A new struct with such a field does nothing, also when its field has another type: `item.size` with `item::Any` has the type `Any` before and after it.
    (["set", "main"], "struct Same\n    size::Int\nend\n") => (0, 0),
    (["set", "main"], "struct Wide\n    size::String\nend\n") => (0, 0),
    # A use that gets a known struct.
    (["set", "main"], "function find_1(item::Item)\n    return item.size === 1\nend\n") => (2, 1)]

# Each step adds what the name `size` finds in a `Step`.
const FOUND_FIELD_RUN = """
    struct State
        position::Int
    end
    struct Step
        size::Int
        count::Int
    end
    struct Jump
        size::Int
    end
    function get_size(value)
        return value.size
    end
    function make_state()
        return State(0)
    end
    function advance(state::State)
        return State(state.position + get_size(Step(1, 100)))
    end
    """

"""
Edit `FOUND_FIELD_RUN` while a process runs it, and return what the process says: how far a step goes, then the message of a new order of the fields and how
far a step goes after it, and then the message of a new name of the field and the fault of the next step.
"""
function edit_found_field_run(send, process)
    read_message() = (while is_state((line = readline(process);)) end; line)
    read_position() = parse(Int, match(r"\"position\": (\d+)", readline(process))[1])
    read_step() = (position = read_position(); read_position() - position)
    startswith(readline(process), "{\"program\": 2") || error("the program does not run")
    first_step = read_step()
    send("set", "main"; input = "struct Step\n    count::Int\n    size::Int\nend")
    message = read_message()
    second_step = read_step()
    send("rename", "main", "Step.size", "width")
    return first_step, message, second_step, read_message(), replace(read_message(), r"\"step\": \d+" => "\"step\": n")
end

const FOUND_FIELD_RUN_LINES = (1, "{\"program\": 3, \"changed\": []}", 100, "{\"program\": 4, \"changed\": []}",
                               "{\"step\": n, \"fault\": \"stopped\", \"reason\": \"a value of Step has no field size\"}")

# The type of a value, the value, and the type of a new method for it. The run finds only `Tuple` or `NamedTuple` as the type of such a value, and the call knows more.
# The last method takes no value of its call.
const TUPLE_SELECTIONS = [
    ("Tuple{Vararg{Int}}", "(1, 2)", "Tuple{Vararg{Int}}"), ("Tuple{Vararg{Int}}", "(1, 2)", "Tuple{Vararg{Real}}"), ("Tuple{Vararg{Int}}", "(1, 2)", "Tuple"),
    ("Tuple{Int,Vararg{String}}", "(1, \"a\")", "Tuple{Int,Vararg}"), ("Tuple", "(1, 2)", "Tuple"),
    ("Union{Nothing,Tuple{Int,Int}}", "(1, 2)", "Union{Nothing,Tuple{Int,Int}}"), ("Union{Nothing,Tuple{Vararg{Int}}}", "(1, 2)", "Union{Nothing,Tuple}"),
    ("Union{Nothing,@NamedTuple{a::Int}}", "(a = 1,)", "Union{Nothing,@NamedTuple{a::Int}}"), ("Union{Nothing,@NamedTuple{a::Int}}", "(a = 1,)", "Union{Nothing,NamedTuple}"),
    ("Tuple{Vararg{Int}}", "(1, 2)", "NamedTuple")]
const TUPLE_SELECTION_PROGRAM = join("""
    function get_$index(value)::$type
        return value
    end
    function count_$index(parts, number)
        return 1
    end
    function test_$index()
        return count_$index(get_$index($value), $index) == 1
    end
    """ for (index, (type, value, _)) in enumerate(TUPLE_SELECTIONS))
make_tuple_methods(result) = join("function count_$index(parts::$type, number)\n    return $result\nend\n" for (index, (_, _, type)) in enumerate(TUPLE_SELECTIONS))
const CHANGED_TUPLE_TESTS = Set("test_$index()" for index in 1:length(TUPLE_SELECTIONS)-1)
