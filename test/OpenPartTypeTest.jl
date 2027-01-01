# The type of a use of a name when the value can be a struct or a tuple with names, as in `OpenPartTest`: all fields with the name have one type, no struct has the name, or the use stands at a place that needs
# a type that the compiler knows.

load_helpers("OpenPartPrograms")

# Each field `size` is an `Int` here, and no struct has an own `getproperty`.
const LABEL_STRUCTS = """
    abstract type Item end
    struct Label <: Item
        size::Int
        note::Union{Nothing,Int}
    end
    mutable struct Point <: Item
        size::Int
    end
    function hide(value)::Any
        return value
    end
    """
const LABEL_CALLS = ["show_type(get_size(hide((size = 1,))))", "show_type(get_size(hide((size = \"text\",))))", "show_type(get_size(hide((size = (1, 'a'),))))", "show_type(get_size(Label(4, nothing)))", "get_size(Point(5)) + 1",
                     "get_size(hide((size = 2.5,))) + 1", "string(hide((note = \"a\",)).note)", "string(hide(Label(1, nothing)).note)", "getfield(hide((note = \"a\",)), :note)", "getproperty(hide((note = 7, b = 1)), :note)",
                     "add_sizes(Any[Label(1, 2), (size = 2,), Point(3)])", "add_items(Item[Label(1, 2), Point(3)])", "change_size(Point(1), 5)", "change_size(Point(1), 5.0)"]
const LABEL_FUNCTIONS = """
    @noinline function get_size(layout)
        return layout.size
    end
    function show_type(value)
        return string(value, " ", typeof(value))
    end
    function add_sizes(items)
        total = 0
        for item in items
            total = total + item.size
        end
        return total
    end
    function add_items(items::Vector{Item})
        total = 0
        for item in items
            total = total + item.size
        end
        return total
    end
    function change_size(item, size)
        item.size = size
        return show_type(item.size)
    end
    """

@testset "a use takes a part of each type, also when all fields with the name have one type, copies of small functions: $has_copies" for has_copies in (true, false)
    @test find_part_differences(LABEL_STRUCTS * LABEL_FUNCTIONS, LABEL_CALLS; copy_limit = has_copies ? Compiler.COPY_LIMIT : 0) == []
end

"The types that the functions of a program with these structs give, where each function reads one field."
function find_read_types(structs)
    uses = ["Any" => "size", "Any" => "note", "NamedTuple" => "size", "Union{NamedTuple,Point}" => "size", "Item" => "size", "Item" => "note", "Union{Label,Point}" => "size"]
    program = ask_about(structs * join("function read_$index(item::$type)\n return item.$name\nend\n" for (index, (type, name)) in enumerate(uses)))
    answers = [Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "read_$index($type)")) for (index, (type, _)) in enumerate(uses)]
    types = [program.names.texts[answer.result_type] for answer in answers]
    free_program!(program)
    return types
end

@testset "a read gives `Any` when a tuple with names can be the value, and else the type of the fields" begin
    types = ["Any", "Any", "Any", "Any", "Int", "Union{Nothing,Int}", "Int"]
    @test find_read_types(LABEL_STRUCTS) == types
    # The first struct with an own `getproperty`, and one more type for a field, change the type of no read of a value of the type `Any`.
    own_struct = "struct Cell\n content::Any\nend\nfunction Base.getproperty(cell::Cell, name::Symbol)\n return getfield(cell, :content)\nend\n"
    @test find_read_types(LABEL_STRUCTS * own_struct) == types
    @test find_read_types(LABEL_STRUCTS * "struct Text\n size::String\nend\n") == types
end

# No tuple can change, so a write keeps the type of the fields, and the edit finds a value that fits none of them.
@testset "a write into a value of the type `Any` has the type of the fields" begin
    writes = ["item.size = \"a\"", "setproperty!(item, :size, \"a\")", "item.size = 1.0", "item.size = item.note"]
    program = ask_about(LABEL_STRUCTS * join("function write_$index(item)\n $write\n return 1\nend\n" for (index, write) in enumerate(writes)))
    @test [slot => message for (slot, _, message) in find_errors(program)] == ["write_$index(Any)" => "field size is Int, the value gives String" for index in 1:2]
    free_program!(program)
end

const MISSING_FUNCTIONS = """
    @noinline function get_width(layout)
        return layout.width
    end
    @noinline function get_width_or_nothing(layout::Union{Nothing,Label,@NamedTuple{width::Int}})
        return layout.width
    end
    @noinline function get_width_of_some(layout::Union{Nothing,NamedTuple})
        return layout.width
    end
    @noinline function call_button(controls)
        return controls.button("Load", 2; tooltip = "Load it")
    end
    function change_width(item)
        item.width = 3
        return item
    end
    function make_button(label, count; tooltip = "")
        return string(label, count, tooltip)
    end
    function take(compute)
        try
            return string(compute())
        catch exception
            if exception isa FieldError
                return string(exception.type, " has no ", exception.field)
            end
            return "a catch"
        end
    end
    """
const MISSING_CALLS = ["get_width(hide((width = 1,)))", "get_width(hide((height = \"a\", width = \"text\")))", "get_width(hide((width = nothing,)))", "take(() -> get_width(Label(1, 2)))", "take(() -> get_width(hide(nothing)))",
                       "take(() -> get_width(hide(7)))", "take(() -> get_width(hide(\"text\")))", "take(() -> get_width((height = 3,)))", "take(() -> get_width((1, 2)))", "get_width_or_nothing((width = 5,))",
                       "take(() -> get_width_or_nothing(Label(1, 2)))", "take(() -> get_width_or_nothing(nothing))", "get_width_of_some((width = 'a',))", "take(() -> get_width_of_some((height = 1,)))", "take(() -> get_width_of_some(nothing))",
                       "call_button((button = make_button,))", "take(() -> call_button(Label(1, 2)))", "take(() -> change_width(Point(1)))", "take(() -> change_width(hide(7)))"]

@testset "a field that no struct has gets a warning, and a tuple can have it, copies of small functions: $has_copies" for has_copies in (true, false)
    @test find_part_differences(LABEL_STRUCTS * MISSING_FUNCTIONS, MISSING_CALLS; copy_limit = has_copies ? Compiler.COPY_LIMIT : 0) == []
end

const WAY_STRUCTS = """
    struct Item
        own_size::Int
        own_name::String
        own_items::Vector{Any}
        own_flag::Bool
        own_rate::Float64
        own_task::Task
    end
    struct Own
        part::Any
    end
    const OWN_LIBC = "libc.so.6"
    function hide(value)::Any
        return value
    end
    """
const WAY_ITEM = "Item(3, \"12\", Any[4, 5], true, 0.0625, schedule(Task(() -> 7)))"
const WAY_TUPLE = "(own_size = 3, own_name = \"12\", own_items = Any[4, 5], own_flag = true, own_rate = 0.0625, own_task = schedule(Task(() -> 7)))"
const WAY_CALLS = ["use($WAY_ITEM)", "use($WAY_TUPLE)"]

make_way_function(body) = "function use(item)\n $(replace(body, "\n" => "\n "))\nend"

const COUNT_ERROR = "the count of a new array needs a value of an exact type"
const OPEN_CALL_ERROR = "it selects its method when the program runs; test each value of an open type with `isa` first, or write its type behind it"
# Each function has a value of an open type at a place that needs a type that the compiler knows. A row has the function, its error, the change that the error asks for, some calls, and the result of the changed function.
const WAY_ROWS = [
    (make_way_function("return length(Vector{Int}(undef, item.own_size))"), "$COUNT_ERROR, the value gives Any; write its type, as in `item.own_size::Int`", "item.own_size" => "item.own_size::Int", WAY_CALLS, "3"),
    (make_way_function("return length(Vector{Int}(undef, item.own_items[1]))"), "$COUNT_ERROR, getindex(Any, Int) gives Any; write its type, as in `item.own_items[1]::Int`", "item.own_items[1]" => "item.own_items[1]::Int", WAY_CALLS, "4"),
    (make_way_function("return length(Vector{Int}(undef, hide(3)))"), "$COUNT_ERROR, hide(Any) gives Any; write its type, as in `(…)::Int`", "hide(3)" => "(hide(3))::Int", WAY_CALLS, "3"),
    (make_way_function("return length(Vector{Int}(undef, item.own_size + 1))"), "$COUNT_ERROR, +(Any, Int) gives Any; write the type of `item.own_size` behind it with `::`", "item.own_size" => "item.own_size::Int", WAY_CALLS, "4"),
    (make_way_function("return length(Vector{Int}(undef, 2 * (hide(item).own_size + 1)))"), "$COUNT_ERROR, *(Int, Any) gives Any; write the type of each value of an open type in it with `::`",
     "hide(item).own_size" => "hide(item).own_size::Int", WAY_CALLS, "8"),
    (make_way_function("size = item.own_size\nreturn length(Vector{Int}(undef, size))"), "$COUNT_ERROR, size gives Any; test it with `isa` first", "return" => "return !(size isa Int) ? 0 :", WAY_CALLS, "3"),
    (make_way_function("total = 0\nfor (a, b) in zip([1, 2], item.own_items)\n total += a * b::Int\nend\nreturn total"), "`zip` needs a value of an exact type, the value gives Any; write its type behind it with `::`",
     "item.own_items" => "item.own_items::Vector{Any}", WAY_CALLS, "14"),
    (make_way_function("return reinterpret(UInt64, item.own_rate * 16)"), "reinterpret needs a value of an exact type, *(Any, Int) gives Any; write the type of `item.own_rate` behind it with `::`",
     "item.own_rate" => "item.own_rate::Float64", WAY_CALLS, "4607182418800017408"),
    (make_way_function("return reinterpret(UInt64, item.own_flag ? item.own_rate : 2.0)"), "reinterpret needs a value of an exact type, the value gives Any; put it into parentheses, and write its type behind them with `::`",
     "item.own_flag ? item.own_rate : 2.0" => "(item.own_flag ? item.own_rate : 2.0)::Float64", WAY_CALLS, "4589168020290535424"),
    (make_way_function("sleep(item.own_rate)\nreturn 1"), "sleep needs a number of seconds, the value gives Any; write its type behind it with `::`", "item.own_rate" => "item.own_rate::Float64", WAY_CALLS, "1"),
    (make_way_function("rate = item.own_rate\nsleep(rate)\nreturn 1"), "sleep needs a number of seconds, rate gives Any; test it with `isa` first", "sleep(rate)" => "rate isa Float64 && sleep(rate)", WAY_CALLS, "1"),
    (make_way_function("errormonitor(item.own_task)\nreturn 1"), "errormonitor needs a value of an exact type, the value gives Any; write its type, as in `item.own_task::Task`", "item.own_task" => "item.own_task::Task", WAY_CALLS, "1"),
    (make_way_function("return Int(ccall((:abs, OWN_LIBC), Cint, (Cint,), item.own_size))"), "C needs Int32, the value gives Any; change it into this type, as in `Int32(item.own_size)`",
     "item.own_size" => "Int32(item.own_size)", WAY_CALLS, "3"),
    (make_way_function("return Int(ccall((:abs, OWN_LIBC), Cint, (Cint,), item.own_size + 1))"), "C needs Int32, +(Any, Int) gives Any; change it into this type, as in `Int32(…)`",
     "item.own_size + 1" => "Int32(item.own_size + 1)", WAY_CALLS, "4"),
    (make_way_function("return Int(ccall((:strlen, OWN_LIBC), Csize_t, (Ptr{UInt8},), item.own_name))"), "C needs Ptr{UInt8}, the value gives Any; write its type behind it with `::`",
     "item.own_name" => "item.own_name::String", WAY_CALLS, "2"),
    (make_way_function("name = item.own_name\nreturn Int(ccall((:strlen, OWN_LIBC), Csize_t, (Ptr{UInt8},), name))"), "C needs Ptr{UInt8}, name gives Any; test it with `isa` first", "return" => "return !(name isa String) ? 0 :", WAY_CALLS, "2"),
    ("function use(item, count::Int = item.own_size)\n return count\nend", "the argument count needs Int, the value gives Any; write its type, as in `item.own_size::Int`", "item.own_size" => "item.own_size::Int", WAY_CALLS, "3"),
    ("function use(item; count::Int = item.own_size)\n return count\nend", "the keyword count needs Int, the value gives Any; write its type, as in `item.own_size::Int`", "item.own_size" => "item.own_size::Int", WAY_CALLS, "3"),
    ("function test_flag()\n return hide(true)\nend", "a test gives a Bool, test_flag() gives Any; write `::Bool` behind its arguments", "test_flag()" => "test_flag()::Bool", ["test_flag()"], "true"),
    ("function Base.isequal(a::Own, b::Own)\n return a.part.own_flag\nend", "a method of `Base.isequal` gives a Bool, the value gives Any; write `::Bool` behind its arguments", "b::Own)" => "b::Own)::Bool",
     ["isequal(Own($WAY_ITEM), Own(1))", "isequal(Own($WAY_TUPLE), Own(1))"], "true"),
    (make_way_function("requires(item.own_size > 0)\nreturn 1"), "a `requires` keeps `!writes` of `condition`, and the compiler can not say what this call changes: $OPEN_CALL_ERROR", "item.own_size" => "item.own_size::Int", WAY_CALLS, "1"),
    (make_way_function("count = 0\nwhile count < 3\n declares(ends(measure = item.own_size - count))\n count += 1\nend\nreturn count"),
     "the measure needs a value of an exact type, -(Any, Int) gives Any; write the type of `item.own_size` behind it with `::`", "item.own_size" => "item.own_size::Int", WAY_CALLS, "3"),
    (make_way_function("declares(ends(depth = item.own_size))\nreturn 1"), "the depth is a number from 1 to $(Compiler.LARGEST_DEPTH), or a constant with such a number", "item.own_size" => "5", WAY_CALLS, "1"),
    (make_way_function("keeps(keeps_nothing)\nreturn item.own_size + 1"), "`use(Any)` keeps `keeps_nothing`, and the compiler can not say who holds an object of an argument after this call: $OPEN_CALL_ERROR",
     "item.own_size" => "item.own_size::Int", WAY_CALLS, "4"),
    (make_way_function("keeps(keeps_nothing)\nreturn item.own_size"), "`use(Any)` keeps `keeps_nothing`, and the result can be or hold an object of an argument; when it is a number, write its type, as in `item.own_size::Int`",
     "item.own_size" => "item.own_size::Int", WAY_CALLS, "3"),
    (make_way_function("keeps(keeps_nothing)\nreturn getfield(item, :own_size)"), "`use(Any)` keeps `keeps_nothing`, and the result can be or hold an object of an argument; when it is a number, write its type, as in `(…)::Int`",
     "getfield(item, :own_size)" => "(getfield(item, :own_size))::Int", WAY_CALLS, "3"),
    # The read makes a value before a type behind it can help, so the object needs a type.
    (make_way_function("keeps(!makes)\nreturn item.own_size"), "`use(Any)` keeps `!makes`, and the read of the field `own_size` can take memory, because the exact type of `item` is not known; write the type of `item`",
     "(item)" => "(item::Item)", ["use($WAY_ITEM)"], "3"),
    (make_way_function("declares(!makes)\nreturn getfield(item, :own_size)"),
     "the read of a field can take memory, because the exact type of `item` is not known, and the method declares `!makes`; write the type of `item`", "(item)" => "(item::Item)", ["use($WAY_ITEM)"], "3"),
    (make_way_function("declares(!makes)\nreturn hide(item).own_size"),
     "the read of the field `own_size` can take memory, because the exact type of its object is not known, and the method declares `!makes`; write the type of the object", "hide(item)" => "(hide(item)::Item)", ["use($WAY_ITEM)"], "3")]

@testset "the error of a value of an open type names a way out that works" begin
    # Each function gets a name of its own.
    name_use(text, index) = replace(text, "use(" => "use_$index(")
    refused = [name_use(definition, index) * "\n" for (index, (definition, _...)) in enumerate(WAY_ROWS)]
    program = ask_about(PART_LIBRARY * WAY_STRUCTS * join(refused))
    @test sort([message for (_, _, message) in find_errors(program)]) == sort([name_use(message, index) for (index, (_, message, _...)) in enumerate(WAY_ROWS)])
    free_program!(program)
    changed = [replace(definition, change) for (definition, (_, _, change, _...)) in zip(refused, WAY_ROWS)]
    @test all(changed .!= refused)
    calls = [(name_use(call, index), result) for (index, (_, _, _, calls, result)) in enumerate(WAY_ROWS) for call in calls]
    text = WAY_STRUCTS * join(changed) * join("function run_$index(text::String)\n return string($call)\nend\n" for (index, (call, _)) in enumerate(calls))
    compiled = compile_program(PART_LIBRARY * text)
    runs = ["run_$index" => "a" for index in eachindex(calls)]
    @test [call => result.text for ((call, _), result) in zip(calls, run_calls(compiled, runs))] == [call => result for (call, result) in calls]
    @test find_differences(compiled, text, runs) == []
end

@testset "the facts of these uses say where their code takes memory" begin
    text, _ = make_call_program(LABEL_STRUCTS * LABEL_FUNCTIONS, ["string($call)" for call in LABEL_CALLS])
    @test find_memory_differences(ask_about(PART_LIBRARY * text)) == []
end
