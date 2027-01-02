# Random programs with variables that have a value only on some paths, and with `@isdefined`. Stock Julia runs the same programs.

load_helpers("LibraryCalls")

using Random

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
