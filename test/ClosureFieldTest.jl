# The variables from outside that a closure uses are its fields, as in Julia. Each call is compared with stock Julia: the names in their order, how many there are, the questions about one name, and
# the values. Where Julia keeps a variable in a `Core.Box`, its value would be the box, so the run ends there.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

const CLOSURE_FIELD_PROGRAM = """
    struct Entry
        name::String
        action
    end
    struct Sized
        size::Int
    end
    function hide(value)::Any
        return value
    end
    function each(compute, items)
        for item in items
            compute(item)
        end
        return nothing
    end
    function tell_value(value)::String
        if value isa Function
            return "a function"
        end
        return string(typeof(value), " ", value)
    end
    # Everything about the fields of a closure without their values.
    function tell_names(closure)::String
        names = fieldnames(typeof(closure))
        text = string(names, length(names), fieldcount(typeof(closure)), names == propertynames(closure))
        for name in fieldnames(typeof(closure))
            text = string(text, " ", name, isdefined(closure, name), hasfield(typeof(closure), name), hasproperty(closure, name))
        end
        for index in 0:fieldcount(typeof(closure)) + 1
            text = string(text, isdefined(closure, index))
        end
        return string(text, isdefined(closure, :missing_one), hasfield(typeof(closure), :missing_one), hasproperty(closure, :missing_one))
    end
    function tell_values(closure)::String
        text = ""
        for name in fieldnames(typeof(closure))
            text = string(text, name, "=", tell_value(getfield(closure, name)), "=", tell_value(getproperty(closure, name)), " ")
        end
        for index in 1:fieldcount(typeof(closure))
            text = string(text, tell_value(getfield(closure, index)), " ")
        end
        return text
    end
    function tell(closures::Vector{Any})::String
        text = ""
        for closure in closures
            text = string(text, tell_names(closure), " ", tell_values(closure))
        end
        return text
    end
    function tell_boxed(closures::Vector{Any})::String
        text = ""
        for closure in closures
            text = string(text, tell_names(closure), " ")
        end
        return text
    end
    # A walk through the fields of each value, as a program does it that knows none of the types.
    function walk(value)::String
        text = ""
        for name in fieldnames(typeof(value))
            text = string(text, name, "(", walk(getfield(value, name)), ")")
        end
        return text
    end

    function give_locals(z)
        c = 1
        a = "a"
        b = 2.5
        return Any[() -> (a, b, c, z), () -> (z, c), () -> b, () -> 5]
    end
    function give_loop(z)
        out = Any[]
        c = 1
        a = 2
        for i in 1:2
            q = i
            p = 2
            push!(out, () -> (p, i, q, a, z, c))
        end
        return out
    end
    function give_inner(z)
        a = 1
        b = 2
        a2 = 3
        f = x -> (y -> (z, y, x, b, a, a2))
        return Any[f, f(1)]
    end
    function give_deep(z)
        a = 1
        f = x -> begin
            b = 2
            g = y -> begin
                w = 1
                return () -> (w, x, y, z, a, b)
            end
            return g
        end
        return Any[f, f(1), f(1)(5)]
    end
    function give_catch(z)
        out = Any[]
        try
            t = 1
            u = 2
            push!(out, () -> (u, t, z))
            error("end")
        catch fault
            m = 1
            n = 2
            push!(out, () -> (m, n, z))
        end
        w = 1
        push!(out, () -> (w, z))
        return out
    end
    function give_parts(z)
        a, b = z, 2
        c, d = 1, "d"
        return Any[() -> (a, b, c, d)]
    end
    function give_local_functions(z)
        g(n) = n + z
        h = 1
        k(n) = g(n) + h
        return Any[() -> (g, h, k), k]
    end
    function give_loop_parts(z)
        out = Any[]
        for (i, j) in [(1, 2)]
            k = j
            push!(out, () -> (k, j, i))
        end
        return out
    end
    function give_while(z)
        out = Any[]
        count = 1
        while count > 0
            b = z
            a = 1
            push!(out, () -> (a, b))
            count = count - 1
        end
        return out
    end
    function give_loops(z)
        out = Any[]
        c = 1
        for i in 1:1
            b = 1
            for j in 1:1
                a = 1
                push!(out, () -> (a, b, c, i, j))
            end
        end
        return out
    end
    function give_argument_parts(z)
        f = ((a, b), c) -> begin
            m = 1
            n = 2
            return () -> (n, m, c, b, a, z)
        end
        return Any[f, f((1, "b"), 3)]
    end
    function give_branch(z)
        out = Any[]
        if z > 0
            b = 1
            a = 1
            push!(out, () -> (a, b, z))
        end
        c = 1
        push!(out, () -> c)
        return out
    end
    function give_after_continue(z)
        out = Any[]
        for i in 1:2
            if i == 1
                continue
            end
            x = i
            push!(out, () -> (x, z))
        end
        return out
    end
    function give_keywords(z, y; k = 1, j = "j")
        return Any[() -> (z, y, k, j)]
    end
    function give_type(type::Type)
        return Any[unused -> string(type)]
    end
    function give_parameter(value::T) where {T}
        return Any[x -> (x isa T, value), x -> x isa T]
    end
    function give_kinds(z)
        value = hide((1, "a"))
        pair = (1, "b")
        parts = (width = 1, height = "c")
        list = [1, 2]
        none = nothing
        letter = 'c'
        symbol = :symbol
        small = Int32(3)
        yes = true
        return Any[() -> (value, pair, parts, list), () -> (none, letter, symbol, small, yes)]
    end
    function give_do(z)
        out = Any[]
        each([1, 2]) do item
            double = 2 * item
            push!(out, () -> (double, item, z))
        end
        return out
    end
    function give_default(z)
        f = (x, y = z) -> x + y + z
        return Any[f]
    end
    function give_finally(z)
        out = Any[]
        try
            a = 1
            push!(out, () -> a)
        finally
            b = 2
            push!(out, () -> (b, z))
        end
        return out
    end
    function give_capitals(z)
        a = 1
        Z = 2
        ab = 3
        a2 = 4
        A_1 = 5
        a! = 6
        return Any[() -> (a, A_1, Z, ab, a2, a!, z)]
    end
    function give_functions(z)
        return Any[x -> x, hide, tell_names]
    end

    # Julia keeps a variable of each of these closures in a box.
    function give_two_places(z)
        x = 1
        y = 1
        x = 2
        w = 1
        return Any[() -> (x, y, w)]
    end
    function give_both_ways(z)
        if z > 0
            a = 1
        else
            a = 2
        end
        return Any[() -> (a, z)]
    end
    function give_other_branch(z)
        if z > 0
            a = 1
        else
            return Any[]
        end
        return Any[() -> a]
    end
    function give_changed_argument(z)
        if z > 0
            z = 2
        end
        return Any[() -> z]
    end
    function give_later(z)
        x = 1
        first = () -> x
        x = 2
        return Any[first, () -> x]
    end
    function give_counter(z)
        n = 0
        count = () -> begin
            n = n + z
            return n
        end
        return Any[count]
    end
    # A local function that uses its own name is a field of itself.
    function give_itself(z)
        zeta = z
        function count_down(n)::Int
            if n == 0
                return zeta
            end
            return count_down(n - 1)
        end
        function is_even(n)::Bool
            if n == 0
                return true
            end
            return !is_even(n - 1)
        end
        return Any[count_down, is_even]
    end
    function give_changed_inside(z)
        x = 1
        f = () -> begin
            x = 2
            y = x
            return () -> (x, y)
        end
        return Any[f, f()]
    end
    function give_after_try(z)
        a = 1
        try
            a = 2
        catch
        end
        return Any[() -> a]
    end
    function give_sum(z)
        x = 1
        for i in 1:2
            x = x + i
        end
        return Any[() -> (z, x)]
    end

    function make_step(size::Int, title::String)
        return step -> string(title, size, step)
    end
    function make_counter(size::Int)
        count = 0
        return () -> begin
            count = count + size
            return count
        end
    end
    function list_generic(closure::T)::String where {T}
        return string(fieldcount(T), fieldnames(T), hasfield(T, :size), hasfield(T, :title))
    end
    function read_generic(closure::T, name::Symbol)::String where {T}
        if !hasfield(T, name)
            return "none"
        end
        return string(getfield(closure, name))
    end
    function read_property(closure, name::Symbol)::String
        return string(getproperty(closure, name))
    end
    function read_known()::String
        closure = make_step(3, "a")
        text = string(fieldcount(typeof(closure)), fieldnames(typeof(closure)), propertynames(closure), hasfield(typeof(closure), :size), isdefined(closure, :title), isdefined(closure, 3))
        for name in fieldnames(typeof(closure))
            text = string(text, name, "=", getfield(closure, name), ";")
        end
        return string(text, closure.size, closure.title, getfield(closure, :title), getfield(closure, 1), getfield(closure, 2), closure(1))
    end
    function read_own()::String
        size = 3
        title = "a"
        closure = step -> string(title, size, step)
        text = string(fieldnames(typeof(closure)), closure.size)
        for name in fieldnames(typeof(closure))
            text = string(text, name, "=", getfield(closure, name), ";")
        end
        return text
    end
    function read_counter(closure)::String
        return string(fieldnames(typeof(closure)), hasfield(typeof(closure), :count), isdefined(closure, :count), isdefined(closure, 1), closure(), closure(), getfield(closure, hide(:size)::Symbol))
    end
    function describe(compute)::String
        try
            return string(compute())
        catch fault
            if fault isa FieldError
                return string("FieldError ", fault.field)
            elseif fault isa BoundsError
                return string("BoundsError ", fault.i)
            end
            return "another"
        end
    end
    function read_missing(closure)::String
        return string(describe(() -> getfield(closure, hide(:depth)::Symbol)), describe(() -> getfield(closure, hide(3)::Int)), describe(() -> getproperty(closure, hide(:depth)::Symbol)))
    end
    """

const CLOSURE_FIELD_CALLS = [
    ["tell($name(1))" for name in ("give_locals", "give_loop", "give_inner", "give_deep", "give_catch", "give_parts", "give_local_functions", "give_loop_parts", "give_while", "give_loops",
                                   "give_argument_parts", "give_branch", "give_after_continue", "give_parameter", "give_kinds", "give_do", "give_default", "give_finally", "give_capitals", "give_functions")]...,
    "tell(give_keywords(1, 2))", "tell(give_keywords(1, 2; j = 5))", "tell(give_type(Int))", "tell(give_type(Vector{Int}))", "tell(give_parameter(hide(\"a\")))",
    ["tell_boxed($name(1))" for name in ("give_two_places", "give_both_ways", "give_other_branch", "give_changed_argument", "give_later", "give_counter", "give_itself", "give_changed_inside",
                                         "give_after_try", "give_sum")]...,
    "read_known()", "read_own()", "read_counter(make_counter(3))", "read_counter(hide(make_counter(3)))", "list_generic(make_step(3, \"a\"))", "list_generic(hide(make_step(3, \"a\")))",
    "list_generic(hide)", "read_generic(hide(make_step(3, \"a\")), :title)", "read_generic(make_step(3, \"a\"), :size)", "read_generic(hide(make_step(3, \"a\")), :depth)",
    "read_property(hide(make_step(3, \"a\")), :title)", "read_property(make_step(3, \"a\"), :size)", "read_missing(make_step(3, \"a\"))", "read_missing(hide(make_step(3, \"a\")))",
    "walk(Entry(\"a\", make_step(3, \"a\")))", "walk(Entry(\"a\", give_deep(1)[3]))"]

@testset "the variables that a closure uses are its fields, in the order of their names" begin
    text, runs = make_call_program(CLOSURE_FIELD_PROGRAM, CLOSURE_FIELD_CALLS)
    @test find_errors(ask_about(text)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test [CLOSURE_FIELD_CALLS[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; settings...)] == []
    end
end

# Julia puts the block of a closure with keywords into a second function, which is the first field. Its name has a number that Julia counts, so no comparison can have the names.
const KEYWORD_CLOSURE_PROGRAM = CLOSURE_FIELD_PROGRAM * """
    function give_keyword_closures(a, b, c)
        function descend(x; k = 1)::Any
            if x > 0
                return descend(x - 1; k = k)
            end
            return k
        end
        function descend_from(x; k = b)::Any
            if x > 0
                return descend_from(x - 1; k = k) + a
            end
            return k
        end
        out = Any[descend, descend_from, (x; k = b) -> x + a + k, (x; k) -> x + a + k, (x; k = 1, rest...) -> x + a + k, (x; k = 1) -> x + k, (x, y = c; k = b) -> x + a + k + y,
                  (; k = b) -> a, (x; k = 1) -> (y -> x + y + a + k), (x, y = x; k = y + c) -> x + k + c, (x; k::Any = b) -> a, (x; k = c, w = k + a) -> a, x -> ((y; k = x + b) -> x + y + a + k)]
        push!(out, out[9](1))
        push!(out, out[13](1))
        return out
    end
    function give_boxed_keywords(a)
        n = 0
        first = (x; k = n) -> begin
            n = n + x
            return k
        end
        second = (x; k = a) -> begin
            n = n + x
            return k
        end
        return Any[first, second]
    end
    function tell_fields(closure)::String
        text = string(fieldcount(typeof(closure)))
        for name in (:a, :b, :c, :k, :n, :w, :x, :y, :descend, :descend_from)
            text = string(text, " ", name, hasfield(typeof(closure), name), hasproperty(closure, name), isdefined(closure, name))
            if name != :n
                text = string(text, describe(() -> getfield(closure, name)), describe(() -> getproperty(closure, name)))
            end
        end
        for index in 0:fieldcount(typeof(closure)) + 1
            text = string(text, " ", isdefined(closure, index))
        end
        return text
    end
    function tell_place(number::Int)::String
        closure = give_keyword_closures(1, 2, 3)[number]
        text = tell_fields(closure)
        for index in 2:fieldcount(typeof(closure))
            text = string(text, " ", getfield(closure, index))
        end
        return text
    end
    function read_known_keywords()::String
        a = 1
        b = 2
        closure = (x; k = b) -> x + a + k
        return string(closure.b, fieldcount(typeof(closure)), hasfield(typeof(closure), :a), hasfield(typeof(closure), :b), getfield(closure, 2), describe(() -> getfield(closure, hide(:a)::Symbol)))
    end
    """

@testset "a closure with keywords has a second function and the variables of its default values as its fields" begin
    calls = [["tell_place($number)" for number in 1:15]..., "tell_fields(give_boxed_keywords(1)[1])", "tell_fields(give_boxed_keywords(1)[2])", "read_known_keywords()"]
    text, runs = make_call_program(KEYWORD_CLOSURE_PROGRAM, calls)
    @test find_errors(ask_about(text)) == []
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test [calls[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; settings...)] == []
    end
    program = KEYWORD_CLOSURE_PROGRAM * """
        function run_stop(text::String)
            closure = give_keyword_closures(1, 2, 3)[3]
            try
                if text == "the names"
                    return string(fieldnames(typeof(closure)))
                elseif text == "the names of the properties"
                    return string(propertynames(closure))
                end
                return string(getfield(closure, hide(1)::Int))
            catch fault
                return "a catch"
            end
        end
        """
    closure = "closure 3 of give_keyword_closures(Any, Any, Any)"
    results = run_calls(compile_program(program), ["run_stop" => text for text in ("the names", "the names of the properties", "the second function")])
    @test [result.text for result in results] == fill("the language does not have all fields of $closure", 3)
    @test all(result -> result.outcome == Giulia.stopped, results)
end

@testset "a run ends where Julia has a box, and where the code would have another type than the variable" begin
    program = CLOSURE_FIELD_PROGRAM * """
        function run_stop(text::String)
            try
                if text == "a box"
                    return string(getfield(hide(make_counter(3)), hide(:count)::Symbol))
                elseif text == "a box of a known closure"
                    return string(getfield(make_counter(3), hide(:count)::Symbol))
                elseif text == "a box by its number"
                    return string(getfield(hide(make_counter(3)), hide(1)::Int))
                elseif text == "the property in a box"
                    return string(getproperty(hide(make_counter(3)), hide(:count)::Symbol))
                elseif text == "a name in the text"
                    return string(hide(make_step(3, "a")).size)
                elseif text == "a symbol in the text"
                    return string(getfield(hide(make_step(3, "a")), :size))
                elseif text == "the type of a field"
                    return string(fieldtype(typeof(hide(make_step(3, "a"))), hide(:size)::Symbol))
                elseif text == "a write"
                    setfield!(hide(make_step(3, "a")), hide(:size)::Symbol, 4)
                end
                return tell_values(give_itself(1)[1])
            catch fault
                return "a catch"
            end
        end
        """
    counter, step = "closure 1 of make_counter(Int)", "closure 1 of make_step(Int, String)"
    stops = ["a box" => "the language does not have the field count of $counter",
             "a box of a known closure" => "the language does not have the field count of $counter",
             "a box by its number" => "the language does not have the field count of $counter",
             "the property in a box" => "the language does not have the field count of $counter",
             "a name in the text" => "the language does not have the field size of $step",
             "a symbol in the text" => "the language does not have the field size of $step",
             "the type of a field" => "the field size of $step can have another type in Julia, so `fieldtype` does not give it",
             "a write" => "$step is no `mutable struct`, so `setfield!` can not change its fields",
             "itself" => "the language does not have the field count_down of closure 1 of give_itself(Any)"]
    results = run_calls(compile_program(program), ["run_stop" => first(stop) for stop in stops])
    @test [first(stop) => result.text for (stop, result) in zip(stops, results)] == stops
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# This test has no comparison with stock Julia, which gives `1;2;` for `call_argument`: it copies the variable into each closure, but not when `z = 0` stands before the loop.
@testset "the closures of all passes of a loop share a variable of the function" begin
    program = CLOSURE_FIELD_PROGRAM * """
        function call_all(closures::Vector{Any})::String
            text = ""
            for closure in closures
                text = string(text, closure(), ";")
            end
            return text
        end
        function make_argument(z)
            out = Any[]
            for i in 1:2
                z = i
                push!(out, () -> z)
            end
            return out
        end
        function make_first_value()
            z = 0
            out = Any[]
            for i in 1:2
                z = i
                push!(out, () -> z)
            end
            return out
        end
        function run_shared(text::String)
            if text == "argument"
                return call_all(make_argument(5))
            elseif text == "first value"
                return call_all(make_first_value())
            end
            return tell_values(make_argument(5)[1])
        end
        """
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        results = run_calls(compile_program(program; settings...), ["run_shared" => "argument", "run_shared" => "first value", "run_shared" => "the field"])
        @test [result.text for result in results] == ["2;2;", "2;2;", "the language does not have the field z of closure 1 of make_argument(Any)"]
    end
end

@testset "the checker of the fields of a closure" begin
    find_messages(body) = last.(find_errors(ask_about(CLOSURE_FIELD_PROGRAM * "function read()\n$body\nend\n")))
    @test find_messages("return make_step(3, \"a\").size") == []
    @test find_messages("return make_counter(3).count") ==
          ["the language does not have the field count of Closure {1, make_counter(Int)}, because Julia keeps the variable in a `Core.Box`"]
    @test find_messages("return fieldtype(typeof(make_step(3, \"a\")), :size)") == ["`fieldtype` takes no type of a function"]
    @test find_messages("a = 1\nb = 2\nclosure = (x; k = b) -> x + a + k\nreturn closure.b") == []
    @test find_messages("a = 1\nb = 2\nclosure = (x; k = b) -> x + a + k\nreturn closure.a") == ["Closure {1, read()} has no field a"]
end
