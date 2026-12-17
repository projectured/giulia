using Giulia: edit_branch!, edit_program, write_program

load_helpers("Example", "NamedProgram", "StoreUse")

make_function(name, value) = "function $name()\n return $value\nend"

"Set or delete functions without arguments that return a number: `edit!(store, branch, :f => 1, :g => nothing)`."
function edit!(store, branch, values...)
    text = join((make_function(name, value) for (name, value) in values if value !== nothing), '\n')
    return edit_branch!(store, branch) do checked
        edit_program(checked) do bound
            isempty(text) || Compiler.set_text!(bound, text, "")
            foreach(((name, value),) -> value === nothing && Compiler.delete_thing!(bound, "$name"), values)
        end
    end
end

"The number that each function of a branch returns."
get_values(store, branch) =
    Dict(Symbol(definition.name) => parse(Int, match(r"return (-?\d+)", definition.text)[1]) for definition in values(get_named_program(store, branch).definitions))

find_conflicts(action) =
    try
        action()
        String[]
    catch exception
        exception isa MergeException || rethrow()
        [conflict.slot for conflict in exception.conflicts]
    end

@testset "merge" begin
    "Call a function with a store where `a` and `b` start from `main` with f = 1, g = 1 and h = 1."
    function with_branches(action)
        with_store() do store
            edit!(store, "main", :f => 1, :g => 1, :h => 1)
            create_branch!(store, "a", "main")
            create_branch!(store, "b", "main")
            action(store)
        end
    end

    @testset "a function that one branch changed" begin
        with_branches() do store
            edit!(store, "a", :f => 2, :g => nothing, :i => 2)
            edit!(store, "b", :h => 3, :j => 3)
            number = merge_branch!(store, "b", "a")
            @test get_values(store, "a") == Dict(:f => 2, :h => 3, :i => 2, :j => 3)
            @test get_values(store, "b") == Dict(:f => 1, :g => 1, :h => 3, :j => 3)
            @test merge_branch!(store, "b", "a") == number            # the branch holds the edits
            @test merge_branch!(store, "a", "main") == number         # only the branch moves
            @test merge_branch!(store, "main", "a") == number
            @test get_program_number(store, "main") == number
        end
    end

    @testset "a function that both branches changed" begin
        with_branches() do store
            edit!(store, "a", :f => 2, :g => 2, :h => nothing)
            edit!(store, "b", :f => 3, :g => 2, :h => 3)
            number = get_program_number(store, "a")
            @test find_conflicts(() -> merge_branch!(store, "b", "a")) == ["f()", "h()"]
            @test get_program_number(store, "a") == number
            resolutions = Resolutions(make_function("f", 5), ["h()"])
            merge_branch!(store, "b", "a"; resolutions)
            @test get_values(store, "a") == Dict(:f => 5, :g => 2)
            @test !contains(write_program(get_checked_program(store, "a")), "function h")          # `a` deleted the function too
            merge_branch!(store, "a", "b")
            @test get_values(store, "b") == Dict(:f => 5, :g => 2)
        end
    end

    @testset "an edit that a branch undoes is no edit" begin
        with_branches() do store
            edit!(store, "a", :f => 2)
            edit!(store, "a", :f => 1)
            edit!(store, "b", :f => 3)
            merge_branch!(store, "b", "a")
            @test get_values(store, "a")[:f] == 3
        end
    end

    @testset "two resolutions of one conflict are a conflict" begin
        with_branches() do store
            edit!(store, "a", :f => 2)
            edit!(store, "b", :f => 3)
            create_branch!(store, "c", "a")
            create_branch!(store, "d", "b")
            merge_branch!(store, "b", "c"; resolutions = Resolutions(make_function("f", 2), []))
            merge_branch!(store, "a", "d"; resolutions = Resolutions(make_function("f", 3), []))
            # `c` and `d` share two programs, `a` and `b`, and each one alone hides the conflict.
            @test find_conflicts(() -> merge_branch!(store, "c", "d")) == ["f()"]
        end
    end

    @testset "random merges lose no edit" begin
        random = MersenneTwister(3)
        merge_count = conflict_count = 0
        for _ in 1:30
            with_store() do store
                branches = ["main", "a", "b", "c", "d"]
                value = 0
                origins = Dict(0 => edit!(store, "main", :f => 0, :g => 0, :h => 0))        # each value with the program that gave it
                foreach(branch -> create_branch!(store, branch, "main"), branches[2:end])
                for _ in 1:80
                    if rand(random) < 0.5
                        value += 1
                        origins[value] = edit!(store, rand(random, branches), rand(random, [:f, :g, :h]) => value)
                        continue
                    end
                    source, target = rand(random, branches), rand(random, branches)
                    before = Dict(side => get_values(store, side) for side in (source, target))
                    ancestors = Dict(side => find_ancestors(store, get_program_number(store, side)) for side in (source, target))
                    conflicts = find_conflicts(() -> merge_branch!(store, source, target))
                    after = get_values(store, target)
                    conflict_count += !isempty(conflicts)
                    merge_count += isempty(conflicts)
                    if !isempty(conflicts)
                        @test after == before[target]
                        continue
                    end
                    for name in (:f, :g, :h), (side, other) in ((source, target), (target, source))
                        # A side loses its value only to a side that was made from this value.
                        lost = before[side][name]
                        after[name] == lost && continue
                        @test haskey(ancestors[other], origins[lost]) && after[name] == before[other][name]
                    end
                end
            end
        end
        @test merge_count > 300 && conflict_count > 100
    end

    "A store with a program in `main`, where `a` and `b` start, and a function that gives a branch an edit with a command."
    function with_program(action, text)
        with_store() do store
            edit(branch, command, parameters...; input = "") =
                edit_branch!(checked -> edit_program(Giulia.make_edit(command, collect(String, parameters), input), checked), store, branch)
            edit("main", "set"; input = text)
            create_branch!(store, "a", "main"), create_branch!(store, "b", "main")
            action(store, edit)
        end
    end
    show(store, branch) = write_program(get_checked_program(store, branch))
    find_errors(store, branch) = (checked = get_checked_program(store, branch); sort!([hide_numbers(error.message) for slot in keys(checked.checks) for error in Giulia.describe_errors(checked, slot)]))
    describe(action) = try (action(); []) catch exception; exception isa MergeException || rethrow(); map(Giulia.describe_conflict, exception.conflicts) end

    @testset "a new name in one branch, and a new caller in the other one" begin
        for writes_another in (false, true)
            with_program(EXAMPLE) do store, edit
                edit("a", "rename", "wrap", "turn")
                writes_another && edit("a", "set"; input = "function wrap(position::Int)\n    return 1\nend")
                edit("b", "set"; input = "function turn_back(position::Int)\n    return wrap(position) - 1\nend")
                merge_branch!(store, "b", "a")
                @test contains(show(store, "a"), "return turn(position) - 1") && isempty(find_errors(store, "a"))
                merge_branch!(store, "a", "b")
                @test show(store, "a") == show(store, "b")
            end
        end
    end

    @testset "each part of a thing has its own version" begin
        text = "struct State\n    speed::Int\nend\n\nfunction wrap(state::State)\n    return state.speed\nend\n"
        with_program(text) do store, edit
            # The name, the name of a field, the place, and the content.
            edit("a", "rename", "wrap", "turn"), edit("a", "rename", "State.speed", "velocity"), edit("a", "move", "State", "motion.gl")
            edit("b", "set"; input = "function wrap(state::State)\n    return state.speed + state.size\nend\nstruct State\n    speed::Int\n    size::Int\nend")
            edit("b", "rename", "State", "Body")
            merge_branch!(store, "b", "a")
            @test show(store, "a") == "function turn(state::Body)\n    return state.velocity + state.size\nend\n\nstruct Body\n    velocity::Int\n    size::Int\nend\n"
        end
        with_program(text) do store, edit
            edit("a", "rename", "wrap", "turn"), edit("a", "move", "State", "a.gl"), edit("a", "rename", "State.speed", "pace")
            edit("b", "rename", "wrap", "spin"), edit("b", "move", "State", "b.gl"), edit("b", "rename", "State.speed", "pace")
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "turn", part = "name", from = "spin", into = "turn")]
            # A text with the name and the number decides.
            number = only(thing for (thing, name) in get_program(store, "a").names if name == "turn")
            merge_branch!(store, "b", "a"; resolutions = Resolutions("function var\"spin$number\" end", []))
            @test contains(show(store, "a"), "function spin(state::State)\n    return state.pace")
            @test sort!([name for name in values(get_program(store, "a").names) if endswith(name, ".gl")]) == ["a.gl", "b.gl", "main.gl"]
            place = Giulia.get_group(get_program(store, "a"), only(thing for (thing, name) in get_program(store, "a").names if name == "State"))
            @test get_program(store, "a").names[place] == "a.gl"                                      # the place of the target holds
        end
    end

    @testset "one branch deletes what the other one uses" begin
        with_program(EXAMPLE) do store, edit
            edit("a", "delete", "wrap")
            edit("b", "set"; input = "function use()\n    return wrap(1)\nend")
            merge_branch!(store, "b", "a")
            @test find_errors(store, "a") == fill("wrap~ was deleted", 3)
            # The other way gives the same.
            merge_branch!(store, "a", "b")
            @test show(store, "a") == show(store, "b")
        end
        with_program("const A = 1") do store, edit
            # A group goes only when nothing is in it.
            edit("a", "move", "A", "other.gl"), edit("a", "delete", "main.gl")
            edit("b", "set"; input = "const B = 2")
            merge_branch!(store, "a", "b")
            @test Giulia.show_text(get_checked_program(store, "b"), only(Giulia.find_things(get_checked_program(store, "b"), "main.gl"))) == "const B = 2\n"
            merge_branch!(store, "main", "a"), merge_branch!(store, "b", "a")
            @test show(store, "a") == show(store, "b")
        end
        with_program(EXAMPLE) do store, edit
            # A new method needs its function, and a new content is a conflict.
            edit("a", "delete", "wrap")
            edit("b", "set"; input = "function wrap(position::Bool)\n    return 1\nend")
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), "function wrap(position::Bool)") && !contains(show(store, "a"), "function wrap(position::Int)")
            edit("main", "delete", "State")
            edit("b", "set"; input = "struct State\n    position::Int\nend")
            @test [(conflict.slot, conflict.part, conflict.from === nothing) for conflict in describe(() -> merge_branch!(store, "main", "b"))] == [("State", "content", true)]
            merge_branch!(store, "main", "b"; resolutions = Resolutions("", ["State"]))
            @test !contains(show(store, "b"), "struct State")
        end
    end

    @testset "both branches make something with the same name" begin
        with_program("function f(x::Int)\n    return x\nend") do store, edit
            # Two methods of one function with the same types are a conflict. Equal ones are not.
            method(type, value) = "function f(x::$type)\n    return $value\nend"
            edit("a", "set"; input = method("Bool", 1)), edit("b", "set"; input = method("Bool", 2))
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "f(Bool)", part = "content", from = method("Bool", 2), into = method("Bool", 1))]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(method("Bool", 3), []))
            @test contains(show(store, "a"), method("Bool", 3)) && count("function f(x::Bool)", show(store, "a")) == 1
            edit("main", "set"; input = method("Int32", 4)), edit("a", "set"; input = method("Int32", 4))
            merge_branch!(store, "main", "a")
            @test count("function f(x::Int32)", show(store, "a")) == 1
        end
        with_program("const A = 1") do store, edit
            # Two functions with one name both stay, and each caller means its own one.
            for (branch, value) in ("a" => 1, "b" => 2)
                edit(branch, "set"; input = "function help()\n    return $value\nend\nfunction use_$branch()\n    return help()\nend")
            end
            merge_branch!(store, "b", "a")
            text = show(store, "a")
            @test length(unique(match.match for match in eachmatch(r"help~\w+", text))) == 2 && isempty(find_errors(store, "a"))
            name = match(r"function use_b\(\)\n    return var\"(help~\w+)\"", text)[1]
            @test contains(text, "function var\"$name\"()\n    return 2\n")
            # `bind` and `delete` take one of them away.
            other = match(r"function use_a\(\)\n    return var\"(help~\w+)\"", text)[1]
            edit("a", "bind", name, other), edit("a", "delete", name)
            @test contains(show(store, "a"), "function use_b()\n    return help()\nend") && !contains(show(store, "a"), "~")
            # Both groups with one name are one group.
            edit("a", "set", "new.gl"; input = "const C = 1"), edit("b", "set", "new.gl"; input = "const D = 1")
            merge_branch!(store, "b", "a")
            @test count(==("new.gl"), values(get_program(store, "a").names)) == 1
        end
    end
end
