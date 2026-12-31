# A type parameter as a value in a general code, which one code has for all types: `(T, 1)`, `Any[T]`, `string(T)` and `T(size)`. Only the run knows the type. Stock Julia runs the same program.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const TYPE_VALUE_PROGRAM = """
    struct Label
        size::Int
    end
    struct Box{T}
        value::T
    end
    struct Holder
        type::Any
    end
    struct Pair2{A,B}
        first::A
        second::B
    end
    function hide(value)::Any
        return value
    end
    function take(value)
        return string("one ", value)
    end
    function take(value, other; scale = 1)
        return string("two ", value, " ", other, " ", scale)
    end
    function show_open(value)::String
        return string(value, " ", typeof(value))
    end
    function try_make(action::F)::String where {F}
        try
            return show_open(action())
        catch exception
            return string(typeof(exception))
        end
    end
    function print_type(::Type{T})::String where {T}
        output = IOBuffer()
        print(output, T, " ")
        println(output, T)
        show(output, T)
        return String(take!(output))
    end
    """

# The types that only the run knows, and the values of `value`.
const OPEN_TYPES = ["Int", "String", "Label", "Box{Int}", "Box", "Vector{Int}", "Vector", "Any", "Real", "Union{Nothing,Int}", "Tuple{Int,Int}", "DataType"]

const TYPE_VALUE_FORMS = [
    "T", "(T, 1)", "(1, T, T)", "((T, 1), T)", "(T, value...)", "(value..., T)", "(a = T, b = 1)", "Any[T]", "Any[1, T]", "Any[T, value...]", "Type[T, Int]", "string(T)", "string(\"a\", T, 1)", "\"\$T and \$value\"", "repr(T)",
    "hash(T) == hash(hide(T))", "hash(T, UInt(1)) == hash(hide(T), UInt(1))", "objectid(T) == objectid(hide(T))", "typeof(T)", "T == Int", "T != Int", "isequal(T, Int)", "T === hide(T)", "take(T)", "take(T, 1)", "take(1, T; scale = T)",
    "take(T, 1; scale = 2)", "Holder(T)", "Holder(T).type === T", "T => 1", "1 => T", "let items = Any[1]; push!(items, T); items end", "Dict{Any,Any}(T => 1)[T]", "get(Dict{Any,Any}(), T, 1)", "value isa T ? T : nothing", "isa(1, T)", "T in Any[Int, String]",
    "[T for _ in 1:2][2]", "(() -> T)()", "(x -> (T, x))(1)", "Any[Box{T}, 1]", "(Box{T}, 1)", "string(Box{T})", "typeof(Box{T})", "Any[Pair2{T,Int}]", "ismutable(T)", "isbits(T)", "try_make(() -> throw(ArgumentError(string(T))))",
    "try_make(() -> error(\"no \", T))", "print_type(T)", "let type = T; (type, 1) end", "(size = 1; T)", "[1, 2][T === Int ? 1 : 2]", "T isa DataType", "T isa Type && !(T isa Int)", "Holder((T, T)).type[2]"]
"The types that are no `Any`: `Union{Any,Nothing}` ends the run, because a union as a value has no member below another one."
const JOINED_TYPE_FORMS = ["Union{T,Nothing}", "(Union{T,Nothing}, 1)", "(Tuple{T,Int}, 1)", "string(Tuple{T,Int}[])", "typeof(Union{T,Nothing}[])", "map(item -> (T, item), [1, 2])", "typeof(Dict{T,Int}())"]
"The forms that make a value of the type. The values fit only some types."
const TYPE_CALLS = ["try_make(() -> T(value[1]))", "try_make(() -> T(3))", "try_make(() -> (T(3), T))", "try_make(() -> Any[T(value...)])", "try_make(() -> string(T(3), T))"]
const MADE_TYPES = ["Int", "Label", "Box{Int}", "Box", "Float64", "UInt8", "Holder"]

"Each form with the types that it gets."
const FORMS_WITH_TYPES = [[form => OPEN_TYPES for form in TYPE_VALUE_FORMS]; [form => filter(!=("Any"), OPEN_TYPES) for form in JOINED_TYPE_FORMS]; [form => MADE_TYPES for form in TYPE_CALLS];
                          "sizeof(T)" => ["Int", "Float64", "UInt8"]]

"The functions of the forms: each one has the type as `Type{T}`, as a value of a caller that does not know it."
const FORM_FUNCTIONS = join("function form_$index(::Type{T}, value) where {T}\n return $form\nend\n" for (index, (form, _)) in enumerate(FORMS_WITH_TYPES))
const FORM_CALLS = ["return string($(join(("show_open(form_$index(hide($type), (3,)))" for type in types), ", \"; \", ")))" for (index, (_, types)) in enumerate(FORMS_WITH_TYPES)]

# The bodies with `tell` have the type of an argument, of the elements of an array and of a value in braces. All bodies stand in one program, because the compile of the library functions that they
# share is a large part of the cost.
@testset "a type parameter whose type only the run knows is a value" begin
    text = TYPE_VALUE_PROGRAM * FORM_FUNCTIONS * """
        function tell(value::T) where {T}
            return (T, string(T), Any[T], Holder(T))
        end
        function tell_items(items::Vector{T}) where {T}
            return (T, length(items), string(T))
        end
        function tell_box(box::Box{T}, other::S) where {T,S}
            return (T, S, [T, S][2], string(Pair2{T,S}))
        end
        function tell_limit(value::T, other = T; type = T) where {T<:Union{Int,Label}}
            return (type, other, "\$type")
        end
        """
    values = ["1", "\"a\"", "Label(1)", "Box(1)", "[1]", "nothing", "(1, \"a\")", "Int"]
    bodies = [["return show_open(tell(hide($value)))" for value in values]; ["return show_open(tell_items(hide($items)))" for items in ("[1]", "Any[1]", "[Label(1)]", "[\"a\"]", "Union{Nothing,Int}[1]")];
              ["return show_open(tell_box(hide(Box($value)), hide($other)))" for value in ("1", "\"a\"") for other in values]; ["return show_open(tell_limit(hide($value)))" for value in ("1", "Label(2)")];
              "return show_open(tell_limit(hide(1); type = 3))"; "return show_open(tell_limit(hide(1), 2))"]
    @test compare_bodies(CALL_LIBRARY, text, [FORM_CALLS; bodies]) == []
end
