# Constants whose value the program computes at the first use: the values compared with stock Julia, the errors of the definitions, and the faults of a run.

load_helpers("Example", "LanguageRun", "LanguageText")

const CONSTANT_TEXT = TEXT_FUNCTIONS * """
    struct Color
        red::Int
        green::Int
        opacity::Float64
    end
    mutable struct Entry
        name::String
        color::Color
        next::Union{Entry, Nothing}
        values::Vector{Any}
    end
    mutable struct Mark
    end
    struct Two
        first::Vector{Int}
        second::Vector{Int}
    end

    function make_color(red::Int, green::Int)::Color
        return Color(red, green, 0.5)
    end
    function make_names()
        names = String[]
        for index in 1:20
            push!(names, combine_texts(["name ", make_number_text(index)]))
        end
        return names
    end
    # The two entries lead to each other.
    function make_ring(color::Color)
        first = Entry("first", color, nothing, Any[1, "two", 'c', :four, nothing, 2.5])
        second = Entry("second", color, first, Any[first])
        first.next = second
        return first
    end
    function make_two()
        values = [1, 2, 3]
        return Two(values, values)
    end
    function make_marks()
        # A value without fields has the smallest memory.
        mark = Mark()
        return Any[mark, Mark(), mark, [mark], (Mark(), mark, Mark())]
    end
    function make_short_list()
        # The array starts at a later element of its block, and the block has more room.
        values = Int[]
        for index in 1:10
            push!(values, index)
        end
        popfirst!(values)
        popfirst!(values)
        return values
    end

    const SIZE = 3 + 4
    const DOUBLE = SIZE * 2
    const WHITE = make_color(255, SIZE)
    const NAMES = make_names()
    const SAME_NAMES = NAMES
    const MIXED::Vector{Any} = Any[1, "a", WHITE, NAMES]
    const RING = make_ring(WHITE)
    const TWO = make_two()
    const MARKS = make_marks()
    const SHORT = make_short_list()
    const NONE = Int[]
    const SMALL = UInt8[1, 2, 255]
    const COLORS = [WHITE, make_color(1, 2)]
    const PAIR = (WHITE, "pair", SIZE)
    const NAMED = (red = 1, names = NAMES)
    const ADD = x -> x + SIZE
    const ACTIONS = [x -> x + 1, x -> x * SIZE]
    const KIND = typeof(WHITE)
    const LETTER = Char(97 + SIZE)
    const IS_LARGE = SIZE > 5
    const TITLE = combine_texts(["the ", "title"])
    const DEPTH = ScopedValue(1)

    function fill_memory(count::Int)
        texts = String[]
        for index in 1:count
            push!(texts, combine_texts(["text ", make_number_text(index)]))
        end
        return length(texts)
    end
    function show_color(color::Color)
        return join_texts([make_number_text(color.red), make_number_text(color.green), make_number_text(Int(color.opacity * 10.0))], " ")
    end
    function count_values(value)::Int
        if value isa Vector{Any}
            count = 0
            for part in value
                count = count + count_values(part)
            end
            return count
        elseif value isa Entry
            return 100 + ncodeunits(value.name)
        elseif value isa String
            return ncodeunits(value)
        elseif value isa Int
            return value
        end
        return 1
    end

    function run_numbers(text::String)
        return join_texts([make_number_text(SIZE), make_number_text(DOUBLE), make_number_text(SIZE + DOUBLE * SIZE), make_number_text(Int(UInt32(LETTER))), TITLE], " ")
    end
    function run_color(text::String)
        return join_texts([show_color(WHITE), show_color(COLORS[2]), show_color(PAIR[1]), PAIR[2], make_number_text(WHITE.green)], ", ")
    end
    function run_names(text::String)
        return combine_texts([NAMES[1], join_texts(NAMES, " "), SAME_NAMES[3], NAMED.names[2], make_number_text(length(NAMES))])
    end
    function count_same_marks()
        inner = MARKS[5]::Tuple{Mark, Mark, Mark}
        marks = Any[MARKS[1], MARKS[2], MARKS[3], (MARKS[4]::Vector{Mark})[1], inner[1], inner[2], inner[3]]
        count = 0
        for first in marks
            for second in marks
                count = 2 * count + Int(first === second)
            end
        end
        return count
    end
    # The same object at each use, also behind another name and inside of another constant.
    function run_same(text::String)
        second = RING.next
        is_ring = second isa Entry && second.next === RING && second.values[1] === RING
        fill_memory(1000)
        return make_number_text(Int(NAMES === NAMES) + 2 * Int(SAME_NAMES === NAMES) + 4 * Int(MIXED[4] === NAMES) + 8 * Int(is_ring) + 16 * Int(TWO.first === TWO.second) +
                                32 * Int(NAMED.names === NAMES) + 64 * Int(objectid(RING) == objectid(RING)) + 128 * Int(objectid(RING) == objectid(NAMES)) + 256 * (count_same_marks() % 1000003))
    end
    function run_mixed(text::String)
        total = 0
        for value in MIXED
            total = total + count_values(value)
        end
        return make_number_text(total + count_values(RING.values) + count_values(RING))
    end
    function run_lists(text::String)
        total = length(NONE)
        for value in SHORT
            total = 3 * total + value
        end
        for value in SMALL
            total = total + Int(value)
        end
        # A copy can change.
        copied = copy(SHORT)
        push!(copied, 5)
        copied[1] = 100
        return join_texts([make_number_text(total), make_number_text(length(copied) + copied[1]), make_number_text(length(SHORT) + SHORT[1])], " ")
    end
    function run_calls(text::String)
        return make_number_text(ADD(ncodeunits(text))::Int + 10 * (ACTIONS[2](3)::Int) + 1000 * Int(KIND === Color) + 2000 * Int(IS_LARGE))
    end
    # The values stay while the run makes many others.
    function run_long(text::String)
        total = 0
        for index in 1:20
            total = total + fill_memory(300) + length(NAMES) + ncodeunits(NAMES[index]) + count_values(MIXED)
        end
        return make_number_text(total)
    end
    function run_places(text::String)
        read_inside = () -> DOUBLE + ncodeunits(NAMES[2])
        found = with(read_inside, DEPTH => SIZE)
        task = Task(() -> COLORS[1].red)
        schedule(task)
        return make_number_text(found + fetch(task)::Int)
    end
    function run_object(text::String)
        names = NAMES
        ring = RING
        name = names[20]
        fill_memory(3000)
        return combine_texts([name, ring.name, names[1]])
    end
    """

@testset "computed constants" begin
    names = [String(found[1]) for found in eachmatch(r"^function (run_\w+)\(text::String\)"m, CONSTANT_TEXT)]
    @test length(names) == 10
    calls = [name => argument for name in names for argument in ("", "abc")]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(CONSTANT_TEXT, calls; copy_limit) == []
    end
    program = compile_program(CONSTANT_TEXT; safety_level = 2)
    for each in ("1", "100")
        withenv("GIULIA_SEARCH_EACH" => each) do
            @test find_differences(program, CONSTANT_TEXT, calls) == []
        end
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

@testset "the errors of a computed constant" begin
    functions = """
        mutable struct Box
            value::Int
            inner::Vector{Int}
        end
        function make_loud()
            println("loud")
            return 1
        end
        function make_time()
            return Int(time_ns())
        end
        function make_list()
            return [1, 2]
        end
        function leave()
            return
        end
        function fail()
            error("no")
        end
        """
    find_constant_messages(definition) = find_messages(functions * definition, match(r"^const (\w+)", definition)[1])
    for definition in ("const A = 1 + 2", "const A = make_list()", "const A::Vector{Int} = make_list()", "const A::Any = make_list()", "const A = B\nconst B = make_list()", "const A = [make_list()]",
                       "const A = (1, 2)", "const A = -make_list()[1]", "const A = Box(1, make_list())", "const A = x -> x", "const A = nothing", "const A = Inf", "const A = (() -> make_time())", "const A::Float64 = 1",
                       "const A = Crate\nstruct Crate\n value::Int\nend\nfunction Crate(text::String)\n return Crate(ncodeunits(text))\nend",
                       "const A = Crate{Int}\nstruct Crate{T}\n value::T\nend\nfunction Crate{Int}(text::String)\n return Crate{Int}(ncodeunits(text))\nend")
        @test (definition, find_constant_messages(definition)) == (definition, [])
    end
    outside, same = ", and nothing says when a constant computes its value", ", and the value of a constant never changes"
    for (definition, message) in (
        "const A = make_loud()" => "make_loud() can have an effect outside of the program" * outside,
        "const A = println(\"loud\")" => "`println` has an effect outside of the program" * outside,
        "const A = time_ns()" => "`time_ns` can give another result each time" * same,
        "const A = make_time()" => "make_time() can give another result each time" * same,
        "const A = Task(make_list)" => "`Task` can give another result each time" * same,
        "const A::Vector{Any} = make_list()" => "the type of the constant A is Vector{Any}, make_list() gives Vector{Int}",
        "const A = leave()" => "leave() gives no value; a block of lines gives a value only with `return`",
        "const A = fail()" => "the computation of the constant A never comes back, so the constant has no value",
        "const A::Int = fail()" => "the computation of the constant A never comes back, so the constant has no value",
        "const A = 1 + fail()" => "the computation of the constant A never comes back, so the constant has no value",
        "const A = other()" => "there is no function or struct other",
        "const A = make_list" => "make_list is a function, and a constant is no second name of one; write a closure, such as `const A = value -> make_list(value)`",
        "const A = 1 + \"a\"" => "`+` needs two numbers, it gets Int and String",
        "const A = A + 1" => "the constant A needs itself and has no written type",
        "const A = B + 1\nconst B = A * 2" => "the constant A needs itself through B, and none of them has a written type",
        "const A::Int = B + 1\nconst B::Int = A * 2" => "the value of the constant A needs the constant itself through B",
        "const A::Int = read_it()\nfunction read_it()::Int\n return A + 1\nend" => "the value of the constant A needs the constant itself")
        @test (definition, find_constant_messages(definition)) == (definition, [message])
    end

    # A direct write is an error at the edit, and a new object with the same values can change.
    constants = functions * "struct Door\n items::Vector{Int}\nend\nfunction Base.setindex!(door::Door, value::Int, index::Int)\n println(value)\nend\nconst DOOR = Door([1])\nconst NAMES = make_list()\nconst BOX = Box(1, make_list())\nconst ALIAS = NAMES\nconst PAIR = (NAMES, 1)\n"
    find_method_messages(body) = find_messages(constants * "function f(x::Int)\n $body\nend", "f(Int)")
    never(name) = ["the value of the constant $name never changes, so nothing can write into it"]
    for (body, messages) in (
        "push!(NAMES, x)" => never("NAMES"), "pop!(NAMES)" => never("NAMES"), "popfirst!(NAMES)" => never("NAMES"), "NAMES[1] = x" => never("NAMES"), "NAMES[1] = NAMES[2] + x" => never("NAMES"),
        "push!(ALIAS, x)" => never("NAMES"), "BOX.value = x" => never("BOX"), "BOX.value = BOX.value + x" => never("BOX"), "setfield!(BOX, :value, x)" => never("BOX"),
        "y = copy(NAMES)\n push!(y, x)" => [], "NAMES = [x]\n push!(NAMES, x)" => [], "return NAMES[x] + BOX.inner[1] + length(PAIR[1])" => [], "return x(NAMES)" => ["a call needs a function, x gives Int"],
        "return NAMES(x)" => ["a call needs a function, NAMES gives Vector{Int}"],
        # A method of the program decides what it writes, so only the run can find a write into the constant.
        "DOOR[1] = x" => [], "DOOR.items[1] = x" => [], "DOOR.items = [x]" => ["Door is no `mutable struct`, so its fields can not change"])
        @test (body, find_method_messages(body)) == (body, messages)
    end
end

const FAULT_CONSTANT_TEXT = TEXT_FUNCTIONS * """
    mutable struct Box
        value::Int
        inner::Vector{Int}
    end
    struct Holder
        text::String
        values::Vector{Int}
    end
    const NAMES = ["a", "b"]
    const BOX = Box(1, [1, 2])
    const HOLDER = Holder("a", [1])
    const TABLE = Any[1, "a"]
    const FAILED = read_fourth([1, 2])
    const DEEP::Int = open_value(0)
    const TIMED = open_time(0)

    function read_fourth(values::Vector{Int})
        return values[4]
    end
    function open_it(value)::Any
        return value
    end
    function open_value(value)::Int
        return read_open(open_it(value))::Int
    end
    function read_open(value::Int)
        return DEEP + value
    end
    function read_open(value::String)
        return 1
    end
    function open_time(value)::Int
        return read_time(open_it(value))::Int
    end
    function read_time(value::Int)
        return Int(time_ns()) + value
    end
    function read_time(value::String)
        return 1
    end
    function add_name(names::Vector{String})
        push!(names, "c")
        return length(names)
    end
    function set_first(values)
        values[1] = values[2]
        return length(values)
    end
    function set_value(box::Box)
        box.value = 5
        return box.value
    end
    function Base.setindex!(holder::Holder, value::Int, index::Int)
        holder.values[index] = value
    end

    function fail_push(text::String)
        return make_number_text(add_name(NAMES))
    end
    function fail_set(text::String)
        return make_number_text(set_first(NAMES))
    end
    function fail_field(text::String)
        return make_number_text(set_value(BOX))
    end
    function fail_inner(text::String)
        values = BOX.inner
        values[1] = 7
        return make_number_text(values[1])
    end
    function fail_holder(text::String)
        values = HOLDER.values
        pop!(values)
        return make_number_text(length(values))
    end
    function fail_index(text::String)
        HOLDER[1] = 7
        return make_number_text(HOLDER.values[1])
    end
    function fail_table(text::String)
        table = open_it(TABLE)
        push!(table::Vector{Any}, 1)
        return make_number_text(length(TABLE))
    end
    # No `catch` takes the end of the run.
    function fail_caught(text::String)
        try
            add_name(NAMES)
        catch
            return "caught"
        end
        return "no exception"
    end
    function fail_circle(text::String)
        try
            return make_number_text(DEEP)
        catch
            return "caught"
        end
    end
    function fail_time(text::String)
        return make_number_text(TIMED)
    end
    # The exception goes to the use, and each use computes again.
    function run_failed(text::String)
        count = 0
        for index in 1:3
            try
                count = count + FAILED
            catch exception
                if exception isa BoundsError
                    count = count + 1
                end
            end
        end
        return make_number_text(count)
    end
    function fail_failed(text::String)
        return make_number_text(FAILED)
    end
    """

@testset "the faults of a computed constant" begin
    calls = [String(found[1]) => "" for found in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, FAULT_CONSTANT_TEXT)]
    changed(name) = "the run changed the value of the constant `$name`"
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        program = compile_program(FAULT_CONSTANT_TEXT; copy_limit, safety_level = 2)
        # The last call again shows that a call after a fault computes each value again.
        results = [first(call) => result.text for (call, result) in zip([calls; calls], run_calls(program, [calls; calls]))]
        @test results == repeat(["fail_push" => changed("NAMES"), "fail_set" => changed("NAMES"), "fail_field" => changed("BOX"), "fail_inner" => changed("BOX"), "fail_holder" => changed("HOLDER"), "fail_index" => changed("HOLDER"),
                                 "fail_table" => changed("TABLE"), "fail_caught" => changed("NAMES"), "fail_circle" => "the value of the constant `DEEP` needs the constant itself",
                                 "fail_time" => "the value of the constant `TIMED` never changes, and its computation called the function `time_ns`", "run_failed" => "3",
                                 "fail_failed" => "the index 4 is outside, the number of elements is 2"], 2)
    end
end
