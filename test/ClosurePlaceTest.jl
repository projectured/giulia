# Two closures are the same when they are one closure of the text with the same values of its variables and the same type parameters that it uses, also when two codes of the method made
# them. Each call is compared with stock Julia: `===`, `==`, `isequal`, `objectid`, `hash`, and the keys of a `Dict` and of a `Set`.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const CLOSURE_PLACE_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

const CLOSURE_PLACE_PROGRAM = """
    struct Held{F}
        action::F
    end
    struct HeldTwo{F, G}
        action::F
        other::G
    end
    struct HeldAny
        action
    end
    struct Sized
        size::Int
    end
    function Base.getproperty(sized::Sized, name::Symbol)
        return item -> item + getfield(sized, :size)
    end
    function hide(value)::Any
        return value
    end
    function make_plain(value::T) where {T}
        return other -> other + 1
    end
    function through_plain(value)
        return make_plain(value)
    end
    function make_sized(size::Int, value::T) where {T}
        return item -> item + size
    end
    function make_value(value::T) where {T}
        return () -> value
    end
    function through_value(value)
        return make_value(value)
    end
    function make_typed(value::T) where {T}
        return () -> T[]
    end
    function make_both(value::T) where {T}
        return () -> (T[], value)
    end
    function make_second(first::A, second::B) where {A, B}
        return () -> B[]
    end
    function make_two(value::T) where {T}
        return ((() -> value), (() -> value))
    end
    function make_count(value::T) where {T}
        count = 0
        return () -> begin
            count = count + 1
            return value
        end
    end
    function make_nested(value::T) where {T}
        inner = () -> value
        return () -> inner
    end
    function make_held(value::T) where {T}
        return Held(() -> value)
    end
    function make_held_plain(value::T) where {T}
        return Held(other -> other + 1)
    end
    function make_held_any(value::T) where {T}
        return HeldAny(() -> value)
    end
    function make_held_two(value::T) where {T}
        return HeldTwo(() -> value, other -> other + 1)
    end
    function make_argument(value::T) where {T}
        return (other::T) -> 1
    end
    function make_result(value::T) where {T}
        function give(other)::T
            return other
        end
        return give
    end
    function make_default(value::T) where {T}
        return (other = T) -> 1
    end
    function make_inner(value::T) where {T}
        return () -> (() -> T[])
    end
    function make_tuple(value::T) where {T}
        return (() -> value, 1)
    end
    function make_named(value::T) where {T}
        return (action = () -> value, size = 1)
    end
    function tell_pair(first, second)::String
        text = string(first === second, " ", first !== second, " ", first == second, " ", isequal(first, second), " ", objectid(first) == objectid(second), " ", hash(first) == hash(second))
        names = Dict{Any, Int}()
        names[first] = 1
        names[second] = 2
        text = string(text, " ", length(names), " ", names[first], " ", haskey(names, second))
        items = Set{Any}()
        push!(items, first)
        text = string(text, " ", second in items)
        push!(items, second)
        text = string(text, " ", length(items), " ", (first, 1) === (second, 1), " ", (a = first,) === (a = second,), " ", Any[first] == Any[second], " ", HeldAny(first) === HeldAny(second))
        return string(text, " ", objectid((first, 1)) == objectid((second, 1)), " ", objectid(HeldAny(first)) == objectid(HeldAny(second)))
    end
    """

# Pairs of values that hold a closure. `hide` gives a value of an open type, so the call selects the general code.
const CLOSURE_PAIRS = [
    [("$make(1)", "$make($other)") for make in ("make_plain", "make_value", "make_typed", "make_both", "make_count", "make_nested", "make_held", "make_held_plain", "make_held_any", "make_inner",
                                                 "make_held_two", "make_tuple", "make_named", "make_two")
                                    for other in ("1", "2", "\"a\"", "hide(1)", "hide(\"a\")")];
    [("$make(hide(1))", "$make($other)") for make in ("make_plain", "make_value", "make_typed", "make_both", "make_held", "make_held_plain", "make_nested", "make_tuple")
                                          for other in ("hide(1)", "hide(2)", "hide(\"a\")")];
    ("make_plain(1)", "through_plain(1)"); ("make_plain(1)", "through_plain(\"a\")"); ("through_plain(1)", "through_plain(\"a\")");
    ("make_value(1)", "through_value(1)"); ("make_value(1)", "through_value(\"a\")"); ("make_value(\"a\")", "through_value(\"a\")");
    ("make_sized(1, 2)", "make_sized(1, \"a\")"); ("make_sized(1, 2)", "make_sized(1, hide(2))"); ("make_sized(1, 2)", "make_sized(2, hide(2))");
    ("make_second(1, 2)", "make_second(\"a\", 3)"); ("make_second(1, 2)", "make_second(1, \"a\")"); ("make_second(1, 2)", "make_second(hide(\"a\"), hide(3))");
    ("make_second(1, 2)", "make_second(1, hide(\"a\"))"); ("make_two(1)[1]", "make_two(hide(1))[1]"); ("make_two(1)[1]", "make_two(hide(1))[2]"); ("make_two(1)[1]", "make_two(1)[2]");
    ("make_value(make_plain(1))", "make_value(make_plain(\"a\"))"); ("make_value(make_plain(1))", "make_value(hide(make_plain(\"a\")))");
    ("make_typed(make_plain(1))", "make_typed(make_plain(\"a\"))"); ("make_typed(make_plain(1))", "make_typed(hide(make_plain(\"a\")))");
    ("make_typed(Held(make_plain(1)))", "make_typed(Held(make_plain(\"a\")))"); ("make_typed((make_plain(1), 2))", "make_typed((make_plain(\"a\"), 2))");
    ("Held(make_value(1))", "Held(make_value(hide(1)))"); ("Held(make_value(1))", "Held(hide(make_value(hide(1))))"); ("Held(make_plain(1))", "Held(make_plain(\"a\"))");
    ("Held(Held(make_plain(1)))", "Held(Held(hide(make_plain(\"a\"))))"); ("Held((make_plain(1), 1))", "Held((make_plain(\"a\"), 1))"); ("HeldTwo(make_plain(1), 1)", "HeldTwo(make_plain(2.0), 1)");
    ("HeldTwo(make_plain(1), 1)", "HeldTwo(make_plain(2.0), 1.0)"); ("make_value((1, \"a\"))", "make_value(hide((1, \"a\")))"); ("make_value(nothing)", "make_value(hide(nothing))");
    ("make_typed(Int)", "make_typed(hide(Int))"); ("make_typed(Any[1])", "make_typed(hide(Any[1]))"); ("make_value(:a)", "make_value(hide(:a))"); ("make_value(1.5)", "make_value(hide(1.5))");
    ("Sized(1).add", "Sized(1).add"); ("Sized(1).add", "Sized(1).plus"); ("Sized(1).add", "Sized(2).plus"); ("Sized(1).add", "getproperty(Sized(1), Symbol(\"add\"))");
    ("Sized(1).add", "getproperty(hide(Sized(1)), hide(:plus)::Symbol)"); ("make_plain(1)", "make_value(1)"); ("make_plain(1)", "hide"); ("make_plain(1)", "1")]

@testset "two closures of one place in the text are the same, from each code of the method" begin
    calls = [call for (first, second) in CLOSURE_PAIRS
                  for call in ("tell_pair($first, $second)",
                               "string($first === $second, $second !== $first, $first == $second, $first === hide($second), hide($first) === $second, objectid($first) == objectid($second), " *
                               "hash($first) == hash($second), objectid($first) == objectid(hide($first)))")]
    @test find_call_differences(CLOSURE_PLACE_PROGRAM, calls; library = CLOSURE_PLACE_LIBRARY) == []
end

@testset "a closure that uses a number in the braces of a type has this number in its type" begin
    program = CLOSURE_PLACE_PROGRAM * """
        struct Row{N}
            parts::NTuple{N,Int}
        end
        struct Tag{K}
            value::Int
        end
        function make_width(row::Row{N}) where {N}
            return () -> N
        end
        function make_free(row::Row{N}) where {N}
            return () -> 1
        end
        function make_rows(row::Row{N}) where {N}
            return () -> Row{N}[]
        end
        function make_kind(tag::Tag{K}) where {K}
            return () -> K
        end
        function have_one_type(first, second)
            return typeof(first) === typeof(second)
        end
        """
    rows, tags = ("Row((1,))", "Row((2,))", "Row((1, 2))"), ("Tag{1}(1)", "Tag{1}(2)", "Tag{2}(1)", "Tag{true}(1)", "Tag{Int}(1)")
    pairs = [("$make($start$(values[1])$stop)", "$make($(replace(form, "VALUE" => other)))") for (makes, values) in (("make_width", "make_free", "make_rows") => rows, ("make_kind",) => tags)
                 for make in makes for (start, stop) in (("", ""), ("hide(", ")")) for other in values for form in ("VALUE", "hide(VALUE)")]
    calls = [call for (first, second) in pairs
                  for call in ("tell_pair($first, $second)", "string($first === $second, objectid($first) == objectid($second), typeof($first) === typeof($second), have_one_type($first, $second))")]
    @test find_call_differences(program, calls; library = CLOSURE_PLACE_LIBRARY) == []
end

@testset "a closure with a variable that changes is the same only as itself" begin
    @test find_call_differences(CLOSURE_PLACE_PROGRAM * """
        function tell_same(value)::String
            closure = make_count(value)
            other = make_count(value)
            return string(closure === hide(closure), closure === other, objectid(closure) == objectid(hide(closure)), Held(closure) === Held(hide(closure)))
        end
        """, ["tell_same(1)", "tell_same(\"a\")", "tell_same(hide(1))"]; library = CLOSURE_PLACE_LIBRARY) == []
end

# The general code of such a method ends the run, because the language does not have it yet.
@testset "a type parameter that stands only in an argument, in the result or in a default of the closure" begin
    makes = ("make_argument", "make_result", "make_default")
    calls = ["string($make(1) === $make($second), typeof($make(1)) === typeof($make($second)))" for make in makes for second in ("2", "\"a\"")]
    @test find_call_differences(CLOSURE_PLACE_PROGRAM, calls; library = CLOSURE_PLACE_LIBRARY) == []
    text, runs = make_call_program(CLOSURE_PLACE_PROGRAM, ["string($make(1) === $make(hide(2)))" for make in makes])
    @test [result.text for result in run_calls(compile_program(CLOSURE_PLACE_LIBRARY * text), runs) if !contains(result.text, "in a call that selects its method in the run is not in the language yet")] == []
end

# The variables of these closures have exact types, or the comparison has the values.
@testset "the types of two closures of one place are one type, as in Julia" begin
    program = CLOSURE_PLACE_PROGRAM * """
        function are_same(first::S, second::T) where {S, T}
            return S === T
        end
        function have_one_type(first, second)
            return typeof(first) === typeof(second)
        end
        function tell_types(first, second)::String
            types = Dict{Any, Int}()
            types[typeof(first)] = 1
            types[typeof(second)] = 2
            is_same = isequal(typeof(first), typeof(second))
            return string(length(types), " ", is_same, " ", !is_same || objectid(typeof(first)) == objectid(typeof(second)), " ", !is_same || hash(typeof(first)) == hash(typeof(second)))
        end
        """
    known = [("make_plain(1)", "make_plain(\"a\")"), ("make_plain(1)", "make_plain(hide(1))"), ("make_plain(1)", "through_plain(1)"), ("make_plain(hide(1))", "make_plain(hide(\"a\"))"),
             ("make_value(1)", "make_value(2)"), ("make_value(1)", "make_value(\"a\")"), ("make_value(make_plain(1))", "make_value(make_plain(\"a\"))"), ("make_typed(1)", "make_typed(2)"),
             ("make_typed(1)", "make_typed(\"a\")"), ("make_typed(make_plain(1))", "make_typed(make_plain(\"a\"))"), ("make_held_plain(1)", "make_held_plain(\"a\")"),
             ("(make_plain(1), 1)", "(make_plain(\"a\"), 1)"), ("(make_plain(1), 1)", "(make_plain(\"a\"), 1.0)"), ("[make_plain(1)]", "[make_plain(\"a\")]"),
             ("make_plain(1)", "make_value(1)"), ("make_plain(1)", "1"), ("1", "2"), ("1", "\"a\""), ("Sized(1).add", "Sized(2).plus"), ("(a = make_plain(1),)", "(a = make_plain(\"a\"),)"),
             ("(a = make_plain(1),)", "(b = make_plain(\"a\"),)")]
    calls = [call for (first, second) in known
                  for call in ("string(typeof($first) === typeof($second), typeof($first) !== typeof($second), typeof($first) == typeof($second))", "string(have_one_type($first, $second))",
                               "string(typeof(hide($first)) === typeof(hide($second)))", "string(are_same($first, $second), are_same(hide($first), hide($second)), are_same($first, hide($second)))",
                               "tell_types($first, $second)")]
    @test find_call_differences(program, calls; library = CLOSURE_PLACE_LIBRARY) == []
    by_value = [("$make($first)", "$make($second)") for make in ("make_value", "make_typed", "make_both", "make_nested", "make_held", "make_held_any", "make_held_two", "make_tuple", "make_named", "make_inner")
                                                    for (first, second) in (("1", "hide(2)"), ("1", "hide(\"a\")"), ("hide(1)", "hide(2)"), ("hide(1)", "hide(\"a\")"))]
    calls = [call for (first, second) in by_value
                  for call in ("string(typeof($first) === typeof($second), typeof($first) !== typeof($second))", "string(have_one_type($first, $second), have_one_type(hide($first), $second))")]
    @test find_call_differences(program, calls; library = CLOSURE_PLACE_LIBRARY) == []
end

# Without the values, only Julia knows the type of a variable with an open type. The run ends, and no `catch` takes this end.
@testset "two types of closures whose variables have an open type end the run" begin
    calls = ["string(are_same($first, $second))" for (first, second) in (("make_value(1)", "make_value(hide(1))"), ("make_value(hide(1))", "make_value(hide(\"a\"))"), ("make_typed(1)", "make_typed(hide(1))"),
                                                                          ("make_held(1)", "make_held(hide(1))"), ("[make_value(1)]", "[make_value(hide(1))]"))]
    text, runs = make_call_program(CLOSURE_PLACE_PROGRAM * """
        function are_same(first::S, second::T) where {S, T}
            return S === T
        end
        """, calls)
    text = CLOSURE_PLACE_LIBRARY * text
    @test find_errors(ask_about(text)) == []
    reason = "a comparison of the types of two closures that use a variable of an open type, because Julia has another type for each value, is not in the language yet"
    results = run_calls(compile_program(text), runs)
    @test [call => result.text for (call, result) in zip(calls, results) if !contains(result.text, reason)] == []
end

# `T[]` names the type of another closure, whose variable has an open type. The closure does not hold the value of this variable, so no comparison can give the answer of Julia.
@testset "two closures that use the type of a closure with an open variable are never the same in silence" begin
    program = CLOSURE_PLACE_PROGRAM * """
        function make_open(first, second::T) where {T}
            return (other::Int) -> first
        end
        function make_box(value::T) where {T}
            return (action = () -> T[], size = 1)
        end
        """
    open_pairs = [("make_open(1.5, 1)", "make_open(nothing, 1)"), ("hide(make_open(1.5, 1))", "hide(make_open(nothing, 1))"), ("make_value(hide(1))", "make_value(hide(\"a\"))"),
                  ("(make_open(1.5, 1), 1)", "(make_open(nothing, 1), 1)"), ("Held(make_open(1.5, 1))", "Held(make_open(nothing, 1))"), ("[make_open(1.5, 1)]", "[make_open(nothing, 1)]"),
                  ("make_typed(make_open(1.5, 1))", "make_typed(make_open(nothing, 1))")]
    pairs = [("$make($first)", "$make($second)") for (make, count) in (("make_typed", 7), ("make_inner", 2), ("make_box", 2)) for (first, second) in open_pairs[1:count]]
    calls = [call for (first, second) in pairs
                  for call in ("string($first === $second)", "string(hide($first) === hide($second))", "string($first === hide($second))", "string(($first, 1) === ($second, 1))",
                               "string(Held($first) === Held($second))", "string(typeof($first) === typeof($second))", "string(isequal($first, $second))")]
    reason = "a comparison of the types of two closures that use a variable of an open type"
    wrong = [call => text for (call, text) in find_call_differences(program, calls; library = CLOSURE_PLACE_LIBRARY) if !contains(text, reason)]
    @test wrong == []
    # A closure is the same as itself, also in a place of an open type.
    calls = ["tell_itself($(first(pair)))" for pair in pairs]
    itself = """
        function tell_itself(value)::String
            return string(value === value, typeof(value) === typeof(value))
        end
        """
    wrong = [call => text for (call, text) in find_call_differences(program * itself, calls; library = CLOSURE_PLACE_LIBRARY) if !contains(text, reason)]
    @test wrong == []
end
