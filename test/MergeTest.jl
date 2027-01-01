using Giulia: edit_branch!, edit_program, write_json, write_program

load_helpers("Example", "LoadComparison", "MergeComparison", "NamedProgram", "ServerUse", "StoreUse")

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

show_group(checked, name) = Giulia.show_text(checked, only(Giulia.find_things(checked, name)))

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

    @testset "a merge without a conflict refuses a decision" begin
        with_branches() do store
            edit!(store, "a", :f => 2)
            for (source, target, reason) in (("a", "main", "a has all edits of main"), ("main", "a", "a has all edits of main"))
                for resolutions in (Resolutions(make_function("f", 5), []), Resolutions("", ["f()"]))
                    number = get_program_number(store, target)
                    exception = try merge_branch!(store, source, target; resolutions) catch exception exception end
                    @test exception isa Giulia.RequestException && startswith(exception.message, "$reason already, so there is no conflict to decide; ")
                    @test get_program_number(store, target) == number
                end
            end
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
        for _ in 1:10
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
        @test merge_count > 110 && conflict_count > 40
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
    show(store, branch) = remove_group_lines(write_program(get_checked_program(store, branch)))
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

    @testset "a new name in one branch, and a closure with it in the other one" begin
        with_program("function get_size(x::Int)\n    return x\nend") do store, edit
            use = "function use(sizes::Vector{Int})\n    limit(x) = get_size(x) + 1\n    each(sizes) do x\n        y = get_size(x)\n        return y < limit(x)\n    end\n    return x -> get_size(x)\nend\n"
            edit("a", "rename", "get_size", "get_width")
            edit("b", "set"; input = use)
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), replace(use, "get_size" => "get_width"))
            # The new name is that of a variable in a closure, so each use of the function has its number.
            edit("a", "rename", "get_width", "y")
            merge_branch!(store, "a", "b")
            shown = show(store, "b")
            number = match(r"limit\(x\) = y([₀-₉]+)\(x\)", shown)[1]
            @test contains(shown, replace(use, "get_size" => "y$number")) && show(store, "a") == shown
        end
    end

    @testset "a new name in one branch, and a type with braces in the other one" begin
        with_program("abstract type Item end\n\nstruct Car <: Item\n    speed::Int\nend\n") do store, edit
            use = "function use(cars::Vector{Box{T}}, ::Type{Car}) where {T<:Item}\n    return Box{Car}(cars) isa Box{<:Car}\nend\n\nstruct Box{T<:Item}\n    value::T\nend\n\nconst Cars = Box{Car}\n"
            edit("a", "rename", "Car", "Truck"), edit("a", "rename", "Item", "Thing")
            edit("b", "set"; input = use)
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), replace(use, "{Car}" => "{Truck}", "<:Car" => "<:Truck", "Item" => "Thing"))
            # The new name is that of a type parameter, which hides the struct.
            edit("a", "rename", "Truck", "T")
            merge_branch!(store, "a", "b")
            @test occursin(r"Box\{T[₀-₉]+\}\(cars\) isa Box\{<:T[₀-₉]+\}", show(store, "b")) && show(store, "a") == show(store, "b")
        end
    end

    @testset "a method of a type in braces" begin
        row = "struct Row{T}\n    items::Vector{T}\n    size::Int\nend\n\n"
        make = "function Row{T}(size::Int) where {T}\n    requires(size > 0)\n    return Row{T}(T[], size)\nend"
        with_program("struct Car\n    speed::Int\nend\n\n" * row * make * "\n\nfunction use()\n    return Row{Car}(3).size\nend") do store, edit
            # One branch gives the struct, a type and the type parameter new names, and the other one changes the condition and writes two more methods.
            edit("a", "rename", "Row", "List"), edit("a", "rename", "Car", "Truck")
            edit("a", "set"; input = replace(make, "Row" => "List", r"\bT\b" => "K"))
            edit("b", "set"; input = replace(make, "size > 0" => "size > 1"))
            edit("b", "set"; input = "function Row{Car}(text::String)\n    return Row{Car}(ncodeunits(text))\nend\n\nfunction Row{Vector{T}}(item::T) where {T}\n    return Row{Vector{T}}([[item]], 1)\nend")
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            shown = show(store, "a")
            @test all(text -> contains(shown, text), ("function List{K}(size::Int) where {K}\n    requires(size > 1)\n    return List{K}(K[], size)\nend", "function List{Truck}(text::String)\n    return List{Truck}(ncodeunits(text))\nend",
                                                      "function List{Vector{T}}(item::T) where {T}\n    return List{Vector{T}}([[item]], 1)\nend", "return List{Truck}(3).size"))
            merge_branch!(store, "a", "b")
            @test show(store, "b") == shown
            # Both branches change the same method, and each one names the type parameter in its own way.
            edit("a", "set"; input = "function List{K}(size::Int) where {K}\n    requires(size > 1)\n    return List{K}(K[], size + 1)\nend")
            edit("b", "set"; input = "function List{S}(size::Int) where {S}\n    requires(size > 1)\n    return List{S}(S[], size + 2)\nend")
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["List{#1}(Int)"]
        end
    end

    @testset "a type parameter in the parts of a method" begin
        first_text = "function get_first(list::Vector{T}, other::S) where {T, S<:T}\n    requires(list[1] isa T)\n    return other\nend"
        with_program(first_text) do store, edit
            # One branch gives the type parameters other names, and the other one changes the condition: the merge has both.
            edit("a", "set"; input = replace(first_text, r"\bT\b" => "K"))
            edit("b", "set"; input = replace(first_text, "isa T" => "isa Union{Nothing,T}"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "function get_first(list::Vector{K}, other::S) where {K, S<:K}\n    requires(list[1] isa Union{Nothing,K})\n")
        end
        with_program("function read(x::Int, y::T) where {T}\n    requires(x > 0)\n    return x\nend") do store, edit
            # One branch takes the type parameter away, and the other one uses it in a condition. The two do not fit, so they are a conflict.
            edit("a", "set"; input = "function read(x::Int, y)\n    requires(x > 0)\n    return x\nend")
            edit("b", "set"; input = "function read(x::Int, y::T) where {T}\n    requires(y isa T)\n    return x\nend")
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["read(Int, Any)"]
        end
        with_program("function read(x::Int; y::Int = 1)\n    requires(x > 0)\n    return x\nend") do store, edit
            # The same for a keyword.
            edit("a", "set"; input = "function read(x::Int)\n    requires(x > 0)\n    return x\nend")
            edit("b", "set"; input = "function read(x::Int; y::Int = 1)\n    requires(y > 0)\n    return x\nend")
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["read(Int)"]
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
            (; names, short_numbers) = get_program(store, "a")
            number = write_low(short_numbers[only(thing for (thing, name) in names if name == "turn")])
            merge_branch!(store, "b", "a"; resolutions = Resolutions("function spin$number end", []))
            @test contains(show(store, "a"), "function spin(state::State)\n    return state.pace")
            @test sort!([name for name in values(get_program(store, "a").names) if endswith(name, ".gl")]) == ["a.gl", "b.gl", "main.gl"]
            place = Giulia.get_group(get_program(store, "a"), only(thing for (thing, name) in get_program(store, "a").names if name == "State"))
            @test get_program(store, "a").names[place] == "a.gl"                                      # the place of the target holds
        end
        with_program(text) do store, edit
            # Both made the same edit, and one of them another one too.
            foreach(branch -> edit(branch, "set"; input = "struct State\n    speed::Bool\nend"), ("a", "b")), edit("b", "rename", "State", "Body")
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), "struct Body\n    speed::Bool\n")
        end
        with_program("const A = 1") do store, edit
            # An agent decides about each conflict. A conflict without a decision stays.
            edit("main", "set"; input = "struct State\n    speed::Int\nend\nfunction f()\n    return 1\nend\nfunction g()\n    return 1\nend")
            merge_branch!(store, "main", "a"), merge_branch!(store, "main", "b")
            for (branch, value) in ("a" => 2, "b" => 3)
                edit(branch, "rename", "State.speed", "speed$value"), edit(branch, "rename", "g", "g$value")
                edit(branch, "set"; input = make_function("f", value))
            end
            find_slots(text) = [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"; resolutions = Resolutions(text, [])))]
            struct_text = "struct State\n    speed3::Int\nend"
            @test sort!(find_slots("")) == ["State.speed2", "f()", "g2"]
            @test sort!(find_slots(make_function("f", 4))) == ["State.speed2", "g2"]
            @test sort!(find_slots(struct_text)) == ["f()", "g2"]
            @test sort!(find_slots(make_function("g2", 4))) == ["State.speed2", "f()"]               # a method decides about the name of its function
            @test_throws Giulia.ReadException merge_branch!(store, "b", "a"; resolutions = Resolutions("function f(", []))
            removed = Resolutions(make_function("f", 4), ["f()"])
            @test_throws Giulia.EditException("the text defines f(), and the command removes it") merge_branch!(store, "b", "a"; resolutions = removed)
            @test isempty(find_slots(join((struct_text, make_function("f", 4), make_function("g2", 4)), '\n')))
            @test all(text -> contains(show(store, "a"), text), (struct_text, "function f()\n    return 4\n", "function g2()\n    return 4\n"))
        end
        with_program("const A = 1") do store, edit
            # The comment of a group is no conflict between two branches: the one of the target holds.
            foreach(((branch, text),) -> edit(branch, "set", "main.gl"; input = "# $text\n\nconst A = 1"), ("a" => "one", "b" => "two"))
            merge_branch!(store, "b", "a")
            @test show_group(get_checked_program(store, "a"), "main.gl") == "# one\n\nconst A = 1\n"
        end
    end

    @testset "the conditions of a method are parts of their own" begin
        share = "function get_share(part::Int, whole::Int)\n    requires(0 <= part && part <= whole)\n    provides(share -> 0 <= share && share <= 100)\n" *
                "    return div(part * 100, whole)\nend"
        with_program(share) do store, edit
            # One branch changes the body, and the other one a condition: the merge has both.
            edit("a", "set"; input = replace(share, "part * 100" => "100 * part"))
            edit("b", "set"; input = replace(share, "share <= 100" => "share < 101"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "    provides(share -> 0 <= share && share < 101)\n    return 100 * part ÷ whole\n")
        end
        with_program(share) do store, edit
            # Both change the `requires`: a conflict of this part, which a text decides.
            edit("a", "set"; input = replace(share, "0 <= part && " => ""))
            edit("b", "set"; input = replace(share, "part <= whole" => "part < whole"))
            @test [(conflict.slot, conflict.part) for conflict in describe(() -> merge_branch!(store, "b", "a"))] == [("get_share(Int, Int)", "requires")]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(replace(share, "0 <= part && part <= whole" => "0 < part"), []))
            @test contains(show(store, "a"), "    requires(0 < part)\n")
        end
        with_program(share) do store, edit
            # One branch deletes the method, and the other one changes a condition: a conflict, as for a new body.
            edit("a", "delete", "get_share")
            edit("b", "set"; input = replace(share, "share <= 100" => "share < 101"))
            @test [(conflict.slot, conflict.part, conflict.into === nothing) for conflict in describe(() -> merge_branch!(store, "b", "a"))] ==
                  [("get_share(Int, Int)", "content", true)]
            @test [(conflict.slot, conflict.part, conflict.from === nothing) for conflict in describe(() -> merge_branch!(store, "a", "b"))] ==
                  [("get_share(Int, Int)", "content", true)]
        end
        with_program(share) do store, edit
            # The name of the result in one branch is a variable of the body in the other one. The definitions conflict, and each one reads.
            edit("a", "set"; input = replace(share, "    return div(part * 100, whole)" => "    rate = div(part * 100, whole)\n    return rate"))
            edit("b", "set"; input = replace(share, "share -> 0 <= share && share <= 100" => "rate -> 0 <= rate && rate <= 100"))
            conflicts = describe(() -> merge_branch!(store, "b", "a"))
            @test [(conflict.slot, conflict.part) for conflict in conflicts] == [("get_share(Int, Int)", "content")]
            @test contains(only(conflicts).from, "provides(rate ->") && contains(only(conflicts).into, "rate = part * 100 ÷ whole")
        end
        with_program("function f(x::Int)\n    requires(x == k)\n    return x\nend") do store, edit
            # A name that gets its thing in one branch is no edit of the condition.
            edit("a", "set"; input = "const k = 1")
            edit("b", "set"; input = "function f(x::Int)\n    requires(x == k + 1)\n    return x\nend")
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "    requires(x == k + 1)\n")
        end
    end

    @testset "the condition of a struct" begin
        list = "mutable struct List\n    items::Vector{Int}\n    count::Int\nend\n"
        keep(condition, name = "list") = "maintains(List, $name -> $condition)\n"
        with_program(list) do store, edit
            # Two new conditions of one struct are a conflict, because a struct has one.
            edit("a", "set"; input = keep("list.count <= length(list.items)"))
            edit("b", "set"; input = keep("0 <= list.count"))
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["maintains(List)"]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(keep("0 <= list.count && list.count <= length(list.items)"), []))
            @test contains(show(store, "a"), keep("0 <= list.count && list.count <= length(list.items)"))
        end
        with_program(list * keep("0 <= list.count")) do store, edit
            # A new name of a field changes no condition.
            edit("a", "rename", "List.count", "size")
            edit("b", "set"; input = keep("1 <= list.count"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), keep("1 <= list.size"))
        end
        with_program(list * keep("0 <= list.count")) do store, edit
            edit("a", "delete", "maintains(List)")
            edit("b", "set"; input = keep("1 <= list.count"))
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["maintains(List)"]
        end
        # The agent reads the condition of `a` with the new name of the field from `b`. The compiler does not check a condition of a struct with a type parameter, so the
        # name in the decision gets no number. The random comparison accepts it as the condition of `a`, but not with the name of another field.
        for (field, is_right) in (("width", true), ("count", false))
            with_program("struct Box\n    size::Int\n    count::Int\nend\nmaintains(Box, box -> box.size > 0)\n") do store, edit
                box = "struct Box{T}\n    width::T\n    count::Int\nend\n"
                make_condition(name, limit) = "maintains(Box, box -> box.$name > $limit)\n"
                edit("b", "rename", "Box.size", "width")
                edit("b", "set"; input = box * make_condition("width", 1))
                edit("a", "set"; input = "struct Box\n    size::Int\n    count::Int\n    other::Int\nend\n" * make_condition("size", 2))
                base, source, target = (get_checked_program(store, branch).program for branch in ("main", "b", "a"))
                @test make_condition("width", 2) in [conflict.into * '\n' for conflict in describe(() -> merge_branch!(store, "b", "a"))]
                merge_branch!(store, "b", "a"; resolutions = Resolutions(box * make_condition(field, 2), []))
                check() = check_merged_parts([base], source, target, get_checked_program(store, "a").program; is_decided = true)
                is_right ? (@test check() === nothing) : (@test_throws "no side has the method" check())
            end
        end
    end

    @testset "the types for which a method has a code of its own" begin
        name_types(type, name = "peek") = "precompile($name, (Cell{$type},))\n"
        with_program("mutable struct Cell{T}\n    value::T\nend\nfunction peek(cell::Cell{T}) where {T}\n    return cell.value\nend\n" * name_types("Any")) do store, edit
            # Two branches add lines for one function, and both add the line for `String`. One of them gives the function another name.
            edit("a", "set"; input = name_types("Int") * name_types("String")), edit("a", "rename", "peek", "read")
            edit("b", "set"; input = name_types("Bool") * name_types("String"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            text = show(store, "a")
            @test all(type -> count(name_types(type, "read"), text) == 1, ("Any", "Int", "String", "Bool")) && !contains(text, "peek")
        end
        with_program("struct Dot\nend\nstruct Line\nend\nfunction draw(shape)\n    return 1\nend\nprecompile(draw, (Dot,))\n") do store, edit
            # One branch deletes a line, and the other one adds one.
            edit("a", "delete", "precompile(draw, Dot)"), edit("b", "set"; input = "precompile(draw, (Line,))")
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "precompile(draw, (Line,))\n") && !contains(show(store, "a"), "precompile(draw, (Dot,))")
        end
    end

    @testset "own methods of one function of the language" begin
        compare(type, result) = "function Base.:(==)(a::$type, b::$type)\n    return $result\nend\n"
        start = "struct Color\n    red::Int\nend\nstruct Order\n    count::Int\nend\n"
        with_program(start) do store, edit
            # The function `==` is no thing of the program, so two new methods of it are no conflict, also when `main` has none.
            edit("a", "set"; input = compare("Color", "a.red == b.red"))
            edit("b", "set"; input = compare("Order", "a.count == b.count"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "(a::Color, b::Color)") && contains(show(store, "a"), "(a::Order, b::Order)")
        end
        with_program(start) do store, edit
            # The same holds for the methods of the call of two structs, and a new name of a struct reaches the method of the other branch.
            edit("a", "set"; input = "function (color::Color)(factor::Int)\n    return color.red * factor\nend\n")
            edit("a", "rename", "Order", "Request")
            edit("b", "set"; input = "function (order::Order)(factor::Int)\n    return order.count * factor\nend\n")
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "function (color::Color)(factor::Int)") && contains(show(store, "a"), "function (order::Request)(factor::Int)")
        end
        with_program(start * compare("Color", "a.red == b.red")) do store, edit
            edit("a", "set"; input = compare("Color", "b.red == a.red"))
            edit("b", "delete", "==(Color, Color)")
            @test [(conflict.slot, conflict.part) for conflict in describe(() -> merge_branch!(store, "b", "a"))] == [("==(Color, Color)", "content")]
        end
    end

    @testset "the `declares` of a method merges as its conditions do" begin
        share = "function get_share(part::Int, whole::Int)\n    requires(0 <= part && part <= whole)\n    declares(terminates(decreases = part))\n" *
                "    return div(part * 100, whole)\nend"
        with_program(share) do store, edit
            # One branch changes the body, and the other one the declaration: the merge has both.
            edit("a", "set"; input = replace(share, "part * 100" => "100 * part"))
            edit("b", "set"; input = replace(share, "decreases = part" => "decreases = whole"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "    declares(terminates(decreases = whole))\n    return 100 * part ÷ whole\n")
        end
        with_program(share) do store, edit
            # Both change the `declares`: a conflict of this part, which a text decides.
            edit("a", "set"; input = replace(share, "decreases = part" => "decreases = whole"))
            edit("b", "set"; input = replace(share, "    declares(terminates(decreases = part))\n" => ""))
            @test [(conflict.slot, conflict.part) for conflict in describe(() -> merge_branch!(store, "b", "a"))] == [("get_share(Int, Int)", "declares")]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(replace(share, "decreases = part" => "decreases = part + whole"), []))
            @test contains(show(store, "a"), "    declares(terminates(decreases = part + whole))\n")
        end
        with_program(share) do store, edit
            # One branch deletes the method, and the other one changes the declaration: a conflict, as for a new body.
            edit("a", "delete", "get_share")
            edit("b", "set"; input = replace(share, "decreases = part" => "decreases = whole"))
            @test [(conflict.slot, conflict.part, conflict.into === nothing) for conflict in describe(() -> merge_branch!(store, "b", "a"))] ==
                  [("get_share(Int, Int)", "content", true)]
        end
    end

    @testset "the `keeps` of a method merges as its conditions do, and a merge can break a set" begin
        share = "const Algorithm = restrictions(!outside_effect)\n\nfunction get_share(part::Int, whole::Int)\n    keeps(Algorithm)\n    return div(part * 100, whole)\nend"
        with_program(share) do store, edit
            edit("a", "set"; input = replace(share, "part * 100" => "100 * part"))
            edit("b", "set"; input = replace(share, "keeps(Algorithm)" => "keeps(Algorithm, ends)"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "    keeps(Algorithm, ends)\n    return 100 * part ÷ whole\n")
        end
        with_program(share) do store, edit
            edit("a", "set"; input = replace(share, "keeps(Algorithm)" => "keeps(Algorithm, !writes)"))
            edit("b", "set"; input = replace(share, "    keeps(Algorithm)\n" => ""))
            @test [(conflict.slot, conflict.part) for conflict in describe(() -> merge_branch!(store, "b", "a"))] == [("get_share(Int, Int)", "keeps")]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(replace(share, "keeps(Algorithm)" => "keeps(ends)"), []))
            @test contains(show(store, "a"), "    keeps(ends)\n")
        end
    end

    @testset "the set of a function merges apart from its comment and from its methods" begin
        method = "function get_share(part::Int, whole::Int)\n    return div(part * 100, whole)\nend"
        share = "# The share in percent.\nkeeps(get_share, ends)\n\n$method"
        with_program(share) do store, edit
            edit("a", "set"; input = "# The share.\nkeeps(get_share, ends)"), edit("a", "set"; input = replace(method, "part * 100" => "100 * part"))
            edit("b", "set"; input = "# The share in percent.\nkeeps(get_share, ends, !writes)"), edit("b", "set"; input = replace(method, "::Int" => "::Bool", "part * 100" => "1"))
            @test describe(() -> merge_branch!(store, "b", "a")) == []
            @test contains(show(store, "a"), "# The share.\nkeeps(get_share, ends, !writes)\n") && contains(show(store, "a"), "100 * part") && contains(show(store, "a"), "part::Bool")
        end
        with_program(share) do store, edit
            edit("a", "set"; input = "# The share in percent.\nkeeps(get_share, ends, !writes)")
            edit("b", "set"; input = "# The share in percent.\nfunction get_share end")
            @test [(conflict.slot, conflict.part) for conflict in describe(() -> merge_branch!(store, "b", "a"))] == [("get_share", "keeps")]
            merge_branch!(store, "b", "a"; resolutions = Resolutions("# The share in percent.\nkeeps(get_share, !writes)", []))
            @test contains(show(store, "a"), "\nkeeps(get_share, !writes)\n")
        end
        with_program(share) do store, edit
            # One branch deletes the function, and the other one gives it another set.
            edit("a", "delete", "get_share"), edit("b", "set"; input = "# The share in percent.\nkeeps(get_share, !writes)")
            # The conflict shows the set, so the text of the agent can bring it back.
            line = "# The share in percent.\nkeeps(get_share, !writes)"
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "get_share", part = "content", from = line, into = nothing)]
            merge_branch!(store, "b", "a"; resolutions = Resolutions(line, []))
            @test contains(show(store, "a"), line)
        end
    end

    @testset "a method that selects by a function" begin
        with_program("function insert(value)\n    return value\nend\nfunction change(::typeof(insert), value)\n    return insert(value)\nend\n") do store, edit
            # One branch renames the function, and the other one adds uses of its type.
            edit("a", "rename", "insert", "add")
            edit("b", "set"; input = "struct Held\n    verb::Union{Nothing,typeof(insert)}\nend\nfunction change(::typeof(insert), value::Int, count::Int)\n    return value\nend")
            @test describe(() -> merge_branch!(store, "b", "a")) == [] && find_errors(store, "a") == []
            text = show(store, "a")
            @test count("typeof(add)", text) == 3 && !contains(text, "insert")
            # One branch deletes the function, and the other one adds a method with its type.
            edit("a", "delete", "add")
            edit("b", "set"; input = "function change(::typeof(insert), value::String)\n    return value\nend")
            merge_branch!(store, "b", "a")
            @test unique(find_errors(store, "a")) == ["addₙ was deleted"] && count("::typeof(add", show(store, "a")) == 3
            merge_branch!(store, "a", "b")
            @test show(store, "a") == show(store, "b")
        end
    end

    @testset "one branch deletes what the other one uses" begin
        with_program(EXAMPLE) do store, edit
            edit("a", "delete", "wrap")
            edit("b", "set"; input = "function use()\n    return wrap(1)\nend")
            merge_branch!(store, "b", "a")
            @test find_errors(store, "a") == fill("wrapₙ was deleted", 3)
            # The other way gives the same.
            merge_branch!(store, "a", "b")
            @test show(store, "a") == show(store, "b")
        end
        with_program("const A = 1") do store, edit
            # A group goes only when nothing is in it.
            edit("a", "move", "A", "other.gl"), edit("a", "delete", "main.gl")
            edit("b", "set"; input = "const B = 2")
            merge_branch!(store, "a", "b")
            @test show_group(get_checked_program(store, "b"), "main.gl") == "const B = 2\n"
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

    @testset "an edit of an open name, and another name for its thing in the target" begin
        make_call(name) = "function f(x::Int)\n    return $name()\nend"
        with_program(make_call("g") * "\nfunction u()\n    return 1\nend\nfunction v()\n    return 2\nend") do store, edit
            # Each branch gives the call a function of its own. One of them then gets the open name in the target, and the edit of the source stays an edit.
            edit("a", "set"; input = make_call("u")), edit("b", "set"; input = make_call("v")), edit("b", "rename", "u", "g")
            @test describe(() -> merge_branch!(store, "a", "b")) == [(slot = "f(Int)", part = "content", from = make_call("g"), into = make_call("v"))]
        end
    end

    @testset "a deleted struct with a new method, when an open name in the struct got its thing" begin
        with_program("struct Box\n    side::Edge\nend") do store, edit
            edit("a", "delete", "Box"), edit("b", "set"; input = "struct Edge\n    size::Int\nend\nfunction Box(x::Int)\n    return Box(Edge(x))\nend")
            merge_branch!(store, "a", "b")
            @test contains(show(store, "b"), "struct Box\n    side::Edge\nend") && isempty(find_errors(store, "b"))
        end
    end

    @testset "a function with a set, and a constant in the place of the same deleted thing" begin
        with_program("const g = 1\nfunction f()\n    return g\nend") do store, edit
            # `f` still uses the deleted thing, and a text can mean it by its number. No definition has the content of one side and the set of the other one.
            edit("main", "delete", "g"), foreach(branch -> merge_branch!(store, "main", branch), ("a", "b"))
            name = match(r"return (g[₀-₉]+)", show(store, "a"))[1]
            edit("a", "set"; input = "keeps($name, ends)"), edit("b", "set"; input = "const $name = 3")
            @test describe(() -> merge_branch!(store, "a", "b")) == [(slot = "g", part = "content", from = "keeps(g, ends)", into = "const g = 3")]
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "g", part = "content", from = "const g = 3", into = "keeps(g, ends)")]
        end
    end

    @testset "the name of a deleted field that something still uses" begin
        with_program("struct Box\n    size::Int\nend\nfunction f(x::Box)\n    return x.size\nend") do store, edit
            edit("a", "set"; input = "struct Box\n    width::Int\nend"), edit("b", "rename", "Box.size", "length")
            source, target = (get_checked_program(store, branch) for branch in ("a", "b"))
            # Two git repositories have no common program, so the empty one is before both. The source has only the name of the field, in the use of `f`: no edit.
            conflicts = describe(() -> Giulia.merge_programs([Giulia.EMPTY_PROGRAM.program], source.program, target, 1))
            @test [(conflict.slot, conflict.part) for conflict in conflicts] == [("Box", "content")]
        end
    end

    # A field belongs to one struct. Branch `a` deletes `Box` and gives its field to `Bag`, and `b` keeps `Box`.
    @testset "a field that one branch gave to another struct" begin
        make_struct(name, field) = "mutable struct $name\n    $field::Int\nend"
        make_reader(name, field) = "function read_size(value::$name)\n    return value.$field\nend"
        function with_moved_field(action; is_box_used = true)
            with_program(make_struct("Box", "size") * "\n" * make_reader("Box", "size")) do store, edit
                edit("a", "delete", "Box")
                field = match(r"size[₀-₉]+", show(store, "a")).match
                edit("a", "set"; input = make_struct("Bag", field) * "\n" * make_reader("Bag", field))
                is_box_used && edit("b", "set"; input = make_struct("Box", "size") * "\nfunction Box()\n    return Box(1)\nend")
                action(store, edit)
            end
        end
        bag, box = make_struct("Bag", "size"), make_struct("Box", "size")
        read_bag, read_box = make_reader("Bag", "size"), make_reader("Box", "size")
        no_field = "Bag has no field sizeₙ"

        # `Box` stays for its new method, and the merge asks which struct has the field.
        with_moved_field() do store, edit
            @test describe(() -> merge_branch!(store, "a", "b")) == [(slot = "Bag.size", part = "struct", from = bag, into = box)]
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "Box.size", part = "struct", from = box, into = bag)]
        end
        # The text of `Bag` gives it a field of its own. A use of the old field has an error until an agent writes it again, also in the same text.
        for (texts, errors) in (([bag], [no_field]), ([box], [no_field]), ([bag, read_bag], []))
            with_moved_field() do store, edit
                merge_branch!(store, "a", "b"; resolutions = Resolutions(join(texts, "\n"), []))
                @test find_errors(store, "b") == errors && all(part -> contains(show(store, "b"), part), (bag, box, read_box))
                isempty(errors) || edit("b", "set"; input = read_bag)
                @test isempty(find_errors(store, "b")) && contains(show(store, "b"), read_bag)
                # The other branch takes this program, and nobody asks again.
                merge_branch!(store, "b", "a")
                @test show(store, "a") == show(store, "b")
            end
        end
        # One of the two structs goes away, and the other one has the field.
        for (removed, kept, errors) in (("Bag", box, ["Bagₙ was deleted"]), ("Box", bag, ["Boxₙ was deleted"]))
            with_moved_field() do store, edit
                merge_branch!(store, "a", "b"; resolutions = Resolutions("", [removed]))
                @test contains(show(store, "b"), kept) && !contains(show(store, "b"), "struct $removed")
                @test find_errors(store, "b") == errors
            end
        end
        # `Bag` gets the field too when the text gives `Box` other fields.
        with_moved_field() do store, edit
            merge_branch!(store, "a", "b"; resolutions = Resolutions(make_struct("Box", "width"), []))
            @test contains(show(store, "b"), read_bag) && find_errors(store, "b") == ["Box has no field sizeₙ"]
        end
        # Nothing holds `Box` in the target, so it goes away as in each merge.
        with_moved_field(; is_box_used = false) do store, edit
            merge_branch!(store, "a", "b")
            @test show(store, "b") == show(store, "a")
        end
        # Both branches changed `Bag`, and `Box` goes away. The conflict shows the field with its number, and its text can be the decision. A `Box` in this text is
        # there again, and it has no field of `Bag`.
        for (kept, error) in (([], "Boxₙ was deleted"), ([box], "Box has no field sizeₙ"), ([make_struct("Box", "width")], "Box has no field sizeₙ"))
            with_program(join((box, read_box, make_struct("Bag", "count")), "\n")) do store, edit
                edit("a", "delete", "Box")
                field = match(r"size[₀-₉]+", show(store, "a")).match
                edit("a", "set"; input = make_struct("Bag", field) * "\n" * make_reader("Bag", field))
                edit("b", "set"; input = make_struct("Bag", "weight"))
                @test find_conflicts(() -> merge_branch!(store, "a", "b")) == ["Bag"]
                merge_branch!(store, "a", "b"; resolutions = Resolutions(join([make_struct("Bag", field); kept], "\n"), []))
                @test find_errors(store, "b") == [error] && all(part -> contains(show(store, "b"), part), [bag; read_bag; kept])
                @test contains(show(store, "b"), "struct Box") == !isempty(kept)
            end
        end
        # Each branch gave the field another name. The new field has the name of the source, and no question is about the name.
        with_moved_field() do store, edit
            edit("a", "rename", "Bag.size", "weight"), edit("b", "rename", "Box.size", "width")
            source, target = make_struct("Bag", "weight"), make_struct("Box", "width")
            @test describe(() -> merge_branch!(store, "a", "b")) == [(slot = "Bag.weight", part = "struct", from = source, into = target)]
            create_branch!(store, "c", "b")
            base, from, into = (get_checked_program(store, branch).program for branch in ("main", "a", "b"))
            merge_branch!(store, "a", "b"; resolutions = Resolutions(source * "\n" * make_reader("Bag", "weight"), []))
            # The random comparison knows that the new field of `Bag` stands for the old one, which has the name `width` now.
            @test check_merged_parts([base], from, into, get_checked_program(store, "b").program; is_decided = true) === nothing
            @test isempty(find_errors(store, "b")) && all(part -> contains(show(store, "b"), part), (source, target, make_reader("Box", "width")))
            merge_branch!(store, "a", "c"; resolutions = Resolutions("", ["Box"]))
            @test contains(show(store, "c"), source) && contains(show(store, "c"), make_reader("Bag", "weight"))
        end
        # A program that has the field in two structs before the merge keeps it with its errors, and nobody asks.
        start = make_checked_program(edit_program(Giulia.make_edit("set", String[], bag * "\n" * box), make_checked_program(Giulia.EMPTY_PROGRAM.program)).program)
        shared, other = share_field(start, "Bag", "size", "Box.size"), edit_program(Giulia.make_edit("set", String[], make_function("f", 1)), start)
        merged = make_checked_program(Giulia.merge_programs([start.program], other.program, shared, 1).program)
        @test sum(length(Giulia.describe_errors(merged, slot)) for slot in keys(merged.checks)) == 2
    end

    @testset "an open name gets a thing that its type has already" begin
        with_program("struct X\nend\nstruct Two{S,T}\nend\nfunction f(x::Two{X,Y})\n    return 1\nend\nfunction g(x::Int)\n    declares(throws(Two{X,Y}))\n    return x\nend") do store, edit
            edit("a", "set"; input = "struct Y\nend"), edit("b", "rename", "X", "Y")
            @test [(conflict.slot[1], conflict.part) for conflict in describe(() -> merge_branch!(store, "a", "b"))] == [('f', "content"), ('g', "declares")]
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
            @test length(unique(match.match for match in eachmatch(r"help[₀-₉]+", text))) == 2 && isempty(find_errors(store, "a"))
            name = match(r"function use_b\(\)\n    return (help[₀-₉]+)", text)[1]
            @test contains(text, "function $name()\n    return 2\n")
            # `bind` and `delete` take one of them away.
            other = match(r"function use_a\(\)\n    return (help[₀-₉]+)", text)[1]
            edit("a", "bind", name, other), edit("a", "delete", name)
            @test contains(show(store, "a"), "function use_b()\n    return help()\nend") && !contains(show(store, "a"), r"[₀-₉]")
            # Both groups with one name are one group.
            edit("a", "set", "new.gl"; input = "const C = 1"), edit("b", "set", "new.gl"; input = "const D = 1")
            merge_branch!(store, "b", "a")
            @test count(==("new.gl"), values(get_program(store, "a").names)) == 1
        end
    end

    @testset "both branches put something at the same position" begin
        with_program("const A = 1\nconst B = 2\nconst C = 3\nconst D = 4") do store, edit
            edit("a", "move", "C", "main.gl", "A"), edit("b", "move", "D", "main.gl", "A")
            keys = Dict(Giulia.get_version(program, thing, Giulia.PART_PLACE) => thing for (branch, name) in ("a" => "C", "b" => "D") for program in (get_program(store, branch),)
                        for (thing, other) in program.names if other == name)
            @test length(keys) == 1                                                  # both have the same key
            merge_branch!(store, "b", "a"), merge_branch!(store, "a", "b")
            numbers = [thing => name for (thing, name) in get_program(store, "a").names if name in ("C", "D")]
            middle = join(last.(sort!(numbers)), "|")
            @test match(r"A.*\|B", join([match[1] for match in eachmatch(r"const (\w)", show(store, "a"))], "|")).match == "A|$middle|B"
            @test show(store, "a") == show(store, "b")
        end
    end

    @testset "a function that comes back with a new method brings its group back" begin
        for _ in 1:8                                                                      # the numbers of the things are random, and so is their order
            with_program("const A = 1") do store, edit
                edit("main", "set", "other.gl"; input = "function f(x::Int)\n return x\nend"), foreach(branch -> merge_branch!(store, "main", branch), ("a", "b"))
                edit("a", "delete", "f"), edit("a", "delete", "other.gl")
                edit("b", "set"; input = "function f(x::Bool)\n return 1\nend"), edit("b", "move", "f(Bool)", "main.gl")
                merge_branch!(store, "b", "a")
                files = Giulia.get_files(get_checked_program(store, "a"))
                @test contains(files["main.gl"], "(x::Bool)") && contains(get(files, "other.gl", ""), r"^function f[₀-₉]+ end$"m)
            end
        end
    end

    @testset "a number that is a function in one branch and a struct in the other one" begin
        with_program("function f(x::Int)\n    return x\nend\nfunction use()\n    return f(1)\nend") do store, edit
            number = write_low(only(number for (thing, number) in get_program(store, "main").short_numbers if get_program(store, "main").names[thing] == "f"))
            edit("a", "delete", "f"), edit("a", "set"; input = "struct f$number\n    x::Int\nend")
            checked = get_checked_program(store, "a")
            for branch in ("b", "a", "b", "a")
                checked = make_checked_program(get_program(store, branch), checked)
                @test is_same(checked, get_checked_program(store, branch)) && remove_group_lines(write_program(checked)) == show(store, branch)
            end
        end
    end

    @testset "a struct that is an abstract type in one branch and gets a method in the other one" begin
        method = "function Shape(good::Bool)\n    return 1\nend"
        with_program("struct Shape\n    size::Int\nend\n\nfunction get_shape(shape::Shape)\n    return shape\nend") do store, edit
            number = match(r"struct Shape([₀-₉]+)", write_program(get_checked_program(store, "a"), true))[1]
            edit("a", "delete", "Shape"), edit("a", "set"; input = "abstract type Shape$number end"), edit("b", "set"; input = method)
            merge_branch!(store, "a", "b")
            checked = get_checked_program(store, "b")
            @test isempty(find_errors(store, "b")) && contains(show(store, "b"), "abstract type Shape end") && contains(show(store, "b"), method)
            # The files have a line for each definition, and an empty program gets the same one from them.
            @test check_load(MersenneTwister(1), checked, make_checked_program(Giulia.EMPTY_PROGRAM.program)) > 0
            merge_branch!(store, "b", "a")
            @test show(store, "a") == show(store, "b")
        end
    end

    # Julia has no method of a constant, so the two edits do not fit, and an agent decides.
    @testset "a function that is a constant in one branch and gets a method in the other one" begin
        method, other_method = "function limit(good::Bool)\n    return 1\nend", "function limit(size::Int)\n    return size + 1\nend"
        with_program("function limit(size::Int)\n    return size\nend\nfunction use()\n    return limit(1)\nend") do store, edit
            number = match(r"limit([₀-₉]+)", write_program(get_checked_program(store, "a"), true))[1]
            edit("a", "delete", "limit"), edit("a", "set"; input = "const limit$number = 3")
            edit("b", "set"; input = method)
            @test describe(() -> merge_branch!(store, "a", "b")) == [(slot = "limit(Bool)", part = "content", from = nothing, into = method)]
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "limit(Bool)", part = "content", from = method, into = nothing)]
            for (source, target) in (("a", "b"), ("b", "a"))
                create_branch!(store, "$source-$target", target)
                merge_branch!(store, source, "$source-$target"; resolutions = Resolutions("", ["limit(Bool)"]))
                @test contains(show(store, "$source-$target"), "const limit = 3") && !contains(show(store, "$source-$target"), "function limit")
                @test find_errors(store, "$source-$target") == ["limit is no function"]
            end
            # Two methods, of which one is a conflict already: each one is there one time.
            edit("b", "set"; input = other_method)
            @test sort([conflict.slot for conflict in describe(() -> merge_branch!(store, "a", "b"))]) == ["limit(Bool)", "limit(Int)"]
        end
    end

    @testset "a name that had no thing" begin
        make_caller(body) = "function use()\n    return $body\nend"
        # One branch writes the function, and the other one a caller of it.
        with_program("const A = 1") do store, edit
            edit("a", "set"; input = make_function("help", 1)), edit("b", "set"; input = make_caller("help()"))
            merge_branch!(store, "b", "a")
            @test isempty(find_errors(store, "a")) && contains(get_program(store, "a").contents |> values |> contents -> join((content.text for content in contents), "\n"), r"return var\"~\w+\"\(\)")
        end
        # A name that gets its thing by itself is no edit.
        with_program(make_caller("help() + other()")) do store, edit
            edit("a", "set"; input = make_function("help", 1)), edit("b", "set"; input = make_caller("help() + other() + 1"))
            create_branch!(store, "c", "b")
            merge_branch!(store, "b", "a"), merge_branch!(store, "main", "b")
            edit("c", "set"; input = make_function("other", 2))
            merge_branch!(store, "a", "c")
            @test contains(show(store, "c"), make_caller("help() + other() + 1")) && isempty(find_errors(store, "c"))
        end
        with_program(make_caller("help() + other()")) do store, edit
            # Both branches have a thing for one of the names.
            edit("a", "set"; input = make_function("help", 1)), edit("b", "set"; input = make_function("other", 2))
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), make_caller("help() + other()")) && isempty(find_errors(store, "a"))
        end
        with_program(make_caller("help()")) do store, edit
            # Both have another thing for the same name, so an agent must choose.
            edit("a", "set"; input = make_function("help", 1)), edit("b", "set"; input = make_function("help", 2))
            conflict = only(describe(() -> merge_branch!(store, "b", "a")))
            @test conflict.slot == "use()" && contains(conflict.from, r"help[₀-₉]") && contains(conflict.into, r"help[₀-₉]") && conflict.from != conflict.into
            merge_branch!(store, "b", "a"; resolutions = Resolutions(conflict.from, []))
            @test contains(show(store, "a"), conflict.from) && isempty(find_errors(store, "a"))
        end
        with_program(make_caller("helpr()")) do store, edit
            # Another name in the place of an open one is an edit.
            edit("a", "set"; input = make_function("help", 1) * "\n" * make_caller("help()")), edit("b", "set"; input = make_caller("helpr() + 1"))
            @test [conflict.slot for conflict in describe(() -> merge_branch!(store, "b", "a"))] == ["use()"]
        end
        with_program("const LIMITS = 1\n" * make_caller("LIMIT")) do store, edit
            # A name gets a thing that has another name in the other branch.
            edit("a", "rename", "LIMITS", "LIMIT"), edit("b", "set"; input = "const LIMITS = 2\n" * make_caller("LIMIT + 1"))
            merge_branch!(store, "b", "a")
            @test show(store, "a") == "const LIMIT = 2\n\n" * make_caller("LIMIT + 1") * "\n" && isempty(find_errors(store, "a"))
        end
        for _ in 1:8                                                                  # the numbers of the things are random, and so is their order
            with_program(make_caller("help() + other()")) do store, edit
                edit("a", "set"; input = make_caller("help() + other() + 1")), edit("b", "set"; input = make_function("help", 1) * "\n" * make_function("other", 2))
                merge_branch!(store, "b", "a")
                @test contains(show(store, "a"), make_caller("help() + other() + 1")) && isempty(find_errors(store, "a"))
            end
        end
        with_program("struct Car\n    size::Int\nend\nfunction use(car::Car)\n    return car.speed\nend") do store, edit
            # A field gets its thing by itself too.
            edit("a", "set"; input = "struct Car\n    size::Int\n    speed::Int\nend"), edit("b", "set"; input = "function use(car::Car)\n    return car.speed + 1\nend")
            merge_branch!(store, "b", "a")
            @test contains(show(store, "a"), "return car.speed + 1") && isempty(find_errors(store, "a"))
        end
    end

    @testset "a decision about a method that gets the types of another method" begin
        # The struct of `x` went away, so `Car` is an open name in the second method. One branch brings the struct back, and then both methods have the same types.
        with_program("struct Car\n    size::Int\nend\nfunction wrap(x::Car)\n    return 1\nend") do store, edit
            edit("main", "delete", "Car"), edit("main", "set"; input = "function wrap(h::Car)\n    return 2\nend")
            (; contents) = get_program(store, "main")
            open_method = only(thing for (thing, content) in contents if contains(content.text, "h::Car"))
            create_branch!(store, "c", "main"), create_branch!(store, "d", "main")
            edit("c", "set"; input = "function wrap(h::Car)\n    return 3\nend")
            edit("d", "delete", open_method), edit("d", "set"; input = "struct Car₁\n    size::Int\nend")
            merge_with(text, removed) = merge_branch!(store, "d", "c"; resolutions = Resolutions(text, removed))
            @test [conflict.slot for conflict in describe(() -> merge_with("", []))] == ["wrap(Car)"]
            @test_throws r"the function has another method wrap₃\(Car\) already; .*change one of the branches first" merge_with("function wrap(h::Car)\n    return 3\nend", [])
            merge_with("", ["wrap(Car)"])
            @test show(store, "c") == show(store, "d") && isempty(find_errors(store, "c"))
        end
    end

    @testset "a decision can have the types of the source" begin
        # `Engine` is an open name, and each branch adds its own struct for it. So the method has other types in each branch.
        small, large = "struct Engine\n    size::Int\nend", "struct Engine\n    size::Int\n    width::Int\nend"
        for arguments in ("x::Engine", "x::Engine, y::Engine", "x::Vector{Engine}"), body in ("1", "size(Engine)")
            with_program("function wrap($arguments)::Any\n    return $body\nend") do store, edit
                edit("b", "set"; input = small), edit("a", "set"; input = large)
                merge_with(text, removed, name = "a") = merge_branch!(store, "b", name; resolutions = Resolutions(text, removed))
                conflict = only(describe(() -> merge_with("", [])))
                @test conflict.from != conflict.into
                for (name, text) in ("with-source" => conflict.from, "with-target" => conflict.into)
                    create_branch!(store, name, "a")
                    merge_with(text, [], name)
                    @test count("function wrap(", show(store, name)) == 1 && contains(show(store, name), text)
                end
                # Both structs have the plain name.
                @test_throws r"more than one thing has the name Engine" merge_with("function wrap($arguments)::Any\n    return $body\nend", [])
                # A text with other types is another method, and no decision.
                @test only(describe(() -> merge_with("function wrap(x::Int)::Any\n    return 1\nend", []))).slot == conflict.slot
                merge_with("", [conflict.slot])
                @test !contains(show(store, "a"), "function wrap(")
            end
        end
    end

    @testset "a decision with the types of the source means the method that has them here" begin
        # In the source, the second method has the types of the first one, because `Car` is `Engine` there. The target changed the first one, and it has another `Engine`.
        with_program("struct Car\n    size::Int\nend\nfunction wrap(x::Car)\n    return 1\nend\nfunction wrap(h::Engine)\n    return 2\nend") do store, edit
            edit("b", "delete", "wrap(Car)"), edit("b", "rename", "Car", "Engine")
            edit("a", "set"; input = "struct Engine\n    width::Int\nend"), edit("a", "set"; input = "function wrap(x::Car)\n    return 5\nend")
            merge_with(text, removed) = merge_branch!(store, "b", "a"; resolutions = Resolutions(text, removed))
            conflicts = describe(() -> merge_with("", []))
            @test sort([(conflict.from === nothing, contains(conflict.into, "return 5")) for conflict in conflicts]) == [(false, false), (true, true)]
            first_method, second_method = sort(conflicts; by = conflict -> conflict.from !== nothing)
            left = only(describe(() -> merge_with(replace(first_method.into, "return 5" => "return 6"), [])))
            @test left.slot == second_method.slot
            merge_with(replace(first_method.into, "return 5" => "return 6") * "\n\n" * second_method.into, [])
            @test contains(show(store, "a"), "return 6") && contains(show(store, "a"), "return 2") && count("function wrap(", show(store, "a")) == 2
        end
    end

    @testset "two conflicts with one name" begin
        # The source changed both methods, and the target deleted both. `Engine` is an open name of the second one, and the target gave this name to `Car`.
        with_program("struct Car\n    size::Int\nend\nfunction wrap(x::Car)\n    return 1\nend\nfunction wrap(h::Engine)\n    return 2\nend") do store, edit
            edit("b", "set"; input = "function wrap(x::Car)\n    return 5\nend\nfunction wrap(h::Engine)\n    return 6\nend")
            edit("a", "delete", "wrap(Car)"), edit("a", "delete", "wrap(Engine)"), edit("a", "rename", "Car", "Engine")
            merge_with(text, removed, name = "a") = merge_branch!(store, "b", name; resolutions = Resolutions(text, removed))
            slot = "wrap(Engine)"
            conflicts = describe(() -> merge_with("", []))
            @test [conflict.slot for conflict in conflicts] == [slot, slot] && all(conflict -> conflict.into === nothing, conflicts)
            @test sort([only(match(r"return (\d)", conflict.from)) for conflict in conflicts]) == ["5", "6"]
            note = "2 conflicts have the slot $slot; write $slot in the command once for each one that must go away"
            @test Giulia.describe_shared_slots(try merge_with("", []) catch exception; exception.conflicts end) == (; note)
            @test Giulia.describe_shared_slots(try merge_with("", [slot]) catch exception; exception.conflicts end) == (;)
            # A decision about one of the two leaves the other one.
            text = "function wrap(x::Engine)\n    return 7\nend"
            @test length(describe(() -> merge_with("", [slot]))) == 1 && length(describe(() -> merge_with(text, []))) == 1
            # A function has only one method with these types, so two texts for it are refused.
            @test_throws r"the text defines wrap\(Engine\) two times" merge_with(join([conflict.from for conflict in conflicts], "\n\n"), [])
            @test_throws r"the command removes wrap\(Engine\) more often than there are conflicts about it" merge_with("", [slot, slot, slot])
            create_branch!(store, "without", "a"), create_branch!(store, "with-text", "a")
            merge_with("", [slot, slot], "without"), merge_with(text, [slot], "with-text")
            @test !contains(show(store, "without"), "function wrap(")
            @test count("function wrap(", show(store, "with-text")) == 1 && contains(show(store, "with-text"), "return 7")
        end
    end

    @testset "two methods of one branch that get the same types" begin
        # `Engine` is an open name in the branch `b`, and the branch `a` gives this name to the struct of the other method. The merge names the edit of each method, or it is refused.
        for changes_target in (true, false)
            with_program("struct Car\n    size::Int\nend\nfunction wrap(x::Car)\n    return 1\nend") do store, edit
                edit("b", "set"; input = "function wrap(h::Engine)\n    return 20\nend\nfunction wrap(h::Car)\n    return 6\nend")
                edit("a", "rename", "Car", "Engine")
                changes_target && edit("a", "set"; input = "function wrap(x::Engine)\n    return 4\nend")
                merge_with(text, removed) = merge_branch!(store, "b", "a"; resolutions = Resolutions(text, removed))
                if changes_target
                    conflict = only(describe(() -> merge_with("", [])))
                    @test contains(conflict.from, "return 6") && contains(conflict.into, "return 4")
                    for text in (conflict.from, conflict.into)
                        @test_throws r"the function has another method wrap\S*\(Engine\) already; .*change one of the branches first" merge_with(text, [])
                    end
                    merge_with("", [conflict.slot])
                    @test contains(show(store, "a"), "return 20") && isempty(find_errors(store, "a"))
                else
                    @test_throws r"the function has another method wrap\S*\(Engine\) already; .*change one of the branches first" merge_with("", [])
                end
            end
        end
    end

    @testset "a conflict has the names of the merged program" begin
        with_program("const LIMIT = 1\nfunction f()\n    return LIMIT\nend") do store, edit
            edit("a", "set"; input = "function f()\n    return LIMIT + 1\nend")
            edit("b", "set"; input = "function f()\n    return LIMIT + 2\nend"), edit("b", "rename", "LIMIT", "MAXIMUM")
            make_text(value) = "function f()\n    return MAXIMUM + $value\nend"
            conflict = only(describe(() -> merge_branch!(store, "b", "a")))
            @test conflict == (slot = "f()", part = "content", from = make_text(2), into = make_text(1))
            merge_branch!(store, "b", "a"; resolutions = Resolutions(conflict.into, []))
            @test contains(show(store, "a"), make_text(1)) && isempty(find_errors(store, "a"))
        end
        with_program("struct Car\n    speed::Int\nend") do store, edit
            # The text of a struct decides about the names of its fields.
            edit("a", "rename", "Car.speed", "pace"), edit("b", "rename", "Car.speed", "velocity")
            @test describe(() -> merge_branch!(store, "b", "a")) == [(slot = "Car.pace", part = "name", from = "velocity", into = "pace")]
            merge_branch!(store, "b", "a"; resolutions = Resolutions("struct Car\n    pace::Int\nend", []))
            @test show(store, "a") == "struct Car\n    pace::Int\nend\n"
        end
    end
end

# A small round. The comparison `merges` of `run-comparisons.jl` does the large rounds, with new seeds. A seed is good when its random steps give each kind of conflict.
@testset "random edits, requests from older programs and merges keep the rules" begin
    counts = compare_merges(MersenneTwister(95), 200)
    @test counts[:requests] > 17 && counts[:stopped_requests] > 1 && counts[:merges] > 17 && counts[:decisions] > 3 && counts[:field_conflicts] > 0
end

@testset "an edit of an older program" begin
    """
    Two agents read the same program. The first one makes some edits, and then the request of the second one comes. Return its answer without the number of the
    programs and without the tests, and the new text of the program or of one group.
    """
    function ask_late(text, edits, request...; input = "", first_edits = [], group = "")
        with_server(; draw_seed = make_seed_source(1)) do server
            ask(arguments...; input = "") = (answer = ask_server(server, arguments...; input); answer.is_good || error(answer.text))
            ask("set", "main"; input = text)
            foreach(((arguments, input),) -> ask(arguments...; input), first_edits)
            first_number = get_program_number(server.store, "main")
            foreach(((arguments, input),) -> ask(arguments...; input), edits)
            number = get_program_number(server.store, "main")
            answer = answer_request!(server, [request[1], "main", "--from", string(first_number), request[2:end]...], input)
            new_number = get_program_number(server.store, "main")
            answer.is_good == (new_number != number) || contains(answer.text, "\"changes\": []") || error("a refused request changed the program")
            answer.is_good || contains(answer.text, "\"program\": $number, ") || contains(answer.text, "\"error\"") || error("the answer has no number")
            checked = get_checked_program(server.store, "main")
            return replace(chomp(answer.text), r"\"merged\": \{[^}]*\}, " => "", r"\"program\": \d+, " => "", r", \"tests\": .*" => "}"), (isempty(group) ? write_program(checked) : show_group(checked, group))
        end
    end
    edit(arguments...; input = "") = (arguments, input)
    set(text) = edit("set", "main"; input = text)
    make_wrap(limit) = "function wrap(position::Int)\n    return position % $limit\nend"
    quote_text(text) = sprint(write_json, text)
    state = "struct State\n    position::Int\n    speed::Int\nend"
    text = "$state\n\n$(make_wrap(100))\n\nfunction advance(state::State)\n    return State(wrap(state.position + state.speed), state.speed)\nend\n"

    @testset "each name means what it meant in the program of the text" begin
        others = [edit("rename", "main", "wrap", "turn"), set(make_wrap(50)), edit("rename", "main", "State.speed", "velocity")]
        answer, shown = ask_late(text, others, "set"; input = "function slow(state::State)\n    return wrap(state.speed)\nend")
        @test answer == """{"changes": [{"slot": "slow(State)", "change": "added", "result": {"old": null, "new": "Int"}, "callers": []}], "errors": [], "blocked_count": 0}"""
        @test contains(shown, "return turn(state.velocity)")
        # The other commands find their things there too.
        others = [edit("rename", "main", "State", "Body"), edit("rename", "main", "advance", "move"), set("function advance()\n    return 1\nend")]
        answer, shown = ask_late(text, others, "rename", "State.speed", "velocity")
        @test answer == """{"changes": [{"slot": "Body.velocity", "change": "renamed", "old_name": "speed"}], "errors": [], "blocked_count": 0}"""
        _, shown = ask_late(text, others, "delete", "advance")
        @test !contains(shown, "function move") && contains(shown, "function advance()")
        answer, _ = ask_late(text, others, "move", "advance", "motion.gl")
        @test contains(answer, """{"slot": "move(Body)", "change": "moved", "group": "motion.gl"}""")
        answer, shown = ask_late(text * "function turn(x::Int)\n    return x\nend", [edit("rename", "main", "turn", "wrap")], "bind", "wrap", "turn")
        @test contains(shown, r"State\(wrap[₀-₉]+\(state.position")
    end

    @testset "what the request and the other agent changed" begin
        conflict(slot, part, from, into) = """{"conflicts": [{"slot": "$slot", "part": "$part", "from": $(quote_text(from)), "into": $(quote_text(into))}]}"""
        refuse(others, request...; input = "") = hide_numbers(first(ask_late(text, others, request...; input)))
        # Two different parts of a thing both hold.
        _, shown = ask_late(text, [edit("rename", "main", "wrap", "turn"), edit("move", "main", "turn", "motion.gl")], "set"; input = make_wrap(50))
        @test contains(shown, replace(make_wrap(50), "wrap" => "turn"))
        # The same part does not.
        @test refuse([set(make_wrap(60))], "set"; input = make_wrap(50)) == conflict("wrap(Int)", "content", make_wrap(50), make_wrap(60))
        @test refuse([edit("rename", "main", "wrap", "turn")], "rename", "wrap", "spin") == conflict("turn", "name", "spin", "turn")
        @test refuse([edit("rename", "main", "State.speed", "pace")], "rename", "State.speed", "velocity") == conflict("State.pace", "name", "velocity", "pace")
        @test refuse([edit("move", "main", "State", "a.gl")], "move", "State", "b.gl") == conflict("State", "place", "b.gl", "a.gl")
        comment(text) = edit("set", "main", "main.gl"; input = "# $text\n\nconst $(uppercase(text)) = 1")
        @test refuse([comment("one")], "set", "main.gl"; input = "# two\n\nconst TWO = 1") == conflict("main.gl", "content", "two", "one")
        # One of the two deleted the thing.
        @test refuse([edit("delete", "main", "wrap(Int)")], "set"; input = make_wrap(50)) == conflict("wrap(Int)", "content", make_wrap(50), nothing)
        @test refuse([edit("delete", "main", "State")], "move", "State", "b.gl") == conflict("State", "content", state, nothing)
        @test refuse([edit("delete", "main", "State")], "rename", "State", "Body") == conflict("Body", "content", replace(state, "State" => "Body"), nothing)
        @test refuse([set(replace(state, "    speed::Int\n" => ""))], "rename", "State.speed", "velocity") == conflict("speedₙ", "name", "velocity", nothing)
        @test refuse([set(make_wrap(60))], "delete", "wrap") == conflict("wrap(Int)", "content", nothing, make_wrap(60))
        another_method = "function wrap(position::Bool)\n    return 1\nend"
        @test refuse([set(another_method)], "delete", "wrap") == conflict("wrap(Bool)", "content", nothing, another_method)
        find_slots(others, request...; input = "") = sort!([match[1] for match in eachmatch(r"\"slot\": \"([^\"]+)\"", refuse(others, request...; input))])
        @test find_slots([set(make_wrap(60)), set(another_method)], "delete", "wrap") == ["wrap(Bool)", "wrap(Int)"]
        @test refuse([set(another_method)], "set"; input = replace(another_method, "1" => "2")) == conflict("wrap(Bool)", "content", replace(another_method, "1" => "2"), another_method)
        # The other agent deleted the method and wrote it again. The two methods with the same types are one conflict.
        states = [replace(state, "speed" => name) for name in ("pace", "velocity")]
        others = [set(states[1]), edit("delete", "main", "wrap(Int)"), set(make_wrap(60))]
        @test find_slots(others, "set"; input = states[2] * "\n" * make_wrap(50)) == ["State", "wrap(Int)"]
        # A group that was empty when the agent read it.
        first_edits = [edit("move", "main", "A", "a.gl")]
        @test first(ask_late("const A = 1", [edit("set", "main", "main.gl"; input = "const B = 1")], "delete", "main.gl"; first_edits)) == """{"error": "the group main.gl is not empty now"}"""
    end

    @testset "what is no conflict" begin
        # Both made the same edit, or the text has a definition as the agent read it.
        for input in (make_wrap(60), make_wrap(100))
            answer, shown = ask_late(text, [set(make_wrap(60))], "set"; input)
            @test answer == """{"changes": [], "errors": [], "blocked_count": 0}""" && contains(shown, make_wrap(60))
        end
        # Both made the same group, and only one of them wrote a comment.
        for (first_comment, second_comment) in (("# one\n\n", ""), ("", "# one\n\n"))
            others = [edit("set", "main", "new.gl"; input = first_comment * "const B = 1")]
            _, shown = ask_late("const A = 1", others, "set", "new.gl"; input = second_comment * "const C = 1", group = "new.gl")
            @test startswith(shown, "# one\n\nconst ") && contains(shown, "const B = 1") && contains(shown, "const C = 1")
        end
        # A new use of a thing that the request deletes has an error.
        answer, _ = ask_late(text, [set("function other()\n    return wrap(1)\nend")], "delete", "advance")
        @test contains(answer, "\"errors\": []")
        answer, _ = ask_late(text, [set("function other()\n    return wrap(1)\nend")], "delete", "wrap")
        @test contains(hide_numbers(answer), """{"slot": "other()", "line": 2, "message": "wrapₙ was deleted"}""")
        # Two things with one name both stay.
        answer, shown = ask_late(text, [set("function help()\n    return 1\nend")], "set"; input = "function help()\n    return 2\nend\nfunction use()\n    return help()\nend")
        names = match(r"\"same_names\": \[\[\"(help[₀-₉]+)\", \"(help[₀-₉]+)\"\]\]", answer)
        @test names !== nothing && match(r"function use\(\)\n    return (help[₀-₉]+)", shown)[1] in names.captures
        # A new user of the first function keeps it.
        functions = "function f()\n    return 1\nend\nfunction g()\n    return 2\nend\nfunction use()\n    return f()\nend"
        _, shown = ask_late(functions, [set("function other()\n    return f()\nend")], "bind", "f", "g")
        @test contains(shown, "function use()\n    return g()") && contains(shown, "function other()\n    return f()")
        # New definitions of two agents both go to the end, and the ones of a text stay together.
        _, shown = ask_late("const A = 1", [set("const B = 1\nconst C = 1")], "set"; input = "const D = 1\nconst E = 1")
        @test join(match[1] for match in eachmatch(r"const (\w)", shown)) in ("ABCDE", "ADEBC")
    end

    @testset "the programs that an edit can name" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            get_number(branch) = string(get_program_number(server.store, branch))
            set_late(number, name) = answer_request!(server, ["set", "main", "--from", number], "const $name = 1").text
            ask("set", "main"; input = text), ask("branch", "other", "main")
            ask("set", "other"; input = "const A = 1")
            number = get_number("other")
            ask("set", "main"; input = "const B = 1")
            refusal = """{"error": "the history of the branch main has no program $number; read the program again"}\n"""
            @test set_late(number, "C") == refusal                                                            # a program of another branch
            ask("merge", "other", "main")
            @test contains(set_late(number, "C"), "\"slot\": \"C\", \"change\": \"added\"")                     # it came with a merge
            ask("delete-branch", "other"), ask("collect")
            @test set_late(number, "D") == refusal
            @test contains(set_late(get_number("main"), "D"), "\"added\"")
            # The answer to a merge lists the things with one name too.
            ask("branch", "other", "main")
            foreach(branch -> ask("set", branch; input = make_function("help", 1)), ("main", "other"))
            @test contains(ask("merge", "other", "main"), r"\"same_names\": \[\[\"help[₀-₉]+\", \"help[₀-₉]+\"\]\]")
        end
    end
end
