# The types that the compiler finds for the results of the functions, and for the values and the variables of requests, are those that stock Julia finds.

include_comparison("LanguageComparison")
load_test_definitions("Example", "EXAMPLE")
load_test_definitions("RandomEdit", "EXTRA_TOKENS", "split_tokens", "mutate")
load_test_definitions("RequestTest", "REQUEST_PROGRAM", "REQUEST_VARIABLES", "REQUEST_CODES")

const STATE = "struct State\n position::Int\n speed::Int\nend\n"
const ROUND_SHAPES = "abstract type Shape end\nabstract type Round <: Shape end\nstruct Box <: Shape\n size::Int\nend\nstruct Circle <: Round\n color::Int\nend\n"

# Each chosen program with what it checks.
const PROGRAMS_WITH_TYPES = [
    "the example" => EXAMPLE,
    "the methods of a shared name" => STATE * """
        function size(value::Int)
            return value
        end
        function size(value::Bool)
            return value
        end
        function size(value::State)
            return State(value.speed, size(value.position))
        end
        function f()
            return size(size(State(size(1), 2)).speed) < 3
        end
        """,
    "default values" => """
        function f(a::Int, b::Int = a + 1, c::Int = b * 2)
            return a + b + c
        end
        function g()
            return f(1) + f(1, 2) + f(1, 2, 3)
        end
        """,
    "keywords" => """
        function draw(text::String; color::Int = 0, size::Int = color + 12)
            return size
        end
        function g()
            return draw("a") + draw("a"; size = 1) + draw("a"; color = 1, size = 2) + draw("a"; size = 2, color = 1)
        end
        """,
    "branches that never run" => ROUND_SHAPES * """
        function dead_if(x::Box)
            if x isa Circle
                return x.color
            end
            return "text"
        end
        function dead_else(x::Box)
            if x isa Shape
                return 1
            else
                return "text"
            end
        end
        function dead_rest(x::Union{Box,Circle})
            if x isa Box
                return x.size
            elseif x isa Circle
                return x.color
            end
            return "text"
        end
        function dead_guard(x::Box)
            x isa Box || return "text"
            return x.size
        end
        function dead_and(x::Box)
            return x isa Circle && x.color > 1
        end
        function dead_or(x::Box)
            return !(x isa Circle) || x.color > 1
        end
        function dead_while(x::Box)
            while x isa Circle
                y = x.color
                for z in 1:y
                    x.color == z && return "text"
                end
            end
            return x.size
        end
        function dead_nothing(x::Box)
            y = x
            y === nothing && return y.size + 1
            return nothing !== y
        end
        function dead_abstract(x::Round)
            x isa Union{Box,Int} && return "text"
            return x isa Circle
        end
        function dead_variables(x::Box)
            if x isa Circle
                y = x.color
                z = "text"
            else
                z = x.size
                y = z
            end
            return y + z
        end
        function grows_in_loop(x::Box)
            y = nothing
            sum = 0
            for number in 1:3
                if y isa Box
                    z = y.size
                    sum = sum + z
                end
                w = sum
                y = x
                sum = w + 1
            end
            return sum
        end
        function narrows_to_member(x::Union{Int,Shape})
            x isa Union{Int,Box} || return 0
            x isa Int && return x
            return x.size
        end
        function grows_in_chain(x::Box)
            a = nothing
            b = nothing
            c = nothing
            d = nothing
            e = nothing
            f = nothing
            for number in 1:9
                a = b
                b = c
                c = d
                d = e
                e = f
                f = x
            end
            a === nothing && return 0
            return a.size
        end
        """,
    "a variable without a name in a later pass" => ROUND_SHAPES * """
        function grows_before_index(x::Box)
            y = nothing
            sum = 0
            for number in 1:3
                if y isa Box
                    sum = sum + [y.size, 2][end]
                end
                y = x
            end
            whole = 1
            text = "text"
            real = 2.5
            return string(sum, whole, text, real)
        end
        function grows_in_closure(x::Box)
            add = function (first::Int)
                y = nothing
                sum = first
                for number in 1:3
                    if y isa Box
                        sum = sum + [y.size, 2][end]
                    end
                    y = x
                end
                whole = 1
                text = "text"
                return string(sum, whole, text)
            end
            return add(1)
        end
        """,
    "blocks of a `try` that never run" => ROUND_SHAPES * """
        function dead_try(x::Box)
            if x isa Circle
                try
                    y = x.color
                    throw(ErrorException(string(y)))
                catch exception
                    z = x.color
                    return exception
                finally
                    z = x.color + 1
                end
            end
            y = 1
            z = "text"
            return y
        end
        function dead_throw(x::Box)
            if x isa Box
                return x.size
            else
                throw(ErrorException(x.color))
            end
        end
        function dead_in_try(x::Box)
            y = 0
            try
                if x isa Circle
                    throw(ErrorException(x.color))
                end
                y = x.size
            catch exception
                exception isa ErrorException || rethrow()
                x isa Box || throw(x.color)
                y = 1
            finally
                x isa Box || error(x.color)
            end
            return y
        end
        function dead_after_try(x::Box)
            try
                x isa Box && return x.size
            catch exception
                x isa Shape && return 0
            end
            return "text"
        end
        function dead_catch(x::Box)
            exception = nothing
            if x isa Circle
                try
                    y = x.color
                catch exception
                end
            end
            return exception
        end
        """,
    "arrays, texts and numbers" => """
        const LIBC = "libc.so.6"
        const SIZES = 3
        const NAME = "a name"
        mutable struct Tree
            name::String
            children::Vector{Tree}
        end
        function make_tree()
            return Tree(NAME, [Tree("", Tree[])])
        end
        function get_children()
            return make_tree().children
        end
        function get_child(index::Int)
            return get_children()[index]
        end
        function get_byte()
            return codeunit(get_child(SIZES).name, 1) << 2
        end
        function find_lists()
            lists = [[UInt32(1)], UInt32[]]
            for list in lists
                for number in copy(list)
                    push!(list, div(number, UInt32(2)))
                end
            end
            return lists
        end
        function take(numbers::Vector{Bool})
            return pop!(numbers) && length(numbers) >= ncodeunits(NAME) || !(NAME == "b")
        end
        function join(bytes::Vector{UInt8})
            return String(copy(bytes))
        end
        function get_address()
            return ccall((:malloc, LIBC), Ptr{UInt8}, (Int,), 3)
        end
        function get_number()
            return xor(UInt64(Int32(5)), UInt64(get_address()))
        end
        """,
    "two methods that call each other" => "function f(x::Int)\n if x < 2\n return 1\n end\n return x * g(x - 1)\nend\nfunction g(x::Int)::Int\n return f(x)\nend"]

make_program(text) = ask_about(text)
load_in_julia(program; change = identity) = define_in_julia(sort_definitions(program.text); change)
check_program(program) = Dict(slot => (; errors = [(; line, message) for (other, line, message) in find_errors(program) if other == slot]) for slot in get_slots(program))

"The definitions of a program in an order that Julia can run: each type stands before the definitions that name it."
function sort_definitions(text)
    definitions = ask_compiler("definitions", [text])
    find_type_name(definition) = (found = match(r"^(?:(?:mutable )?struct|abstract type) (\w+)"m, definition); found === nothing ? nothing : found[1])
    types = Dict(find_type_name(definition) => definition for definition in definitions)
    sorted = Set{String}()
    result = String[]
    function add_definition!(definition)
        definition in sorted && return
        push!(sorted, definition)
        foreach(word -> haskey(types, word.match) && add_definition!(types[word.match]), eachmatch(r"\w+", definition))
        push!(result, definition)
    end
    foreach(add_definition!, definitions)
    return join(result, "\n\n")
end

"The name of a type of Julia in the language, for the results of the functions. Julia finds the union `Union{Missing,Bool}` for `value == 0` with a value of an open type."
function describe_type(type)
    type === Int && return "Int"
    type isa Union && return describe_union(type)
    type <: Vector && return "Vector{$(describe_type(eltype(type)))}"
    type === Ptr{UInt8} && return "Ptr{UInt8}"
    type isa DataType && type <: Tuple && return "Tuple{$(join(map(describe_type, fieldtypes(type)), ","))}"
    # `Typeof {wrap}` is the text of the compiler for the type of the function `wrap`.
    type isa DataType && type <: Function && isdefined(type, :instance) && return "Typeof {$(nameof(type.instance))}"
    return string(nameof(type))
end

"The type above the types of a union, without `Nothing`, as `typejoin` gives it."
join_union(type) = typejoin(filter(!=(Nothing), Base.uniontypes(type))...)

"Julia finds the union of the types of two values, and the compiler finds the type above them. `Nothing` stays beside it."
function describe_union(type)
    joined = describe_type(join_union(type))
    return Nothing <: type && joined != "Any" ? "Union{Nothing,$joined}" : joined
end

"The slots of the functions that the text of a program defines."
list_functions(program) = filter(endswith(')'), ask_compiler("slots", [program.text]))

"""
The result type that the compiler finds for each function of a program, by slot. The compiler says `nothing` for a function without a value and `Nothing` for one that gives the value `nothing`,
and Julia has one type for both.
"""
find_result_types(program) = Dict(slot => (type = ask_program(program, "results", slot); type == "nothing" ? "Nothing" : type) for slot in list_functions(program))

"""
The definition of a method that has one result type for all its calls in Julia too: Julia finds it from the types that the arguments declare, and not from those of a call. The language
finds the type of a method without type parameters in this way.
"""
function give_one_type(definition)
    Meta.isexpr(definition, :function) && !Meta.isexpr(definition.args[1], :where) || return definition
    head, body = definition.args
    return :(Base.@constprop :none Base.@nospecializeinfer $(Expr(:function, head, Expr(:block, :(@nospecialize), body.args...))))
end

"The definition of a method that gives `nothing` behind its last statement. In the language, a block of lines gives a value only with a `return`, and in Julia also with its last assignment."
function end_with_nothing(definition)
    Meta.isexpr(definition, :function, 2) || return definition
    head, body = definition.args
    return Expr(:function, head, Expr(:block, body.args..., nothing))
end

"""
The definition of a method whose callers know only the type above the types of its values, as in the language, where Julia gives them the union of these types. `joined_types` has this type for
each name of such a method.
"""
function hide_union(definition, joined_types)
    Meta.isexpr(definition, :function, 2) && Meta.isexpr(definition.args[1], :call) || return definition
    head, body = definition.args
    haskey(joined_types, head.args[1]) || return definition
    return Expr(:function, head, Expr(:block, :(return Base.inferencebarrier($(Expr(:->, Expr(:tuple), body))())::$(joined_types[head.args[1]]))))
end

"The type above the types of its values for each method whose result is a union of them in Julia, by the name of the method."
function find_joined_types(program)
    unions = filter(((_, type),) -> type isa Union && count(!=(Nothing), Base.uniontypes(type)) > 1, find_julia_types(program))
    return Dict(Symbol(first(split(slot, '('))) => Nothing <: type ? Union{Nothing,join_union(type)} : join_union(type) for (slot, type) in unions)
end

"The result type that Julia finds for each function of a program, by slot. A function that never ends has none. `change` changes each definition first."
find_julia_result_types(program; change = identity) =
    Dict(slot => type === Union{} ? "no result" : describe_type(type) for (slot, type) in find_julia_types(program; change))

function find_julia_types(program; change = identity)
    julia_module = load_in_julia(program; change = change ∘ end_with_nothing)
    return Base.invokelatest(() -> Dict(slot => find_julia_result_type(julia_module, slot) for slot in list_functions(program)))
end

function find_julia_result_type(julia_module, slot)
    name, types... = (Core.eval(julia_module, part) for part in Meta.parse(slot).args)
    # A method for fewer types can take a part of these calls, and Julia then gives a type for each of the two.
    methods_of_calls = methods(name, Tuple{types...})
    return Base.return_types(name, Tuple{types...})[findfirst(==(which(name, Tuple{types...})), collect(methods_of_calls))]
end

"""
Make `count` random changes of the example. For each program that the compiler accepts, Julia must find the same types. For an operation with a value of an open type,
such as `wrap == 0`, Julia finds a wider type, because it counts `missing` and the methods of others. For a call such as `wrap(1)` of a method with an open argument, Julia finds the
type for an `Int`, and the compiler has one type for all calls of `wrap`. A method with values of two types gives its callers the type above both, and Julia gives them the
union. So `Any` in place of a type of Julia is right only when Julia finds `Any` too with one type for each method, and with the type above in place of each union.
"""
function compare_random_types(random, count)
    tokens = split_tokens(EXAMPLE)
    texts = [mutate(random, tokens) for _ in 1:count]
    accepted = different = 0
    for (text, answer) in zip(texts, ask_compiler("trees", texts))
        startswith(answer, 'e') && continue
        program = ask_about(text)
        isempty(find_errors(program)) || continue
        accepted += 1
        types, julia_types = find_result_types(program), find_julia_result_types(program)
        wider_types = any(contains(r"\bAny\b"), keys(types)) ? ["no result", "Any"] : ["no result"]
        others = filter(slot -> !(julia_types[slot] in (types[slot], wider_types...)), collect(keys(types)))
        isempty(others) && continue
        if all(slot -> types[slot] == "Any", others)
            joined_types = find_joined_types(program)
            single_types = find_julia_result_types(program; change = definition -> give_one_type(hide_union(definition, joined_types)))
            all(slot -> single_types[slot] == "Any", others) && continue
        end
        different += 1
        println("Julia finds other types for the program:\n$text\nthe compiler: $types\nJulia: $julia_types\n")
    end
    return (; accepted, different)
end

function compare_chosen_types()
    for (name, text) in PROGRAMS_WITH_TYPES
        program = make_program(text)
        @test (name, find_result_types(program)) == (name, find_julia_result_types(program))
    end
    compare_ambiguous_calls()
    compare_requests()
    compare_joined_types()
end

const JOINED_TYPES_TEXT = """
    abstract type Shape end
    abstract type Round <: Shape end
    struct Circle <: Round
        size::Int
    end
    struct Ring <: Round
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    abstract type Holder{T} end
    struct Box{T} <: Holder{T}
        content::T
    end
    struct Crate{T} <: Holder{T}
        content::T
    end
    struct Two{A,B}
        first::A
        second::B
    end
    struct Note
    end
    """

"Types of values and types above them. Two addresses are not here: their type is `Ptr` in Julia, which is no type of the language."
const JOINED_TYPES = ["Int", "Float64", "Float32", "UInt8", "Int8", "Bool", "String", "Char", "Symbol", "Nothing", "Missing", "Circle", "Ring", "Square", "Note", "Shape", "Real", "Any",
                      "Box{Int}", "Box{String}", "Crate{Int}", "Crate{Bool}", "Two{Int,String}", "Two{Bool,String}", "Two{Int,Bool}", "Vector{Int}", "Vector{String}", "Matrix{Int}", "Vector",
                      "Tuple{Int,Int}", "Tuple{Float64,Int}", "Tuple{Int}", "Tuple{String,Int}", "Tuple{}", "Tuple{Int,Int,String}", "Union{Nothing,Int}", "Union{Int,String}", "Union{Circle,Square}"]

"The type above two types, as the language has it: that of `typejoin`, with `Nothing` beside it, and part by part for two tuples with one count of parts."
function join_in_julia(a, b)
    a <: b && return b
    b <: a && return a
    (a === Nothing || b === Nothing) && return Union{a,b}
    first, second = Base.typesplit(a, Nothing), Base.typesplit(b, Nothing)
    (first, second) == (a, b) || return Union{Nothing,join_in_julia(first, second)}
    if a <: Tuple && b <: Tuple && !Base.isvatuple(a) && !Base.isvatuple(b) && length(a.parameters) == length(b.parameters)
        return Tuple{map(join_in_julia, a.parameters, b.parameters)...}
    end
    return typejoin(a, b)
end

"A variable, a result, an `if` and a loop with values of each two types, and of some groups of three types, have the type of `typejoin`."
function compare_joined_types()
    random = MersenneTwister(1)
    groups = [[[a, b] for a in JOINED_TYPES for b in JOINED_TYPES if a != b]; [rand(random, JOINED_TYPES, 3) for _ in 1:400]]
    julia = Module()
    Core.eval(julia, Meta.parseall(JOINED_TYPES_TEXT))
    for part in Iterators.partition(enumerate(groups), 400)
        text = JOINED_TYPES_TEXT
        for (index, types) in part
            arguments = join(("x$place::$type" for (place, type) in enumerate(types)), ", ")
            last = length(types)
            text *= "function variable_$index($arguments, count::Int)\n    x = x1\n    if count > 1\n        x = x2\n    end\n    if count > 2\n        x = x$last\n    end\n    return x\nend\n" *
                    "function result_$index($arguments, count::Int)\n    count > 1 && return x1\n    count > 2 && return x2\n    return x$last\nend\n" *
                    "function path_$index($arguments, count::Int)\n    return count > 1 ? x1 : count > 2 ? x2 : x$last\nend\n" *
                    "function loop_$index($arguments, count::Int)\n    x = x1\n    for pass in 1:count\n        x = pass == 1 ? x2 : x$last\n    end\n    return x\nend\n"
        end
        program = ask_about(text)
        @test find_errors(program) == []
        found = find_result_types(program)
        wrong = []
        for (index, types) in part
            # The `if` in the loop joins the second and the third type first. Only a type that is no type of a value can depend on the order.
            values = Core.eval.(Ref(julia), Meta.parse.(types))
            orders = [foldl(join_in_julia, values), foldl(join_in_julia, [values[2:end]; values[1]])]
            for name in ("variable", "result", "path", "loop")
                type = found["$(name)_$index($(join(types, ", ")), Int)"]
                any(==(Core.eval(julia, Meta.parse(type))), orders) || push!(wrong, (name, types, type, orders))
            end
        end
        @test wrong == []
    end
end

"A method that takes each value is an error for an array when Julia finds the call ambiguous."
function compare_ambiguous_calls()
    any_index = "function Base.getindex(items, color::Color)\n return 1\nend\n"
    own_index = "function Base.getindex(items::Vector{Int}, color::Color)\n return 2\nend\n"
    union_index = "function Base.getindex(items::Union{Color,Vector{Int}}, color::Color)\n return 3\nend\n"
    each_push = "function Base.push!(items, color::Color)\n return 4\nend\n"
    each_union = "function Base.push!(items::Union{Color,Vector{Int}}, color::Color)\n return 9\nend\n"
    own_push = "function Base.push!(items::Vector{Int}, color::Color)\n return 5\nend\n"
    each_place = "function Base.setindex!(items::Vector{Int}, color::Color, place)\n return 6\nend\n"
    whole_place = "function Base.setindex!(items::Vector{Int}, color::Color, place::Int)\n return 7\nend\n"
    any_value = "function Base.setindex!(items, value, color::Color)\n return 8\nend\n"
    for (methods, statement) in ((any_index, "v[c]"), (any_index * own_index, "v[c]"), (own_index, "v[c]"), (union_index, "v[c]"), (union_index, "c[c]"), (union_index, "a[c]"),
                                 (each_union, "push!(v, c)"), (each_union, "push!(a, c)"),
                                 (any_index, "a[c]"), (any_index, "c[c]"), (each_push, "push!(v, c)"), (each_push * own_push, "push!(v, c)"), (each_push, "push!(a, c)"), (each_push, "push!(c, c)"),
                                 (each_place, "v[1] = c"), (each_place, "v[c] = c"), (each_place, "v[a] = c"), (whole_place, "v[1] = c"), (any_value, "v[c] = 1"), (any_value, "c[c] = 1"))
        body = startswith(statement, r"push|.* = ") ? statement * "\n return 1" : "return " * statement
        text = "struct Color\n red::Int\nend\n" * methods * "function f(v::Vector{Int}, c::Color, a::Any)\n $body\nend\n"
        program = make_program(text)
        errors = [(error.line, error.message) for error in check_program(program)["f(Vector{Int}, Color, Any)"].errors]
        julia = load_in_julia(program)
        is_ambiguous = Base.invokelatest() do
            try
                julia.f([1], julia.Color(1), statement == "v[a] = c" ? 1 : [1])
                false
            catch exception
                exception isa MethodError && occursin("is ambiguous", sprint(showerror, exception)) || rethrow()
            end
        end
        @test (methods, statement, [(line, occursin(r" ambiguous for an array, because | none of them accepts fewer types", message)) for (line, message) in errors]) ==
              (methods, statement, is_ambiguous ? [(2, true)] : [])
    end
end

"The name of a type of Julia in the language, for the variables of a request, which can be tuples."
function get_language_name(type)
    type === Int && return "Int"
    type <: Vector && return "Vector{$(get_language_name(eltype(type)))}"
    type <: Tuple && return "Tuple{$(join(map(get_language_name, fieldtypes(type)), ","))}"
    type <: NamedTuple && return string("NamedTuple{", map(name -> ":$name,", fieldnames(type))..., get_language_name(Tuple{fieldtypes(type)...}), "}")
    return string(nameof(type))
end

"""
Run a request as a function in stock Julia, with the variables of the instance as its arguments. Return the type of its value, and the type of
each variable at its end. `new_names` are the other variables that the request gives back: a `try` block has its own scope, so they are local to
the function.
"""
function run_request_in_julia(program_module, code, values, new_names)
    names = join(first.(values), ", ")
    declaration = isempty(new_names) ? "" : "local " * join(new_names, ", ")
    definition = "function request(locals, $names)\n$declaration\ntry\nreturn begin\n$code\nend\nfinally\nlocals[] = Base.@locals\nend\nend"
    Core.eval(program_module, Meta.parse(definition))
    locals = Ref{Any}()
    value = call_in_julia(program_module, :request, locals, last.(values)...)
    return get_language_name(typeof(value)), Dict(string(name) => get_language_name(typeof(variable)) for (name, variable) in locals[] if name != :locals)
end

"The types of the value and of the variables of each request are those of stock Julia. A request that ends with a loop or an `if` has no value in the language."
function compare_requests()
    ask_about(REQUEST_PROGRAM)
    program_module = define_in_julia(REQUEST_PROGRAM)
    for code in REQUEST_CODES
        value, results... = ask_compiler("requests", [Compiler.make_request_text(first.(REQUEST_VARIABLES), last.(REQUEST_VARIABLES), code)])
        types = Dict(Pair(split(result, ' ')...) for result in results)
        values = ["table" => call_in_julia(program_module, :make_table, 3), "total" => 6, "point" => call_in_julia(program_module, :Point, 1, 2)]
        julia_value, julia_types = run_request_in_julia(program_module, code, values, setdiff(keys(types), first.(values)))
        # The type `NamedTuple` is above the type of each tuple with names.
        is_open = value == "NamedTuple" && startswith(julia_value, "NamedTuple{")
        value == "" || @test (code, value) == (code, is_open ? value : julia_value)
        @test (code, types) == (code, filter(((name, _),) -> haskey(types, name), julia_types))
    end
end
