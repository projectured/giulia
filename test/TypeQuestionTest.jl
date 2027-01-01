# The questions about types: `nameof`, `supertype`, `<:`, `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype` and `isbitstype`. Each run is compared with stock
# Julia, for a type in the text, for the `typeof` of a value, and for a type that only the run knows.

load_helpers("LanguageRun", "LanguageText", "OpenStep", "InstanceUse", "GeneratorUse")

const TYPE_QUESTION_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item end
    abstract type Shape <: Item end
    abstract type Holder{T} <: Shape end
    struct Label <: Item
        size::Int
    end
    mutable struct Sheet <: Shape
        size::Int
    end
    struct Empty end
    struct Box{T}
        value::T
    end
    struct Held{T} <: Holder{T}
        value::T
    end
    mutable struct Slot{T} <: Holder{Vector{T}}
        value::T
    end
    struct Own <: Exception
        size::Int
    end
    function width(label::Label)
        return label.size
    end
    @noinline function get_open(value)
        return value
    end
    """

# The types that both languages have as values. Julia has another type above those of `OTHER_SUPERTYPES`.
const COMPARED_TYPES = ["Any", "Item", "Shape", "Holder{Int}", "Holder{Vector{Int}}", "Label", "Sheet", "Empty", "Box{Int}", "Box{Box{Int}}", "Held{Int}", "Held{String}", "Slot{Int}", "Own", "Int",
                        "UInt8", "Float64", "Float32", "Bool", "Char", "String", "Symbol", "Nothing", "Number", "Real", "Integer", "Signed", "Unsigned", "AbstractFloat", "AbstractString",
                        "AbstractChar", "Exception", "Function", "BoundsError", "ErrorException", "WeakRef", "Task", "IO", "IOBuffer", "Base.Condition", "Tuple{UnionAll,Int}", "Box{UnionAll}",
                        "Tuple{}", "Tuple{Int}", "Tuple{Int,Int}", "Tuple{Int,Any}", "Tuple{Any,Any}", "Tuple{Int,Tuple{Int,Any}}", "Tuple{Item,Int}", "Tuple{Label,Int}", "Tuple{Vararg{Int}}",
                        "Tuple{Int,Vararg{Any}}", "Tuple{Union{Nothing,Int},Int}", "Tuple{Type,Int}", "Tuple{DataType,Int}", "Box{Type}", "Box{DataType}", "@NamedTuple{a::Int}", "@NamedTuple{a::Any}", "@NamedTuple{b::Int}"]
const OTHER_SUPERTYPES = ["Vector{Int}", "Vector{Item}", "Vector{Box{Int}}", "Ptr{UInt8}", "Ptr{Nothing}", "DataType", "UnionAll"]
# On the right side of `<:`, a type in the text can also be one that is no value.
const COMPARED_LIMITS = ["Union{Int,String}", "Union{Nothing,Item}", "Union{Nothing,Tuple{Int,Any}}", "Union{Shape,Holder{Int},Real}", "Type", "Union{Nothing,Type}", "Tuple{Type,Int}"]
const COMPARED_FAMILIES = ["Box", "Holder", "Union{Box,Nothing}", "Vector", "Holder{<:Vector}", "Box{<:Integer}", "Box{<:Type}", "Box{<:DataType}", "Box{<:UnionAll}"]

"The lines of a function that joins the texts of some values, a few in each statement."
join_values(values) = join(("shown = string(shown, $(join(part, ", ")))\n" for part in Iterators.partition(values, 40)))
const TESTS = ["isabstracttype", "isconcretetype", "isstructtype", "ismutabletype", "isbitstype"]

const COMPARED_QUESTIONS = """
    @noinline function show_tests(type::DataType)::String
        return string(isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type))
    end
    @noinline function is_below(type::DataType, other::DataType)::Bool
        return type <: other
    end
    @noinline function show_name(type::DataType)::String
        return string(nameof(type))
    end
    @noinline function show_supertypes(type::DataType)::String
        shown = ""
        while type !== Any
            type = supertype(type)
            shown = string(shown, nameof(type), " ")
        end
        return shown
    end
    """

@testset "each question about a type of the text and of the run has the answer of Julia" begin
    types = [COMPARED_TYPES; OTHER_SUPERTYPES]
    program_text = """$TYPE_QUESTION_PROGRAM$COMPARED_QUESTIONS
    function list_types()
        return DataType[$(join(types, ", "))]
    end
    function run_tests(text::String)
        shown = ""
        $(join_values(["$test($type)" for test in TESTS for type in types]))
        for type in list_types()
            shown = string(shown, " ", show_tests(type))
        end
        return shown
    end
    function run_names(text::String)
        shown = ""
        $(join_values(["nameof($type), \" \"" for type in types]))
        for type in list_types()
            shown = string(shown, " ", show_name(type))
        end
        return shown
    end
    function run_supertypes(text::String)
        shown = ""
        $(join_values(["supertype($type) === supertype(get_open($type)::DataType), nameof(supertype($type)), \" \"" for type in COMPARED_TYPES]))
        for type in DataType[$(join(COMPARED_TYPES, ", "))]
            shown = string(shown, " ", show_supertypes(type))
        end
        return shown
    end
    function run_pairs(text::String)
        shown = ""
        for type in list_types()
            shown = string(shown, " ")
            for other in list_types()
                if is_below(type, other)
                    shown = string(shown, "1")
                else
                    shown = string(shown, "0")
                end
            end
        end
        return shown
    end
    function run_limits(text::String)
        shown = ""
        $(join_values(["$type <: $other" for other in [COMPARED_LIMITS; COMPARED_FAMILIES] for type in types]))
        for type in list_types()
            shown = string(shown, " ", $(join(("type <: $other" for other in [COMPARED_LIMITS; COMPARED_FAMILIES]), ", ")))
        end
        return shown
    end
    """
    calls = ["run_tests" => "", "run_names" => "", "run_supertypes" => "", "run_pairs" => "", "run_limits" => ""]
    program = compile_program(program_text)
    @test find_differences(program, program_text, calls) == []
end

const FUNCTION_NAME_PROGRAM = TYPE_QUESTION_PROGRAM * """
    function change!(sheet::Sheet)
        sheet.size = sheet.size + 1
        return sheet
    end
    @noinline function take_type!(sheet::Sheet)::DataType
        sheet.size = sheet.size + 1
        return Sheet
    end
    # The argument has the name of a type.
    @noinline function is_below_argument(type::DataType, Box::DataType)::Bool
        return type <: Box
    end
    @noinline function get_function_name(f::Function)::String
        return string(nameof(f))
    end
    @noinline function get_exact_name(f::F)::String where {F<:Function}
        return string(nameof(f))
    end
    function run_known(text::String)
        return string(nameof(width), " ", nameof(change!), " ", nameof(+), " ", nameof(length), " ", get_exact_name(width), " ", get_exact_name(push!))
    end
    function run_found(text::String)
        shown = ""
        for f in Function[width, change!, +, ==, length, push!, get_open]
            shown = string(shown, get_function_name(f), " ")
        end
        return shown
    end
    @noinline function get_type_name(value)::String
        return repr(nameof(typeof(value)))
    end
    @noinline function get_parameter_name(value::T)::String where {T}
        return string(nameof(T))
    end
    # Julia has a `#` before the name of the type of a function.
    function run_type_names(text::String)
        shown = string(nameof(typeof(width)), " ", nameof(typeof(change!)), " ", nameof(typeof(+)), " ", nameof(typeof(length)), " ", get_parameter_name(width), " ", get_parameter_name(push!))
        for f in Function[width, change!, +, ==, length, push!, get_open, !]
            shown = string(shown, " ", get_type_name(f), " ", get_parameter_name(f), " ", nameof(typeof(f)) === Symbol(string("#", nameof(f))))
        end
        return shown
    end
    function run_effects(text::String)
        sheet = Sheet(1)
        shown = string(nameof(typeof(change!(sheet))), supertype(typeof(change!(sheet))) === Shape, typeof(change!(sheet)) <: Item, Label <: typeof(change!(sheet)))
        return string(shown, isabstracttype(typeof(change!(sheet))), ismutabletype(typeof(get_open(change!(sheet)))), typeof(get_open(change!(sheet))) <: Any, take_type!(sheet) <: Any,
                      is_below_argument(Label, Item), is_below_argument(Label, Shape), sheet.size)
    end
    function run_closure(text::String)
        try
            return get_function_name(value -> string(value, text))
        catch exception
            return "a catch"
        end
    end
    """

@testset "nameof gives the name of a function, and a question computes the value of its type" begin
    program = compile_program(FUNCTION_NAME_PROGRAM)
    @test find_differences(program, FUNCTION_NAME_PROGRAM, ["run_known" => "", "run_found" => "", "run_type_names" => "", "run_effects" => ""]) == []
    results = run_calls(program, ["run_known" => "", "run_effects" => "", "run_closure" => ""])
    @test [result.text for result in results] == ["width change! + length width push!", "Sheettruetruefalsefalsetruetruetruetruefalse9",
                                                  "`nameof` has no name for a closure; it takes a type or a function with a definition"]
    @test last(results).outcome == Giulia.stopped
end

const CLOSURE_TYPE_NAME_PROGRAM = """
    struct Label
        size::Int
    end
    struct Box{T}
        value::T
        action
        function Box{T}(value::T, z::Int) where {T}
            return new{T}(value, () -> z)
        end
    end
    const DOUBLE = x -> 2 * x
    function get_open(value)::Any
        return value
    end
    function call_with(compute, value)
        return compute(value)
    end
    function make_two(z::Int)
        first = () -> z
        return Any[first, () -> 1]
    end
    function make_two(z::String)
        return Any[() -> z]
    end
    function make_local(z)
        add(n) = n + z
        return add
    end
    function make_inner(z)
        return x -> (y -> x + y + z)
    end
    function make_exact(value::T) where {T}
        return () -> value
    end
    function make_do(z)
        return call_with(1) do x
            return () -> x + z
        end
    end
    function make_default(z; f = x -> x + z)
        return f
    end
    function (label::Label)(x, y)
        return () -> (label, x, y)
    end
    function (box::Box{T})(x) where {T}
        return () -> (box, x, T)
    end
    function Base.:+(a::Label, b::Label)
        return () -> a
    end
    @noinline function get_parameter_name(value::T)::String where {T}
        return string(nameof(T))
    end
    function run_names(text::String)
        shown = ""
        for f in Any[make_two(1)..., make_two("a")[1], make_local(1), make_inner(1), make_inner(1)(2), make_exact(1), make_exact(get_open(1)), make_exact(make_local(1)), make_do(1), make_default(1), DOUBLE,
                     Label(1)(2, 3), Box{Int}(1, 2).action, Box{Int}(1, 2)(3), Label(1) + Label(2), x -> x]
            shown = string(shown, nameof(typeof(f)), " ", get_parameter_name(f) == string(nameof(typeof(f))), "\\n")
        end
        return shown
    end
    function run_known_names(text::String)
        f = make_local(1)
        return string(nameof(typeof(f)), " ", get_parameter_name(f), " ", nameof(typeof(f)) === Symbol("#closure 1 of make_local"), " ", nameof(typeof(make_exact(f))), " ", typeof(f))
    end
    """

# In Julia, the name of the type of a closure has numbers that depend on the definitions before it, such as `#make_local##0#make_local##1`. So this test has no comparison.
@testset "nameof gives the type of a closure a name with its number in its function" begin
    names = ["1 of make_two", "2 of make_two", "1 of make_two", "1 of make_local", "1 of make_inner", "2 of make_inner", "1 of make_exact", "1 of make_exact", "1 of make_exact", "2 of make_do",
             "1 of make_default", "1 of DOUBLE", "1 of (::Label)", "1 of Box", "1 of (::Box)", "1 of +", "1 of run_names"]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        results = run_calls(compile_program(CLOSURE_TYPE_NAME_PROGRAM; settings...), ["run_names" => "", "run_known_names" => ""])
        @test split(results[1].text, '\n'; keepempty = false) == ["#closure $name true" for name in names]
        @test results[2].text == "#closure 1 of make_local #closure 1 of make_local true #closure 1 of make_exact closure 1 of make_local(Any)"
    end
end

# Each exact code of a method with type parameters knows the types, so a branch for other types is no code there.
const TYPE_PARAMETER_QUESTION_PROGRAM = TYPE_QUESTION_PROGRAM * """
    @noinline function show_type(x::T)::String where {T}
        shown = string(nameof(T), " ", T <: Number, T <: Item, Int <: T, Vector{T} <: Vector{Int}, Box{T} <: Box, isabstracttype(T), isconcretetype(Vector{T}), ismutabletype(T), isbitstype(T), isbitstype(Box{T}))
        shown = string(shown, isstructtype(Box{T}), nameof(supertype(T)), " ", nameof(Box{T}), nameof(Vector{T}), supertype(Holder{T}) === Shape, supertype(Held{T}) === Holder{T})
        return string(shown, supertype(Slot{T}) === Holder{Vector{T}}, nameof(supertype(supertype(Slot{T}))), " ")
    end
    @noinline function are_below(x::S, y::T)::Bool where {S,T}
        return S <: T
    end
    @noinline function add_one(x::T) where {T}
        if T <: Number
            return x + 1
        elseif T <: AbstractString && !isabstracttype(T)
            return ncodeunits(x)
        end
        return 0
    end
    @noinline function get_kind(x::T)::Int where {T}
        if T <: Shape && ismutabletype(T)
            return x.size
        elseif supertype(T) === Item
            return width(x)
        end
        return -1
    end
    function run_types(text::String)
        shown = string(show_type(1), show_type(1.5), show_type(text), show_type(Label(1)), show_type(Sheet(1)), show_type(Held(2)), show_type(Box(text)), show_type((1, text)))
        return string(shown, show_type(nothing), show_type((a = 1,)), show_type('a'), show_type(Slot(Slot(1))))
    end
    function run_below(text::String)
        return string(are_below(1, 2), are_below(1, text), are_below((1, 2), (3, 4)), are_below((1, text), (3, 4)), are_below(Label(1), Sheet(1)), are_below([1], [2]))
    end
    function run_branches(text::String)
        return string(add_one(1), add_one(1.5), add_one(text), add_one(nothing), get_kind(Sheet(5)), get_kind(Label(7)), get_kind(text))
    end
    # The general code runs for a value whose type only the run knows. The run makes the types that no text of the program names, such as `Box{Slot{Slot{Int}}}`.
    @noinline function list_answers(x::T) where {T}
        test = type::DataType -> string(type <: T, T <: type)
        return string(test(Int), test(Item), test(Label))
    end
    @noinline function count_subtypes(box::Box{T})::Int where {T}
        return length(subtypes(T))
    end
    # A type parameter is a part of a tuple type, before and in the part that repeats, and of a named tuple type.
    @noinline function compare_tuples(x::S, y::T)::String where {S,T}
        test = () -> string(Tuple{S,Vararg{T}} <: Tuple{Vararg{T}}, Tuple{S,T} <: Tuple{S,Vararg{T}}, Tuple{Vararg{S}} <: Tuple{Vararg{T}}, @NamedTuple{a::S,b::T} <: @NamedTuple{a::T,b::S})
        shown = string(test(), @NamedTuple{a::Tuple{Vararg{S}}} <: @NamedTuple{a::Tuple{Vararg{T}}}, @NamedTuple{a::S} <: NamedTuple, isconcretetype(Tuple{Vararg{S}}))
        return string(shown, nameof(@NamedTuple{a::S}), supertype(Tuple{S,Vararg{T}}) === Any, " ")
    end
    function run_open_types(text::String)
        shown = ""
        for value in Any[1, 1.5, text, Label(1), Sheet(1), Held(2), Box(text), nothing, 'a', Slot(Slot(1)), Box{Any}(1), Box(Sheet(1))]
            shown = string(shown, show_type(value), list_answers(value), " ")
            for other in Any[1, text, [1], Label(1), Box{Any}(1)]
                shown = string(shown, are_below(value, other))
            end
        end
        return string(shown, count_subtypes(get_open(Box{Item}(Label(1)))))
    end
    function run_tuple_types(text::String)
        shown = string(compare_tuples(1, 2), compare_tuples(1, text), compare_tuples((1, 2), (3, 4)), compare_tuples((a = 1,), Label(1)))
        for value in Any[1, text, Label(1), Box{Any}(1)]
            for other in Any[1, text, Box{Any}(text)]
                shown = string(shown, compare_tuples(value, other))
            end
        end
        return shown
    end
    function run_open_branches(text::String)
        shown = ""
        for value in Any[1, 1.5, text, nothing]
            shown = string(shown, add_one(value), " ")
        end
        return string(shown, get_kind(get_open(Sheet(5))), get_kind(get_open(Label(7))), get_kind(get_open(text)))
    end
    """

@testset "each exact code and the general code of a method with type parameters has the answers for its types" begin
    program = compile_program(TYPE_PARAMETER_QUESTION_PROGRAM)
    calls = ["run_types" => "ab", "run_below" => "", "run_branches" => "abc", "run_open_types" => "ab", "run_tuple_types" => "ab", "run_open_branches" => "abc"]
    @test find_differences(program, TYPE_PARAMETER_QUESTION_PROGRAM, calls) == []
    @test only(run_calls(program, ["run_branches" => "abc"])).text == "22.53057-1"
end

# A place of the type `Type` holds the type of a value, as the field of an exception that names the type of a cell does.
const TYPE_PLACE_PROGRAM = TYPE_QUESTION_PROGRAM * """
    struct Write <: Exception
        name::Symbol
        kind::Type
    end
    @noinline function get_type(value)::Type
        return typeof(value)
    end
    function run_places(text::String)
        shown = ""
        for write in Write[Write(:first, Held{Int}), Write(:second, Label), Write(:third, get_type(get_open(Sheet(1))))]
            kind = write.kind
            shown = string(shown, nameof(kind), nameof(write.kind), nameof(supertype(kind)), " ", write.kind <: Holder, write.kind <: Item, Label <: write.kind, kind <: get_type(Label(1)),
                           kind <: Type, isabstracttype(kind), isconcretetype(write.kind), isstructtype(kind), ismutabletype(kind), isbitstype(kind), " ")
        end
        return string(shown, only_kind(Write[Write(:first, Held{Int})]), length(subtypes(Write(:first, Item).kind)), get_type(Int) <: Type, DataType <: Type, Type <: Any)
    end
    function only_kind(writes::Vector{Write})::Bool
        return writes[1].kind <: Holder
    end
    """

@testset "a question takes the type in a place of the type Type" begin
    program = compile_program(TYPE_PLACE_PROGRAM)
    @test find_differences(program, TYPE_PLACE_PROGRAM, ["run_places" => ""]) == []
end

# A side of `<:` can be a value that only the run knows. A value that is no type throws a `TypeError`, after the code computed both sides.
const OPEN_SIDE_PROGRAM = TYPE_QUESTION_PROGRAM * """
    struct Step
        type::Any
    end
    function make_steps()
        return Any[Label, Shape, Int, Sheet, Held{Int}, Box{Int}, DataType, NamedTuple, Any, Vector{Int}, Tuple{Int,Label}, 5, nothing, "Label", :Label, Label(1), Sheet(2), (1, 2), [Label], 2.5]
    end
    function find_name(count::Int)::Union{Nothing,DataType}
        if count > 1
            return nothing
        end
        return Label
    end
    function note!(calls::Vector{Int}, number::Int, value)::Any
        push!(calls, number)
        return value
    end
    function matches(step::Step, ::Type{T}) where {T}
        return step.type <: T
    end
    function show_open(step::Step)
        shown = ""
        try
            shown = string(step.type <: Item, step.type <: Union{Label,Sheet}, step.type <: Holder, step.type <: Any, Label <: step.type, step.type <: step.type)
            shown = string(shown, matches(step, Item), matches(step, Any), matches(step, Label))
        catch exception
            if exception isa TypeError
                shown = string(exception.func, exception.context)
            else
                shown = "another exception"
            end
        end
        return shown
    end
    function run_open(text::String)
        shown = ""
        for value in make_steps()
            shown = string(shown, show_open(Step(value)), " ")
        end
        return shown
    end
    function run_order(text::String)
        calls = Int[]
        shown = ""
        for value in Any[Label, 1]
            for other in Any[Item, "a"]
                try
                    shown = string(shown, note!(calls, 1, value) <: note!(calls, 2, other))
                catch exception
                    shown = string(shown, exception isa TypeError)
                end
            end
        end
        return string(shown, calls == [1, 2, 1, 2, 1, 2, 1, 2])
    end
    function run_union(text::String)
        shown = string(find_name(1) <: Item)
        try
            shown = string(shown, find_name(2) <: Item)
        catch exception
            shown = string(shown, " ", exception isa TypeError)
        end
        return shown
    end
    function run_stop(text::String)
        return string(get_open(text) <: Item)
    end
    """

@testset "a side of `<:` can be a value that only the run knows" begin
    calls = [name => "ab" for name in ("run_open", "run_order", "run_union", "run_stop")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(OPEN_SIDE_PROGRAM, calls; settings...) == []
    end
end

# In `value isa T`, the right side can be a value: an argument, a variable, a field, a call or an index. The answer for each value and each type is the one of Julia.
const TESTED_VALUES = ["1", "2.5", "UInt8(3)", "true", "'a'", "\"text\"", ":name", "nothing", "Label(1)", "Sheet(2)", "Empty()", "Box{Int}(1)", "Box{Any}(1)", "Box{Label}(Label(1))", "Held{Int}(1)",
                       "Slot{Int}(1)", "[1, 2]", "Any[1]", "Item[Label(1)]", "(1, 2)", "(1, \"a\")", "(get_open(1), 2)", "()", "(a = 1, b = \"b\")", "Label", "Item", "Box{Int}", "NamedTuple", "Union{Nothing,Int}", "width",
                       "ErrorException(\"e\")", "C_NULL"]
const TESTED_TYPES = ["Any", "Int", "Float64", "UInt8", "Bool", "Char", "String", "Symbol", "Nothing", "Number", "Integer", "Real", "AbstractString", "Function", "Exception", "Item", "Shape", "Label",
                      "Sheet", "Empty", "Box", "Box{Int}", "Box{Any}", "Box{Label}", "Held", "Held{Int}", "Holder", "Holder{Int}", "Slot{Int}", "Vector", "Vector{Int}", "Vector{Any}", "Vector{Item}",
                      "Tuple", "Tuple{Int,Int}", "Tuple{Int,String}", "Tuple{Any,Int}", "Tuple{}", "NamedTuple", "@NamedTuple{a::Int,b::String}", "DataType", "UnionAll", "typeof(width)",
                      "Union", "Union{Nothing,Int}", "Union{Label,Sheet}", "Union{Nothing,Item}", "Union{Int,String,Symbol}", "Union{Nothing,Box{Int}}", "Union{DataType,Function}"]
const OPEN_TEST_PROGRAM = TYPE_QUESTION_PROGRAM * """
    struct Declared
        name::Symbol
        type::Type
        other::Any
    end
    function list_values()
        return Any[$(join(TESTED_VALUES, ", "))]
    end
    function list_types()
        return Type[$(join(TESTED_TYPES, ", "))]
    end
    @noinline function test_type(value, type::Type)
        return value isa type
    end
    @noinline function test_data_type(value, type::DataType)
        if value isa type
            return "is"
        end
        return "is not"
    end
    @noinline function test_open(value, declared::Declared)
        return !(value isa declared.other) || value === nothing
    end
    @noinline function test_union(value::Union{Nothing,Label,Int}, type)
        return value isa type
    end
    function make_text(count::Int)
        return string(count)
    end
    function get_type_of(declared::Declared)
        return declared.type
    end
    function note!(calls::Vector{Int}, number::Int, value)::Any
        push!(calls, number)
        return value
    end
    function run_pairs(text::String)
        shown = ""
        for type in list_types()
            for value in list_values()
                if test_type(value, type)
                    shown = string(shown, "1")
                else
                    shown = string(shown, "0")
                end
                if test_open(value, Declared(:a, type, type)) == (value isa type) && value !== nothing
                    shown = string(shown, "different")
                end
            end
        end
        return shown
    end
    function run_known(text::String)
        shown = ""
        for type in list_types()
            shown = string(shown, 5 isa type, text isa type, Label(1) isa type, (1, 2) isa type, (text, get_open(1)) isa type, Label isa type, width isa type, Box{Int}(1) isa type, test_union(nothing, type),
                           test_union(Label(1), type), test_union(3, type), " ")
        end
        return shown
    end
    function run_forms(text::String)
        declared = Declared(:a, Item, Label)
        types = [Label, Sheet]
        value = get_open(Label(ncodeunits(text)))
        type = Sheet
        if ncodeunits(text) > 1
            type = Label
        end
        test = other -> other isa type
        shown = string(value isa declared.type, value isa declared.other, value isa types[1], value isa types[2], value isa type, value isa get_type_of(declared), value isa typeof(value), test(value), test(1))
        return string(shown, test_data_type(value, type), test_data_type(text, Int), " ", 5 isa typeof(ncodeunits(text)) && text isa typeof(make_text(1)))
    end
    function run_failure(text::String)
        shown = ""
        calls = Int[]
        for type in Any[5, nothing, text, Label(1), [Label], (Int, 1), Item]
            try
                shown = string(shown, note!(calls, 1, 1) isa note!(calls, 2, type))
            catch exception
                if exception isa TypeError
                    shown = string(shown, exception.func, exception.context, " ")
                end
            end
        end
        return string(shown, length(calls))
    end
    function run_end(text::String)
        return string(5 isa get_open(text))
    end
    """

@testset "the type of `value isa T` can be a value that only the run knows" begin
    calls = [name => "ab" for name in ("run_pairs", "run_known", "run_forms", "run_failure", "run_end")]
    @test find_errors(ask_about(OPEN_TEST_PROGRAM)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(OPEN_TEST_PROGRAM, calls; settings...) == []
    end
end

# The type `Core.AnyType` stands above each type whose values are types. A program can not write its name, but it can ask for it.
const ABOVE_PROGRAM = TYPE_QUESTION_PROGRAM * """
    function ask_type(type::Type)
        return string(nameof(type), " ", type, isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type), type isa DataType)
    end
    function find_top(type::Type)
        above = type
        while supertype(above) !== Any
            above = supertype(above)
        end
        return above
    end
    function run_known(text::String)
        return string(ask_type(supertype(DataType)), " ", ask_type(supertype(UnionAll)), " ", ask_type(supertype(Union)), " ", supertype(supertype(UnionAll)), " ", nameof(supertype(DataType)))
    end
    function run_open(text::String)
        shown = ""
        above = supertype(UnionAll)
        for type in Any[DataType, UnionAll, Union, above, Label, Int, Vector, Any]
            shown = string(shown, " ", type === Vector || find_top(type) === above, type <: above, above <: type, above === type, type isa above)
        end
        return string(shown, " ", above <: Type, " ", 1 isa above, " ", typeof(above), " ", supertype(typeof(get_open(Int))) === above, " ", above == supertype(get_open(Union)::Type))
    end
    """

@testset "the type above `DataType`, `UnionAll` and `Union` is a value" begin
    calls = ["run_known" => "", "run_open" => ""]
    @test find_errors(ask_about(ABOVE_PROGRAM)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(ABOVE_PROGRAM, calls; settings...) == []
    end
end

# Julia has an answer to each of these questions, and the language does not have it. No `catch` takes such an end.
const TYPE_LIMIT_PROGRAM = TYPE_QUESTION_PROGRAM * """
    function use_type(text::String)
        if text == "vector"
            return string(nameof(supertype(typeof(get_open([1])))))
        elseif text == "address"
            return string(nameof(supertype(get_open(Ptr{UInt8})::DataType)))
        elseif text == "matrix"
            return string(nameof(supertype(get_open(Matrix{Int})::DataType)))
        elseif text == "context"
            return string(nameof(supertype(typeof(get_open(IOContext(IOBuffer(), :compact => true))))))
        end
        try
            return get_open(5)::String
        catch
            type = typeof(get_open(catch_backtrace()))
            if text == "backtrace"
                return string(nameof(type))
            end
            return string(nameof(supertype(type)))
        end
    end
    function run_limit(text::String)
        try
            return use_type(text)
        catch exception
            return "a catch"
        end
    end
    """

@testset "a question ends the run when the language does not have the answer of Julia" begin
    above(name, type) = "`supertype` takes no $name, because the type above it in Julia is $type, which is no value in the language"
    ends = ["vector" => above("Vector{Int64}", "a `DenseVector`"), "address" => above("Ptr{UInt8}", "a `Ref`"), "matrix" => above("Matrix{Int64}", "a `DenseArray`"), "context" => above("IOContext", "`Base.AbstractPipe`"),
            "backtrace" => "`nameof` takes no type of a `catch_backtrace()`, because it is another one in Julia",
            "above a backtrace" => "`supertype` takes no type of a `catch_backtrace()`, because it is another one in Julia"]
    results = run_calls(compile_program(TYPE_LIMIT_PROGRAM), ["run_limit" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end

const QUESTION_ARGUMENTS = "label::Label, value, type::DataType, other::DataType, f::Function"

"The errors of the checker about the body of a function with the arguments `QUESTION_ARGUMENTS`, or its result type."
function check_body(body::String)
    program = ask_about("$(TYPE_QUESTION_PROGRAM)function f($QUESTION_ARGUMENTS)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [Compiler.show_function_types(message) for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Label, Any, DataType, DataType, Function)"))
    return program.names.texts[answer.result_type]
end

const GOOD_BODIES = [
    "return nameof(Label)" => "Symbol",
    "return nameof(typeof(value))" => "Symbol",
    "return nameof(f)" => "Symbol",
    "return nameof(width)" => "Symbol",
    "return nameof(typeof(width))" => "Symbol",
    "return nameof(typeof(x -> x))" => "Symbol",
    "return supertype(Label)" => "DataType",
    "return supertype(supertype(type))" => "DataType",
    "return get_type_without_braces(Label)" => "DataType",
    "return get_type_without_braces(Box{Int})" => "UnionAll",
    "return get_type_without_braces(type)" => "Type",
    "return promote_type(Int, Float64)" => "DataType",
    "return promote_type(Label, Sheet, typeof(label))" => "DataType",
    "return promote_type(type, Int)" => "Type",
    "return promote_type(value, other)" => "Type",
    "return type <: other" => "Bool",
    "return type <: Union{Label,Sheet}" => "Bool",
    "return Label <: Vector" => "Bool",
    "return type <: Vector" => "Bool",
    "return type <: Box{<:Integer}" => "Bool",
    "return type <: Type" => "Bool",
    "return type <: value" => "Bool",
    "return value <: Any" => "Bool",
    "return value isa type" => "Bool",
    "return label isa value" => "Bool",
    "return value isa typeof(label)" => "Bool",
    "return type <: Item && !(other <: Item) || Box <: type" => "Bool",
    "return isabstracttype(Item)" => "Bool",
    "return isconcretetype(type)" => "Bool",
    "return isstructtype(typeof(label))" => "Bool",
    "return ismutabletype(type)" => "Bool",
    "return isbitstype(type)" => "Bool",
    "return subtypes(Item)" => "Vector{Any}",
    "return subtypes(Holder)" => "Vector{Any}",
    "return subtypes(type)" => "Vector{Any}",
    "return list_argument_types(width, 1)" => "Vector{DataType}",
    "return list_argument_types(length, 3)" => "Vector{DataType}"]

const NEEDS_ABSTRACT_TYPE = "`subtypes` needs an abstract type of the program, and "
const NEEDS_PLACE = "`list_argument_types` needs the place of an argument as a number in the text, from 1 on"

# The questions about a value that can be a type and another thing. `kind` gives a value of the type `Any`, because the `K` of a `Tag{K}` can be a type and a number.
const OPEN_QUESTIONS = ["nameof(VALUE)", "supertype(VALUE)", "get_type_without_braces(VALUE)", "isabstracttype(VALUE)", "isconcretetype(VALUE)", "isstructtype(VALUE)", "ismutabletype(VALUE)", "isbitstype(VALUE)",
                        "fieldnames(VALUE)", "fieldcount(VALUE)", "hasfield(VALUE, :size)", "fieldtype(VALUE, :size)", "subtypes(VALUE)", "promote_type(VALUE, Int)", "promote_type(Label, VALUE)", "promote_type(Int8, VALUE, Float64)"]
const OPEN_TYPES = ["Label", "Sheet", "Item", "Holder{Int}", "Box{Int}", "Box", "Tag{3}", "Tuple{Int,Item}", "Int", "String", "Type", "AbstractVector"]
const OTHER_VALUES = ["3", "2.5", "true", "\"a\"", ":b", "nothing", "Label(1)", "width", "(1, 2)", "[1]"]
const OPEN_QUESTION_PROGRAM = TYPE_QUESTION_PROGRAM * """
    struct Tag{K}
        value::Int
    end
    function kind(tag::Tag{K}) where {K}
        return K
    end
    function pick(number::Int)::Union{Nothing,Function}
        if number == 1
            return width
        elseif number == 2
            return pick
        end
        return nothing
    end
    """ * join("function ask_$index(value)\n    return string($(replace(question, "VALUE" => "value")))\nend\n" for (index, question) in enumerate(OPEN_QUESTIONS))

# `subtypes` takes only an abstract type of the program without braces, and `get_type_without_braces` no type of the language that has braces in stock Julia. The text of a `TypeError` shows a
# function as its type, and the `FieldError` of Julia shows `Box{T}` for `Box` and `Type{T}` for `Type`.
has_other_text(question, value) = startswith(question, "subtypes") && value in OPEN_TYPES && value != "Item" || startswith(question, r"field(count|type)") && value == "width" || startswith(question, "fieldtype") && value in ("Box", "Type") ||
                                  startswith(question, "get_type_without_braces") && value in ("Type", "AbstractVector")

@testset "a question tests in the run whether its value is a type, as in stock Julia" begin
    calls = ["ask_$index($value)" for (index, question) in enumerate(OPEN_QUESTIONS) for type in [OPEN_TYPES; OTHER_VALUES] if !has_other_text(question, type) for value in (type, "get_open($type)")]
    append!(calls, ["ask_$index(kind(Tag{$value}(1)))" for index in eachindex(OPEN_QUESTIONS) for value in ("Item", "3", "true")])
    append!(calls, ["string(nameof(pick($number)))" for number in 1:3])
    text = OPEN_QUESTION_PROGRAM * join("function run_$index(text::String)\n    return $call\nend\n" for (index, call) in enumerate(calls))
    differences = [calls[parse(Int, chopprefix(run, "run_"))] => result.text for ((run, _), _, result) in find_differences(text, ["run_$index" => "" for index in eachindex(calls)])]
    @test differences == []
end

# The types of two and three parts of a list, and the type that `promote_type` gives for them.
const PROMOTED_TYPES = ["Int", "Int8", "UInt8", "Float64", "Float32", "Bool", "Char", "String", "Symbol", "Nothing", "Label", "Sheet", "Item", "Shape", "Holder{Int}", "Held{Int}", "Box{Int}", "Box{String}", "Vector{Int}", "Vector{Float64}",
                        "Vector{Any}", "Vector{Vector{Int}}", "Union{Nothing,Int}", "Union{Nothing,Float32}", "Union{Nothing,Label}", "Union{Int,String}", "Any", "Number", "Real", "Integer", "Signed", "AbstractString", "Tuple{Int,Int}",
                        "Tuple{Int,Float64}", "Tuple{Int}", "Pair{Symbol,Int}", "Pair{Symbol,Float64}", "Pair{Symbol,Any}", "Pair{String,Int}", "Function", "Exception", "BoundsError", "DataType"]

@testset "promote_type gives the type of the elements for the types of two or more values, as in stock Julia" begin
    joins = Tuple[(first, second) for first in PROMOTED_TYPES for second in PROMOTED_TYPES]
    append!(joins, [(PROMOTED_TYPES[mod1(index, end)], PROMOTED_TYPES[mod1(5index + 2, end)], PROMOTED_TYPES[mod1(7index + 3, end)]) for index in 1:200])
    append!(joins, [(PROMOTED_TYPES[mod1(3index, end)], PROMOTED_TYPES[mod1(5index + 1, end)], PROMOTED_TYPES[mod1(7index, end)], PROMOTED_TYPES[mod1(11index, end)]) for index in 1:50])
    calls = ["promote_type($(join(types, ", ")))" for types in joins]
    open_calls = ["promote_type($(join((isodd(index + place) ? "get_open($type)" : type for (place, type) in enumerate(types)), ", ")))" for (index, types) in enumerate(joins)]
    all_calls = [calls; open_calls]
    groups = collect(Iterators.partition(all_calls, 50))
    text = TYPE_QUESTION_PROGRAM * join("function run_$index(text::String)\n    return join_texts([$(join(("string($call)" for call in group), ", "))], \"; \")\nend\n" for (index, group) in enumerate(groups))
    for ((run, _), expected, result) in find_differences(text, ["run_$index" => "" for index in eachindex(groups)]; known_text = GENERATOR_LIBRARY * "\n")
        group = groups[parse(Int, chopprefix(run, "run_"))]
        texts = split(result.text, "; ")
        @test length(texts) == length(group)
        differences = [group[index] => texts[index] for (index, line) in enumerate(split(expected[2], "; ")) if line != texts[index]]
        @test differences == []
    end
end

const WRONG_BODIES = [
    "return nameof(label)" => ["`nameof` needs a type, label gives Label"],
    "return nameof(x -> x)" => ["`nameof` has no name for a closure; it takes a type or a function with a definition"],
    "return supertype(label)" => ["`supertype` needs a type, label gives Label"],
    "return nameof(supertype(label))" => ["`supertype` needs a type, label gives Label"],
    "return nameof(label <: Item)" => ["`<:` needs a type, label gives Label"],
    "return supertype(Vector{Int})" => ["`supertype` takes no Vector{Int}, because the type above it in Julia is a `DenseVector`, which is no value in the language"],
    "return supertype(Matrix{Int})" => ["`supertype` takes no Matrix{Int}, because the type above it in Julia is a `DenseArray`, which is no value in the language"],
    "return nameof(Type{Label})" => ["the type Type{Label}" * Compiler.NOT_CHECKED_YET],
    "return label <: Item" => ["`<:` needs a type, label gives Label"],
    "return value isa label" => ["`isa` needs a type, label gives Label"],
    "return value isa label.size" => ["`isa` needs a type, the value gives Int"],
    "return value isa width(label)" => ["`isa` needs a type, width(Label) gives Int"],
    "return type <: 5" => ["`<:` needs a type, the value gives Int"],
    "try\nwidth(label)\ncatch\nreturn nameof(typeof(catch_backtrace()))\nend\nreturn :a" => ["`nameof` takes no type of a `catch_backtrace()`, because it is another one in Julia"],
    "return isabstracttype(5)" => ["`isabstracttype` needs a type, the value gives Int"],
    "return subtypes(label)" => ["`subtypes` needs a type, label gives Label"],
    "return promote_type(Int, label)" => ["`promote_type` needs a type, label gives Label"],
    "return promote_type(type, other, Int, Int, value)" => ["`promote_type` of a value that can be another thing than a type takes at most 4 values; write a call in a call, as in `promote_type(promote_type(a, b), c)`"],
    "return subtypes(Label)" => ["$(NEEDS_ABSTRACT_TYPE)Label is no abstract type; test it with `isabstracttype` first"],
    "return subtypes(Box)" => ["$(NEEDS_ABSTRACT_TYPE)Box is no abstract type; test it with `isabstracttype` first"],
    "return subtypes(Union{Shape,Item})" => ["$(NEEDS_ABSTRACT_TYPE)Union{Item,Shape} is no abstract type; test it with `isabstracttype` first"],
    "return subtypes(Real)" => ["$(NEEDS_ABSTRACT_TYPE)Real is a type of the language, and Julia has other types below it"],
    "return subtypes(Any)" => ["$(NEEDS_ABSTRACT_TYPE)Any is a type of the language, and Julia has other types below it"],
    "return list_argument_types(f, 1)" => ["`list_argument_types` needs a function that the compiler knows, such as the name of one"],
    "return list_argument_types(value, 1)" => ["`list_argument_types` needs a function that the compiler knows, such as the name of one"],
    "return list_argument_types(label, 1)" => ["`list_argument_types` needs a function, and the value gives Label"],
    "return list_argument_types(5, 1)" => ["`list_argument_types` needs a function, and the value gives Int"],
    "return list_argument_types(x -> x, 1)" => ["`list_argument_types` takes no closure, which has one method"],
    "return list_argument_types(width, 0)" => [NEEDS_PLACE],
    "return list_argument_types(width, label.size)" => [NEEDS_PLACE]]

const WRONG_COUNTS = [
    "return supertype(Label, Item)" => "`supertype(Label, Item)`: `supertype` needs 1 values",
    "return isabstracttype()" => "`isabstracttype()`: `isabstracttype` needs 1 values",
    "return subtypes(Label, Item)" => "`subtypes(Label, Item)`: `subtypes` needs 1 values",
    "return promote_type()" => "`promote_type()`: `promote_type` needs a type, as in `promote_type(S, T)`",
    "return list_argument_types(width)" => "`list_argument_types(width)`: `list_argument_types` needs 2 values"]

@testset "the checker of the questions about types" begin
    @test [body => found for (body, expected) in GOOD_BODIES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in WRONG_BODIES for found in [check_body(body)] if found != expected] == []
    read_errors(body) = Compiler.read_definitions("function f(sheet)\n$body\nend\n", Compiler.make_program().names).error_messages
    @test [body => found for (body, expected) in WRONG_COUNTS for found in [read_errors(body)] if found != [expected]] == []
end

# The type of a value is not known where the method, the struct or a type in the text has an error, and a condition can still ask about this value. The condition then gives no
# error of its own, but one that calls a function that prints keeps its error.
const ASKED_CONDITIONS = ["kind == kind{Int}()", "kind{Int} == kind", "kind{kind} == 1", "ismutable(kind)", "isbits(kind)", "objectid(kind) == 1", "subtypes(kind) == kind", "kind <: Int", "kind[] == 1", "kind[1, 2] == 1",
                          "kind[end] == 1", "[kind...] == 1", "[kind] == 1", "kind::Int == 1", "copy(kind) == 1", "0 < kind < 2"]
const ASKED_PROGRAMS = [
    condition -> "struct Crate\n    size::Int\nend\nfunction use(crate::Crate)\n    provides(kind -> $condition)\n    return crate.kind\nend\n",
    condition -> "function use(kind::Missed)\n    requires($condition)\n    return 1\nend\n",
    condition -> "struct Crate\n    kind::Missed\nend\nmaintains(Crate, crate -> $(replace(condition, "kind" => "crate.kind")))\n"]

@testset "a condition can ask about a value whose type has an error" begin
    print_text = "function print_text()\n    println(\"a\")\n    return true\nend\n"
    find_messages(program, condition) = last.(find_errors(ask_about(print_text * program(condition))))
    for program in ASKED_PROGRAMS
        # The braces behind the read of a field are not in the language.
        conditions = filter(condition -> !contains(program(condition), ".kind{"), ASKED_CONDITIONS)
        expected = find_messages(program, "1 == 1")
        @test length(expected) == 1
        @test [condition => found for condition in conditions for found in [find_messages(program, condition)] if found != expected] == []
        printed = find_messages(program, "kind == 1 && print_text()")
        @test length(printed) == 2
        @test [condition => found for condition in conditions for found in [find_messages(program, "$condition && print_text()")] if found != printed] == []
    end
    # A type with an error can stand before the braces.
    crate = "struct Crate{T}\n    kind::Missed\nend\n"
    @test unique(last.(find_errors(ask_about(crate * "function use(kind::Missed)\n    requires(Crate{kind} == 1)\n    return 1\nend\n")))) == ["there is no type Missed"]
    # A value of the operation that changes an array keeps its error.
    find_changes(condition) = filter(contains("a `requires` keeps"), last.(find_errors(ask_about("function use(sizes::Vector{Int}, kind::Missed)\n    requires($condition)\n    return 1\nend\n"))))
    @test [length(find_changes(condition)) for condition in ("pop!(sizes) == kind", "sizes[1] == kind")] == [1, 0]
end

# The use that breaks the fact "exact types", for each body with one. The compiler has the answer in the other bodies.
const OPEN_BODIES = [
    "return nameof(type)" => "nameof",
    "return typeof(value)" => "typeof",
    "return nameof(typeof(value))" => "typeof",
    "return nameof(f)" => "nameof",
    "return supertype(type)" => "supertype",
    "return get_type_without_braces(type)" => "get_type_without_braces",
    "return promote_type(type, Int)" => "promote_type",
    "return promote_type(Int, typeof(value))" => "typeof",
    "return type <: other" => "<:",
    "return value <: Any" => "<:",
    "return value isa type" => "isa",
    "return Label <: type" => "<:",
    "return isabstracttype(type)" => "isabstracttype",
    "return isconcretetype(type)" => "isconcretetype",
    "return isconcretetype(typeof(value))" => "typeof",
    "return isstructtype(type)" => "isstructtype",
    "return ismutabletype(type)" => "ismutabletype",
    "return isbitstype(type)" => "isbitstype",
    "return subtypes(type)" => "subtypes",
    "return value isa Tuple{Vararg{Int}}" => "isa",
    "return value isa Union{Nothing,Tuple{Int,Vararg}}" => "isa"]
const EXACT_BODIES = [
    "return nameof(Label)", "return nameof(width)", "return nameof(typeof(label))", "return supertype(Label)", "return get_type_without_braces(typeof(label))", "return promote_type(Int, typeof(label))", "return promote_type(Int, UInt8, Nothing)", "return Label <: Item", "return type <: Any", "return isabstracttype(Item)",
    "return isconcretetype(typeof(label))", "return isstructtype(Label)", "return ismutabletype(Sheet)", "return isbitstype(Label)", "return subtypes(Item)", "return list_argument_types(width, 1)",
    "return value isa Tuple", "return value isa Tuple{Int,Label}", "return label isa Tuple{Vararg{Int}}"]

"The use that breaks the fact in the function with a body, or an empty text, and whether the machine code agrees with it."
function find_open_use(body::String)
    slot = "f(Label, Any, DataType, DataType, Function)"
    program = ask_about("$(TYPE_QUESTION_PROGRAM)function f($QUESTION_ARGUMENTS)\n$body\nend\n")
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    is_right = isempty(find_errors(program)) && check_exact_types(program, slot)[2]
    summary.values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES && return "", is_right
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
    return program.names.texts[cause.name], is_right && cause.kind == Compiler.STEP_OPEN_USE
end

@testset "a function has exact types unless only the run knows the type of a question, and its machine code agrees" begin
    @test [body => found for (body, use) in [OPEN_BODIES; EXACT_BODIES .=> ""] for found in [find_open_use(body)] if found != (use, true)] == []
end

"Whether the machine code of the function with a body asks the run process about a type, and whether it holds a text."
function find_run_question(body::String, text::String)
    program = ask_about("$(TYPE_QUESTION_PROGRAM)function f($QUESTION_ARGUMENTS)\n$body\nend\n")
    code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, "f(Label, Any, DataType, DataType, Function)")).text
    return contains(code, "@ask_type("), contains(code, text)
end

@testset "the code holds the name of a type of the language, and no name of a type of the program" begin
    in_code = ["Int" => "Int64", "Float64" => "Float64", "Real" => "Real", "Function" => "Function", "Vector{Label}" => "Array", "Tuple{Label}" => "Tuple"]
    @test [type => found for (type, name) in in_code for found in [find_run_question("return nameof($type)", name)] if found != (false, true)] == []
    in_run = ["Label" => "Label", "Item" => "Item", "Box{Int}" => "Box", "typeof(label)" => "Label"]
    @test [type => found for (type, name) in in_run for found in [find_run_question("return nameof($type)", name)] if found != (true, false)] == []
end

const TYPE_LIST_PROGRAM = TYPE_QUESTION_PROGRAM * """
    abstract type Deep <: Holder{Int} end
    struct Ring <: Deep end
    abstract type Kind end
    const Alias = Kind
    struct Aliased <: Alias end
    abstract type Left <: Kind end
    abstract type Right <: Kind end
    abstract type Lone end
    struct Zebra <: Right
        size::Int
    end
    struct Ant <: Right end
    mutable struct Mole <: Right end
    abstract type Format end
    struct JsonFormat <: Format end
    struct YamlFormat <: Format end
    struct TextFormat <: Format end
    function get_extensions(format::YamlFormat)
        return [".yaml"]
    end
    function get_extensions(format::JsonFormat)
        return [".json"]
    end
    function get_extensions(format::JsonFormat, depth::Int)
        return [".json"]
    end
    function get_extensions(format::Format, name::String)
        return [name]
    end
    function get_extensions(count::Int; is_long::Bool = false)
        return [string(count, is_long)]
    end
    function pair_up(first::Any, second::Float64 = 1.5, third::Vector{Int} = [1])
        return first
    end
    function pair_up(first::Tuple{Int,String}, second::Item)
        return first
    end
    function Base.length(sheet::Sheet)
        return sheet.size
    end
    @noinline function show_types(types::Vector{Any})::String
        shown = string(length(types))
        for type in types
            shown = string(shown, " ", type::DataType)
        end
        return shown
    end
    @noinline function list_leaves(type::DataType)::String
        if !isabstracttype(type)
            return string(nameof(type), " ")
        end
        shown = string("(", nameof(type), " ")
        for subtype in subtypes(type)
            shown = string(shown, list_leaves(subtype::DataType))
        end
        return string(shown, ") ")
    end
    @noinline function count_subtypes(items::Vector{T})::Int where {T}
        return length(subtypes(T))
    end
    @noinline function count_types(f::F)::Int where {F<:Function}
        return length(list_argument_types(f, 1))
    end
    function run_known(text::String)
        shown = string(show_types(subtypes(Kind)), show_types(subtypes(Right)), show_types(subtypes(Lone)), show_types(subtypes(Format)), show_types(subtypes(Deep)))
        shown = string(shown, show_types(subtypes(Holder{Int})), show_types(subtypes(Holder{Vector{Int}})), show_types(subtypes(Holder{String})))
        return string(shown, subtypes(Right), subtypes(Lone), typeof(subtypes(Kind)), count_subtypes(Right[]), count_subtypes(Deep[]))
    end
    function run_found(text::String)
        return string(list_leaves(Kind), list_leaves(Right), list_leaves(Format), list_leaves(Lone), list_leaves(get_open(Deep)::DataType), list_leaves(Ant))
    end
    function run_places(text::String)
        shown = string(list_argument_types(get_extensions, 1), list_argument_types(get_extensions, 2), list_argument_types(get_extensions, 3))
        shown = string(shown, list_argument_types(pair_up, 1), list_argument_types(pair_up, 2), list_argument_types(pair_up, 3), list_argument_types(length, 1))
        return string(shown, typeof(list_argument_types(length, 7)), count_types(get_extensions), count_types(pair_up), list_argument_types(get_extensions, 1)[2] === JsonFormat)
    end
    """

@testset "subtypes and list_argument_types give the types in the order of their names" begin
    program = compile_program(TYPE_LIST_PROGRAM)
    @test find_differences(program, TYPE_LIST_PROGRAM, ["run_known" => "", "run_found" => "", "run_places" => ""]) == []
    @test [result.text for result in run_calls(program, ["run_found" => ""])] ==
          ["(Kind Aliased (Left ) (Right Ant Mole Zebra ) ) (Right Ant Mole Zebra ) (Format JsonFormat TextFormat YamlFormat ) (Lone ) (Deep Ring ) Ant "]
end

# A list ends the run when it holds a type that is no value of the language.
const TYPE_LIST_LIMIT_PROGRAM = TYPE_QUESTION_PROGRAM * """
    function measure(item::Union{Label,Sheet})
        return item.size
    end
    function measure(items::Vector{T}) where {T}
        return length(items)
    end
    function measure(first::Int, box::Box)
        return first
    end
    function fold(first::T, second::Vector{T}) where {T}
        return first
    end
    function count_options(options::NamedTuple)
        return 1
    end
    function use_list(text::String)
        if text == "union"
            return length(list_argument_types(measure, 1))
        elseif text == "open type"
            return length(list_argument_types(measure, 2))
        elseif text == "type parameter"
            return length(list_argument_types(fold, 1))
        elseif text == "names"
            return length(list_argument_types(count_options, 1))
        elseif text == "struct"
            return length(subtypes(typeof(get_open(Label(1)))))
        elseif text == "language"
            return length(subtypes(supertype(typeof(get_open(1)))))
        elseif text == "any"
            return length(subtypes(supertype(typeof(get_open("a")::Any))))
        elseif text == "braces"
            return length(subtypes(supertype(typeof(get_open(Held(1))))))
        end
        return 0
    end
    function run_limit(text::String)
        try
            return string(use_list(text))
        catch exception
            return "a catch"
        end
    end
    """

@testset "a list of types ends the run when it needs what the language does not have" begin
    describe_family(name) = "$name has the type `UnionAll`, so an array of the type `Vector{DataType}` can not hold it"
    ends = ["union" => "Union{Label, Sheet} has the type `Union`, so an array of the type `Vector{DataType}` can not hold it", "open type" => describe_family("Box"),
            "type parameter" => "a method has a type with a type parameter at this place, which is no value in the language",
            "names" => describe_family("NamedTuple"),
            "struct" => "$(NEEDS_ABSTRACT_TYPE)Label is no abstract type; test it with `isabstracttype` first",
            "language" => "$(NEEDS_ABSTRACT_TYPE)Signed is a type of the language, and Julia has other types below it",
            "any" => "$(NEEDS_ABSTRACT_TYPE)AbstractString is a type of the language, and Julia has other types below it",
            "braces" => "the types below Holder{Int64}, which only the run knows, are not in the language yet"]
    results = run_calls(compile_program(TYPE_LIST_LIMIT_PROGRAM), ["run_limit" => first(pair) for pair in ends])
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end
