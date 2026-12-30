# The fields that a run finds by their names, in programs of their own: a use that ends the run because the language does not have what Julia does, and a field
# that holds a tuple, a function or a weak reference. The functions `run_open_fields` and the next ones of `LanguageProgram.gl` have the plain uses.

load_helpers("LanguageRun", "LanguageText")

# Julia does what these programs ask for, and the language does not have it. No `catch` takes such an end.
const FIELD_LIMIT_PROGRAM = """
    abstract type Paper end
    struct Card <: Paper
        size::Int
        hash::Int
        i::Int
    end
    mutable struct Sheet <: Paper
        size::Int
        card::Union{Nothing,Card}
        shape::Paper
        note
    end
    # The fields of this struct take each value, so the compiler accepts each write, and the run looks at the type of the field.
    mutable struct Draft
        size
        card
        shape
    end
    function catch_index(numbers::Vector{Int})
        try
            numbers[2] = 1
        catch exception
            return exception
        end
        return nothing
    end
    function read_size(value)
        return value.size
    end
    function read_hash(value)
        return value.hash
    end
    function read_index(value)
        return value.i
    end
    function change_paper!(paper::Any, place::String, value)
        if place == "size"
            paper.size = value
        elseif place == "card"
            paper.card = value
        elseif place == "shape"
            paper.shape = value
        elseif place == "note"
            paper.note = value
        end
        return 0
    end
    function use_field(text::String)
        card = Card(1, 2, 3)
        sheet = Sheet(4, nothing, card, 5)
        if text == "array"
            read_size([1, 2])
        elseif text == "type"
            return read_hash(typeof(card))
        elseif text == "exception"
            return read_index(catch_index([1]))
        elseif text == "exception with a size"
            return read_index(DivideError())
        elseif text == "card"
            return change_paper!(card, "size", 3)
        elseif text == "number"
            return change_paper!(sheet, "size", Int32(3))
        elseif text == "text"
            return change_paper!(sheet, "size", "3")
        elseif text == "union"
            return change_paper!(sheet, "card", sheet)
        elseif text == "abstract"
            return change_paper!(sheet, "shape", 5)
        end
        change_paper!(sheet, "size", 6)
        change_paper!(sheet, "card", card)
        change_paper!(sheet, "card", nothing)
        change_paper!(sheet, "shape", sheet)
        change_paper!(sheet, "note", text)
        return sheet.size + read_hash(card) + read_index(card)
    end
    function run_field(text::String)
        try
            return make_number_text(use_field(text))
        catch exception
            return "a catch"
        end
    end
    """

@testset "the use of a field that only Julia has, and a write that Julia converts" begin
    @test find_differences(TEXT_FUNCTIONS * FIELD_LIMIT_PROGRAM, ["run_field" => text for text in ("number", "text", "union", "abstract", "exception", "exception with a size", "good")]) == []
    ends = ["array" => "the language does not have the field size of Vector{Int64}", "type" => "the language does not have the field hash of DataType",
            "card" => "Card is no `mutable struct`, so its field size can not change"]
    program = compile_program(TEXT_FUNCTIONS * FIELD_LIMIT_PROGRAM)
    results = run_calls(program, ["run_field" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    # The `catch` of `run_field` took none of them.
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# A field that the run finds can hold a tuple, a function or a `WeakRef`. In a field with a tuple type, the parts lie in the struct, and in a place of
# an open type, they lie behind an address.
const FOUND_VALUE_PROGRAM = """
    mutable struct Knot
        number::Int
    end
    mutable struct Shelf
        size::Tuple{Int,Int}
        parts::Tuple{UInt8,Any,Tuple{Knot,Float64}}
        choice::Union{Nothing,Tuple{Int,Any},Int}
        note::Any
        action::Function
    end
    struct Crate
        size::Int
        parts::Tuple{}
        choice::String
        note::Tuple{Bool,Nothing,Int32}
        action::Int
    end
    function make_shelf()
        return Shelf((1, 2), (UInt8(3), "a", (Knot(4), 0.5)), nothing, nothing, make_number_text)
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
    @noinline function get_action(value)
        return value.action
    end
    @noinline function get_value(value)
        return value.value
    end
    @noinline function get_number(value)
        return value.number
    end
    function run_reads(text::String)
        shelf, crate = make_shelf(), Crate(5, (), "b", (true, nothing, Int32(7)), 6)
        parts = get_parts(shelf)
        sum = 0
        if get_size(shelf) === (1, 2) && get_size(crate) === 5
            sum = sum + 1
        end
        if parts isa Tuple{UInt8,String,Tuple{Knot,Float64}}
            parts[3][1].number = 40
            sum = sum + 10 * parts[3][1].number
        end
        if get_parts(crate) === () && get_note(crate) === (true, nothing, Int32(7)) && get_choice(shelf) === nothing
            sum = sum + 1000
        end
        return make_number_text(sum + shelf.parts[3][1].number)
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
        elseif place == "value"
            value.value = new_value
        else
            value.action = new_value
        end
        return 0
    end
    function run_writes(text::String)
        shelf, knot = make_shelf(), Knot(8)
        change!(shelf, "size", (30, 40))
        change!(shelf, "parts", (UInt8(5), (1, "c"), (knot, 2.5)))
        change!(shelf, "choice", (6, knot))
        change!(shelf, "note", (7, (8, "d")))
        change!(shelf, "action", get_size)
        GC.gc()
        sum = shelf.size[1] + shelf.size[2]
        choice = shelf.choice
        if shelf.parts === (UInt8(5), (1, "c"), (knot, 2.5)) && shelf.note === (7, (8, "d")) && shelf.action === get_size
            sum = sum + 100
        end
        if choice isa Tuple{Int,Knot} && choice[2] === knot
            sum = sum + 1000
        end
        change!(shelf, "choice", 9)
        shelf.choice === 9 && return make_number_text(sum + 10000)
        return make_number_text(sum)
    end
    function run_taken_apart(text::String)
        shelf, items = make_shelf(), Any[]
        push!(items, shelf)
        item = items[1]
        item.note, number = (5, 6)
        item.size, item.note = ((7, 8), number)
        return make_number_text(shelf.size[1] * shelf.size[2] + shelf.note::Int)
    end
    function run_references(text::String)
        knot, other = Knot(3), Knot(4)
        reference = WeakRef(knot)
        sum = get_number(get_value(reference))
        change!(reference, "value", other)
        GC.gc()
        sum = sum + 10 * get_number(get_value(reference))
        change!(reference, "value", nothing)
        get_value(reference) === nothing && return make_number_text(sum + 100 * knot.number + 1000 * other.number)
        return "not empty"
    end
    function run_functions(text::String)
        actions = Any[]
        push!(actions, make_number_text)
        push!(actions, value -> 1)
        push!(actions, () -> ncodeunits(text))
        count = 0
        for action in actions
            try
                get_size(action)
            catch exception
                if exception isa FieldError
                    count = count + 1
                end
            end
        end
        return make_number_text(count)
    end
    """

@testset "a field that a run finds holds a tuple, a function or a weak reference" begin
    runs = ["run_reads" => "", "run_writes" => "", "run_taken_apart" => "", "run_references" => "", "run_functions" => "text"]
    @test find_differences(TEXT_FUNCTIONS * FOUND_VALUE_PROGRAM, runs) == []
    # What Julia does and the language does not: a captured variable is a field of a closure in Julia, and Julia converts the parts of a tuple. It converts nothing for a place with two types.
    ends = ["closure" => "the language does not have the field size of closure 1 of run_end(String)",
            "part" => "Giulia does not change a value of `Tuple{Int64, Int32}` into `Tuple{Int64, Int64}` yet, and Julia does"]
    text = TEXT_FUNCTIONS * FOUND_VALUE_PROGRAM * """
        function run_end(text::String)
            size = ncodeunits(text)
            try
                if text == "tuple"
                    get_size((size, ("a",)))
                elseif text == "closure"
                    get_size(() -> size)
                elseif text == "part"
                    change!(make_shelf(), "size", (1, Int32(2)))
                else
                    change!(make_shelf(), "choice", (1,))
                end
            catch exception
                if exception isa FieldError
                    return string(exception.type, " has no ", exception.field)
                end
                return "a catch"
            end
            return "no end"
        end
        """
    program = compile_program(text)
    results = run_calls(program, ["run_end" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
    @test find_differences(program, text, ["run_end" => "tuple", "run_end" => "count"]) == []
end

# All fields of one name have one type of numbers here, so the code changes a number into this type. The search for the field comes before it, as in Julia.
const CHANGED_NUMBER_PROGRAM = """
    mutable struct Meter
        rate::Float64
        count::Int
        limit::Union{Nothing,Int}
    end
    mutable struct Clock
        limit::Int
        count::Int
        rate::Float64
    end
    struct Label
        text::String
    end
    @noinline function change_rate!(value, rate::Int)
        value.rate = rate
        return 0
    end
    @noinline function change_count!(value, count::Float64)
        value.count = count
        return 0
    end
    @noinline function change_limit!(value, limit::Float64)
        value.limit = limit
        return 0
    end
    @noinline function change_meter!(meter::Union{Nothing,Meter}, count::Float64)
        meter.count = count
        return 0
    end
    function run_changes(text::String)
        meter, clock = Meter(0.5, 1, nothing), Clock(2, 3, 1.5)
        change_rate!(meter, 3)
        change_rate!(clock, 4)
        change_count!(meter, 5.0)
        change_count!(clock, 6.0)
        change_limit!(meter, 7.0)
        change_limit!(clock, 8.0)
        if meter.rate === 3.0 && clock.rate === 4.0 && meter.limit === 7
            return make_number_text(meter.count + 10 * clock.count + 100 * clock.limit)
        end
        return "other numbers"
    end
    function run_wrong_number(text::String)
        try
            if text == "open"
                change_count!(Meter(0.5, 1, nothing), 2.5)
            elseif text == "no field"
                change_count!(Label(text), 2.5)
            elseif text == "union"
                change_meter!(Meter(0.5, 1, nothing), 2.5)
            else
                change_meter!(nothing, 2.5)
            end
        catch exception
            exception isa InexactError && return "a number that does not fit"
            exception isa FieldError && return "a value without the field"
        end
        return "no exception"
    end
    """

@testset "a write into a field that a run finds changes a number into the type of the field" begin
    runs = ["run_changes" => "", ("run_wrong_number" => text for text in ("open", "no field", "union", "nothing"))...]
    program = compile_program(TEXT_FUNCTIONS * CHANGED_NUMBER_PROGRAM)
    @test find_differences(program, TEXT_FUNCTIONS * CHANGED_NUMBER_PROGRAM, runs) == []
    @test [result.text for result in run_calls(program, runs)] ==
          ["865", "a number that does not fit", "a value without the field", "a number that does not fit", "a value without the field"]
end

# The fields of these structs have tuple types whose values lie in memory in different ways: a part of an exact type lies in the struct, and a part of an
# open type is an address. The widest of these types, such as `Tuple{Any,Int}`, is no open type, and a use gives it for each of the structs.
const TUPLE_FIELD_PROGRAM = """
    abstract type Holder end
    mutable struct Exact <: Holder
        pair::Tuple{Int,Int}
        nested::Tuple{Tuple{Int,Int8},Int}
        maybe::Tuple{Int,Int}
        choice::Tuple{Int,Int}
        mixed::Tuple{Int,Any}
    end
    mutable struct Wide <: Holder
        pair::Tuple{Any,Int}
        nested::Tuple{Tuple{Any,Int8},Int}
        maybe::Tuple{Any,Int}
        choice::Tuple{Union{Nothing,Int},Int}
        mixed::Tuple{Any,Int}
    end
    struct Empty <: Holder
        maybe::Nothing
        choice::Tuple{Nothing,Int}
    end
    struct Label <: Holder
        maybe::Union{Nothing,Tuple{Any,Int}}
    end
    function read_part(part::Any)
        if part isa Int
            return part
        elseif part isa String
            return 1000 * ncodeunits(part)
        end
        return 100000
    end
    @noinline function read_pair(value::Any)
        pair = value.pair
        return read_part(pair[1]) + 10 * pair[2]
    end
    @noinline function read_nested(value::Holder)
        return read_part(value.nested[1][1]) + 10 * value.nested[1][2] + value.nested[2]
    end
    @noinline function read_maybe(value::Holder)
        maybe = value.maybe
        if maybe === nothing
            return 7
        end
        return read_part(maybe[1]) + 10 * maybe[2]
    end
    @noinline function read_choice(value::Holder)
        choice = value.choice
        return read_part(choice[1]) + 10 * choice[2]
    end
    @noinline function is_mixed(value::Holder)
        mixed = value.mixed
        return mixed isa Tuple{Int,Int} && mixed[1] + mixed[2] == 7
    end
    @noinline function change_pair!(value::Holder, first::Int)
        value.pair = (first, value.pair[2] + 1)
        GC.gc()
        return read_pair(value)
    end
    @noinline function get_pair(value::Exact)
        return value.pair
    end
    @noinline function get_pair(value::Wide)
        return value.pair
    end
    @noinline function call_pair(value::Any)
        pair = get_pair(value)
        return read_part(pair[1]) + 10 * pair[2]
    end
    function make_exact()
        return Exact((3, 4), ((5, Int8(6)), 1), (7, 8), (9, 10), (3, 4))
    end
    function make_wide(text::String)
        return Wide((text, 4), ((text, Int8(6)), 2), (text, 8), (nothing, 10), (3, 4))
    end
    function run_pairs(text::String)
        return make_number_text(read_pair(make_exact()) + 10000 * read_pair(make_wide(text)))
    end
    function run_nested(text::String)
        return make_number_text(read_nested(make_exact()) + 10000 * read_nested(make_wide(text)))
    end
    function run_maybe(text::String)
        sum = 0
        for value in Holder[make_exact(), make_wide(text), Empty(nothing, (nothing, 1)), Label(nothing), Label((text, 1)), Label((2, 3))]
            sum = 3 * sum + read_maybe(value)
        end
        return make_number_text(sum)
    end
    function run_choice(text::String)
        sum = 0
        for value in Holder[make_exact(), make_wide(text), Empty(nothing, (nothing, 5))]
            sum = 3 * sum + read_choice(value)
        end
        return make_number_text(sum)
    end
    function run_mixed(text::String)
        if is_mixed(make_exact()) && is_mixed(make_wide(text))
            return "both"
        end
        return "not both"
    end
    function run_changes(text::String)
        exact, wide = make_exact(), make_wide(text)
        sum = change_pair!(exact, 20) + 10000 * change_pair!(wide, 30)
        if exact.pair === (20, 5) && wide.pair === (30, 5)
            return make_number_text(sum)
        end
        return "another value"
    end
    function run_calls(text::String)
        return make_number_text(call_pair(make_exact()) + 10000 * call_pair(make_wide(text)))
    end
    """

@testset "a field of two structs has tuple types of two layouts: $name" for name in ("run_pairs", "run_nested", "run_maybe", "run_choice", "run_mixed", "run_changes", "run_calls")
    @test find_differences(TEXT_FUNCTIONS * TUPLE_FIELD_PROGRAM, [name => "", name => "abc"]) == []
end

const FIELD_WRITE_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Sheet
        pair::Tuple{Any,Int}
    end
    mutable struct Card
        pair::String
        size::Tuple{Int,Int}
    end
    """

# Writes of a field that only the run finds: the type of the new value, the write, the values of a call, and what makes a value, or "" when the method makes none.
# A part of a tuple gets a box when its place in the field has an open type.
const FIELD_WRITES = [
    ("Any", "x.pair = y", "Sheet((1, 2)), (5, 6)", "this makes a value of the type `Tuple{Any,Int}`"),
    ("Tuple{Int,Int}", "x.pair = y", "Sheet((1, 2)), (5, 6)", "this puts a value of the type `Tuple{Int,Int}` into a box, because its place has an open type"),
    ("String", "x.pair = y", "Card(\"a\", (1, 2)), \"b\"", ""),
    # Each struct with this field gives it one exact type, so the code makes a value of this type for the run process.
    ("Any", "x.size = y", "Card(\"a\", (1, 2)), (5, 6)", "this puts a value of the type `Tuple{Int,Int}` into a box, because its place has an open type")]

@testset "a write of a field that only the run finds makes a value when a part of a tuple needs a box" begin
    for (type, write, values, cause) in FIELD_WRITES
        text = "$(FIELD_WRITE_PROGRAM)function write!(x, y::$type)\n    declares(makes_nothing)\n    $write\n    return nothing\nend\n" *
               "function run_write(text::String)\n    write!($values)\n    return text\nend\n"
        errors = [message for (slot, _, message) in find_errors(ask_about(text)) if startswith(slot, "write!(")]
        expected = isempty(cause) ? [] : ["$cause, and the method declares `makes_nothing`"]
        @test (type, write, errors) == (type, write, expected)
        isempty(cause) || continue
        # The run at level 2 ends when a method with the declaration made a value.
        result = only(run_calls(compile_program(text), ["run_write" => "written"]))
        @test (type, write, result.outcome, result.text) == (type, write, Giulia.passed, "written")
    end
end

"A program with structs that have type parameters and a field with the same name, and a use of this field for each one."
make_pages(count) = join("struct Page$index{A,B}\n    title::A\n    size::B\nend\nfunction read_title_$index(page::Page$index)\n    return page.title\nend\n" for index in 1:count)

# Each value of the type `Page1` has the struct `Page1`. So the work for a use of its field does not grow with the number of the structs that have a field with the same name.
@testset "the question about a field of a struct with type parameters reads no other struct" begin
    for (name, type) in ("title(Page1)" => "Any", "title(Page1{<:Integer,Int})" => "Integer", "color(Page1)" => "")
        read_counts = map((5, 40)) do count
            program = ask_about(make_pages(count))
            answer = get_answer(program, Compiler.ASK_FIELD, name)
            question = program.questions[Compiler.get_question!(program, Compiler.ASK_FIELD, Compiler.get_number!(program.names, name))]
            asked = [program.names.texts[program.questions[number].name] for number in question.reads[1:2:end]]
            @test (name, filter(contains(r"Page(?!1\b)"), asked)) == (name, [])
            @test (name, startswith(answer, "$(length(type)):$type")) == (name, true)
            free_program!(program)
            return length(asked)
        end
        @test (name, allequal(read_counts), read_counts[1] <= 10) == (name, true, true)
    end
end
