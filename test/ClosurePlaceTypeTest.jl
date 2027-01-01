# The types of two closures of one place in the text are one type when Julia gives one type to them. Each call is compared with stock Julia.

load_helpers("CallComparison", "ClosurePlaceProgram", "LanguageRun", "LanguageText")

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
