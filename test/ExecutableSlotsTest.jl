# Which functions `giulia build` puts into an executable: a method of an open call only when the program can make a value for it.

load_helpers("LanguageText", "NewServerUse")

const VALUES = """
    struct Small
        number::Int
    end

    struct Other
        text::String
    end

    function Base.show(io::IO, value::Small)
        print(io, "<", value.number, ">")
    end

    function name_kind(value)::String
        return "another"
    end

    function name_kind(value::Small)::String
        return "small"
    end

    function name_kind(value::Other)::String
        return "other"
    end

    function print_kinds(values::Vector{Any})
        for value in values
            println(name_kind(value))
        end
    end
    """

# The type `Small` stands only in the braces of another type, and no code makes a value of it. The code of an open call copies a very small method, so `name_slowly` has a loop.
const KINDS = """
    struct Kind{T}
    end

    function make_list(kind::Kind{T}) where {T}
        return Vector{T}(undef, 1)
    end

    function name_slowly(value)::String
        return "another"
    end

    function name_slowly(value::Small)::String
        text = "small"
        for index in 1:2
            text = string(text, " ", index)
        end
        return text
    end
    """

# No code names `Dot` to make a value of it: only the list of the types below `Shape`, and the methods that a call compares with it.
const LISTED_TYPES = """
    abstract type Shape
    end

    struct Dot <: Shape
        number::Int
    end

    @noinline function make_value(kind::Type{T}) where {T}
        return Vector{T}(undef, 1)[1]
    end

    @noinline function name_slowly(value)::String
        return "another"
    end

    @noinline function name_slowly(value::Dot)::String
        text = "dot"
        for index in 1:2
            text = string(text, " ", index)
        end
        return text
    end
    """

# Only the run knows whether `value.part` reads the field of `Plain` or calls the own method of `Counted`, which makes a `Small` or an `Other`.
const OWN_PROPERTIES = """
    struct Plain
        part::Int
        count::Int
    end

    mutable struct Counted
        part::Int
        count::Int
    end

    function Base.getproperty(value::Counted, name::Symbol)::Any
        if name === :part
            return Small(getfield(value, :part))
        end
        return Other(string(getfield(value, :count)))
    end
    """

# Each program makes a value only in one way, and an open call then needs a method for this value: the name, the definitions, the start function, and the output.
# A program with a missing source ends with the error of the run process.
const SOURCES = [
    ("a constructor", "", "print_kinds(Any[Small(1), Other(\"a\"), 2])", "small\nother\nanother\n"),
    ("a part of a tuple", "", "println(Any[(Small(1), \"a\"), 2][1])", "(<1>, \"a\")\n"),
    ("a part of a tuple with names", "", "println(Any[(a = Small(1),), 2][1])", "(a = <1>,)\n"),
    ("the parts of a tuple with names that `map` makes", "", "values = Any[map(number -> Small(number), (a = 1, b = 2)), 2]\n    println(values[1])\n    println(name_kind(values[1][:b]))",
     "(a = <1>, b = <2>)\nsmall\n"),
    ("a field and an element of a field", """
        struct Outer
            small::Small
            others::Vector{Other}
        end

        function get_part(value, name::Symbol)
            return getfield(value, name)
        end
        """, "values = Any[Outer(Small(1), [Other(\"x\")]), 2]\n    println(values[1])\n    println(name_kind(get_part(values[1], :small)))",
     "Outer(<1>, Other[Other(\"x\")])\nsmall\n"),
    ("a field of a union", """
        struct Row
            small::Union{Nothing,Small}
        end

        function name_kind(value::Nothing)::String
            return "nothing"
        end
        """, "for row in Any[Row(Small(1)), Row(nothing)]\n        println(name_kind(getfield(row, :small)))\n    end", "small\nnothing\n"),
    ("the result of a method that an open call selects", """
        function make_part(value::Int)
            return Small(value)
        end

        function make_part(value::String)
            return Other(value)
        end
        """, "values = Any[1, \"b\"]\n    println(name_kind(make_part(values[1])), name_kind(make_part(values[2])))", "smallother\n"),
    ("the result of a method with a keyword", """
        function draw(value::Int; size = 1)
            return Small(size)
        end

        function draw(value::String; size = 1)
            return Other(value)
        end
        """, "values = Any[1, \"b\"]\n    println(name_kind(draw(values[1]; size = 3)), name_kind(draw(values[2])))", "smallother\n"),
    ("a value in the result of a small method that the code of an open call copies", """
        function wrap(value::Int)
            return Any[Small(value)]
        end

        function wrap(value::String)
            return Any[value]
        end
        """, "values = Any[1, \"b\"]\n    println(name_kind(wrap(values[1])[1]), name_kind(wrap(values[2])[1]))", "smallanother\n"),
    ("a constructor and a function that take more than 12 values, only from a list", """
        struct Wide
            a1::Int
            a2::Int
            a3::Int
            a4::Int
            a5::Int
            a6::Int
            a7::Int
            a8::Int
            a9::Int
            a10::Int
            a11::Int
            a12::Int
            a13::Int
            last::Any
        end
        function name_wide(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14)
            return name_kind(a14)
        end
        function call_list(call, values)
            return call(values...)
        end
        """, "values = Any[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, Small(14)]\n    println(name_kind(call_list(Any[Wide, 1][1], values).last))\n    println(call_list(Any[name_wide, 1][1], values))\n    " *
             "try\n        call_list(Any[Wide, 1][1], Any[values..., 15])\n    catch exception\n        println(exception isa MethodError)\n    end", "small\nsmall\ntrue\n"),
    ("the result of a closure", "", "makers = Any[number::Int -> Small(number)]\n    println(name_kind(makers[1](1)))", "small\n"),
    ("a value that a closure keeps", "", "kept = Small(1)\n    makers = Any[() -> kept, 2]\n    println(name_kind(makers[1]()))", "small\n"),
    ("the result of a function that is a value", """
        function make_small(number::Int)
            return Small(number)
        end
        """, "makers = Any[make_small]\n    println(name_kind(makers[1](1)))", "small\n"),
    ("the result of a function that is a value, in a call with a keyword", """
        function make_small(number::Int; size::Int = 1)
            return Small(number * size)
        end
        """, "makers = Any[make_small]\n    println(name_kind(makers[1](1; size = 2)))", "small\n"),
    ("the result of a function that is a value, in a call with a list of keywords", """
        function make_small(number::Int; size::Int = 1)
            return Small(number * size)
        end

        function call_maker(maker, options::NamedTuple)
            return maker(1; options...)
        end
        """, "makers = Any[make_small]\n    println(name_kind(call_maker(makers[1], (size = 2,))))", "small\n"),
    ("the result of a closure with a keyword", "", "makers = Any[(number::Int; size::Int = 1) -> Small(number * size)]\n    println(name_kind(makers[1](1; size = 2)))", "small\n"),
    ("the result of a struct that is a function", """
        struct Adder
            step::Int
        end

        function (adder::Adder)(value::Int)
            return Small(value + adder.step)
        end
        """, "makers = Any[Adder(2)]\n    println(name_kind(makers[1](1)))", "small\n"),
    ("an exception that the run process throws", """
        function name_kind(value::BoundsError)::String
            return "bounds"
        end

        function name_kind(value::DivideError)::String
            return "divide"
        end
        """, "values = Int[]\n    try\n        println(values[length(arguments) + 1])\n    catch exception\n        println(name_kind(exception))\n        println(exception)\n    end",
     "bounds\nBoundsError(Int64[], (1,))\n"),
    ("the exception of a task", """
        function name_kind(value::TaskFailedException)::String
            return "failed"
        end
        """, "task = @async error(\"stop\")\n    try\n        wait(task)\n    catch exception\n        println(name_kind(exception))\n    end", "failed\n"),
    ("a struct whose type the run makes", """
        struct Held{T}
            value::T
        end

        function hold(value::T) where {T}
            return Held{T}(value)
        end

        function name_kind(value::Held{Small})::String
            return "held"
        end
        """, "values = Any[Small(1), 2]\n    println(name_kind(hold(values[1])), name_kind(hold(values[2])))", "heldanother\n"),
    ("a struct with a call for one type, whose type the run makes", """
        struct Held{T}
            value::T
        end

        @noinline function hold(value::Any)::Any
            return Held(value)
        end

        @noinline function (held::Held{Small})(text::Any)
            return string("held ", text)
        end
        """, "values = Any[Small(1), 2]\n    print(hold(values[1])(values[2]), applicable(hold(values[1]), 3), applicable(hold(values[2]), 3), \"\\n\")", "held 2truefalse\n"),
    ("a struct with a call for one type and a call for each type, whose type the run makes", """
        struct Held{T}
            value::T
        end

        @noinline function hold(value::Any)::Any
            return Held(value)
        end

        @noinline function (held::Held{Float64})(number::Int)
            return string("held ", held.value, number)
        end

        @noinline function (held::Held)(text::String)
            return text
        end
        """, "values = Any[2.5, 2]\n    println(hold(values[1])(values[2]))", "held 2.52\n"),
    ("a struct with a call for each type, and another function with a method for one type, whose type the run makes", """
        struct Held{T}
            value::T
        end

        @noinline function hold(value::Any)::Any
            return Held(value)
        end

        @noinline function (held::Held)(number::Int)
            return string("number ", number)
        end

        @noinline function (held::Held)(text::String)
            return text
        end

        @noinline function name_kind(held::Held{Float64})
            return "real"
        end

        @noinline function name_kind(held::Held)
            return "another"
        end
        """, "values = Any[2.5, 2]\n    println(name_kind(hold(values[1])), name_kind(hold(values[2])), hold(values[1])(values[2]))", "realanothernumber 2\n"),
    ("an array whose type the run makes", """
        function name_kind(value::Vector{Small})::String
            return "list"
        end

        function collect_two(value::T) where {T}
            return [value, value]
        end

        function make_list(value::T) where {T}
            return T[value]
        end
        """, "values = Any[Small(1), 2]\n    println(name_kind(collect_two(values[1])), name_kind(collect_two(values[2])), name_kind(make_list(values[1])))", "listanotherlist\n"),
    ("an array that a closure in a method with type parameters makes", """
        function name_kind(value::Vector{Small})::String
            return "list"
        end

        function make_maker(value::T) where {T}
            return () -> T[value]
        end
        """, "values = Any[Small(1), 2]\n    makers = Any[make_maker(values[1]), 2]\n    println(name_kind(makers[1]()))", "list\n"),
    ("an element that no code wrote, with a type from the braces of a value", KINDS, "kinds = Any[Kind{Small}(), 2]\n    println(name_slowly(make_list(kinds[1])[1]))", "small 1 2\n"),
    ("a type in the braces of a type in braces", KINDS * """
        function make_list(kind::Kind{Kind{T}}) where {T}
            return Vector{T}(undef, 1)
        end
        """, "kinds = Any[Kind{Kind{Small}}(), 2]\n    println(name_slowly(make_list(kinds[1])[1]))", "small 1 2\n"),
    ("a type in the braces of the type above", KINDS * """
        abstract type Shape{T} end

        abstract type Round{T} <: Shape{T} end

        struct Ball <: Round{Small}
        end

        function make_list(shape::Shape{T}) where {T}
            return Vector{T}(undef, 1)
        end
        """, "shapes = Any[Ball(), 2]\n    println(name_slowly(make_list(shapes[1])[1]))", "small 1 2\n"),
    ("a type in the braces of an abstract type in braces", KINDS * """
        abstract type Shape{T} end

        function make_list(kind::Kind{Shape{T}}) where {T}
            return Vector{T}(undef, 1)
        end
        """, "kinds = Any[Kind{Shape{Small}}(), 2]\n    println(name_slowly(make_list(kinds[1])[1]))", "small 1 2\n"),
    ("a type in a tuple in braces", KINDS * """
        function make_list(kind::Kind{Tuple{Int,T}}) where {T}
            return Vector{T}(undef, 1)
        end
        """, "kinds = Any[Kind{Tuple{Int,Small}}(), 2]\n    println(name_slowly(make_list(kinds[1])[1]))", "small 1 2\n"),
    ("a field that a constructor leaves without a value", KINDS * """
        mutable struct Cell{T}
            size::Int
            item::T

            function Cell{T}(size::Int) where {T}
                return new{T}(size)
            end
        end

        function make_cell(kind::Kind{T}) where {T}
            return Cell{T}(1)
        end
        """, "kinds = Any[Kind{Small}(), 2]\n    println(name_slowly(getfield(make_cell(kinds[1]), :item)))", "small 1 2\n"),
    ("a field without a value whose type has a type parameter and the type", KINDS * """
        struct Both{T,S}
            first::T
            second::S
        end

        mutable struct Cell{T}
            size::Int
            item::Both{T,Small}

            function Cell{T}(size::Int) where {T}
                return new{T}(size)
            end
        end

        function make_cell(kind::Kind{T}) where {T}
            return Cell{T}(1)
        end
        """, "kinds = Any[Kind{Int}(), 2]\n    println(name_slowly(getfield(getfield(make_cell(kinds[1]), :item), :second)))", "small 1 2\n"),
    ("the result of a method beside one that needs a keyword", """
        function act(value::Int)
            return Small(value)
        end

        function act(value::Bool)
            return Other("c")
        end

        function act(value::String; size::Int)
            return Other(value)
        end
        """, "values = Any[1, \"b\"]\n    println(name_kind(act(values[1])))", "small\n"),
    ("a number that an operation with open values makes", """
        function name_kind(value::Float64)::String
            return "float"
        end
        """, "values = Any[parse_number(arguments), 2]\n    println(name_kind(values[1] / values[2]))", "float\n"),
    ("the converted value of a field", """
        struct Wide
            number::Float64
        end

        function name_kind(value::Float64)::String
            return "float"
        end
        """, "values = Any[1, \"b\"]\n    parts = Any[Wide(values[1])]\n    println(name_kind(parts[1].number))", "float\n"),
    ("the type of a value", """
        function name_kind(value::Type)::String
            return "type"
        end
        """, "values = Any[Small(1), 2]\n    println(name_kind(typeof(values[1])))\n    println(typeof(values[1]))", "type\nSmall\n"),
    ("the type of a value that a type parameter gives", """
        abstract type Part end

        struct Big{T} <: Part
            value::T
        end

        function name_kind(value::UnionAll)::String
            return "union of all"
        end

        @noinline function get_first(kind::Type{T}) where {T}
            return subtypes(T)[1]
        end
        """, "kinds = Any[Part, 2]\n    println(name_kind(get_first(kinds[1])))", "union of all\n"),
    ("the value in the braces of a `Val`", """
        function name_kind(value::Symbol)::String
            return "symbol"
        end

        @noinline function get_value(value::Val{K}) where {K}
            return K
        end
        """, "values = Any[Val(Symbol(string(\"a\", length(arguments)))), 2]\n    println(name_kind(get_value(values[1])))", "symbol\n"),
    ("the question for a method with a written `Val` and an open value", """
        function get_choice(::Val{K}, size::Int) where {K}
            return K
        end

        function only_dark(::Val{:dark}, size::Int)
            return size
        end
        """, "values = Any[1, \"a\"]\n    number = values[1]\n    text = values[2]\n    print(hasmethod(get_choice, Tuple{Val{:dark}, typeof(number)}), \" \", " *
         "hasmethod(get_choice, Tuple{Val, typeof(number)}), \" \", hasmethod(name_kind, Tuple{Val{3}}))\n    println(\" \", hasmethod(only_dark, Tuple{Val{:light}, typeof(number)}), \" \", " *
         "hasmethod(only_dark, Tuple{Val{:dark}, typeof(text)}), \" \", hasmethod(only_dark, Tuple{Val{:dark}, typeof(number)}))",
     "true true true false false true\n"),
    ("a type with only its first types in braces as a value", """
        struct Two{S,T}
            first::S
            second::T
        end

        function check_type(value, type::Type)
            return value isa type
        end
        """, "values = Any[Two(1, \"a\"), Two{Int}]\n    println(check_type(values[1], values[2]), \" \", check_type(values[1], Two{String}), \" \", check_type(values[1], Union{Nothing,Two{Int}}), \" \", values[2])",
     "true false true Two{Int64}\n"),
    ("the name of a field", """
        function name_kind(value::Symbol)::String
            return "symbol"
        end
        """, "values = Any[fieldnames(Small)[1], 2]\n    println(name_kind(values[1]))", "symbol\n"),
    ("a character of a text in a loop and at an index", """
        function name_kind(value::Char)::String
            return "character"
        end
        """, "for part in Any[\"ab\", 2][1]\n        println(name_kind(part))\n    end\n    println(name_kind(Any[\"ab\", 2][1][1]))", "character\ncharacter\ncharacter\n"),
    ("a part of a tuple in a loop and at an index", "", "values = Any[(Small(1), \"a\"), 2]\n    for part in values[1]\n        println(name_kind(part))\n    end\n    println(name_kind(values[1][1]))",
     "small\nanother\nsmall\n"),
    ("the result of a task", "", "task = @async Small(1)\n    println(name_kind(fetch(task)))", "small\n"),
    ("the exception in a task that failed", """
        struct Stop <: Exception
            small::Small
        end

        function name_kind(value::Stop)::String
            return "stop"
        end
        """, "task = @async throw(Stop(Small(1)))\n    try\n        wait(task)\n    catch exception\n        println(name_kind(exception.task.exception), name_kind(exception.task.exception.small))\n    end",
     "stopsmall\n"),
    ("a value in an exception that the run process throws", """
        function name_kind(value::Vector{Small})::String
            return "list"
        end

        function get_text(value::Small)::String
            return "text"
        end
        """, "values = Any[[Small(1)], 2]\n    try\n        println(values[1][3])\n    catch exception\n        println(name_kind(exception.a))\n    end\n" *
             "    try\n        println(get_text(values[2]))\n    catch exception\n        println(name_kind(exception.args[1]))\n    end", "list\nanother\n"),
    ("a converted element of an open array", """
        function name_kind(value::Float64)::String
            return "float"
        end
        """, "values = Any[Float64[], 2]\n    push!(values[1], 1)\n    println(name_kind(values[1][1]))", "float\n"),
    ("the value of a closure that an open field holds", """
        struct Maker
            make::Any
        end

        function make_other(maker)
            return maker.make("a")
        end
        """, "makers = Any[Maker(text -> Other(text)), 2]\n    println(name_kind(make_other(makers[1])))", "other\n"),
    ("the type of a field that only the run knows", """
        struct Slip
            size::Int
            place::NamedTuple
            other::Union{Nothing,Small}
        end

        @noinline function name_kind(value::DataType)::String
            return "a type"
        end

        @noinline function name_kind(value::UnionAll)::String
            return "a type that stands for others"
        end

        @noinline function name_kind(value::Union)::String
            return "a union"
        end

        function get_kind(value, name::Symbol)::Type
            return fieldtype(typeof(value), name)
        end
        """, "values = Any[Slip(1, (a = 1,), nothing), 2]\n    println(name_kind(get_kind(values[1], :size)))\n    println(name_kind(get_kind(values[1], :place)))\n    println(name_kind(get_kind(values[1], :other)))",
     "a type\na type that stands for others\na union\n"),
    ("an element without a value whose type comes from a list of the types below another one", LISTED_TYPES,
     "println(name_slowly(make_value(subtypes(Shape)[1])))", "dot 1 2\n"),
    ("a type from the list below a type that only the run knows", LISTED_TYPES,
     "types = Any[Shape, 2]\n    println(name_slowly(make_value(subtypes(types[1]::DataType)[1])))", "dot 1 2\n"),
    ("a field of a type from a list", LISTED_TYPES * """
        abstract type Holder
        end

        struct Pocket <: Holder
            dot::Dot
        end

        function get_part(value, name::Symbol)
            return getfield(value, name)
        end
        """, "println(name_slowly(get_part(make_value(subtypes(Holder)[1]), :dot)))", "dot 1 2\n"),
    ("a type from the list of the types that the methods of a function take", LISTED_TYPES * """
        function count_dots(value::Dot)::Int
            return value.number
        end
        """, "println(name_slowly(make_value(list_argument_types(count_dots, 1)[1])))", "dot 1 2\n"),
    ("a struct with the types of its values", """
        struct Couple{A,B}
            first::A
            second::B

            function Couple(first, second)
                return new{typeof(first),typeof(second)}(first, second)
            end
        end

        @noinline function name_kind(value::Couple{Int,Small})::String
            return "a number and a small one"
        end

        @noinline function name_kind(value::Couple{Small,Int})::String
            return "a small one and a number"
        end
        """, "values = Any[Small(1), 2]\n    println(name_kind(Couple(values[1], values[2])))\n    println(name_kind(Couple(values[2], values[1])))",
     "a small one and a number\na number and a small one\n"),
    ("the value of an own property", """
        $OWN_PROPERTIES
        function read_part(value, name::Symbol)
            return getproperty(value, name)
        end
        """, "for value in Any[Plain(1, 1), Counted(2, 0)]\n        println(name_kind(value.part), name_kind(read_part(value, :part)), name_kind(read_part(value, :count)))\n    end",
     "anotheranotheranother\nsmallsmallother\n"),
    ("the part of a tuple with names that a use by a name gives", """
        struct Slot
            part::Int
        end

        struct Slip
            part::String
        end

        function read_part(value, name::Symbol)
            return getfield(value, name)
        end

        function name_kind(value::Symbol)::String
            return string("name ", value)
        end
        """, "for value in Any[Slot(1), (part = Small(1), count = 2)]\n        println(name_kind(value.part), name_kind(read_part(value, :part)), name_kind(propertynames(value)[1]), hasproperty(value, :count))\n    end",
     "anotheranothername partfalse\nsmallsmallname parttrue\n"),
    ("the part of a tuple with names where another value has an own property", """
        $OWN_PROPERTIES
        function read_part(value, name::Symbol)
            return getproperty(value, name)
        end
        """, "for value in Any[Counted(2, 0), (part = Small(1), size = Other(\"a\"))]\n        println(name_kind(value.part), name_kind(read_part(value, :part)), name_kind(read_part(value, :size)))\n    end",
     "smallsmallother\nsmallsmallother\n"),
    ("the new value of an own property", """
        $OWN_PROPERTIES
        function Base.setproperty!(value::Counted, name::Symbol, part)
            setfield!(value, :count, ncodeunits(name_kind(part)) + getfield(value, :count))
        end
        """, "values = Any[Counted(2, 0), Small(1), Other(\"a\")]\n    values[1].part = values[2]\n    println(getfield(values[1], :count))\n    values[1].part = values[3]\n    println(getfield(values[1], :count))",
     "5\n10\n"),
    ("the names of own properties", """
        $OWN_PROPERTIES
        function Base.propertynames(value::Counted)
            return (:total, :part)
        end

        function Base.hasproperty(value::Counted, name::Symbol)::Bool
            return name === :total
        end

        function name_kind(value::Symbol)::String
            return string("name ", value, " ")
        end
        """, "for value in Any[Plain(1, 1), Counted(2, 0)]\n        println(name_kind(propertynames(value)[1]), hasproperty(value, :count), hasproperty(value, :total))\n    end",
     "name part truefalse\nname total falsetrue\n"),
    ("an array of a value whose type only the run knows", """
        @noinline function name_kind(value::Vector{Small})::String
            return string("small ones ", length(value))
        end

        @noinline function name_kind(value::Vector{Int})::String
            return string("numbers ", length(value))
        end

        @noinline function wrap(value)
            return [value]
        end
        """, "values = Any[Small(1), 2]\n    println(name_kind(wrap(values[1])))\n    println(name_kind(wrap(values[2])))", "small ones 1\nnumbers 1\n"),
    ("an array of items whose types only the run knows", """
        abstract type Item
        end

        struct Label <: Item
            number::Int
        end

        struct Sheet <: Item
            number::Int
        end

        @noinline function name_kind(value::Vector{Label})::String
            return string("labels ", length(value))
        end

        @noinline function name_kind(value::Vector{Sheet})::String
            return string("sheets ", length(value))
        end

        @noinline function wrap(first::Item, second::Item)
            return [first, second]
        end
        """, "items = Item[Label(1), Sheet(2)]\n    println(name_kind(wrap(items[1], items[1])))\n    println(name_kind(wrap(items[2], items[2])))", "labels 2\nsheets 2\n"),
    ("a list from a rule whose elements only the run knows", """
        abstract type Item
        end

        struct Label <: Item
            number::Int
        end

        struct Sheet <: Item
            number::Int
        end

        @noinline function name_kind(value::Vector{Label})::String
            return string("labels ", length(value))
        end

        @noinline function name_kind(value::Vector{Item})::String
            return string("items ", length(value))
        end

        @noinline function name_kind(value::Vector{Union{Nothing,Int}})::String
            return string("numbers or nothing ", length(value))
        end

        @noinline function name_kind(value::Vector{Real})::String
            return string("real numbers ", length(value))
        end

        @noinline function name_kind(value::Vector{Tuple{Int,Item}})::String
            return string("pairs ", length(value))
        end

        @noinline function name_kind(value::Vector)::String
            return string("others ", length(value))
        end

        @noinline function keep_values(values::Vector{Any})
            return [value for value in values if value !== 'a']
        end
        """, "for values in [Any[Label(1), 'a'], Any[Label(1), Sheet(2)], Any[1, nothing, 'a'], Any[1, 2.5], Any[(1, Label(1)), (2, Sheet(1))], Any['b'], Any[1, \"a\"]]\n        println(name_kind(keep_values(values)))\n    end",
     "labels 1\nitems 2\nnumbers or nothing 2\nreal numbers 2\npairs 2\nothers 1\nothers 2\n"),
    ("the exception of a name and of a type that only the run knows", """
        @noinline function name_kind(value::TypeError)::String
            return string("type error of ", value.func)
        end

        @noinline function name_kind(value::FieldError)::String
            return string("no field ", value.field)
        end

        @noinline function find_kind(value, name, type)
            try
                if value isa type
                    return getfield(value, name)
                end
                return "another type"
            catch exception
                return exception
            end
        end
        """, "values = Any[Small(1), Small, :number, :size, 2.5]\n    println(find_kind(values[1], values[3], values[2]))\n    println(name_kind(find_kind(values[1], values[4], values[2])))\n    println(name_kind(find_kind(values[1], values[5], values[2])))\n    println(name_kind(find_kind(values[1], values[3], values[5])))",
     "1\nno field size\ntype error of getfield\ntype error of isa\n"),
    ("the default value of an argument of a closure", """
        @noinline function call_shorter(f, value)
            return f(value)
        end
        """, "values = Any[(count, part = Small(count)) -> part, 2]\n    println(name_kind(call_shorter(values[1], 3)))\n    println(name_kind(values[1](3, 4)))", "small\nanother\n"),
    ("a closure with three points", """
        @noinline function call_with_two(f, first, second)
            return f(first, second)
        end
        """, "values = Any[(first, others...) -> others[1], 2]\n    println(name_kind(call_with_two(values[1], 1, Small(3))))\n    println(name_kind(values[1](1, Other(\"a\"), 4)))", "small\nother\n"),
    ("an operator of the language as a value", """
        @noinline function call_with_two(f, first, second)
            return f(first, second)
        end
        """, "values = Any[===, isa, 2]\n    println(call_with_two(values[1], 1, 1), \" \", call_with_two(values[2], Small(1), Small), \" \", values[2](1, String))", "true true false\n"),
    ("a list for push!", "",
     "values = Any[2]\n    items = Any[Small(1), Other(\"a\")]\n    push!(values, items...)\n    println(name_kind(values[2]), \" \", name_kind(values[3]), \" \", length(values))", "small other 3\n"),
    ("the arguments of the command line", """
        function name_kind(value::String)::String
            return "text"
        end

        function name_kind(value::Vector{String})::String
            return "texts"
        end
        """, "values = Any[arguments, 2]\n    println(name_kind(values[1]), length(arguments))", "texts0\n")]

# The library has the functions for each list, the pairs, the sets and the dictionaries. An open call selects their methods too. The methods of `name_kind` say which value came out.
const LIBRARY = string(join(map(read_library_group, ["list.gl", "pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n"), """
    @noinline function name_kind(value::Pair)::String
        return "pair"
    end

    @noinline function name_kind(value::AbstractSet)::String
        return "set"
    end

    @noinline function name_kind(value::Dict)::String
        return "dictionary"
    end

    struct Steps <: AbstractVector{Int}
        last::Int
    end

    function size(steps::Steps)
        return (steps.last,)
    end

    @noinline function Base.getindex(steps::Steps, place::Int)::Int
        return 2 * place
    end
    """)
const LIBRARY_SOURCES = [
    ("an own list", "values = Any[Steps(3), 2]\n    for item in values[1]\n        print(item, \" \")\n    end\n    println(values[1][end], length(values[1]), values[1] == [2, 4, 6], values[1])", "2 4 6 63true[2, 4, 6]\n"),
    ("a pair of two open values", "values = Any[\"a\", 2]\n    pair = Any[values[1] => values[2], 2][1]\n    println(name_kind(pair), pair)", "pair\"a\" => 2\n"),
    ("an entry of a dictionary", "counts = Dict{Any,Any}()\n    counts[Any[\"a\", 2][1]] = Small(1)\n    values = Any[counts, 2]\n    for entry in counts\n" *
        "        push!(values, entry)\n        push!(values, entry.second)\n    end\n    println(name_kind(values[1]), name_kind(values[3]), name_kind(values[4]), length(values[1]), values[1][\"a\"])", "dictionarypairsmall1<1>\n"),
    ("the keys and the values of an open dictionary", "counts = Dict{String,Small}()\n    items = Any[counts, 2]\n    items[1][\"a\"] = Small(3)\n    println(name_kind(keys(items[1])), keys(items[1]))\n" *
        "    for value in values(counts)\n        push!(items, value)\n    end\n    println(name_kind(items[3]))", "set[\"a\"]\nsmall\n"),
    ("the exception of a missing key", "values = Any[Dict{Any,Int}(), Small(4)]\n    try\n        println(values[1][values[2]])\n    catch exception\n" *
        "        println(name_kind(exception.key), exception isa KeyError)\n    end", "smalltrue\n"),
    ("the names of an open tuple", "values = Any[(a = Small(1),), :a, :b]\n    println(haskey(values[1], values[2]), haskey(values[1], values[3]), name_kind(values[1][values[2]]))", "truefalsesmall\n"),
    ("a set", "keys = Set{Any}()\n    values = Any[keys, 2]\n    push!(values[1], Small(5))\n    println(name_kind(values[1]), Small(5) in values[1], 5 in values[1], values[1])\n" *
        "    for key in keys\n        println(name_kind(key))\n    end", "settruefalseSet(Any[<5>])\nsmall\n")]

# A list from a rule without brackets is a value of the library too. Its functions need more groups, whose methods of `length` and `show` an open call selects.
const RULE_LIBRARY = string(LIBRARY, "\n", join(map(read_library_group, ["generator.gl", "iterator.gl", "sum.gl", "view.gl", "range.gl", "type.gl", "reference.gl"]), "\n"))
const RULE_SOURCE = ("a rule without brackets", "values = Any[Small(3), 2, \"a\"]\n    println(join((name_kind(value) for value in values if value !== 2), \" \"), \" \", sum(x * x for x in 1:3), \" \", collect(x for x in values if x isa Int))\n" *
        "    rules = Any[(Small(x + y) for x in 1:2 for y in 1:x), Dict(string(x) => Small(x) for x in 1:2)]\n    for value in rules[1]\n        print(name_kind(value), value, \" \")\n    end\n    println(name_kind(rules[2]), rules[2][\"2\"])",
     "small another 14 [2]\nsmall<2> small<3> small<4> dictionary<2>\n")

# A type from a function or from a constant of the library that the program calls. No code makes a value of the type before.
const TYPE_LIBRARY = string(RULE_LIBRARY, "\n", read_library_group("missing.gl"), """

    struct Listed
        count::Int
    end

    const KIND_TABLE = Dict{String,Any}("small" => Small, "listed" => Listed)

    function make_item(type, value)::Any
        return type(value)
    end
    """)
const LIBRARY_TYPES = [
    ("a type in a constant dictionary", "values = Any[Small(1), 2]\n    println(make_item(KIND_TABLE[\"small\"], 5), make_item(KIND_TABLE[\"listed\"], 6), make_item(typeof(values[2]), 2.0))", "<5>Listed(6)2\n"),
    ("the types of an empty array and of an empty dictionary", "values = Any[Union{Missing,Listed}[], Dict{Int,Small}(), 2]\n" *
        "    println(make_item(nonmissingtype(eltype(values[1])), 5), make_item(valtype(values[2]), 6), make_item(keytype(values[2]), 2.0))", "Listed(5)<6>2\n")]

# Calls of `getindex`, `length` and the other functions that the language computes itself for an array, with values of the language for which it computes nothing. A method of the program or of
# the library takes such a call. The code of an open call copies a very small method, so these methods are not inlined.
const LANGUAGE_VALUES = [
    ("a number without a place", "@noinline function Base.getindex(value::Number)\n    return value\nend\n", "values = Any[Small(1), 2, Int32(3)]\n    println(values[2][], values[3][])", "23\n"),
    ("a number without a place, and a struct", "@noinline function Base.getindex(value::Union{Number,Small})\n    return value\nend\n", "values = Any[[1], 2, 3.5]\n    println(values[2][], values[3][])", "23.5\n"),
    ("a number with a name as its place", "@noinline function Base.getindex(value::Int, name::Symbol)\n    return value\nend\n", "values = Any[Small(1), 2, :a]\n    println(values[2][values[3]])", "2\n"),
    ("an array without a place", "@noinline function Base.getindex(items::A)::T where {T, A<:AbstractVector{T}}\n    return items[1]\nend\n", "values = Any[Small(1), [5]]\n    println(values[2][])", "5\n"),
    ("an array with an array as its place", "$LIBRARY\n$(read_library_group("range.gl"))\n", "values = Any[Small(1), [5, 6, 7], [1, 3]]\n    println(values[2][values[3]])", "[5, 7]\n"),
    ("a tuple with names and a tuple as its place", "@noinline function Base.getindex(value::NamedTuple, places::Tuple)\n    return 5\nend\n",
        "values = Any[(a = 1, b = 2), (1, 2)]\n    println(values[1][values[2]])", "5\n"),
    ("the length of a symbol", "@noinline function Base.length(value::Symbol)\n    return 7\nend\n", "values = Any[Small(1), :a]\n    println(length(values[2]))", "7\n"),
    ("the copy of a number", "@noinline function Base.copy(value::Int)\n    return value\nend\n", "values = Any[Small(1), 2]\n    println(copy(values[2]))", "2\n"),
    ("the copy of a text", "@noinline function Base.copy(value::String)\n    return value\nend\n", "values = Any[Small(1), \"a\"]\n    println(copy(values[2]))", "a\n"),
    ("a step over a symbol", "@noinline function Base.iterate(value::Symbol)\n    return (1, 2)\nend\n", "values = Any[Small(1), :a]\n    println(iterate(values[2]))", "(1, 2)\n"),
    ("the places of a number", "@noinline function Base.eachindex(value::Int)\n    return value\nend\n", "values = Any[Small(1), 2]\n    println(eachindex(values[2]))", "2\n")]

# The call of a type that only the run knows. Each program gets the type in another way, and the file then needs the constructors of this type.
const CALLED_TYPES = """
    function open_value(value)::Any
        return value
    end

    function make_item(type, value)::Any
        return type(value)
    end

    function make_marked(type; options...)::Any
        return type(; options...)
    end

    function make_from(type, values)::Any
        return type(values...)
    end

    function convert_one(::Type{T}, value)::Any where {T}
        return T(value)
    end

    function make_filled(kind, value)::Any
        return kind{typeof(value)}(value)
    end

    struct Box{T}
        value::T
    end

    struct Pocket{T}
        value::T
    end

    abstract type Cover{T}
    end

    struct Sleeve{T} <: Cover{T}
        value::T
    end

    function Cover{T}(value) where {T}
        return Sleeve{T}(value)
    end

    struct Outer
        small::Small
    end

    struct Mark
        small::Small
        count::Int
    end

    function Mark(; small = Small(0), count = 0)
        return Mark(small, count)
    end

    struct Twice
        count::Int
        function Twice(count)
            return new(2 * count)
        end
    end

    struct Leaf
        small::Small
        count::Int
    end

    function Leaf(; small, count = 0)
        return Leaf(small, count)
    end

    function Leaf(count::Int; small)
        return Leaf(small, count)
    end

    struct Pot{T}
        value::T
        function Pot{T}(; value) where {T}
            return new{T}(value)
        end
    end

    abstract type Shape
    end

    function Shape(count)
        return Ring(count)
    end

    struct Ring <: Shape
        count::Int
    end

    struct Square <: Shape
        count::Int
    end

    struct Kind{T}
    end

    struct KindHolder
        kind::Any
        other::Type
    end

    const KINDS = (Twice, Small)
    const KIND_LIST = Any[Ring, Square]
    const KIND_HOLDER = KindHolder(Twice, Mark)

    function make_default(value; kind = Twice)::Any
        return kind(value)
    end

    function make_other(value, kind = Ring)::Any
        return kind(value)
    end

    function make_like(items::Vector{T}, value)::Any where {T}
        return T(value)
    end

    # The second method names types that only the run makes.
    @noinline function name_box(value)::Int
        return 0
    end

    @noinline function name_box(value::Union{Box{Small},Pocket{Small}})::Int
        return 1
    end

    function make_first(kind::Kind{Tuple{A,B}}, value)::Any where {A, B}
        return A(value)
    end

    function take_element(items::Vector{T})::Any where {T}
        return T
    end

    function take_part(kind::Kind{T})::Any where {T}
        return T
    end

    function read_mark(mark::Mark)::Int
        return mark.count
    end

    function name_ring(value)::String
        return value isa Ring ? "ring" : value isa Mark ? "mark" : value isa Square ? "square" : "another"
    end

    function catch_failure(action)::Any
        try
            return action()
        catch failure
            return failure
        end
    end

    function name_missing(action)::String
        try
            return string(action())
        catch exception
            return exception isa UndefKeywordError ? string("no ", exception.var) : string(typeof(exception))
        end
    end
    """
const TYPE_SOURCES = [
    ("a type in the text", "println(make_item(Small, 1), make_item(Other, \"a\"))", "<1>Other(\"a\")\n"),
    ("a type in an array", "for type in Any[Small, Twice]\n        println(make_item(type, 1))\n    end", "<1>\nTwice(2)\n"),
    ("a type of the language", "println(make_item(Int, 2.0), make_item(open_value(Float64), 1))", "21.0\n"),
    ("the type of a value", "values = Any[Small(1), Twice(1)]\n    println(make_item(typeof(values[1]), 5), make_item(typeof(values[2]), 5))", "<5>Twice(10)\n"),
    ("the type of a field", "println(make_item(fieldtype(typeof(open_value(Outer(Small(1)))), :small), 5))", "<5>\n"),
    ("a type with its braces", "println(make_item(Box{Float64}, 1), make_item(Box, 1))", "Box{Float64}(1.0)Box{Int64}(1)\n"),
    ("a type that the run makes", "println(make_item(typeof(Box(open_value(Small(1)))), Small(2)))", "Box{Small}(<2>)\n"),
    ("types in braces for a type that only the run knows", "kinds = Any[Box, Pocket]\n    println(make_filled(kinds[1], Small(1)), make_filled(kinds[2], 2.5))", "Box{Small}(<1>)Pocket{Float64}(2.5)\n"),
    ("a tuple type and a union with a part that only the run knows", "small = open_value(Small(1))\n    println(Tuple{Int,typeof(small)}, \" \", Tuple{Vararg{typeof(small)}}, \" \", Union{Nothing,typeof(small)}, \" \", open_value((1, small)) isa Tuple{Int,typeof(small)}, " *
        "make_item(Tuple{Int,typeof(small)}.parameters[2], 5))", "Tuple{Int64, Small} Tuple{Vararg{Small}} Union{Nothing, Small} true<5>\n"),
    ("a type parameter", "println(convert_one(open_value(Small), open_value(3)), convert_one(open_value(Twice), 3))", "<3>Twice(6)\n"),
    ("a type with keywords", "println(make_marked(Mark; count = 2), make_marked(Mark; small = Small(3)))", "Mark(<0>, 2)Mark(<3>, 0)\n"),
    ("a type with a list", "println(make_from(Mark, Any[Small(1), 2]), make_from(Small, [4]))", "Mark(<1>, 2)<4>\n"),
    ("a type with a keyword that needs a value", "println(make_marked(Leaf; small = Small(1)), name_missing(() -> make_marked(Leaf)), \" \", name_missing(() -> make_marked(Leaf; count = 1)))\n" *
        "    println(name_missing(() -> make_item(Leaf, 1)), \" \", name_missing(() -> make_item(Leaf, \"a\")), \" \", name_missing(() -> open_value(Leaf)()), make_from(Leaf, Any[Small(2), 3]))",
     "Leaf(<1>, 0)no small no small\nno small MethodError no smallLeaf(<2>, 3)\n"),
    # No code of these programs makes a value of the type before the call of the type.
    ("the type of a field of a type", "println(make_item(fieldtype(open_value(Outer), :small), 5))", "<5>\n"),
    ("the type of a field of a field", "println(make_item(fieldtype(fieldtype(typeof(open_value(Kind{Mark}())).parameters[1], :small), :number), 5.0))", "5\n"),
    ("the element type of an empty array", "println(make_item(take_element(Small[]), 5))", "<5>\n"),
    ("a type parameter of a value", "println(make_item(take_part(Kind{Twice}()), 5), make_item(typeof(open_value(Kind{Small}())).parameters[1], 5))", "Twice(10)<5>\n"),
    ("a type in a union", "for type in uniontypes(open_value(Union{Small,Twice}))\n        print(make_item(type, 5), \" \")\n    end", "<5> Twice(10) "),
    ("a type in the union of a field", "for type in uniontypes(take_element(Union{Small,Twice}[]))\n        print(make_item(type, 5), \" \")\n    end", "<5> Twice(10) "),
    ("a type below a type", "for type in subtypes(open_value(Shape)::DataType)\n        print(make_item(type, 5), \" \")\n    end", "Ring(5) Square(5) "),
    ("the type above a type", "println(make_item(supertype(typeof(open_value(Ring(1)))), 5))", "Ring(5)\n"),
    ("a type beside the type of a value", "for type in subtypes(supertype(typeof(open_value(Ring(1)))))\n        print(make_item(type, 5), \" \")\n    end", "Ring(5) Square(5) "),
    ("a type in a constant", "for type in KINDS\n        print(make_item(type, 5), \" \")\n    end\n    println(make_item(typeof(open_value(1)), 2.0))", "Twice(10) <5> 2\n"),
    ("a type in a constant list", "println(make_item(KIND_LIST[1], 5), make_item(KIND_LIST[2], 5))", "Ring(5)Square(5)\n"),
    ("a type in a field of a constant", "println(make_item(KIND_HOLDER.kind, 5), make_from(KIND_HOLDER.other, Any[Small(5), 1]))", "Twice(10)Mark(<5>, 1)\n"),
    ("a type in a field of a constant beside the type of a value", "println(make_item(KIND_HOLDER.kind, 5), make_item(typeof(open_value(1)), 2.0), make_from(KIND_HOLDER.other, Any[Small(5), 1]))", "Twice(10)2Mark(<5>, 1)\n"),
    ("a type that a default value gives", "println(make_default(5), make_other(5), make_item(typeof(open_value(1)), 2.0))", "Twice(10)Ring(5)2\n"),
    ("the type parameter of an empty array", "println(make_like(Twice[], 5), make_like(open_value(Small[]), 5))", "Twice(10)<5>\n"),
    ("the type of a part of a tuple", "println(make_first(Kind{Tuple{Twice,Small}}(), 5), make_item(fieldtype(take_part(Kind{Tuple{Mark,Small}}()), 2), 5))", "Twice(10)<5>\n"),
    ("the type that two types have in common", "println(make_item(promote_type(typeof(open_value(Ring(1))), typeof(open_value(Square(1)))), 5))", "Ring(5)\n"),
    ("the type that two types in variables have in common", "println(make_item(promote_type(open_value(Ring), open_value(Square)), 5))", "Ring(5)\n"),
    ("a type that the run makes and that a method names", "box = open_value(Box(open_value(Small(1))))\n    println(name_box(box), make_item(typeof(box), Small(2)))", "1Box{Small}(<2>)\n"),
    ("a type with braces from the run that a method names", "kinds = Any[Box, Pocket]\n    println(name_box(make_filled(kinds[1], Small(1))), name_box(make_filled(kinds[2], Small(4))))", "11\n"),
    ("the type of a part of a type that the run makes", "box = open_value(Box(open_value(Box(open_value(Small(1))))))\n    println(name_box(box), make_item(typeof(box).parameters[1], Small(2)))", "0Box{Small}(<2>)\n"),
    ("an abstract type with braces in a variable", "println(make_item(open_value(Cover{Small}), Small(5)))", "Sleeve{Small}(<5>)\n"),
    ("the type above a type that the run makes", "println(make_item(supertype(typeof(make_filled(open_value(Sleeve), Small(1)))), Small(5)))", "Sleeve{Small}(<5>)\n"),
    ("the type of an argument of a method", "println(make_from(list_argument_types(read_mark, 1)[1], Any[Small(5), 1]))", "Mark(<5>, 1)\n"),
    ("the type of an exception of the run", "println(make_marked(typeof(catch_failure(() -> div(1, open_value(0)::Int)))))", "DivideError()\n"),
    ("a type that a test compares with", "println(name_ring(open_value(1)), make_item(typeof(open_value(Small(1))), 5), name_ring(make_item(typeof(open_value(Ring(1))), 5)))", "another<5>ring\n"),
    ("a type in braces with a keyword that needs a value", "println(make_marked(Pot{Float64}; value = 1), name_missing(() -> open_value(Pot{Float64})()), \" \", name_missing(() -> make_item(Pot{Float64}, 1)))",
     "Pot{Float64}(1.0)no value MethodError\n")]

const PARSE_NUMBER = """

    function parse_number(arguments::Vector{String})::Int
        return length(arguments) + 1
    end
    """
make_program(definitions, body) = "$VALUES\n$definitions$PARSE_NUMBER\nfunction main(arguments::Vector{String})::Int\n    $body\n    return 0\nend\n"

"Run a file with arguments, and give its exit code, or the number of its signal as a negative number, with its output and its error output."
function run_file(path, arguments...)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(`$path $arguments`); stdout = output, stderr = errors))
    return (process.termsignal != 0 ? -process.termsignal : process.exitcode, String(take!(output)), String(take!(errors)))
end

read_number_field(answer, name) = parse(Int, match(Regex("\"$name\": (\\d+)"), answer)[1])

"Put a program into a branch of its own, and build its function `main` into a file with the name of the branch. Give the answer and the path."
function build_main(send, folder, branch, program)
    @test first(send("branch", branch, "main")) == 0
    code, answer = send("set", branch; input = program)
    @test code == 0 && contains(answer, "\"errors\": []")
    path = joinpath(folder, branch)
    code, answer = send("build", branch, "main(Vector{String})", path)
    @test code == 0
    return answer, path
end

# Ends the run with a value or with a fault, as the count of the arguments says. The method for `Never` throws a value of an open type, and nobody calls it, so the
# file has only the functions for the texts of `Stop`, `String` and the exceptions that the run process makes.
const ENDS = """
    struct Never
        text::String
    end

    struct Stop <: Exception
        small::Small
    end

    function Base.showerror(io::IO, exception::Stop)
        print(io, "stop at ", exception.small)
    end

    function throw_open(value)
        throw(value)
    end

    function dive(depth::Int)::Int
        return dive(dive(depth + 1) + depth)
    end

    function describe(value::Never)::Int
        throw_open(Any[value.text][1])
        return 1
    end

    function describe(value::Int)::Int
        if value == 1
            return div(1, value - 1)
        elseif value == 2
            return Int[1][value]
        elseif value == 3
            return dive(1)
        elseif value == 4
            return Int(UInt8(value + 1000))
        elseif value == 5
            wait(@async error("the task"))
        elseif value == 6
            throw(Stop(Small(value)))
        elseif value == 7
            throw("a text")
        end
        return value
    end
    """

@testset "the functions of an executable" begin
    @testset "an executable has the methods for each value that its program can make, wherever the value comes from" begin
        mktempdir() do folder
            with_new_server(folder) do send
                for (index, (name, definitions, body, output)) in enumerate(SOURCES)
                    @testset "$name" begin
                        _, path = build_main(send, folder, "source-$index", make_program(definitions, body))
                        @test run_file(path) == (0, output, "")
                    end
                end
            end
        end
    end

    @testset "an executable has the methods of the library for the values that its program makes" begin
        mktempdir() do folder
            with_new_server(folder) do send
                for (index, (name, body, output)) in enumerate(LIBRARY_SOURCES)
                    @testset "$name" begin
                        _, path = build_main(send, folder, "library-$index", make_program(LIBRARY, body))
                        @test run_file(path) == (0, output, "")
                    end
                end
                for (index, (name, body, output)) in enumerate(LIBRARY_TYPES)
                    @testset "$name" begin
                        _, path = build_main(send, folder, "library-type-$index", make_program(TYPE_LIBRARY, body))
                        @test run_file(path) == (0, output, "")
                    end
                end
                name, body, output = RULE_SOURCE
                @testset "$name" begin
                    _, path = build_main(send, folder, "library-rule", make_program(RULE_LIBRARY, body))
                    @test run_file(path) == (0, output, "")
                end
                # The calls take values of each type, but the program makes no set and no dictionary.
                body = "values = Any[[1], \"a\", 2]\n    push!(values[1], 2)\n    println(length(values[1])::Int, values[1] == values[2], values[1])"
                without, path = build_main(send, folder, "without-library", make_program("", body))
                @test run_file(path) == (0, "2false[1, 2]\n", "")
                beside, path = build_main(send, folder, "beside-library", make_program(LIBRARY, body))
                @test run_file(path) == (0, "2false[1, 2]\n", "")
                # The count has the descriptions of the types that the lists of the methods name, and of the fields of those that leave a type parameter open. A program with a dictionary has many
                # functions more.
                counts = [read_number_field(answer, "functions") for answer in (without, beside, first(build_main(send, folder, "with-dictionary", make_program(LIBRARY, "$body\n    println(Dict{String,Int}())"))))]
                @test counts[2] <= counts[1] + 25 && counts[3] >= counts[2] + 40
                # A sort without a keyword has no call of a value that only the run knows, and a sum without `init` has none too.
                sums = join(map(read_library_group, ["range.gl", "iterator.gl", "generator.gl", "sum.gl", "fold.gl", "view.gl", "some.gl", "type.gl", "reference.gl"]), "\n")
                usual, path = build_main(send, folder, "usual-sort", make_program(LIBRARY * sums, "println(sort([3, 1, 2]), sortperm([3, 1, 2]))\n    println(sum([3, 1, 2]), sum(abs, [3, 1, 2]), sum([0.5, 1.5]), sum(1:4), mapreduce(abs, +, [-3, 1]))"))
                @test run_file(path) == (0, "[1, 2, 3][2, 3, 1]\n662.0104\n", "")
                backward, path = build_main(send, folder, "backward-sort", make_program(LIBRARY, "println(sort([3, 1, 2]; rev = true), sortperm([3, 1, 2]))"))
                @test run_file(path) == (0, "[3, 2, 1][2, 3, 1]\n", "")
                @test read_number_field(usual, "functions") + 200 <= read_number_field(backward, "functions")
            end
        end
    end

    @testset "an executable has the methods for values for which the language computes nothing" begin
        mktempdir() do folder
            with_new_server(folder) do send
                for (index, (name, definitions, body, output)) in enumerate(LANGUAGE_VALUES)
                    @testset "$name" begin
                        _, path = build_main(send, folder, "language-$index", make_program(definitions, body))
                        @test run_file(path) == (0, output, "")
                    end
                end
            end
        end
    end

    @testset "an executable has the constructors of a type that only the run knows" begin
        mktempdir() do folder
            with_new_server(folder) do send
                for (index, (name, body, output)) in enumerate(TYPE_SOURCES)
                    @testset "$name" begin
                        _, path = build_main(send, folder, "type-$index", make_program(CALLED_TYPES, body))
                        @test run_file(path) == (0, output, "")
                    end
                end
                # The constructor of `Slow` calls three functions that nothing else calls. It is in the file only when the program can call a type, and when `Slow` can be this type.
                definitions = """
                    struct Slow
                        count::Int
                        function Slow(count)
                            return new(compute_first(count) + compute_second(count) + compute_third(count))
                        end
                    end

                    struct Wide
                        count::Int
                    end

                    function Wide(first, second)
                        return Wide(compute_first(first) + compute_second(second) + compute_third(second))
                    end

                    @noinline function name_count(value)::Int
                        return 0
                    end

                    @noinline function name_count(value::Slow)::Int
                        return 1
                    end

                    function make_two(type, first, second)::Any
                        return type(first, second)
                    end

                    $(join(("""
                    @noinline function compute_$name(count)::Int
                        result = 0
                        for index in 1:3
                            result += index * $factor
                        end
                        return result + Int(count)
                    end
                    """ for (name, factor) in (("first", 2), ("second", 3), ("third", 5))), "\n"))
                    """
                count_functions(name, body) = ((answer, path) = build_main(send, folder, name, make_program(CALLED_TYPES * definitions, body)); (read_number_field(answer, "functions"), run_file(path)))
                without_call, result = count_functions("type-without-call", "println(open_value(Slow), open_value(Small(1)))")
                @test result == (0, "Slow<1>\n", "")
                other_type, result = count_functions("type-of-another", "println(make_item(Small, 1))")
                @test result == (0, "<1>\n", "")
                with_call, result = count_functions("type-with-call", "println(make_item(Slow, 1), make_item(Small, 1))")
                @test result == (0, "Slow(63)<1>\n", "")
                @test with_call >= other_type + 4 && with_call >= without_call + 4
                # A code that takes the type of a value brings the constructors of the types that a value can have. The call `name_count(value)` names the type `Slow`, and it makes no value of it.
                call = "println(make_item(typeof(open_value(Small(1))), 1))"
                without_method, result = count_functions("type-of-a-value", call)
                @test result == (0, "<1>\n", "")
                with_method, result = count_functions("type-of-a-method", "$call\n    println(name_count(open_value(2)))")
                @test result == (0, "<1>\n0\n", "")
                @test with_method <= without_method + 4
                with_value, result = count_functions("type-of-each-value", "println(make_item(typeof(open_value(Small(1))), 1), make_item(typeof(open_value(Slow(0))), 1))\n    println(name_count(open_value(2)))")
                @test result == (0, "<1>Slow(63)\n0\n", "")
                @test with_value >= with_method + 8
                # The constructor with two values is in the file only with a call with two values.
                one_value, result = count_functions("type-with-one-value", "println(make_item(Wide, 1))")
                @test result == (0, "Wide(1)\n", "")
                two_values, result = count_functions("type-with-two-values", "println(make_item(Wide, 1), make_two(Wide, 1, 2))")
                @test result == (0, "Wide(1)Wide(65)\n", "")
                @test two_values >= one_value + 5
            end
        end
    end

    @testset "an executable gives the exact type of a tuple that only the run knows" begin
        definitions = """
            struct Box{T}
                value::T
            end

            struct Held
                size::Int
            end

            @noinline function hide(value::Any)::Any
                return value
            end

            @noinline function make_box(value::T) where {T}
                return Box{T}(value)
            end

            @noinline function make_empty(value::T; more = 1) where {T}
                return T[]
            end

            @noinline function read_size(value)
                return value.size
            end

            function show_types(value)
                println(typeof(value), " ", typeof(make_box(value)), " ", typeof(make_empty(value; more = value)), " ", get_type_without_braces(typeof(value)), " ", make_box(value))
                try
                    println(read_size(value))
                catch exception
                    if exception isa FieldError
                        println(exception.type, " has no ", exception.field)
                    end
                end
            end
            """
        body = "for value in Any[(1, 2), (left = 1, right = \"a\"), (hide(1), (hide(:a), 2.5)), (), Held(3)]\n        show_types(value)\n    end"
        output = """
            Tuple{Int64, Int64} Box{Tuple{Int64, Int64}} Vector{Tuple{Int64, Int64}} Tuple Box{Tuple{Int64, Int64}}((1, 2))
            Tuple{Int64, Int64} has no size
            @NamedTuple{left::Int64, right::String} Box{@NamedTuple{left::Int64, right::String}} Vector{@NamedTuple{left::Int64, right::String}} NamedTuple Box{@NamedTuple{left::Int64, right::String}}((left = 1, right = "a"))
            @NamedTuple{left::Int64, right::String} has no size
            Tuple{Int64, Tuple{Symbol, Float64}} Box{Tuple{Int64, Tuple{Symbol, Float64}}} Vector{Tuple{Int64, Tuple{Symbol, Float64}}} Tuple Box{Tuple{Int64, Tuple{Symbol, Float64}}}((1, (:a, 2.5)))
            Tuple{Int64, Tuple{Symbol, Float64}} has no size
            Tuple{} Box{Tuple{}} Vector{Tuple{}} Tuple Box{Tuple{}}(())
            Tuple{} has no size
            Held Box{Held} Vector{Held} Held Box{Held}(Held(3))
            3
            """
        mktempdir() do folder
            with_new_server(folder) do send
                _, path = build_main(send, folder, "tuples", make_program(definitions, body))
                @test run_file(path) == (0, output, "")
            end
        end
    end

    @testset "an executable has no method of a type that its program does not make" begin
        # `Never` has methods for the print and for an own function, and each one calls a function that nothing else calls.
        methods = """
            struct Never
                text::String
            end

            function compute_length(value::Never)::Int
                return ncodeunits(value.text) * 3
            end

            function Base.show(io::IO, value::Never)
                print(io, "never ", compute_length(value))
            end

            function write_never(value::Never)::String
                return string("never ", compute_length(value))
            end

            function name_kind(value::Never)::String
                return write_never(value)
            end
            """
        body = "values = Any[Small(1), 2]\n    println(values[1], name_kind(values[1]), hasmethod(name_kind, Tuple{Never}))"
        unused = "struct Never\n    text::String\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                with_methods, path = build_main(send, folder, "with-methods", make_program(methods, body))
                without_methods, other_path = build_main(send, folder, "without-methods", make_program(unused, body))
                # The question `hasmethod` keeps the whole list of the methods, so it gives the answer of a test.
                @test run_file(path) == (0, "<1>smalltrue\n", "")
                @test run_file(other_path) == (0, "<1>smalltrue\n", "")
                @test read_number_field(with_methods, "functions") <= read_number_field(without_methods, "functions") + 2
                made, made_path = build_main(send, folder, "made", make_program(methods, replace(body, "Small(1), 2" => "Small(1), Never(\"abc\")")))
                @test read_number_field(made, "functions") >= read_number_field(with_methods, "functions") + 4
                # An error in a method that the file would not have stops the build, so an edit in another place never brings an old error.
                broken = replace(make_program(methods, body), "ncodeunits(value.text) * 3" => "ncodeunits(value.missing) * 3")
                @test first(send("set", "with-methods"; input = broken)) == 0
                code, answer = send("build", "with-methods", "main(Vector{String})", path)
                @test code == 1 && contains(answer, "main(Vector{String}) reaches errors")
            end
        end
    end

    @testset "an executable calls a method whose argument has a name for a type, and it has each such method for the values that its program makes" begin
        definitions = """
            struct Never
                text::String
            end

            struct Box{T}
                item::T
            end

            const Kinds = Union{Small, Other, Never}
            const Single = Small
            const Same = Single
            const Mixed = Union{Same, Int}
            const Table = Box{Int}

            @noinline function choose_kind(number::Int)::Union{Small, Other}
                return number == 1 ? Small(number) : Other("b")
            end

            @noinline function name_group(value)::String
                return "no group"
            end

            @noinline function name_group(value::Kinds)::String
                return "a group"
            end

            @noinline function name_single(value)::String
                return "another"
            end

            @noinline function name_single(value::Single)::String
                return "single"
            end

            @noinline function name_others(value)::String
                return "another"
            end

            @noinline function name_others(value::Same)::String
                return "the same"
            end

            @noinline function name_others(value::Table)::String
                return string("a table of ", value.item)
            end

            @noinline function name_mixed(value)::String
                return "not mixed"
            end

            @noinline function name_mixed(value::Mixed)::String
                return "mixed"
            end

            @noinline function name_mixed(value::Union{Nothing, Table})::String
                return "a table or nothing"
            end

            @noinline function name_pair(first::Kinds, second)::String
                return string("a pair with ", second)
            end

            @noinline function name_pair(first::Kinds, second::Single)::String
                return string("two kinds and ", second.number)
            end
            """
        body = """
            for value in Any[Small(1), Other("a"), 2, nothing, Box{Int}(3), Box{String}("b")]
                    println(name_group(value), ", ", name_single(value), ", ", name_others(value), ", ", name_mixed(value))
                end
                for value in Any[Small(1), Other("a"), 2]
                    println(name_pair(choose_kind(1), value), ", ", name_pair(choose_kind(2), value))
                end
                println(Any[Kinds][1] === Union{Never, Other, Small})"""
        output = """
            a group, single, the same, mixed
            a group, another, another, not mixed
            no group, another, another, mixed
            no group, another, another, a table or nothing
            no group, another, a table of 3, a table or nothing
            no group, another, another, not mixed
            two kinds and 1, two kinds and 1
            a pair with Other("a"), a pair with Other("a")
            a pair with 2, a pair with 2
            true
            """
        mktempdir() do folder
            with_new_server(folder) do send
                _, path = build_main(send, folder, "named-types", make_program(definitions, strip(body)))
                @test run_file(path) == (0, output, "")
                # The next build takes the code of the store, and the text of no method changed.
                for (edit, change) in (("const Kinds = Union{Small, Other, Never, Table}", "no group, another, a table of 3" => "a group, another, a table of 3"),
                                       ("const Table = Box{String}", "no group, another, a table of 3, a table or nothing\nno group, another, another, not mixed" => "no group, another, another, not mixed\na group, another, a table of b, a table or nothing"))
                    code, answer = send("set", "named-types"; input = edit)
                    @test code == 0 && contains(answer, "\"errors\": []")
                    @test first(send("build", "named-types", "main(Vector{String})", path)) == 0
                    @test run_file(path) == (0, replace(output, change, "true\n" => "false\n"), "")
                end
            end
        end
    end

    @testset "an executable has the code for calls with keywords of a function that is a value only when its program has such a call" begin
        definitions = """
            function draw(number::Int; size::Int = 3)::Int
                return number + size
            end
            """
        body = "draws = Any[draw, (number::Int; size::Int = 3) -> number + size]\n    println(draws[1](1), draws[2](1))"
        mktempdir() do folder
            with_new_server(folder) do send
                without_names, path = build_main(send, folder, "without-names", make_program(definitions, body))
                @test run_file(path) == (0, "44\n", "")
                with_names, other_path = build_main(send, folder, "with-names", make_program(definitions, replace(body, "draws[2](1)" => "draws[2](1; size = 1)")))
                @test run_file(other_path) == (0, "42\n", "")
                @test read_number_field(with_names, "functions") >= read_number_field(without_names, "functions") + 10
                # A tuple with names and a call by the name with keywords need no such code.
                by_name, by_name_path = build_main(send, folder, "by-name", make_program(definitions, body * "\n    println((size = 1,), draw(1; size = 2))"))
                @test run_file(by_name_path) == (0, "44\n(size = 1,)3\n", "")
                @test read_number_field(by_name, "functions") < read_number_field(with_names, "functions")
            end
        end
    end

    @testset "an executable has no own method of a property for a struct that its program does not make" begin
        never(method) = """
            struct Never
                part::Int
            end

            function compute_part(part::Int)::Int
                sum = 0
                for index in 1:part
                    sum = sum + index * part
                end
                return sum
            end
            $method"""
        own = "\nfunction Base.getproperty(value::Never, name::Symbol)\n    return compute_part(getfield(value, :part))\nend\n"
        body = "for value in Any[Plain(1, 1), Counted(2, 0)]\n        println(name_kind(value.part))\n    end"
        mktempdir() do folder
            with_new_server(folder) do send
                without, path = build_main(send, folder, "without-own", make_program(OWN_PROPERTIES * never(""), body))
                @test run_file(path) == (0, "another\nsmall\n", "")
                beside, path = build_main(send, folder, "beside-own", make_program(OWN_PROPERTIES * never(own), body))
                @test run_file(path) == (0, "another\nsmall\n", "")
                made, path = build_main(send, folder, "made-own", make_program(OWN_PROPERTIES * never(own), replace(body, "Plain(1, 1)" => "Plain(1, 1), Never(3)")))
                @test run_file(path) == (0, "another\nanother\nsmall\n", "")
                counts = [read_number_field(answer, "functions") for answer in (without, beside, made)]
                @test counts[2] <= counts[1] + 2 && counts[3] >= counts[2] + 2
            end
        end
    end

    @testset "an executable has the exact codes that the lines `precompile` give, without those of a type that its program does not make" begin
        program = """
            struct Cell{T}
                value::T
            end

            struct Never
                size::Int
            end

            function write_value(cell::Cell{T}) where {T}
                return string("<", cell.value, ">")
            end

            function main(arguments::Vector{String})
                cells = Any[Cell{Int}(1), Cell{Any}(2), Cell{String}("three")]
                for cell in cells
                    print(write_value(cell))
                end
                return 0
            end
            """
        lines = "precompile(write_value, (Cell{Int},))\nprecompile(write_value, (Cell{Any},))\n"
        mktempdir() do folder
            with_new_server(folder) do send
                counts = map(("no-lines" => "", "two-lines" => lines, "unused-line" => lines * "precompile(write_value, (Cell{Never},))\n")) do (name, text)
                    answer, path = build_main(send, folder, name, program * text)
                    @test run_file(path) == (0, "<1><2><three>", "")
                    return read_number_field(answer, "functions")
                end
                @test counts[2] >= counts[1] + 2
                # The list of the call names the type `Never`, so its description is in the file, and the exact code for it is not.
                @test counts[3] == counts[2] + 1
            end
        end
    end

    @testset "the error of an index that is no number has the text of the index" begin
        level = """
            struct Level
                size::Int
                name::String
            end
            """
        show = """
            function Base.show(io::IO, level::Level)
                print(io, "level ", level.size)
            end
            """
        body = """
            places = Any[1, Level(2, "b"), "a", :a, (1, Level(3, "c"))]
                place = places[length(arguments) + 1]
                items = [5, 6]
                % """
        uses = ["an element" => "println(items[place])", "an element of an open value" => "holders = Any[items]\n    println(holders[1][place])", "a written element" => "items[place] = 5\n    println(items[1])"]
        texts = ["" => ["Level(2, \"b\") of type Level", "\"a\" of type String", ":a of type Symbol", "(1, Level(3, \"c\")) of type Tuple{Int64, Level}"],
                 show => ["level 2 of type Level", "\"a\" of type String", ":a of type Symbol", "(1, level 3) of type Tuple{Int64, Level}"]]
        mktempdir() do folder
            with_new_server(folder) do send
                for (number, ((name, use), (own, ends))) in enumerate(Iterators.product(uses, texts))
                    _, path = build_main(send, folder, "index$number", make_program(level * own, replace(body, "%" => use)))
                    @test (name, run_file(path)) == (name, (0, "5\n", ""))
                    for (count, text) in enumerate(ends)
                        code, output, reason = run_file(path, fill("a", count)...)
                        @test (name, code, output, first(split(reason, "\nindex$number: made from"))) == (name, 1, "", "index$number: invalid index: $text")
                    end
                end
            end
        end
    end

    @testset "an exception that ends a run has its text also when the file has no function for the text of each value" begin
        ends = [(0, "0\n", ""), (1, "", "a division by zero, or the smallest number divided by -1"), (1, "", "the index 2 is outside, the number of elements is 1"), (1, "", "the stack is full"),
                (1, "", "the number 1004 does not fit into the type"), (1, "", "the task"), (1, "", "stop at <6>"), (1, "", "\"a text\"")]
        mktempdir() do folder
            with_new_server(folder) do send
                answer, path = build_main(send, folder, "ends", make_program(ENDS, "values = Any[length(arguments)]\n    println(describe(values[1]))"))
                for (count, (code, output, reason)) in enumerate(ends)
                    found = run_file(path, fill("a", count - 1)...)
                    @test found[1:2] == (code, output)
                    @test first(split(found[3], "\nends: made from")) == (code == 0 ? "" : "ends: $reason")
                end
            end
        end
    end

    @testset "a run that selects a method without code ends with a reason" begin
        marked = """
            struct Marked
                text::String
            end

            @noinline function name_kind(value::Marked)::String
                return "the text of the marked method"
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                _, path = build_main(send, folder, "damaged", make_program(marked, "print_kinds(Any[Small(1), Marked(\"a\")])"))
                @test run_file(path) == (0, "small\nthe text of the marked method\n", "")
                bytes = read(path)
                read_words(place, count) = collect(reinterpret(Int, bytes[place+1:place+8*count]))
                # The list has the number of the blocks and the place and the size of the code, and then a slot and a place for each block. The highest 32 bits of
                # a place are the number of a frame.
                list = only(read_words(length(bytes) - 16, 1))
                _, block_count, _, _, _, code_place, code_size = read_words(list, 7)
                entries = list + 15 * 8
                places = read_words(entries, 2 * block_count)[2:2:end] .& 0xffffffff
                has_mark(index) = contains(String(bytes[code_place+places[index]+1:code_place+(index == block_count ? code_size : places[index+1])]), "the text of the marked method")
                index = only(filter(has_mark, 1:block_count))
                # The block gets the slot of another one, so the slot of the method has no code.
                bytes[entries+16*(index-1)+1:entries+16*index] = bytes[entries+1:entries+16]
                replace_program(path, bytes)
                text = "internal error: this file has no code for a method that the program selected. Please report it, and use `giulia run` for this program."
                code, output, errors = run_file(path)
                @test (code, output) == (1, "small\n") && startswith(errors, "damaged: $text\ndamaged: made from program ")
                # The second program has the method `length(::Small)` in addition, and its file leaves it out. All other slots got their numbers with the first program, so no slot in the file has
                # a larger number. The table still has a place for the method: the run process fills each place of the table, and a call behind its end jumps to the address 0.
                left_out = "@noinline function Base.length(value::Small)\n    return 7\nend\n"
                body = "values = Any[[1, 2], 3]\n    println(name_kind(values[1]), length(values[1]))"
                build_main(send, folder, "without-method", make_program("", body))
                _, path = build_main(send, folder, "left-out", make_program(left_out, body))
                @test run_file(path) == (0, "another2\n", "")
                bytes = read(path)
                list = only(read_words(length(bytes) - 16, 1))
                table_size, block_count = read_words(list, 2)
                @test table_size > maximum(read_words(list + 15 * 8, 2 * block_count)[1:2:end])
            end
        end
    end
end
