# The functions that find the fields of a struct by their names: `getfield`, `setfield!`, `isdefined`, `hasfield`, `fieldtype`, `fieldnames` and `fieldcount`. Each
# run is compared with stock Julia, with a symbol in the text and with a name that is a value, for a struct that the compiler knows and for one that only the
# run knows.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText", "OpenStep")

const FIELD_NAME_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
        text::String
    end
    mutable struct Sheet <: Item
        size::Int
        label::Union{Nothing,Label}
        shape::Item
        note
        pair::Tuple{Any,Int}
        rate::Float64
    end
    struct Point
        x::Int
        y::Int
    end
    mutable struct Counter
        first::Int
        second::Int
    end
    struct Empty <: Item
    end
    struct Holder
        items::Vector{Int}
        item::Item
        any
        type::DataType
        name::Symbol
    end
    function make_label()
        return Label(3, "three")
    end
    function make_sheet()
        return Sheet(4, nothing, make_label(), 5, ("a", 6), 0.5)
    end
    # The text of a value of the program.
    function tell(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Symbol
            return string(":", value)
        elseif value isa Bool
            return string(value)
        elseif value isa Float64
            return string(value)
        elseif value === nothing
            return "nothing"
        elseif value isa Label
            return string("Label ", value.size, value.text)
        elseif value isa Sheet
            return string("Sheet ", value.size)
        elseif value isa Tuple{String,Int}
            return string("pair ", value[1], value[2])
        elseif value isa Vector{Int}
            return string("array ", length(value))
        end
        return "another value"
    end
    # A type of the program has a name of its own in the text of Julia, so a test compares it with the types that it can be.
    function show_type(type::DataType)::String
        if type === Int
            return "Int"
        elseif type === String
            return "String"
        elseif type === Item
            return "Item"
        elseif type === Label
            return "Label"
        elseif type === Any
            return "Any"
        elseif type === Vector{Int}
            return "Vector{Int}"
        elseif type === DataType
            return "DataType"
        elseif type === Symbol
            return "Symbol"
        elseif type === Float64
            return "Float64"
        elseif type === Tuple{Any,Int}
            return "Tuple{Any,Int}"
        end
        return "another type"
    end
    function describe(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.type === Label, exception.type === Sheet, exception.type === Point, " ", exception.field)
        elseif exception isa TypeError
            return string("TypeError ", exception.func)
        elseif exception isa ArgumentError
            return exception.msg
        elseif exception isa ErrorException
            return "ErrorException"
        end
        return "another exception"
    end
    @noinline function get_open(value)
        return value
    end
    """

const GETFIELD_PROGRAM = FIELD_NAME_PROGRAM * """
    @noinline function read_open(value, name::Symbol)
        return getfield(value, name)
    end
    @noinline function read_item(item::Item, name::Symbol)
        return getfield(item, name)
    end
    @noinline function read_label(label::Label, name::Symbol)
        return getfield(label, name)
    end
    @noinline function read_sheet(sheet::Sheet, name::Symbol)
        return getfield(sheet, name)
    end
    @noinline function read_point(point::Point, name::Symbol)
        return getfield(point, name)
    end
    @noinline function read_counter(counter::Counter, name::Symbol)
        return getfield(counter, name)
    end
    @noinline function read_maybe(label::Union{Nothing,Label}, name::Symbol)
        return getfield(label, name)
    end
    @noinline function read_size(value)
        return getfield(value, :size)
    end
    function run_symbols(text::String)
        label, sheet = make_label(), make_sheet()
        maybe = sheet.label
        open = get_open(label)
        sheet.label = label
        shown = string(getfield(label, :size), getfield(label, :text), getfield(sheet, :size), getfield(sheet, :rate), getfield((width = 1, height = 2), :height))
        return string(shown, tell(getfield(sheet, :note)), tell(getfield(sheet, :shape)), tell(getfield(sheet, :label)), tell(getfield(open, :size)), tell(read_size(sheet)),
                      getfield(label, :size) + getfield(getfield(sheet, :shape), :size)::Int)
    end
    function run_names(text::String)
        name = Symbol(text)
        label, sheet, point, counter = make_label(), make_sheet(), Point(7, 8), Counter(9, 10)
        shown = ""
        for value in Any[label, sheet, point, counter, Empty(), 5, "text", nothing, :size, 1.5, true]
            try
                shown = string(shown, tell(read_open(value, name)), ";")
            catch exception
                shown = string(shown, describe(exception), ";")
            end
        end
        return shown
    end
    function run_known_names(text::String)
        name = Symbol(text)
        sheet = make_sheet()
        shown = ""
        for index in 1:7
            try
                if index == 1
                    shown = string(shown, tell(read_label(make_label(), name)), ";")
                elseif index == 2
                    shown = string(shown, tell(read_sheet(sheet, name)), ";")
                elseif index == 3
                    shown = string(shown, read_point(Point(7, 8), name) + 1, ";")
                elseif index == 4
                    shown = string(shown, read_counter(Counter(9, 10), name) + 1, ";")
                elseif index == 5
                    shown = string(shown, tell(read_maybe(make_label(), name)), ";")
                elseif index == 6
                    shown = string(shown, tell(read_maybe(nothing, name)), ";")
                else
                    shown = string(shown, tell(read_item(sheet, name)), ";")
                end
            catch exception
                shown = string(shown, describe(exception), ";")
            end
        end
        return shown
    end
    # The values stay alive when only the field reaches them.
    function run_search(text::String)
        items = Any[]
        for index in 1:100
            push!(items, read_open(Holder([index, index], make_label(), "any", Int, :a), :items))
            push!(items, read_sheet(Sheet(index, nothing, Label(index, string(index)), nothing, (string(index), index), 0.5), :shape))
            push!(items, read_sheet(Sheet(index, nothing, Label(index, string(index)), nothing, (string(index), index), 0.5), :pair))
        end
        GC.gc()
        shown = ""
        for item in items
            shown = string(shown, tell(item))
        end
        return shown
    end
    function run_end(text::String)
        return tell(read_open(make_label(), Symbol(text)))
    end
    """

@testset "getfield reads the field with a name" begin
    texts = ["size", "text", "label", "note", "shape", "pair", "rate", "x", "second", "si", "", "size ", "a\nb", "größe"]
    calls = ["run_symbols" => ""; ["run_names" => text for text in texts]; ["run_known_names" => text for text in texts]; "run_search" => ""; "run_end" => "text"; "run_end" => "depth"]
    program = compile_program(GETFIELD_PROGRAM)
    @test find_differences(program, GETFIELD_PROGRAM, calls) == []
    @test only(run_calls(program, ["run_symbols" => ""])).text == "3three40.525Label 3threeLabel 3three346"
end

const SETFIELD_PROGRAM = FIELD_NAME_PROGRAM * """
    @noinline function change_open!(value, name::Symbol, new_value)
        return setfield!(value, name, new_value)
    end
    @noinline function change_sheet!(sheet::Sheet, name::Symbol, new_value)
        return setfield!(sheet, name, new_value)
    end
    @noinline function change_counter!(counter::Counter, name::Symbol, count::Int)
        return setfield!(counter, name, count)
    end
    @noinline function change_size!(value, new_value)
        return setfield!(value, :size, new_value)
    end
    @noinline function change_known_size!(sheet::Sheet, new_value)
        return setfield!(sheet, :size, new_value)
    end
    @noinline function change_label!(sheet::Sheet, new_value)
        return setfield!(sheet, :label, new_value)
    end
    @noinline function change_maybe!(sheet::Union{Nothing,Sheet}, new_value)
        return setfield!(sheet, :rate, new_value)
    end
    function show_sheet(sheet::Sheet)
        return string(sheet.size, " ", tell(sheet.label), " ", tell(sheet.shape), " ", tell(sheet.note), " ", tell(sheet.pair[1]), sheet.pair[2], " ", sheet.rate)
    end
    function run_symbols(text::String)
        sheet = make_sheet()
        shown = string(setfield!(sheet, :size, 40), tell(setfield!(sheet, :label, make_label())), tell(setfield!(sheet, :note, nothing)))
        setfield!(sheet, :shape, sheet)
        setfield!(sheet, :pair, (text, 60))
        return string(shown, setfield!(sheet, :rate, 1.5), tell(change_size!(sheet, 41)), show_sheet(sheet), sheet.shape === sheet)
    end
    function run_values(text::String)
        name = Symbol(text)
        shown = ""
        for value in Any[1, 2.5, "b", nothing, make_label(), make_sheet(), ("c", 7), (8, 9), (1, 2.5), Int32(4), :a, true]
            for index in 1:6
                sheet = make_sheet()
                try
                    if index == 1
                        shown = string(shown, tell(change_open!(sheet, name, value)))
                    elseif index == 2
                        shown = string(shown, tell(change_sheet!(sheet, name, value)))
                    elseif index == 3
                        shown = string(shown, tell(change_size!(sheet, value)))
                    elseif index == 4
                        shown = string(shown, tell(change_known_size!(sheet, value)))
                    elseif index == 5
                        shown = string(shown, tell(change_label!(sheet, value)))
                    else
                        shown = string(shown, tell(change_maybe!(sheet, value)))
                    end
                catch exception
                    shown = string(shown, describe(exception))
                end
                shown = string(shown, " ", show_sheet(sheet), ";")
            end
        end
        return shown
    end
    function run_counter(text::String)
        counter = Counter(1, 2)
        for index in 1:10
            change_counter!(counter, Symbol(text), index * index)
            change_open!(counter, :first, counter.first + index)
        end
        return string(counter.first, " ", counter.second)
    end
    # The new values stay alive when only the field reaches them.
    function run_search(text::String)
        sheets = Sheet[]
        for index in 1:50
            sheet = make_sheet()
            change_open!(sheet, :note, string("note ", index))
            change_sheet!(sheet, :pair, (string("pair ", index), index))
            change_sheet!(sheet, :shape, Label(index, string(index)))
            push!(sheets, sheet)
        end
        GC.gc()
        shown = ""
        for sheet in sheets
            shown = string(shown, show_sheet(sheet), ";")
        end
        return shown
    end
    function run_end(text::String)
        if text == "known"
            change_known_size!(make_sheet(), 2.5)
        elseif text == "open"
            change_open!(make_sheet(), :size, 2.5)
        elseif text == "union"
            change_open!(make_sheet(), :label, 2.5)
        end
        return "no end"
    end
    """

@testset "setfield! writes a value with the type of the field" begin
    calls = ["run_symbols" => "text"; ["run_values" => text for text in ("size", "label", "shape", "note", "pair", "rate", "depth")]; "run_counter" => "first"; "run_counter" => "second";
             "run_search" => ""; "run_end" => "known"; "run_end" => "open"; "run_end" => "union"]
    program = compile_program(SETFIELD_PROGRAM)
    @test find_differences(program, SETFIELD_PROGRAM, calls) == []
    @test only(run_calls(program, ["run_counter" => "second"])).text == "56 100"
end

const FIELD_QUESTION_PROGRAM = FIELD_NAME_PROGRAM * """
    @noinline function has_name(type::DataType, name::Symbol)
        return hasfield(type, name)
    end
    @noinline function has_size(type::DataType)
        return hasfield(type, :size)
    end
    @noinline function is_name_defined(value, name::Symbol)
        return isdefined(value, name)
    end
    @noinline function get_type(type::DataType, name::Symbol)
        return fieldtype(type, name)
    end
    @noinline function get_names(type::DataType)
        shown = ""
        for name in fieldnames(type)
            shown = string(shown, name, " ")
        end
        return shown
    end
    @noinline function get_value_names(value)
        shown = ""
        for name in fieldnames(typeof(value))
            if name === :text
                continue
            end
            shown = string(shown, name, isdefined(value, name), hasfield(typeof(value), name))
        end
        return shown
    end
    function show_flag(flag::Bool)
        if flag
            return "1"
        end
        return "0"
    end
    function run_has(text::String)
        name = Symbol(text)
        shown = string(show_flag(hasfield(Label, :size)), show_flag(hasfield(Label, :depth)), show_flag(hasfield(Item, :size)), show_flag(hasfield(Any, :size)), show_flag(hasfield(Int, :size)),
                       show_flag(hasfield(Vector{Int}, :size)), show_flag(hasfield(Tuple{Int,Int}, :size)), show_flag(hasfield(DataType, :name)), show_flag(hasfield(BoundsError, :i)),
                       show_flag(hasfield(MethodError, :text)), show_flag(hasfield(InexactError, :text)), show_flag(hasfield(MethodError, name)), show_flag(hasfield(InexactError, name)))
        shown = string(shown, show_flag(hasfield(Label, name)), show_flag(hasfield(Item, name)), show_flag(hasfield(Vector{Int}, name)), show_flag(hasfield(typeof(make_sheet()), name)),
                       show_flag(hasfield(typeof((width = 1, size = 2)), :size)), show_flag(hasfield(typeof((width = 1, size = 2)), name)), show_flag(hasfield(typeof(make_label()), :text)))
        for type in DataType[Label, Sheet, Point, Counter, Empty, Item, Any, Int, String, Vector{Int}, Vector{Item}, Tuple{Int,Int}, DataType, Symbol, Nothing, BoundsError, FieldError, MethodError, InexactError,
                             @NamedTuple{size::Int, x::Int}]
            shown = string(shown, show_flag(has_name(type, name)), show_flag(has_size(type)))
        end
        return shown
    end
    function run_defined(text::String)
        name = Symbol(text)
        label, sheet, point = make_label(), make_sheet(), Point(1, 2)
        shown = string(show_flag(isdefined(label, :size)), show_flag(isdefined(label, :depth)), show_flag(isdefined(sheet, name)), show_flag(isdefined(5, :size)), show_flag(isdefined(5, name)),
                       show_flag(isdefined((size = 1, b = "a"), :size)), show_flag(isdefined((size = 1, b = "a"), name)), show_flag(isdefined(sheet.label, :size)), show_flag(isdefined(sheet.label, name)))
        for value in Any[label, sheet, point, Empty(), 5, "text", nothing, [1], 'a', :size, Int, DivideError()]
            shown = string(shown, show_flag(is_name_defined(value, name)), show_flag(isdefined(value, :size)))
        end
        return shown
    end
    function run_types(text::String)
        name = Symbol(text)
        shown = string(show_type(fieldtype(Label, :size)), show_type(fieldtype(Sheet, :shape)), show_type(fieldtype(Sheet, :note)), show_type(fieldtype(typeof(make_sheet()), :pair)),
                       show_type(fieldtype(@NamedTuple{a::Int, b::String}, :b)))
        for type in DataType[Label, Point, Holder, Item, Int, Empty]
            try
                shown = string(shown, show_type(get_type(type, name)), ";")
            catch exception
                shown = string(shown, describe(exception), ";")
            end
        end
        return shown
    end
    function run_names(text::String)
        shown = ""
        for name in fieldnames(Sheet)
            shown = string(shown, name, " ")
        end
        names = fieldnames(Label)
        shown = string(shown, names[1], names[2], names === (:size, :text), length(names), fieldnames(Empty) === (), fieldnames(Int) === (), fieldnames(@NamedTuple{a::Int}) === (:a,))
        for type in DataType[Label, Sheet, Point, Counter, Empty, Holder, Int, String, Symbol, Nothing, @NamedTuple{a::Int, b::Int}]
            shown = string(shown, get_names(type), fieldcount(type), ";")
        end
        for type in DataType[Item, Any, Integer]
            try
                shown = string(shown, get_names(type))
            catch exception
                shown = string(shown, describe(exception))
            end
            try
                shown = string(shown, fieldcount(type))
            catch exception
                shown = string(shown, describe(exception))
            end
        end
        shown = string(shown, fieldcount(Label), fieldcount(typeof(make_sheet())), fieldcount(Vector{Int}), fieldcount(Tuple{Int,Int,Int}), fieldcount(typeof(get_open([1]))), fieldcount(BoundsError),
                       fieldcount(MethodError), fieldcount(InexactError), count_names(MethodError), count_names(InexactError), count_names(Label))
        for value in Any[make_label(), make_sheet(), Point(1, 2), Empty(), 5, "text"]
            shown = string(shown, get_value_names(value), ";")
        end
        return shown
    end
    @noinline function count_names(type::DataType)
        return fieldcount(type)
    end
    # `==` and `hash` of two values, as the editor writes them with these functions.
    @noinline function are_equal(value, other)::Bool
        if typeof(value) !== typeof(other)
            return false
        elseif fieldcount(typeof(value)) == 0
            return value === other
        end
        for name in fieldnames(typeof(value))
            if !are_equal(getfield(value, name), getfield(other, name))
                return false
            end
        end
        return true
    end
    function run_compared(text::String)
        first, second = Any[Counter(1, 2), make_label(), Point(1, 2)], Any[Counter(1, 2), make_label(), Point(1, 3)]
        shown = ""
        for index in 1:3
            shown = string(shown, are_equal(first[index], second[index]))
        end
        return shown
    end
    function run_end(text::String)
        if text == "names"
            return get_names(Item)
        elseif text == "type"
            return show_type(get_type(Label, :depth))
        end
        return "no end"
    end
    """

@testset "the functions that ask for the fields of a type" begin
    texts = ["size", "text", "x", "a", "b", "item", "items", "any", "type", "name", "depth", "", "i", "args", "width"]
    calls = [[call => text for call in ("run_has", "run_defined", "run_types") for text in texts]; "run_names" => ""; "run_compared" => ""; "run_end" => "names"; "run_end" => "type"]
    program = compile_program(FIELD_QUESTION_PROGRAM)
    @test find_differences(program, FIELD_QUESTION_PROGRAM, calls) == []
    @test only(run_calls(program, ["run_compared" => ""])).text == "truetruefalse"
end

# A struct with type parameters, and methods with type parameters: each exact code of a method knows the fields of its types.
const TYPE_PARAMETER_FIELD_PROGRAM = FIELD_NAME_PROGRAM * """
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    function get_size(x::T) where {T}
        return getfield(x, :size)
    end
    function get_value(box::Box{T}) where {T}
        return getfield(box, :value)
    end
    function get_field(x::T, name::Symbol) where {T}
        return getfield(x, name)
    end
    function set_value!(slot::Slot{T}, value::T) where {T}
        setfield!(slot, :count, getfield(slot, :count) + 1)
        return setfield!(slot, :value, value)
    end
    function set_field!(x::T, name::Symbol, value) where {T}
        return setfield!(x, name, value)
    end
    function show_facts(x::T, name::Symbol) where {T}
        text = string(fieldcount(T), hasfield(T, name), hasfield(T, :value), isdefined(x, name), isdefined(x, :value))
        for field in fieldnames(T)
            text = string(text, " ", field, isdefined(x, field))
        end
        return text
    end
    function get_type(x::Slot{T}) where {T}
        return fieldtype(Slot{T}, :value)
    end
    function run_symbols(text::String)
        slot = Slot("a", 1)
        shown = string(get_value(Box(5)) + 1, get_value(Box("b")), get_value(Box(Box(7))).value, get_size(make_label()), get_size(make_sheet()))
        return string(shown, set_value!(slot, "c"), slot.value, slot.count, get_type(Slot(1, 2)) === Int, get_type(slot) === String)
    end
    function run_facts(text::String)
        name = Symbol(text)
        shown = string(isdefined(Box(5), :value), isdefined(Box(5), :size), isdefined(Slot("a", 1), name), hasfield(Box{Int}, :value), hasfield(Slot{String}, name))
        return string(shown, show_facts(Box(5), name), " ", show_facts(Slot("a", 1), name), " ", show_facts(make_label(), name), " ", show_facts(make_sheet(), name))
    end
    function run_names(text::String)
        name = Symbol(text)
        slot = Slot(3, 4)
        shown = string(tell(get_field(slot, name)), tell(get_field(Slot("a", 1), name)))
        return string(shown, tell(set_field!(slot, name, 8)), tell(get_field(slot, name)))
    end
    function run_box(text::String)
        return tell(get_field(Box(text), Symbol(text)))
    end
    function run_missing(text::String)
        try
            return string("no end", get_size(Box(5)))
        catch exception
            return string("a catch ", exception isa FieldError)
        end
    end
    """

@testset "the functions find the fields of a struct with type parameters, also in a method with type parameters" begin
    calls = ["run_symbols" => ""; [call => text for call in ("run_facts", "run_names", "run_box") for text in ("value", "count", "size", "")]; "run_missing" => ""]
    program = compile_program(TYPE_PARAMETER_FIELD_PROGRAM)
    @test find_differences(program, TYPE_PARAMETER_FIELD_PROGRAM, calls) == []
    @test [result.text for result in run_calls(program, ["run_symbols" => "", "run_missing" => ""])] == ["6b734cc2truetrue", "a catch true"]
end

# The same functions with a type parameter whose type only the run knows. `hide` gives a value of an open type, so a call of a method with its value runs the general code.
const RUN_PARAMETER_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        size::Int
        title::String
    end
    mutable struct Cell <: Item
        value::String
        function Cell()
            return new()
        end
    end
    struct Pack{T}
        parts::T
        count::Int
    end
    struct Two{S,T<:Item}
        first::S
        second::Vector{T}
    end
    function hide(value)::Any
        return value
    end
    function count_fields(value::T) where {T}
        return fieldcount(T)
    end
    function get_names(value::T) where {T}
        return fieldnames(T)
    end
    function has_size(value::T)::Bool where {T}
        return hasfield(T, :size)
    end
    function has_name(value::T, name::Symbol) where {T}
        return hasfield(T, name)
    end
    function get_type(value::T, name::Symbol) where {T}
        return fieldtype(T, name)
    end
    function get_first_type(value::T) where {T}
        return fieldtype(T, fieldnames(T)[1]::Symbol)
    end
    function get_size_type(value::T) where {T}
        return fieldtype(T, :size)
    end
    function show_fields(value::T)::String where {T}
        shown = string(fieldcount(T), ": ")
        for name in fieldnames(T)
            shown = string(shown, name, "=", getfield(value, name), " ", fieldtype(T, name), hasfield(T, name), "; ")
        end
        return shown
    end
    function show_names(value::T)::String where {T}
        shown = ""
        names = fieldnames(T)
        for name in hide(names)
            shown = string(shown, name, isdefined(value, name), ";")
        end
        return shown
    end
    function count_pack(value::T)::Int where {T}
        return fieldcount(Pack{T}) + length(fieldnames(Pack{T}))
    end
    function get_pack_type(value::T, name::Symbol) where {T}
        return fieldtype(Pack{T}, name)
    end
    function count_part(list::Vector{T}) where {T}
        return fieldcount(T)
    end
    function get_part_names(pack::Pack{T}) where {T}
        return fieldnames(T)
    end
    function get_item_names(item::T) where {T<:Item}
        return fieldnames(T)
    end
    function count_of(::Type{T}) where {T}
        return fieldcount(T)
    end
    function get_names_of(::Type{T}) where {T}
        return fieldnames(T)
    end
    function get_type_of(::Type{T}, name::Symbol) where {T}
        return fieldtype(T, name)
    end
    function has_name_of(::Type{T}, name::Symbol) where {T}
        return hasfield(T, name)
    end
    function show_copy(value::T, field::Symbol, new_value) where {T}
        if !hasfield(T, field)
            return "no field"
        end
        shown = ""
        for name in fieldnames(T)
            if name == field
                shown = string(shown, new_value, ",")
            else
                shown = string(shown, getfield(value, name), ",")
            end
        end
        return shown
    end
    function ask_closures(value::T) where {T}
        ask = (name::Symbol) -> hasfield(T, name)
        return string(ask(:size), ask(:parts))
    end
    function describe(compute)::String
        try
            return string(compute())
        catch exception
            if exception isa ArgumentError
                return string("ArgumentError ", exception.msg)
            elseif exception isa FieldError
                return string("FieldError ", exception.type, exception.field)
            end
            return "another"
        end
    end
    """

const RUN_PARAMETER_CALLS = [
    ["$name(hide($value))" for name in ("count_fields", "get_names", "has_size", "count_pack", "show_names") for value in
     ("Label(1, \"a\")", "Cell()", "Pack(1, 2)", "Pack(\"a\", 2)", "Pack((1, 2), 3)", "(a = 1, b = \"c\")", "(;)", "Two(1, [Label(1, \"a\")])", "Two{Any,Label}(1, Label[])", "(1, 2)", "()",
      "(1, \"a\", :b)", "((1, 2), hide(3))")]...,
    ["$name($value)" for value in ("Label(1, \"a\")", "Pack((1, 2), 3)", "(a = 1, b = \"c\")", "Two{Any,Label}(1, Label[])") for name in ("show_fields", "get_first_type")]...,
    ["$name(hide($value))" for value in ("Label(1, \"a\")", "Pack((1, 2), 3)", "(a = 1, b = \"c\")", "Two{Any,Label}(1, Label[])") for name in ("show_fields", "get_first_type", "ask_closures")]...,
    ["count_part(hide([$value]))" for value in ("Label(1, \"a\")", "Pack(1, 2)", "(1, 2)", "(1, \"a\")")]...,
    ["get_part_names(hide(Pack($value, 1)))" for value in ("Label(1, \"a\")", "Pack(1, 2)", "(1, 2)", "(a = 1,)", "()")]...,
    ["$name(hide($type))" for type in ("Label", "Cell", "Pack{Int}", "Pack", "Tuple{Int,Int}", "Tuple{}", "Tuple", "Item", "Any", "Int", "@NamedTuple{a::Int}") for name in ("count_of", "get_names_of")]...,
    "count_of(hide(Union{Int,Label}))",
    ["has_name(hide(Pack(1, 2)), :$name)" for name in ("parts", "size")]..., ["has_name_of(hide($type), :parts)" for type in ("Pack", "Pack{Int}", "Item", "Tuple{Int,Int}")]...,
    ["get_type_of(hide(Pack), :$name)" for name in ("parts", "count")]..., "get_type_of(hide(Pack{Int}), :size)", ["get_type(hide(Label(1, \"a\")), :$name)" for name in ("title", "depth")]...,
    "get_type(hide(Pack((1, 2), 3)), :parts)", "get_type(hide(Two{Any,Label}(1, Label[])), :second)", "get_size_type(hide(Label(1, \"a\")))", "get_size_type(hide(Pack(1, 2)))",
    "get_pack_type(hide((1, 2)), :parts)", "get_pack_type(hide(Label(1, \"a\")), :count)", "get_pack_type(hide(1), :size)", "get_item_names(hide(Label(1, \"a\")))", "get_item_names(hide(Cell()))",
    "show_copy(hide(Label(1, \"a\")), :size, 5)", "show_copy(hide(Label(1, \"a\")), :depth, 5)", "show_copy(hide(Pack((1, 2), 3)), :parts, \"b\")",
    "count_fields((1, hide(2)))", "get_names((1, hide(2)))", "count_pack((1, hide(2)))"]

@testset "the functions take a type parameter whose type only the run knows" begin
    text, runs = make_call_program(RUN_PARAMETER_PROGRAM, ["describe(() -> $call)" for call in RUN_PARAMETER_CALLS])
    @test find_errors(ask_about(text)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test [RUN_PARAMETER_CALLS[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; settings...)] == []
    end
    # The symbol in the text holds the field `parts` of `Pack`, and the run process finds a field only by its name.
    program = RUN_PARAMETER_PROGRAM * """
        function get_parts_type(value::T) where {T}
            return fieldtype(Pack{T}, :parts)
        end
        function run_parts(text::String)
            return string(get_parts_type(1), get_parts_type(hide(text)))
        end
        """
    result = only(run_calls(compile_program(program), ["run_parts" => "a"]))
    @test (result.outcome, startswith(result.text, "the type T in a call that selects its method in the run is not in the language yet")) == (Giulia.stopped, true)
end

# What the checker says about the body of a method with the arguments `box::Box{T}`, `slot::Slot{T}`, `x::T` and `name::Symbol` for each type `T`.
const TYPE_PARAMETER_BODIES = [
    "return getfield(box, :size)" => ["Box{T} has no field size"],
    "return getfield(slot, :size)" => ["Slot{T} has no field size"],
    "setfield!(box, :value, x)\nreturn 0" => ["Box{T} is no `mutable struct`, so its fields can not change"],
    "setfield!(slot, :size, x)\nreturn 0" => ["Slot{T} has no field size"],
    "return fieldcount(name)" => ["`fieldcount` needs a type, name gives Symbol"],
    "return getfield(slot, name) + getfield(box, :value) + getfield(x, :size) + getfield(x, name)" => String[],
    "setfield!(slot, :value, 5)\nsetfield!(slot, name, x)\nsetfield!(x, :value, box)\nreturn 0" => String[],
    "return (fieldnames(T)[1], fieldtype(T, name), fieldcount(typeof(slot)), hasfield(T, :size), isdefined(x, :size), isdefined(slot, name))" => String[]]

@testset "the check of a method with type parameters finds what is wrong for each type" begin
    check(body) = [Compiler.show_function_types(message) for (_, _, message) in
                   find_errors(ask_about("$(TYPE_PARAMETER_FIELD_PROGRAM)function f(box::Box{T}, slot::Slot{T}, x::T, name::Symbol) where {T}\n$body\nend\n"))]
    @test [body => found for (body, expected) in TYPE_PARAMETER_BODIES for found in [check(body)] if found != expected] == []
end

# Julia does what this program asks for, and the language does not have it. No `catch` takes such an end.
const FIELD_LIMIT_PROGRAM = FIELD_NAME_PROGRAM * """
    struct Kind
        type::Type
    end
    @noinline function change_maybe!(sheet::Union{Nothing,Sheet}, new_value)
        return setfield!(sheet, :rate, new_value)
    end
    function use_field(text::String)
        name = Symbol("size")
        if text == "read"
            return tell(getfield(get_open([1]), name))
        elseif text == "write"
            return tell(setfield!(get_open(make_label()), name, 5))
        elseif text == "number"
            return tell(setfield!(get_open(5), :size, 5))
        elseif text == "nothing"
            return tell(change_maybe!(nothing, 1.5))
        elseif text == "tuple"
            return tell(getfield(get_open((1, 2)), name))
        elseif text == "names"
            return string(length(fieldnames(typeof(get_open([1])))))
        elseif text == "exception"
            return show_type(fieldtype(typeof(get_open(ArgumentError("a"))), :msg))
        elseif text == "type"
            return show_type(fieldtype(typeof(get_open(Kind(Int))), :type))
        elseif text == "task"
            return tell(hasfield(typeof(get_open(current_task())), :state))
        elseif text == "result"
            return tell(getfield(get_open(current_task()), :result))
        end
        return "no end"
    end
    function run_field(text::String)
        try
            return use_field(text)
        catch exception
            return "a catch"
        end
    end
    """

@testset "the functions end the run for a field that the language does not have" begin
    task_text = "the language does not find the fields of Task by their names, because Julia has other fields there"
    ends = ["read" => "the language does not have the field size of Vector{Int64}", "write" => "Label is no `mutable struct`, so `setfield!` can not change its fields",
            "number" => "Int64 is no `mutable struct`, so `setfield!` can not change its fields",
            "nothing" => "Nothing is no `mutable struct`, so `setfield!` can not change its fields",
            "names" => "the language does not have all fields of Vector{Int64}",
            "exception" => "the field msg of ArgumentError can have another type in Julia, so `fieldtype` does not give it",
            "type" => "the field type of Kind has the type `Type`, which is no value in the language", "task" => task_text, "result" => task_text]
    program = compile_program(FIELD_LIMIT_PROGRAM)
    results = run_calls(program, ["run_field" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test find_differences(program, FIELD_LIMIT_PROGRAM, ["run_field" => "tuple"]) == []
    @test all(result -> result.outcome == Giulia.stopped, results)
end

"The errors of the checker about the body of a function with the arguments `label::Label`, `sheet::Sheet`, `item::Item`, `value`, `name::Symbol` and `type::DataType`, or its result type."
function check_body(body::String)
    program = ask_about("$(FIELD_NAME_PROGRAM)function f(label::Label, sheet::Sheet, item::Item, value, name::Symbol, type::DataType)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [Compiler.show_function_types(message) for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Label, Sheet, Item, Any, Symbol, DataType)"))
    return program.names.texts[answer.result_type]
end

const GOOD_BODIES = [
    "return getfield(label, :size)" => "Int",
    "return getfield(sheet, :label)" => "Union{Nothing,Label}",
    "return getfield(item, :size)" => "Int",
    "return getfield(value, :size)" => "Int",
    "return getfield(label, name)" => "Any",
    "return getfield(label, value)" => "Any",
    "return getfield(value, value)" => "Any",
    "return getfield(Point(1, 2), value)" => "Int",
    "return getfield(label, 1)" => "Int",
    "return getfield(sheet, 2)" => "Union{Nothing,Label}",
    "return getfield(value, 1)" => "Any",
    "return getfield(label, fieldcount(type))" => "Any",
    "return getfield(Point(1, 2), fieldcount(type))" => "Int",
    "return getfield((1, \"a\"), 2)" => "String",
    "return getfield((1, 2), fieldcount(type))" => "Int",
    "return isdefined(label, 3)" => "Bool",
    "return isdefined(value, fieldcount(type))" => "Bool",
    "return getfield(Point(1, 2), name)" => "Int",
    "return getfield(value, name)" => "Any",
    "return setfield!(sheet, :size, 5)" => "Int",
    "return setfield!(sheet, :label, label)" => "Label",
    "return setfield!(sheet, name, 1.5)" => "Float64",
    "return setfield!(value, name, label)" => "Label",
    "return isdefined(label, :depth)" => "Bool",
    "return hasfield(typeof(value), :depth)" => "Bool",
    "return fieldtype(Label, :size)" => "DataType",
    "return fieldtype(type, :size)" => "Type",
    "return fieldcount(type)" => "Int",
    "return fieldnames(Label)" => "Tuple{Symbol,Symbol}",
    "return fieldnames(typeof(sheet))" => "Tuple{Symbol,Symbol,Symbol,Symbol,Symbol,Symbol}",
    "return fieldnames(typeof(value))" => "Tuple{Vararg{Union{Int,Symbol}}}",
    "return fieldnames(type)" => "Tuple{Vararg{Union{Int,Symbol}}}",
    "return fieldnames(value)" => "Tuple{Vararg{Union{Int,Symbol}}}",
    "return propertynames(value)" => "Any",
    "for field in fieldnames(typeof(value))\nreturn field\nend\nreturn :a" => "Union{Int,Symbol}",
    "return fieldtype(Label, 1)" => "Type",
    "return fieldtype(type, 1)" => "Type",
    "return fieldtype(Label, value)" => "Type",
    "return fieldtype(Tuple{Int,Int}, value)" => "Type",
    "return hasfield(Label, value)" => "Bool",
    "return hasproperty(label, value)" => "Bool",
    "return getproperty(label, value)" => "Any",
    "return getproperty((1, \"a\"), 2)" => "String",
    "return getproperty((1, 2), fieldcount(type))" => "Int",
    "return setproperty!(sheet, value, 5)" => "Any",
    "return setfield!(sheet, value, 5)" => "Int",
    "return fieldnames(Tuple{Int,String})" => "Tuple{Int,Int}",
    "return fieldnames(Tuple{})" => "Tuple{}",
    "return fieldnames(typeof((1, value)))" => "Tuple{Int,Int}",
    "return isdefined(label, value)" => "Bool",
    "return isdefined(value, value)" => "Bool"]

const WRONG_BODIES = [
    "return getfield(label, :depth)" => ["Label has no field depth"],
    "return getfield(5, name)" => ["Int has no field"],
    "return getfield(5, :size)" => ["Int has no field size"],
    "return getfield(5, value)" => ["Int has no field"],
    "return getfield(label, sheet.label)" => ["the name of a field needs a value of an exact type, the value gives Union{Nothing,Label}; test it with `isa` first"],
    "return getproperty(label, sheet.label)" => ["the name of a field needs a value of an exact type, the value gives Union{Nothing,Label}; test it with `isa` first"],
    "return getproperty(label, 1)" => ["`getproperty` finds a field by its name; write the part with a number as `size[1]`, and the field as `getfield(x, 1)`"],
    "return getfield(label, 3)" => ["Label has no field 3"],
    "return getfield(label, 0)" => ["Label has no field 0"],
    "return getfield(5, 1)" => ["Int has no field 1"],
    "return getfield(5, fieldcount(type))" => ["Int has no field"],
    "return getfield((1, 2), 3)" => ["the value gives Tuple{Int,Int}, which has no part 3"],
    "return getfield([1], 1)" => ["the language does not have the fields of Vector{Int}"],
    "return getfield(current_task(), 1)" => ["`getfield` takes no Task, because Julia has other fields there than the language; write the field as `value.name`"],
    "return getfield(label, 1.0)" => ["the name of a field needs Symbol, the value gives Float64"],
    "setfield!(sheet, 1, 5)\nreturn 0" => ["`setfield!` finds a field by its name; only `getfield`, `isdefined` and `fieldtype` find it by its number"],
    "return hasfield(Label, 1)" => ["`hasfield` finds a field by its name; only `getfield`, `isdefined` and `fieldtype` find it by its number"],
    "return fieldtype(Label, 3)" => ["Label has no field 3"],
    "return fieldtype(Tuple{Int,Int}, 0)" => ["Tuple{Int,Int} has no field 0"],
    "return fieldtype(Tuple{Int,Int}, name)" => ["the parts of Tuple{Int,Int} have numbers and no names"],
    "return getfield((1, 2), name)" => ["`getfield` needs a value whose fields have names, the value gives Tuple{Int,Int}; write a part as `pair[1]`"],
    "return getfield(label, \"size\")" => ["the name of a field needs Symbol, the value gives String"],
    "return getfield(current_task(), :state)" => ["`getfield` takes no Task, because Julia has other fields there than the language; write the field as `value.name`"],
    "setfield!(label, :size, 5)\nreturn 0" => ["Label is no `mutable struct`, so its fields can not change"],
    "setfield!(label, name, 5)\nreturn 0" => ["Label is no `mutable struct`, so its fields can not change"],
    "setfield!(sheet, :size, 5.0)\nreturn 0" => ["the field size is Int, the value gives Float64; `setfield!` changes no value into the type of the field"],
    "setfield!(sheet, :depth, 5.0)\nreturn 0" => ["Sheet has no field depth"],
    "setfield!((a = 1,), :a, 5)\nreturn 0" => ["the parts of a tuple can not change; make a new tuple"],
    "return hasfield(label, :size)" => ["`hasfield` needs a type, label gives Label"],
    "return fieldtype(Label, :depth)" => ["Label has no field depth"],
    "return fieldtype(BoundsError, :a)" => ["the fields of BoundsError can have other types in Julia"],
    "return fieldcount(Item)" => ["`fieldcount` needs the type of a struct, Item does not have a definite number of fields"],
    "return fieldnames(Vector{Int})" => ["the language does not have the fields of Vector{Int}"],
    "return fieldtype(Tuple{Int,Int}, :a)" => ["the parts of Tuple{Int,Int} have numbers and no names"],
    "return hasfield(Label, sheet.label)" => ["the name of a field needs a value of an exact type, the value gives Union{Nothing,Label}; test it with `isa` first"],
    "return isdefined(label, sheet.label)" => ["the name of a field needs a value of an exact type, the value gives Union{Nothing,Label}; test it with `isa` first"],
    "return fieldnames(Task)" => ["`fieldnames` takes no Task, because Julia has other fields there than the language"],
    "return hasfield(IOBuffer, :data)" => ["`hasfield` takes no IOBuffer, because Julia has other fields there than the language"],
    "return getfield(IOBuffer(), :data)" => ["`getfield` takes no IOBuffer, because Julia has other fields there than the language"]]

# The reader counts the values of a call.
const WRONG_COUNTS = [
    "return hasfield(Label)" => "`hasfield(Label)`: `hasfield` needs 2 values",
    "return setfield!(sheet, :size)" => "`setfield!(sheet, :size)`: `setfield!` needs 3 values",
    "return fieldcount(Label, :size)" => "`fieldcount(Label, :size)`: `fieldcount` needs 1 values"]

@testset "the checker of the functions that find fields" begin
    @test [body => found for (body, expected) in GOOD_BODIES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in WRONG_BODIES for found in [check_body(body)] if found != expected] == []
    read_errors(body) = Compiler.read_definitions("function f(sheet)\n$body\nend\n", Compiler.make_program().names).error_messages
    @test [body => found for (body, expected) in WRONG_COUNTS for found in [read_errors(body)] if found != [expected]] == []
end

# The use that breaks the fact "exact types", for each body with one. The other bodies have exact types.
const OPEN_BODIES = [
    "return getfield(label, name)" => "field ()",
    "return getfield(value, name)" => "field ()",
    "return getfield(item, :size)" => "field size",
    "return getfield((a = 1, b = 2), name)" => "getfield",
    "return getfield(label, label.size)" => "field ()",
    "return getfield(value, 1)" => "field ()",
    "return isdefined(value, 1)" => "field ()",
    "return setfield!(sheet, name, 1.5)" => "field ()",
    "return setfield!(value, :size, 5)" => "field size",
    "return isdefined(label, name)" => "field ()",
    "return isdefined(label, value)" => "field ()",
    "return isdefined(value, value)" => "field ()",
    "return isdefined(value, :size)" => "field size",
    "return hasfield(Label, name)" => "field ()",
    "return hasfield(typeof(value), :depth)" => "typeof",
    "return hasfield(type, :depth)" => "field depth",
    "return fieldtype(Label, name)" => "field ()",
    "return fieldtype(type, :size)" => "field size",
    "return fieldcount(type)" => "fieldcount",
    "return fieldnames(type)" => "fieldnames",
    "return fieldnames(typeof(value))" => "typeof",
    "count = 0\nfor field in fieldnames(type)\ncount = count + 1\nend\nreturn count" => "fieldnames"]
const EXACT_BODIES = [
    "return getfield(label, 1)", "return getfield((1, 2), label.size)", "return isdefined(label, label.size)", "return isdefined(sheet, 2)",
    "return getfield(label, :size)", "return setfield!(sheet, :size, 5)", "return isdefined(label, :depth)", "return hasfield(Label, :size)", "return fieldtype(Label, :size)",
    "return fieldcount(Label)", "return fieldnames(Label)", "return fieldnames(Empty)", "return fieldnames(Tuple{Int,Int})", "return fieldnames(typeof(sheet))",
    "count = 0\nfor field in fieldnames(Label)\ncount = count + 1\nend\nreturn count"]

# The use that breaks the fact in the function with a body, or "", and whether the machine code agrees with it.
function find_open_use(body::String)
    slot = "f(Label, Sheet, Item, Any, Symbol, DataType)"
    program = ask_about("$(FIELD_NAME_PROGRAM)function f(label::Label, sheet::Sheet, item::Item, value, name::Symbol, type::DataType)\n$body\nend\n")
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    is_right = isempty(find_errors(program)) && check_exact_types(program, slot)[2]
    summary.values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES && return "", is_right
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
    return program.names.texts[cause.name], is_right && cause.kind == Compiler.STEP_OPEN_USE
end

@testset "a function has exact types unless the run finds a field or a type, and its machine code agrees" begin
    @test [body => found for (body, use) in [OPEN_BODIES; EXACT_BODIES .=> ""] for found in [find_open_use(body)] if found != (use, true)] == []
end

const FIELD_WRITE_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Sheet
        pair::Tuple{Any,Int}
    end
    mutable struct Deep
        pair::Tuple{Int,Tuple{Int,Any}}
    end
    mutable struct Card
        pair::String
        size::Tuple{Int,Int}
    end
    """

# Writes of a field that only the run finds: the arguments of the method, the write, the values of a call, and what makes a value, or "" when the method makes none.
# A part of a tuple gets a box when its place in the field has an open type.
const FIELD_WRITES = [
    ("x, y", "x.pair = y", "Sheet((1, 2)), (5, 6)", "this makes a value of the type `Tuple{Int,Tuple{Int,Any}}`"),
    ("x, y::Tuple{Int,Int}", "x.pair = y", "Sheet((1, 2)), (5, 6)", "this puts a value of the type `Tuple{Int,Int}` into a box, because its place has an open type"),
    ("x, y::String", "x.pair = y", "Card(\"a\", (1, 2)), \"b\"", ""),
    ("x, y", "setfield!(x, :pair, y)", "Sheet((1, 2)), (5, 6)", "this makes a value of the type `Tuple{Int,Tuple{Int,Any}}`"),
    ("x, y::String", "setfield!(x, :pair, y)", "Card(\"a\", (1, 2)), \"b\"", ""),
    ("x, y", "setfield!(x, :size, y)", "Card(\"a\", (1, 2)), (5, 6)", ""),
    ("x::Sheet, name::Symbol, y", "setfield!(x, name, y)", "Sheet((1, 2)), :pair, (5, 6)", "this makes a value of the type `Tuple{Any,Int}`"),
    ("x::Card, name::Symbol, y", "setfield!(x, name, y)", "Card(\"a\", (1, 2)), :size, (5, 6)", ""),
    ("x, name::Symbol, y", "setfield!(x, name, y)", "Sheet((1, 2)), :pair, (5, 6)", "`setfield!` takes memory"),
    ("x, name::Symbol, y::Union{Nothing,String}", "setfield!(x, name, y)", "Card(\"a\", (1, 2)), :pair, \"b\"", "")]

@testset "a write of a field that only the run finds makes a value when a part of a tuple needs a box" begin
    for (arguments, write, values, cause) in FIELD_WRITES
        text = "$(FIELD_WRITE_PROGRAM)function write!($arguments)\n    declares(makes_nothing)\n    $write\n    return nothing\nend\n" *
               "function run_write(text::String)\n    write!($values)\n    return text\nend\n"
        errors = [message for (slot, _, message) in find_errors(ask_about(text)) if startswith(slot, "write!(")]
        expected = isempty(cause) ? [] : ["$cause, and the method declares `makes_nothing`"]
        @test (arguments, write, errors) == (arguments, write, expected)
        isempty(cause) || continue
        # The run at level 2 ends when a method with the declaration made a value.
        result = only(run_calls(compile_program(text), ["run_write" => "written"]))
        @test (arguments, write, result.outcome, result.text) == (arguments, write, Giulia.passed, "written")
    end
end
