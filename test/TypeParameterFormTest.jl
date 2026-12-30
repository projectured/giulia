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
    # Julia looks for a method of `convert`. A code that knows the types throws its `MethodError`, and a run that finds the field changes no array and no tuple yet.
    is_stop(julia, result) = result.outcome == Giulia.stopped && julia[2] == "no method" &&
                             (startswith(result.text, "Giulia does not change a value of ") || startswith(result.text, "field "))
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
        return tell(shape.size, count)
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
    function tell(value::Int, count::Int)
        return make_number_text(value * count)
    end
    function tell(value::String, count::Int)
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
    function name_of(value::Box{T})::String where {T}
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
    function count_names(tuple::NamedTuple)
        return length(tuple)
    end
    function use_new_value(value::T) where {T}
        made = (a = value, b = 3)
        if made isa Tuple{NamedTuple,Int}
            # No type gets here, so the call without a method is no error.
            return make_number_text(count_names(made))
        elseif made isa @NamedTuple{a::Int, b::Int}
            return join_texts(["int", make_number_text(made.a + made.b)], " ")
        end
        return join_texts([name_of(made.a), make_number_text(count_names(made))], " ")
    end
    """
const NAMED_CALLS = ["use_part((a = 1,))", "use_part((a = \"x\",))", "use_part((a = Box{Int}(3),))", "use_parts((a = 1, b = 2))", "use_parts((a = \"x\", b = 1))",
                     "use_parts((b = 1, a = 2))", "use_parts((a = \"x\", b = \"y\"))", "use_whole((a = 1,))", "use_whole((a = \"x\", b = 2))", "use_elements([(a = 1,)])",
                     "use_elements([(a = \"x\",), (a = \"y\",)])", "use_field(Box{@NamedTuple{a::Int, b::String}}((a = 1, b = \"x\")))", "use_inner((a = (1, 2),))",
                     "use_inner((a = (\"x\", 2),))", "make_number_text(use_limit((a = Label(5),)))", "make_number_text(use_limit((a = 5,)))", "use_made(1, 2)", "use_made(\"x\", 2)",
                     "use_made(2, \"x\")", "use_made(Label(1), \"x\")", "use_typed(1)", "use_typed(\"x\")", "use_test((a = 1,), 2)", "use_test((a = \"x\",), 2)", "use_test(2, 2)",
                     "use_test((a = \"x\",), \"y\")", "use_keyword(1)", "use_keyword(\"x\")", "use_closure((a = 1,))", "use_closure((a = \"x\",))", "use_array([1], [2])",
                     "use_array([\"a\"], [\"b\"])", "use_array([Label(1)], [Label(2)])", "count_array(Any[1], Any[\"b\"])", "count_array([(1, 2)], [(3, 4)])",
                     "use_new_value(4)", "use_new_value(\"x\")"]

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
    function Base.getindex(items::Vector{T}, place::Label) where {T}
        return items[place.size]
    end
    function get_labelled(items::Vector{T}) where {T}
        return name_of(items[Label(1)])
    end
    function get_at(items::Vector{T}, place) where {T}
        return name_of(items[place])
    end
    function Base.copy(box::Box{T}) where {T}
        return Box{T}(box.value)
    end
    function copy_box(value::T) where {T}
        return name_of(copy(Box{T}(value)))
    end
    struct Job{T}
        value::T
    end
    function (job::Job{T})() where {T}
        return name_of(job.value)
    end
    function run_job(value::T)::String where {T}
        return fetch(schedule(Task(Job{T}(value))))
    end
    """
const VALUE_CALLS = ["use_shape(2, 3)", "use_shape(\"x\", 3)", "use_shape(2, \"y\")", "use_shape(\"x\", \"y\")", "use_shape(Label(1), 3)", "use_two(Shape{Int}(2), 3)",
                     "use_two(Shape{Int}(2), \"3\")", "use_two(Shape{String}(\"2\"), \"3\")", "use_two(Shape{Label}(Label(2)), \"3\")", "call(Shape{Int}(2))", "call(measure)",
                     "call(measure_single)", "call(3)", "call(\"a\")", "call(nothing)", "call(Label(3))", "call(:a)", "call('a')", "call(2.5)", "call((1, 2))", "call([1])",
                     "call((a = 1,))", "call(Box{Int}(2))", "call_with(1, (value::Int) -> measure(value))", "call_with([1], (value::Vector{Int}) -> measure(value))",
                     "call_with([1], measure)", "call_with(\"a\", measure_single)", "call_with(\"a\", measure)", "call_known(1, (value::Int) -> measure(value))",
                     "call_open(measure_plain)", "call_open(value -> \"closure\")", "call_open(value -> measure(1))", "call_open(Label(1))", "read_field(Box{Int}(1))", "read_field(3)",
                     "read_field(nothing)", "read_field(\"x\")", "read_field('c')", "read_field(:c)", "read_field(Label(2))", "read_field((1, 2))", "read_field((other = 3,))",
                     "store(Slot{Int}(1, [1]), [2, 3])", "get_labelled([1])", "get_labelled([\"x\"])", "get_at([1], 1)", "copy_box(1)", "copy_box(\"x\")",
                     "call_open(measure)", "call_open(measure_single)", "call_open(Shape{Int}(2))", "run_job(1)", "run_job(\"x\")"]

# What Julia does and the language does not have yet.
const STOPPED_CALLS = ["call_open(copy)" => "Giulia has no `copy` of `Int64` yet, and Julia has one",
                       "read_field((a = 1,))" => "NamedTuple{:a,Tuple{Int}} has no field other",
                       "count_array(Tuple{Any,Int}[(1, 2)], Tuple{Any,Int}[(3, 4)])" =>
                           "a part with the type Tuple{Any,Int} in the type of a tuple with names is not in the language yet; write `Any`"]

# Operations with values of open types in exact codes, and values that change into a type parameter. The methods with type parameters stand beside the operations of the language.
const OPERATION_FORMS = """
    struct Money
        amount::Int
    end
    struct Stack{T}
        items::Vector{T}
    end
    function Base.:(+)(money::Money, other::Money)
        return Money(money.amount + other.amount)
    end
    function Base.isless(money::Money, other::Money)
        return money.amount < other.amount
    end
    function Base.push!(stack::Stack{T}, item::T) where {T}
        push!(stack.items, item)
        return length(stack.items)
    end
    function Base.getindex(items::Vector{Float64}, place::Money)
        return items[place.amount]
    end
    function describe(value)
        if value isa Money
            return string("Money ", value.amount)
        elseif value isa Int
            return string("Int ", value)
        elseif value isa Float64
            return string("Float64 ", value)
        elseif value isa Bool
            return string("Bool ", value)
        end
        return "another"
    end
    function add_all(values::Vector{T}) where {T}
        total = values[1]
        for index in 2:length(values)
            total = total + values[index]
        end
        return describe(total)
    end
    function find_smallest(values::Vector{T}) where {T}
        smallest = values[1]
        for index in 2:length(values)
            if values[index] < smallest
                smallest = values[index]
            end
        end
        return describe(smallest)
    end
    function are_equal(values::Vector{T}, others::Vector{S}) where {T, S}
        return describe(values == others)
    end
    function change(value::T, other)::T where {T}
        return other
    end
    function change_element(values::Vector{T}, value) where {T}
        values[1] = value
        push!(values, value)
        return string(describe(values[1]), ", ", describe(values[length(values)]))
    end
    function change_field(slot::Slot{T}, value) where {T}
        slot.value = value
        return describe(slot.value)
    end
    function make_box(value::T, other) where {T}
        return describe(Box{T}(other).value)
    end
    function make_int_box(value)
        return describe(Box{Int}(value).value)
    end
    function push_item(stack::Stack{T}, item::T) where {T}
        return string(push!(stack, item))
    end
    function get_at(items::Vector{T}, place) where {T}
        return describe(items[place])
    end
    function count_with(values::Vector{T}, action) where {T}
        return describe(action(values))
    end
    function is_equal(value::T, other) where {T}
        return describe(value == other)
    end
    function set_at(items::Vector{T}, place, value) where {T}
        items[place] = value
        return describe(items[1])
    end
    """
const OPERATION_CALLS = ["add_all([1, 2])", "add_all([1.5, 2.0])", "add_all(Any[1, 2.5])", "add_all(Any[1, \"x\"])", "add_all([Money(1), Money(2)])", "add_all(Any[Money(1), Money(2)])",
                         "add_all(Any[Money(1), 2])", "add_all(Any[true, true])", "find_smallest([2, 1])", "find_smallest(Any[2, 1.5])", "find_smallest([Money(2), Money(1)])",
                         "find_smallest(Any[Money(2), Money(1)])", "find_smallest(Any[Money(2), 1])", "are_equal([1, 2], [1.0, 2.0])", "are_equal(Any[1, 2], [1, 2])",
                         "are_equal(Any[1, Money(2)], Any[1, Money(2)])", "are_equal(Any[1, 2], Any[1])", "describe(change(1, 2.0))", "describe(change(1, 2.5))", "describe(change(1, \"x\"))",
                         "describe(change(1.5, 2))", "describe(change(Money(1), Money(2)))", "describe(change(Money(1), 2))", "change_element([1, 2], 3.0)", "change_element([1, 2], 3.5)",
                         "change_element([1.5], true)", "change_element(Any[1], 2.5)", "change_element([Money(1)], Money(4))", "change_element([Money(1)], 4)", "change_field(Slot{Int}(1, [1]), 4.0)",
                         "change_field(Slot{Float64}(1.5, [1]), 4)", "change_field(Slot{Any}(1, [1]), 4.0)", "change_field(Slot{Int}(1, [1]), \"x\")", "make_box(1, 2.0)", "make_box(1, 2.5)",
                         "make_box(1, \"x\")", "make_box(1.5, 2)", "make_box(Money(1), Money(2))", "make_int_box(2.0)", "make_int_box(2)", "make_int_box(\"x\")", "push_item(Stack{Int}([1]), 2)",
                         "push_item(Stack{Money}(Money[]), Money(2))", "get_at([1, 2], 2)", "get_at(Any[1, 2.5], 2)", "get_at([1.5, 2.5], Money(2))", "count_with([1, 2], length)",
                         "count_with(Any[], length)", "is_equal([1, 2], [1, 2])", "is_equal([1, 2], 3)", "is_equal(Money(1), Money(1))", "is_equal((1, 2), (1.0, 2))",
                         "is_equal(1, 1.0)", "is_equal(Slot{Int}(1, [1]), 2)", "set_at([1, 2], 1, 4.0)", "set_at([1, 2], 1, \"x\")", "set_at(Any[1, 2], 1.5, 3)", "set_at([1.5], 1, 3)",
                         "set_at([1.5], Money(1), 3)"]

const TEST_FORMS = """
    struct Money
        amount::Int
    end
    struct Same{T} <: Function
        value::T
    end
    function (same::Same{T})(other::S) where {T, S}
        return other == same.value
    end
    function Base.:(==)(value::T) where {T}
        return Same{T}(value)
    end
    struct Opposite{F<:Function} <: Function
        test::F
    end
    function (opposite::Opposite{F})(value::T) where {F<:Function, T}
        return !(opposite.test(value)::Bool)
    end
    function Base.:!(test::F) where {F<:Function}
        return Opposite{F}(test)
    end
    function is_small(value::Int)
        return value < 3
    end
    function describe(value::Bool)
        if value
            return "yes"
        end
        return "no"
    end
    function make_test(value::T) where {T}
        return ==(value)
    end
    function has_same(value::T, other::S) where {T, S}
        return describe((==(value))(other)::Bool)
    end
    function has_other(test::F, value::T)::String where {F<:Function, T}
        return describe((!test)(value)::Bool)
    end
    function show_parts(value::T, other::S) where {T, S}
        inner = "\$(string(value, "-", other))"
        println("\$(string(value, "\$value", other)) and ", inner, "\$(other)")
        return "\$value\$(string(other, "\$value\$other"))\$inner"
    end
    """
const TEST_CALLS = ["describe((==(2))(2)::Bool)", "describe((==(2))(2.0)::Bool)", "describe((==(2))(\"x\")::Bool)", "describe(make_test(Money(1))(Money(1))::Bool)",
                    "describe(make_test(\"x\")(\"x\")::Bool)", "has_same(2, 2)", "has_same(2.5, 2)", "has_same(Money(1), Money(2))", "describe((!is_small)(4)::Bool)",
                    "describe((!is_small)(2)::Bool)", "has_other(is_small, 4)", "has_other(==(2), 2)", "has_other(!(==(2)), 2)", "has_other(value -> true, 2)", "has_other(is_small, \"x\")",
                    "show_parts(1, 2)", "show_parts(\"a\", 2.5)", "show_parts(true, \"\")"]

# A struct whose type parameter is the type of a closure: its layout holds the variables of the closure, which the check of the method around it finds.
const CLOSURE_FORMS = """
    struct Held{F}
        test::F
    end
    function (held::Held{F})(value::Int)::Bool where {F}
        return held.test(value)::Bool
    end
    struct Opposite{F<:Function}
        test::F
    end
    function (opposite::Opposite{F})(value::Int)::Bool where {F<:Function}
        return !(opposite.test(value)::Bool)
    end
    struct Pair{A, B}
        first::A
        second::B
    end
    mutable struct Counter{F}
        test::F
        count::Int
    end
    function make_opposite(test::F)::Opposite{F} where {F<:Function}
        return Opposite{F}(test)
    end
    function describe(value::Bool)
        if value
            return "yes"
        end
        return "no"
    end
    function test_twice(test::F, value::T)::String where {F, T}
        inner = Held(other::T -> test(other)::Bool)
        return string(describe(inner(value)), describe(make_opposite(other::T -> test(other)::Bool)(value)))
    end
    function test_inner(limit::Int, value::Int)::String
        return describe(Held(make_opposite(other::Int -> other < limit).test)(value))
    end
    function count_all(items::Vector{F}, value::Int)::String where {F}
        count = 0
        for item in items
            if item(value)::Bool
                count = count + 1
            end
        end
        return string(count, " ", length(items))
    end
    function count_calls(counter::Counter{F}, value::Int)::Counter{F} where {F}
        if counter.test(value)::Bool
            counter.count = counter.count + 1
        end
        return counter
    end
    function read_pair(limit::Int, text::String)::String
        pair = Pair(value::Int -> value + limit, Pair(() -> text, limit))
        return string(pair.first(1)::Int, pair.second.first()::String, pair.second.second)
    end
    function read_array(limit::Int, text::String)::String
        pairs = [Pair(() -> text, limit)]
        push!(pairs, pairs[1])
        for pair in pairs
            text = string(text, pair.second)
        end
        return string(pairs[2].first()::String, length(pairs))
    end
    """
const CLOSURE_CALLS = ["describe(Held(value::Int -> value < 3)(2))", "describe(Held{Function}(value::Int -> value < 3)(4))", "describe(make_opposite(value::Int -> value < 3)(2))",
                       "test_twice(value::Int -> value < 3, 2)", "test_twice(value::Int -> value < ncodeunits(text), 3)", "test_inner(3, 2)", "test_inner(3, 4)",
                       "count_all([Held(value::Int -> value < 3)], 2)", "count_all([value::Int -> value < ncodeunits(text)], 3)",
                       "string(count_calls(Counter(value::Int -> value < 3, 4), 2).count)", "string(count_calls(count_calls(Counter(value::Int -> value < 3, 4), 2), 1).count)",
                       "read_pair(3, text)", "read_array(3, text)"]

# A type parameter can be the type of a function, and then `T` is a value and stands in the braces as for each other type.
const FUNCTION_TYPE_FORMS = """
    struct Kept{T}
        value::T
    end
    function double(value::Int)
        return 2 * value
    end
    function make_adder(limit::Int)
        return value -> value::Int + limit
    end
    function make_counter()
        count = 0
        return () -> (count = count + 1)
    end
    @noinline function open_value(value)::Any
        return value
    end
    @noinline function is_data_type(type)::Bool
        return type isa DataType
    end
    function name_type(value::T)::String where {T}
        return string(T, " ", supertype(T))
    end
    function ask_type(value::T)::String where {T}
        return string(isconcretetype(T), isstructtype(T), ismutabletype(T), isabstracttype(T), isbitstype(T), T <: Function, T <: Int)
    end
    function compare_type(value::T)::String where {T}
        type = T
        return string(T === typeof(value), T == Int, value isa T, typeof(T) === DataType, is_data_type(T), hash(T) == hash(typeof(value)), (T, 1)[1] === type, Any[T][1] === T, (() -> T)() === T)
    end
    function use_type(value::T)::String where {T}
        return string(length(T[value, value]), typeof(T[]) === Vector{T}, Kept{T}(value).value === value, typeof(Kept(value)) === Kept{T})
    end
    """
const FUNCTION_TYPE_VALUES = ["double", "length", "+", "value::Int -> value", "value::Int -> ncodeunits(text) + value", "make_adder(2)", "make_counter()", "Kept(double)", "(1, double)", "[double]", "2"]
const FUNCTION_TYPE_CALLS = [["$name($value)" for name in ("ask_type", "compare_type", "use_type") for value in FUNCTION_TYPE_VALUES];
                             ["$name(open_value($value))" for name in ("ask_type", "use_type") for value in ("double", "make_adder(2)")];
                             ["name_type($value)" for value in ("double", "length", "+", "Kept(double)")]]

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

# The default constructor of a type in braces takes a value of an open type and changes it into the type of the field, also beside a method with more arguments.
const CONSTRUCTOR_FORMS = """
    mutable struct Marked{T}
        value::T
        count::Int
    end
    function Marked{T}(values::Vector{T}, count::Int, value::T) where {T}
        return Marked{T}(open_value(value), count + length(values))
    end
    function open_value(value)::Any
        return value
    end
    function use_int(value)::String
        marked = Marked{Int}(value, 2)
        return join_texts([make_number_text(marked.value), make_number_text(marked.count)], " ")
    end
    function use_float(value, count)::String
        marked = Marked{Float64}(value, count)
        return join_texts([string(marked.value), make_number_text(marked.count)], " ")
    end
    function use_method(value::T)::String where {T}
        marked = Marked{T}([value], 5, value)
        return make_number_text(marked.count)
    end
    """
const CONSTRUCTOR_CALLS = ["use_int(3)", "use_int(3.0)", "use_int(3.5)", "use_int(\"x\")", "use_float(3, 2)", "use_float(2.5, UInt8(7))", "use_float(\"x\", 2)", "use_method(3)",
                           "use_method(\"x\")"]

# The run process compares the types in the braces of a value with a type that leaves one open: in a test, in a change of a value, in a new value for a field and in
# the selection of a method.
const LIMIT_FORMS = """
    abstract type Holder{T} end
    struct Pair{T,S<:Vector{T}} <: Holder{S}
        first::T
        second::S
    end
    function make_value(number::Int)::Any
        if number == 1
            return [1, 2]
        elseif number == 2
            return [Label(1)]
        elseif number == 3
            return Box{Any}(Label(1))
        elseif number == 4
            return Box{Label}(Label(1))
        elseif number == 5
            return Pair{Int,Vector{Int}}(1, [2])
        elseif number == 6
            return (Box(1), [Label(1)])
        elseif number == 7
            return (a = Box(1), b = 2)
        end
        return Box{Vector{<:Item}}([Label(1)])
    end
    function test_value(number)::String
        value = make_value(number)
        if value isa Vector{<:Item}
            return "Vector{<:Item}"
        elseif value isa Vector
            return "Vector"
        elseif value isa Box{<:Item}
            return "Box{<:Item}"
        elseif value isa Holder{<:Vector{<:Integer}}
            return "Holder{<:Vector{<:Integer}}"
        elseif value isa Tuple{Box,Vector{<:Item}}
            return "Tuple{Box,Vector{<:Item}}"
        elseif value isa @NamedTuple{a::Box{<:Integer}, b::Int}
            return "names"
        elseif value isa Union{Nothing,Box{<:Vector}}
            return "Union{Nothing,Box{<:Vector}}"
        end
        return "Box"
    end
    function select_value(value::Vector{<:Item})
        return "Vector{<:Item}"
    end
    function select_value(value::Vector)
        return "Vector"
    end
    function select_value(value::Box{<:Vector})
        return "Box{<:Vector}"
    end
    function select_value(value::Union{Box,Holder})
        return "Union{Box,Holder}"
    end
    function select_value(value)
        return "other"
    end
    function return_value(value)::Vector{<:Item}
        return value
    end
    function push_value(value)::String
        items = Vector{<:Item}[]
        push!(items, value)
        return select_value(items[1])
    end
    function set_value(slot::Slot, value)::String
        slot.items = value
        return select_value(slot.items)
    end
    function set_open_value(slot, value)::String
        slot.items = value
        return set_value(slot, slot.items)
    end
    function make_slot(value)::String
        slot = Slot{Int}(1, value)
        return select_value(slot.items)
    end
    """
const LIMIT_CALLS = [["test_value($number)" for number in 1:8]; ["select_value(make_value($number))" for number in 1:8];
                     ["$name(make_value($number))" for number in (1, 2, 4) for name in ("push_value", "make_slot")];
                     ["select_value(return_value(make_value($number)))" for number in (1, 2, 4)];
                     ["$name(Slot{$type}(1, [2]), make_value($number))" for number in (1, 2, 4) for name in ("set_value", "set_open_value") for type in ("Int", "Any")]]

@testset "$name" for (name, definitions, calls) in (("type parameters in the types of tuples with names", NAMED_FORMS, NAMED_CALLS),
                                                    ("the call of a value and the read of a field in an exact code", VALUE_FORMS, VALUE_CALLS),
                                                    ("operations with values of open types in an exact code", OPERATION_FORMS, OPERATION_CALLS),
                                                    ("the comparison with one value, the opposite of a function and the parts of a text in an exact code", TEST_FORMS, TEST_CALLS),
                                                    ("structs whose type parameter is the type of a closure", CLOSURE_FORMS, CLOSURE_CALLS),
                                                    ("the type of a function as a value", FUNCTION_TYPE_FORMS, FUNCTION_TYPE_CALLS),
                                                    ("the default constructor of a type in braces with a value of an open type", CONSTRUCTOR_FORMS, CONSTRUCTOR_CALLS),
                                                    ("values of open types and a type with a limit in its braces", LIMIT_FORMS, LIMIT_CALLS))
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

# A call with one value whose type the compiler knows and one whose type only the run knows. The types of the call say whether the known value fits, also for a type that leaves a
# part open.
const KNOWN_TYPES = ["Vector", "Vector{<:Real}", "Vector{<:Vector}", "Vector{Kept}", "Kept", "Kept{<:Real}", "Kept{<:Vector}", "Kept{Vector}", "Couple", "Couple{Int}", "Couple{<:Any,Int}", "Figure", "Figure{Int}",
                     "Figure{<:Real}", "Union{Nothing,Vector}", "Union{Nothing,Kept{<:Real}}", "Union{Couple{Int},Vector{<:Real}}", "Tuple", "Tuple{Vararg{Int}}", "Tuple{Kept{<:Real},Vararg{Vector}}",
                     "Tuple{Vector,Int}", "Union{Nothing,Tuple}", "NamedTuple", "@NamedTuple{a::Int}", "Vector{Int}", "Function", "Real"]
const KNOWN_VALUES = ["[1, 2]", "[\"a\"]", "[2.5]", "Any[1]", "[[1]]", "Kept[Kept{Int}(1)]", "[Kept{Int}(1)]", "Kept{Int}(1)", "Kept{String}(\"a\")", "Kept{Any}(1)", "Kept{Vector{Int}}([1])", "Kept{Vector}([1])",
                      "Couple{Int,String}(1, \"a\")", "Couple{String,Int}(\"a\", 1)", "Round{Int}(1)", "Round{Any}(1)", "nothing", "(1, 2)", "()", "(Kept{Int}(1), [1], [\"a\"])", "([\"a\"], 1)", "(a = 1,)", "(b = 1,)",
                      "hide", "1"]
const KNOWN_FORMS = """
    struct Kept{T}
        value::T
    end
    struct Couple{K,V}
        key::K
        value::V
    end
    abstract type Figure{T} end
    struct Round{T} <: Figure{T}
        size::T
    end
    function hide(value)::Any
        return value
    end
    """ * join("""
    function take_$index(value::$type, other::Int)
        return "first"
    end
    function take_$index(value::$type, other::String)
        return "second"
    end
    function take_$index(value, other)
        return "another"
    end
    function turn_$index(other::Int, value::$type)
        return "first"
    end
    function turn_$index(other, value)
        return "another"
    end
    function test_$index(value::$type, other::Int)
        return 1
    end
    function has_method_$index(other)::String
        return string(hasmethod(test_$index, Tuple{Vector{Int},typeof(other)}), hasmethod(test_$index, Tuple{Kept{Int},typeof(other)}), hasmethod(test_$index, Tuple{Tuple{Int,Int},typeof(other)}))
    end
    """ for (index, type) in enumerate(KNOWN_TYPES))
const KNOWN_CALLS = [["take_$index($value, hide($(isodd(index + place) ? "1" : "\"b\"")))" for index in eachindex(KNOWN_TYPES) for (place, value) in enumerate(KNOWN_VALUES)];
                     ["turn_$index(hide(1), $value)" for index in eachindex(KNOWN_TYPES) for value in KNOWN_VALUES[(1 + index % 3):3:end]];
                     ["has_method_$index(hide(1))" for index in eachindex(KNOWN_TYPES)]]

@testset "a call with a known value and an open one selects the method that the known value fits" begin
    text, runs = make_form_program(KNOWN_FORMS, KNOWN_CALLS)
    @test find_errors(ask_about(text)) == []
    @test [(KNOWN_CALLS[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in find_differences(text, runs)] == []
end

"The texts of the values of a call: the parts of a text between the commas that stand in no bracket."
function split_values(text)
    depth, parts = 0, [""]
    for letter in text
        depth += (letter in "([{") - (letter in ")]}")
        letter == ',' && depth == 0 ? push!(parts, "") : (parts[end] *= letter)
    end
    return strip.(parts)
end

# A call can leave a type parameter without a type: no value of the call is in the member of the union that names it, or in the part that repeats. Each line has the head of a method
# and the values of its calls.
const LOST_HEADS = [
    "(value::Union{Nothing,T}) where {T}" => ["nothing", "1", "[nothing]"],
    "(value::Union{Int,Vector{T}}) where {T}" => ["1", "[1]"],
    "(value::Union{Int,Vector{<:T}}) where {T}" => ["1", "[1]"],
    "(value::Union{Int,Box{T}}) where {T}" => ["1", "Box{Int}(1)"],
    "(value::Union{Int,Box{T}}) where {T<:Real}" => ["1", "Box{Int}(1)"],
    "(value::Union{Nothing,T,Vector{S}}) where {T,S}" => ["nothing", "1"],
    "(value::Union{Nothing,Vector{T},Box{S}}) where {T,S}" => ["nothing", "[1]", "Box{Int}(1)"],
    "(value::Tuple{Vararg{T}}) where {T}" => ["()", "(1, 2)"],
    "(value::Tuple{Int,Vararg{T}}) where {T}" => ["(1,)", "(1, \"a\")"],
    "(value::Union{Int,Tuple{Vararg{T}}}) where {T}" => ["1", "()", "(1,)"],
    "(value::Tuple{Union{Nothing,T},Int}) where {T}" => ["(nothing, 1)", "(2, 1)"],
    "(value::@NamedTuple{a::Union{Nothing,T}}) where {T}" => ["(a = nothing,)"],
    "(value::Vector{Union{Nothing,T}}) where {T}" => ["[nothing]", "Nothing[]", "Union{Nothing,Int}[1]"],
    "(value::Vector{<:Union{Nothing,Vector{T}}}) where {T}" => ["[nothing]", "[[1]]"],
    "(value::Box{Union{Nothing,T}}) where {T}" => ["Box{Nothing}(nothing)", "Box{Union{Nothing,Int}}(1)"],
    "(value::S) where {T,S<:Union{Int,Vector{T}}}" => ["1", "[1]"],
    "(value::Union{Nothing,T}, other::Union{Nothing,T}) where {T}" => ["nothing, nothing", "nothing, 1", "1, nothing", "1, 2"],
    "(value::Union{Nothing,T}, count::Int = 3) where {T}" => ["nothing", "nothing, 4", "1", "1, 4"],
    "(value::Union{Nothing,T}; count::Int = 3) where {T}" => ["nothing", "nothing; count = 4", "1"]]
const LOST_CALLS = [(index, values) for (index, (_, calls)) in enumerate(LOST_HEADS) for values in calls]

@testset "a call that leaves a type parameter without a type runs the method" begin
    definitions = join("function use_$index$head\n    if value === nothing\n        return \"none\"\n    end\n    return repr(value)\nend\n" for (index, (head, _)) in enumerate(LOST_HEADS))
    definitions *= "function hide(value)::Any\n    return value\nend\n"
    calls = ["use_$index($values)" for (index, values) in LOST_CALLS]
    # The language has no selection by the types in a tuple yet, so no open value stands in the place of an argument with a tuple type.
    open_calls = ["use_$index($(join(("hide($value)" for value in split_values(values)), ", ")))" for (index, values) in LOST_CALLS
                  if !contains(first(LOST_HEADS[index]), "Tuple") && !contains(values, ';')]
    append!(calls, open_calls)
    text, runs = make_form_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    @test [(calls[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in find_differences(text, runs)] == []
end

# Two methods that take the values of a call. The limit of a struct is a part of `Amount`, and the limit of a type parameter has one exact type for each value. Each line has the heads
# of the methods, and the values of the calls.
const ORDER_HEADS = [
    ["(value::Amount{<:Number})", "(value::Amount)"] => ["Amount(1)", "Amount(2.5)"],
    ["(value::Amount{T}) where {T<:Number}", "(value::Amount)"] => ["Amount(1)"],
    ["(value::Amount{<:Integer})", "(value::Amount)"] => ["Amount(1)", "Amount(2.5)"],
    ["(value::Vector{<:Amount{<:Number}})", "(value::Vector{<:Amount})"] => ["[Amount(1)]"],
    ["(value::Union{Nothing,Amount{<:Number}})", "(value::Union{Nothing,Amount})"] => ["Amount(1)", "nothing"],
    ["(value::T, count::Int) where {T<:Vector}", "(value::Vector{S}, count::Integer) where {S}"] => ["[1], 2", "[1], true"],
    ["(value::T, count::Int) where {T<:Amount}", "(value::Amount{S}, count::Integer) where {S<:Real}"] => ["Amount(1), 2", "Amount(1), true"],
    ["(value::T, count::Int) where {T<:Union{Vector,Amount}}", "(value::Union{Vector{S},Amount{R}}, count::Integer) where {S,R}"] => ["[1], 2", "Amount(1), 2", "[1], true"],
    ["(value::T, values::Vector{T}) where {T<:Vector}", "(value::Vector{S}, values) where {S}"] => ["[1], [[2]]", "[1], 3"],
    ["(a::T, b::T) where {T}", "(a::Amount{S}, b::Amount{S}) where {S}"] => ["Amount(1), Amount(2)", "1, 2"],
    ["(a::T, b::T) where {T<:Amount}", "(a::Amount{S}, b::Amount{S}) where {S<:Integer}"] => ["Amount(1), Amount(2)", "Amount(2.5), Amount(1.5)"],
    ["(a::T, b::T, count) where {T<:Amount}", "(a::Amount{S}, b::Amount{S}, count::S) where {S<:Integer}"] => ["Amount(1), Amount(2), 3", "Amount(1), Amount(2), \"a\""]]

@testset "the limits of a struct and of a type parameter give two methods their order" begin
    # The answer must not depend on the order of the two definitions.
    functions = [("order_$(index)_$place", orders, calls) for (index, (heads, calls)) in enumerate(ORDER_HEADS) for (place, orders) in enumerate((heads, reverse(heads)))]
    definitions = string("struct Amount{T<:Real}\n    value::T\nend\n", join("function $name$head\n    return \"$(findfirst(==(head), sort(heads)))\"\nend\n" for (name, heads, _) in functions for head in heads))
    definitions *= "function hide(value)::Any\n    return value\nend\n"
    calls = ["$name($values)" for (name, _, lists) in functions for values in lists]
    append!(calls, ["$name($(join(("hide($value)" for value in split_values(values)), ", ")))" for (name, _, lists) in functions for values in lists])
    text, runs = make_form_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    @test [(calls[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in find_differences(text, runs)] == []
end

# A type parameter with two places has one exact type, and stock Julia does not see `Amount{S}` as one. So the two methods have no order by their types. Stock Julia prefers the first
# one of `add_same`, and has no winner for `add_other`.
@testset "a type parameter with two places beside a type that a type parameter stands in" begin
    program = """
        struct Amount{T<:Real}
            value::T
        end
        function hide(value)::Any
            return value
        end
        function add_same(a::T, b::T) where {T<:Amount}
            return "the values"
        end
        function add_same(a::Amount{S}, b::Amount{S}) where {S}
            return "the amounts"
        end
        function add_other(a::T, b::T) where {T<:Union{Amount,Int}}
            return "the values"
        end
        function add_other(a::Amount{S}, b::Amount{S}) where {S}
            return "the amounts"
        end
        """
    calls = ["$name(hide(Amount($value)), hide(Amount(2)))" for name in ("add_same", "add_other") for value in ("1", "2.5")]
    text, runs = make_form_program(program, calls)
    @test find_errors(ask_about(text)) == []
    @test [(result.outcome, endswith(result.text, "Julia can prefer one of them, and the language does not know which one")) for (_, _, result) in find_differences(text, runs[[1, 3]])] == [(Giulia.stopped, true), (Giulia.stopped, true)]
    @test find_differences(text, runs[[2, 4]]) == []
end

# A type parameter with two places in one limit is one exact type, as with two arguments. Each line has the head of a method and the values of its calls.
const REPEATED_HEADS = [
    "(a::Vector{<:Tuple{T,T}}) where {T}" => ["[(1, 2)]", "[(1, \"a\")]", "Tuple{Any,Any}[]", "Tuple{Any,Int}[]", "Tuple{Vector,Vector}[]", "Tuple{Vector{Any},Vector{Any}}[]", "Tuple{Tuple{Any},Tuple{Any}}[]",
                                               "Tuple{@NamedTuple{a::Any},@NamedTuple{a::Any}}[]", "Tuple[]", "[(1,)]"],
    "(a::S) where {T,S<:Tuple{T,T}}" => ["(1, 2)", "(1, \"a\")"],
    "(a::S) where {T,S<:Union{Int,Tuple{T,T}}}" => ["(1, 2)", "(1, \"a\")", "1"],
    "(a::S) where {T,S<:Tuple{Vararg{T}}}" => ["(1, 2)", "(1, \"a\")", "()"],
    "(a::S, b::U) where {T,S<:Tuple{T},U<:Tuple{T}}" => ["(1,), (2,)", "(1,), (\"a\",)"],
    "(a::Vector{<:Couple{<:T,<:T}}) where {T}" => ["[Couple{Int,Int}(1, 2)]", "[Couple{Int,String}(1, \"a\")]"],
    "(a::Vector{S}) where {T,S<:Tuple{T,T}}" => ["[(1, 2)]", "[(1, \"a\")]", "Tuple{Any,Any}[]"],
    "(a::Vector{<:T}, b::Vector{<:T}) where {T}" => ["[1], [2]", "[1], [\"a\"]", "[1], Any[]"],
    "(a::Vector{<:Tuple{T}}, b::Vector{<:Tuple{T}}) where {T}" => ["[(1,)], [(2,)]", "[(1,)], [(\"a\",)]"],
    "(a::T, b::Vector{<:Tuple{T}}) where {T}" => ["1, [(2,)]", "1, [(\"a\",)]", "1, Tuple{Any}[]"],
    "(a::T, b::S) where {T,S<:Tuple{T}}" => ["1, (2,)", "1, (\"a\",)"],
    "(a::T, b::S) where {T,S<:Tuple{T,T}}" => ["1, (2, 3)", "1, (\"a\", 2)", "1, (\"a\", \"b\")"],
    "(a::S, b::T) where {T,S<:Union{Nothing,Tuple{T,T}}}" => ["(1, 2), \"a\"", "(1, 2), 3", "nothing, 1"],
    "(a::Vector{<:Tuple{T,Vector{<:T}}}) where {T}" => ["[(1, [2])]", "[(1, [\"a\"])]", "[(1, Any[])]"],
    "(a::Vector{<:Vector{<:Tuple{T,T}}}) where {T}" => ["[[(1, 2)]]", "[[(1, \"a\")]]"],
    "(a::Vector{<:Vector{<:Tuple{T}}}, b::Vector{<:Tuple{T}}) where {T}" => ["[[(1,)]], [(\"a\",)]"],
    "(a::Vector{<:Tuple{T,T}}, b::Vector{T}) where {T}" => ["[(1, 2)], Any[]", "[(1, \"a\")], Any[]", "[(1, \"a\")], Int[]"],
    "(a::Vector{<:Tuple{Vector{T},T,T}}) where {T}" => ["[(Any[], 1, \"a\")]", "[(Int[], 1, \"a\")]", "[(Int[], 1, 2)]"],
    "(a::Vector{<:Tuple{Tuple{T},T}}) where {T}" => ["[((1,), 2)]", "[((1,), \"a\")]"],
    "(a::Vector{<:Tuple{T,T}}) where {T<:Real}" => ["[(1, 2)]", "[(1, 2.5)]", "[(\"a\", \"b\")]"],
    "(a::Vector{<:Union{Nothing,Tuple{T,T}}}) where {T}" => ["Union{Nothing,Tuple{Int,Int}}[]", "[(1, \"a\")]"],
    "(a::Vector{<:Union{Tuple{T},Tuple{T,Int}}}) where {T}" => ["Union{Tuple{Int},Tuple{String,Int}}[]", "Union{Tuple{Int},Tuple{Int,Int}}[]"],
    "(a::Tuple{T,Vector{<:Tuple{T,T}}}) where {T}" => ["(1, [(2, 3)])", "(1, [(\"a\", \"b\")])", "(1, [(\"a\", 2)])"],
    "(a::Vector{<:Tuple{Vararg{T}}}) where {T}" => ["[(1, 2)]", "[(1, \"a\")]", "Tuple{Int,Vararg{String}}[]", "Tuple[]", "Tuple{Vararg{Int}}[]", "Tuple{Any}[]", "Tuple{Any,Any}[]", "Tuple{Vararg{Real}}[]"],
    "(a::T, b::Vector{<:T}) where {T}" => ["1, [1]", "1, [\"a\"]"],
    "(a::T, b::T, c::Vector{<:T}) where {T}" => ["1, 2, [3]", "1, 2, [\"a\"]", "1, 2, Any[]", "1, \"a\", Int[]"],
    "(a::T, b::T, c::Vector{<:Vector{T}}) where {T}" => ["1, 2, Vector{Any}[]", "1, \"a\", Vector{Any}[]", "1, 2, Vector{String}[]"],
    "(a::Box{<:Tuple{T}}, b::T) where {T}" => ["Box{Tuple{Int}}((1,)), 1", "Box{Tuple{Int}}((1,)), \"a\"", "Box{Tuple{Any}}((1,)), 1"],
    "(a::Box{<:Tuple{T,T}}, b::T) where {T}" => ["Box{Tuple{Int,Int}}((1, 2)), 1", "Box{Tuple{Int,Int}}((1, 2)), \"a\"", "Box{Tuple{Any,Any}}((1, 2)), 1"]]
const REPEATED_CALLS = [(index, values) for (index, (_, calls)) in enumerate(REPEATED_HEADS) for values in calls]

@testset "a type parameter with two places in one limit takes only one exact type" begin
    definitions = join("""
        function select_$index$head
            return "the method"
        end
        function select_$index($(join(("other_$place" for place in 1:(1 + count(", b::", head) + count(", c::", head))), ", ")))
            return "another"
        end
        """ for (index, (head, _)) in enumerate(REPEATED_HEADS))
    definitions = "struct Couple{K,V}\n    key::K\n    value::V\nend\n" * definitions
    definitions *= "function hide(value)::Any\n    return value\nend\n"
    known_calls = ["select_$index($values)" for (index, values) in REPEATED_CALLS]
    # The language has no selection by the types in a tuple yet, so no open value stands in the place of an argument with a tuple type. `S` and `U` are such types here.
    open_calls = ["select_$index($(join(("hide($value)" for value in split_values(values)), ", ")))"
                  for (index, values) in REPEATED_CALLS if !contains(first(REPEATED_HEADS[index]), r"\b[ab]::(S|U|Tuple)\b")]
    calls = [known_calls; open_calls]
    text, runs = make_form_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    @test [(calls[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in find_differences(text, runs)] == []
end

# A tuple with a part whose type only the run knows. In Julia, a type parameter then has the type of the value there.
const OPEN_TUPLE_FORMS = """
    function hide(value)::Any
        return value
    end
    function count_alone(value::T) where {T}
        return make_number_text(value[2])
    end
    function count_other(value::T, count::Int = 3) where {T}
        items = Any[]
        push!(items, value)
        return make_number_text(length(items) + count)
    end
    function count_named(value::T; count::Int = 3) where {T}
        return make_number_text(count)
    end
    function make_items(value::T) where {T}
        items = T[]
        push!(items, value)
        return items
    end
    function is_pair(value::T, other::T) where {T}
        return true
    end
    function is_pair(value, other)
        return false
    end
    function get_whole(value::T)::T where {T}
        return value
    end
    function get_part(value::Tuple{T,Int}) where {T}
        return value[2]
    end
    function make_inside(value::T) where {T}
        return length(make_items(value))
    end
    """
const OPEN_TUPLE_CALLS = ["count_alone((hide(1), 2))", "count_other((hide(1), 2))", "count_other((hide(1), 2), 4)", "count_named((hide(1), 2); count = 5)", "count_named((a = hide(1),))",
                          "string(typeof(make_items((hide(1), 2))))", "string(typeof(make_items((a = hide(1),))))", "string(get_whole((hide(1), 2)))", "string(typeof(Box((hide(1), 2))))", "make_number_text(make_inside((hide(1), 2)))",
                          "string(is_pair((hide(1), 2), hide(3)))"]

@testset "a tuple with a part whose type only the run knows gives a type parameter no wrong type" begin
    text, runs = make_form_program(OPEN_TUPLE_FORMS, OPEN_TUPLE_CALLS)
    @test find_differences(text, runs) == []
    wait_for(method, type) = "the selection of $method for a value of the type $type$NOT_IN_RUN"
    errors = find_errors(ask_about(FORM_PROGRAM * OPEN_TUPLE_FORMS * "function use()\n return get_part((hide(1), 2))\nend"))
    @test [message for (_, _, message) in errors] == [wait_for("get_part(Tuple{Any,Int})", "Tuple{Any,Int}")]
    # A type parameter with two places needs a selection by the types in both tuples.
    text, runs = make_form_program(OPEN_TUPLE_FORMS, ["string(is_pair((hide(1), 2), (1, 2)))"])
    result = only(run_calls(compile_program(text), runs))
    @test (result.outcome, result.text) == (Giulia.stopped, "a call that selects a method with type parameters by the types in a tuple is not in the language yet")
end

# A value that has no method for `String`, and a call that counts how often the code comes to it.
const STOPPED, NOTED = "helper(values[1] + 1)", "note!(notes)"

# One body for each form of the language that holds a value. `V` is the value that stops, and `N` counts. Where one form can hold the stop at two places, each place has a
# body.
const STOP_BODIES = [
    "text = \"a\$(V)\"", "text = \"a\$(N) \$(V) \$(N)\"", "text = \"a\$(\"b\$(V)\")\"", "items = Any[N, \"c\$(V)\"]", "text = string(N, V)", "items = [V]", "items = Any[N, V, N]",
    "items = Int[N, V]", "items = Int[N, values[1]]", "items = Any[N, values[1].missing, N]", "items = Any[N, values[1]::Int, N]", "pair = ([N, 2]..., V)", "pair = ([V]..., N)", "pair = (N, V)", "pair = (a = V, b = N)", "one, two = N, V", "count = invoke(helper, Tuple{Int}, V)", "count = helper(N; size = V)",
    "count = (V)::Int", "count = (item -> item)(V)", "numbers[N] = V", "numbers[V] = N", "for place in N:V\n  count = place\n end", "for item in [N, V]\n  count = item\n end",
    # The text of a value comes after all values, so an own `show` runs only when no later value stops. A text in the text is whole before the next value.
    "text = string(Loud(notes), V)", "text = string(Loud(notes), N, V, Loud(notes))", "text = \"\$(Loud(notes)) \$(V)\"", "text = string(\"\$(Loud(notes))\", V)", "text = string(\"a\$(Loud(notes))\", Loud(notes), V)",
    "text = string(N, Loud(notes), Label(V))", "print(Loud(notes), V)", "println(N, Loud(notes), V)", "output = IOBuffer()\n print(output, Loud(notes), V)",
    "for place in eachindex([N, V])\n  count = place\n end", "test = V in Label(1)", "test = N in Label(V)", "test = ismutable(V)", "test = isbits(V)",
    "test = N == 1 && V == 1", "test = N == 9 && V == 1", "test = N == 2 || V == 1", "while V == 1\n  break\n end", "if N == 2\n  count = 2\n elseif V == 1\n  count = 3\n end",
    "test = V isa Int", "test = !(V == 1)", "test = V === 1", "count = V |> helper", "print(N, V)", "println(N, V)", "box = Box(helper(V))", "box = Box{Int}(V)", "count = -V", "count = Slot(N, V).items",
    "try\n  text = \"a\$(V)\"\n finally\n  N\n end", "try\n  throw(ArgumentError(\"a\"))\n catch exception\n  count = V\n end",
    # The object of an `end` has no name, so the code keeps its value.
    "count = numbers[end - V]", "count = [N, 2, 3][end - V]", "text = \"abc\"[end - V]", "count = (1, 2, 3)[end - V]", "count = [1, 2][helper(end) + V]", "count = [[1, 2], [N, 2]][end][end - V]",
    "count = [[1, 2], [N, 2]][end - V][end - 1]", "[1, 2, 3][end - V] = N", "text = \"\$([1, 2, 3][end - V])\"", "step = () -> [1, 2, 3][end - V]\n count = step()",
    # The object of an index has an error of its own, and the code computes a new element before the object and the index.
    "item = values[1].missing[N]", "item = values[1].missing[end]", "values[1][N] = N", "values[1][end] = N", "values[1][V] = N", "[N, 2][V] = N",
    "numbers[end] = values[N]", "[N, 2][end] = values[1]", "[N, 2][end - [N, 1][end]] = values[1]", "[[N, 2]][end][end] = values[1]",
    "[V][end] = N", "[N, 2][end] = V", "[N, 2][end - V] = N", "[[N, 2][end], 2][end - V] = N", "[values[1], values[1]][end][end - N] = N",
    # The values and the lists of a call, of an array and of a tuple with names come from left to right.
    "items = [V, (N, 2)...]", "items = [N, (V, 2)...]", "items = Any[(N, 2)..., V]", "items = Int[N, [V]...]", "size = (; a = N, (b = V,)...)", "size = (; (a = V,)..., b = N)", "count = helper((V,)...)",
    "count = helper([V]...)", "count = Slot(N, (V,)...).items", "count = helper((N,)...; size = V)", "count = helper(V; (size = N,)...)", "count = helper(N; (size = V,)...)", "count = (item -> item)((V,)...)",
    # The values of a `with` stand in pairs, and its function runs after them.
    "count = with(() -> DEPTH[], DEPTH => V)", "count = with(() -> DEPTH[], DEPTH => V, OTHER => N)", "count = with(() -> DEPTH[], DEPTH => N, OTHER => V)",
    "count = with(() -> DEPTH[], DEPTH => N, OTHER => values[1])", "count = with(() -> V, DEPTH => N)", "count = with(values[1], DEPTH => N)", "count = N + with(read_depth, DEPTH => V)",
    "count = with(() -> with(() -> DEPTH[], DEPTH => V), DEPTH => N)", "count = disable_sigint(() -> V)", "count = disable_sigint(values[1])",
    # The function of a block runs after the other values of the call.
    "count = run_in_arena(() -> V)", "count = run_in_arena(values[1])", "count = run_in_arena(() -> N; search_after = V)", "count = run_in_arena(() -> V; search_after = N)", "count = run_in_arena(values[1]; search_after = N)",
    "count = make_beside(() -> V, values)", "count = make_beside(() -> N, V)", "count = make_beside(() -> V, N)", "count = make_beside(values[1], N)", "count = place_beside(N, V)", "count = place_beside(V, N)",
    "search_arena()\n count = V", "set_search_limit!(V)",
    # The name of a field in the text is no value.
    "label = Label(1)\n count = getfield(V, :size)", "slot = Slot(1, Int[])\n setfield!(slot, :value, V)", "setfield!(Slot(N, Int[]), :value, V)", "test = isdefined(Label(V), :size)",
    "count = getproperty(V, :size)", "slot = Slot(1, Int[])\n setproperty!(slot, :value, V)", "setproperty!(Slot(N, Int[]), :value, V)", "test = hasproperty(V, :size)", "names = propertynames(V)",
    "count = getfield((N, 2), V)", "test = hasfield(typeof(V), :size)", "type = fieldtype(typeof(V), :size)", "names = fieldnames(typeof(V))", "count = fieldcount(typeof(V))",
    "name = nameof(typeof(V))", "name = nameof([Label][V])", "type = supertype(typeof(V))", "type = supertype([Label][V])", "type = get_type_without_braces([Label][V])", "test = typeof(N) <: typeof(V)", "test = [Int][N] <: [Label][V]",
    "test = isabstracttype(typeof(V))", "test = isconcretetype([Label][V])", "test = isstructtype(typeof(V))", "test = ismutabletype([Label][V])", "test = isbitstype([Label][V])", "types = subtypes([Exception][V])",
    "context = IOContext(IOBuffer(), :compact => V == 1)", "context = IOContext(IOBuffer(), :compact => N == 1, :limit => V == 1)", "context = IOContext(V, :compact => true)",
    "output = IOBuffer()\n write(output, string(V))", "output = IOBuffer()\n show(output, V)", "output = IOBuffer()\n showerror(output, ArgumentError(string(V)))", "text = repr(V)",
    "output = IOBuffer()\n test = Base.get(output, :limit, V == 1)", "bytes = Base.take!(IOContext(IOBuffer(), :limit => V == 1))",
    "test = Base.isempty(V)", "Base._wait2(V, current_task())", "task = @async V", "task = errormonitor(V)", "schedule(V)", "count = fetch(V)", "wait(V)", "sleep(V)", "condition = Base.Condition()\n notify(condition, V)",
    "count = rand(1:V)", "Random.seed!(V)", "GC.gc(V == 1)", "count = parse(Int, string(V))", "count = tryparse(Int, string(V))", "number = sqrt(V)", "count = round(Int, 1.5 * V)", "number = round(1.5 + V)",
    "number = reinterpret(UInt64, V)", "number = Float64(V)", "type = typeof(V)", "number = objectid([V])", "count = length([N, V])", "push!(numbers, V)", "count = pop!([V])", "count = popfirst!([N, V])", "items = copy([V])",
    "items = Vector{Int}(undef, V)", "byte = codeunit(\"abc\", V)", "count = ncodeunits(string(V))", "count = div(N, V)", "count = rem(V, 2)", "count = xor(N, V)", "test = isless(N, V)",
    "if N == 1\n  error(string(V))\n end", "if N == 1\n  stop_at_missing_form(string(V))\n end", "if N == 1\n  throw(ArgumentError(string(V)))\n end", "if N == 1\n  return V\n end",
    # The stop comes before the call reads or writes the memory of C.
    "number = ccall((:labs, LIBRARY), Clong, (Clong,), V)", "byte = unsafe_load(Ptr{UInt8}(C_NULL), V)", "unsafe_store!(Ptr{UInt8}(C_NULL), UInt8(1), V)", "text = unsafe_string(Ptr{UInt8}(C_NULL), V)",
    "count = call_system(:close, V)", "count = call_system(:open, \"a\", V, N)",
    "number = hash(V)", "number = hash(N, UInt64(V))", "number = hash([N, V], UInt64(N))", "test = isequal(N, V)", "test = isequal([N, V], [N])", "test = isequal((V, N), (N, 1))",
    "next = iterate([N, V])", "next = iterate([1, 2], V)", "next = iterate((N, 2), V)", "for item in Walk(V)\n  count = item\n end", "for item in Walk(N)\n  count = V\n end",
    "for item in Walk(N)\n  count = N\n  if item == 3\n   count = V\n  end\n end",
    "items = [x + V for x in [N, 2]]", "items = [x for x in [N, V]]", "items = [x for x in [N, 2] if x == V]", "items = [x + y for x in [N, 2] for y in [N, V]]", "items = Int[V for x in [N, 2]]",
    "items = Any[N, [x for x in [V]], N]", "count = length([x for x in N:V])",
    "for (place, item) in enumerate([N, V])\n  count = item\n end", "for (place, item) in enumerate([N, 2])\n  count = place + V\n end", "for (one, two) in zip([N, 2], [V])\n  count = two\n end",
    "for (one, two) in zip([V], [N, 2])\n  count = two\n end", "count = lastindex(Walk(V))",
    "count = convert(Int, V)", "count = convert(Int, N) + V", "part = convert(Float64, N) + V",
    # A value that a short form uses two times runs one time.
    "test = 0 < N < V", "test = 0 < V < N", "test = N < N + 1 < V < N", "test = 0 < N < 1 < V", "numbers[N] += V", "numbers[V] += N", "numbers[N + V] -= 1", "[numbers, numbers][N][V] *= 2",
    # A block with a value, and the variables of a `let` and of a `local`.
    "count = N == 1 ? V : N", "count = N == 2 ? V : N", "count = V == 1 ? N : 2", "count = N + (N; V)", "count = N + (numbers[N] = V;)", "count = helper(N; size = (N; V; N))", "text = \"a\$(N == 1 ? V : N)\"",
    "count = if N == 2\n  1\n elseif V == 1\n  2\n else\n  3\n end", "count = try\n  V\n finally\n  N\n end", "items = Any[N, (part = V; N), N]", "part = N == 1 && (N; V == 1)", "while (count = V) == 1\n  break\n end",
    "let part = V\n  count = part\n end", "let part = N\n  count = part + V\n end", "count = let part = N, other = V\n  part + other\n end", "count = N + let part = N\n  local other::Int = V\n  part + other\n end",
    "local part = V\n count = part", "local part::Int = N\n count = part + V", "local part::Int\n part = V",
    # A command computes the values of all its words before its call.
    "command = `echo \$(N) \$(V) \$(N)`", "command = `echo \$(N)/\$(V) \$(N)`", "command = `\$([N, V]) \$(N)`"]

# The bodies have each kind of node and each function of the language, but not these: definitions and the parts of a definition, nodes and calls that hold no value, those
# that only the compiler or its printer makes, a text that is not in the language, and `new`, which only a method of a struct has. A new kind or a new function needs a body or a place here.
const KINDS_WITHOUT_BODY = [:NODE_ABSTRACT_TYPE, :NODE_BRACES, :NODE_CHAIN, :NODE_CHAIN_PART, :NODE_CHARACTER, :NODE_CONSTANT, :NODE_CONSTANT_READ, :NODE_CONTINUE, :NODE_DECLARES, :NODE_DIGITS, :NODE_END, :NODE_FUNCTION_NAME,
                            :NODE_KEEPS, :NODE_LIST_ARRAY, :NODE_MACRO, :NODE_MACRO_CALL, :NODE_MARK, :NODE_MUTABLE_STRUCT, :NODE_NOINLINE, :NODE_OTHER, :NODE_PRODUCT, :NODE_PROVIDES, :NODE_QUOTE, :NODE_REQUIRES, :NODE_RESTRICTIONS, :NODE_STEPS, :NODE_STOP, :NODE_STRUCT, :NODE_SUPERTYPE,
                            :NODE_TYPED_ARRAY]
# `(f(x) for x in items)`, its test and its second loop need the methods of the library. `ListRuleTest` and the kind `list-rules` have them.
const NAMES_WITHOUT_BODY = [:NAME_APPEND_TEXT, :NAME_ASK, :NAME_CALL_NAME, :NAME_CATCH_BACKTRACE, :NAME_CHANGE, :NAME_CMD_GEN, :NAME_CONVERTED, :NAME_DROP, :NAME_END_TEXT, :NAME_FILTER, :NAME_FIX_ADDRESS, :NAME_FLATTEN, :NAME_FREE_ADDRESS,
                            :NAME_GENERATOR, :NAME_GETINDEX, :NAME_HASMETHOD, :NAME_LIST_ARGUMENT_TYPES, :NAME_NEEDED_TYPE, :NAME_NEW, :NAME_NEW_STRUCT, :NAME_PART, :NAME_PART_NAME, :NAME_PART_TYPE, :NAME_PLACED, :NAME_RETHROW, :NAME_SCOPED_VALUE,
                            :NAME_SETINDEX, :NAME_SHOWN, :NAME_TEXT, :NAME_TIME, :NAME_TIME_NS, :NAME_TYPE_NAME, :NAME_YIELD]

fill_body(body) = replace(body, r"\bV\b" => STOPPED, r"\bN\b" => NOTED)

"The kinds of the nodes in a tree, and the names of its calls."
function collect_forms!(kinds, called, node)
    push!(kinds, node.kind)
    node.kind == CompilerInJulia.NODE_CALL && push!(called, node.name)
    foreach(child -> collect_forms!(kinds, called, child), node.children)
end

# The exact code for `String` stops inside each form of the language, after the parts that Julia computes before the value that has no method.
@testset "a stop inside each form of the language" begin
    text = FORM_PROGRAM * """
        const DEPTH = ScopedValue(0)
        const OTHER = ScopedValue(0)
        const LIBRARY = "libc.so.6"
        function read_depth()::Int
            return DEPTH[]
        end
        struct Walk
            first::Int
        end
        function Base.lastindex(items::Walk)::Int
            return 3
        end
        function Base.iterate(items::Walk, state::Int = items.first)
            if state == 4
                return nothing
            end
            return (state, state + 1)
        end
        function helper(value::Int; size::Int = 1)::Int
            return value + size
        end
        function note!(notes::Vector{Int})::Int
            push!(notes, 1)
            return 1
        end
        function Base.in(count::Int, label::Label)::Bool
            return count == label.size
        end
        struct Loud
            notes::Vector{Int}
        end
        function Base.show(io::IO, loud::Loud)
            note!(loud.notes)
            return print(io, "loud")
        end
        """
    uses = join("function use_$index(values::Vector{T}, notes::Vector{Int})::Int where {T}\n numbers = [1, 2, 3]\n count = 0\n $(fill_body(body))\n return count\nend\n"
                for (index, body) in enumerate(STOP_BODIES))
    text *= uses
    for index in eachindex(STOP_BODIES)
        text *= """
            function run_$index(text::String)::String
                notes = Int[]
                try
                    use_$index(["x"], notes)
                catch exception
                    if exception isa MethodError
                        return string("no method after ", length(notes))
                    end
                    return "another"
                end
                return string("passed after ", length(notes))
            end
            """
    end
    # The library has the method for a command, and Julia has its own.
    program = text * "function Base.cmd_gen(words::Tuple)\n return length(words)\nend\n"
    @test find_errors(ask_about(program)) == []
    differences = find_differences(compile_program(program), text, ["run_$index" => "" for index in eachindex(STOP_BODIES)])
    @test [(STOP_BODIES[parse(Int, chopprefix(call, "run_"))], julia[2], result.text) for ((call, _), julia, result) in differences] == []

    kinds, called = Set{Int}(), Set{Int}()
    foreach(definition -> collect_forms!(kinds, called, definition.tree), CompilerInJulia.read_definitions(uses, CompilerInJulia.make_names()).definitions)
    # A constant such as `NAME_VALUES_PLACE` is a place in the table of the run process, and no name.
    is_place(name) = endswith(string(name), "_PLACE")
    list_missing(start, found) = [name for name in names(CompilerInJulia; all = true) if startswith(string(name), start) && !is_place(name) && getfield(CompilerInJulia, name) ∉ found]
    @test list_missing("NODE_", kinds) == KINDS_WITHOUT_BODY
    functions = CompilerInJulia.FIRST_FUNCTION:CompilerInJulia.LAST_FUNCTION
    # A call of C and an `invoke` are kinds of nodes.
    @test setdiff(filter(name -> getfield(CompilerInJulia, name) in functions, list_missing("NAME_", called)), [:NAME_CCALL, :NAME_INVOKE]) == NAMES_WITHOUT_BODY
end

# In Julia the `end` itself throws when the object of the index has no last index, after what stands before it. The new element of an assignment comes first.
@testset "an index of a value without elements" begin
    changes = ["value[note!(notes)] = note!(notes)", "value[end] = note!(notes)", "[value][1][note!(notes) + 1] = note!(notes)", "[value][note!(notes)][end] = note!(notes)"]
    bodies = ["[value][1][end]", "[value][1][note!(notes) + end]", "[value][note!(notes)][end - note!(notes)]", "(value, 1)[1][end]", "value[end]", "value[note!(notes) + end]", "\"\$(value[end])\"", changes...]
    values = ["Label(1)", ":a", "nothing"]
    text = FORM_PROGRAM * "function note!(notes::Vector{Int})::Int\n push!(notes, 1)\n return 1\nend\n"
    calls = Pair{String,String}[]
    for (index, body) in enumerate(bodies)
        statement = body in changes ? "$body\n return nothing" : "return $body"
        text *= "function use_$index(value::T, notes::Vector{Int})::Any where {T}\n $statement\nend\n"
        # Each value of the language has a last index or none, but only an array takes a new element.
        for (place, value) in enumerate(body in changes ? [values; "1"; "'a'"; "\"abc\""; "(1, 2)"; "(a = 1,)"] : values)
            push!(calls, "run_$(index)_$place" => "")
            text *= """
                function run_$(index)_$place(text::String)::String
                    notes = Int[]
                    try
                        use_$index($value, notes)
                    catch exception
                        if exception isa MethodError
                            return string("no method after ", length(notes))
                        end
                    end
                    return "another"
                end
                """
        end
    end
    @test find_differences(text, calls) == []
end

# Such a part has no type, so its error stays the one of the function.
@testset "an index of a part with an error of its own" begin
    bodies = ["T(other)[1]", "T(other)[end]", "T(other)[1][end]", "push!(value, other)[1]", "push!(value, other)[end]"]
    text = FORM_PROGRAM * join(["""
        function use_$index(value::T, other::S)::Any where {T,S}
            return $body
        end
        function run_$index(text::String)::String
            use_$index(nothing, :a)
            return "passed"
        end
        """ for (index, body) in enumerate(bodies)])
    @test find_errors(ask_about(text)) == []
    @test [result.outcome for result in run_calls(compile_program(text), ["run_$index" => "" for index in eachindex(bodies)])] == fill(Giulia.stopped, length(bodies))
end

# The node of `Vector{Int}(undef, 2)` keeps only the count, and `T(2)` with `T = Vector{Int}` is another call: Julia has no method for it.
@testset "a call of a type parameter whose type takes other values" begin
    calls = ["T(1)", "T(1, 2)", "T(2.5)", "T(\"a\")", "T('a')", "T(nothing)", "T(Label(1))", "T(1, \"a\")", "T()", "T([3, 4])", "T(nothing, 2)"]
    values = ["[5, 6]", "[\"a\"]", "Int[]", "[Label(1)]"]
    pairs = [(call, value) for call in calls for value in values]
    append!(pairs, [(call, value) for call in ("T()", "T(1, 2)") for value in ("1", "2.5", "'a'", "\"a\"", "UInt8(1)")])
    text = FORM_PROGRAM
    for (index, call) in enumerate(calls)
        text *= "function make_$index(value::T)::Any where {T}\n return $call\nend\n"
    end
    for (index, (call, value)) in enumerate(pairs)
        text *= """
            function run_$index(text::String)::String
                try
                    make_$(findfirst(==(call), calls))($value)
                catch exception
                    if exception isa MethodError
                        return "no method"
                    end
                    return "another"
                end
                return "a value"
            end
            """
    end
    differences = find_differences(text, ["run_$index" => "" for index in eachindex(pairs)])
    differing = [pairs[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in differences]
    # Julia makes an array here. The text says what to write in place of the call.
    not_yet = [(call, value) for call in ("T()", "T([3, 4])", "T(nothing, 2)") for value in values]
    @test setdiff(first.(differing), not_yet) == []
    @test all(((pair, text),) -> occursin("as a value is not in the language yet; write `T[]` for an empty array, and `copy(x)` for a copy", text) || text == "no method", differing)
    @test count(((pair, text),) -> text == "no method", differing) == 0
end

@testset "what the run can not do yet is an error of the check" begin
    find_messages(definitions) = [message for (_, _, message) in find_errors(ask_about(FORM_PROGRAM * definitions))]
    select_part = "function use_part(tuple::@NamedTuple{a::T}) where {T}\n return name_of(tuple.a)\nend\n"
    for (definitions, message) in (
            select_part * "function use(value)\n return use_part((a = value,))\nend" =>
                "the selection of use_part(NamedTuple{:a,Tuple{#1}}) for a value of the type NamedTuple{:a,<:Tuple{Any}}$NOT_IN_RUN",
            "function Base.push!(items::T, label::Label) where {T}\n return 1\nend\nfunction use(items::Vector{Label})\n return push!(items, Label(1))\nend" =>
                "the call push!(Vector{Label}, Label) fits push!(Any, Label) and push!(Vector{Label}, Label), and none of them accepts fewer types; " *
                "write a method for push!(Vector{Label}, Label), or make one of them narrower",
            "function Base.push!(items::T, label::Label) where {T}\n return 1\nend\nfunction use(items, label::Label)\n push!(items, label)\n return 1\nend" =>
                "Julia has a method of `push!` for each array, and it finds the call push!(Any, Label) ambiguous for an array, because push!(Any, Label) " *
                "takes other values too; write a method for arrays only, or give the first argument a type that holds no array",
            "function call(value::T, action::S) where {T, S}\n return action(value)\nend\nfunction use()::Int\n return call(1, (value::Int) -> value)\nend" =>
                "use() gives a closure of its own to call(Any, Any), which needs a written result type",
            "function use(box::Box{T}) where {T}\n return box(1)\nend" => "a call needs a function, box gives Box{T}",
            "function use(box::Box{T}, value::T) where {T}\n return box(value)\nend" => "a call needs a function, box gives Box{T}",
            "function use(shape::Shape{T}) where {T}\n return shape(shape.size, 1, 2)\nend" =>
                "there is no ::(Shape{T}, T, Int, Int); the methods for this value are ::(Shape, Any, Any), ::(Shape, Int), ::(Shape{#1}, #1, #1), ::(Shape{Int}, String)")
        @test find_messages(definitions) == [message]
    end
end

# A method that takes a closure of its caller waits for the variables of the closure, which come from the check of the whole caller. So only a written result type of this method
# ends the circle, and the caller needs none. A circle that comes from calls alone keeps its own message, also beside a closure.
@testset "a circle through a closure names the method that needs a written result type" begin
    find_messages(definitions) = [message for (_, _, message) in find_errors(ask_about(FORM_PROGRAM * definitions))]
    gives(taker) = ["use() gives a closure of its own to $taker, which needs a written result type"]
    waits(name, other) = "$name calls itself through $other, and none of them has a written result type"
    apply = "function apply(action::T) where {T}\n return action()\nend\n"
    pass = "function pass(action::T) where {T}\n return apply(action)\nend\n"
    keep = "function keep(box::Box{T}) where {T}\n return 1\nend\n"
    use(body) = "function use()\n $body\nend\n"
    for (definitions, messages) in (
            apply * use("return apply(() -> 1)") => gives("apply(Any)"),
            replace(apply, "action()" => "1") * use("return apply(() -> 1)") => gives("apply(Any)"),
            replace(apply, "action()" => "action") * use("action = () -> 1\n return apply(action) === action") => gives("apply(Any)"),
            keep * use("return keep(Box(() -> 1))") => gives("keep(Box)"),
            keep * use("return keep(Box(Box(() -> 1)))") => gives("keep(Box)"),
            apply * pass * use("return pass(() -> 1)") => gives("pass(Any)"),
            apply * replace(pass, " where" => "::Int where") * use("return pass(() -> 1)") => [],
            replace(apply, " where" => "::Int where") * use("return apply(() -> 1)") => [],
            "function f(count::Int)\n action = () -> count\n return g(action())\nend\nfunction g(count::Int)\n return f(count)\nend" =>
                [waits("f(Int)", "g(Int)"), waits("g(Int)", "f(Int)")])
        @test (definitions, find_messages(definitions)) == (definitions, messages)
    end
end

# The definitions of `==`, `isequal` and `hash` for a struct, each one with a type parameter, and the types and some values of two arguments. Each definition calls the same function for a
# value whose type only the run can know, so it needs a written result type.
const KEY_TYPES = """
    abstract type Shown end
    struct Name <: Shown
        size::Int
    end
    struct Mark{T} <: Shown
        value::T
    end
    struct Plain
        size::Int
    end
    """
const KEY_METHODS = Dict("==" => "function Base.:(==)(a::Mark{T}, b::Mark{T})::Bool where {T}\n return a.value == b.value\nend\n",
                         "isequal" => "function Base.isequal(a::Mark{T}, b::Mark{T})::Bool where {T}\n return isequal(a.value, b.value)\nend\n",
                         "hash" => "function Base.hash(a::Mark{T}, seed::UInt64)::UInt64 where {T}\n return hash(a.value, seed)\nend\n")
# Whether the compiler knows a type with braces, so that a missing `hash` is an error of the check. In each other call, the run selects the method or finds that there is none.
const KEY_ARGUMENTS = [("a, b", false, ["1, 2.0"]), ("a::Shown, b::Shown", false, ["Name(1), Name(1)"]), ("a::Shown, b", false, ["Name(1), 2"]),
                       ("a::Vector{Any}, b::Vector{Any}", false, ["Any[1], Any[1.0]"]), ("a::Vector{Shown}, b::Vector{Shown}", false, ["Shown[], Shown[]"]),
                       ("a::Tuple{Any,Int}, b::Tuple{Any,Int}", false, ["(1, 2), (1, 2)"]), ("a::Tuple, b::Tuple", false, ["(1, 2), (1, 2)"]),
                       ("a::Plain, b", false, ["Plain(1), Plain(1)", "Plain(1), 1", "Plain(1), Mark(1)", "Plain(1), Plain(2)"]),
                       ("a::Union{Int,Mark{Int}}, b::Int", false, ["1, 1", "Mark(1), 1", "2, 1"]), ("a::Union{Int,String}, b::Int", false, ["1, 1", "\"a\", 1"]),
                       ("a::Mark{Int}, b::Mark{Int}", true, ["Mark(1), Mark(1)", "Mark(1), Mark(2)"]),
                       ("a::Mark{Float64}, b::Mark{Float64}", true, ["Mark(NaN), Mark(NaN)", "Mark(0.0), Mark(-0.0)"]),
                       ("a::Vector{Mark{Int}}, b::Vector{Mark{Int}}", true, ["[Mark(1)], [Mark(1)]", "[Mark(1)], [Mark(2)]"]),
                       ("a::Mark{T}, b::Mark{T}", false, ["Mark(1), Mark(1)", "Mark(\"a\"), Mark(\"b\")"]),
                       ("a::T, b::S", false, ["Mark(1), Mark(1)", "Mark(1), Mark(\"b\")", "Plain(1), Mark(1)", "1, 1.0"])]
const KEY_QUESTIONS = ["a == b", "a != b", "isequal(a, b)", "hash(a) == hash(b)", "hash(a, UInt64(1)) == hash(b, UInt64(1))"]

# `isequal` calls `==`, and `hash` asks whether one of the two has a method. Each call without an error gives the result of Julia.
@testset "`==`, `isequal` and `hash` beside own methods with a type parameter" begin
    for names in (["=="], ["isequal"], ["hash"], ["==", "hash"], ["isequal", "hash"], ["==", "isequal", "hash"])
        start, has_hash = KEY_TYPES * join(KEY_METHODS[name] for name in names), "hash" in names
        accepted, calls = "", Tuple{String,String}[]
        for (place, (arguments, is_known, values)) in enumerate(KEY_ARGUMENTS), (index, question) in enumerate(KEY_QUESTIONS)
            name, is_hash = "use_$(place)_$index", startswith(question, "hash")
            parameters = [parameter for parameter in ("T", "S") if occursin(Regex("\\b$parameter\\b"), arguments)]
            text = "function $name($arguments)::Bool$(isempty(parameters) ? "" : " where {$(join(parameters, ", "))}")\n return $question\nend\n"
            messages = unique(message for (_, _, message) in find_errors(ask_about(start * text)))
            if is_known && is_hash && !has_hash
                @test startswith(only(messages), "there is no method hash(Mark{")
            else
                @test (arguments, question, messages) == (arguments, question, [])
                accepted *= text
                # Without an own `hash`, the run stops for a struct with its own equality, where Julia gives the hash of `objectid`.
                append!(calls, [(name, value) for value in values if has_hash || !is_hash || !occursin("Mark", value)])
            end
        end
        text = start * accepted * join("function run_$number(text::String)::String\n return string($name($value))\nend\n" for (number, (name, value)) in enumerate(calls))
        differences = find_differences(text, ["run_$number" => "" for number in eachindex(calls)])
        @test [(names, calls[parse(Int, chopprefix(call, "run_"))], julia, result.text) for ((call, _), julia, result) in differences] == []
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
    # A measure and a depth count for each exact code: a call with another type starts again.
    function count_again(value::T, count::Int)::Int where {T}
        declares(ends, measure = 1)
        if count == 0
            return 1
        end
        return count_again("b", 0)
    end
    function count_parts(value::T, count::Int)::Int where {T}
        declares(ends, depth = 2)
        if count == 0
            return 1
        elseif count == 2
            return count_parts("b", 1)
        end
        return count_parts(value, count - 1)
    end
    function run_types(text::String)
        return make_number_text(count_again(1, 1) + count_parts(1, 3))
    end
    function run_depth(text::String)
        return make_number_text(count_parts(1, 4))
    end
    """

@testset "the conditions and the declarations of a method with type parameters" begin
    runs = ["run_good" => "abc", "run_reads" => "", "run_writes" => "", "run_empty" => "", "run_full" => "", "run_many" => "", "run_result" => "abc", "run_reads" => "a", "run_writes" => "a",
            "run_measure" => "", "run_types" => "", "run_depth" => ""]
    program = compile_program(CONDITION_PROGRAM; safety_level = 2)
    @test [result.text for result in run_calls(program, runs)] ==
          ["abc b 9 abc 1", "1", "4", "the caller broke `length(queue.values) > 0` of `take!(Queue{T}) with T = String`",
           "the caller broke `length(queue.values) + count <= queue.size` of `put!(Queue{T}, T, Int) with T = Int`",
           "`put!(Queue{T}, T, Int) with T = Int` broke its `length(result) <= 3`, with result = [1, 2, 3, 3]",
           "`get_last(Vector{T}, Int) with T = String` broke its `length(values) == index`, with result = \"abc\"",
           "`read_all(String, Vector{String}, T) with T = Float64` declares `reads_only`, and its run changed the argument `values`",
           "`change_one!(String, Vector{String}, Vector{T}) with T = Int` declares `writes`, and its run changed the argument `values` at a place that the declaration does not name",
           "`count_down(Vector{T}, Int) with T = Int` declares `ends`, and its measure is not smaller than the measure of the call of " *
           "`count_down(Vector{T}, Int) with T = Int` that it runs in", "2",
           "`count_parts(T, Int) with T = Int` declares `ends`, and more calls of it than its depth `2` wait inside each other"]
    # Stock Julia names the method without the types.
    differences = find_differences(program, CONDITION_PROGRAM, runs)
    @test length(differences) == 8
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
    function run_given(text::String)
        return make_number_text(count_all([1.5], 2) + count_more([1.5], 3, scale = 100))
    end
    """

@testset "a default value that no method takes for the type of the call" begin
    program = compile_program(DEFAULT_PROGRAM)
    runs = ["run_right" => "abc", "run_stop" => "abc", "run_scaled" => "abc", "run_given" => "abc"]
    no_method = "there is no measure(Float64); measure exists as measure(String)"
    @test [(result.text, result.exception) for result in run_calls(program, runs)] == [("404", ""), (no_method, "MethodError"), (no_method, "MethodError"), ("403", "")]
    # Stock Julia throws the same exception. Its text does not name the methods that exist.
    @test [(call.first, julia[3]) for (call, julia, _) in find_differences(program, DEFAULT_PROGRAM, runs)] == [("run_stop", "MethodError"), ("run_scaled", "MethodError")]
end

# The error stands at the exact code that breaks the word. The default value counts for a call that leaves the argument out, also when `S` then has no type.
@testset "a method with type parameters keeps the words of the set of its function" begin
    head = "keeps(measure, reads_only)\nfunction change!(values::Vector{Int})::Int\n push!(values, 1)\n return 1\nend\nfunction change!(values::Vector{String})::Int\n return 2\nend\n"
    use(value) = "function use()\n return measure([$value])\nend\n"
    good = "function measure(value::Bool)\n return 1\nend\n"
    direct = "function measure(values::Vector{T}) where {T}\n return change!(values)\nend\n"
    by_default = "function measure(values::Vector{T}, count::S = change!(values)) where {T, S}\n return length(values)\nend\n"
    by_keyword = "function measure(values::Vector{T}; count::Int = change!(values)) where {T}\n return length(values)\nend\n"
    function find_messages(text, slot)
        program = ask_about(text)
        @test find_errors(program) == []
        return Giulia.Compiler.read_function_answer(program, get_answer(program, Giulia.Compiler.ASK_FUNCTION, slot)).error_messages
    end
    for (text, part, types, place) in ((direct, "Vector", "", ""), (by_default, "Vector, Any", ", Int", "in the default value of `count`, "),
                                       (by_keyword, "Vector; count::Int", "", "in the default value of `count`, "))
        @test find_messages(head * good * text * use("\"x\""), "measure($part) where {String$types}") == []
        @test find_messages(head * good * text * use("1"), "measure($part) where {Int$types}") ==
              ["`measure($(first(split(part, ';'))))` keeps `reads_only`, which the function `measure` keeps, and $(place)this call can change values: in change!(Vector{Int}), `push!` changes a value"]
    end
end
