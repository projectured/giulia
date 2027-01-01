# `Union{}`: the type below each other one, which no value has. Each call is compared with stock Julia, with `Union{}` in the text and with `Union{}` as a value that only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const EMPTY_UNION = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    abstract type Sheet end
    struct Box{T}
        value::T
    end
    struct Shelf{T}
        values::Vector{T}
    end
    struct Format
        domain::Type
    end
    const NONE = Union{}
    function hide(value::Any)::Any
        return value
    end
    function pick(::Type{Union{}})
        return "none"
    end
    function pick(::Type{<:Item})
        return "an item"
    end
    function pick(::Type{<:Sheet})
        return "a sheet"
    end
    function pick(::Type)
        return "a type"
    end
    function choose(::Type{<:Item})
        return "an item"
    end
    function choose(::Type{<:Sheet})
        return "a sheet"
    end
    function take_data(::DataType)
        return "data"
    end
    function get_itself(::Type{T}) where {T}
        return T
    end
    function get_number_type(::Type{T}) where {T<:Number}
        return T
    end
    function is_below(::Type{T}, ::Type{S}) where {T,S<:T}
        return string(T, " ", S)
    end
    function get_first(::Type{T}, value::T) where {T}
        return T
    end
    function take_limited(::Type{<:T}) where {T}
        return "limited"
    end
    function get_list(::Type{T}) where {T}
        return T[]
    end
    function get_list_type(::Type{T}) where {T}
        return Vector{T}
    end
    function get_box_type(::Type{T}) where {T}
        return Box{T}
    end
    function get_maybe(::Type{T}) where {T}
        return Union{Nothing,T}
    end
    function is_value(value, ::Type{T}) where {T}
        return value isa T
    end
    function take_each(items::Vector{<:T}) where {T}
        return "each"
    end
    function take_lists(items::Vector{<:Vector{T}}) where {T}
        return "lists"
    end
    function take_pairs(items::Vector{<:Tuple{S,T}}) where {S,T}
        return "pairs"
    end
    function get_element(items::Vector{T}) where {T}
        return T
    end
    function get_abstract_element(items::AbstractVector{T}) where {T}
        return T
    end
    function get_equal(items::Vector{T}, others::Vector{T}) where {T}
        return T
    end
    function get_beside(items::Vector{<:T}, value::T) where {T}
        return T
    end
    function get_other(items::Vector{<:T}, others::Vector{<:T}) where {T}
        return T
    end
    function take_maybe(items::Vector{Union{Nothing,T}}) where {T}
        return "maybe"
    end
    function count_items(items::Vector)
        found = 0
        for item in items
            found = found + 1
        end
        return found + length(items)
    end
    struct Each{I}
        items::I
    end
    function Base.iterate(each::Each{I}, place::Int = 1) where {I}
        return place > length(each.items) ? nothing : (each.items[place], place + 1)
    end
    function Base.length(each::Each{I})::Int where {I}
        return length(each.items)
    end
    function list_items(items::A) where {A}
        return [item for item in items]
    end
    function get_domain(format::Format)
        return format.domain
    end
    function has_domain(format)
        return format.domain !== Union{} && format.domain === Label
    end
    function find_domain(; excluded::Type = Union{})
        if excluded === Union{}
            return "all"
        end
        return string("without ", excluded)
    end
    function ask(type::Type)
        return string(type, " ", typeof(type), " ", isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type))
    end
    function compare(type::Type, other::Type)
        return string(type === other, type == other, isequal(type, other), type !== other, type <: other, other <: type)
    end
    function describe(type::Type)
        if type === Union{}
            return "nothing at all"
        elseif type isa DataType
            return "data"
        end
        return "another type"
    end
    function count_none(types::Vector{Type})
        found = 0
        for type in types
            if type === Union{}
                found = found + 1
            end
        end
        return found
    end
    function catch_call(run)
        try
            return run()
        catch exception
            return string(typeof(exception))
        end
    end
    function catch_text(run)
        try
            return string(run())
        catch exception
            io = IOBuffer()
            showerror(io, exception)
            return String(Base.take!(io))
        end
    end
    """

@testset "`Union{}` is a value" begin
    questions = ["#", "typeof(#)", "string(#)", "ask(#)", "describe(#)", "pick(#)", "get_itself(#)", "get_number_type(#)", "is_below(Int, #)", "is_below(#, #)", "take_limited(#)", "get_list(#)", "get_list_type(#)",
                 "get_box_type(#)", "get_maybe(#)", "typeof(get_list(#))", "count_items(get_list(#))", "is_value(1, #)", "is_value(nothing, #)", "is_value(hide(1), #)", "# isa Type", "# isa DataType", "# isa Union",
                 "# isa UnionAll", "# isa Int", "ismutable(#)", "isbits(#)", "Any[#, 1]", "Type[#, Int]", "(#, 1)", "(kind = #, size = 1)", "Box{Type}(#)", "Box(#)", "Format(#)",
                 "get_domain(Format(#)) === Union{}", "has_domain(Format(#))", "find_domain(; excluded = #)", "hash(#) == hash(hide(#))", "hash(#) == hash(Int)", "# === hide(#)", "count_none(Type[#, Int, #])",
                 "[#]", "typeof([#])"]
    calls = [replace(question, "#" => value) for question in questions for value in ("Union{}", "NONE", "Union{Union{},Union{}}", "hide(Union{})", "hide(NONE)::Type")]
    # A call can not select a method by a type parameter with the limit `S<:T` in the run yet.
    filter!(call -> !startswith(call, "is_below(") || !contains(call, "hide("), calls)
    types = ["Union{}", "Int", "Any", "Nothing", "Item", "Label", "Union{Nothing,Int}", "Box", "Vector{Int}", "Vector{Union{}}", "Tuple{Int}", "DataType"]
    append!(calls, ["compare($first, $second)" for type in types for (first, second) in ((type, "Union{}"), ("hide($type)", "Union{}"), (type, "hide(Union{})"), ("hide($type)", "hide(Union{})"))])
    append!(calls, ["Union{Union{},Int}", "Union{} <: Int", "Int <: Union{}", "find_domain()", "find_domain(; excluded = Label)", "catch_call(() -> take_data(hide(Union{})))", "catch_call(() -> get_first(hide(Union{}), hide(1)))",
                    "catch_call(() -> choose(hide(Union{})))", "catch_call(() -> DataType[hide(Union{})])", "catch_call(() -> hide(1)::Union{})", "catch_text(() -> hide(Union{})::Int)",
                    "typeof((Union{}, 1))", "typeof(NONE) === typeof(hide(Union{}))", "typeof(Union{}) <: Type", "typeof(Union{}) <: DataType", "isconcretetype(typeof(Union{}))", "ask(typeof(Union{}))"])
    @test find_call_differences(EMPTY_UNION, ["string($call)" for call in calls]) == []
end

@testset "`Union{}` in the braces of a type" begin
    lists = ["Union{}[]", "hide(Union{}[])", "get_list(hide(Union{}))", "Vector{Union{}}(undef, 0)", "copy(Union{}[])"]
    questions = ["#", "typeof(#)", "count_items(#)", "length(#)", "take_each(#)", "take_lists(#)", "take_pairs(#)", "get_element(#)", "get_abstract_element(#)", "get_equal(#, #)", "get_equal(#, Int[])",
                 "get_beside(#, 1)", "get_other(#, Int[])", "take_maybe(#)", "# isa Vector", "# isa Vector{Int}", "# isa Vector{<:Int}", "# isa Vector{Union{}}", "# isa AbstractVector{Union{}}", "Shelf(#)", "Any[#]"]
    calls = [replace(question, "#" => list) for question in questions for list in lists]
    # The compiler refuses a call that fits no method, so such a call hides one of its values.
    filter!(call -> !contains(call, r"^get_equal\((?!hide|get_list).*Int\[\]|^take_maybe\((?!hide|get_list)"), calls)
    append!(calls, ["Vector{Union{}} <: Vector", "Vector{Union{}} <: Vector{Int}", "Vector{Union{}} <: Vector{<:Int}", "Box{Union{}} <: Box", "Box{Union{}}", "hide(Vector{Union{}}) === Vector{Union{}}",
                    "typeof(list_items(Union{}[]))", "typeof(list_items(Each(Union{}[])))", "list_items(Each([1, 2]))", "catch_call(() -> Union{}[][1])", "Shelf{Union{}}(Union{}[])"])
    @test find_call_differences(EMPTY_UNION, ["string($call)" for call in calls]) == []
end

"The operations with `a`, an element of a list, and the ones with `b`, an element of another list."
const ELEMENT_OPERATIONS = ["hash(a)", "!a", "-a", "sqrt(a)", "length(a)", "repr(a)", "copy(a)", "a.value", "a[1]", "a(1)", "pick(a)", "Box(a)", "Box{Any}(a)", "[a]", "Int(a)", "convert(Int, a)", "typeof(a)", "a isa Label",
                            "a::Int", "push!(a, 1)", "a == 1", "1 == a", "a + 1", "a && true", "a === nothing", "isequal(a, 1)", "Symbol(a)", "ncodeunits(a)", "Any[a, 1]"]
const PAIR_OPERATIONS = ["a == b", "a != b", "a < b", "a >= b", "a === b", "isequal(a, b)", "isless(a, b)", "a + b", "a * b", "a / b", "a ÷ b", "a & b", "xor(a, b)", "a << b", "a ^ b", "[a, b]", "string(a, b)", "(a, b) == (b, a)",
                         "isequal((a, b), (b, a))", "a => b", "a[b]", "Box(a) == Box(b)", "[a] == [b]"]

@testset "each operation on an element of a list that can have none" begin
    # No pass of the loops comes to the operation, so each call gives 0 in Julia. The compiler still makes the code of the operation for these types.
    functions = join("""
        function run_items_$index(items::Vector{S}, others::Vector{T})::Int where {S, T}
            results = Any[]
            for index in 1:length(items)
                a = items[index]
                b = others[index]
                push!(results, $operation)
            end
            return length(results)
        end
        """ for (index, operation) in enumerate([PAIR_OPERATIONS; ELEMENT_OPERATIONS]))
    functions *= """
        function copy_items(items::Vector{T})::Vector{T} where {T}
            copies = Vector{T}(undef, length(items))
            for index in 1:length(items)
                copies[index] = items[index]
            end
            return copies
        end
        # In Julia, the change of a value into `Union{}` throws an `ArgumentError`, and no `MethodError`.
        function add_item(items::Vector{T}, item::I)::Int where {T, I}
            push!(items, item)
            return length(items)
        end
        function set_item(items::Vector{T}, item::I)::Int where {T, I}
            items[1] = item
            return length(items)
        end
        function change_item(items::Vector{T}, item::I) where {T, I}
            return convert(T, item)
        end
        function add_open_item(items::Any, item::Any)
            push!(items, item)
            return 1
        end
        # The text of the exception, the first time and after a `rethrow`.
        function add_and_throw(items::Any, item::Any)
            try
                try
                    push!(items, item)
                catch
                    rethrow()
                end
            catch exception
                return exception isa ArgumentError ? exception.msg : "another exception"
            end
            return ""
        end
        """
    pairs = ["Union{}[], Int[]", "Int[], Union{}[]", "Union{}[], Union{}[]", "Union{}[], Any[]", "Union{}[], Label[]", "Union{}[], String[]"]
    calls = ["run_items_$index($lists)" for index in eachindex(PAIR_OPERATIONS) for lists in pairs]
    append!(calls, "run_items_$index(Union{}[], Int[])" for index in length(PAIR_OPERATIONS) .+ eachindex(ELEMENT_OPERATIONS))
    append!(calls, ["$name(Union{}[], $item)" for name in ("add_item", "set_item", "change_item", "add_open_item", "add_and_throw") for item in ("1", "\"a\"", "nothing", "Label(1)")])
    append!(calls, ["length(copy_items(Union{}[]))", "Union{}[] == Int[]", "Int[] == Union{}[]", "Union{}[] == Union{}[]", "Union{}[] != Any[]", "isequal(Union{}[], Int[])", "hash(Union{}[]) == hash(Int[])", "Union{}[] == Label[]",
                    "Shelf(Union{}[]) == Shelf(Int[])", "(Union{}[], 1) == (Int[], 1)", "[Union{}[]] == [Int[]]"])
    @test find_call_differences(EMPTY_UNION * functions, ["string($call)" for call in calls]) == []
end

"The forms that loop over `items`. Each one is the body of a method that takes a `Vector{T}`. The forms of the second list need the library."
const LOOP_FORMS = [
    "[item for item in items]", "[(item, 1) for item in items]", "[(value = item, size = 1) for item in items]", "[[item] for item in items]", "[string(item) for item in items]", "[1 for item in items]",
    "[Box(item) for item in items]", "[item for item in items if item !== nothing]", "Int[item for item in items]", "[(a, b) for a in 1:2 for b in items]", "[(a, b) for a in items for b in 1:2]",
    "[(a, b) for a in 1:2 if a > 1 for b in items if b > 1]", "[[(a, b) for a in items] for b in 1:2]", "[(index, item) for (index, item) in enumerate(items)]", "[(a, b) for (a, b) in zip(items, [1])]",
    "[(a, b) for (a, b) in zip([1], items)]", "[a for (a, b) in items]"]
const LIBRARY_FORMS = ["map(item -> item, items)", "map(item -> (item, 1), items)", "filter(item -> item !== nothing, items)"]
const LOOP_LISTS = ["Union{}[]", "Vector{Union{}}(undef, 0)", "Vector{Union{}}(undef, 2)"]

"The methods `make_<n>`, one for each form, and a call of each method with each list. A list with two places that have no value throws when a loop reads the first one."
function make_loop_calls(forms)
    methods = join("function make_$index(items::Vector{T}) where {T}\n    return $form\nend\n" for (index, form) in enumerate(forms))
    return methods, ["catch_text(() -> string(typeof(make_$index($list)), make_$index($list)))" for index in eachindex(forms) for list in LOOP_LISTS]
end

@testset "a loop over a list that can have no element" begin
    methods, calls = make_loop_calls(LOOP_FORMS)
    loops = """
        function add_items(items::Vector{T}) where {T}
            found = 0
            for item in items
                pair = (item, 1)
                found = found + pair[2]
            end
            return found
        end
        function find_last(items::Vector{T}) where {T}
            found = 0
            for (first, second) in items
                found = first
            end
            return found
        end
        function call_each(items::Vector{T}) where {T}
            found = 0
            for item in items
                found = found + length((() -> (item, found))())
            end
            return found
        end
        function copy_none(items::Vector{Union{}})
            return [item for item in items]
        end
        """
    append!(calls, ["string($name(Union{}[]))" for name in ("add_items", "find_last", "call_each", "copy_none")], ["string([item for item in Union{}[]])"])
    @test find_call_differences(EMPTY_UNION * methods * loops, calls) == []
    methods, calls = make_loop_calls(LIBRARY_FORMS)
    library = join(map(read_library_group, ["pair.gl", "array.gl", "function.gl", "order.gl", "text.gl", "number.gl", "character.gl", "missing.gl"]), "\n")
    @test find_call_differences(EMPTY_UNION * methods, calls; library) == []
end

@testset "the text has `Union{}` where no value can stand" begin
    no_value = "has the type `Union{}`, and no value has this type"
    readings = ["struct Empty\n    value::Union{}\nend\n" => "`Union{}`: the field value $no_value",
                "function take(value::Union{})\n    return 1\nend\n" => "`Union{}`: the argument value $no_value",
                "function take(; value::Union{} = 1)\n    return 1\nend\n" => "`Union{}`: the argument value $no_value",
                "function take()::Union{}\n    return 1\nend\n" => "`Union{}`: the result of take $no_value"]
    @test [text => Compiler.read_definitions(text, Compiler.make_program().names).error_messages for (text, _) in readings] == [text => [message] for (text, message) in readings]
    refusals = ["return nameof(Union{})" => "`nameof` takes no union, as in Julia",
                "return supertype(Union{})" => "`supertype` takes no union, as in Julia",
                "return Tuple{Union{},Int}" => "a part of Tuple{Union{},Int} is `Union{}`, and Julia has no such type",
                "return Union{}[1]" => "this array needs Union{}, the value gives Int"]
    found = [body => [last(error) for error in find_errors(ask_about("$(EMPTY_UNION)function run(text::String)\n$body\nend\n"))] for (body, _) in refusals]
    @test found == [body => [message] for (body, message) in refusals]
end

@testset "the run ends where the language has no answer for `Union{}`" begin
    methods = "function get_pair_type(::Type{T}) where {T}\n    return Tuple{T,Int}\nend\nstruct Word <: AbstractString\n    count::Int\nend\n"
    ends = ["nameof(hide(Union{})::Type)" => "`nameof` takes no union, as in Julia",
            "supertype(hide(Union{})::Type)" => "`supertype` takes no union, as in Julia",
            "get_pair_type(hide(Union{}))" => "a type of a tuple with a part `Union{}`, which Julia refuses with an `ErrorException`, is not in the language yet",
            # In Julia, each text takes an array of whole numbers as its places, also a text of the program, and `Union{}` is below each type.
            "hide(\"ab\")[hide(Union{}[])]" => "Giulia has no `getindex` of `String` and `Vector{Union{}}` yet, and Julia has one",
            "hide(Word(3))[hide(Union{}[])]" => "Giulia has no `getindex` of `Word` and `Vector{Union{}}` yet, and Julia has one",
            "hide(Word(3))[hide([1])]" => "Giulia has no `getindex` of `Word` and `Vector{Int64}` yet, and Julia has one"]
    text, runs = make_call_program(EMPTY_UNION * methods, ["string($(first(pair)))" for pair in ends])
    results = run_calls(compile_program(text), runs)
    @test [first(pair) => result.text for (pair, result) in zip(ends, results)] == ends
    @test all(result -> result.outcome == Giulia.stopped, results)
end
