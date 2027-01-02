# A variable that has a value only on some paths, and `@isdefined`. A read without a value throws an `UndefVarError`. Stock Julia runs the same programs.

load_helpers("CallComparison", "LibraryCalls", "LineCallComparison")

using Random

const LATE_METHODS = """
    struct Point
        x::Int
        y::String
    end
    describe_end(exception) = sprint(showerror, exception)
    function run_action(action, value)
        try
            return repr(action(value))
        catch exception
            return describe_end(exception)
        end
    end
    function open_value(value)::Any
        return value
    end
    function read_number(k::Int)
        if k > 1
            x = k
        end
        return x
    end
    function read_text(k::Int)
        if k > 1
            x = string("text ", k)
        end
        return string(x, "!")
    end
    function read_point(k::Int)
        if k > 2
            x = Point(k, string(k))
        elseif k > 1
            x = Point(0, "zero")
        end
        return (x.x, x.y)
    end
    function read_open(k::Int)
        if k > 2
            x::Any = "text"
        elseif k > 1
            x = 1
        end
        return x
    end
    function read_tuple(k::Int)
        k > 1 && ((x, y) = (k, "part"))
        return (y, x)
    end
    function read_float(k::Int)
        k > 1 && (x = k / 2)
        return x + 0.5
    end
    function add_to_missing(k::Int)
        for number in 1:k
            if number > 3
                total = 1
            end
            total += number
        end
        return k
    end
    function read_in_each_pass(k::Int)
        seen = Int[]
        for number in 1:k
            if number > 1
                push!(seen, @isdefined(newest) ? newest : -1)
            end
            newest = number
            push!(seen, newest)
        end
        return seen
    end
    function keep_over_passes(k::Int)
        local newest
        seen = Int[]
        for number in 1:k
            @isdefined(newest) && push!(seen, newest)
            newest = 10 * number
        end
        push!(seen, newest)
        return seen
    end
    function read_after_while(k::Int)
        local found
        place = 1
        while place < 5
            if place * k == 6
                found = place
                break
            end
            place += 1
        end
        return found
    end
    function read_after_try(k::Int)
        local x
        try
            k > 1 || error("too small")
            x = k
            k > 2 || error("still small")
            x = 10 * k
        catch
            k == 0 && return -1
        end
        return x
    end
    function read_in_catch(k::Int)
        local x
        try
            k > 1 || error("too small")
            x = string(k)
            error("always")
        catch
            return x
        end
    end
    function read_in_finally(k::Int, seen)
        local x
        try
            k > 1 || return 0
            x = k
        finally
            push!(seen, @isdefined(x))
            push!(seen, x)
        end
        return x
    end
    function list_finally(k::Int)
        seen = Any[]
        try
            push!(seen, read_in_finally(k, seen))
        catch exception
            push!(seen, describe_end(exception))
        end
        return seen
    end
    function throw_through_finally(k::Int)
        seen = Int[]
        try
            try
                if k > 1
                    x = k
                end
                push!(seen, x)
            finally
                push!(seen, 7)
            end
        catch exception
            push!(seen, exception isa UndefVarError ? 1 : 2)
            exception.var === :x && exception.scope === :local && push!(seen, 3)
        end
        return seen
    end
    function read_in_closure(k::Int)
        if k > 1
            x = k
        end
        read = () -> x + 1
        return read()
    end
    function read_beside_closure(k::Int)
        if k > 1
            x = k
            read = () -> x + 1
            k > 2 && return read()
        end
        return x
    end
    function give_in_closure(k::Int)
        local x
        give = value -> (x = value; nothing)
        k > 1 && give(k)
        return (@isdefined(x), x)
    end
    function read_own_variable(k::Int)
        read = limit -> begin
            if k > limit
                y = string(k)
            end
            return y
        end
        return read(1)
    end
    function call_missing_function(k::Int)
        if k > 1
            add(a) = a + k
        end
        return add(1)
    end
    function make_list(k::Int)
        if k > 1
            x = k
        end
        return [x + i for i in 1:3]
    end
    function read_by_type(value::T, k::Int) where {T}
        if value isa String
            x::Any = value
        elseif k > 1
            x = k
        end
        return x
    end
    function read_never(value)
        if value isa String
            x = value
        end
        return x
    end
    function read_before(k::Int)
        k > 1 && return y
        y = k
        return y
    end
    function ask_before(k::Int)
        early = @isdefined(y)
        y = k
        return (early, @isdefined(y), y)
    end
    function guard_by_question(k::Int)
        if k > 1
            x = k
        end
        if @isdefined(x) && x > 2
            return x
        end
        @isdefined(x) || return -1
        return 10 * x
    end
    function give_when_missing(k::Int)
        if k > 1
            x = "given"
        end
        if !@isdefined(x)
            x = "missing"
        end
        return x
    end
    function ask_in_closure(k::Int)
        local x
        ask = () -> @isdefined(x) ? x : 0
        first = ask()
        x = k
        return (first, ask())
    end
    function ask_about_names(value::T, k::Int = 3) where {T}
        for i in 1:1
            inner = i
        end
        return (@isdefined(value), @isdefined(k), @isdefined(T), @isdefined(Point), @isdefined(read_never), @isdefined(missing_name), @isdefined(inner), @isdefined String)
    end
    function call_when_defined(k::Int)
        if @isdefined(missing_function)
            return missing_function(k)
        end
        return @isdefined(read_before) ? read_before(k) : 0
    end
    function name_missing(k::Int)::Any
        try
            k > 1 && (count = k)
            return count
        catch exception
            return (exception.var, exception.scope)
        end
    end
    # A closure before the first value of its variable, in a method with a type parameter.
    function ask_by_type(value::T) where {T}
        ask(other) = @isdefined(kept) ? kept : string(other, "!")
        first = ask(value)
        kept = value
        return (first, ask(value), T)
    end
    function ask_in_two_closures(value::T) where {T}
        run_all = () -> begin
            ask = () -> @isdefined(kept) ? kept : -1
            first = ask()
            kept = value
            return (first, ask())
        end
        return run_all()
    end
    function read_by_type_too_early(value::T) where {T}
        read = () -> kept
        first = read()
        kept = value
        return first
    end
    # Each value of a `let` belongs to the scope around its variable.
    function name_first_value(k::Int)
        let first = (kept = k;), other = (own = 2;)
            first += other
        end
        return (@isdefined(kept) ? kept : -1, @isdefined(own))
    end
    function read_around_let(k::Int)
        found = let first = LIMIT, second = (kept = k; () -> kept)
            LIMIT = 2
            kept += LIMIT
            first + 10 * second()
        end
        return (found, LIMIT)
    end
    function change_by_first_value(k::Int)
        read = let first = (count = k; () -> count)
            count += 1
            first
        end
        count += 5
        return (read(), count)
    end
    function name_in_heads(k::Int)
        for i in (a = k; 1:a), j in (b = 2; 1:b)
        end
        while (c = k; false)
        end
        if false
        elseif (d = k; d > 0)
        end
        list = Int[i for i in (e = k; 1:e) for j in (f = 1; 1:f)]
        return (@isdefined(a), @isdefined(b), @isdefined(c), @isdefined(d), @isdefined(e), @isdefined(f), length(list))
    end
    const LIMIT = 7
    """

const LATE_CALLS = ["read_number", "read_text", "read_point", "read_open", "read_tuple", "read_float", "add_to_missing", "read_in_each_pass", "keep_over_passes", "read_after_while", "read_after_try", "read_in_catch",
                    "list_finally", "throw_through_finally", "read_in_closure", "read_beside_closure", "give_in_closure", "read_own_variable", "call_missing_function", "make_list", "read_before", "ask_before",
                    "guard_by_question", "give_when_missing", "ask_in_closure", "ask_about_names", "call_when_defined", "name_missing", "read_never", "ask_by_type", "ask_in_two_closures",
                    "read_by_type_too_early", "name_first_value", "read_around_let", "change_by_first_value", "name_in_heads"]

@testset "a read of a variable without a value is an `UndefVarError`, as in stock Julia" begin
    calls = ["run_action($name, $k)" for name in LATE_CALLS for k in 0:3]
    append!(calls, ["run_action($name, open_value($k))" for name in LATE_CALLS for k in (1, 3)])
    append!(calls, ["run_action(k -> read_by_type($value, k), $k)" for value in ("\"a\"", "2.5", "open_value(2.5)", "open_value(\"b\")") for k in 1:2])
    append!(calls, ["describe_end(UndefVarError(:x, :local))", "UndefVarError(:x, :local).var === :x"])
    @test compare_bodies(CALL_LIBRARY, LATE_METHODS, ["return string($call)" for call in calls]) == []
end

@testset "`@isdefined` of a type parameter that no argument gives" begin
    methods = """
        ask_parameter(values::Union{Nothing,Vector{T}}) where {T} = @isdefined(T)
        name_parameter(values::Union{Nothing,Vector{T}}) where {T} = @isdefined(T) ? string(T) : "none"
        open_value(value)::Any = value
        """
    unguarded = "function f(values::Union{Nothing,Vector{T}}) where {T}\n    return @isdefined(T) && T === Int ? \"Int\" : string(T)\nend\nfunction use(text::String)::String\n    return f(nothing)\nend\n"
    @test find_differences(unguarded, ["use" => ""]) == []
    @test compare_bodies(CALL_LIBRARY, methods, ["return string(ask_parameter([1]))", "return string(ask_parameter(nothing))", "return name_parameter([2.5])", "return name_parameter(nothing)",
                                                    "return string(ask_parameter(open_value([1])))", "return string(ask_parameter(open_value(nothing)))", "return name_parameter(open_value([2.5]))", "return name_parameter(open_value(nothing))"]) == []
end

"Random statements that give the variables `a`, `b` and `c` a value and read them, on paths that the argument `k` selects."
function write_random_block(random, depth, indent; is_scope = false)
    lines = String[]
    space = " "^indent
    add(text) = push!(lines, space * text)
    # The block of a loop, a `try` or a closure can have variables of its own, which start without a value in each pass.
    is_scope && rand(random, 1:3) == 1 && add("local $(rand(random, ["a", "b", "c", "a, b"]))")
    for _ in 1:rand(random, 1:4)
        name, other = rand(random, ["a", "b", "c"]), rand(random, ["a", "b", "c"])
        kind = depth == 0 ? rand(random, 1:6) : rand(random, 1:14)
        condition = "k > $(rand(random, 0:4))"
        if kind <= 2
            add("$name = $(rand(random, 1:9))")
        elseif kind == 3
            add("$name = $other + 1")
        elseif kind == 4
            add("push!(seen, $name)")
        elseif kind == 5
            add("push!(seen, @isdefined($name) ? $name : -1)")
        elseif kind == 6
            add("@isdefined($name) && $condition && push!(seen, $name)")
        elseif kind <= 8
            add("if $condition")
            append!(lines, write_random_block(random, depth - 1, indent + 1))
            if rand(random, Bool)
                add("else")
                append!(lines, write_random_block(random, depth - 1, indent + 1))
            end
            add("end")
        elseif kind == 9
            add("for i in 1:k")
            append!(lines, write_random_block(random, depth - 1, indent + 1; is_scope = true))
            rand(random, Bool) && add(" i > 2 && break")
            add("end")
        elseif kind == 10
            add("try")
            append!(lines, write_random_block(random, depth - 1, indent + 1; is_scope = true))
            add("catch")
            append!(lines, write_random_block(random, depth - 1, indent + 1; is_scope = true))
            add("end")
        elseif kind == 11
            add("run_closure(() -> begin")
            append!(lines, write_random_block(random, depth - 1, indent + 1; is_scope = true))
            add(" return 0")
            add("end)")
        elseif kind == 12
            add("let $name = $(rand(random, ["$(rand(random, 1:9))", "($other = $(rand(random, 1:9));)", "1, $other = 2", "1, d = ($other = 3;)"]))")
            append!(lines, write_random_block(random, depth - 1, indent + 1))
            add("end")
        else
            value = "($name = $(rand(random, 1:4)); $condition ? $name : 2)"
            add(rand(random, ["push!(seen, sum(Int[x for x in 1:$value]))", "push!(seen, sum(Int[$value + x for x in 1:k]))", "push!(seen, sum(Int[x + y for x in 1:2 for y in 1:$value]))", "foreach(x -> push!(seen, x), 1:$value)",
                              "$condition && $value > 1 && push!(seen, 50)", "push!(seen, $condition ? $value : 60)", "push!(seen, let d = $value; d + 1 end)"]))
            is_loop = rand(random, Bool)
            add(is_loop ? "for i in 1:$value" : "if $value > 1")
            append!(lines, write_random_block(random, depth - 1, indent + 1; is_scope = is_loop))
            add("end")
        end
    end
    return lines
end

@testset "random programs with variables that have no value on some paths" begin
    random = Xoshiro(1231)
    count = 80
    # Without the `local`, each name that a scope does not assign is one of the constants, so a variable in the wrong scope gives another number.
    methods = ["function change_$index(k::Int, seen::Vector{Int})\n" * (isodd(index) ? " local a, b, c\n" : "") * join(write_random_block(random, 3, 1), "\n") * "\n return 0\nend\n" for index in 1:count]
    head = """
        const a = 100
        const b = 200
        const c = 300
        run_closure(action) = (action(); nothing)
        function describe_run(change, k::Int)
            seen = Int[]
            try
                change(k, seen)
            catch exception
                return string(seen, " ", sprint(showerror, exception))
            end
            return string(seen)
        end
        """
    bodies = ["return string($(join(("describe_run(change_$index, $k)" for k in 0:4), ", \"; \", ")))" for index in 1:count]
    @test compare_bodies(CALL_LIBRARY, head * join(methods), bodies) == []
end

@testset "the check warns of the use of a type parameter that a call can leave without a type" begin
    program = ask_about("struct Holder{T}\n    value::Union{Nothing,T}\nend\nstruct Entry{K,V}\n    key::K\n    value::V\nend\nget_key_type(entries::Entry{K,V}...) where {K,V} = K\nask_key_type(entries::Entry{K,V}...) where {K,V} = @isdefined(K) ? K : Int\nmake_holder() = Holder(nothing)\n")
    @test find_errors(program) == []
    get_warnings(slot) = read_function(program, slot).warning_messages
    @test get_warnings("get_key_type(Vararg{Entry{#1,#2}})") == ["a call can leave K without a type, and this place uses it, so the run can stop there; `@isdefined(K)` says whether it has one"]
    @test get_warnings("ask_key_type(Vararg{Entry{#1,#2}})") == []
    @test get_warnings("make_holder()") == ["the values give T of Holder no type, and no braces behind Holder name it, so the run stops there"]
end

@testset "the check warns of a read of a variable that has no value on some path" begin
    text = "function read_number(k::Int)\n    if k > 1\n        x = k\n    end\n    return x + x\nend\nfunction read_with_question(k::Int)\n    if k > 1\n        x = k\n    end\n    return @isdefined(x) ? x : 0\nend\n"
    program = ask_about(text)
    @test find_errors(program) == []
    get_warnings(slot) = read_function(program, slot).warning_messages
    @test get_warnings("read_number(Int)") == ["a path reads x before it has a value, so the run can stop there; `@isdefined(x)` says whether it has one"]
    @test get_warnings("read_with_question(Int)") == []
end

@testset "a wrong name in the first value of a variable that a closure reads before it has the error of the name" begin
    find_messages(text) = last.(find_errors(ask_about(text)))
    @test find_messages("function read_first()\n    read = () -> kept\n    kept = compute_missing(1)\n    return read()\nend\n") == ["there is no function or struct compute_missing"]
    @test find_messages("function read_first(value::T) where {T}\n    read = () -> kept\n    kept = compute_missing(value)\n    return read()\nend\n") == ["there is no function or struct compute_missing"]
end
