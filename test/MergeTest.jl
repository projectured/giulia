make_function(name, value) = "function $name()\n return $value\nend"

"Set or delete functions without arguments that return a number: `edit!(store, branch, :f => 1, :g => nothing)`."
edit!(store, branch, values...) =
    Giulia.edit_branch!(store, branch, Changes("$name()" => value === nothing ? nothing : only(read_definitions(make_function(name, value))) for (name, value) in values))

"The number that each function of a branch returns."
get_values(store, branch) =
    Dict(Symbol(definition.name) => parse(Int, match(r"return (-?\d+)", definition.text)[1]) for definition in values(get_program(store, branch).definitions))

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

    @testset "a slot that one branch changed" begin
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

    @testset "a slot that both branches changed" begin
        with_branches() do store
            edit!(store, "a", :f => 2, :g => 2, :h => nothing)
            edit!(store, "b", :f => 3, :g => 2, :h => 3)
            number = get_program_number(store, "a")
            @test find_conflicts(() -> merge_branch!(store, "b", "a")) == ["f()", "h()"]
            @test get_program_number(store, "a") == number
            resolutions = Changes("f()" => only(read_definitions(make_function("f", 5))), "h()" => nothing)
            merge_branch!(store, "b", "a"; resolutions)
            @test get_values(store, "a") == Dict(:f => 5, :g => 2)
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
            merge_branch!(store, "b", "c"; resolutions = Changes("f()" => only(read_definitions(make_function("f", 2)))))
            merge_branch!(store, "a", "d"; resolutions = Changes("f()" => only(read_definitions(make_function("f", 3)))))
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
                foreach(branch -> create_branch!(store, branch, "main"), branches[2:end])
                origins = Dict{Int,Int}()                             # each value with the program that gave it
                value = 0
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
                        lost = get(before[side], name, nothing)
                        lost === nothing || get(after, name, nothing) == lost && continue
                        lost === nothing || @test haskey(ancestors[other], origins[lost]) && after[name] == before[other][name]
                    end
                end
            end
        end
        @test merge_count > 300 && conflict_count > 100
    end
end
