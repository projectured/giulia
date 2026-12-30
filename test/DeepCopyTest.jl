# `deepcopy` of the library: a copy of a value with all that it holds. Stock Julia runs the same calls with its own function. A struct needs no method, and a program can write one of `deepcopy_internal`.

load_helpers("LibraryCalls")

const COPY_LIBRARY = CALL_LIBRARY * read_groups("eachsplit.gl", "deepcopy.gl", "task.gl", "pattern.gl", "match.gl", "fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl")

const COPY_TYPES = """
    mutable struct Thing
        items::Vector{Int}
        size::Int
    end
    function deepcopy_internal(value::Thing, copies::IdDict)
        if haskey(copies, value)
            return copies[value]::Thing
        end
        result = Thing(deepcopy_internal(value.items, copies), value.size)
        copies[value] = result
        return result
    end
    function open_value(value)::Any
        return value
    end
    """

const COPY_BODIES = [
    "old = [[1, 2], [3]]\nnew = deepcopy(old)\nold[1][1] = 9\nreturn string(old, new, old[1] === new[1])",
    "part = [1]\nnew = deepcopy([part, part])\npush!(new[1], 2)\nreturn string(new, part, new[1] === new[2])",
    "old = Any[1]\npush!(old, old)\nnew = deepcopy(old)\nreturn string(new[2] === new, new[2] === old, length(new))",
    """
    old = Dict{String,Any}("a" => [1], "b" => Dict{String,Any}("c" => 1.5, "d" => nothing), "e" => (1, [2]), "f" => :x)
    new = deepcopy(old)
    push!(old["a"], 2)
    push!(old["e"][2], 7)
    old["b"]["c"] = 3
    return string(new["a"], new["b"]["c"], new["e"], new["f"], length(new), typeof(new))""",
    "old = Set([1, 2])\nnew = deepcopy(old)\npush!(new, 3)\nreturn string(length(old), length(new))",
    "old = \"a\" => [1]\nnew = deepcopy(old)\npush!(old.second, 2)\nreturn string(new)",
    "old = Thing([1], 2)\nnew = deepcopy([old, old])\npush!(old.items, 2)\nreturn string(new[1].items, new[1] === new[2], new[1].size)",
    "old = Any[Thing([1], 2)]\nnew = deepcopy(old)\npush!(old[1].items, 2)\nreturn string(new[1].items, length(new))",
    "old = (1, [2])\nnew = deepcopy(old)\npush!(old[2], 3)\nreturn string(new, new isa Tuple{Int,Vector{Int}}, deepcopy(open_value(old)), deepcopy([(1, 2)]), deepcopy(Dict(:a => (1, \"b\"))))",
    "old = fill([1], 1, 2)\nnew = deepcopy(old)\npush!(old[1], 2)\nreturn string(old, new, new[1, 1] === new[1, 2], new === old)",
    "part = zeros(Int, 1, 2)\nnew = deepcopy(Any[part, part])\npart[1] = 5\nreturn string(part, new, new[1] === new[2])",
    "old = Matrix{Any}(undef, 1, 2)\nold[1] = 1\nold[2] = old\nnew = deepcopy(old)\nreturn string(new[2] === new, new === old, new[1])",
    "old = falses(1, 2)\nnew = deepcopy(Any[old, old])\nold[1] = true\nreturn string(old, new, new[1] === new[2])",
    ["return string(deepcopy($value), deepcopy(open_value($value)))" for value in ("1", "2.5", "true", "\"a\"", "'c'", ":s", "nothing", "1:3", "UInt8(3)", "SubString(\"abc\", 2)", "[1.5]", "()")]...]

@testset "a copy has all that the value holds" begin
    @test compare_bodies(COPY_LIBRARY, COPY_TYPES, COPY_BODIES; julia_head = "import Base: deepcopy_internal\n") == []
end

# These structs have no method, so the copy takes the type and the fields of the value.
const FIELD_TYPES = COPY_TYPES * """
    mutable struct Ring
        name::String
        next::Union{Nothing,Ring}
    end
    mutable struct Owner
        first::Any
        second::Any
        number::Int
        small::UInt8
        ratio::Float64
        maybe::Union{Nothing,Int}
    end
    mutable struct Late
        size::Int
        items::Vector{Int}
        others::Vector{Int}
        maybe::Union{Nothing,Int}
        function Late(size::Int)
            return new(size)
        end
    end
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    struct Filled
        items::Vector{Int}
        function Filled(items::Vector{Int})
            if length(items) == 0
                error("no items")
            end
            return new(items)
        end
    end
    struct Label
        name::String
        size::Int
    end
    struct Outer
        inner::Filled
        label::Label
        size::Int
    end
    struct Empty
    end
    mutable struct Changing
        value::Int
    end
    function deepcopy_internal(value::Changing, copies::IdDict)
        return value.value
    end
    """

const FIELD_BODIES = [
    # A circle, and one value at two places.
    "ring = Ring(\"a\", nothing)\nring.next = Ring(\"b\", ring)\nnew = deepcopy(ring)\nring.name = \"c\"\nreturn string(new.name, new.next.name, new.next.next === new, new === ring, new.next === ring.next)",
    "ring = Ring(\"a\", nothing)\nring.next = ring\nnew = deepcopy(open_value(ring))\nreturn string(new.next === new, new === ring)",
    "part = [1]\nold = Owner(part, part, 3, UInt8(4), 1.5, 5)\nnew = deepcopy(old)\npush!(part, 2)\nreturn string(new.first, new.first === new.second, new.number, new.small, new.ratio, new.maybe, typeof(new.small))",
    "old = Owner(nothing, 7, 3, UInt8(4), 1.5, nothing)\nold.first = Box{Any}(old)\nnew = deepcopy(old)\nreturn string(new.first.value === new, new.second, new.maybe === nothing, new.first isa Box{Any})",
    "thing = Thing([1], 2)\nnew = deepcopy(Owner(thing, Any[thing], 1, UInt8(1), 0.0, 1))\npush!(thing.items, 2)\nreturn string(new.first.items, new.second[1] === new.first, new.first isa Thing)",
    # Fields without a value.
    "old = Late(3)\nnew = deepcopy(old)\nreturn string(new.size, isdefined(new, :items), isdefined(new, :others), new === old)",
    "old = Late(3)\nold.others = [1]\nnew = deepcopy(old)\npush!(old.others, 2)\nreturn string(new.size, isdefined(new, :items), new.others)",
    "old = Late(3)\nold.maybe = 4\nreturn string(deepcopy(old).maybe)",
    # Structs with type parameters.
    "old = Box([1])\nnew = deepcopy(old)\npush!(old.value, 2)\nreturn string(new, typeof(new) === Box{Vector{Int}})",
    "old = Slot{Any}([1], 2)\nnew = deepcopy(open_value(old))\npush!(old.value, 2)\nreturn string(new.value, new.count, typeof(new) === Slot{Any})",
    "old = Slot((1, [2]), 2)\nnew = deepcopy(old)\npush!(old.value[2], 2)\nreturn string(new.value, new.count, typeof(new))",
    # No constructor runs.
    "old = Filled([1])\npop!(old.items)\nnew = deepcopy(old)\npush!(old.items, 5)\nreturn string(length(new.items), new isa Filled)",
    "old = Outer(Filled([1]), Label(\"a\", 2), 3)\npop!(old.inner.items)\nnew = deepcopy(Any[old])[1]\npush!(old.inner.items, 5)\nreturn string(length(new.inner.items), new.label.name, new.label.size, new.size)",
    # The same value, and another one.
    "old = Label(\"a\", 2)\nreturn string(deepcopy(old) === old, deepcopy(open_value(old)) === old, deepcopy(Empty()) === Empty(), deepcopy(Box(1)) === Box(1))",
    "old = Label(\"a\", 2)\nbox = Box(old)\nlist = Box([1])\nring = Box(Ring(\"a\", nothing))\nreturn string(deepcopy(box) === box, deepcopy(list) === list, deepcopy(ring) === ring)",
    # A method of the program that gives a value of another type.
    "return string(deepcopy(Changing(3)))",
    "return string(deepcopy(Box{Any}(Changing(3))))",
    "return string(deepcopy(Any[Changing(3)]))",
    # Closures, exceptions, types, and tuples with names.
    "zeros = [1]\nitems = [2, 3]\nshow_lists = () -> string(items, zeros)\nnew = deepcopy(show_lists)\npush!(items, 4)\npush!(zeros, 5)\nreturn string(new(), show_lists())",
    "return string(deepcopy(isdigit) === isdigit, deepcopy(Any[isdigit])[1]('1'))",
    "old = KeyError([1])\nnew = deepcopy(old)\npush!(old.key, 2)\nreturn string(new.key, new isa KeyError, deepcopy(ErrorException(\"a\")).msg)",
    "return string(deepcopy(Any[Int, Vector{Int}, Vector, Real])[1] === Int, deepcopy(Box{Any}(Label)).value === Label)",
    "old = (a = [1], b = 2)\nnew = deepcopy(old)\npush!(old.a, 2)\nreturn string(new.a, new.b, new isa NamedTuple, deepcopy((;)), deepcopy(open_value((c = \"d\",))))",
    # The dictionary and the set that ask `===`.
    "key = Ring(\"a\", nothing)\nold = IdDict{Any,Any}(key => [1])\nnew = deepcopy(Any[key, old])\nreturn string(new[2][new[1]], haskey(new[2], key), length(new[2]))",
    "pattern = Regex(\"a+\")\nnew = deepcopy(Any[pattern])\nreturn string(new[1] === pattern, match(new[1], \"baa\").match)",
    "owned = ReentrantLock()\nlock(owned)\nnew = deepcopy(Any[owned, owned])\nreturn string(islocked(new[1]), new[1] === new[2], new[1] === owned)",
    "waiting = Base.Condition()\nnew = deepcopy(Any[waiting, waiting])\nreturn string(new[1] === waiting, new[1] === new[2], new[1] isa Base.Condition)"]

@testset "a struct needs no method" begin
    @test compare_bodies(COPY_LIBRARY, FIELD_TYPES, FIELD_BODIES; julia_head = "import Base: deepcopy_internal\n") == []
end

@testset "an `IdSet` finds its keys in the copy" begin
    program = compile_program(string(COPY_LIBRARY, "\n", FIELD_TYPES, write_runs(["""
        key = Ring("a", nothing)
        old = IdSet{Any}()
        push!(old, key)
        new = deepcopy(Any[key, old])
        return string(new[1] in new[2], key in new[2], length(new[2]))"""])))
    @test [result.text for result in run_calls(program, ["run_1" => ""])] == ["truefalse1"]
end

@testset "only the library makes a struct without its constructor" begin
    message = "only the library can call `Base._new_struct`, in its method of `deepcopy_internal` for each value"
    for text in ("function copy_value(value)\n    return Base._new_struct(value, Any[nothing])\nend",
                 "struct Label\n    size::Int\nend\nfunction deepcopy_internal(value::Label, copies::Int)\n    return Base._new_struct(value, Any[1, nothing])\nend")
        @test any(error -> contains(last(error), message), find_errors(ask_about(text)))
    end
end

@testset "an exception keeps another one with its calls" begin
    bodies = ["""
        text = ""
        try
            error("a")
        catch exception
            kept = CapturedException(exception, catch_backtrace())
            text = string(typeof(kept.ex), first(split(sprint(showerror, kept), '\\n')), kept isa Exception)
        end
        return text""", """
        text = ""
        try
            try
                text = string([1][3])
            catch exception
                throw(CapturedException(exception, catch_backtrace()))
            end
        catch exception
            text = string(typeof(exception), exception.ex isa BoundsError)
        end
        return text"""]
    @test compare_bodies(CALL_LIBRARY * read_groups("exception.gl"), "", bodies) == []
end
