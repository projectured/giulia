# Type parameters together with the other forms of the language: tuples with names, fields that a run finds by their names, calls of struct values, and functions as
# values. Each call is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

const NOT_IN_RUN = CompilerInJulia.NOT_IN_RUN_YET

# A struct with a type parameter in each form of a field, and a function that shows each value of a field.
const FIELD_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
        items::Vector{T}
        pair::Tuple{T,Int}
        count::Int
        pairs::Vector{Tuple{T,Int}}
        boxes::Vector{Box{T}}
        named::@NamedTuple{a::T}
        next::Union{Nothing,Cell{T}}
    end
    function make_cell(value::T, count::Int) where {T}
        first = Cell{T}(value, [value], (value, 1), count, [(value, 2)], [Box{T}(value)], (a = value,), nothing)
        return Cell{T}(value, [value, value], (value, 3), count + 1, [(value, 4)], [Box{T}(value)], (a = value,), first)
    end
    function show_any(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value === nothing
            return "nothing"
        elseif value isa Label
            return join_texts(["Label", make_number_text(value.size)], " ")
        elseif value isa Vector{Int}
            return join_texts(["ints", make_number_text(length(value)), make_number_text(value[1])], " ")
        elseif value isa Vector{String}
            return join_texts(["texts", make_number_text(length(value)), value[1]], " ")
        elseif value isa Vector{Item}
            return join_texts(["items", make_number_text(length(value)), show_any(value[1])], " ")
        elseif value isa Tuple{Int,Int}
            return join_texts(["pair", make_number_text(value[1]), make_number_text(value[2])], " ")
        elseif value isa Tuple{String,Int}
            return join_texts(["pair", value[1], make_number_text(value[2])], " ")
        elseif value isa Tuple{Any,Int}
            return join_texts(["open pair", show_any(value[1]), make_number_text(value[2])], " ")
        elseif value isa Vector{Tuple{Int,Int}}
            return join_texts(["pairs", make_number_text(value[1][1]), make_number_text(value[1][2])], " ")
        elseif value isa Vector{Tuple{String,Int}}
            return join_texts(["pairs", value[1][1], make_number_text(value[1][2])], " ")
        elseif value isa Vector{Box{Int}}
            return join_texts(["boxes", make_number_text(value[1].value)], " ")
        elseif value isa Vector{Box{String}}
            return join_texts(["boxes", value[1].value], " ")
        elseif value isa Cell{Int}
            return join_texts(["int cell", make_number_text(value.value)], " ")
        elseif value isa Cell
            return join_texts(["cell", show_any(value.value)], " ")
        elseif value isa NamedTuple
            return join_texts(["named", show_any(value.a)], " ")
        end
        return "another"
    end
    """

const FIELD_NAMES = ("value", "items", "pair", "count", "pairs", "boxes", "named", "next")
const CELL_TYPES = ("Cell", "Any", "Cell{<:Any}", "Union{Cell{Int},Cell{String}}", "Cell{T}", "Union{Nothing,Cell}")
make_head(name, type) = "function $name(cell::$type)$(type == "Cell{T}" ? " where {T}" : "")\n"

@testset "the read of a field whose type has a type parameter" begin
    text, runs = FIELD_PROGRAM, Pair{String,String}[]
    for (place, type) in enumerate(CELL_TYPES), field in FIELD_NAMES
        name = "$(field)_$place"
        cells = ["make_cell(ncodeunits(text), 1)", "make_cell(text, 1)"]
        startswith(type, "Union{Cell") || push!(cells, "make_cell(Label(4), 1)")
        text *= make_head("read_$name", type) * " return cell.$field\nend\n" *
                "function run_$name(text::String)\n return join_texts([$(join(["show_any(read_$name($cell))" for cell in cells], ", "))], \", \")\nend\n"
        push!(runs, "run_$name" => "abc")
    end
    @test find_errors(ask_about(text)) == []
    @test run_calls(compile_program(text), ["run_value_1" => "abc", "run_next_2" => "abc"]) |> results -> [result.text for result in results] ==
          ["3, abc, Label 4", "int cell 3, cell abc, cell Label 4"]
    @test find_differences(text, runs) == []
end

# The values that the writes below give to a field, and whether each one fits the field of a `Cell{Int}` and of a `Cell{String}`.
const WRITTEN_VALUES = [("value", "3", true, false), ("value", "\"x\"", false, true), ("count", "7", true, true), ("count", "2.0", true, true), ("next", "nothing", true, true),
                        ("items", "[5, 6]", true, false), ("pair", "(8, 9)", true, false), ("named", "(a = 8,)", true, false), ("boxes", "[Box{Int}(3)]", true, false)]

@testset "a write into a field whose type has a type parameter" begin
    text, runs, expected = FIELD_PROGRAM, Pair{String,String}[], Dict{String,Bool}()
    for (place, type) in enumerate(CELL_TYPES), (index, (field, value, fits_number, fits_text)) in enumerate(WRITTEN_VALUES),
        (kind, cell, fits) in (("number", "4", fits_number), ("text", "text", fits_text))

        name = "$(kind)_$(place)_$index"
        text *= make_head("change_$(name)!", type) * " cell.$field = $value\n return cell.$field\nend\n" *
                "function run_$name(text::String)\n try\n  return show_any(change_$(name)!(make_cell($cell, 1)))\n catch exception\n  if exception isa MethodError\n   return \"no method\"\n" *
                "  end\n  return \"another\"\n end\nend\n"
        push!(runs, "run_$name" => "abc")
        expected["run_$name"] = fits
    end
    @test find_errors(ask_about(text)) == []
    differences = find_differences(text, runs)
    # Julia looks for a method of `convert`. A code that knows the types throws its `MethodError`, and a run that finds the field does not have it yet.
    is_stop(julia, result) = result.outcome == Giulia.stopped && julia[2] == "no method" &&
                             (occursin("; the run does not convert it", result.text) || startswith(result.text, "field "))
    @test all(((_, julia, result),) -> is_stop(julia, result), differences)
    @test all(((call, _, _),) -> !expected[first(call)], differences)
end

const FORM_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        items::Vector
    end
    struct Shape{T}
        size::T
    end
    function (shape::Shape{T})(count::Int) where {T}
        return show(shape.size, count)
    end
    function (shape::Shape{Int})(text::String)
        return join_texts([text, make_number_text(shape.size)], "=")
    end
    function (shape::Shape{T})(value::T, other::T) where {T}
        return "two of one type"
    end
    function (shape::Shape)(value, other)
        return "two"
    end
    function show(value::Int, count::Int)
        return make_number_text(value * count)
    end
    function show(value::String, count::Int)
        return join_texts([value, make_number_text(count)], ":")
    end
    function name_of(value::Int)
        return "Int"
    end
    function name_of(value::String)
        return "String"
    end
    function name_of(value::Label)
        return "Label"
    end
    function name_of(value::Vector{T}) where {T}
        return "Vector"
    end
    function name_of(value::Box{T}) where {T}
        return join_texts(["Box", name_of(value.value)], " ")
    end
    """

# A tuple with names gives the types of its parts to the type parameters.
const NAMED_FORMS = """
    function use_part(tuple::@NamedTuple{a::T}) where {T}
        return name_of(tuple.a)
    end
    function use_parts(tuple::@NamedTuple{a::T, b::T}) where {T}
        return name_of(tuple.a)
    end
    function use_parts(tuple::NamedTuple)
        return "other"
    end
    function use_whole(tuple::T) where {T}
        return name_of(tuple.a)
    end
    function use_elements(tuples::Vector{@NamedTuple{a::T}}) where {T}
        return name_of(tuples[1].a)
    end
    function use_field(box::Box{@NamedTuple{a::T, b::S}}) where {T, S}
        tuple = box.value
        return join_texts([name_of(tuple.a), name_of(tuple.b)], " ")
    end
    function use_inner(tuple::@NamedTuple{a::Tuple{T,Int}}) where {T}
        return name_of(tuple.a[1])
    end
    function use_limit(tuple::@NamedTuple{a::T}) where {T<:Item}
        return tuple.a.size
    end
    function use_limit(tuple::@NamedTuple{a::Int})
        return 100
    end
    function select_made(tuple::@NamedTuple{a::T, b::Int}) where {T}
        return join_texts(["int", name_of(tuple.a)], " ")
    end
    function select_made(tuple::@NamedTuple{a::T, b::String}) where {T}
        return join_texts(["text", name_of(tuple.a)], " ")
    end
    function use_made(first::T, second::S) where {T, S}
        return select_made((a = first, b = second))
    end
    function use_typed(value::T) where {T}
        made = (a = value,)
        typed = made::@NamedTuple{a::T}
        return name_of(typed.a)
    end
    function use_test(tuple, value::T) where {T}
        if tuple isa @NamedTuple{a::T}
            return join_texts(["yes", name_of(tuple.a)], " ")
        end
        return "no"
    end
    function make_counted(value::T; count::Int = 1) where {T}
        return (a = value, b = count)
    end
    function use_keyword(value::T) where {T}
        tuple = make_counted(value; count = 3)
        return join_texts([name_of(tuple.a), make_number_text(tuple.b)], " ")
    end
    function use_closure(tuple::@NamedTuple{a::T}) where {T}
        make = (value::Int) -> (a = tuple.a, b = value)
        made = make(2)
        return join_texts([name_of(made.a), name_of(made.b)], " ")
    end
    function use_array(first::Vector{T}, second::Vector{T}) where {T}
        tuples = @NamedTuple{a::T, b::T}[]
        push!(tuples, (a = first[1], b = second[1]))
        return name_of(tuples[1].b)
    end
    function count_array(first::Vector{T}, second::Vector{T}) where {T}
        tuples = @NamedTuple{a::T, b::T}[]
        push!(tuples, (a = first[1], b = second[1]))
        return make_number_text(length(tuples))
    end
    """
const NAMED_CALLS = ["use_part((a = 1,))", "use_part((a = \"x\",))", "use_part((a = Box{Int}(3),))", "use_parts((a = 1, b = 2))", "use_parts((a = \"x\", b = 1))",
                     "use_parts((b = 1, a = 2))", "use_parts((a = \"x\", b = \"y\"))", "use_whole((a = 1,))", "use_whole((a = \"x\", b = 2))", "use_elements([(a = 1,)])",
                     "use_elements([(a = \"x\",), (a = \"y\",)])", "use_field(Box{@NamedTuple{a::Int, b::String}}((a = 1, b = \"x\")))", "use_inner((a = (1, 2),))",
                     "use_inner((a = (\"x\", 2),))", "make_number_text(use_limit((a = Label(5),)))", "make_number_text(use_limit((a = 5,)))", "use_made(1, 2)", "use_made(\"x\", 2)",
                     "use_made(2, \"x\")", "use_made(Label(1), \"x\")", "use_typed(1)", "use_typed(\"x\")", "use_test((a = 1,), 2)", "use_test((a = \"x\",), 2)", "use_test(2, 2)",
                     "use_test((a = \"x\",), \"y\")", "use_keyword(1)", "use_keyword(\"x\")", "use_closure((a = 1,))", "use_closure((a = \"x\",))", "use_array([1], [2])",
                     "use_array([\"a\"], [\"b\"])", "use_array([Label(1)], [Label(2)])", "count_array(Any[1], Any[\"b\"])", "count_array([(1, 2)], [(3, 4)])"]

# The value that a code calls, and the field that it reads, can have each type.
const VALUE_FORMS = """
    function measure(value::Int)
        return "Int"
    end
    function measure(value::Vector{T}) where {T}
        return "Vector"
    end
    function measure_single(value::T) where {T}
        return name_of(value)
    end
    function measure_plain(value::Int)
        return "plain"
    end
    function measure_plain(value::Int, other::T) where {T}
        return "not plain"
    end
    function call_open(value)
        actions = Any[]
        push!(actions, value)
        action = actions[1]
        return action(1)::String
    end
    function use_shape(size::T, value::S) where {T, S}
        shape = Shape{T}(size)
        return shape(value)
    end
    function use_two(shape::Shape{T}, value::S) where {T, S}
        return shape(value, value)
    end
    function call(value::T) where {T}
        return value(1)
    end
    function call_with(value::T, action::S)::String where {T, S}
        return action(value)
    end
    function call_known(value::T, action) where {T}
        return action(value)::String
    end
    function read_field(value::T) where {T}
        return name_of(value.other)
    end
    function store(slot::Slot{T}, items::Vector{T}) where {T}
        slot.items = items
        return "stored"
    end
    """
const VALUE_CALLS = ["use_shape(2, 3)", "use_shape(\"x\", 3)", "use_shape(2, \"y\")", "use_shape(\"x\", \"y\")", "use_shape(Label(1), 3)", "use_two(Shape{Int}(2), 3)",
                     "use_two(Shape{Int}(2), \"3\")", "use_two(Shape{String}(\"2\"), \"3\")", "use_two(Shape{Label}(Label(2)), \"3\")", "call(Shape{Int}(2))", "call(measure)",
                     "call(measure_single)", "call(3)", "call(\"a\")", "call(nothing)", "call(Label(3))", "call(:a)", "call('a')", "call(2.5)", "call((1, 2))", "call([1])",
                     "call((a = 1,))", "call(Box{Int}(2))", "call_with(1, (value::Int) -> measure(value))", "call_with([1], (value::Vector{Int}) -> measure(value))",
                     "call_with([1], measure)", "call_with(\"a\", measure_single)", "call_with(\"a\", measure)", "call_known(1, (value::Int) -> measure(value))",
                     "call_open(measure_plain)", "call_open(value -> \"closure\")", "call_open(value -> measure(1))", "call_open(Label(1))", "read_field(Box{Int}(1))", "read_field(3)",
                     "read_field(nothing)", "read_field(\"x\")", "read_field('c')", "read_field(:c)", "read_field(Label(2))", "read_field((other = 3,))",
                     "store(Slot{Int}(1, [1]), [2, 3])"]

# What Julia does and the language does not have yet.
const STOPPED_CALLS = ["call_open(measure)" => "the selection of measure(Vector) for a call from code that does not know the called value$NOT_IN_RUN",
                       "call_open(measure_single)" => "the selection of measure_single(Any) for a call from code that does not know the called value$NOT_IN_RUN",
                       "call_open(Shape{Int}(2))" => "the selection of ::(Shape, Int) for a call from code that does not know the called value$NOT_IN_RUN",
                       "read_field((1, 2))" => "a value of Tuple{Int64, Int64} has no field other", "read_field((a = 1,))" => "NamedTuple{:a,Tuple{Int}} has no field other",
                       "count_array(Tuple{Any,Int}[(1, 2)], Tuple{Any,Int}[(3, 4)])" =>
                           "a part with the type Tuple{Any,Int} in the type of a tuple with names is not in the language yet; write `Any`"]

"The program with one function for each call, and the name and the argument of each function."
function make_form_program(definitions, calls)
    text, runs = FORM_PROGRAM * definitions, Pair{String,String}[]
    for (index, call) in enumerate(calls)
        text *= "function run_$index(text::String)::String\n try\n  return $call\n catch exception\n  if exception isa MethodError\n   return \"MethodError\"\n" *
                "  elseif exception isa FieldError\n   return \"FieldError\"\n  elseif exception isa TypeError\n   return \"TypeError\"\n  end\n  return \"another\"\n end\nend\n"
        push!(runs, "run_$index" => "abc")
    end
    return text, runs
end

@testset "$name" for (name, definitions, calls) in (("type parameters in the types of tuples with names", NAMED_FORMS, NAMED_CALLS),
                                                    ("the call of a value and the read of a field in an exact code", VALUE_FORMS, VALUE_CALLS))
    text, runs = make_form_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    @test [(calls[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in find_differences(text, runs)] == []
end

@testset "what the language does not have yet stops the run" begin
    text, runs = make_form_program(NAMED_FORMS * VALUE_FORMS, first.(STOPPED_CALLS))
    results = run_calls(compile_program(text), runs)
    @test [call => result.text for ((call, _), result) in zip(STOPPED_CALLS, results)] == STOPPED_CALLS
    @test all(result -> result.outcome == Giulia.stopped, results)
end

@testset "what the run can not do yet is an error of the check" begin
    find_messages(definitions) = [message for (_, _, message) in find_errors(ask_about(FORM_PROGRAM * definitions))]
    select_part = "function use_part(tuple::@NamedTuple{a::T}) where {T}\n return name_of(tuple.a)\nend\n"
    for (definitions, message) in (
            select_part * "function use(value)\n return use_part((a = value,))\nend" =>
                "the selection of use_part(NamedTuple{:a,Tuple{#1}}) for a value of the type NamedTuple{:a,<:Tuple{Any}}$NOT_IN_RUN",
            "function use(shape::Shape, value)\n return shape(value, value)\nend" => "the selection of ::(Shape{#1}, #1, #1) for a value of the type Shape$NOT_IN_RUN",
            "function use(slot::Slot, value)\n slot.items = value\n return 1\nend" => "a new value for the field items of a value of the type Slot$NOT_IN_RUN",
            "function use(slot, value)\n slot.items = value\n return 1\nend" => "a new value for the field items of a value of the type Any$NOT_IN_RUN",
            "function call(value::T, action::S) where {T, S}\n return action(value)\nend\nfunction use()::Int\n return call(1, (value::Int) -> value)\nend" =>
                "use() gives a closure of its own to call(Any, Any), which needs a written result type",
            "function use(box::Box{T}) where {T}\n return box(1)\nend" => "a call needs a function, box gives Box{T}",
            "function use(box::Box{T}, value::T) where {T}\n return box(value)\nend" => "a call needs a function, box gives Box{T}",
            "function use(shape::Shape{T}) where {T}\n return shape(shape.size, 1, 2)\nend" =>
                "there is no ::(Shape{T}, T, Int, Int); the methods for this value are ::(Shape, Any, Any), ::(Shape, Int), ::(Shape{#1}, #1, #1), ::(Shape{Int}, String)")
        @test find_messages(definitions) == [message]
    end
end

# Each function breaks one condition or one declaration of a method with type parameters. The type of the action is open, so only the run knows what it changes.
const CONDITION_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Action end
    struct ReadOnly <: Action end
    struct Push <: Action end
    mutable struct Queue{T}
        values::Vector{T}
        size::Int
    end
    function act!(action::ReadOnly, values::Vector{String})
        return length(values)
    end
    function act!(action::Push, values::Vector{String})
        push!(values, "new")
        return length(values)
    end
    function find_action(text::String)::Action
        text == "" && return ReadOnly()
        return Push()
    end
    function take!(queue::Queue{T})::T where {T}
        requires(length(queue.values) > 0)
        return popfirst!(queue.values)
    end
    function put!(queue::Queue{T}, value::T, count::Int) where {T}
        requires(length(queue.values) + count <= queue.size)
        provides(result -> length(result) <= 3)
        for index in 1:count
            push!(queue.values, value)
        end
        return queue.values
    end
    function get_last(values::Vector{T}, index::Int)::T where {T}
        provides(result -> length(values) == index)
        return values[index]
    end
    function read_all(text::String, values::Vector{String}, value::T) where {T}
        declares(reads_only)
        return act!(find_action(text), values)
    end
    function change_one!(text::String, values::Vector{String}, others::Vector{T}) where {T}
        declares(writes, others)
        push!(others, others[1])
        return act!(find_action(text), values) + length(others)
    end
    function count_down(values::Vector{T}, count::Int)::Int where {T}
        declares(ends, measure = count)
        if count == 7
            return count_down(values, 7)
        elseif count <= 0
            return length(values)
        end
        return count_down(values, count - 1)
    end
    function run_good(text::String)
        queue, numbers = Queue{String}(String[], 2), Queue{Int}([4], 3)
        put!(queue, text, 1)
        put!(queue, "b", 1)
        put!(numbers, 5, 2)
        return join_texts([take!(queue), take!(queue), make_number_text(take!(numbers) + take!(numbers)), get_last([text], 1), make_number_text(count_down([1.5], 3))], " ")
    end
    function run_empty(text::String)
        return take!(Queue{String}(String[], 2))
    end
    function run_full(text::String)
        return make_number_text(length(put!(Queue{Int}([1, 2], 2), 3, 1)))
    end
    function run_many(text::String)
        return make_number_text(length(put!(Queue{Int}([1, 2], 9), 3, 2)))
    end
    function run_result(text::String)
        return get_last([text, "b"], 1)
    end
    function run_reads(text::String)
        return make_number_text(read_all(text, [text], 2.5))
    end
    function run_writes(text::String)
        return make_number_text(change_one!(text, [text], [1, 2]))
    end
    function run_measure(text::String)
        return make_number_text(count_down([1, 2], 7))
    end
    """

@testset "the conditions and the declarations of a method with type parameters" begin
    runs = ["run_good" => "abc", "run_reads" => "", "run_writes" => "", "run_empty" => "", "run_full" => "", "run_many" => "", "run_result" => "abc", "run_reads" => "a", "run_writes" => "a",
            "run_measure" => ""]
    program = compile_program(CONDITION_PROGRAM; safety_level = 2)
    @test [result.text for result in run_calls(program, runs)] ==
          ["abc b 9 abc 1", "1", "4", "the caller broke `length(queue.values) > 0` of `take!(Queue{T}) with T = String`",
           "the caller broke `length(queue.values) + count <= queue.size` of `put!(Queue{T}, T, Int) with T = Int`",
           "`put!(Queue{T}, T, Int) with T = Int` broke its `length(result) <= 3`, with result = [1, 2, 3, 3]",
           "`get_last(Vector{T}, Int) with T = String` broke its `length(values) == index`, with result = \"abc\"",
           "`read_all(String, Vector{String}, T) with T = Float64` declares `reads_only`, and its run changed the argument `values`",
           "`change_one!(String, Vector{String}, Vector{T}) with T = Int` declares `writes`, and its run changed the argument `values` at a place that the declaration does not name",
           "`count_down(Vector{T}, Int) with T = Int` declares `ends`, and its measure is not smaller than the measure of the call of " *
           "`count_down(Vector{T}, Int) with T = Int` that it runs in"]
    # Stock Julia names the method without the types.
    differences = find_differences(program, CONDITION_PROGRAM, runs)
    @test length(differences) == 7
    @test all(((_, julia, result),) -> julia == (result.outcome, replace(result.text, r" with T = \w+`" => "`"), result.exception), differences)
end

# The default value has a call that no method takes for the type of the call. The method has no error, so the run stops there, as in Julia.
const DEFAULT_PROGRAM = TEXT_FUNCTIONS * """
    function measure(value::String)::Int
        return ncodeunits(value)
    end
    function count_all(texts::Vector{T}, added::Int = measure(texts[1])) where {T}
        return length(texts) + added
    end
    function count_more(texts::Vector{T}, added::Int = measure(texts[1]); scale::Int = 1) where {T}
        return scale * (length(texts) + added)
    end
    function run_right(text::String)
        return make_number_text(count_all([text]) + count_more([text], scale = 100))
    end
    function run_stop(text::String)
        return make_number_text(count_all([1.5]))
    end
    function run_scaled(text::String)
        return make_number_text(count_more([1.5], scale = 100))
    end
    """

@testset "a default value that no method takes for the type of the call" begin
    program = compile_program(DEFAULT_PROGRAM)
    runs = ["run_right" => "abc", "run_stop" => "abc", "run_scaled" => "abc"]
    no_method = "there is no measure(Float64); measure exists as measure(String)"
    @test [(result.text, result.exception) for result in run_calls(program, runs)] == [("404", ""), (no_method, "MethodError"), (no_method, "MethodError")]
    # Stock Julia throws the same exception. Its text does not name the methods that exist.
    @test [(call.first, julia[3]) for (call, julia, _) in find_differences(program, DEFAULT_PROGRAM, runs)] == [("run_stop", "MethodError"), ("run_scaled", "MethodError")]
end
