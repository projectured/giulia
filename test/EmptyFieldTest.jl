# The fields that a `new` leaves without a value: the read of such a field, `isdefined`, and the reason of a run that reads one. The compiler knows the struct of
# the object, or only the run knows it, and the name of the field stands in the text or is a value. Each run is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

# The run process searches for free memory at each new value, and it moves each value that can move. So a search also meets each object whose fields have no value yet.
const SEARCH_AT_EACH_VALUE = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

"The fields of a struct that can be without a value, one for each kind of type: the name, the type, and a value."
const EMPTY_FIELDS = [
    ("text", "String", "\"a\""), ("mark", "Symbol", ":b"), ("note", "Any", "5"), ("other", "Union{Nothing,String}", "nothing"), ("numbers", "Vector{Int}", "[1]"),
    ("cell", "Cell", "Cell()"), ("label", "Label", "Label(1, \"b\")"), ("nested", "Tuple{Int,Label}", "(1, Label(2, \"c\"))"), ("pair", "Tuple{Any,Int}", "(\"a\", 1)"),
    ("option", "@NamedTuple{size::Int,title::String}", "(size = 1, title = \"d\")"), ("kind", "DataType", "Int"), ("task", "Task", "Task(() -> 5)"),
    ("reference", "WeakRef", "WeakRef(nothing)"), ("action", "Function", "is_name_defined"), ("shape", "Shape", "Label(3, \"e\")"), ("either", "Union{Label,Cell}", "Cell()"),
    ("deep", "Vector{Vector{String}}", "[[\"f\"]]")]

"The functions that read one field of a new `Holder`, and that ask whether it has a value before and after a write."
make_field_functions((name, type, value)) = """
    @noinline function read_$name(holder::Holder)
        value = holder.$name
        return value
    end
    @noinline function read_open_$name(holder)
        value = holder.$name
        return value
    end
    @noinline function read_maybe_$name(holder::Union{Nothing,Holder})
        value = holder.$name
        return value
    end
    @noinline function read_symbol_$name(holder::Holder)
        return getfield(holder, :$name)
    end
    @noinline function use_$name(holder::Holder, way::String)
        if way == "known"
            read_$name(holder)
        elseif way == "open"
            read_open_$name(get_open(holder))
        elseif way == "maybe"
            read_maybe_$name(holder)
        elseif way == "symbol"
            read_symbol_$name(holder)
        elseif way == "name"
            read_name(holder, Symbol("$name"))
        elseif way == "open name"
            read_open_name(get_open(holder), Symbol("$name"))
        end
        return "a value"
    end
    @noinline function ask_$name(holder::Holder)
        open = get_open(holder)
        return string(isdefined(holder, :$name), isdefined(open, :$name), is_defined(holder, Symbol("$name")), is_name_defined(open, Symbol("$name")))
    end
    function read_new_$name(way::String)
        return use_$name(Holder(1), way)
    end
    function read_written_$name(way::String)
        holder = Holder(1)
        before = ask_$name(holder)
        caught = ""
        try
            caught = use_$name(holder, way)
        catch exception
            caught = string(exception isa UndefRefError)
        end
        holder.$name = $value
        return string(before, " ", caught, " ", ask_$name(holder), " ", use_$name(holder, way), " ", holder.count)
    end
    """

const EMPTY_FIELD_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Label <: Shape
        size::Int
        title::String
    end
    mutable struct Cell
        value::String
        is_valid::Bool
        function Cell()
            cell = new()
            cell.is_valid = false
            return cell
        end
    end
    mutable struct Holder
        count::Int
    $(join(("    $name::$type" for (name, type, _) in EMPTY_FIELDS), '\n'))
        function Holder(count::Int)
            return new(count)
        end
    end
    # A struct with the same names of fields whose `new` fills them all, so the check of an open use depends on the object.
    mutable struct Full
        text::String
        note::Any
    end
    @noinline function get_open(value)
        return value
    end
    @noinline function read_name(holder::Holder, name::Symbol)
        return getfield(holder, name)
    end
    @noinline function read_open_name(holder, name::Symbol)
        return getfield(holder, name)
    end
    @noinline function is_defined(holder::Holder, name::Symbol)
        return isdefined(holder, name)
    end
    @noinline function is_name_defined(value, name::Symbol)
        return isdefined(value, name)
    end
    $(join(make_field_functions.(EMPTY_FIELDS)))
    function use_cell(text::String)
        cell = Cell()
        shown = string(isdefined(cell, :value), isdefined(cell, :is_valid), isdefined(cell, :depth), cell.is_valid, isdefined(cell, Symbol(text)))
        cell.value = text
        return string(shown, isdefined(cell, :value), cell.value, isdefined(cell, Symbol(text)))
    end
    function use_full(text::String)
        full = Full(text, 5)
        return string(read_open_text(full), read_open_note(full) === 5, isdefined(full, :text), is_name_defined(full, Symbol(text)))
    end
    """

const READ_WAYS = ["known", "open", "maybe", "symbol", "name", "open name"]

@testset "a read of a field without a value throws, and `isdefined` says whether the field has one" begin
    calls = [["read_$(kind)_$name" => way for (name, _, _) in EMPTY_FIELDS for kind in ("new", "written") for way in READ_WAYS];
             [call => text for call in ("use_cell", "use_full") for text in ("value", "text", "")]]
    program = compile_program(EMPTY_FIELD_PROGRAM)
    @test find_differences(program, EMPTY_FIELD_PROGRAM, calls) == []
    withenv(() -> (@test find_differences(program, EMPTY_FIELD_PROGRAM, calls) == []), SEARCH_AT_EACH_VALUE...)
    read(call, way) = only(run_calls(program, [call => way])).text
    @test [read("read_new_text", way) for way in READ_WAYS] == fill("the program reads the field `text` of Holder before its first write", 6)
    @test read("read_written_label", "known") == "falsefalsefalsefalse true truetruetruetrue a value 1"
    @test read("use_cell", "value") == "falsetruefalsefalsefalsetruevaluetrue"
end

# An open read of an element asks the same question about the value at its place as an open read of a field.
const EMPTY_ELEMENT_PROGRAM = TEXT_FUNCTIONS * """
    @noinline function get_open(value)
        return value
    end
    function read_type(text::String)
        types = Vector{DataType}(undef, 1)
        if text == "known"
            return string(types[1] === Int)
        elseif text == "open"
            return string(get_open(types)[1] === Int)
        elseif text == "written"
            types[1] = Int
            return string(types[1] === Int, get_open(types)[1] === Int)
        end
        return ""
    end
    """

@testset "an element of the type `DataType` can be without a value" begin
    program = compile_program(EMPTY_ELEMENT_PROGRAM)
    @test find_differences(program, EMPTY_ELEMENT_PROGRAM, ["read_type" => way for way in ("known", "open", "written")]) == []
end

# Julia gives any bits for a number without a value, and the language gives 0. A union of numbers without `Nothing` has no value there, where Julia has one.
const PLAIN_FIELD_PROGRAM = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        y::Float64
    end
    mutable struct Plain
        number::Int
        small::UInt8
        rate::Float64
        flag::Bool
        letter::Char
        point::Point
        size::Tuple{Int,Bool}
        nothing_first::Union{Nothing,Int}
        two::Union{Int,Float64}
        function Plain()
            return new()
        end
    end
    function read_plain(text::String)
        plain = Plain()
        if text == "two"
            return string(plain.two === 5)
        end
        return string(plain.number, " ", plain.small, " ", plain.rate, " ", plain.flag, " ", UInt32(plain.letter), " ", plain.point.x, " ", plain.point.y, " ", plain.size[1], " ",
                      plain.size[2], " ", plain.nothing_first === nothing, " ", isdefined(plain, :two))
    end
    function ask_plain(text::String)
        plain = Plain()
        name = Symbol(text)
        return string(isdefined(plain, :number), isdefined(plain, :point), isdefined(plain, :size), isdefined(plain, :nothing_first), isdefined(plain, name))
    end
    """

@testset "a number without a value is 0" begin
    program = compile_program(PLAIN_FIELD_PROGRAM)
    @test find_differences(program, PLAIN_FIELD_PROGRAM, ["ask_plain" => text for text in ("number", "small", "rate", "flag", "letter", "point", "size", "nothing_first", "none")]) == []
    results = run_calls(program, ["read_plain" => "", "read_plain" => "two", "ask_plain" => "two"])
    @test [result.text for result in results] == ["0 0 0.0 false 0 0 0.0 0 false true false", "the program reads the field `two` of Plain before its first write",
                                                 "truetruetruetruefalse"]
end

# Fault 68: the search for an address in a type went around without an end when a struct comes back in itself through a union. Julia keeps such a value by its address, so
# a field or an element without a value is empty and not `nothing`. A type that is only deep has no address.
const CIRCLE_PROGRAM = TEXT_FUNCTIONS * """
    struct Node
        size::Int
        next::Union{Nothing,Node}
    end
    struct Left{T}
        other::Union{Nothing,T}
    end
    struct Right
        other::Union{Nothing,Left{Right}}
    end
    struct Deep{T}
        value::T
    end
    struct Twice
        first::Deep{Int}
        second::Deep{Int}
    end
    mutable struct Holder
        node::Union{Nothing,Node}
        left::Union{Nothing,Left{Right}}
        right::Union{Nothing,Right}
        deep::Union{Nothing,DEEP}
        twice::Union{Nothing,Twice}
        function Holder()
            return new()
        end
    end
    mutable struct Item
        next::Union{Nothing,Item}
        function Item()
            return new()
        end
    end
    function ask_field(text::String)
        return string(isdefined(Holder(), Symbol(text)))
    end
    function read_field(text::String)
        holder = Holder()
        if text == "node"
            return string(holder.node === nothing)
        elseif text == "left"
            return string(holder.left === nothing)
        elseif text == "right"
            return string(holder.right === nothing)
        elseif text == "deep"
            return string(holder.deep === nothing)
        elseif text == "twice"
            return string(holder.twice === nothing)
        end
        return string(Item().next === nothing)
    end
    function read_element(text::String)
        if text == "node"
            return string(Vector{Union{Nothing,Node}}(undef, 1)[1] === nothing)
        elseif text == "left"
            return string(Vector{Union{Nothing,Left{Right}}}(undef, 1)[1] === nothing)
        elseif text == "right"
            return string(Vector{Union{Nothing,Right}}(undef, 1)[1] === nothing)
        elseif text == "deep"
            return string(Vector{Union{Nothing,DEEP}}(undef, 1)[1] === nothing)
        elseif text == "twice"
            return string(Vector{Union{Nothing,Twice}}(undef, 1)[1] === nothing)
        end
        return string(Vector{Union{Nothing,Item}}(undef, 1)[1] === nothing)
    end
    """

@testset "a struct that comes back in itself through a union has an address, so its place without a value is empty" begin
    text = replace(CIRCLE_PROGRAM, "DEEP" => "Deep{Deep{Deep{Deep{Deep{Deep{Deep{Deep{Deep{Int}}}}}}}}}")
    program = compile_program(text)
    calls = [name => type for name in ("ask_field", "read_field", "read_element") for type in ("node", "left", "right", "deep", "twice", "item")]
    @test find_differences(program, text, calls) == []
    withenv(() -> (@test find_differences(program, text, calls) == []), SEARCH_AT_EACH_VALUE...)
    @test [type => only(run_calls(program, ["ask_field" => type])).text for type in ("node", "left", "right", "deep", "twice")] ==
          ["node" => "false", "left" => "false", "right" => "false", "deep" => "true", "twice" => "true"]
    # Julia knows no struct before its definition, so only the language has two structs that name each other.
    make_pair(kind, body) = ask_about("$kind A\n b::Union{Nothing,B}\nend\nstruct B\n a::Union{Nothing,A}\nend\nfunction $body\nend")
    @test find_errors(make_pair("struct", "make_list()\n return Vector{Union{Nothing,A}}(undef, 1)")) == []
    @test find_errors(make_pair("mutable struct", "A()\n return new()")) == []
    @test find_errors(make_pair("struct", "A()\n return new()")) == [("A()", 2, "`new` leaves the field b of A without a value, which only a `mutable struct` permits")]
end

# The `new` of a struct with type parameters stands in the text one time, and the type of the field says whether a read of it has the check.
const TYPE_PARAMETER_EMPTY_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Slot{T}
        value::T
        is_valid::Bool
        others::Vector{T}
        function Slot{T}() where {T}
            slot = new{T}()
            slot.is_valid = false
            return slot
        end
    end
    @noinline function get_value(slot::Slot{T})::T where {T}
        return slot.value
    end
    @noinline function get_others(slot::Slot{T})::Vector{T} where {T}
        return slot.others
    end
    @noinline function get_open_value(slot::Slot)
        return slot.value
    end
    @noinline function has_value(slot::Slot{T}) where {T}
        return isdefined(slot, :value)
    end
    @noinline function set_value!(slot::Slot{T}, value::T) where {T}
        slot.value = value
        return slot
    end
    function use_text(text::String)
        slot = Slot{String}()
        shown = string(has_value(slot), slot.is_valid)
        if text == "read"
            return get_value(slot)
        elseif text == "open"
            return string(get_open_value(slot) === nothing)
        elseif text == "others"
            return string(length(get_others(slot)))
        end
        return string(shown, get_value(set_value!(slot, text)), has_value(slot), isdefined(slot, :others))
    end
    function use_number(text::String)
        slot = Slot{Int}()
        shown = string(has_value(slot), has_value(Slot{Any}()), has_value(Slot{Union{Nothing,Int}}()), isdefined(slot, :others))
        if text == "others"
            return string(length(get_others(slot)))
        end
        return string(shown, get_value(set_value!(slot, 5)))
    end
    """

@testset "a struct with a field of a type that the program does not have can be the type of an empty field" begin
    for kind in ("struct", "mutable struct"), type in ("Union{Nothing,Inner}", "Union{Nothing,Tuple{Int,Inner}}", "Inner", "Union{Nothing,Missing2}", "Vector{Inner}")
        messages = [(slot, message) for (slot, _, message) in find_errors(ask_about("""
            struct Inner
                value::Missing2
            end
            $kind Outer
                size::Int
                inner::$type
                function Outer()
                    return new(1)
                end
            end
            function read_inner(outer::Outer)
                return outer.inner
            end
            """))]
        @test any(((slot, message),) -> slot == "Inner" && contains(message, "Missing2"), messages)
    end
end

@testset "a field without a value of a struct with type parameters" begin
    program = compile_program(TYPE_PARAMETER_EMPTY_PROGRAM)
    calls = [call => text for call in ("use_text", "use_number") for text in ("read", "open", "others", "a")]
    @test find_differences(program, TYPE_PARAMETER_EMPTY_PROGRAM, calls) == []
    withenv(() -> (@test find_differences(program, TYPE_PARAMETER_EMPTY_PROGRAM, calls) == []), SEARCH_AT_EACH_VALUE...)
    @test only(run_calls(program, ["use_text" => "read"])).text == "the program reads the field `value` of Slot{String} before its first write"
end

"Whether the code of a function has a call for a fault."
has_check(program, slot) = occursin("i64 $(Compiler.FAULT_UNDEFINED)", get_answer(program, Compiler.ASK_CODE, slot))

@testset "only a field that some `new` leaves empty has a check at its read" begin
    make_program(inner) = ask_about("""
        mutable struct Part
            first::String
            second::String
            size::Int
        end
        $inner
        function get_first(part::Part)
            return part.first
        end
        function get_second(part::Part)
            return part.second
        end
        function get_size(part::Part)
            return part.size
        end
        """)
    find_checks(inner) = [has_check(make_program(inner), "$name(Part)") for name in ("get_first", "get_second", "get_size")]
    @test find_checks("") == [false, false, false]
    @test find_checks("function Part(first::String)\n return new(first, \"\", 0)\nend") == [false, false, false]
    @test find_checks("function Part(first::String)\n return new(first)\nend") == [false, true, false]
    @test find_checks("function Part()\n return new()\nend\nfunction Part(first::String)\n return new(first, \"\", 0)\nend") == [true, true, false]
end

# A `global` in a struct names a function whose methods can call `new`, so a field is also empty after such a `new`. The method of another struct with the same function fills its own fields.
const GLOBAL_EMPTY_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Raw
        size::Int
        items::Vector{Int}
        global make_raw
        make_raw(size) = new(size)
        make_raw(size, items) = new(size, items)
        Raw(size) = new(size, [size])
    end
    mutable struct Chain{T}
        value::T
        next::T
        global make_chain(value::T) where {T} = new{T}(value)
        global make_same(::Type{Chain{T}}, value::T) where {T} = new{T}(value)
    end
    mutable struct Whole
        value::String
        next::String
        global make_same(::Type{Whole}, value::String) = new(value, value)
    end
    function read_raw(text::String)
        raw = text == "empty" ? make_raw(3) : text == "given" ? make_raw(3, [1, 2]) : Raw(3)
        shown = string(raw.size, isdefined(raw, :items))
        return string(shown, length(raw.items))
    end
    function read_chain(text::String)
        chain = make_chain(text)
        shown = string(chain.value, isdefined(chain, :next), isdefined(make_chain(1), :next))
        if text != "empty"
            chain.next = "after"
        end
        return string(shown, chain.next)
    end
    function read_same(text::String)
        whole = make_same(Whole, text)
        return string(whole.next, isdefined(whole, :next), isdefined(make_same(Chain{String}, text), :next), text == "empty" ? make_same(Chain{String}, text).next : "")
    end
    """

@testset "a `new` in a method of a function that a `global` names leaves a field empty" begin
    program = compile_program(GLOBAL_EMPTY_PROGRAM)
    calls = [call => text for call in ("read_raw", "read_chain", "read_same") for text in ("empty", "given", "")]
    @test find_differences(program, GLOBAL_EMPTY_PROGRAM, calls) == []
    withenv(() -> (@test find_differences(program, GLOBAL_EMPTY_PROGRAM, calls) == []), SEARCH_AT_EACH_VALUE...)
    @test only(run_calls(program, ["read_raw" => "empty"])).text == "the program reads the field `items` of Raw before its first write"
    find_checks(methods) = (program = ask_about("""
        mutable struct Part
            first::String
            second::String
            global make_part
        end
        $methods
        function get_second(part::Part)
            return part.second
        end
        """); has_check(program, "get_second(Part)"))
    @test [find_checks("Part.make_part(first::String) = new($values)") for values in ("first, first", "first")] == [false, true]
end

# The code after a `new` with an empty field fills the object, so the run checks the condition of the struct at the end of the method, or before the method gives the
# object to another one. A condition can ask whether a field has a value, and a write of this field checks it then.
const EMPTY_CONDITION_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct List
        count::Int
        items::Vector{Int}
        function List(count::Int)
            return new(count)
        end
        function List(count::Int, items::Vector{Int})
            return new(count, items)
        end
        function List(items::Vector{Int})
            list = new()
            list.items = items
            list.count = length(items)
            return list
        end
        function List(count::Int, is_given::Bool)
            list = new(count)
            if is_given
                read_count(list)
            end
            list.items = [1, 2]
            return list
        end
    end
    maintains(List, list -> list.count == 0 || isdefined(list, :items) && list.count == length(list.items))
    mutable struct Row
        count::Int
        items::Vector{Int}
        function Row()
            return new(0)
        end
        function Row(items::Vector{Int})
            row = new()
            row.items = items
            return row
        end
    end
    maintains(Row, row -> row.count <= length(row.items))
    @noinline function read_count(list::List)
        return list.count
    end
    @noinline function set_count!(list::List, count::Int)
        list.count = count
        return nothing
    end
    @noinline function set_items!(list::List, items::Vector{Int})
        list.items = items
        return nothing
    end
    function run_step(text::String)
        if text == "empty"
            return string(List(0).count)
        elseif text == "count alone"
            return string(List(2).count)
        elseif text == "all"
            return string(List(1, [5]).count)
        elseif text == "all wrong"
            return string(List(2, [5]).count)
        elseif text == "filled"
            return string(List([4, 5, 6]).count)
        elseif text == "filled later"
            return string(List(2, false).count)
        elseif text == "filled wrong"
            return string(List(3, false).count)
        elseif text == "given early"
            return string(List(2, true).count)
        elseif text == "set count"
            list = List(0)
            set_count!(list, 1)
            return string(list.count)
        elseif text == "set items"
            list = List(0)
            set_items!(list, [1])
            set_items!(list, Int[])
            return string(list.count, length(list.items))
        elseif text == "row"
            return string(length(Row([1]).items))
        elseif text == "empty row"
            return string(Row().count)
        end
        return "no step"
    end
    """

@testset "the condition of a struct whose `new` leaves a field empty holds at the end of the method" begin
    program = compile_program(EMPTY_CONDITION_PROGRAM)
    broken(method, value) = "`$method` broke `list.count == 0 || isdefined(list, :items) && list.count == length(list.items)` of `List`, with list = List($value)"
    steps = ["empty" => "0", "count alone" => broken("List(Int)", "2, #undef"), "all" => "1", "all wrong" => broken("List(Int, Vector{Int})", "2, [5]"), "filled" => "3",
             "filled later" => "2", "filled wrong" => broken("List(Int, Bool)", "3, [1, 2]"), "given early" => broken("List(Int, Bool)", "2, #undef"),
             "set count" => broken("set_count!(List, Int)", "1, #undef"), "set items" => "00", "row" => "1",
             "empty row" => "the program reads the field `items` of Row before its first write"]
    results = run_calls(program, ["run_step" => name for (name, _) in steps])
    @test [name => result.text for ((name, _), result) in zip(steps, results)] == steps
    holds = ["run_step" => name for (name, text) in steps if !occursin(" ", text)]
    @test find_differences(program, EMPTY_CONDITION_PROGRAM, holds) == []
    withenv(() -> (@test find_differences(program, EMPTY_CONDITION_PROGRAM, holds) == []), SEARCH_AT_EACH_VALUE...)
end

# The inner methods call closures of their own beside a `new` that leaves a field empty, and the struct has a condition.
const EMPTY_CLOSURE_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Cell
        size::Int
        text::String
        other::Union{Nothing,Cell}
        function Cell(size::Int)
            count = () -> size + 1
            cell = new(count())
            cell.text = "a"
            return cell
        end
        function Cell(size::Int, texts::Vector{String})
            cell = new(size)
            action = () -> push!(texts, "b")
            for index in 1:2
                action()
            end
            cell.text = texts[1]
            return cell
        end
        function Cell(size::Int, text::String)
            function count_down(rest::Int)::Int
                if rest == 0
                    return 0
                end
                return count_down(rest - 1) + 1
            end
            cell = new(count_down(size))
            cell.text = text
            return cell
        end
        function Cell(text::String)
            texts = String[]
            read = () -> texts[1]
            cell = new(1)
            try
                cell.text = read()
            catch exception
                cell.text = string("caught ", exception isa BoundsError, read === read, text)
            end
            return cell
        end
        function Cell(first::String, second::String)
            join = () -> string(first, second)
            cell = new(1)
            other = new(2)
            cell.text = join()
            other.text = string(join(), cell.text)
            cell.other = other
            return cell
        end
    end
    maintains(Cell, cell -> cell.size < 100)
    function describe(cell::Cell)
        return string(cell.size, " ", cell.text, " ", isdefined(cell, :other))
    end
    function use_cells(text::String)
        texts = String[]
        pair = Cell(text, "z")
        other = pair.other
        shown = ""
        if other !== nothing
            shown = describe(other)
        end
        return string(describe(Cell(1)), ", ", describe(Cell(1, texts)), length(texts), ", ", describe(Cell(3, text)), ", ", describe(Cell(text)), ", ", describe(pair), ", ", shown)
    end
    function use_broken(text::String)
        return string(Cell(99).size)
    end
    """

@testset "an inner method with a `new` that leaves a field empty calls a closure of its own beside a condition" begin
    program = compile_program(EMPTY_CLOSURE_PROGRAM)
    @test find_differences(program, EMPTY_CLOSURE_PROGRAM, ["use_cells" => "x"]) == []
    withenv(() -> (@test find_differences(program, EMPTY_CLOSURE_PROGRAM, ["use_cells" => "x"]) == []), SEARCH_AT_EACH_VALUE...)
    @test startswith(only(run_calls(program, ["use_broken" => ""])).text, "`Cell(Int)` broke `cell.size < 100` of `Cell`, with cell = Cell(100, ")
end

@testset "a condition reads no field of another object, also not by `isdefined`" begin
    find_messages(condition) = [message for (slot, _, message) in find_errors(ask_about("""
        mutable struct Other
            text::String
        end
        function Other()
            return new()
        end
        mutable struct Holder
            other::Other
            text::String
        end
        maintains(Holder, holder -> $condition)
        """)) if startswith(slot, "maintains")]
    @test find_messages("isdefined(holder, :text)") == []
    @test only(find_messages("isdefined(holder.other, :text)")) ==
          "a `maintains` reads only the fields and the arrays of holder, and this reads a value of the type Other, which can change without holder"
end

# Each print shows an empty field as `#undef`: the print of a struct that the compiler knows, and that of a value of an open type.
const EMPTY_PRINT_PROGRAM = TEXT_FUNCTIONS * """
    mutable struct Cell
        value::String
        is_valid::Bool
        function Cell()
            cell = new()
            cell.is_valid = false
            return cell
        end
    end
    mutable struct Tree
        size::Int
        parent::Union{Nothing,Tree}
        children::Vector{Tree}
        note
        name::Symbol
        pair::Tuple{String,Int}
        flag::Bool
        other::Union{Nothing,String}
        function Tree()
            tree = new(5)
            tree.flag = true
            return tree
        end
    end
    @noinline function get_open(value)
        return value
    end
    function show_cell(text::String)
        cell = Cell()
        shown = string(cell, " ", get_open(cell), " ", [cell], " ", (cell, 1), " ", Any[cell])
        cell.value = text
        return string(shown, " ", cell, " ", get_open(cell))
    end
    function show_tree(text::String)
        tree = Tree()
        shown = string(tree, " ", get_open(tree))
        tree.note = 1
        tree.children = [Tree()]
        tree.parent = tree
        return string(shown, " ", tree, " ", get_open(tree))
    end
    """

@testset "a print shows a field without a value as `#undef`" begin
    program = compile_program(EMPTY_PRINT_PROGRAM)
    @test find_differences(program, EMPTY_PRINT_PROGRAM, ["show_cell" => "a", "show_tree" => ""]) == []
    withenv(() -> (@test find_differences(program, EMPTY_PRINT_PROGRAM, ["show_cell" => "a", "show_tree" => ""]) == []), SEARCH_AT_EACH_VALUE...)
    @test startswith(only(run_calls(program, ["show_cell" => "a"])).text, "Cell(#undef, false) Cell(#undef, false) Cell[Cell(#undef, false)] ")
end

# A cell with the form of `ReactiveCell`, the cell of the editor of ProjecturEd: `new{T}()` leaves the value empty until the first read computes it, because no
# placeholder fits into each type. A read notes the cell that computes now as a reader, and a write makes the readers invalid.
const REACTIVE_CELL_PROGRAM = TEXT_FUNCTIONS * """
    struct Computation
        computation::Function
    end
    mutable struct ReactiveCell{T}
        value::T
        computation::Union{Nothing,Function}
        state::Symbol
        dependents::Union{Nothing,Vector{WeakRef}}
        function ReactiveCell{T}(value) where {T}
            return new{T}(value, nothing, :valid, nothing)
        end
        function ReactiveCell{T}(marker::Computation) where {T}
            cell = new{T}()
            if nothing isa T
                cell.value = nothing
            end
            cell.computation = marker.computation
            cell.state = :invalid
            cell.dependents = nothing
            return cell
        end
    end
    struct Observer
        cells::Vector{ReactiveCell}
    end
    function add_dependent!(cell::ReactiveCell, reader::ReactiveCell)
        dependents = cell.dependents
        if dependents === nothing
            cell.dependents = [WeakRef(reader)]
        else
            push!(dependents, WeakRef(reader))
        end
        return
    end
    function invalidate_dependents!(cell::ReactiveCell)
        dependents = cell.dependents
        if dependents !== nothing
            cell.dependents = nothing
            for reference in dependents
                reader = reference.value
                if reader isa ReactiveCell && reader.state !== :invalid
                    reader.state = :invalid
                    invalidate_dependents!(reader)
                end
            end
        end
        return
    end
    function recompute!(observer::Observer, cell::ReactiveCell)
        computation = cell.computation
        if computation !== nothing
            push!(observer.cells, cell)
            try
                value = computation(observer)
                cell.value = value
                cell.state = :valid
            finally
                pop!(observer.cells)
            end
        end
        return
    end
    function read_cell!(observer::Observer, cell::ReactiveCell{T})::T where {T}
        if length(observer.cells) > 0
            add_dependent!(cell, observer.cells[end])
        end
        if cell.state !== :valid
            recompute!(observer, cell)
        end
        return cell.value
    end
    function write_cell!(cell::ReactiveCell{T}, value::T) where {T}
        if isdefined(cell, :value) && cell.value === value
            return
        end
        cell.computation = nothing
        cell.value = value
        cell.state = :valid
        invalidate_dependents!(cell)
        return
    end
    function describe_cell(cell::ReactiveCell)
        return string(isdefined(cell, :value), " ", cell.state, " ", cell.dependents === nothing, "; ")
    end
    function use_texts(text::String)
        observer = Observer(ReactiveCell[])
        source = ReactiveCell{String}(text)
        doubled = ReactiveCell{String}(Computation((reader::Observer) -> string(read_cell!(reader, source), read_cell!(reader, source))))
        size = ReactiveCell{Int}(Computation((reader::Observer) -> ncodeunits(read_cell!(reader, doubled))))
        shown = string(describe_cell(source), describe_cell(doubled), describe_cell(size))
        shown = string(shown, read_cell!(observer, size), " ", describe_cell(doubled), describe_cell(size))
        write_cell!(source, "new")
        shown = string(shown, describe_cell(source), describe_cell(doubled), describe_cell(size), doubled.value, " ")
        return string(shown, read_cell!(observer, size), " ", read_cell!(observer, doubled), " ", describe_cell(doubled))
    end
    function use_empty_value(text::String)
        cell = ReactiveCell{String}(Computation(reader -> text))
        caught = ""
        try
            caught = cell.value
        catch exception
            caught = string(exception isa UndefRefError)
        end
        option = ReactiveCell{Union{Nothing,String}}(Computation(reader -> text))
        write_cell!(cell, "written")
        return string(caught, " ", describe_cell(cell), cell.value, " ", describe_cell(option), option.value === nothing)
    end
    function use_failure(text::String)
        observer = Observer(ReactiveCell[])
        cell = ReactiveCell{Vector{Int}}(Computation(reader -> error(text)))
        caught = ""
        try
            caught = string(length(read_cell!(observer, cell)))
        catch exception
            caught = string(exception isa ErrorException, " ", length(observer.cells))
        end
        return string(caught, " ", describe_cell(cell))
    end
    """

@testset "a cell with the form of the reactive cell of the editor starts without a value and gets one at its first read" begin
    program = compile_program(REACTIVE_CELL_PROGRAM)
    calls = [call => text for call in ("use_texts", "use_empty_value", "use_failure") for text in ("a", "")]
    @test find_differences(program, REACTIVE_CELL_PROGRAM, calls) == []
    withenv(() -> (@test find_differences(program, REACTIVE_CELL_PROGRAM, calls) == []), SEARCH_AT_EACH_VALUE...)
    @test only(run_calls(program, ["use_empty_value" => "a"])).text == "true true valid true; written true invalid true; true"
end
