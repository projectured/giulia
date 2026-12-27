# The functions that find the properties of a value: `getproperty`, `setproperty!`, `hasproperty` and `propertynames`. Each run is compared with stock Julia, with a symbol
# in the text and with a name that is a value, for a struct that the compiler knows and for one that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "OpenStep")

const PROPERTY_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    struct Label <: Item
        size::Int
        text::String
    end
    mutable struct Sheet <: Item
        size::Int
        rate::Float64
        label::Union{Nothing,Label}
        small::Union{Nothing,Int8}
        note
        pair::Tuple{Any,Int}
        items::Vector{Int}
        next::Item
        function Sheet(size::Int)
            return new(size, 0.5, nothing, nothing, "note", ("a", 6), [1, 2])
        end
    end
    mutable struct Row <: Item
        size::Float64
        code::Char
        note::Item
    end
    mutable struct Counter
        first::Int
        second::Int
    end
    struct Empty <: Item
    end
    # The text of a value of the program, with its type.
    function tell(value)::String
        if value isa Int
            return string("Int ", value)
        elseif value isa Float64
            return string("Float64 ", value)
        elseif value isa Int8
            return string("Int8 ", value)
        elseif value isa Char
            return string("Char ", value)
        elseif value isa Bool
            return string("Bool ", value)
        elseif value isa String
            return string("String ", value)
        elseif value isa Symbol
            return string(":", value)
        elseif value === nothing
            return "nothing"
        elseif value isa Label
            return string("Label ", value.size, value.text)
        elseif value isa Tuple{String,Int}
            return string("pair ", value[1], value[2])
        elseif value isa Tuple{Int,Int}
            return string("numbers ", value[1], value[2])
        elseif value isa Vector{Int}
            return string("array ", length(value))
        end
        return "another value"
    end
    function describe(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.type === Label, exception.type === Sheet, exception.type === Row, " ", exception.field)
        elseif exception isa MethodError
            return "MethodError"
        elseif exception isa InexactError
            return string("InexactError ", exception.func)
        elseif exception isa UndefRefError
            return "UndefRefError"
        elseif exception isa ErrorException
            return exception.msg
        end
        return "another exception"
    end
    @noinline function get_open(value)
        return value
    end
    function make_values()
        return Any[Label(3, "three"), Sheet(4), Row(1.5, 'x', Label(5, "five")), Counter(7, 8), Empty(), 5, 1.5, "text", 'c', nothing, :size, true, [1, 2], Any[1]]
    end
    """

const PROPERTY_READS = PROPERTY_PROGRAM * """
    @noinline function read_open(value, name::Symbol)
        return getproperty(value, name)
    end
    @noinline function read_item(item::Item, name::Symbol)
        return getproperty(item, name)
    end
    @noinline function read_sheet(sheet::Sheet, name::Symbol)
        return getproperty(sheet, name)
    end
    @noinline function read_counter(counter::Counter, name::Symbol)
        return getproperty(counter, name)
    end
    @noinline function read_maybe(label::Union{Nothing,Label}, name::Symbol)
        return getproperty(label, name)
    end
    @noinline function read_size(value)
        return getproperty(value, :size)
    end
    @noinline function read_maybe_size(label::Union{Nothing,Label})
        return getproperty(label, :size)
    end
    function run_symbols(text::String)
        label, sheet = Label(3, "three"), Sheet(4)
        shown = string(getproperty(label, :size) + 1, getproperty(label, :text), getproperty(sheet, :rate), tell(getproperty(sheet, :note)), tell(getproperty(sheet, :pair)))
        shown = string(shown, getproperty((width = 1, height = 2), :height), tell(read_size(label)), tell(read_size(sheet)), tell(read_size(Row(1.5, 'x', label))))
        shown = string(shown, read_maybe_size(label), length(getproperty(sheet, :items)), getproperty(getproperty(Row(1.5, 'x', label), :note), :size)::Int)
        for index in 1:4
            try
                if index == 1
                    tell(read_size(Empty()))
                elseif index == 2
                    tell(read_size("text"))
                elseif index == 3
                    tell(read_maybe_size(nothing))
                else
                    tell(getproperty(sheet, :next).size)
                end
            catch exception
                shown = string(shown, ";", describe(exception))
            end
        end
        return shown
    end
    function run_names(text::String)
        name = Symbol(text)
        shown = ""
        for value in make_values()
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
        sheet = Sheet(4)
        shown = ""
        for index in 1:5
            try
                if index == 1
                    shown = string(shown, tell(read_sheet(sheet, name)), ";")
                elseif index == 2
                    shown = string(shown, read_counter(Counter(9, 10), name) + 1, ";")
                elseif index == 3
                    shown = string(shown, tell(read_maybe(Label(3, "three"), name)), ";")
                elseif index == 4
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
    function run_task(text::String)
        task = @async 5
        wait(task)
        return string(getproperty(task, :result)::Int, getproperty(get_open(task), :result)::Int)
    end
    """

const ALL_NAMES = ["size", "rate", "label", "small", "note", "pair", "items", "next", "text", "code", "first", "second", "depth", ""]

@testset "`getproperty` reads a field as `x.name` does" begin
    calls = ["run_symbols" => ""; [call => name for call in ("run_names", "run_known_names") for name in ALL_NAMES]; "run_task" => ""]
    # Julia has the fields of an array, and the language does not, so no name here is one of them.
    @test find_differences(compile_program(PROPERTY_READS), PROPERTY_READS, filter(!=("run_names" => "size"), calls)) == []
end

const PROPERTY_WRITES = PROPERTY_PROGRAM * """
    @noinline function write_open!(value, name::Symbol, new_value)
        return setproperty!(value, name, new_value)
    end
    @noinline function write_sheet!(sheet::Sheet, name::Symbol, new_value)
        return setproperty!(sheet, name, new_value)
    end
    @noinline function write_counter!(counter::Counter, name::Symbol, new_value)
        return setproperty!(counter, name, new_value)
    end
    @noinline function write_whole!(sheet::Sheet, name::Symbol, new_value::Int)
        return setproperty!(sheet, name, new_value)
    end
    @noinline function write_size!(value, new_value)
        return setproperty!(value, :size, new_value)
    end
    @noinline function write_item_size!(item::Item, new_value::Int)
        return setproperty!(item, :size, new_value)
    end
    @noinline function write_note!(item::Item, new_value)
        return setproperty!(item, :note, new_value)
    end
    @noinline function write_maybe!(sheet::Union{Nothing,Sheet}, new_value::Float64)
        return setproperty!(sheet, :size, new_value)
    end
    function show_sheet(sheet::Sheet)
        return string("[", sheet.size, " ", sheet.rate, " ", tell(sheet.label), " ", tell(sheet.small), " ", tell(sheet.note), " ", tell(sheet.pair[1]), sheet.pair[2], "]")
    end
    function run_symbols(text::String)
        sheet = Sheet(4)
        shown = string(tell(setproperty!(sheet, :size, 5)), tell(setproperty!(sheet, :size, 6.0)), tell(setproperty!(sheet, :rate, 7)), tell(setproperty!(sheet, :small, 8)))
        shown = string(shown, tell(setproperty!(sheet, :small, nothing)), tell(setproperty!(sheet, :label, Label(9, "nine"))), tell(setproperty!(sheet, :note, 'a')))
        shown = string(shown, setproperty!(sheet, :pair, (10, 11))[2], length(setproperty!(sheet, :items, [1])), setproperty!(sheet, :size, true) + 1, show_sheet(sheet))
        setproperty!(sheet, :next, sheet)
        setproperty!(sheet.next, :size, 12)
        return string(shown, show_sheet(sheet))
    end
    # A value of an open type changes into the type of the field that it meets.
    function run_open_symbols(text::String)
        sheet, row = Sheet(4), Row(1.5, 'x', Empty())
        shown = ""
        for value in Any[5, 6.0, 7.5, 'b', "text", true, nothing, Int8(9), Label(1, "one"), (1, 2)]
            for index in 1:5
                try
                    if index == 1
                        shown = string(shown, tell(write_size!(sheet, value)), ";")
                    elseif index == 2
                        shown = string(shown, tell(write_size!(row, value)), ";")
                    elseif index == 3
                        shown = string(shown, tell(write_note!(row, value)), ";")
                    elseif index == 4
                        shown = string(shown, tell(write_note!(sheet, value)), ";")
                    else
                        shown = string(shown, tell(setproperty!(sheet, :small, value)), ";")
                    end
                catch exception
                    shown = string(shown, describe(exception), ";")
                end
            end
            shown = string(shown, show_sheet(sheet), row.size, "\\n")
        end
        return string(shown, tell(write_item_size!(row, 3)), tell(write_item_size!(sheet, 3)), write_maybe!(sheet, 14.0))
    end
    function run_maybe(text::String)
        try
            return string(write_maybe!(nothing, 1.0))
        catch exception
            return describe(exception)
        end
    end
    function run_names(text::String)
        name = Symbol(text)
        sheet, row = Sheet(4), Row(1.5, 'x', Empty())
        shown = ""
        for value in Any[5, 6.0, 7.5, 'b', "text", true, nothing, Label(1, "one"), (1, 2), ("b", 3), [1, 2, 3]]
            for index in 1:4
                try
                    if index == 1
                        shown = string(shown, tell(write_open!(sheet, name, value)), ";")
                    elseif index == 2
                        shown = string(shown, tell(write_open!(row, name, value)), ";")
                    elseif index == 3
                        shown = string(shown, tell(write_sheet!(sheet, name, value)), ";")
                    else
                        shown = string(shown, tell(write_whole!(sheet, name, 200)), ";")
                    end
                catch exception
                    shown = string(shown, describe(exception), ";")
                end
            end
            shown = string(shown, show_sheet(sheet), row.size, row.code, length(sheet.items), "\\n")
        end
        return shown
    end
    function run_counter(text::String)
        counter = Counter(1, 2)
        try
            return string(write_counter!(counter, Symbol(text), 5.0) + 1, counter.first, counter.second)
        catch exception
            return describe(exception)
        end
    end
    # The new values stay alive when only the field reaches them.
    function run_search(text::String)
        sheets = Sheet[]
        for index in 1:200
            sheet = Sheet(index)
            write_open!(sheet, :note, string("note", index))
            write_open!(sheet, :pair, (string("pair", index), index))
            write_size!(sheet, Float64(index))
            push!(sheets, sheet)
        end
        GC.gc()
        shown = ""
        for sheet in sheets
            shown = string(shown, show_sheet(sheet))
        end
        return shown
    end
    """

@testset "`setproperty!` changes the value as `x.name = value` does, and gives the value of the field" begin
    calls = ["run_symbols" => "", "run_open_symbols" => "", "run_maybe" => "", "run_search" => ""]
    append!(calls, [call => name for call in ("run_names", "run_counter") for name in ALL_NAMES])
    @test find_differences(compile_program(PROPERTY_WRITES), PROPERTY_WRITES, calls) == []
end

const PROPERTY_QUESTIONS = PROPERTY_PROGRAM * """
    @noinline function has_open(value, name::Symbol)
        return hasproperty(value, name)
    end
    @noinline function has_known(sheet::Sheet, name::Symbol)
        return hasproperty(sheet, name)
    end
    @noinline function has_maybe(label::Union{Nothing,Label}, name::Symbol)
        return hasproperty(label, name)
    end
    @noinline function list_open(value)
        shown = "("
        for name in propertynames(value)
            shown = string(shown, name, " ")
        end
        return string(shown, ")")
    end
    function run_names(text::String)
        name = Symbol(text)
        shown = string(has_known(Sheet(1), name), has_maybe(Label(1, "a"), name), has_maybe(nothing, name), hasproperty([1], name), hasproperty((size = 1, b = 2), name), " ")
        for value in make_values()
            shown = string(shown, has_open(value, name), " ")
        end
        return shown
    end
    function run_symbols(text::String)
        sheet = Sheet(1)
        shown = string(hasproperty(sheet, :size), hasproperty(sheet, :depth), hasproperty(sheet, :next), isdefined(sheet, :next), hasproperty([1], :size), hasproperty("a", :size))
        shown = string(shown, hasproperty(5, :size), hasproperty((size = 1, b = 2), :b), hasproperty(Any[1], :ref), hasfield(Vector{Int}, :size), " ")
        for value in make_values()
            shown = string(shown, hasproperty(value, :size), hasproperty(value, :next), " ")
        end
        return shown
    end
    function run_lists(text::String)
        shown = string(length(propertynames(Label(1, "a"))), propertynames(Label(1, "a"))[2], length(propertynames([1])), length(propertynames(Empty())), length(propertynames(5)))
        shown = string(shown, propertynames([1]) === (), propertynames("a") === (), propertynames((a = 1, b = 2))[2], length(propertynames(Sheet(1))))
        for name in propertynames(Counter(1, 2))
            shown = string(shown, name)
        end
        for value in make_values()
            shown = string(shown, list_open(value))
        end
        return shown
    end
    # Each value of a call is computed one time, also when the answer does not need it.
    function count!(counter::Counter)
        counter.first = counter.first + 1
        return [counter.first]
    end
    function run_counts(text::String)
        counter = Counter(0, 0)
        shown = string(hasproperty(count!(counter), :size), hasproperty(count!(counter), Symbol(text)), length(propertynames(count!(counter))))
        return string(shown, counter.first)
    end
    """

@testset "`hasproperty` and `propertynames` answer about the fields of a value" begin
    calls = [["run_names" => name for name in ALL_NAMES]; "run_symbols" => ""; "run_lists" => ""; "run_counts" => "size"]
    @test find_differences(compile_program(PROPERTY_QUESTIONS), PROPERTY_QUESTIONS, calls) == []
end

const OPEN_PART_PROGRAM = """
    function hide(value::Any)::Any
        return value
    end
    function make_options()
        return (size = hide(1), text = "a", make = x -> x + 1)
    end
    function show_names(options)
        shown = ""
        for name in propertynames(options)
            shown = string(shown, name, " ")
        end
        return shown
    end
    function count_names(options::T) where {T<:NamedTuple}
        return string(length(propertynames(options)), propertynames(options)[1], length(options))
    end
    """

@testset "the names and the count of the parts of a tuple are known when a part has an open type" begin
    calls = ["show_names(make_options())", "show_names(hide(make_options()))", "count_names(make_options())", "string(propertynames((size = hide(1), pair = (1, hide(2)))))"]
    for options in ("make_options()", "hide(make_options())", "(size = hide(nothing),)")
        append!(calls, ["string($question($options, $name))" for question in ("hasproperty", "isdefined") for name in (":size", ":text", ":other", "Symbol(\"size\")", "Symbol(\"other\")")])
    end
    append!(calls, ["string(isdefined($options, $place))" for options in ("make_options()", "(hide(1), 2)") for place in 0:4])
    push!(calls, "string(hasproperty((hide(1), 2), :size))")
    @test find_call_differences(OPEN_PART_PROGRAM, calls) == []
end

# The four functions in methods with type parameters, where each exact code knows the struct.
const PROPERTY_PARAMETER_PROGRAM = PROPERTY_PROGRAM * """
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    function get_size(x::T) where {T}
        return getproperty(x, :size)
    end
    function set_count!(x::T, count) where {T}
        return setproperty!(x, :count, count)
    end
    function set_value!(slot::Slot{T}, value) where {T}
        return setproperty!(slot, :value, value)
    end
    function set_named!(x::T, name::Symbol, value) where {T}
        return setproperty!(x, name, value)
    end
    function show_facts(x::T, name::Symbol) where {T}
        shown = string(hasproperty(x, name), hasproperty(x, :value), hasproperty(x, :size))
        for field in propertynames(x)
            shown = string(shown, " ", field)
        end
        return shown
    end
    function run_known(text::String)
        slot = Slot(1.5, 2)
        shown = string(get_size(Label(3, "a")), get_size(Row(1.5, 'x', Empty())), tell(set_value!(slot, 4)), tell(set_count!(slot, 5.0)), getproperty(slot, :value), slot.count)
        shown = string(shown, tell(set_named!(slot, :value, 6)), tell(set_named!(slot, :count, 7.0)), getproperty(Box("b"), :value))
        return string(shown, show_facts(slot, :count), show_facts(Box(1), :value), hasproperty([1], :size))
    end
    function count!(counter::Counter)
        counter.first = counter.first + 1
        return counter.first
    end
    # An exact code stops because of its types where Julia throws.
    function run_stops(text::String)
        counter = Counter(0, 0)
        shown = ""
        for index in 1:3
            try
                if index == 1
                    shown = string(shown, get_size(Box(5)))
                elseif index == 2
                    shown = string(shown, set_count!(Box(5), count!(counter)))
                else
                    shown = string(shown, set_value!(Slot(1.5, 2), "text"))
                end
            catch exception
                shown = string(shown, describe(exception), ";")
            end
        end
        return string(shown, counter.first)
    end
    """

@testset "the functions find the properties of a struct with type parameters" begin
    @test find_differences(compile_program(PROPERTY_PARAMETER_PROGRAM), PROPERTY_PARAMETER_PROGRAM, ["run_known" => "", "run_stops" => ""]) == []
end

# Julia does what this program asks for, and the language does not have it. No `catch` takes such an end.
const PROPERTY_LIMIT_PROGRAM = PROPERTY_PROGRAM * """
    function use_property(text::String)
        name = Symbol("size")
        if text == "read"
            return tell(getproperty(get_open([1]), name))
        elseif text == "write"
            return tell(setproperty!(get_open(Label(1, "a")), name, 5))
        elseif text == "task"
            return tell(getproperty(get_open(current_task()), Symbol("result")))
        elseif text == "write task"
            return tell(setproperty!(get_open(current_task()), :result, 5))
        elseif text == "has"
            return tell(hasproperty(get_open((1, 2)), name))
        elseif text == "list"
            return tell(length(propertynames(get_open((1, 2)))::Tuple{Int,Int}))
        end
        return "no end"
    end
    function run_property(text::String)
        try
            return use_property(text)
        catch exception
            return "a catch"
        end
    end
    """

@testset "the functions end the run for a property that the language does not have" begin
    ends = ["read" => "the language does not have the field size of Vector{Int64}", "write" => "Label is no `mutable struct`, so its field size can not change",
            "task" => "the language does not find the fields of Task by their names, because Julia has other fields there",
            "write task" => "a program can only read the field result of a Task; `schedule(task, exception; error = true)` ends its wait with an exception",
            "has" => "`hasproperty` takes no tuple in the place of an open type; test it with `isa` first",
            "list" => "`propertynames` takes no tuple in the place of an open type; test it with `isa` first"]
    results = run_calls(compile_program(PROPERTY_LIMIT_PROGRAM), ["run_property" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

const PROPERTY_ARGUMENTS = "label::Label, sheet::Sheet, item::Item, value, name::Symbol"

"The errors of the checker about the body of a function with the arguments `PROPERTY_ARGUMENTS`, or its result type."
function check_property_body(body::String)
    program = ask_about("$(PROPERTY_PROGRAM)function f($PROPERTY_ARGUMENTS)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [Compiler.show_function_types(message) for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Label, Sheet, Item, Any, Symbol)"))
    return program.names.texts[answer.result_type]
end

const PROPERTY_BODIES = [
    "return getproperty(label, :size)" => "Int",
    "return getproperty(item, :size)" => "Any",
    "return getproperty(item, :code)" => "Char",
    "return getproperty(sheet, name)" => "Any",
    "return getproperty(Counter(1, 2), name)" => "Int",
    "return getproperty(current_task(), :result)" => "Any",
    "return setproperty!(sheet, :size, 5.0)" => "Int",
    "return setproperty!(sheet, :small, 5)" => "Union{Nothing,Int8}",
    "return setproperty!(item, :code, 'a')" => "Char",
    "return setproperty!(value, :size, 5)" => "Any",
    "return setproperty!(sheet, name, 5)" => "Any",
    "return setproperty!(Counter(1, 2), name, 5.0)" => "Int",
    "return setproperty!(value, name, 5)" => "Any",
    "return hasproperty(label, :depth)" => "Bool",
    "return hasproperty(value, name)" => "Bool",
    "return propertynames(label)" => "Tuple{Symbol,Symbol}",
    "return propertynames([1])" => "Tuple{}",
    "return propertynames(value)" => "Any",
    "return getproperty(label, :depth)" => ["Label has no field depth"],
    "return getproperty(5, name)" => ["Int has no field"],
    "return getproperty(label, 1)" => ["`getproperty` finds a field by its name; write the part with a number as `size[1]`, and the field as `getfield(x, 1)`"],
    "return getproperty(label, \"size\")" => ["the name of a field needs Symbol, the value gives String"],
    "return getproperty((1, 2), name)" => ["`getproperty` needs a value whose fields have names, the value gives Tuple{Int,Int}; write a part as `pair[1]`"],
    "return getproperty(current_task(), name)" => ["`getproperty` takes no Task, because Julia has other fields there than the language; write the field as `value.name`"],
    "setproperty!(label, :size, 5)\nreturn 0" => ["Label is no `mutable struct`, so its fields can not change"],
    "setproperty!(sheet, :size, \"a\")\nreturn 0" => ["field size is Int, the value gives String"],
    "setproperty!(sheet, :depth, 5)\nreturn 0" => ["Sheet has no field depth"],
    "setproperty!((a = 1,), :a, 5)\nreturn 0" => ["the parts of a tuple can not change; make a new tuple"],
    "return hasproperty(label, 1)" => ["`hasproperty` finds a field by its name; only `getfield` and `isdefined` find it by its number"],
    "return hasproperty(current_task(), :state)" => ["`hasproperty` takes no Task, because Julia has other fields there than the language"],
    "return propertynames((a = value, b = 2))" => "Tuple{Symbol,Symbol}",
    "return propertynames((1, value))" => ["the parts of Tuple{Int,Any} have numbers and no names"],
    "return propertynames((1, 2))" => ["the parts of Tuple{Int,Int} have numbers and no names"]]

const PROPERTY_COUNTS = [
    "return getproperty(sheet)" => "`getproperty(sheet)`: `getproperty` needs 2 values",
    "return setproperty!(sheet, :size)" => "`setproperty!(sheet, :size)`: `setproperty!` needs 3 values",
    "return hasproperty(sheet)" => "`hasproperty(sheet)`: `hasproperty` needs 2 values",
    "return propertynames(sheet, true, 1)" => "`propertynames(sheet, true, 1)`: `propertynames` needs 1 or 2 values, as in `propertynames(value)` and `propertynames(value, true)`"]

@testset "the checker of the functions that find properties" begin
    @test [body => found for (body, expected) in PROPERTY_BODIES for found in [check_property_body(body)] if found != expected] == []
    read_errors(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
    @test [body => found for (body, expected) in PROPERTY_COUNTS for found in [read_errors("function f(sheet)\n$body\nend\n")] if found != [expected]] == []
    for (name, arguments) in ("hasproperty" => "x::Sheet, name::Symbol", "propertynames" => "x::Sheet")
        @test isempty(read_errors("function Base.$name($arguments)\n    return 1\nend\n"))
        @test endswith(only(read_errors("function $name($arguments)\n    return 1\nend\n")), "$name is a function of the language; a method of it for a struct has the name `Base.$name`")
    end
end

# The use that breaks the fact "exact types", for each body, or "".
const PROPERTY_STEPS = [
    "return getproperty(sheet, name)" => "field ()", "return getproperty(item, :size)" => "field size", "return setproperty!(sheet, name, 1)" => "field ()",
    "return setproperty!(value, :size, 5)" => "field size", "return hasproperty(value, :size)" => "field size", "return hasproperty(label, name)" => "field ()",
    "return propertynames(value)" => "propertynames", "return getproperty(label, :size)" => "", "return setproperty!(sheet, :size, 5.0)" => "",
    "return hasproperty(label, :size)" => "", "return hasproperty([1], name)" => "", "return propertynames(label)" => "", "return propertynames([1])" => ""]

"The use that breaks the fact in the function with a body, or \"\", and whether the machine code agrees with it."
function find_property_step(body::String)
    slot = "f(Label, Sheet, Item, Any, Symbol)"
    program = ask_about("$(PROPERTY_PROGRAM)function f($PROPERTY_ARGUMENTS)\n$body\nend\n")
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    is_right = isempty(find_errors(program)) && check_exact_types(program, slot)[2]
    summary.values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES && return "", is_right
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
    return program.names.texts[cause.name], is_right && cause.kind == Compiler.STEP_OPEN_USE
end

@testset "a function has exact types unless the run finds a property, and its machine code agrees" begin
    @test [body => found for (body, use) in PROPERTY_STEPS for found in [find_property_step(body)] if found != (use, true)] == []
end

# Writes with a declaration: the write, the values of a call, and what makes a value, or "" when the method makes none.
const PROPERTY_MAKES = [
    ("x::Sheet, y::Float64", "setproperty!(x, :rate, y)", "Sheet(1), 1.5", true),
    ("x::Sheet, y::Float64", "setproperty!(x, :size, y)", "Sheet(1), 2.0", true),
    ("x::Counter, name::Symbol, y::Int", "setproperty!(x, name, y)", "Counter(1, 2), :first, 5", false),
    ("x::Sheet, name::Symbol, y::String", "setproperty!(x, name, y)", "Sheet(1), :note, \"b\"", true),
    ("x, name::Symbol, y", "setproperty!(x, name, y)", "Sheet(1), :size, 1.0", false),
    ("x, y::String", "setproperty!(x, :note, y)", "Sheet(1), \"b\"", true)]

@testset "a `setproperty!` makes a value only where its facts say so" begin
    for (arguments, write, values, makes_nothing) in PROPERTY_MAKES
        text = "$(PROPERTY_PROGRAM)function write!($arguments)\n    declares(makes_nothing)\n    $write\n    return nothing\nend\n" *
               "function run_write(text::String)\n    write!($values)\n    return text\nend\n"
        errors = [message for (slot, _, message) in find_errors(ask_about(text)) if startswith(slot, "write!(")]
        @test (write, isempty(errors)) == (write, makes_nothing)
        makes_nothing || continue
        # The run at level 2 ends when a method with the declaration made a value.
        result = only(run_calls(compile_program(text), ["run_write" => "written"]))
        @test (write, result.outcome, result.text) == (write, Giulia.passed, "written")
    end
end
