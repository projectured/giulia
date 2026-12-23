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
    ends = ["array" => "the language does not have the field size of Vector{Int64}", "type" => "the language does not have the field hash of DataType",
            "card" => "Card is no `mutable struct`, so its field size can not change",
            "number" => "the field size of Sheet is Int64, and the new value is Int32; the run does not convert it",
            "text" => "the field size of Sheet is Int64, and the new value is String; the run does not convert it",
            "union" => "the field card of Sheet is Union{Nothing, Card}, and the new value is Sheet; the run does not convert it",
            "abstract" => "the field shape of Sheet is Paper, and the new value is Int64; the run does not convert it"]
    program = compile_program(TEXT_FUNCTIONS * FIELD_LIMIT_PROGRAM)
    results = run_calls(program, ["run_field" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    # The `catch` of `run_field` took none of them.
    @test all(result -> result.outcome == Giulia.stopped, results)
    results = run_calls(program, ["run_field" => "exception", "run_field" => "exception with a size", "run_field" => "good"])
    @test [result.text for result in results] == ["the language does not have the field i of BoundsError", "a catch", "11"]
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
    # What Julia does and the language does not: a tuple has no `typeof` in the place of an open type, so its `FieldError` ends the run, a captured variable is a field of
    # a closure in Julia, and Julia converts the parts of a tuple.
    ends = ["tuple" => "a value of Tuple{Int64, Tuple{String}} has no field size", "closure" => "the language does not have the field size of closure 1 of run_end(String)",
            "part" => "the field size of Shelf is Tuple{Int64, Int64}, and the new value is Tuple{Int64, Int32}; the run does not convert it",
            "count" => "the field choice of Shelf is Union{Nothing, Int64, Tuple{Int64, Any}}, and the new value is Tuple{Int64}; the run does not convert it"]
    program = compile_program(TEXT_FUNCTIONS * FOUND_VALUE_PROGRAM * """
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
                return "a catch"
            end
            return "no end"
        end
        """)
    results = run_calls(program, ["run_end" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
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
