# The questions about types: `nameof`, `supertype`, `<:`, `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype` and `isbitstype`. Each run is compared with stock
# Julia, for a type in the text, for the `typeof` of a value, and for a type that only the run knows.

load_helpers("LanguageRun", "LanguageText", "OpenStep")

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
    @test find_differences(program, FUNCTION_NAME_PROGRAM, ["run_known" => "", "run_found" => "", "run_effects" => ""]) == []
    results = run_calls(program, ["run_known" => "", "run_effects" => "", "run_closure" => ""])
    @test [result.text for result in results] == ["width change! + length width push!", "Sheettruetruefalsefalsetruetruetruetruefalse9",
                                                  "`nameof` has no name for a closure; it takes a type or a function with a definition"]
    @test last(results).outcome == Giulia.stopped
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

# Julia has an answer to each of these questions, and the language does not have it. No `catch` takes such an end.
const TYPE_LIMIT_PROGRAM = TYPE_QUESTION_PROGRAM * """
    function use_type(text::String)
        if text == "vector"
            return string(nameof(supertype(typeof(get_open([1])))))
        elseif text == "address"
            return string(nameof(supertype(get_open(Ptr{UInt8})::DataType)))
        elseif text == "type"
            return string(nameof(supertype(typeof(get_open(Int)))))
        elseif text == "context"
            return string(nameof(supertype(typeof(get_open(IOContext(IOBuffer(), :compact => true))))))
        elseif text == "function"
            return string(nameof(typeof(get_open(width))))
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
    ends = ["vector" => above("Vector{Int64}", "a `DenseVector`"), "address" => above("Ptr{UInt8}", "a `Ref`"), "type" => above("DataType", "`Type`"),
            "context" => above("IOContext", "`Base.AbstractPipe`"), "function" => "`nameof` takes no type of a function; write `nameof(f)` for the name of the function",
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
    "return supertype(Label)" => "DataType",
    "return supertype(supertype(type))" => "DataType",
    "return get_type_without_braces(Label)" => "DataType",
    "return get_type_without_braces(Box{Int})" => "UnionAll",
    "return get_type_without_braces(type)" => "Type",
    "return type <: other" => "Bool",
    "return type <: Union{Label,Sheet}" => "Bool",
    "return Label <: Vector" => "Bool",
    "return type <: Vector" => "Bool",
    "return type <: Box{<:Integer}" => "Bool",
    "return type <: Type" => "Bool",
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

const WRONG_BODIES = [
    "return nameof(label)" => ["`nameof` needs a type, label gives Label"],
    "return nameof(value)" => ["`nameof` needs a type, value gives Any; test it with `isa Type` first"],
    "return nameof(typeof(width))" => ["`nameof` takes no type of a function; write `nameof(f)` for the name of the function"],
    "return nameof(x -> x)" => ["`nameof` has no name for a closure; it takes a type or a function with a definition"],
    "return supertype(label)" => ["`supertype` needs a type, label gives Label"],
    "return nameof(supertype(label))" => ["`supertype` needs a type, label gives Label"],
    "return nameof(label <: Item)" => ["`<:` needs a type, label gives Label"],
    "return supertype(Vector{Int})" => ["`supertype` takes no Vector{Int}, because the type above it in Julia is a `DenseVector`, which is no value in the language"],
    "return nameof(Type)" => ["the type Type as a value" * Compiler.NOT_CHECKED_YET],
    "return supertype(DataType)" => ["`supertype` takes no DataType, because the type above it in Julia is `Type`, which is no value in the language"],
    "return label <: Item" => ["`<:` needs a type, label gives Label"],
    "return type <: value" => ["`<:` needs a type, value gives Any; test it with `isa Type` first"],
    "return type <: 5" => ["`<:` needs a type, the value gives Int"],
    "try\nwidth(label)\ncatch\nreturn nameof(typeof(catch_backtrace()))\nend\nreturn :a" => ["`nameof` takes no type of a `catch_backtrace()`, because it is another one in Julia"],
    "return isabstracttype(5)" => ["`isabstracttype` needs a type, the value gives Int"],
    "return subtypes(label)" => ["`subtypes` needs a type, label gives Label"],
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
    "return list_argument_types(width)" => "`list_argument_types(width)`: `list_argument_types` needs 2 values"]

@testset "the checker of the questions about types" begin
    @test [body => found for (body, expected) in GOOD_BODIES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in WRONG_BODIES for found in [check_body(body)] if found != expected] == []
    read_errors(body) = Compiler.read_definitions("function f(sheet)\n$body\nend\n", Compiler.make_program().names).error_messages
    @test [body => found for (body, expected) in WRONG_COUNTS for found in [read_errors(body)] if found != [expected]] == []
end

# The use that breaks the fact "exact types", for each body with one. The compiler has the answer in the other bodies.
const OPEN_BODIES = [
    "return nameof(type)" => "nameof",
    "return nameof(typeof(value))" => "nameof",
    "return nameof(f)" => "nameof",
    "return supertype(type)" => "supertype",
    "return get_type_without_braces(type)" => "get_type_without_braces",
    "return type <: other" => "<:",
    "return Label <: type" => "<:",
    "return isabstracttype(type)" => "isabstracttype",
    "return isconcretetype(typeof(value))" => "isconcretetype",
    "return isstructtype(type)" => "isstructtype",
    "return ismutabletype(type)" => "ismutabletype",
    "return isbitstype(type)" => "isbitstype",
    "return subtypes(type)" => "subtypes"]
const EXACT_BODIES = [
    "return nameof(Label)", "return nameof(width)", "return nameof(typeof(label))", "return supertype(Label)", "return get_type_without_braces(typeof(label))", "return Label <: Item", "return type <: Any", "return isabstracttype(Item)",
    "return isconcretetype(typeof(label))", "return isstructtype(Label)", "return ismutabletype(Sheet)", "return isbitstype(Label)", "return subtypes(Item)", "return list_argument_types(width, 1)"]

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
