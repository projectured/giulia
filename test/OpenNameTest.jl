# The functions that find a field or a property by a name of an open type, as `name` in `for name in fieldnames(typeof(item))`. The name can be a symbol or the number of a part of a
# tuple. Each run is compared with stock Julia, for a value whose type the compiler knows and for one that only the run knows.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText", "OpenStep")

const OPEN_NAME_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
        text::String
    end
    struct Point
        x::Int
        y::Int
    end
    struct Empty
    end
    mutable struct Counter <: Item
        total::Int
        step
    end
    mutable struct Cell
        value::String
        function Cell()
            return new()
        end
    end
    struct Pack{T}
        parts::T
        count::Int
    end
    # A struct with own properties.
    mutable struct Owner <: Item
        value::Int
        name::String
    end
    function Base.getproperty(owner::Owner, name::Symbol)
        if name === :double
            return 2 * getfield(owner, :value)
        end
        return getfield(owner, name)
    end
    function Base.setproperty!(owner::Owner, name::Symbol, value)
        if name === :double
            return setfield!(owner, :value, value - 1)
        end
        return setfield!(owner, name, value)
    end
    function Base.propertynames(owner::Owner)
        return (:value, :double)
    end
    @noinline function hide(value)
        return value
    end
    function make_closure(size::Int, text::String)
        return step -> string(text, size, step)
    end
    function describe(exception)::String
        if exception isa TypeError
            return string("TypeError ", exception.func)
        elseif exception isa FieldError
            return string("FieldError ", exception.type, " ", exception.field)
        elseif exception isa BoundsError
            return string("BoundsError ", exception.a, " ", exception.i)
        elseif exception isa MethodError
            text = "MethodError"
            for part in exception.args
                text = string(text, " ", part)
            end
            return text
        elseif exception isa UndefRefError
            return "UndefRefError"
        elseif exception isa ArgumentError
            return string("ArgumentError ", exception.msg)
        end
        return "another"
    end
    function ask(compute)::String
        try
            return string(compute())
        catch exception
            return describe(exception)
        end
    end
    const NAMES = Any[:size, :text, :total, :step, :value, :double, :name, :a, :x, :parts, 1, 2, 3, 0, -1, "size", nothing, 1.0, UInt8(1), true, Int, (1,)]

    # The value and the name have an open type.
    function ask_open(value)::String
        shown = ""
        for name in NAMES
            shown = string(shown, name, ": ", ask(() -> getfield(value, name)), ", ", ask(() -> getproperty(value, name)), ", ", ask(() -> isdefined(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ",
                           ask(() -> hasfield(typeof(value), name)), ", ", ask(() -> fieldtype(typeof(value), name)), "\\n")
        end
        return shown
    end
    function ask_type(type)::String
        shown = ""
        for name in NAMES
            shown = string(shown, name, ": ", ask(() -> hasfield(type, name)), ", ", ask(() -> fieldtype(type, name)), "\\n")
        end
        return shown
    end
    # The compiler knows the type of the value.
    function ask_label(value::Label, name)::String
        return string(ask(() -> getproperty(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ", ask(() -> hasfield(Label, name)), ", ", ask(() -> fieldtype(Label, name)))
    end
    function ask_point(value::Point, name::Union{Int,Symbol})::String
        return string(ask(() -> getproperty(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ", ask(() -> hasfield(Point, name)), ", ", ask(() -> fieldtype(Point, name)))
    end
    function ask_pair(value::Tuple{Int,Any}, name)::String
        return string(ask(() -> getproperty(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ", ask(() -> hasfield(Tuple{Int,Any}, name)), ", ", ask(() -> fieldtype(Tuple{Int,Any}, name)))
    end
    function ask_named(value::@NamedTuple{a::Int,b::Any}, name)::String
        return string(ask(() -> getproperty(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ", ask(() -> hasfield(typeof(value), name)))
    end
    function ask_owner(value::Owner, name)::String
        return string(ask(() -> getproperty(value, name)), ", ", ask(() -> hasproperty(value, name)), ", ", ask(() -> hasfield(Owner, name)), ", ", ask(() -> fieldtype(Owner, name)))
    end
    function ask_known(ask_value, value)::String
        shown = ""
        for name in NAMES
            shown = string(shown, name, ": ", ask_value(value, name), "\\n")
        end
        return shown
    end
    function ask_known_point(value::Point)::String
        shown = ""
        for name in Union{Int,Symbol}[:x, :size, 1, 2, 3, 0]
            shown = string(shown, ask_point(value, name), "\\n")
        end
        return shown
    end
    # An exact code knows the types of the value and of the name.
    function ask_exact(value::T, name::N)::String where {T,N}
        return string(ask(() -> getfield(value, name)), ", ", ask(() -> getproperty(value, name)), ", ", ask(() -> fieldtype(T, name)), ", ", ask(() -> isdefined(value, name)))
    end

    # The writes of a struct that can change.
    function write_open(value, name, other)::String
        shown = ask(() -> setfield!(value, name, other))
        return string(shown, ", ", ask(() -> setproperty!(value, name, other)))
    end
    function write_counter(value::Counter, name, other)::String
        shown = ask(() -> setfield!(value, name, other))
        return string(shown, ", ", ask(() -> setproperty!(value, name, other)))
    end
    function write_owner(value::Owner, name, other)::String
        shown = ask(() -> setfield!(value, name, other))
        return string(shown, ", ", ask(() -> setproperty!(value, name, other)))
    end
    function write_each(write_value, value, other)::String
        shown = ""
        for name in NAMES
            shown = string(shown, name, ": ", write_value(value, name, other), " ", getfield(value, 1), " ", getfield(value, 2), "\\n")
        end
        return shown
    end

    # The loops over the names.
    function list_names(value)
        names = Any[]
        for name in fieldnames(typeof(value))
            push!(names, name)
        end
        return names
    end
    function list_properties(value)
        names = Any[]
        for name in propertynames(value)
            push!(names, name)
        end
        return names
    end
    function list_type_names(type::DataType)
        names = Any[]
        for name in fieldnames(type)
            push!(names, name)
        end
        return names
    end
    function list_open_names(type)
        names = Any[]
        for name in fieldnames(type)
            push!(names, name)
        end
        return names
    end
    function show_all(value)::String
        shown = ""
        for name in fieldnames(typeof(value))
            shown = string(shown, name, isdefined(value, name), fieldtype(typeof(value), name))
            if isdefined(value, name)
                shown = string(shown, getfield(value, name), getproperty(value, name))
            end
            if name isa Symbol
                shown = string(shown, hasfield(typeof(value), name), hasproperty(value, name), take_symbol(name))
            else
                shown = string(shown, name + 1, take_number(name))
            end
        end
        return shown
    end
    function show_exact(value::T)::String where {T}
        shown = ""
        for name in fieldnames(T)
            shown = string(shown, name, getfield(value, name), getproperty(value, name), fieldtype(T, name), isdefined(value, name), ";")
        end
        return shown
    end
    function take_symbol(name::Symbol)::String
        return string(":", name)
    end
    function take_number(number::Int)::Int
        return number * 2
    end
    function take_each(name::Symbol)::String
        return "a symbol"
    end
    function take_each(name::Int)::String
        return "a number"
    end
    function take_all(value)::String
        shown = ""
        for name in fieldnames(typeof(value))
            shown = string(shown, take_each(name), ask(() -> take_symbol(name)), name === :a, name == 1, ";")
        end
        return shown
    end
    function copy_struct(value)
        other = Counter(0, nothing)
        for name in fieldnames(typeof(value))
            setproperty!(other, name, getproperty(value, name))
            setfield!(other, name, getfield(value, name))
        end
        return string(other.total, other.step)
    end
    function find_name(value, wanted)::Bool
        for name in fieldnames(typeof(value))
            if name === wanted
                return true
            elseif name === :text
                continue
            elseif name === :step
                break
            end
        end
        return false
    end
    function use_names(value)::String
        names = fieldnames(typeof(value))
        shown = string(length(names), names)
        for index in 1:length(names)
            shown = string(shown, names[index], getfield(value, names[index]))
        end
        return shown
    end
    """

const OPEN_NAME_VALUES = ["(1, 2)", "(1, \"a\")", "()", "(a = 1, b = \"c\")", "(;)", "Label(3, \"three\")", "Point(4, 5)", "Counter(1, 2.5)", "Owner(3, \"o\")", "Cell()", "Empty()", "Pack((1, 2), 3)", "5", "nothing",
                          "((1, 2), (a = 1,))"]

const OPEN_NAME_CALLS = [
    ["ask_open(hide($value))" for value in OPEN_NAME_VALUES]...,
    ["ask_type(hide($type))" for type in ("Label", "Tuple{Int,String}", "Tuple{}", "Tuple", "Tuple{Int,Vararg{String}}", "Item", "Any", "Int", "Pack", "Pack{Int}", "@NamedTuple{a::Int}", "5",
                                          "\"text\"")]...,
    "ask_known(ask_label, Label(1, \"a\"))", "ask_known(ask_pair, (1, hide(2)))", "ask_known(ask_named, (a = 1, b = hide(2)))", "ask_known(ask_owner, Owner(1, \"a\"))", "ask_known_point(Point(1, 2))",
    ["ask_exact($value, $name)" for (value, name) in ("(1, \"a\")" => "1", "(1, \"a\")" => "2", "Label(1, \"a\")" => ":size", "(a = 1, b = 2)" => ":a", "Owner(3, \"o\")" => ":value")]...,
    ["ask_exact($value, hide($name))" for value in ("(1, \"a\")", "Label(1, \"a\")", "(a = 1, b = 2)", "Owner(3, \"o\")") for name in (":size", "2", "3")]...,
    ["ask_exact(hide($value), hide($name))" for value in ("(1, \"a\")", "Label(1, \"a\")", "(a = 1, b = 2)", "Owner(3, \"o\")") for name in (":size", ":a", "1", "3")]...,
    ["write_each(write_open, hide(Counter(1, 2)), $other)" for other in ("5", "\"b\"", "2.5", "2.0")]...,
    ["write_each(write_counter, Counter(1, 2), $other)" for other in ("5", "2.0")]...,
    ["write_each(write_open, hide(Owner(1, \"a\")), $other)" for other in ("8", "\"b\"")]..., "write_each(write_owner, Owner(1, \"a\"), 8)",
    ["$name(hide($value))" for name in ("list_names", "list_properties", "show_all", "show_exact", "take_all") for value in OPEN_NAME_VALUES if name != "show_exact" || value != "Cell()"]...,
    ["$name($value)" for name in ("list_names", "show_all", "show_exact") for value in ("(1, \"a\")", "Label(3, \"three\")", "(a = 1, b = \"c\")")]...,
    ["list_type_names($type)" for type in ("Tuple{Int,Int}", "Label", "Empty")]..., ["list_open_names(hide($type))" for type in ("Tuple{Int,Int}", "Pack", "Tuple{}")]...,
    ["ask(() -> list_open_names(hide($type)))" for type in ("Tuple", "Item")]...,
    "list_names(make_closure(1, \"a\"))", "list_properties(hide(make_closure(1, \"a\")))", "copy_struct(hide(Counter(7, :a)))", "copy_struct(Counter(8, 9))",
    ["find_name(hide($value), $name)" for value in ("(1, 2)", "Label(1, \"a\")", "Counter(1, 2)", "(a = 1, b = 2)") for name in (":a", "2", ":size", ":step", "hide(:b)")]...,
    ["use_names(hide($value))" for value in ("(1, \"a\")", "()", "Label(1, \"a\")", "(a = 1, b = \"c\")")]...]

# The `FieldError` of Julia shows `Pack{T}` for `Pack`.
shows_parameter(expected, result) = expected[1] == result.outcome && replace(expected[2], "Pack{T}" => "Pack") == result.text

@testset "the functions that find a field take a name of an open type, and a loop over the names of the fields gives symbols or numbers" begin
    text, runs = make_call_program(OPEN_NAME_PROGRAM, ["string($call)" for call in OPEN_NAME_CALLS])
    @test find_errors(ask_about(text)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        differences = [OPEN_NAME_CALLS[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; settings...) if !shows_parameter(expected, result)]
        @test differences == []
    end
    @test find_memory_differences(ask_about(text)) == []
end

@testset "an exception about such a name has the text of Julia at the end of a run" begin
    program = OPEN_NAME_PROGRAM * """
        function run_defined(text::String)
            return string(isdefined(hide((1, 2)), hide(text)))
        end
        function run_getfield(text::String)
            return string(getfield(hide(Label(1, text)), hide(text)))
        end
        function run_setfield_text(text::String)
            return string(setfield!(hide(Counter(1, text)), hide(text), 5))
        end
        function run_fieldtype_text(text::String)
            return string(fieldtype(typeof(hide(Label(1, text))), hide(text)))
        end
        function run_hasfield(text::String)
            return string(hasfield(typeof(hide((1, 2))), hide(1)))
        end
        function run_hasproperty(text::String)
            return string(hasproperty(hide(Label(1, text)), hide(1)))
        end
        function run_getproperty(text::String)
            return string(getproperty(hide(Label(1, text)), hide(1)))
        end
        function run_setproperty(text::String)
            return string(setproperty!(hide(Counter(1, text)), hide(1), 5))
        end
        function run_setfield(text::String)
            return string(setfield!(hide(Counter(1, text)), hide(3), 5))
        end
        function run_fieldtype(text::String)
            return string(fieldtype(typeof(hide(Label(1, text))), hide(3)))
        end
        """
    calls = ["run_$name" => "a" for name in ("defined", "getfield", "setfield_text", "fieldtype_text", "hasfield", "hasproperty", "getproperty", "setproperty", "setfield", "fieldtype")]
    @test find_differences(program, calls) == []
end
