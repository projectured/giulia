# Special forms of the types that a general code makes when the program runs: a type that holds itself, a place without a value, a tuple with names, and a type with a very long name. The calls
# are compared with stock Julia or with an exact code.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

# The run writes the description of a type before the descriptions of the types behind an address in it. So a struct in a struct can have a field whose type has no description
# yet, and a struct can hold itself through a union or an array.
const INNER_TYPES = """
    struct Maybe{T}
        first::Union{Nothing,T}
        size::Int8
    end
    struct Outer{T}
        small::Int8
        inner::Maybe{T}
    end
    struct Link{T}
        value::T
        next::Union{Nothing,Link{T}}
    end
    struct Leaf{T}
        value::T
        branch::Any
    end
    struct Even{T}
        value::T
        next::Union{Nothing,Vector{Union{Nothing,Even{T}}}}
        odd::Union{Nothing,Leaf{Even{T}}}
    end
    struct Paired{T}
        pair::Tuple{Int8,Maybe{T}}
        named::Tuple{T,Union{Nothing,T}}
    end
    struct Listed{T}
        list::Vector{Maybe{T}}
        links::Vector{Link{T}}
        inner::Outer{T}
    end
    mutable struct Chain{T}
        value::T
        next::Union{Nothing,Link{T}}
        outer::Union{Nothing,Outer{T}}
        paired::Union{Nothing,Paired{T}}
        function Chain{T}(value) where {T}
            return new{T}(value)
        end
    end
    function hide(value)::Any
        return value
    end
    function make_links(value::T)::Any where {T}
        return Vector{Union{Nothing,Link{T}}}(undef, 2)
    end
    function make_outers(value::T)::Any where {T}
        return Vector{Union{Nothing,Outer{T}}}(undef, 2)
    end
    function make_evens(value::T)::Any where {T}
        return Vector{Union{Nothing,Even{T}}}(undef, 2)
    end
    function make_pairs(value::T)::Any where {T}
        return Vector{Union{Nothing,Paired{T}}}(undef, 2)
    end
    function make_lists(value::T)::Any where {T}
        return Vector{Union{Nothing,Listed{T}}}(undef, 2)
    end
    function make_chain(value::T)::Any where {T}
        return Chain{T}(value)
    end
    function make_outer(value::T)::Any where {T}
        return Outer{T}(3, Maybe{T}(value, 4))
    end
    function make_link(value::T)::Any where {T}
        return Link{T}(value, Link{T}(value, nothing))
    end
    function make_even(value::T)::Any where {T}
        return Even{T}(value, Union{Nothing,Even{T}}[nothing, Even{T}(value, nothing, nothing)], Leaf{Even{T}}(Even{T}(value, nothing, nothing), value))
    end
    function make_paired(value::T)::Any where {T}
        return Paired{T}((Int8(5), Maybe{T}(nothing, 6)), (value, value))
    end
    function make_listed(value::T)::Any where {T}
        return Listed{T}([Maybe{T}(value, 7)], [Link{T}(value, nothing)], Outer{T}(8, Maybe{T}(value, 9)))
    end
    function read_links(value)
        return string(make_links(value)[1] === nothing)
    end
    function read_outers(value)
        return string(make_outers(value)[2] === nothing)
    end
    function read_evens(value)
        return string(make_evens(value)[1] === nothing)
    end
    function read_pairs(value)
        return string(make_pairs(value)[2] === nothing)
    end
    function read_lists(value)
        return string(make_lists(value)[1] === nothing)
    end
    function read_chain(value)
        chain = make_chain(value)
        return string(chain.next === nothing, " ", chain.outer === nothing, " ", chain.paired === nothing)
    end
    function show_values(value)
        return string(make_outer(value), " ", make_link(value), " ", make_even(value), " ", make_paired(value), " ", make_listed(value))
    end
    """
const INNER_CALLS = ["$name(hide($value))" for name in ("read_links", "read_outers", "read_evens", "read_pairs", "read_lists", "read_chain", "show_values")
                     for value in ("1", "\"a\"", "nothing", "[1]", "1.5", "true", "'a'")]

@testset "a type that the run makes can hold itself or a type without a description" begin
    @test find_call_differences(INNER_TYPES, INNER_CALLS) == []
end

# Julia keeps the values of a union in an array or a field, and the first one is `nothing`, when no type of the union is behind an address. A tuple type without names is
# behind one when a part has no exact type.
const FILLED_TYPES = ["Tuple{T,T}", "Tuple{T,Union{Nothing,T}}", "Tuple{Union{T,Bool}}", "Tuple{T,Any}", "Tuple{T,Real}", "Tuple{T,Type}", "Tuple{T,DataType}", "Tuple{Vararg{T}}", "Tuple{T,Vararg{Int8}}",
                      "Tuple{T,Tuple{T,Int8}}", "Tuple{T,Tuple{Union{Nothing,T}}}", "Tuple{T,Held{T}}", "Tuple{T,Held}", "Tuple{T,Slot{T}}",
                      "@NamedTuple{a::T}", "@NamedTuple{a::Union{Nothing,T},b::T}", "@NamedTuple{a::Any}", "@NamedTuple{a::Tuple{T,T}}",
                      "Held{T}", "Slot{T}", "Paired{T}", "Union{T,Tuple{Union{T,Bool}}}", "Held{Tuple{T,Union{Nothing,T}}}", "Held{Union{Nothing,T}}"]
const FILLED_HEAD = """
    struct Held{T}
        value::Union{Nothing,T}
        size::Int8
    end
    mutable struct Slot{T}
        value::T
    end
    struct Paired{T}
        pair::Tuple{T,Union{Nothing,T}}
    end
    mutable struct Empty{T}
        size::Int8
        value::T
        function Empty{T}() where {T}
            return new{T}(1)
        end
    end
    function hide(value)::Any
        return value
    end
    """
make_filled_functions(index, type, name, parameters) = """
    function make_array_$index(value::$name)::Any$parameters
        return Vector{Union{Nothing,$type}}(undef, 2)
    end
    function make_field_$index(value::$name)::Any$parameters
        return Empty{Union{Nothing,$type}}()
    end
    """

@testset "an element or a field without a value is nothing when no type of the union is behind an address" begin
    calls(value) = [call for index in eachindex(FILLED_TYPES) for call in ("string(make_array_$index($value)[2] === nothing)", "string(make_field_$index($value).value === nothing)")]
    for (name, type) in ("Int" => "Int", "String" => "String")
        exact = join(make_filled_functions(index, replace(text, r"\bT\b" => type), name, "") for (index, text) in enumerate(FILLED_TYPES))
        @test find_call_differences(FILLED_HEAD * exact, calls(name == "Int" ? "1" : "\"a\"")) == []
    end
    general = join(make_filled_functions(index, text, "T", " where {T}") for (index, text) in enumerate(FILLED_TYPES))
    for value in ("1", "\"a\"", "1.5")
        @test find_call_differences(FILLED_HEAD * general, calls("hide($value)")) == []
    end
end

# A closure holds its variables as a struct holds its fields, so a place without a value has the address 0 in the first variable that is behind an address.
@testset "an element or a field with the type of a closure can be without a value" begin
    text = """
        struct Held{T}
            value::T
        end
        mutable struct Keeper{T}
            action::T
            function Keeper{T}() where {T}
                return new{T}()
            end
        end
        function hide(value)::Any
            return value
        end
        function make_joiner(text::String)
            return x -> string(x, text)
        end
        function make_lister(list::Vector{Any})
            return x -> string(x, length(list))
        end
        function make_counter()
            count = 0
            return x -> begin
                count = count + x
                return count
            end
        end
        function make_adder(size::Int)
            return x -> x + size
        end
        function read_element(action::T) where {T}
            try
                return string(Vector{T}(undef, 2)[1](1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_held(action::T) where {T}
            try
                return string(Vector{Held{T}}(undef, 2)[1].value(1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_field(action::T) where {T}
            try
                return string(Keeper{T}().action(1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_each(action::T) where {T}
            try
                for value in Vector{T}(undef, 1)
                    return string(value(1))
                end
            catch exception
                return string(exception isa UndefRefError)
            end
            return "no element"
        end
        function read_filled(action::T) where {T}
            keeper = Keeper{T}()
            keeper.action = action
            values = Vector{T}(undef, 2)
            values[2] = action
            return string(isdefined(keeper, :action), " ", keeper.action(1), " ", values[2](1))
        end
        function has_field(action::T) where {T}
            return string(isdefined(Keeper{T}(), :action))
        end
        function has_nothing(action::T) where {T}
            try
                return string(Vector{Union{Nothing,T}}(undef, 2)[1] === nothing)
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        """
    actions = ["make_joiner(\"a\")", "make_lister(Any[1])", "make_counter()"]
    readers = ["read_element", "read_held", "read_field", "read_each", "read_filled", "has_field", "has_nothing"]
    # A closure that holds only numbers has a value in each place, as in Julia.
    calls = [["$reader($action)" for reader in readers for action in actions]; "has_field(make_adder(1))"; "read_filled(make_adder(1))"; "has_nothing(make_adder(1))"]
    @test find_call_differences(text, calls) == []
    @test find_call_differences(text, [replace(call, r"\((.*)\)$" => s"(hide(\1))") for call in calls]) == []
end

# A tuple with names in the place of an open type has the number of the type of each part. A part such as `Tuple{Any,Int}` is no type of a value, so it has no number.
const NAMED_PARTS = ["T", "Tuple{Item,T}", "Tuple{T,Int}", "Tuple{Vararg{T}}", "Tuple{Tuple{T,Int},Int}", "Vector{Tuple{T,Int}}", "Row{Tuple{T,Int}}", "@NamedTuple{c::Tuple{T,Int}}", "Tuple{@NamedTuple{c::T},T}", "Union{Nothing,T}", "Tuple{Row{T},Int}"]
const ELEMENT_VALUES = ["Int" => "[1]", "Any" => "Any[1]", "Union{Nothing,Int}" => "Union{Nothing,Int}[1]", "Tuple{Int,Any}" => "Tuple{Int,Any}[(1, 2)]", "Tuple{Int,Int}" => "[(1, 2)]"]

@testset "a general code refuses the same types of the parts of a tuple with names as an exact code" begin
    head = """
        abstract type Item
        end
        struct Row{T}
            named::@NamedTuple{a::Int8, b::T}
        end
        struct Holder{T}
            named::T
        end
        function hide(value)::Any
            return value
        end
        """
    general = join("""
        function make_array_$index(values::Vector{T})::Any where {T}
            return Vector{@NamedTuple{a::Int8, b::$part}}(undef, 2)
        end
        function make_struct_$index(values::Vector{T})::Any where {T}
            return Vector{Holder{@NamedTuple{a::Int8, b::$part}}}(undef, 2)
        end
        """ for (index, part) in enumerate(NAMED_PARTS))
    calls = [(name, index, type, value) for name in ("make_array", "make_struct") for index in eachindex(NAMED_PARTS) for (type, value) in ELEMENT_VALUES]
    text, runs = make_call_program(head * general, ["string(length($(name)_$index(hide($value))))" for (name, index, _, value) in calls])
    refused = [contains(result.text, "in the type of a tuple with names is not in the language yet") for result in run_calls(compile_program(text), runs)]
    exact = join("function exact_$number()\n return Vector{@NamedTuple{a::Int8, b::$(replace(NAMED_PARTS[index], r"\bT\b" => type))}}(undef, 2)\nend\n" for (number, (_, index, type, _)) in enumerate(calls))
    errors = Set(slot for (slot, _, message) in find_errors(ask_about(head * exact)) if contains(message, "in the type of a tuple with names is not in the language yet"))
    @test refused == ["exact_$number()" in errors for number in eachindex(calls)]
    @test 10 < count(refused) < length(calls) - 10
    # The number of a refused type is free again. So the run ends: no `catch` takes this end, and no later call can meet a new type with this number.
    program = head * general * """
        function run_refused(text::String)
            try
                make_array_2(hide([1]))
            catch exception
                return "caught"
            end
            return "made"
        end
        """
    (result,) = run_calls(compile_program(program), ["run_refused" => ""])
    @test result.outcome == Giulia.stopped && contains(result.text, "in the type of a tuple with names is not in the language yet")
end

# The name of `Two{T,T}` is two times as long as that of `T`, so a type that holds itself again in each step fills the memory with its name.
@testset "the names of the types that a run makes have a limit" begin
    text, runs = make_call_program("""
        struct Two{A,B}
            first::A
            second::B
        end
        function make_two(value::T)::Any where {T}
            return Two{T,T}(value, value)
        end
        function repeat_two(value, count::Int)
            for step in 1:count
                value = make_two(value)
            end
            return string(value isa Two)
        end
        """, ["repeat_two(1, $count)" for count in (19, 20, 60, 3)])
    # The names of 19 types have 11.5 MB together, and the name of the next one has as many again.
    largest, first_refused, long, small = run_calls(compile_program(text), runs)
    @test (largest.text, small.text) == ("true", "true")
    @test [(result.outcome, result.text) for result in (first_refused, long)] == fill((Giulia.stopped, "the run made types whose names have more than 16 MB"), 2)
end
