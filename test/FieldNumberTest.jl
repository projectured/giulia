# `getfield(x, i)` and `isdefined(x, i)` with the number of a field. Each run is compared with stock Julia, with a number in the text and with one that is a value, for a value
# whose type the compiler knows and for one that only the run knows. The names of the parts of a tuple are their numbers.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText", "OpenStep")

const FIELD_NUMBER_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
        text::String
    end
    struct Point
        x::Int
        y::Int
    end
    struct Empty <: Item
    end
    mutable struct Cell{T}
        next::Union{Nothing,Label}
        value::T
        function Cell{T}() where {T}
            return new{T}(nothing)
        end
        function Cell{T}(value) where {T}
            return new{T}(nothing, value)
        end
    end
    struct Holder
        items::Vector{Int}
        item::Item
        pair::Tuple{Any,Int}
        size::@NamedTuple{width::Int,height::Float64}
        type::DataType
        value
    end
    function make_label()
        return Label(3, "three")
    end
    function make_holder()
        return Holder([1, 2], make_label(), ("a", 6), (width = 1, height = 2.5), Int, :a)
    end
    # The text of a value of the program.
    function tell(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Symbol
            return string(":", value)
        elseif value isa Bool || value isa Float64
            return string(value)
        elseif value === nothing
            return "nothing"
        elseif value isa Label
            return string("Label ", value.size, value.text)
        elseif value isa Tuple
            text = "("
            for part in value
                text = string(text, tell(part), ",")
            end
            return string(text, ")")
        elseif value isa NamedTuple
            return string("names ", tell(value[1]))
        elseif value isa Vector{Int}
            return string("array ", length(value))
        elseif value === Int
            return "Int"
        end
        return "another value"
    end
    function describe(exception)::String
        if exception isa BoundsError
            return string("BoundsError ", tell(exception.a), " ", exception.i isa Int, " ", tell(exception.i))
        elseif exception isa UndefRefError
            return "UndefRefError"
        end
        return "another exception"
    end
    @noinline function get_open(value)
        return value
    end
    """

const GETFIELD_NUMBER_PROGRAM = FIELD_NUMBER_PROGRAM * """
    @noinline function read_open(value, number::Int)
        return getfield(value, number)
    end
    @noinline function read_item(item::Item, number::Int)
        return getfield(item, number)
    end
    @noinline function read_label(label::Label, number::Int)
        return getfield(label, number)
    end
    @noinline function read_holder(holder::Holder, number::Int)
        return getfield(holder, number)
    end
    @noinline function read_point(point::Point, number::Int)
        return getfield(point, number)
    end
    @noinline function read_maybe(label::Union{Nothing,Label}, number::Int)
        return getfield(label, number)
    end
    @noinline function read_label_or_pair(value::Union{Label,Tuple{Int,Int}}, number::Int)
        return getfield(value, number)
    end
    @noinline function read_pair(pair::Tuple{Int,String}, number::Int)
        return getfield(pair, number)
    end
    @noinline function read_size(size::@NamedTuple{width::Int,height::Float64}, number::Int)
        return getfield(size, number)
    end
    @noinline function read_tuple(parts::Tuple, number::Int)
        return getfield(parts, number)
    end
    @noinline function read_cell(cell::Cell{Int}, number::Int)
        return getfield(cell, number)
    end
    @noinline function read_text_cell(cell::Cell{String}, number::Int)
        return getfield(cell, number)
    end
    function tell_all(x::T) where {T}
        text = string(fieldcount(T))
        for number in 1:fieldcount(T)
            text = string(text, " ", tell(getfield(x, number)))
        end
        return text
    end
    function get_second(x::T) where {T}
        return getfield(x, 2)
    end
    function run_written(text::String)
        label, holder = make_label(), make_holder()
        open, maybe = get_open(label), Cell{Int}(5).next
        shown = string(getfield(label, 1) + 1, getfield(label, 2), length(getfield(holder, 1)), tell(getfield(holder, 2)), getfield(holder, 3)[2], getfield(holder, 4).height)
        return string(shown, tell(getfield(open, 2)), getfield((1, "b"), 2), getfield((width = 3, height = 4), 1) + 1, getfield(Cell{Int}(5), 2) + 1, getfield(Cell{String}("c"), 2),
                      tell(getfield(get_open((1, 2.5)), 2)), tell(getfield(holder, 6)), get_second(label), get_second(Point(1, 2)), get_second((1, 7)), getfield(holder, 5) === Int)
    end
    function run_numbers(text::String)
        number = ncodeunits(text) - 2
        shown = ""
        values = Any[make_label(), Point(7, 8), make_holder(), Empty(), Cell{Int}(5), Cell{String}(), Cell{String}("b"), 5, "text", nothing, :size, 1.5, true, (), (1, 2.5, "c"),
                     (width = 3, height = "four"), ErrorException("a")]
        for value in values
            try
                shown = string(shown, tell(read_open(value, number)), ";")
            catch exception
                shown = string(shown, describe(exception), ";")
            end
            shown = string(shown, isdefined(value, number), ";")
        end
        return shown
    end
    function run_known(text::String)
        number = ncodeunits(text) - 2
        shown = ""
        for index in 1:13
            try
                if index == 1
                    shown = string(shown, tell(read_label(make_label(), number)), ";")
                elseif index == 2
                    shown = string(shown, tell(read_holder(make_holder(), number)), ";")
                elseif index == 3
                    shown = string(shown, read_point(Point(7, 8), number) + 1, ";")
                elseif index == 4
                    shown = string(shown, tell(read_maybe(make_label(), number)), ";")
                elseif index == 5
                    shown = string(shown, tell(read_maybe(nothing, number)), ";")
                elseif index == 6
                    shown = string(shown, tell(read_label_or_pair(make_label(), number)), ";")
                elseif index == 7
                    shown = string(shown, tell(read_label_or_pair((8, 9), number)), ";")
                elseif index == 8
                    shown = string(shown, tell(read_pair((1, "b"), number)), ";")
                elseif index == 9
                    shown = string(shown, tell(read_size((width = 1, height = 2.5), number)), ";")
                elseif index == 10
                    shown = string(shown, tell(read_tuple((1, "b", :c), number)), ";")
                elseif index == 11
                    shown = string(shown, tell(read_cell(Cell{Int}(5), number)), ";")
                elseif index == 12
                    shown = string(shown, tell(read_text_cell(Cell{String}(), number)), ";")
                else
                    shown = string(shown, tell(read_item(make_label(), number)), ";")
                end
            catch exception
                shown = string(shown, describe(exception), ";")
            end
        end
        return shown
    end
    function run_type_parameters(text::String)
        shown = string(tell_all(make_label()), tell_all(make_holder()), tell_all(Point(1, 2)), tell_all(5), tell_all((1, "b")), tell_all(Empty()), tell_all((width = 1, height = 2)))
        for index in 1:3
            try
                if index == 1
                    get_second(Empty())
                elseif index == 2
                    get_second(5)
                else
                    get_second((1,))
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
            holder = Holder([index, index], Label(index, string(index)), (string(index), index), (width = index, height = 0.5), Int, string(index))
            push!(items, read_open(holder, 1))
            push!(items, read_holder(holder, 2))
            push!(items, read_open(holder, 3))
            push!(items, read_holder(holder, 4))
        end
        GC.gc()
        shown = ""
        for item in items
            shown = string(shown, tell(item))
        end
        return shown
    end
    function run_defined(text::String)
        number = ncodeunits(text) - 2
        label, cell, open = make_label(), Cell{String}(), get_open(Cell{String}())
        shown = string(isdefined(label, 1), isdefined(label, 3), isdefined(label, 0), isdefined(cell, 1), isdefined(cell, 2), isdefined(cell, 3), isdefined(open, 1), isdefined(open, 2))
        shown = string(shown, isdefined([1], 1), isdefined([1], 2), isdefined([1], 3), isdefined((1, 2), 2), isdefined((1, 2), 3), isdefined((a = 1,), 1), isdefined(5, 1))
        return string(shown, isdefined(label, number), isdefined(cell, number), isdefined(Cell{String}("b"), number), isdefined((1, 2), number), isdefined("text", number),
                      isdefined(get_open([1]), number), isdefined(get_open((1, 2, 3)), number))
    end
    # A run ends with the reason of its first throw, also after a second throw.
    function run_end(text::String)
        return tell(read_open(make_label(), ncodeunits(text)))
    end
    function run_end_again(text::String)
        try
            return tell(read_open(make_label(), ncodeunits(text)))
        catch
            rethrow()
        end
    end
    """

@testset "getfield and isdefined find a field by its number" begin
    texts = [repeat("a", count) for count in 0:9]            # the numbers from -2 to 7
    calls = ["run_written" => ""; [call => text for call in ("run_numbers", "run_known", "run_defined") for text in texts]; "run_type_parameters" => ""; "run_search" => "";
             "run_end" => "aa"; "run_end" => "aaa"; "run_end_again" => "aaa"]
    @test find_errors(ask_about(GETFIELD_NUMBER_PROGRAM)) == []
    program = compile_program(GETFIELD_NUMBER_PROGRAM)
    @test find_differences(program, GETFIELD_NUMBER_PROGRAM, calls) == []
    @test only(run_calls(program, ["run_written" => ""])).outcome == Giulia.passed
    @test [result.text for result in run_calls(program, ["run_end" => "aaa", "run_end_again" => "aaa"])] == ["a value of Label has no field 3", "a value of Label has no field 3"]
end

# Only the run knows whether a name of an open type is the symbol of a field or its number.
const OPEN_NAME_PROGRAM = FIELD_NUMBER_PROGRAM * """
    struct Step
        name::Any
    end
    struct Path
        name::Union{Int,Symbol}
        last::Union{Nothing,Symbol}
    end
    function describe_read(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.field)
        elseif exception isa TypeError
            return string("TypeError ", exception.func, exception.context)
        end
        return describe(exception)
    end
    @noinline function follow(value, step::Step)
        return getfield(value, step.name)
    end
    @noinline function follow_label(label::Label, step::Step)
        return getfield(label, step.name)
    end
    @noinline function follow_item(item::Item, step::Step)
        return getfield(item, step.name)
    end
    @noinline function follow_point(point::Point, step::Step)
        return getfield(point, step.name)
    end
    @noinline function follow_size(size::@NamedTuple{width::Int,height::Float64}, step::Step)
        return getfield(size, step.name)
    end
    @noinline function follow_maybe(label::Union{Nothing,Label}, step::Step)
        return getfield(label, step.name)
    end
    @noinline function follow_cell(cell::Cell{T}, name) where {T}
        return getfield(cell, name)
    end
    @noinline function follow_path(value, path::Path)
        return getfield(getfield(value, path.name), path.last)
    end
    @noinline function follow_all(value::T, name::N) where {T,N}
        return getfield(value, name)
    end
    function list_names()
        return Any[:size, :text, 1, 2, 3, 0, -1, :x, :width, :height, :next, :value, :item, :other, "size", nothing, 1.0, UInt8(1), 'a', true, Int, (1,), Label(1, "a")]
    end
    # A tuple without a part of the name ends the run, and no `catch` takes this end.
    function keep_part_name(name)
        if name isa Symbol && name !== :width
            return :height
        end
        return name
    end
    """ * join("""
    function run_$name(text::String)
        shown = ""
        for name in list_names()
            for value in $values
                try
                    shown = string(shown, tell($call), "; ")
                catch exception
                    shown = string(shown, describe_read(exception), "; ")
                end
            end
        end
        return shown
    end
    """ for (name, values, call) in (
        ("open", "Any[make_label(), Point(1, 2), Empty(), Cell{Int}(5), Cell{String}(), make_holder()]", "follow(value, Step(name))"), ("label", "[make_label()]", "follow_label(value, Step(name))"),
        ("item", "Item[make_label(), Empty()]", "follow_item(value, Step(name))"), ("point", "[Point(1, 2)]", "follow_point(value, Step(name)) + 1"),
        ("size", "[(width = 1, height = 2.5)]", "follow_size(value, Step(keep_part_name(name)))"), ("maybe", "Union{Nothing,Label}[make_label()]", "follow_maybe(value, Step(name))"),
        ("cell", "[Cell{Int}(5)]", "follow_cell(value, get_open(name))"), ("text_cell", "[Cell{String}(), Cell{String}(\"c\")]", "follow_cell(value, get_open(name))"),
        ("all", "Any[make_label(), Point(1, 2), Empty()]", "follow_all(value, name)"))) * """
    function run_path(text::String)
        holder = make_holder()
        shown = string(tell(follow_path(holder, Path(:item, :size))), tell(follow_path(holder, Path(2, :text))))
        try
            follow_path(holder, Path(:item, nothing))
        catch exception
            shown = string(shown, describe_read(exception))
        end
        return shown
    end
    function run_change(text::String)
        cell = Cell{Int}(5)
        cell.value = 7
        label = make_label()
        cell.next = label
        return string(tell(follow(cell, Step(:value))), tell(follow(cell, Step(2))), follow(cell, Step(:next)) === label, tell(follow(follow(cell, Step(1)), Step(:text))))
    end
    function run_failure(text::String)
        return tell(follow(make_label(), Step(text)))
    end
    """

@testset "getfield takes a name that only the run knows as a symbol or as a number" begin
    calls = ["run_$name" => "size" for name in ("open", "label", "item", "point", "size", "maybe", "cell", "text_cell", "all", "path", "change", "failure")]
    @test find_errors(ask_about(OPEN_NAME_PROGRAM)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(OPEN_NAME_PROGRAM, calls; settings...) == []
    end
end

# The names of the parts of a tuple, as `fieldnames` and `propertynames` give them, and `isdefined` with a name that only the run knows as a symbol or as a number.
const PART_NUMBER_PROGRAM = """
    struct Label
        size::Int
        title::String
    end
    struct Empty
    end
    mutable struct Cell
        value::String
        function Cell()
            return new()
        end
    end
    function hide(value)::Any
        return value
    end
    function fill_cell(text::String)
        cell = Cell()
        cell.value = text
        return cell
    end
    function get_names(value::T) where {T}
        return fieldnames(T)
    end
    function count_names(type::Type)::Int
        return length(fieldnames(type))
    end
    function add_parts(item)::String
        shown = ""
        names = fieldnames(typeof(item))
        for name in hide(names)
            if isdefined(item, name)
                shown = string(shown, name, "=", getfield(item, name), ";")
            end
        end
        return shown
    end
    function has_name(test, names)::Bool
        for name in names
            if test(name)
                return true
            end
        end
        return false
    end
    function make_long(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return (numbers...,)
    end
    function add_numbers(numbers)::Int
        total = 0
        for number in hide(numbers)
            total = total + number
        end
        return total
    end
    function loop_names(item)::String
        shown = ""
        for name in fieldnames(typeof(item))
            shown = string(shown, name, ";")
        end
        return shown
    end
    function loop_properties(item)::String
        shown = ""
        for name in propertynames(item)
            shown = string(shown, name, ";")
        end
        return shown
    end
    function loop_known(value)::String
        shown = ""
        for name in fieldnames(Tuple{Int,String,Char})
            shown = string(shown, name + 1, ";")
        end
        for name in propertynames((1, value))
            shown = string(shown, name + 1, ";")
        end
        return shown
    end
    function ask(ask_value, value, name)::String
        try
            return string(ask_value(value, name))
        catch exception
            if exception isa TypeError
                return string("TypeError ", exception.func, exception.context)
            end
            return "another"
        end
    end
    function ask_each(ask_value, value)::String
        shown = ""
        for name in Any[:size, :title, :value, :a, :c, 1, 2, 3, 0, -1, "size", nothing, 1.0, UInt8(1), 'a', true, Int, (1,)]
            shown = string(shown, ask(ask_value, value, name), " ")
        end
        return shown
    end
    function ask_open(value, name)::Bool
        return isdefined(value, name)
    end
    function ask_label(label::Label, name)::Bool
        return isdefined(label, name)
    end
    function ask_cell(cell::Cell, name)::Bool
        return isdefined(cell, name)
    end
    function ask_pair(pair::Tuple{Int,Any}, name)::Bool
        return isdefined(pair, name)
    end
    function ask_size(size::@NamedTuple{a::Int,b::Any}, name)::Bool
        return isdefined(size, name)
    end
    function ask_maybe(label::Union{Nothing,Label}, name)::Bool
        return isdefined(label, name)
    end
    function ask_named(value, name::Union{Int,Symbol})::Bool
        return isdefined(value, name)
    end
    function ask_all(value::T, name::N)::Bool where {T,N}
        return isdefined(value, name)
    end
    """

const PART_NUMBER_CALLS = [
    "fieldnames(Tuple{Int,Int})", "fieldnames(Tuple{})", "fieldnames(Tuple{Int,Any})", "fieldnames(typeof((1, \"a\", 'b')))", "fieldnames(typeof(()))", "fieldnames(typeof((1, hide(2))))",
    "fieldnames(typeof(hide((1, 2))))", "fieldnames(typeof(hide(())))", "fieldnames(typeof(hide((1, \"a\", :b, 2.5, nothing))))", "fieldnames(typeof(hide((a = 1, b = 2))))",
    "fieldnames(typeof(hide((;))))", "fieldnames(typeof(hide(Label(1, \"a\"))))", "fieldnames(typeof(hide(Empty())))",
    "propertynames((1, 2))", "propertynames(())", "propertynames((1, hide(\"a\")))", "propertynames(hide((1, \"a\")))", "propertynames(hide(()))", "propertynames(hide((a = 1, b = 2)))",
    "propertynames(hide(Label(1, \"a\")))", "propertynames(hide([1, 2]))", "length(propertynames(hide((1, 2, 3))))",
    "typeof(fieldnames(Tuple{Int,Int})) === Tuple{Int,Int}", "fieldnames(typeof(hide((1, 2)))) === (1, 2)", "hide((1, 2)) === fieldnames(typeof(hide((1.5, \"a\"))))",
    "hide((1, 2)) == propertynames(hide((1.5, \"a\")))", "get_names((1, 2))", "get_names(())",
    "count_names(Tuple{Int,Int})", "count_names(typeof(hide((1, 2, 3))))", "count_names(typeof(hide(Label(1, \"a\"))))", "count_names(Tuple)", "count_names(Tuple{Int,Vararg{Int}})",
    "add_parts(hide((10, \"a\", :b)))", "add_parts((10, 20, 30))", "add_parts(hide(()))", "add_parts(hide((a = 1, b = 2)))", "add_parts(hide(Label(1, \"a\")))", "add_parts(hide(Cell()))",
    "add_parts(hide(((1, 2), hide((3, 4)))))", "has_name(name -> name === 2, fieldnames(typeof(hide((1, 2)))))", "has_name(name -> name === 2, fieldnames(typeof(hide((a = 1, b = 2)))))",
    "add_numbers(fieldnames(typeof(hide(make_long(1)))))", "add_numbers(fieldnames(typeof(hide(make_long(2)))))", "add_numbers(fieldnames(typeof(hide(make_long(3)))))",
    "add_numbers(propertynames(hide(make_long(1001))))",
    "loop_names(hide(()))", "loop_names(hide((a = 1, b = 2)))", "loop_names(hide(Label(1, \"a\")))", "loop_properties(hide(()))", "loop_properties(hide((a = 1, b = 2)))", "loop_known(hide(1))",
    ["ask_each(ask_open, hide($value))" for value in ("(1, 2)", "()", "(a = 1, b = 2)", "(;)", "Label(1, \"a\")", "Cell()", "fill_cell(\"b\")", "Empty()", "5", "nothing")]...,
    "ask_each(ask_label, Label(1, \"a\"))", "ask_each(ask_cell, Cell())", "ask_each(ask_cell, fill_cell(\"b\"))", "ask_each(ask_pair, (1, hide(2)))", "ask_each(ask_size, (a = 1, b = 2))",
    "ask_each(ask_maybe, Label(1, \"a\"))", "ask_each(ask_maybe, nothing)", "ask_named(hide((1, 2)), 2)", "ask_named(hide((1, 2)), :a)", "ask_named(hide(Label(1, \"a\")), :title)",
    "ask_each(ask_all, hide((1, 2)))", "ask_all((1, 2), 2)", "ask_all((1, 2), :a)", "ask_all(Label(1, \"a\"), :size)",
    "isdefined((1, 2), :a)", "isdefined(hide((1, 2)), :a)", "isdefined(hide((1, 2)), 2)", "hasproperty((1, 2), :a)", "hasproperty(hide((1, 2)), :a)", "hasfield(typeof(hide((1, 2))), :a)"]

@testset "the names of the parts of a tuple are their numbers, and isdefined takes a name that only the run knows as a symbol or as a number" begin
    text, runs = make_call_program(PART_NUMBER_PROGRAM, ["string($call)" for call in PART_NUMBER_CALLS])
    @test find_errors(ask_about(text)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test [PART_NUMBER_CALLS[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; settings...)] == []
    end
    # Only the run knows which function the argument `test` of `has_name` is.
    @test setdiff(find_memory_differences(ask_about(text)), ["has_name(Any, Any)"]) == []
end

@testset "a loop over the names themselves takes symbols, so a tuple with a part ends the run" begin
    program = PART_NUMBER_PROGRAM * """
        function run_loop(text::String)
            try
                if text == "names"
                    return loop_names(hide((1, "a")))
                elseif text == "known"
                    return loop_names((1, 2))
                end
                return loop_properties(hide((1, "a")))
            catch exception
                return "a catch"
            end
        end
        function run_wrong(text::String)
            return string(ask_open(hide((1, 2)), text))
        end
        """
    results = run_calls(compile_program(program), ["run_loop" => "names", "run_loop" => "known", "run_loop" => "properties", "run_wrong" => "a"])
    stops = ["the parts of $type have numbers and no names, and a loop over the names themselves takes symbols; give the names to a variable before the loop"
             for type in ("Tuple{Int64, String}", "Tuple{Int64, Int64}", "Tuple{Int64, String}")]
    @test [result.text for result in results[1:3]] == stops
    @test all(result -> result.outcome == Giulia.stopped, results[1:3])
    @test find_differences(program, ["run_wrong" => "a"]) == []
    @test results[4].text == "TypeError(:isdefined, \"\", Symbol, \"a\")"
end
