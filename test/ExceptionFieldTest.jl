# The fields `i` of a `BoundsError` and `args` of an `InexactError` and of a `MethodError`, which are tuples in Julia. Each fault goes to a `catch`, and the test compares
# the print of its fields with stock Julia. The program has each way in which a call finds no method: a selection, an operation, a change of a value, the call of a
# value, a count of values, and a stop in an exact code. The last test compares the reason of the end of a run after a first and after a second throw.

load_helpers("LanguageRun", "LanguageText")

const EXCEPTION_FIELDS = TEXT_FUNCTIONS * """
    struct Shown <: Exception
        value::Any
    end
    struct Item
        size::Int8
        name::String
    end
    mutable struct Box
        size::Int
        maybe::Union{Nothing,Int}
        items::Vector{Int}
    end
    # Its value has more words than the registers for a result.
    struct Wide
        a::Int
        b::Int
        c::Int
        d::Int
        e::String
        f::Float64
    end
    struct Adder
        size::Int
    end
    function (adder::Adder)(value::Int)
        return adder.size + value
    end
    function hide(value)
        return value
    end
    function draw(value::Int, name::String)
        return value
    end
    function draw(value::String, name::String)
        return 2
    end
    function draw(value::Bool, size::Int)
        return size
    end
    function widen(value::Int)
        return Wide(value, 2, 3, 4, "e", 1.5)
    end
    function widen(value::String)
        return Wide(1, 2, 3, 4, value, 1.5)
    end
    function show_twice!(value::Int)
        push!([1], value)
        return nothing
    end
    function show_twice!(value::Bool)
        return nothing
    end
    function meet(a::Int, b)
        return 1
    end
    function meet(a, b::Int)
        return 2
    end
    function add_one(value::Int)
        return value + 1
    end

    function split_pair(values::T) where {T}
        first, second = values
        return second
    end
    function split_tuple(values::Tuple)
        first, second = values
        return second
    end
    # A call without a value gives nothing to `take`.
    function add_item!(items::Vector{Int8}, value)
        push!(items, value)
        return items
    end
    function add_item!(items::Vector{Int}, value)
        push!(items, value)
        return items
    end
    function set_item!(items, value)
        items[1] = value
        return items
    end
    function set_place!(items::Vector{Int}, place::Int)
        items[place] = 1
        return items
    end
    function set_size!(box::Box, value)
        box.size = value
        return box
    end
    function set_maybe!(box::Box, value)
        box.maybe = value
        return box.maybe
    end
    function push_open!(items, value)
        push!(items, value)
        return items
    end

    # The fields of an exception, without the name of the called function.
    function list_fields(exception)
        if exception isa BoundsError
            return (exception.a, exception.i)
        elseif exception isa InexactError
            return (exception.func, exception.args)
        elseif exception isa MethodError
            return exception.args
        end
        return exception
    end
    function take(body)
        try
            return body()
        catch exception
            return list_fields(exception)
        end
    end

    function fail_index(text::String)
        items = [5, 2, 3]
        pair = (1, text)
        steps = hide((1, 2, text))
        names = (a = 1, b = text)
        place = ncodeunits(text) + 9
        throw(Shown((take(() -> items[place]), take(() -> items[-1]), take(() -> set_place!(items, place)), take(() -> pair[place]), take(() -> steps[place]), take(() -> names[place]),
            take(() -> text[place]), take(() -> codeunit(text, place)), take(() -> hide(items)[place]), take(() -> hide(text)[place]), take(() -> hide(items)[UInt8(9)]),
            take(() -> items[UInt8(9)]), take(() -> pair[UInt8(5)]), take(() -> split_pair([7])), take(() -> split_tuple((7,))))))
    end
    function fail_number(text::String)
        count = ncodeunits(text) + 300
        large = UInt64(9223372036854775807) * UInt64(2) - UInt64(count)
        found = Any[(take(() -> Int8(count)), take(() -> UInt64(-count)), take(() -> Int(count + 0.5)), take(() -> UInt8(300.5f0)), take(() -> Int8(UInt32(count))),
                take(() -> UInt8(Char(count))), take(() -> Int(large))),
            (take(() -> Int8(UInt8(255))), take(() -> UInt16(Int32(-count))), take(() -> Item(count, text)), take(() -> add_item!(Int8[], count)),
                take(() -> Int32(1.0e30)), take(() -> Char(-count)), take(() -> UInt32(Int16(-5))))]
        for value in Any[count, -count, 2.5, 300.5f0, UInt32(count), large, Int16(-7), Int8(-1), UInt8(255), true]
            push!(found, (take(() -> Int8(hide(value))), take(() -> UInt64(hide(value))), take(() -> UInt8(hide(value))), take(() -> Int(hide(value))),
                take(() -> Item(hide(value), text).size), take(() -> add_item!(Int8[], hide(value)))))
        end
        throw(Shown(found))
    end
    function fail_selection(text::String)
        found = Any[]
        for value in Any[text, 'c', nothing, 2.5, (1, text), [1], Item(1, text)]
            push!(found, (take(() -> draw(hide(value), 1)), take(() -> draw(1, hide(value))), take(() -> widen(hide(value)).a), take(() -> show_twice!(hide(value))),
                take(() -> hide(add_one)(hide(value))), take(() -> hide(value)(1, text)), take(() -> hide(value)()), take(() -> Adder(1)(hide(value))),
                take(() -> hide(Adder(1))(hide(value), 2)), take(() -> hide(add_one)(1, value)), take(() -> hide(draw)(value, value))))
        end
        push!(found, take(() -> meet(hide(1), hide(2))))
        throw(Shown(found))
    end
    function fail_operation(text::String)
        box = Box(1, 2, [1])
        found = Any[]
        for value in Any[text, :b, nothing, Item(1, text)]
            push!(found, (take(() -> hide(value) + 1), take(() -> 1 - hide(value)), take(() -> hide(value) > 1), take(() -> hide(value) >= 1), take(() -> hide(value) < 1),
                take(() -> hide(value) <= 1), take(() -> -hide(value)), take(() -> !hide(value)), take(() -> hide(value) / 2.5), take(() -> 1 & hide(value)),
                take(() -> isless(hide(value), 1)), take(() -> pop!(hide(value))), take(() -> push_open!(hide(value), 1)), take(() -> copy(hide(value))), take(() -> sqrt(hide(value))),
                take(() -> set_item!(hide(value), 2)), take(() -> rem(hide(value), 2)), take(() -> Int(hide(value))), take(() -> Float32(hide(value))),
                take(() -> set_size!(box, hide(value))), take(() -> set_maybe!(box, hide(value))), take(() -> add_item!(box.items, hide(value))), take(() -> set_item!(box.items, hide(value))),
                take(() -> Box(hide(value), 1, [1])), take(() -> Int[hide(value)])))
        end
        for value in Any[:b, nothing, Item(1, text)]
            push!(found, (take(() -> length(hide(value))), take(() -> hide(value)[1]), take(() -> hide(-)(value, 1, 2)), take(() -> hide(-)(value, value)), take(() -> ncodeunits(hide(value)))))
        end
        throw(Shown(found))
    end

    # The code of these methods is exact, so it stops where its types are wrong.
    function compare(a::T, b::S) where {T,S}
        return (take(() -> a > b), take(() -> a <= b), take(() -> a + b), take(() -> -a))
    end
    function place_size(value::T, box::Box) where {T}
        box.size = value
        return box
    end
    function place_maybe(value::T, box::Box) where {T}
        box.maybe = value
        return box.maybe
    end
    function place_item(value::T, box::Box) where {T}
        box.items[1] = value
        return box
    end
    function place_last(value::T, box::Box) where {T}
        push!(box.items, value)
        return box
    end
    function place(value::T, box::Box) where {T}
        return (take(() -> place_size(value, box)), take(() -> place_maybe(value, box)), take(() -> place_last(value, box)), take(() -> place_item(value, box)),
            take(() -> Item(1, value)), take(() -> Item(value, "a")), take(() -> draw(value, 1)), take(() -> value(1)), take(() -> add_one(value)))
    end
    function give(value::T)::Int where {T}
        return value
    end
    function fail_exact(text::String)
        box = Box(1, 2, [1])
        throw(Shown((compare(text, 1), compare(nothing, 2), compare(Item(1, text), text), place(text, box), place(nothing, box), place(Item(1, text), box),
            take(() -> give(text)), take(() -> give(nothing)))))
    end

    # A program makes, changes and throws these values too.
    function fail_made(text::String)
        exception = BoundsError([1, 2], (5,))
        other = take(() -> throw(BoundsError(text, 7)))
        items = Any[1]
        try
            draw(hide(items), 1)
        catch caught
            caught isa MethodError && push!(caught.args[1], text)
        end
        throw(Shown((exception, exception.i, other, items, (hide(exception).i..., 6), BoundsError(text, text))))
    end
    function run_again(text::String)::String
        place = ncodeunits(text) + 9
        try
            return string([1, 2][place])
        catch exception
            throw(BoundsError(exception.a, exception.i))
        end
    end
    function run_number_again(text::String)::String
        try
            return string(Int8(ncodeunits(text) - 200))
        catch exception
            throw(exception)
        end
    end
    function run_small_number_again(text::String)::String
        try
            return string(UInt8(Int16(-7)))
        catch exception
            throw(exception)
        end
    end
    function run_tuple(text::String)::String
        throw((1, (text, 2.5)))
    end
    function run_empty(text::String)::String
        throw(())
    end
    function run_named(text::String)::String
        throw((a = 1, b = [text]))
    end
    """

make_exception_calls(program::String) = [String(m.captures[1]) => argument for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, program) for argument in ("", "abc")]

@testset "the fields of the exceptions that hold a tuple" begin
    @testset "copy limit $copy_limit" for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(EXCEPTION_FIELDS, make_exception_calls(EXCEPTION_FIELDS); copy_limit) == []
    end
    withenv("GIULIA_SEARCH_EACH" => "1") do
        @test find_differences(EXCEPTION_FIELDS, make_exception_calls(EXCEPTION_FIELDS)) == []
    end
end

# Expressions whose faults have reasons of their own. An `UndefRefError` is not among them: it has no fields, so its reason after a second throw does not say what was read.
const FAULT_EXPRESSIONS = [
    "type" => "hide(text)::Symbol", "union" => "hide(text)::Union{Nothing,Int}", "tuple" => "hide((1, text))::Tuple{Int,Symbol}", "struct" => "hide(text)::Item",
    "any_struct" => "hide(text)::Union{Item,Holder{Int}}", "parameter" => "read_same(1, text)", "holder" => "read_as(Holder(1), text)", "vector" => "hide(text)::Vector{Any}",
    "abstract" => "hide(text)::Number", "condition" => "choose(text)", "wrong_type" => "hide(Int)::Symbol", "field" => "getfield(hide(Item(1)), Symbol(text))",
    "type_field" => "getfield(hide(Holder(1)), Symbol(text))", "index" => "[1, 2][ncodeunits(text)]", "text_index" => "text[9]", "tuple_index" => "hide((1, 2))[ncodeunits(text)]",
    "field_number" => "getfield(hide(Item(1)), ncodeunits(text))", "letter" => "\"é\"[ncodeunits(text) - 1]", "division" => "7 ÷ (ncodeunits(text) - 3)", "number" => "Int8(ncodeunits(text) + 200)",
    "byte" => "UInt8(ncodeunits(text) - 200)", "float" => "Int(ncodeunits(text) + 0.5)", "single" => "Int(Float32(ncodeunits(text) + 0.5))", "root" => "sqrt(0.5 - ncodeunits(text))",
    "single_root" => "sqrt(Float32(0.5 - ncodeunits(text)))", "exponent" => "2^(-ncodeunits(text))", "empty" => "pop!(Int[])", "symbol" => "Symbol(string(text, '\\x00'))",
    "step" => "count_steps(ncodeunits(text) - 3)", "count" => "length(Vector{Int}(undef, -ncodeunits(text)))", "parse" => "parse(Int, text)", "large" => "parse(Int, \"99999999999999999999\")",
    "code_point" => "Char(UInt32(ncodeunits(text)) << 24)", "method" => "draw(hide(1.5), text)", "error" => "stop_with(text)",
    "own" => "throw_item(ncodeunits(text))", "variable" => "read_on_a_path(text)", "name" => "getfield(hide(Item(1)), hide(2.5))", "task" => "fetch(@async hide(text)::Symbol)",
    "made" => "read_as(wrap(hide(wrap(hide(text)))), text)", "own_type_error" => "throw_type_error(text)"]

const FAULT_AGAIN = """
    struct Item
        size::Int
    end
    struct Holder{T}
        value::T
    end
    @noinline function hide(value)
        return value
    end
    function draw(value::Int, text::String)
        return value
    end
    function draw(value::String, text::String)
        return 2
    end
    function read_on_a_path(text::String)
        if ncodeunits(text) > 100
            found = text
        end
        return found
    end
    @noinline function read_same(first::T, value) where {T}
        return hide(value)::T
    end
    @noinline function read_as(first::T, value) where {T}
        return hide(value)::T
    end
    @noinline function wrap(value::T) where {T}
        return Holder{T}(value)
    end
    @noinline function choose(value)
        if hide(value)
            return 1
        end
        return 2
    end
    @noinline function count_steps(step::Int)::Int
        count = 0
        for number in 1:step:5
            count = count + 1
        end
        return count
    end
    @noinline function stop_with(text::String)::Int
        error(text)
    end
    @noinline function throw_item(size::Int)::Int
        throw(Item(size))
    end
    @noinline function throw_type_error(value)::Int
        throw(TypeError(:typeassert, "", Int, value))
    end
    """ * join("""
    function run_$name(text::String)::String
        return string($expression)
    end
    function run_$(name)_finally(text::String)::String
        items = Int[]
        try
            return string($expression)
        finally
            push!(items, 1)
        end
    end
    function run_$(name)_catch(text::String)::String
        try
            return string($expression)
        catch exception
            throw(exception)
        end
    end
    function run_$(name)_rethrow(text::String)::String
        try
            return string($expression)
        catch
            rethrow()
        end
    end
    """ for (name, expression) in FAULT_EXPRESSIONS)

@testset "a run ends with the reason of its first throw, also when a `finally` or a `catch` throws the exception again" begin
    @test find_errors(ask_about(FAULT_AGAIN)) == []
    program = compile_program(FAULT_AGAIN)
    ways = ("", "_finally", "_catch", "_rethrow")
    calls = ["run_$name$way" => "abc" for (name, _) in FAULT_EXPRESSIONS for way in ways]
    reasons = Dict(first(call) => result.text for (call, result) in zip(calls, run_calls(program, calls)))
    list_reasons(name) = [reasons["run_$name$way"] for way in ways]
    @test [name => list_reasons(name) for (name, _) in FAULT_EXPRESSIONS if !allequal(list_reasons(name)) || reasons["run_$name"] == ""] == []
    describe_type_fault(found, needed) = "the value has the type $found, and its place needs a value of the type $needed"
    @test reasons["run_type_finally"] == reasons["run_task"] == describe_type_fault("String", "Symbol")
    @test reasons["run_union_finally"] == describe_type_fault("String", "Union{Nothing, Int64}")
    @test reasons["run_tuple_catch"] == describe_type_fault("Tuple{Int64, String}", "Tuple{Int64, Symbol}")
    @test reasons["run_made_rethrow"] == describe_type_fault("String", "Holder{Holder{String}}")
    @test reasons["run_own_type_error"] == describe_type_fault("String", "Int64")
    @test reasons["run_condition_rethrow"] == "non-boolean (String) used in boolean context"
end
