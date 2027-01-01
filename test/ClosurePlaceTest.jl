# Two closures are the same when they are one closure of the text with the same values of its variables and the same type parameters that it uses, also when two codes of the method made
# them. Each call is compared with stock Julia: `===`, `==`, `isequal`, `objectid`, `hash`, and the keys of a `Dict` and of a `Set`.

load_helpers("CallComparison", "ClosurePlaceProgram", "LanguageRun", "LanguageText")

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
