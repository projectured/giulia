# `deepcopy` of the library for structs without a method of `deepcopy_internal`: circles, fields without a value, type parameters, closures, and the dictionary and the set that ask `===`.
# Stock Julia runs the same calls with its own function.

load_helpers("DeepCopyPrograms")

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
