# Tuples whose count of parts only the run knows: the types `Tuple` and `Tuple{Int,Vararg{String}}`, their reads and loops, and `(steps..., step)`. Each run is
# compared with stock Julia. A run that throws `Shown` compares the whole print of its values.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const OPEN_TUPLES = TEXT_FUNCTIONS * """
    struct Shown <: Exception
        value::Any
    end
    struct Point
        x::Int
        y::Int
    end
    struct Steps
        numbers::Tuple{Vararg{Int}}
        parts::Tuple
        named::Tuple{String,Vararg{Int}}
        maybe::Union{Nothing,Tuple{Vararg{String}}}
    end
    mutable struct Path
        steps::Tuple
        numbers::Tuple{Vararg{Int}}
    end
    # The same value, for a caller that does not know its type.
    function hide(value)
        return value
    end
    function count_up(count::Int)
        steps = ()
        for index in 1:count
            steps = (steps..., index)
        end
        return steps
    end
    function nest(count::Int, value)::Tuple
        steps = (value,)
        for index in 1:count
            steps = (steps, index)
        end
        return steps
    end
    function pick(steps::Tuple)
        return length(steps)
    end
    function pick(options::NamedTuple)
        return "names"
    end
    function pick(value::Int)
        return value + 0.5
    end
    function pick(value)
        return "another value"
    end
    function take(steps::Tuple{Vararg{Int}})::Tuple
        return steps
    end
    function take_equal(steps::NTuple{N,Int}) where {N}
        return length(steps)
    end
    # A call can have a value whose type only the run knows beside a tuple whose parts the compiler knows.
    function weigh(first::Tuple, second::Tuple)
        return 100 * length(first) + length(second)
    end
    function weigh(first::Int, second::Union{Nothing,Tuple})
        return first + 0.5
    end
    function weigh(first::Int, second::NamedTuple)
        return "names"
    end
    function weigh(first::Any, second::Any, third::Tuple)
        return length(third)
    end
    function fail_mixed(text::String)
        number = hide(ncodeunits(text))
        known = (ncodeunits(text), text)
        throw(Shown((weigh(count_up(2), known), weigh(known, count_up(3)), weigh(take((1, 2)), (text,)), weigh(hide((text,)), ()), weigh(count_up(1), hide(known)), weigh(number, known),
            weigh(number, ()), weigh(number, nothing), weigh(number, (a = text,)), weigh(number, (a = text,), known), weigh(known, number, count_up(3)),
            hasmethod(weigh, Tuple{typeof(number),Tuple{Int}}), hasmethod(weigh, Tuple{typeof(number),@NamedTuple{a::Int}}), hasmethod(weigh, Tuple{typeof(number),Int}))))
    end
    function fail_mixed_call(text::String)
        return make_number_text(weigh(hide(text), (1, text)))
    end
    function list_values(text::String)
        count = ncodeunits(text)
        values = Any[]
        for value in ((), (1,), (1, 2), (count, text), (text,), (text, 1, 2), (text, 1, text), (1, text, text), (2.5, 'c', :d, nothing, true), (UInt8(1), 2, UInt8(3)),
                      ((1, 2), (text,)), (a = 1, b = 2), (;), ((a = text,), 1), [1, 2], text, count, nothing, (Point(1, count), [text]))
            push!(values, value)
        end
        return values
    end

    function fail_tests(text::String)
        found = Any[]
        for value in list_values(text)
            push!(found, (value isa Tuple, value isa Tuple{Vararg{Int}}, value isa Tuple{Vararg{String}}, value isa Tuple{Int,Vararg{String}}, value isa Tuple{Int,Vararg},
                value isa Tuple{Any,Any,Vararg}, value isa Tuple{Vararg{Tuple}}, value isa Union{Nothing,Tuple{String,Vararg{Int}}}, value isa Tuple{Vararg{Union{Int,String}}},
                value isa Tuple{Vararg{Int,2}}, value isa NTuple{3,Any}, value isa Tuple{Tuple{Vararg{Int}},Tuple{String,Vararg}}, value isa Tuple{NamedTuple,Vararg{Int}}))
        end
        throw(Shown(found))
    end
    # The code knows the parts of these tuples.
    function fail_known_tests(text::String)
        pair = (ncodeunits(text), text)
        open = (hide(1), text)
        deep = ((1, hide(text)), 2)
        throw(Shown((pair isa Tuple, pair isa Tuple{Vararg{Int}}, pair isa Tuple{Int,Vararg{String}}, open isa Tuple{Int,Vararg{String}}, open isa Tuple{Vararg{String}},
            open isa Tuple{Vararg{Union{Int,String}}}, deep isa Tuple{Tuple{Int,Vararg{String}},Vararg{Int}}, deep isa Tuple{Tuple{Vararg{Int}},Int}, () isa Tuple{Vararg{Int}},
            (a = 1,) isa Tuple)))
    end
    function fail_picks(text::String)
        found = Any[]
        for value in list_values(text)
            push!(found, pick(value))
        end
        throw(Shown((found, pick(()), pick((1, text)), pick((a = 1,)), pick(count_up(3)))))
    end
    function fail_steps(text::String)
        count = ncodeunits(text)
        steps = count_up(count + 1)
        words = (text, steps...)
        mixed = (1, steps..., text, (2, text)..., [3, 4]..., (a = 5, b = text)...)
        throw(Shown((steps, count_up(0), words, mixed, (steps...,), (mixed..., mixed...), (steps, steps...), (Any[1, text, (1, 2)]..., 1), ([(1, 2), (3, 4)]..., (5, 6)),
            (hide(steps)..., hide((a = 1, b = (c = text,)))..., hide([text])...), ([(a = 1,)]..., [Point(1, 2)]..., Point(3, 4)), (Int[]..., ()..., hide(())...), nest(2, text))))
    end
    # The code knows the count of the parts here, so it makes no list.
    function fail_known_steps(text::String)
        pair = (1, text)
        size = (width = 2.5, name = text)
        steps = (pair..., size..., (), ()..., (pair..., 3)...)
        first, second, third = (pair..., 'c')
        throw(Shown((steps, first, second, third, length(steps), steps[4], (pair...,) === pair, typeof((pair..., 1)) === Tuple{Int,String,Int})))
    end
    function add!(items::Vector{Int}, item::Int)
        push!(items, item)
        return items
    end
    # Julia computes each value before it reads the first list.
    function fail_order(text::String)
        items = [1]
        numbers = [5]
        first = (items..., add!(items, 2), add!(items, 3)..., items...)
        second = (numbers..., pop!(numbers))
        throw(Shown((first, items, second)))
    end
    function fail_reads(text::String)
        steps = count_up(ncodeunits(text) + 2)
        words = Steps(steps, (text, steps), (text, 1, 2, 3), (text, "b"))
        found = Any[]
        for index in 1:length(steps)
            push!(found, steps[index] + 1)
        end
        for step in steps
            push!(found, 10 * step)
        end
        for part in words.parts
            push!(found, part)
        end
        for (index, name) in ((1, text), (2, "b"))
            push!(found, (name, index))
        end
        throw(Shown(found))
    end
    function fail_named_reads(text::String)
        steps = count_up(ncodeunits(text) + 2)
        words = Steps(steps, (text, steps), (text, 1, 2, 3), (text, "b"))
        found = Any[]
        first, second = steps
        name, number = words.named
        push!(found, join_texts([words.named[1], "!"], "-"))
        push!(found, words.named[2] + 1)
        push!(found, words.named[length(words.named)])
        push!(found, steps[end] + steps[1])
        push!(found, words.parts[2])
        push!(found, words.numbers[Int8(2)])
        maybe = words.maybe
        if maybe !== nothing
            push!(found, join_texts([maybe[1], maybe[2]], "-"))
        end
        throw(Shown((found, first, second, name, number, words, length(words.parts), take(steps), take((1, 2)), take_equal((1, 2)), take_equal(steps))))
    end
    function fail_places(text::String)
        path = Path((), (1, 2))
        path.steps = (text, 1)
        path.steps = (path.steps..., path)
        path.steps = (path.steps[1], path.numbers...)
        path.numbers = (path.numbers..., ncodeunits(text))
        lists = Tuple[]
        push!(lists, path.steps)
        push!(lists, ())
        push!(lists, (path.numbers..., 2.5))
        numbers = Tuple{Vararg{Int}}[]
        push!(numbers, (1,))
        push!(numbers, count_up(2))
        numbers[1] = ()
        throw(Shown((path.steps, path.numbers, lists, numbers)))
    end
    # A `Bool` and a `Float32` show their type where only the run knows it.
    function fail_known_parts(text::String)
        flag = ncodeunits(text) > 0
        throw(Shown((Tuple[(flag, 1.5f0), ([flag], (flag,), Any[flag])], Tuple{Vararg{Bool}}[(flag,), (flag, true)], Tuple{Bool,Vararg}[(flag, flag, 1.5f0)],
            Tuple{Vararg{Tuple{Bool,Any}}}[((flag, flag),)], Tuple{Vararg{@NamedTuple{a::Bool}}}[((a = flag,),)], [(a = flag, b = 1)],
            Tuple{Bool,Any}[(flag, flag)], Tuple{Vararg{Union{Nothing,Float32}}}[(1.5f0, nothing)],
            Union{Nothing,Tuple{Vararg{Bool}}}[(flag,)], Vector{Tuple{Vararg{Bool}}}[Tuple{Vararg{Bool}}[(flag,)]], Any[(flag,)])))
    end
    function fail_joined(text::String)
        steps = (1,)
        if ncodeunits(text) > 0
            steps = (1, 2)
        end
        other = (1, text)
        if ncodeunits(text) > 0
            other = (text,)
        end
        maybe = nothing
        if ncodeunits(text) > 0
            maybe = (steps..., 3)
        end
        throw(Shown((steps, other, maybe, length(steps), other[1], steps[1] + 1)))
    end
    function fail_same(text::String)
        steps = count_up(3)
        words = hide((text, 1))
        throw(Shown((steps === (1, 2, 3), steps === count_up(3), steps === count_up(2), steps == (1, 2, 3), steps != (1, 2), steps == count_up(3), (steps..., text) === (1, 2, 3, text),
            words === (text, 1), (text, steps...) == ("abc", 1, 2, 3), objectid(steps) == objectid((1, 2, 3)), steps == [1, 2, 3])))
    end
    function fail_closures(text::String)
        steps = count_up(2)
        add = () -> (steps..., text)
        grow = (values::Tuple, value) -> (values..., value)
        steps = (steps..., 3)
        measure = ((first, second)::Tuple{Vararg{Int}},) -> first + 10 * second
        throw(Shown((add(), grow(steps, text), grow((), 1), measure(steps))))
    end
    function fail_types(text::String)
        lists = Tuple{Int,Vararg{String}}[]
        push!(lists, (1, text))
        throw(Shown((Tuple, Tuple{Int,Vararg}, Tuple{Vararg{Int}}, NTuple{2,Int}, Tuple{Vararg{Tuple{Int,Vararg{String}}}}, Tuple[], lists, Union{Nothing,Tuple}[nothing, (1,), (text, 1)],
            Tuple{Vararg{Any}} === Tuple, Tuple{Vararg{Int,2}} === Tuple{Int,Int}, typeof(lists) === Vector{Tuple{Int,Vararg{String}}}, hasmethod(take, Tuple{Tuple{Int,Int}}))))
    end
    # A list whose parts have an abstract type stays such a list with a value of a type below it.
    abstract type Step end
    struct Walk <: Step
        length::Int
    end
    struct Turn <: Step
        side::Char
    end
    struct Way
        steps::Tuple{Vararg{Step}}
        lists::Tuple{Int,Vararg{Tuple}}
    end
    function join_steps(steps::Tuple{Vararg{Step}}, way::Way)::Way
        return Way((steps..., way.steps...), way.lists)
    end
    function add_step(way::Way, step::Walk)::Way
        return join_steps((step, way.steps..., step), Way((), (way.lists..., (step,), (way.steps..., 1))))
    end
    function fail_way(text::String)
        way = add_step(Way((Turn('l'),), (1,)), Walk(ncodeunits(text)))
        throw(Shown((way, add_step(way, Walk(2)), way.steps[end] isa Walk)))
    end
    # A keyword, a field that a run finds by its name, and an operation with values of open types.
    function measure(count::Int; steps::Tuple = (), numbers::Tuple{Vararg{Int}} = (count, count))
        return (length(steps) + count, numbers..., steps...)
    end
    function read_steps(value)
        return (value.steps..., value.numbers[1], length(value.steps), value.numbers == (7,))
    end
    function fail_uses(text::String)
        path = Path((text, 1), (7,))
        throw(Shown((measure(1), measure(2; steps = (text,)), measure(3; numbers = (1, 2, 3), steps = hide(count_up(2))::Tuple), read_steps(hide(path)),
            hide(path.steps)[2], length(hide(path.numbers)), invoke(pick, Tuple{Any}, (1, 2)), invoke(pick, Tuple{Tuple}, (1, 2)))))
    end
    # The search for free memory finds what only a tuple names, also while the run makes the tuple.
    function run_memory(text::String)
        kept = ()
        pairs = [(join_texts([text, "x"], "-"), 1), (join_texts([text, "y"], "-"), 2)]
        total = 0
        for index in 1:3000
            row = (pairs..., [index, index], join_texts([text, "z"], "-"))
            if rem(index, 1000) == 0
                kept = (kept..., row)
            end
        end
        for row in kept
            for part in row
                if part isa Tuple{String,Int}
                    total = total + 100 * ncodeunits(part[1]) + part[2]
                elseif part isa Vector{Int}
                    total = total + part[1]
                elseif part isa String
                    total = total + ncodeunits(part)
                end
            end
        end
        return make_number_text(total)
    end
    function get_first(steps::Tuple{Vararg{Int}})
        return steps[1]
    end
    function fail_index(text::String)
        return make_number_text(count_up(ncodeunits(text) + 1)[ncodeunits(text) + 2])
    end
    function fail_index_zero(text::String)
        return make_number_text(count_up(2)[ncodeunits(text) - 3])
    end
    function fail_written_index(text::String)
        return make_number_text(get_first(count_up(1)) + count_up(ncodeunits(text) + 1)[5])
    end
    function fail_taken_apart(text::String)
        first, second = count_up(ncodeunits(text) - 2)
        return make_number_text(first + second)
    end
    function fail_place(text::String)
        path = Path((), ())
        path.steps = hide(5)
        return "no error"
    end
    function run_places(text::String)
        path = Path((), ())
        path.numbers = hide((ncodeunits(text), 2))
        path.steps = hide(path.numbers)
        if ncodeunits(text) == 0
            path.numbers = hide(())
        end
        return make_number_text(100 * length(path.numbers) + 10 * length(path.steps) + ncodeunits(text))
    end
    function fail_undefined(text::String)
        names = Vector{String}(undef, 2)
        names[1] = text
        return make_number_text(length((names..., 1)))
    end
    """

# What Julia does and the language does not do yet: the run ends with a reason, and no `catch` takes this end.
const OPEN_TUPLE_LIMITS = OPEN_TUPLES * """
    function change_place(value)
        path = Path((), ())
        try
            path.numbers = hide(value)
        catch
            return "caught"
        end
        return "no error"
    end
    function add_list(value)
        try
            return make_number_text(length((hide(value)..., 1)))
        catch
            return "caught"
        end
    end
    function run_limit(text::String)
        if text == "change"
            return change_place((1, 2.0))
        elseif text == "names"
            return change_place((a = 1,))
        elseif text == "symbol"
            return add_list(:ab)
        end
        return add_list(nothing)
    end
    """

# The tuples of 10,000 lists of types, and a call of a method for each list. The run counts the memory that only its process has, in kB: the line `Private_Dirty:` of a file of Linux.
const MANY_LISTS = """
    const LIBC = "libc.so.6"
    function read_private_memory()
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), "/proc/self/smaps_rollup", Int32(0))
        bytes = Vector{UInt8}(undef, 4096)
        count = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 4096)
        ccall((:close, LIBC), Int32, (Int32,), file)
        index = 7
        while !(bytes[index - 6] == UInt8('e') && bytes[index] == UInt8('y') && bytes[index + 1] == UInt8(':'))
            index = index + 1
        end
        number = 0
        for place in (index + 2):count
            if bytes[place] == UInt8('k')
                return number
            elseif bytes[place] != UInt8(' ')
                number = 10 * number + Int(bytes[place]) - 48
            end
        end
        return -1
    end
    function make_list(number::Int, text::String)::Tuple
        parts = ()
        rest = number
        while rest > 0
            kind = rem(rest, 4)
            if kind == 0
                parts = (parts..., rest)
            elseif kind == 1
                parts = (parts..., text)
            elseif kind == 2
                parts = (parts..., 'c')
            else
                parts = (parts..., (2.5, text))
            end
            rest = div(rest, 4)
        end
        return parts
    end
    function pick(value::Tuple)
        return length(value)
    end
    function pick(value::Int)
        return value
    end
    function weigh(first::Int, second::Int, rest...)
        return 2 + length(rest)
    end
    function weigh(first::String, rest...)
        return 20
    end
    function weigh(first, rest...)
        return 300
    end
    function use_lists(numbers::Vector{Int}, text::String)
        total = 0
        for number in numbers[1]:numbers[2]
            value = Any[make_list(number, text)][1]
            total = total + pick(value)::Int + weigh(value...)::Int
            if value isa Tuple{Vararg{Int}} || value === (text,) || value isa Tuple{String,Vararg{Union{Char,Tuple}}}
                total = total + 1000
            end
        end
        GC.gc()
        return total
    end
    function run_lists(text::String)
        use_lists([1, 100], text)
        before = read_private_memory()
        total = use_lists([101, 10100], text)
        return join_texts([make_number_text(read_private_memory() - before), make_number_text(total)], ",")
    end
    """

make_open_calls(program::String) = [String(m.captures[1]) => argument for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, program) for argument in ("", "abc")]

@testset "tuples whose count of parts only the run knows" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(OPEN_TUPLES, make_open_calls(OPEN_TUPLES); copy_limit) == []
    end
    for searches in (("GIULIA_SEARCH_EACH" => "1",), ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1"))
        withenv(searches...) do
            @test find_differences(OPEN_TUPLES, make_open_calls(OPEN_TUPLES)) == []
        end
    end
end

# A walk over a long tuple continues where the last one stopped. The loops make values, so a search moves the tuple in the middle of a walk, and two walks take turns.
const LONG_TUPLES = """
    function make_long(count::Int, first::Int, text::String)
        parts = ()
        for index in 1:count
            kind = (first + index) % 6
            if kind == 0
                parts = (parts..., index)
            elseif kind == 1
                parts = (parts..., text)
            elseif kind == 2
                parts = (parts..., 'c')
            elseif kind == 3
                parts = (parts..., (index, text))
            elseif kind == 4
                parts = (parts..., :name)
            else
                parts = (parts..., UInt8(index))
            end
        end
        return parts
    end
    function show_part(part)::String
        if part isa Tuple
            return string("(", part[1], ",", part[2], ")")
        end
        return string(part)
    end
    function run_walk(text::String)
        shown = ""
        for count in (0, 1, 4, 5, 6, 7, 30)
            for part in make_long(count, count, text)
                shown = string(shown, show_part(part), " ")
            end
        end
        return shown
    end
    function run_turns(text::String)
        shown = ""
        others = make_long(9, 3, text)
        for part in make_long(11, 1, text)
            for other in others
                if part === other
                    shown = string(shown, show_part(part), " ")
                end
            end
            shown = string(shown, show_part(others[7]), " ")
        end
        return shown
    end
    function run_places(text::String)
        value = make_long(20, 2, text)
        shown = ""
        for place in [9, 3, 9, 10, 5, 4, 6, 6, 1, 20, 19, 7, 8, 21, 12]
            if place <= length(value)
                shown = string(shown, show_part(value[place]), " ")
            end
        end
        return shown
    end
    function run_new_tuples(text::String)
        shown = ""
        for step in 1:40
            shown = string(shown, show_part(make_long(8, step, text)[6]), " ")
        end
        return shown
    end
    function run_symbols(text::String)
        shown = ""
        for step in 1:200
            symbol = Symbol(string(text, step % 3))
            if symbol === :abc1
                shown = string(shown, "one ")
            elseif symbol === :abc2 || symbol === Symbol("0")
                shown = string(shown, "two or zero ")
            end
        end
        return shown
    end
    """

@testset "a walk over a long tuple continues where the last one stopped" begin
    for searches in ((), ("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1"), ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1", "GIULIA_MOVE_ALL" => "1"))
        withenv(searches...) do
            @test find_differences(LONG_TUPLES, make_open_calls(LONG_TUPLES)) == []
        end
    end
end

@testset "a run ends where Julia changes a tuple or takes the elements of another value" begin
    results = run_calls(compile_program(OPEN_TUPLE_LIMITS), ["run_limit" => text for text in ("change", "names", "symbol", "nothing")])
    @test [(result.outcome == Giulia.stopped, result.text) for result in results] == [
        (true, "Giulia does not change a value of `Tuple{Int64, Float64}` into `Tuple{Vararg{Int64}}` yet, and Julia does"), (false, "caught"),
        (true, "`...` takes the elements of a tuple, a pair, an array, a text, a character or a number, and this value has the type Symbol"),
        (true, "`...` takes the elements of a tuple, a pair, an array, a text, a character or a number, and this value has the type Nothing")]
end

# -------------------------------------------------------------------------------------------------------------- `Tuple` beside each other type

# The compiler compares two types to order two methods, to join two values, for the limit of a type parameter, in a union and in a test with `isa`. In each of these
# forms, `Tuple` stands beside each of these types. `S` is a type parameter of the method.
const TYPES_BESIDE_TUPLE = ["Tuple{}", "Tuple{Int,Int}", "Tuple{Vararg{Int}}", "Tuple{Int,Vararg{String}}", "Tuple{S,S}", "Tuple{Vararg{S}}", "NamedTuple", "Int", "Vector{Int}",
                            "Union{Nothing,Tuple}"]
const PAIR_VALUES = ["()", "(1,)", "(1, 2)", "(1, \"a\")", "(a = 1,)", "5", "[1]", "nothing"]

# The arguments of two methods, their type parameters, and those of a call.
const PAIR_METHODS = [
    ("parts::TYPE", "", "VALUE"), ("name::T, parts::TYPE", "T", "1, VALUE"), ("name::T, parts::TYPE, last::T", "T", "1, VALUE, 2"),
    ("parts::Union{Float64,TYPE}", "", "VALUE"), ("parts::Tuple{Int,TYPE}", "", "(1, VALUE)"), ("parts::Tuple{Vararg{TYPE}}", "", "(VALUE, VALUE)"),
    ("parts::Vector{<:TYPE}", "", "[VALUE]"), ("parts::T, other::T", "T<:TYPE", "VALUE, VALUE")]

# Two functions with the two types: one gives a value of one of them, and one tests a value.
const PAIR_FUNCTIONS = """
    function choose(flag::Bool, first::Tuple, second::TYPE)::Union{Tuple,TYPE}
        if flag
            return second
        end
        return first
    end
    function split_values(value::Union{Tuple,TYPE})
        if value isa TYPE
            return Any[1, value]
        elseif value isa Tuple
            return Any[2, value]
        end
        return Any[3, value]
    end
    """

"""
The two methods of a form with `Tuple` and a type, and the calls of them. Each function has a number in its name, so one program can have all pairs. The text for
Julia reads the type parameter `S`, which throws when a call leaves it without a type. Giulia refuses such a call.
"""
function make_method_pair(number::Int, type::String, (arguments, parameters, call)::NTuple{3,String}; is_for_julia::Bool)
    make_method(type, result) = begin
        has_parameter = contains(type, r"\bS\b")
        names = filter(!=(""), [has_parameter ? "S" : "", replace(parameters, "TYPE" => type)])
        "function pick_$number($(replace(arguments, "TYPE" => type)))$(isempty(names) ? "" : " where {$(join(names, ", "))}")\n" *
        "    return $(is_for_julia && has_parameter ? "length(S[]) + " : "")$result\nend\n"
    end
    return make_method("Tuple", 1) * make_method(type, 2), ["pick_$number($(replace(call, "VALUE" => value)))" for value in PAIR_VALUES]
end

function make_function_pair(number::Int, type::String)
    text = replace(PAIR_FUNCTIONS, "TYPE" => type, "choose" => "choose_$number", "split_values" => "split_values_$number")
    return text, [call for value in PAIR_VALUES for call in ("choose_$number(true, (1, \"a\"), $value)", "choose_$number(false, $value, $value)", "split_values_$number($value)")]
end

"The text of all pairs and their calls."
function make_all_pairs(; is_for_julia::Bool)
    pairs = Tuple{String,Vector{String}}[]
    for type in TYPES_BESIDE_TUPLE
        has_parameter = contains(type, r"\bS\b")
        for form in PAIR_METHODS
            # A type parameter that stands two times in the limit of another one takes one exact type in Julia, and any type here.
            has_parameter && any(contains("<:"), form) || push!(pairs, make_method_pair(length(pairs) + 1, type, form; is_for_julia))
        end
        has_parameter || push!(pairs, make_function_pair(length(pairs) + 1, type))
    end
    return join(first.(pairs)), reduce(vcat, last.(pairs))
end

"The results of the calls of a list in Julia, without the calls that fit no method."
function find_julia_results(text::String, calls)
    program = Module()
    Base.include_string(program, text)
    results = Pair{String,String}[]
    for call in calls
        try
            push!(results, call => repr(Base.include_string(program, call)))
        catch exception
            (exception isa LoadError ? exception.error : exception) isa Union{MethodError,UndefVarError} || rethrow()
        end
    end
    return results
end

@testset "`Tuple` beside each other type at each place where the compiler compares two types" begin
    expected = find_julia_results(make_all_pairs(is_for_julia = true)...)
    @test length(expected) > 300
    # The print of an array shows at most 20 elements.
    parts = collect(Iterators.partition(expected, 20))
    runs = ["function run_part_$index(text::String)\n    throw(Shown(Any[$(join(first.(part), ", "))]))\nend\n" for (index, part) in enumerate(parts)]
    program = compile_program("$(TEXT_FUNCTIONS)struct Shown <: Exception\n    value::Any\nend\n$(first(make_all_pairs(is_for_julia = false)))$(join(runs))")
    results = run_calls(program, ["run_part_$index" => "" for index in eachindex(parts)])
    @test [first.(part) => result.text for (part, result) in zip(parts, results) if result.text != "Shown(Any[$(join(last.(part), ", "))])"] == []
end

# ------------------------------------------------------------------------------------------------------------------------------------- the checker

const CHECKED_FUNCTIONS = """
    function get_steps()::Tuple{Vararg{Int}}
        return (1, 2)
    end
    function get_named()::Tuple{String,Vararg{Int}}
        return ("a", 1)
    end
    function get_open(x::Int)::Any
        return x
    end
    function take(steps::Tuple{Vararg{Int}})
        return 1
    end
    function choose(steps::Tuple{Int,Int})
        return 1
    end
    function choose(steps::Tuple{Vararg{Int}})
        return "a"
    end
    """

"The type of the result of `f(x::Int)` with a body, or the messages of its errors."
function check_body(body::String)
    program = ask_about("$(CHECKED_FUNCTIONS)function f(x::Int)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [message for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Int)"))
    return program.names.texts[answer.result_type]
end

const FOUND_TYPES = [
    "return get_named()[1]" => "String",
    "return get_named()[2]" => "Int",
    "return get_named()[x]" => "Any",
    "return get_steps()[x]" => "Int",
    "a, b = get_named()\nreturn b" => "Int",
    "return (get_steps()..., x)" => "Tuple{Vararg{Int}}",
    "return (x, get_steps()..., \"a\")" => "Tuple{Int,Vararg{Any}}",
    "return (get_named()..., x)" => "Tuple{String,Vararg{Int}}",
    "return ([x]..., 1)" => "Tuple{Vararg{Int}}",
    "return (get_open(x)...,)" => "Tuple",
    "return ((1, \"a\")..., x)" => "Tuple{Int,String,Int}",
    "steps = ()\nfor i in 1:x\nsteps = (steps..., i)\nend\nreturn steps" => "Tuple{Vararg{Int}}",
    "steps = ()\nfor i in 1:x\nsteps = (steps,)\nend\nreturn steps" => "Tuple",
    "steps = (1,)\nif x > 1\nsteps = (1, \"a\")\nend\nreturn steps" => "Tuple",
    "value = get_steps()\nif value isa Tuple{Int,Int}\nreturn value\nend\nreturn (0, 0)" => "Tuple{Int,Int}",
    "return choose((1, 2))" => "Int",
    "return choose((1, 2, 3))" => "String",
    "return (1, 2)::Tuple" => "Tuple{Int,Int}"]

const FOUND_ERRORS = [
    "return [(1,), (1, 2)]" => "this array needs Tuple{Int}, the value gives Tuple{Int,Int}",
    "return get_steps()[0]" => "get_steps() gives Tuple{Vararg{Int}}, which has no part 0",
    "return (nothing..., 1)" => "`...` needs a tuple, a pair, an array, a text, a character or a number, nothing gives Nothing",
    "return typeof(get_steps())" => "typeof needs a tuple whose parts have exact types, get_steps() gives Tuple{Vararg{Int}}; the type of such a tuple is not in the language yet",
    "steps = get_steps()\nsteps[1] = 5\nreturn steps" => "the parts of a tuple can not change; make a new tuple",
    "return take((1, \"a\"))" => "there is no take(Tuple{Int,String}); take exists as take(Tuple{Vararg{Int}})",
    "return choose(get_steps())" =>
        "only the run knows whether choose(Tuple{Vararg{Int}}) fits choose(Tuple{Int,Int}), and a call selects no method by the types in a tuple yet; test value 1 with `isa Tuple{Int,Int}` first",
    "return (a = get_steps(),)::@NamedTuple{a::Tuple}" => "a part with the type Tuple in the type of a tuple with names is not in the language yet; write `Any`"]

@testset "the checker of tuples whose count only the run knows" begin
    @test [body => found for (body, expected) in FOUND_TYPES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in FOUND_ERRORS for found in [check_body(body)] if found != [expected]] == []
end

@testset "the facts of a method with such tuples say where its code takes memory" begin
    # This method makes values and always throws, so no block of its code comes back.
    @test setdiff(find_memory_differences(ask_about(OPEN_TUPLES)), ["fail_closures(String)"]) == []
end

@testset "10,000 lists of types leave no more memory than 100" begin
    (lists,) = run_calls(compile_program(TEXT_FUNCTIONS * MANY_LISTS), ["run_lists" => "a"])
    @test lists.outcome == Giulia.passed
    grown, total = parse.(Int, split(lists.text, ","))
    @test grown < 200
    @test total == sum(101:10100) do number
        parts = digits(number; base = 4)
        weight = parts[1] == 1 ? 20 : parts[1] == 0 && parts[2] == 0 ? length(parts) : 300
        return length(parts) + weight + (parts[1] == 1 && all(>=(2), parts[2:end]) ? 1000 : 0)
    end
end
