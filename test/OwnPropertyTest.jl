# The own methods of `getproperty` and `setproperty!`, for a struct that the compiler knows. Each run is compared with stock Julia. The programs have the four forms
# of the editor: a cell for each field, the same with an exception for one name, a struct that hands on each name that it does not have, and a view that makes a value.

load_helpers("LanguageRun", "LanguageText", "OpenStep")

const OWN_PROPERTY_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Cell
        value::Any
    end
    function Base.getindex(cell::Cell)
        return cell.value
    end
    function Base.setindex!(cell::Cell, value)
        cell.value = value
        return cell
    end
    mutable struct Slot{T}
        value::T
    end
    function Base.getindex(slot::Slot{T}) where {T}
        return slot.value
    end
    abstract type Item end
    # A cell for each field.
    struct JsonObject <: Item
        entries::Cell
        size::Cell
    end
    function Base.getproperty(object::JsonObject, name::Symbol)
        return getfield(object, name)[]
    end
    function Base.setproperty!(object::JsonObject, name::Symbol, value)
        getfield(object, name)[] = value
        return "a new value"
    end
    # An exception for one name, and cells of different types.
    struct Document <: Item
        title::Slot{String}
        size::Slot{Int}
        selection::Slot{Tuple{Int,Int}}
    end
    function Base.getproperty(document::Document, name::Symbol)
        if name === :selection
            return getfield(document, name)[][1]
        end
        return getfield(document, name)[]
    end
    # A struct that hands on each name that it does not have.
    struct Barrier <: Item
        inner::JsonObject
        depth::Int
    end
    function Base.getproperty(barrier::Barrier, name::Symbol)
        if hasfield(Barrier, name)
            return getfield(barrier, name)
        end
        return getproperty(getfield(barrier, :inner), name)
    end
    # A view that makes a new value from the name.
    struct Path
        names::Vector{Symbol}
    end
    function Base.getproperty(path::Path, name::Symbol)
        names = copy(getfield(path, :names))
        push!(names, name)
        return Path(names)
    end
    # The method of an abstract type, and a more special one.
    abstract type Shape end
    struct Square <: Shape
        side::Int
    end
    struct Circle <: Shape
        side::Int
    end
    function Base.getproperty(shape::Shape, name::Symbol)
        return string("shape ", getfield(shape, name))
    end
    function Base.getproperty(circle::Circle, name::Symbol)
        return getfield(circle, name) + 100
    end
    # A struct with a type parameter.
    struct Box{T}
        value::T
        count::Int
    end
    function Base.getproperty(box::Box{T}, name::Symbol) where {T}
        if name === :type
            return T === Int
        elseif name === :double
            return box.count * 2
        end
        return getfield(box, name)
    end
    # A plain field that changes through the own method, with a method for one type of the new value.
    mutable struct Sheet
        size::Int
        rate::Float64
        writes::Int
    end
    function Base.setproperty!(sheet::Sheet, name::Symbol, value::Int)
        setfield!(sheet, :writes, getfield(sheet, :writes) + 1)
        return setproperty_value!(sheet, name, value)
    end
    function setproperty_value!(sheet::Sheet, name::Symbol, value::Int)
        if name === :rate
            setfield!(sheet, :rate, Float64(value))
        else
            setfield!(sheet, name, value * 10)
        end
        return value - 1
    end
    # A method that gives its argument another value.
    struct Other
        size::Int
        depth::Int
    end
    function Base.getproperty(other::Other, name::Symbol)
        if name === :width
            name = :size
        end
        return getfield(other, name)
    end
    # A method that throws for a name.
    struct Strict
        size::Int
    end
    function Base.getproperty(strict::Strict, name::Symbol)
        if name !== :size
            error(string("no ", name))
        end
        return getfield(strict, name)
    end
    # A method with the other statements of the language, and with a result of another type for each name.
    struct Tried
        size::Int
        items::Vector{Int}
    end
    function find_other(tried::Tried, name::Symbol; count::Int = 2)
        return string(name, count)
    end
    function change_all(action::F, items::Vector{Int})::Vector{Int} where {F}
        changed = Int[]
        for item in items
            push!(changed, action(item))
        end
        return changed
    end
    function Base.getproperty(tried::Tried, name::Symbol)::Any
        sum = 0
        for item in getfield(tried, :items)
            sum = sum + item
        end
        if name === :sum
            return sum
        elseif name === :tried
            try
                error(string(name))
            catch exception
                return exception.msg
            end
        elseif name === :changed
            return change_all(item -> item + sum, getfield(tried, :items))
        elseif name === :named
            return find_other(tried, name; count = sum)
        elseif name === :pair
            return (name, :other)
        elseif name === :inner
            add = () -> string(name, sum)
            return add()
        end
        return getfield(tried, name)
    end
    function tell(value)::String
        if value isa Int
            return string("Int ", value)
        elseif value isa Float64
            return string("Float64 ", value)
        elseif value isa String
            return string("String ", value)
        elseif value isa Bool
            return string("Bool ", value)
        elseif value === nothing
            return "nothing"
        elseif value isa Vector{Int}
            return string("array ", length(value))
        end
        return "another value"
    end
    function describe(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.type === Nothing, " ", exception.field)
        elseif exception isa MethodError
            return "MethodError"
        elseif exception isa ErrorException
            return exception.msg
        end
        return "another exception"
    end
    function make_object()
        return JsonObject(Cell([1, 2]), Cell(7))
    end
    function make_document()
        return Document(Slot("a title"), Slot(5), Slot((3, 4)))
    end
    """

const OWN_PROPERTY_RUNS = OWN_PROPERTY_PROGRAM * """
    function run_reads(text::String)
        object, document = make_object(), make_document()
        shown = string(tell(object.entries), tell(object.size), tell(getproperty(object, :size)), getfield(object, :size).value === 7)
        shown = string(shown, document.title, document.size + 1, document.selection, getproperty(document, :selection) + 1)
        return shown
    end
    function run_handed_on(text::String)
        barrier = Barrier(make_object(), 9)
        path = Path(Symbol[]).first.second
        shown = string(barrier.depth, tell(barrier.size), tell(barrier.entries), tell(barrier.inner.size))
        for name in getfield(path.names, :names)
            shown = string(shown, " ", name)
        end
        return shown
    end
    function run_types(text::String)
        box, other = Box("text", 4), Other(6, 7)
        shown = string(Square(5).side, Circle(5).side, box.value, box.count, box.type, box.double, Box(3, 4).type, Box(3, 4).value + 1)
        return string(shown, other.width, other.size, other.depth, Strict(8).size)
    end
    function run_tried(text::String)
        tried = Tried(5, [1, 2])
        shown = string(tried.size, tried.sum, tried.tried, length(tried.changed), tried.changed[2], tried.named, tried.pair, length(tried.items), tried.inner)
        # A use whose type changes in a loop, a use in a closure, and a part of a tuple and of an array.
        value = nothing
        for index in 1:3
            if value isa Tried
                shown = string(shown, value.sum)
            end
            value = tried
        end
        add = item -> item + tried.sum
        for item in tried.items
            shown = string(shown, add(item))
        end
        pair = (tried, 1)
        return string(shown, pair[1].sum, Tried[tried][1].size)
    end
    # One assignment with more than one place, and assignments in a loop.
    function run_parts(text::String)
        object, sheet = make_object(), Sheet(1, 2.0, 0)
        object.size, sheet.size = 3, 4
        shown = string(tell(object.size), sheet.size)
        object.size, object.entries = (5, "six")
        for index in 1:3
            object.size = index
            sheet.rate = index
        end
        return string(shown, tell(object.size), tell(object.entries), sheet.rate, sheet.writes)
    end
    function run_writes(text::String)
        object, sheet = make_object(), Sheet(1, 1.5, 0)
        object.size = 5
        shown = string(tell(object.size), setproperty!(object, :size, 6), tell(object.size))
        object.entries = "text"
        object.size = object.size + 1
        sheet.size = 3
        shown = string(shown, tell(object.entries), tell(object.size), sheet.size, setproperty!(sheet, :size, 4), sheet.size)
        sheet.rate = 7
        # No own method takes a number with a point, so the language changes the field.
        sheet.rate = sheet.rate + 0.5
        shown = string(shown, sheet.rate, " ", sheet.writes, setproperty!(sheet, :size, 9.0), sheet.size, sheet.writes)
        return shown
    end
    @noinline function read_maybe(object::Union{Nothing,JsonObject})
        return object.size
    end
    @noinline function write_maybe!(object::Union{Nothing,JsonObject}, value::Int)
        object.size = value
        return 1
    end
    @noinline function call_maybe!(object::Union{Nothing,JsonObject}, value::Int)
        return setproperty!(object, :size, value)
    end
    @noinline function read_named(object::JsonObject, name::Symbol)
        return getproperty(object, name)
    end
    @noinline function read_maybe_named(object::Union{Nothing,JsonObject}, name::Symbol)
        return getproperty(object, name)
    end
    @noinline function write_named!(object::JsonObject, name::Symbol, value::Int)
        return setproperty!(object, name, value)
    end
    function run_unions(text::String)
        object = make_object()
        shown = string(tell(read_maybe(object)), write_maybe!(object, 8), tell(read_maybe(object)), call_maybe!(object, 9), tell(read_maybe(object)))
        for index in 1:4
            try
                if index == 1
                    tell(read_maybe(nothing))
                elseif index == 2
                    write_maybe!(nothing, 5)
                elseif index == 3
                    call_maybe!(nothing, 5)
                else
                    tell(read_maybe_named(nothing, Symbol("size")))
                end
            catch exception
                shown = string(shown, ";", describe(exception))
            end
        end
        return shown
    end
    function run_names(text::String)
        object, name = make_object(), Symbol(text)
        shown = ""
        for index in 1:4
            try
                if index == 1
                    shown = string(shown, tell(read_named(object, name)))
                elseif index == 2
                    shown = string(shown, tell(read_maybe_named(object, name)))
                elseif index == 3
                    shown = string(shown, write_named!(object, name, 4), tell(read_named(object, name)))
                else
                    shown = string(shown, tell(getproperty(Strict(3), name)))
                end
            catch exception
                shown = string(shown, ";", describe(exception))
            end
        end
        return shown
    end
    # The code computes the object, then the new value, and then calls the method.
    function note!(notes::Vector{String}, note::String, object::Union{Nothing,JsonObject})
        push!(notes, note)
        return object
    end
    function note_value!(notes::Vector{String}, value::Int)
        push!(notes, "value")
        if value < 0
            error("no value")
        end
        return value
    end
    function run_order(text::String)
        shown = ""
        for index in 1:5
            notes = String[]
            object = nothing
            if index < 3
                object = make_object()
            end
            try
                if index == 1 || index == 3
                    note!(notes, "object", object).size = note_value!(notes, 5)
                elseif index == 2 || index == 4
                    setproperty!(note!(notes, "object", object), :size, note_value!(notes, 5))
                else
                    note!(notes, "object", object).size = note_value!(notes, -5)
                end
                push!(notes, "end")
            catch exception
                push!(notes, describe(exception))
            end
            for note in notes
                shown = string(shown, note, " ")
            end
        end
        return shown
    end
    # The functions that never use an own method.
    function run_fields(text::String)
        object, box = make_object(), Box(3, 4)
        shown = string(isdefined(object, :size), isdefined(object, :depth), hasfield(JsonObject, :size), fieldnames(JsonObject)[1], hasproperty(object, :size))
        return string(shown, hasproperty(object, :depth), propertynames(object)[2], box, Square(5), getfield(Square(5), :side))
    end
    function get_side(shape::T) where {T}
        return shape.side
    end
    function set_size!(object::T, value) where {T}
        object.size = value
        return object.size
    end
    function run_exact(text::String)
        return string(get_side(Square(1)), get_side(Circle(2)), set_size!(make_object(), 5), set_size!(Sheet(1, 1.5, 0), 5))
    end
    # A second variable with the name of the object has a value of another struct: in a loop, as an argument of a closure and as a part of one, in a local function, and as
    # an exception. A field of the object can have the name of a field of the other struct, or none has it.
    struct Part
        size::Int
        title::String
    end
    struct Group
        size::Int
        way::Int
        parts::Vector{Part}
    end
    function Base.getproperty(group::Group, name::Symbol)::Any
        way = getfield(group, :way)
        part = getfield(group, :parts)[1]
        if way == 1
            for group in getfield(group, :parts)
                return getfield(group, name)
            end
        elseif way == 2
            read_it = group -> getfield(group, name)
            return read_it(part)
        elseif way == 3
            read_one(group) = getproperty(group, name)
            return read_one(part)
        elseif way == 4
            try
                error("no")
            catch group
                return isdefined(group, name)
            end
        elseif way == 5
            for group in getfield(group, :parts)
                return hasfield(typeof(group), name)
            end
        elseif way == 6
            read_pair = ((group, count),) -> getfield(group, name)
            return read_pair((part, 1))
        elseif way == 7
            for (group, count) in [(part, 1)]
                return getfield(group, name)
            end
        end
        return getfield(group, name)
    end
    mutable struct Total
        size::Int
    end
    mutable struct Sum
        size::Int
        totals::Vector{Total}
    end
    function Base.setproperty!(sum::Sum, name::Symbol, value::Int)
        for sum in getfield(sum, :totals)
            setfield!(sum, name, value)
        end
        return value
    end
    function run_same_names(text::String)
        shown = ""
        for way in 0:7
            group = Group(1, way, [Part(5, "part")])
            shown = string(shown, way, " ", tell(group.size), " ", tell(getproperty(group, Symbol("size"))), "; ")
        end
        for way in 1:7
            group = Group(1, way, [Part(5, "part")])
            shown = string(shown, way, " ", tell(group.title), " ", tell(getproperty(group, Symbol("title"))), "; ")
        end
        sum = Sum(1, [Total(5), Total(6)])
        sum.size = 7
        return string(shown, sum.size, sum.totals[1].size, sum.totals[2].size)
    end
    # The values of the cells stay alive when only an own method reaches them.
    function run_search(text::String)
        objects = JsonObject[]
        for index in 1:200
            object = JsonObject(Cell(string("entries", index)), Cell(index))
            object.size = string("size", index)
            push!(objects, object)
        end
        GC.gc()
        shown = ""
        for object in objects
            shown = string(shown, tell(object.size), tell(object.entries))
        end
        return shown
    end
    """

@testset "an own `getproperty` and an own `setproperty!` say what `x.name` means" begin
    calls = [[name => "" for name in ("run_reads", "run_handed_on", "run_types", "run_tried", "run_parts", "run_writes", "run_unions", "run_order", "run_fields", "run_exact", "run_same_names", "run_search")];
             ["run_names" => name for name in ("size", "entries", "depth", "")]]
    @test find_differences(compile_program(OWN_PROPERTY_RUNS), OWN_PROPERTY_RUNS, calls) == []
end

# Uses whose struct only the run knows. The functions that read a field itself, and the structs without an own method, give what stock Julia gives.
const OPEN_PROPERTY_PROGRAM = OWN_PROPERTY_PROGRAM * """
    struct Label <: Item
        size::Int
        side::Int
        double::Int
        inner::Int
    end
    struct Bare <: Item
    end
    function Base.getproperty(bare::Bare, name::Symbol)
        return 5
    end
    # Only the read has an own method, so a write changes the field.
    mutable struct Counted
        size::Int
    end
    function Base.getproperty(counted::Counted, name::Symbol)
        return getfield(counted, name) + 100
    end
    @noinline function get_open(value)
        return value
    end
    @noinline function make_box(value::T) where {T}
        return Box(value, 3)
    end
    mutable struct Tray{T}
        value::T
    end
    function Base.setproperty!(tray::Tray, name::Symbol, value)
        return setfield!(tray, :value, value)
    end
    struct Holder
        box::Box
    end
    # `Box` and `Tray` without braces are open types, so only the run knows the struct.
    function read_box(box::Box)
        return string(box.count)
    end
    function read_held_box(holder::Holder)
        return string(holder.box.count)
    end
    function write_tray!(tray::Tray)
        tray.value = 5
        return "written"
    end
    function make_json()
        return JsonObject(Cell("a"), Cell(1))
    end
    function read_named(value, name::Symbol)
        return getproperty(value, name)
    end
    function write_named!(value, name::Symbol, other)
        setproperty!(value, name, other)
        return "written"
    end
    # The fields with this name have one type, so the code reads the value at its place.
    function read_side(value)::Int
        return value.side
    end
    function run_fields(text::String)
        object, sheet, label = get_open(make_json()), get_open(Sheet(1, 0.5, 0)), get_open(Label(1, 2, 3, 4))
        shown = string(getfield(object, :size).value, getfield(object, Symbol("entries")).value, getfield(object, 2).value, isdefined(object, :size), hasfield(typeof(object), :size))
        setfield!(sheet, :size, 7)
        shown = string(shown, length(fieldnames(typeof(object))), fieldcount(typeof(object)), sheet.size, read_named(sheet, Symbol("writes")))
        counted = get_open(Counted(1))
        counted.size = 5
        write_named!(counted, Symbol("size"), getfield(counted, :size) + 1)
        shown = string(shown, getfield(counted, :size))
        return string(shown, label.size, read_side(label), read_named(label, Symbol("double")), getfield(get_open(make_box("a")), :count))
    end
    function run_open(text::String)
        try
            if text == "read"
                return string(get_open(make_json()).size)
            elseif text == "read again"
                values = Any[Label(1, 2, 3, 4), make_json()]
                return string(values[1].size, values[2].size)
            elseif text == "one type"
                return string(read_side(get_open(Square(1))))
            elseif text == "symbol"
                return string(getproperty(get_open(make_json()), :size))
            elseif text == "name"
                return string(read_named(make_json(), Symbol("size")))
            elseif text == "handed on"
                return string(get_open(Barrier(make_json(), 1)).size)
            elseif text == "no field"
                return string(get_open(Bare()).size)
            elseif text == "write"
                object = get_open(make_json())
                object.size = 5
                return "written"
            elseif text == "write name"
                return write_named!(make_json(), Symbol("size"), 5)
            elseif text == "new value" || text == "other new value"
                # The value of the first call has a method, and Julia writes the field for the second one.
                sheet = Sheet(1, 0.5, 0)
                sheet.size = get_open(5)
                if text == "new value"
                    return string(sheet.size, sheet.writes)
                end
                sheet.rate = get_open(2.5)
                return "written"
            elseif text == "one type of values"
                sheet = get_open(Sheet(1, 0.5, 0))
                sheet.rate = 1.5
                return "written"
            end
            if text == "no braces"
                return read_box(make_box("a"))
            elseif text == "no braces of a field"
                return read_held_box(Holder(make_box("a")))
            elseif text == "write no braces"
                return write_tray!(Tray(1))
            elseif text == "type of the run"
                # No code of the program has the type `Box{Bare}`.
                return string(get_open(make_box(get_open(Bare()))).double)
            end
            return string(get_open(make_box("a")).double)
        catch exception
            return "a catch"
        end
    end
    """

@testset "a use of an own method where only the run knows the struct ends the run, and no `catch` takes the end" begin
    program = compile_program(OPEN_PROPERTY_PROGRAM)
    @test find_differences(program, OPEN_PROPERTY_PROGRAM, ["run_fields" => "", "run_open" => "new value"]) == []
    describe_end(type, method, name) = "$type has an own `$method`, which the language does not call yet for the use of $name where only the run knows the struct; " *
                                       "test the value with `isa $type` first"
    ends = ["read" => ("JsonObject", "getproperty", "size"), "read again" => ("JsonObject", "getproperty", "size"), "one type" => ("Square", "getproperty", "side"),
            "symbol" => ("JsonObject", "getproperty", "size"), "name" => ("JsonObject", "getproperty", "size"), "handed on" => ("Barrier", "getproperty", "size"),
            "no field" => ("Bare", "getproperty", "size"), "write" => ("JsonObject", "setproperty!", "size"), "write name" => ("JsonObject", "setproperty!", "size"),
            "one type of values" => ("Sheet", "setproperty!", "rate"), "made type" => ("Box{String}", "getproperty", "double"),
            "type of the run" => ("Box{Bare}", "getproperty", "double"), "no braces" => ("Box{String}", "getproperty", "count"),
            "no braces of a field" => ("Box{String}", "getproperty", "count"), "write no braces" => ("Tray{Int64}", "setproperty!", "value")]
    results = run_calls(program, ["run_open" => first(pair) for pair in ends])
    @test [first(pair) => (result.outcome, result.text) for (pair, result) in zip(ends, results)] == [name => (Giulia.stopped, describe_end(parts...)) for (name, parts) in ends]
    result = only(run_calls(program, ["run_open" => "other new value"]))
    @test (result.outcome, result.text) == (Giulia.stopped, "no own method fits the call setproperty!(Sheet, Symbol, Any) with the type of the new value; " *
                                                            "Julia writes the field then, which the language does not do yet; test the new value with `isa` first")
end

# Cells that take no new value, beside another cell that takes one. The write goes through one function for all structs, as in the editor.
const FIXED_CELL_PROGRAM = TEXT_FUNCTIONS * """
    abstract type AbstractCell end
    struct FixedCell{T} <: AbstractCell
        value::T
    end
    mutable struct OtherCell <: AbstractCell
        value::Any
    end
    function Base.getindex(cell::FixedCell{T}) where {T}
        return cell.value
    end
    function Base.setindex!(cell::OtherCell, value)
        cell.value = value
        return cell
    end
    struct Sample
        a::FixedCell{Int}
        b::FixedCell{String}
    end
    function Base.getproperty(object::Sample, name::Symbol)
        return getfield(object, name)[]
    end
    function write_field!(object, name::Symbol, value)
        if value isa AbstractCell
            throw(ArgumentError("a field holds a value"))
        end
        getfield(object, name)[] = value
        return value
    end
    function Base.setproperty!(object::Sample, name::Symbol, value)
        return write_field!(object, name, value)
    end
    function run_reads(text::String)
        sample = Sample(FixedCell(1), FixedCell("x"))
        return string(sample.a + 1, sample.b, getfield(sample, 1)[], getfield(sample, :b)[])
    end
    function run_writes(text::String)
        sample = Sample(FixedCell(1), FixedCell("x"))
        shown = ""
        for index in 1:3
            try
                if index == 1
                    sample.a = 2
                elseif index == 2
                    sample.b = "y"
                else
                    sample.a = OtherCell(1)
                end
            catch exception
                shown = string(shown, exception isa MethodError, exception isa ArgumentError, sample.a, sample.b)
            end
        end
        return shown
    end
    """

@testset "a write to a cell that takes no new value throws the `MethodError` of Julia" begin
    program = compile_program(FIXED_CELL_PROGRAM)
    @test find_differences(program, FIXED_CELL_PROGRAM, ["run_reads" => "", "run_writes" => ""]) == []
    @test only(run_calls(program, ["run_writes" => ""])).text == "truefalse1xtruefalse1xfalsetrue1x"
end

const OWN_PROPERTY_ARGUMENTS = "object::JsonObject, document::Document, barrier::Barrier, box::Box{Int}, sheet::Sheet, strict::Strict, value, name::Symbol"
const OWN_PROPERTY_SLOT = "f(JsonObject, Document, Barrier, Box{Int}, Sheet, Strict, Any, Symbol)"

"The errors of the checker about the body of a function with the arguments `OWN_PROPERTY_ARGUMENTS`, or its result type."
function check_own_property_body(body::String)
    program = ask_about("$(OWN_PROPERTY_PROGRAM)function f($OWN_PROPERTY_ARGUMENTS)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [Compiler.show_function_types(message) for (_, _, message) in errors]
    return program.names.texts[Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, OWN_PROPERTY_SLOT)).result_type]
end

const OWN_PROPERTY_BODIES = [
    "return object.size" => "Any",
    "return document.title" => "String",
    "return document.size" => "Int",
    "return document.selection" => "Int",
    "return barrier.depth" => "Int",
    "return barrier.inner" => "JsonObject",
    "return barrier.size" => "Any",
    "return box.type" => "Bool",
    "return box.double" => "Int",
    "return Path(Symbol[]).any" => "Path",
    "return Tried(1, [2]).sum" => "Int",
    "return Tried(1, [2]).tried" => "String",
    "return Tried(1, [2]).pair" => "Tuple{Symbol,Symbol}",
    "return getproperty(Tried(1, [2]), name)" => "Any",
    "return getproperty(document, name)" => "Any",
    "return Other(1, 2).width" => "Int",
    "return setproperty!(object, :size, 5)" => "String",
    "return setproperty!(sheet, :size, 5)" => "Int",
    "return object.depth" => ["JsonObject has no field depth, and its `getproperty` always throws for this name"],
    "return strict.depth" => ["Strict has no field depth, and its `getproperty` always throws for this name"],
    "object.depth = 5\nreturn 0" => ["JsonObject has no field depth, and its `setproperty!` always throws for this name"],
    "return getproperty(object, 1)" => ["`getproperty` finds a field by its name; write the part with a number as `size[1]`, and the field as `getfield(x, 1)`"],
    "sheet.size = \"text\"\nreturn 0" => ["field size is Int, the value gives String"]]

const OWN_PROPERTY_HEADS = [
    "Base.getproperty(x::Label, name)", "Base.getproperty(x, name::Symbol)", "Base.getproperty(x::Int, name::Symbol)", "Base.getproperty(x::Label, name::String)",
    "Base.setproperty!(x::Label, name, value)", "Base.setproperty!(x::Vector{Int}, name::Symbol, value)"]

@testset "the checker of an own property" begin
    @test [body => found for (body, expected) in OWN_PROPERTY_BODIES for found in [check_own_property_body(body)] if found != expected] == []
    read_errors(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
    for head in OWN_PROPERTY_HEADS
        errors = read_errors("function $head\n    return 1\nend\n")
        @test (head, length(errors)) == (head, 1) && contains(only(errors), "has a struct or an abstract type of the program and then the type Symbol")
    end
end

"The code of the function in a slot for LLVM, and the slots whose numbers it has."
function get_own_property_code(text::String, slot::String)
    program = ask_about(text)
    @test find_errors(program) == []
    code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
    return code.text, program.names.texts[code.slots]
end

const OWN_PROPERTY_READERS = """
    function read_object(object::JsonObject)
        return object.entries
    end
    function read_title(document::Document)
        return document.title
    end
    function read_depth(barrier::Barrier)
        return barrier.depth
    end
    """

"Whether a function of the program calls another one through the table in the text for LLVM. The helpers of the language are no functions of the program."
calls_through_table(text) = any(part -> contains(part, r"^[^\n]* @f\$\d+\(") && contains(part, r"call [^@\n]* %\w+\("), split(text, r"^define "m))

@testset "the machine code of a use has the method for its name" begin
    text, slots = get_own_property_code(OWN_PROPERTY_PROGRAM * OWN_PROPERTY_READERS, "read_object(JsonObject)")
    # The use holds the code of `getproperty` for this name, and this code the one of `getindex`.
    @test slots == ["read_object(JsonObject)", "getproperty(JsonObject, Symbol) where {.entries of JsonObject}", "getindex(Cell)"]
    @test !calls_through_table(text)
    called = replace(OWN_PROPERTY_PROGRAM, "function Base.getindex(cell::Cell)" => "@noinline function Base.getindex(cell::Cell)")
    @test calls_through_table(first(get_own_property_code(called * OWN_PROPERTY_READERS, "read_object(JsonObject)")))
    # A test of another name leaves nothing in the code.
    with_test = get_own_property_code(OWN_PROPERTY_PROGRAM * OWN_PROPERTY_READERS, "read_title(Document)")
    plain = replace(OWN_PROPERTY_PROGRAM, "    if name === :selection\n        return getfield(document, name)[][1]\n    end\n" => "")
    @test plain != OWN_PROPERTY_PROGRAM
    @test with_test == get_own_property_code(plain * OWN_PROPERTY_READERS, "read_title(Document)")
    # The same for the test that a struct makes before it hands a name on.
    depth_code = first(get_own_property_code(OWN_PROPERTY_PROGRAM * OWN_PROPERTY_READERS, "read_depth(Barrier)"))
    @test !calls_through_table(depth_code) && !contains(depth_code, "br i1") == !contains(text, "br i1")
end

# Functions with the same body as the own methods have for one name.
const NAMED_READERS = """
    function get_entries(object::JsonObject)
        return getfield(object, :entries)[]
    end
    function get_title(document::Document)
        return getfield(document, :title)[]
    end
    function get_inner_size(barrier::Barrier)
        return getfield(getfield(barrier, :inner), :size)[]
    end
    function set_rate!(sheet::Sheet, value::Int)
        setfield!(sheet, :writes, getfield(sheet, :writes) + 1)
        return setproperty_value!(sheet, :rate, value)
    end
    """

"What the compiler knows about a function, and whether its machine code agrees with the fact about exact types."
function find_property_facts(arguments, body)
    program = ask_about("$(OWN_PROPERTY_PROGRAM)$(NAMED_READERS)function f($arguments)\n$body\nend\n")
    slot = "f($(join((last(split(argument, "::")) for argument in split(arguments, ", ")), ", ")))"
    isempty(find_errors(program)) || return find_errors(program)
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    facts = [summary.is_known, summary.changed, summary.array_changed, summary.given, summary.held, summary.new_result, summary.is_kept_known, summary.changes_run]
    return facts, String.(collect(summary.fields)), String.(collect(summary.thrown)), Int.(collect(summary.values)), last(check_exact_types(program, slot))
end

@testset "a use has the facts of its own method for this name" begin
    for (arguments, use, call) in [("x::JsonObject", "return x.entries", "return get_entries(x)"), ("x::Document", "return x.title", "return get_title(x)"),
                                   ("x::Barrier", "return x.size", "return get_inner_size(x)"), ("x::Sheet, y::Int", "x.rate = y\nreturn 0", "set_rate!(x, y)\nreturn 0")]
        found = find_property_facts(arguments, use)
        @test (use, last(found)) == (use, true) && found == find_property_facts(arguments, call)
    end
    # A value of a union that is not of the struct has no field.
    @test find_property_facts("x::JsonObject", "return x.entries")[3] == [] && find_property_facts("x::Union{Nothing,JsonObject}", "return x.entries")[3] == ["FieldError"]
    message = only(find_errors(ask_about(OWN_PROPERTY_PROGRAM * "maintains(Sheet, sheet -> sheet.size > 0)\n")))[3]
    @test message == "a `maintains` of Sheet, which has an own `getproperty` or `setproperty!`, is not in the language yet"
end
