# The own methods of `getproperty` and `setproperty!`, for a struct that the compiler knows and for one that only the run knows. Each run is compared with stock Julia. The programs have the four forms
# of the editor: a cell for each field, the same with an exception for one name, a struct that hands on each name that it does not have, and a view that makes a value.

load_helpers("LanguageRun", "LanguageText", "OpenStep", "PropertyComparison", "DocumentComparison")

using Random: Xoshiro, shuffle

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
                return (exception::ErrorException).msg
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

# Uses whose struct only the run knows. Each case runs alone, because an end of the run stands for one case.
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
    # A plain struct that changes, beside structs with own methods.
    mutable struct Point <: Item
        size::Int
        rate::Float64
    end
    # Two own methods for one struct, and none of them accepts fewer types.
    abstract type Part end
    mutable struct Wheel <: Part
        size::Int
    end
    function Base.setproperty!(part::Part, name::Symbol, value::Int)
        setfield!(part, name, value + 1)
        return "a part"
    end
    function Base.setproperty!(wheel::Wheel, name::Symbol, value)
        setfield!(wheel, name, 50)
        return "a wheel"
    end
    # A method whose result has another type than the field, and that uses a property of another object of an open type.
    struct Holder <: Item
        item::Any
        size::Int
    end
    function Base.getproperty(holder::Holder, name::Symbol)
        if name === :size
            return getfield(holder, :item).size
        end
        return getfield(holder, name)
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
    struct Shelf
        box::Box
    end
    # The new value is a type, a type that stands for others, a union, or a `Val`, and each one selects its method.
    mutable struct Choice
        kind::Any
    end
    function Base.setproperty!(choice::Choice, name::Symbol, kind::DataType)
        setfield!(choice, :kind, "a type")
    end
    function Base.setproperty!(choice::Choice, name::Symbol, kind::UnionAll)
        setfield!(choice, :kind, "a type that stands for others")
    end
    function Base.setproperty!(choice::Choice, name::Symbol, kind::Union)
        setfield!(choice, :kind, "a union")
    end
    function Base.setproperty!(choice::Choice, name::Symbol, kind::Val)
        setfield!(choice, :kind, "a Val")
    end
    # The name of the property stands in the braces of a `Val`. The check of the method alone does not know that it is a symbol, so the code says it.
    @noinline function read_in_braces(value, name::Val{K}) where {K}
        return getproperty(value, K::Symbol)
    end
    # `Box` and `Tray` without braces are open types, so only the run knows the struct.
    function read_box(box::Box)
        return string(box.count)
    end
    function read_held_box(shelf::Shelf)
        return string(shelf.box.count)
    end
    function write_tray!(tray::Tray)
        tray.value = 5
        return string(tray.value)
    end
    function make_json()
        return JsonObject(Cell("a"), Cell(1))
    end
    function read_named(value, name::Symbol)
        return getproperty(value, name)
    end
    function write_named!(value, name::Symbol, other)
        return setproperty!(value, name, other)
    end
    function read_side(value)::Int
        return value.side
    end
    function read_item(item::Item)
        return item.size
    end
    function read_one(item::Union{JsonObject,Document,Label})
        return item.size
    end
    function note!(notes::Vector{String}, note::String, value)
        push!(notes, note)
        return value
    end
    function make_values()
        return Any[make_json(), make_document(), Label(1, 2, 3, 4), Barrier(make_json(), 9), Bare(), Counted(1), Sheet(1, 0.5, 0), Point(6, 0.5), Strict(8), Holder(make_document(), 2),
                   Other(6, 7), Tried(5, [1, 2])]
    end
    function run_reads(text::String)
        shown = ""
        for turn in 1:2
            for value in make_values()
                shown = string(shown, " ", tell(value.size))
            end
        end
        for name in (:size, Symbol("depth"), :entries, :double)
            for value in make_values()
                try
                    shown = string(shown, " ", tell(read_named(value, name)))
                catch exception
                    shown = string(shown, " ", describe(exception))
                end
            end
        end
        return shown
    end
    function run_writes(text::String)
        shown = ""
        for other in Any[4, 2.0, 2.5, "text"]
            for value in Any[make_json(), Counted(1), Sheet(1, 0.5, 0), Point(6, 0.5), Wheel(1)]
                try
                    value.size = other
                    shown = string(shown, " ", tell(value.size))
                catch exception
                    shown = string(shown, " ", describe(exception))
                end
                try
                    shown = string(shown, " ", tell(write_named!(value, Symbol(text), other)), tell(read_named(value, Symbol(text))))
                catch exception
                    shown = string(shown, " ", describe(exception))
                end
            end
        end
        return shown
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
    # The values that only an own method reaches stay alive, and the row of a use stays right after a collect.
    function run_search(text::String)
        objects = Any[]
        for index in 1:200
            object = JsonObject(Cell(string("entries", index)), Cell(index))
            push!(objects, object)
            push!(objects, Label(index, 2, 3, 4))
        end
        for object in objects
            if object isa JsonObject
                get_open(object).size = string("size", object.size)
            end
        end
        GC.gc()
        shown = ""
        for object in objects
            shown = string(shown, tell(object.size), ncodeunits(string(object.size)))
        end
        return shown
    end
    function run_order(text::String)
        shown = ""
        for value in Any[make_json(), Point(1, 2.0), nothing]
            for other in Any[5, "text"]
                notes = String[]
                try
                    note!(notes, "object", value).size = note!(notes, "value", other)
                    push!(notes, "end")
                catch exception
                    push!(notes, describe(exception))
                end
                for note in notes
                    shown = string(shown, note, " ")
                end
            end
        end
        return shown
    end
    function run_one(text::String)
        if text == "read"
            return string(get_open(make_json()).size)
        elseif text == "one type"
            return string(read_side(get_open(Square(1))), read_side(get_open(Label(1, 2, 3, 4))))
        elseif text == "symbol"
            return string(getproperty(get_open(make_json()), :size))
        elseif text == "abstract type"
            return string(tell(read_item(make_json())), tell(read_item(make_document())), tell(read_item(Label(1, 2, 3, 4))), tell(read_item(Bare())), tell(read_item(Point(1, 2.0))))
        elseif text == "union"
            return string(tell(read_one(make_json())), tell(read_one(make_document())), tell(read_one(Label(1, 2, 3, 4))))
        elseif text == "special method"
            return string(tell(get_open(Square(1)).side), tell(get_open(Circle(1)).side))
        elseif text == "handed on"
            barrier = get_open(Barrier(make_json(), 1))
            return string(barrier.size, barrier.entries, barrier.depth)
        elseif text == "no field"
            path = get_open(Path(Symbol[])).first.second
            shown = string(get_open(Bare()).size, get_open(Tried(5, [1, 2])).sum, get_open(Tried(5, [1, 2])).named, get_open(Other(6, 7)).width)
            for name in getfield(path.names, :names)
                shown = string(shown, " ", name)
            end
            return shown
        elseif text == "no property"
            return string(get_open(make_json()).depth)
        elseif text == "own exception"
            return string(get_open(Strict(1)).depth)
        elseif text == "no property of a plain struct"
            return string(get_open(Point(1, 2.0)).depth)
        elseif text == "nothing"
            return string(get_open(nothing).size)
        elseif text == "write"
            object, point = get_open(make_json()), get_open(Point(1, 2.0))
            object.size, point.size = 5, 6
            point.rate = 7
            return string(object.size, point.size, point.rate, setproperty!(object, :size, 8), setproperty!(point, :rate, 9))
        elseif text == "write to a fixed struct"
            get_open(Label(1, 2, 3, 4)).size = 5
            return "written"
        elseif text == "new value"
            # The value of the first call has a method, and Julia writes the field for the second one.
            sheet = Sheet(1, 0.5, 0)
            sheet.size = get_open(5)
            shown = string(sheet.size, sheet.writes)
            sheet.rate = get_open(2.5)
            return string(shown, sheet.rate, sheet.writes, setproperty!(sheet, :size, get_open(6)), setproperty!(sheet, :size, get_open(7.0)), sheet.size)
        elseif text == "wrong new value"
            sheet = Sheet(1, 0.5, 0)
            sheet.size = get_open("text")
            return "written"
        elseif text == "one type of values"
            sheet = get_open(Sheet(1, 0.5, 0))
            sheet.rate = 1.5
            sheet.size = 2
            return string(sheet.rate, sheet.size, sheet.writes)
        elseif text == "a method for each value"
            wheel = get_open(Wheel(1))
            return string(setproperty!(wheel, :size, "text"), wheel.size)
        elseif text == "no method wins"
            get_open(Wheel(1)).size = 5
            return "written"
        elseif text == "type of the run"
            # No code of the program has the type `Box{Bare}`.
            box = get_open(make_box(get_open(Bare())))
            return string(box.double, box.type, box.count, box.value isa Bare)
        elseif text == "no braces"
            return read_box(make_box("a"))
        elseif text == "no braces of a field"
            return read_held_box(Shelf(make_box("a")))
        elseif text == "write no braces"
            return write_tray!(Tray(1))
        elseif text == "a type as the new value"
            shown = ""
            for kind in Any[Int, Box, Union{Nothing,Int}, Val(:dark), Val(:light), 4, Int]
                choice = Choice(0)
                choice.kind = kind
                shown = string(shown, choice.kind, " ")
                get_open(choice).kind = "no type"
                get_open(choice).kind = kind
                shown = string(shown, choice.kind, " ")
            end
            return shown
        elseif text == "a name in braces"
            shown = tell(read_in_braces(make_json(), Val(:size)))
            for value in Any[make_json(), Label(1, 2, 3, 4), Point(1, 2.0)]
                shown = string(shown, tell(read_in_braces(value, Val(:size))), tell(read_in_braces(value, get_open(Val(:size)))))
            end
            return shown
        elseif text == "made type"
            return string(get_open(make_box("a")).double, get_open(Box(1, 2)).type, get_open(Box(1, 2)).value)
        elseif text == "named tuple"
            return string(get_open((size = 3, depth = 4)).size, read_named((size = 3, depth = 4), :depth))
        end
        # A use in a closure and in a condition of a loop, and a number that the code computes with.
        values = make_values()
        get_size = item -> tell(item.size)
        sizes = String[]
        for value in values
            push!(sizes, get_size(value))
        end
        index = 1
        while get_open(values[index]).size != 5 || index == 1
            index = index + 1
        end
        return string(sizes[1], sizes[2], sizes[3], index, get_open(values[3]).size + 1, get_open(values[2]).size * 2)
    end
    function run_open(text::String)
        try
            return run_one(text)
        catch exception
            return describe(exception)
        end
    end
    """

const OPEN_PROPERTY_CASES = ["read", "one type", "symbol", "abstract type", "union", "special method", "handed on", "no field", "no property", "own exception", "no property of a plain struct",
                             "nothing", "write", "new value", "wrong new value", "one type of values", "a method for each value", "no method wins", "type of the run",
                             "no braces", "no braces of a field", "write no braces", "a type as the new value", "a name in braces", "made type", "named tuple", "uses"]

# Uses that end the run for a plain field too.
const OPEN_PROPERTY_ENDS = ["write to a fixed struct" => "Label is no `mutable struct`, so its field size can not change"]

@testset "a use of an own method where only the run knows the struct" begin
    calls = [["run_open" => name for name in OPEN_PROPERTY_CASES]; ["run_writes" => name for name in ("size", "depth", "rate")];
             [name => "" for name in ("run_reads", "run_fields", "run_search", "run_order")]]
    program = compile_program(OPEN_PROPERTY_PROGRAM)
    @test find_differences(program, OPEN_PROPERTY_PROGRAM, calls) == []
    results = run_calls(program, ["run_open" => first(pair) for pair in OPEN_PROPERTY_ENDS])
    @test [(result.outcome, result.text) for result in results] == [(Giulia.stopped, last(pair)) for pair in OPEN_PROPERTY_ENDS]
end

# The two open uses of the JSON editor: `get_iomap_projection` with an abstract type, and `_project_output_cell` with an open value from a cell.
const EDITOR_PROPERTY_PROGRAM = TEXT_FUNCTIONS * """
    abstract type IoMap end
    mutable struct Cell
        value::Any
    end
    struct SimpleIoMap <: IoMap
        projection::Cell
        output::Cell
    end
    function Base.getindex(cell::Cell)
        return cell.value
    end
    function Base.getproperty(object::SimpleIoMap, name::Symbol)
        return getfield(object, name)[]
    end
    function get_iomap_projection(iomap::IoMap)
        return iomap.projection
    end
    function project_output(child::Cell)
        return child[].output
    end
    function run_editor(text::String)
        iomap = SimpleIoMap(Cell(1), Cell("a"))
        return string(get_iomap_projection(iomap) == 1, project_output(Cell(iomap)) == "a")
    end
    """

@testset "the two open uses of the JSON editor" begin
    program = compile_program(EDITOR_PROPERTY_PROGRAM)
    @test find_differences(program, EDITOR_PROPERTY_PROGRAM, ["run_editor" => ""]) == []
    @test only(run_calls(program, ["run_editor" => ""])).text == "truetrue"
end

# A struct with a condition in an open use, and as the new value or a part of the object that an own method gets. The conditions are no part of Julia.
const OPEN_PROPERTY_CONDITION_PROGRAM = OWN_PROPERTY_PROGRAM * """
    mutable struct Span <: Item
        size::Int
        last::Int
    end
    maintains(Span, span -> span.size <= span.last)
    mutable struct Keeper
        item::Any
    end
    function Base.getproperty(keeper::Keeper, name::Symbol)
        return getfield(keeper, name)
    end
    function Base.setproperty!(keeper::Keeper, name::Symbol, value)
        setfield!(keeper, name, value)
        return "kept"
    end
    mutable struct Place
        item::Any
    end
    function change_open!(value, size::Int, more::Int)
        value.size = size
        value.last = value.last + more
        return value.size
    end
    function give_new!(keeper, span::Span)
        span.size = 100
        keeper.item = span
        span.size = 1
        return "given"
    end
    function read_object(keeper, span::Span)
        span.size = 100
        item = keeper.item
        span.size = 1
        return string("read ", item === span)
    end
    function run_condition(text::String)
        span = Span(1, 5)
        try
            if text == "good change"
                return string(change_open!(span, 7, 5))
            elseif text == "broken change"
                return string(change_open!(span, 7, 0))
            elseif text == "new value"
                return give_new!(Keeper(1), span)
            elseif text == "new value of a plain struct"
                return give_new!(Place(1), span)
            elseif text == "object"
                return read_object(Keeper(span), span)
            elseif text == "another object"
                return read_object(Keeper(1), span)
            end
            return read_object(Place(span), span)
        catch exception
            return string(exception isa ConditionError)
        end
    end
    """

@testset "an own method that the run selects gets no value with a broken condition" begin
    cases = ["good change" => "7", "broken change" => "true", "new value" => "true", "new value of a plain struct" => "given", "object" => "true", "another object" => "read false",
             "object of a plain struct" => "read true"]
    results = run_calls(compile_program(OPEN_PROPERTY_CONDITION_PROGRAM), ["run_condition" => first(pair) for pair in cases])
    @test [first(pair) => result.text for (pair, result) in zip(cases, results)] == cases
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

# A struct with type parameters has no code for a name, because its values have other types. A code for a struct that no value can be is of no use, and no result shows it.
@testset "an open use has a code for each struct that its value can be, and for no other struct" begin
    program = ask_about("""
        abstract type Shape end
        struct Disk <: Shape
            size::Int
        end
        struct Ring{T} <: Shape
            size::T
        end
        struct Label
            size::Int
        end
        $(join("function Base.getproperty(value::$type, name::Symbol)\n    return getfield(value, name)\nend\n" for type in ("Disk", "Ring", "Label")))
        function read_shape(value::Shape)
            return value.size
        end
        function read_any(value::Any)
            return value.size
        end
        """)
    @test isempty(find_errors(program))
    get_number(text) = Compiler.get_number!(program.names, text)
    for (type, expected) in ["Shape" => ["Disk"], "Any" => ["Disk", "Label"]]
        call = Compiler.make_property_slot(program.names, get_number("getproperty"), [get_number(type), get_number("Symbol")], get_number("size"))
        structs = [program.names.texts[Compiler.get_slot_struct(program.names, code)] for code in Compiler.list_property_codes(program, call)]
        @test (type, sort(structs)) == (type, expected)
    end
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

# Definitions of a program where a property needs its own type first, or does not. One of each list is in the program. `depth` can need itself, `height` can need `depth` and the other way, and
# `weight` can need itself through a function without a written result type, whose result is a text all the same.
const CHAIN_PARTS = [
    ["""
    function Base.getproperty(chain::Chain, name::Symbol)::Any
        next = getfield(chain, :next)
        if name === :depth
            if next === nothing
                return 0
            end
            return $depth
        elseif name === :height
            return $height
        elseif name === :weight
            return measure(chain)
        end
        return getfield(chain, name)
    end
    """ for (depth, height) in [("next.depth + 1", "chain.depth * 2"), ("next.height + 1", "chain.depth * 2"), ("7", "8")]],
    ["""
    function measure(chain::Chain)
        next = getfield(chain, :next)
        if next === nothing
            return "end"
        end
        return $weight
    end
    """ for weight in ["string(next.weight, 1)", "string(next.height, next.weight)", "string(next.depth)", "\"text\""]],
    ["""
    function describe(chain::Chain)
        return $text
    end
    """ for text in ["chain.weight", "chain.depth", "string(chain.height, chain.weight)"]]]

const CHAIN_START = TEXT_FUNCTIONS * """
    struct Chain
        next::Union{Nothing,Chain}
    end
    function tell(value)::String
        if value isa Int
            return string("Int ", value)
        elseif value isa String
            return string("String ", value)
        end
        return "another value"
    end
    function run_chain(text::String)
        chain = Chain(Chain(Chain(nothing)))
        shown = string(tell(chain.depth), tell(chain.height), tell(chain.weight), tell(describe(chain)))
        return string(shown, tell(getproperty(chain, Symbol("depth"))), tell(getproperty(chain, Symbol("weight"))))
    end
    """

@testset "an own property with the written type `Any` can need its own type" begin
    for (own, measure, describe) in Iterators.product(CHAIN_PARTS...)
        text = CHAIN_START * own * measure * describe
        @test find_differences(compile_program(text), text, ["run_chain" => ""]) == []
    end
end

@testset "an edit that opens or closes a circle of properties gives the answers of a new program" begin
    generator = Xoshiro(111)
    parts = first.(CHAIN_PARTS)
    program = ask_about(join([CHAIN_START; parts]))
    circles = 0
    for _ in 1:80
        for place in rand(generator, 1:3, rand(generator, 1:2))
            parts[place] = rand(generator, CHAIN_PARTS[place])
            slot = ("getproperty(Chain, Symbol)", "measure(Chain)", "describe(Chain)")[place]
            Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), parts[place])
        end
        Compiler.update_program!(program)
        # The first question of a new program can be about each function of a circle, so the order of the definitions changes no answer.
        expected = collect_property_answers(ask_about(join([CHAIN_START; shuffle(generator, parts)])))
        @test [key for (key, answer) in expected if get_answer(program, key...) != answer] == []
        circles += count((((kind, _), answer),) -> kind == Compiler.ASK_PROPERTY_BODY && answer == "", expected)
    end
    @test circles > 50
end

# The own check of a method for `Box{T}` asks for the type of `box.size` when `T` is not known. The code of the property then has a value of an unknown type, and no machine code.
@testset "the own check of a method reads a property of a struct with an unknown type" begin
    start = "struct Label\n    size::Int\nend\nstruct Box{T}\n    item::T\n    count::Int\nend\n"
    get_method(result) = "function Base.getproperty(box::Box{T}, name::Symbol) where {T}\n    if name === :size\n        return $result\n    end\n    return getfield(box, name)\nend\n"
    get_use(result) = "function use(box::Box{T}) where {T}\n    size = box.size\n    return $result\nend\n"
    run = "run(text::String) = string(use(Box(Label(3), 4)))\n"
    for result in ("box.item.size", "getfield(box, :item).size", "getproperty(getfield(box, 1), :size)", "getfield(box.item, :size)", "box.item.size + box.count", "string(box.item.size)", "(box.item.size, 1)[1]")
        @test find_differences(start * get_method(result) * get_use("size") * run, ["run" => "ab"]) == []
    end
    # Only the code for a text stops, so the check goes on behind the property.
    for result in ("length(box.item)", "box.item + 1", "box.item[1]", "box.item.size")
        @test find_errors(ask_about(start * get_method(result) * get_use("missing_name(size)"))) == [("use(Box)", 3, "there is no function or struct missing_name")]
    end
    # The type of a property that does not depend on `T` is known.
    @test find_errors(ask_about(start * get_method("box.count") * get_use("size + \"a\""))) == [("use(Box)", 3, "`+` needs two numbers, it gets Int and String")]
    # An edit of the method gives the answers of a new program.
    for first_result in ("box.size", "0")
        program = ask_about(start * get_method(first_result))
        foreach(question -> get_answer(program, question.kind, program.names.texts[question.name]), copy(program.questions))
        Compiler.set_definition!(program, Compiler.get_number!(program.names, "getproperty(Box, Symbol)"), get_method("box.item.size"))
        Compiler.update_program!(program)
        expected = collect_property_answers(ask_about(start * get_method("box.item.size")))
        @test [key for (key, answer) in expected if get_answer(program, key...) != answer] == []
    end
end

# The use of a property of an open type asks whether an own method takes a value of this type. This is a question of its own, so an edit checks only the uses whose answer changes.
@testset "a new own method checks only the open uses that it can take" begin
    start = "abstract type Item end\nabstract type Shape end\nstruct Label <: Item\n    size::Int\nend\nstruct Ring <: Shape\n    size::Int\nend\n"
    uses = "function read_item(item::Item)\n    return item.size\nend\nfunction read_shape(shape::Shape)\n    return shape.size\nend\nfunction write_shape!(shape::Shape)\n    shape.size = 1\nend\n"
    get_method(result) = "function Base.getproperty(label::Label, name::Symbol)\n    return $result\nend\n"
    slots = ["read_item(Item)", "read_shape(Shape)", "write_shape!(Shape)"]
    edits = ["getproperty(Label, Symbol)" => get_method("1") => ["read_item(Item)"], "getproperty(Label, Symbol)" => get_method("name") => [],
             # The method now takes a value below `Shape` and none below `Item`.
             "Label" => "struct Label <: Shape\n    size::Int\nend\n" => slots[1:2],
             # Without the method, the first answer about each use holds again.
             "getproperty(Label, Symbol)" => "" => []]
    program, texts = ask_about(start * uses), Dict("Label" => "struct Label <: Item\n    size::Int\nend\n")
    get_answers(program) = [get_answer(program, kind, slot) for kind in (Compiler.ASK_FUNCTION, Compiler.ASK_CODE) for slot in slots]
    get_answers(program)
    for (slot, (text, checked)) in edits
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        answers = get_answers(program)
        found = [program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == Compiler.ASK_BODY]
        @test (text, intersect(slots, found)) == (text, checked)
        texts[slot] = text
        @test answers == get_answers(ask_about(replace(start, "struct Label <: Item\n    size::Int\nend\n" => texts["Label"]) * uses * get(texts, "getproperty(Label, Symbol)", "")))
    end
end

# The layout of a struct says whether an own method takes its values. The method for one type is a reason to compute only the layouts of this type and of the types below it.
@testset "a new own method starts only the layouts that it can change" begin
    types = "abstract type Item end\nabstract type Shape <: Item end\nstruct Ring <: Shape\n    size::Int\nend\nstruct Line <: Shape\n    size::Int\nend\nstruct Label <: Item\n    size::Int\nend\n" *
            "struct Box{T}\n    size::T\nend\nstruct Page\n    size::Int\nend\nconst Known = Page\nfunction use(a::Ring, b::Line, c::Label, d::Box{Int}, e::Page)\n    return a.size + b.size + c.size + d.size + e.size\nend\n"
    first_method = "function Base.getproperty(page::Page, name::Symbol)\n    return getfield(page, name)\nend\n"
    program = ask_about(types * first_method)
    structs = ["Ring", "Line", "Label", "Box{Int}", "Page"]
    get_layouts() = [get_answer(program, Compiler.ASK_LAYOUT, name) for name in structs]
    # The first type of a new method, and the structs whose layout the compiler computes again. The list for `Known` counts for each struct, because only the definition of the constant says what it means.
    for (type, asked) in ("Ring" => ["Ring"], "Shape" => ["Ring", "Line"], "Item" => ["Ring", "Line", "Label"], "Box{Int}" => ["Box{Int}"], "Box{T}" => ["Box{Int}"], "Union{Ring,Label}" => structs, "Known" => structs)
        slot, before = "getproperty($(replace(type, "{T}" => "{#1}")), Symbol)", get_layouts()
        parameters = endswith(type, "{T}") ? " where {T}" : ""
        for text in ("function Base.getproperty(value::$type, name::Symbol)$parameters\n    return getfield(value, name)\nend\n", "")
            empty!(program.computed)
            Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
            Compiler.update_program!(program)
            layouts = get_layouts()
            found = [program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == Compiler.ASK_LAYOUT]
            # The check of the method for `Box{T}` also asks for the layout of its own value.
            @test (type, issubset(intersect(found, structs), asked)) == (type, true)
            changed = structs[layouts .!= before]
            @test (type, changed) == (type, text == "" ? [] : type == "Union{Ring,Label}" ? ["Ring", "Label"] : type == "Known" ? [] : asked)
        end
    end
end

# A converted editor has thousands of names for types. The record of a layout must not have a read for each one, and a name can still have a method or a type below it.
@testset "the names for types are one question for all layouts" begin
    types = "abstract type Item end\nabstract type Shape <: Item end\nstruct Ring <: Shape\n    size::Int\nend\nstruct Page{T}\n    size::T\nend\n"
    own_method = "function Base.getproperty(page::Page, name::Symbol)\n    return getfield(page, name)\nend\n"
    get_program(count) = ask_about(types * own_method * join("const Page$index = Page{Int}\n" for index in 1:count))
    function count_reads(program)
        get_answer(program, Compiler.ASK_LAYOUT, "Ring")
        return length(program.questions[Compiler.find_question(program, Compiler.ASK_LAYOUT, Compiler.get_number!(program.names, "Ring"))].reads)
    end
    @test count_reads(get_program(40)) == count_reads(get_program(2))
    program = get_program(40)
    names = program.names
    list_methods(type) = names.texts[Compiler.list_property_methods(program, Compiler.NAME_GETPROPERTY, Compiler.get_number!(names, type))]
    function set_text!(slot, text)
        Compiler.set_definition!(program, Compiler.get_number!(names, slot), text)
        Compiler.update_program!(program)
    end
    general, named = "getproperty(Page, Symbol)", "getproperty(Page7, Symbol)"
    @test (list_methods("Ring"), list_methods("Page{Int}")) == ([], [general])
    set_text!(named, "function Base.getproperty(page::Page7, name::Symbol)\n    return getfield(page, name)\nend\n")
    @test (list_methods("Ring"), list_methods("Page{Int}")) == ([named], [general, named])
    # A type below a name: the lists do not say what stands below which type, so each layout looks at all methods.
    set_text!("Page8", "const Page8 = Shape\n")
    set_text!("Extra", "struct Extra <: Page8\n    size::Int\nend\n")
    @test (list_methods("Ring"), list_methods("Extra")) == ([general, named], [general, named])
    set_text!("Extra", "")
    set_text!(named, "")
    @test (list_methods("Ring"), list_methods("Page{Int}")) == ([], [general])
end

# Own methods of `hasproperty` and `propertynames`: a list with the names of the value inside, a list for each type below an abstract type, one for a struct with a type parameter, and a test of a name alone.
const PROPERTY_LIST_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    abstract type View end
    struct Label <: Item
        text::String
        size::Int
    end
    struct Barrier <: Item
        inner::Any
        depth::Int
    end
    function Base.getproperty(barrier::Barrier, name::Symbol)
        if hasfield(Barrier, name)
            return getfield(barrier, name)
        end
        return getproperty(getfield(barrier, :inner), name)
    end
    function Base.propertynames(barrier::Barrier, private::Bool = false)
        names = Symbol[]
        for name in fieldnames(Barrier)
            push!(names, name)
        end
        for name in propertynames(getfield(barrier, :inner), private)
            push!(names, name)
        end
        if private
            push!(names, :secret)
        end
        return names
    end
    struct Sheet{T} <: Item
        value::T
    end
    function Base.propertynames(sheet::Sheet{T}) where {T}
        return (:value, :type)
    end
    struct Strict <: Item
        size::Int
    end
    function Base.hasproperty(strict::Strict, name::Symbol)
        return name === :area
    end
    struct Line <: View
        from::Int
    end
    struct Circle <: View
        radius::Int
    end
    function Base.propertynames(view::View)
        return (:x, :y)
    end
    function Base.propertynames(circle::Circle)
        return (:x, :y, :radius)
    end
    function list_names(names)
        shown = "names"
        for name in names
            shown = string(shown, " ", name)
        end
        return shown
    end
    function has_size(item::Item)
        return hasproperty(item, :size)
    end
    function has_name(value, name::Symbol)
        return hasproperty(value, name)
    end
    function get_generic_names(value::T) where {T}
        return list_names(propertynames(value))
    end
    function make_value(kind::Int)::Any
        if kind == 1
            return Label("a", 2)
        elseif kind == 2
            return Barrier(Label("a", 2), 3)
        elseif kind == 3
            return Barrier(Barrier(Circle(1), 4), 3)
        elseif kind == 4
            return Sheet(5)
        elseif kind == 5
            return Strict(6)
        elseif kind == 6
            return Line(7)
        elseif kind == 7
            return Circle(8)
        elseif kind == 8
            return [1, 2]
        elseif kind == 9
            return 5
        end
        return Barrier([1], 1)
    end
    function run_known(text::String)
        barrier = Barrier(Label("a", 2), 3)
        shown = string(list_names(propertynames(barrier)), list_names(propertynames(barrier, true)), list_names(propertynames(barrier, false)))
        shown = string(shown, hasproperty(barrier, :size), hasproperty(barrier, :depth), hasproperty(barrier, :secret), hasproperty(barrier, :width))
        shown = string(shown, list_names(propertynames(Sheet("b"))), list_names(propertynames(Sheet(1), true)), hasproperty(Sheet(1), :type), hasproperty(Sheet(1), :size))
        shown = string(shown, hasproperty(Strict(1), :size), hasproperty(Strict(1), :area), hasproperty(Strict(1), Symbol("area")), list_names(propertynames(Strict(1))))
        shown = string(shown, list_names(propertynames(Line(1))), list_names(propertynames(Circle(1))), hasproperty(Line(1), :from), hasproperty(Circle(1), :radius))
        # A plain struct beside them, also with the second value.
        shown = string(shown, list_names(propertynames(Label("a", 1))), list_names(propertynames(Label("a", 1), true)), hasproperty(Label("a", 1), :size))
        return string(shown, list_names(propertynames([1], true)), get_generic_names(Label("a", 1)), get_generic_names(barrier), get_generic_names(Sheet(1)))
    end
    function run_open(text::String)
        shown = text
        for kind in 1:10
            value = make_value(kind)
            shown = string(shown, "\n", kind, " ", list_names(propertynames(value)), " ", list_names(propertynames(value, true)), " ", hasproperty(value, :size))
            for name in [:size, :text, :area, :type, :secret, :radius, :depth, :from]
                shown = string(shown, " ", has_name(value, name))
            end
            if value isa Item
                shown = string(shown, " ", has_size(value))
            end
            if value isa View
                shown = string(shown, " ", list_names(propertynames(value)), hasproperty(value, :x))
            end
        end
        return shown
    end
    """

const PROPERTY_LIST_HEADS = ["hasproperty" => ["x::Label", "x::Label, name", "x::Label, name::String", "x, name::Symbol", "x::Int, name::Symbol", "x::Label, name::Symbol, other::Int"],
                             "propertynames" => ["x", "x::Int", "x::Label, private", "x::Label, private::Symbol", "x::Label, private::Bool, other::Int", ""]]

@testset "an own `hasproperty` and an own `propertynames` say which properties a struct has" begin
    program = compile_program(PROPERTY_LIST_PROGRAM)
    @test find_differences(program, PROPERTY_LIST_PROGRAM, ["run_known" => "", "run_open" => ""]) == []
    # Without the own methods, the same uses give the names of the fields.
    plain = replace(PROPERTY_LIST_PROGRAM, r"function Base\.(hasproperty|propertynames)\(.*?\nend\n"s => "")
    @test !contains(plain, "Base.propertynames") && find_differences(compile_program(plain), plain, ["run_known" => "", "run_open" => ""]) == []
    read_errors(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
    for (name, heads) in PROPERTY_LIST_HEADS, head in heads
        @test (head, count(contains("has a struct or an abstract type of the program first"), read_errors("function Base.$name($head)\n    return 1\nend\n"))) == (head, 1)
    end
end

@testset "random programs with own properties give the results of stock Julia, and random edits give the answers of a new program" begin
    @test compare_property_programs(Xoshiro(5), 12) == []
    @test compare_property_edits(Xoshiro(6), 3, 12) == []
    @test compare_open_property_edits(Xoshiro(7), 4, 10) == []
end

@testset "random programs with the property methods of an editor give the results of stock Julia, and random edits give the answers of a new program" begin
    @test compare_document_programs(Xoshiro(8), 3) == []
    @test compare_document_edits(Xoshiro(9), 2, 6) == []
end

# The answer for one name reads the answer for all names, which waits for the calls that the lines `precompile` name.
@testset "a call for one name can reach each method that a call for all names can reach" begin
    program = ask_about("""
        abstract type Shape end
        mutable struct Box <: Shape
            size::Any
        end
        mutable struct Cell{T}
            size::T
        end
        function Base.getproperty(value::T, name::Symbol) where {T<:Shape}
            return 1
        end
        function Base.getproperty(value::Cell{T}, name::Symbol) where {T}
            return 1
        end
        function read_shape(value::Shape)
            return value.size
        end
        function read_any(value::Any)
            return value.size
        end
        """)
    methods = Dict("Shape" => ["getproperty(Shape, Symbol) where {*}", "getproperty(Shape, Symbol)"])
    methods["Any"] = [methods["Shape"]; "getproperty(Cell, Symbol) where {*}"; "getproperty(Cell, Symbol)"]
    for (type, expected) in methods, name in (" where {.size}", "")
        found = split(get_answer(program, Compiler.ASK_POSSIBLE_SLOTS, "getproperty($type, Symbol)$name"), '\n')
        @test (type, name, setdiff(expected, found)) == (type, name, [])
    end
end
