# The random comparison of small merges in the server in the language. A plain model says what each merge must give, and a second server that deletes what it
# does not need gives the same answers.

load_helpers("NewServerUse")

"""
A program in the model: the number that each function returns, and the programs that it was made from. The name `:all` in an origin stands for all functions, and
another one for this function alone.
"""
struct ModelProgram
    values::Dict{Symbol,Int}
    origins::Vector{Tuple{Int,Symbol}}
end

"The programs behind a program in the graph of a function, with the program itself. The name `:any` stands for the entries of all graphs."
function find_model_ancestors(programs, number, name)
    found, waiting = Set{Int}(), [number]
    while !isempty(waiting)
        next = pop!(waiting)
        next in found && continue
        push!(found, next)
        append!(waiting, (origin for (origin, definition) in programs[next].origins if name == :any || definition in (:all, name)))
    end
    return found
end

"The programs from which the merge of a function starts, by a slow search through the whole history."
function find_starts(programs, source, target, name)
    shared = intersect(find_model_ancestors(programs, source, name), find_model_ancestors(programs, target, name))
    return filter(number -> !any(other -> other != number && number in find_model_ancestors(programs, other, name), shared), shared)
end

"""
The merge of some functions in the model. Return the values of the merged program, and the functions with a conflict. `decide` gives the value that holds for
one of them, or `nothing` for none.
"""
function merge_model(decide, programs, source, target, names)
    values, conflicts = copy(programs[target].values), Symbol[]
    for name in names
        from, into = (get(programs[number].values, name, nothing) for number in (source, target))
        starts = [get(programs[number].values, name, nothing) for number in find_starts(programs, source, target, name)]
        (from == into || all(==(from), starts)) && continue
        is_conflict = !all(==(into), starts)
        is_conflict && push!(conflicts, name)
        value = is_conflict ? decide(name) : from
        value === nothing ? delete!(values, name) : (values[name] = value)
    end
    return values, sort!(conflicts)
end

make_text(name, value) = "function $name(x::Int)\n return $value\nend"
read_functions(text) = Dict(Symbol(found[1]) => parse(Int, found[2]) for found in eachmatch(r"function (\w+)\(x::Int\)\n    return (\d+)\nend", text))
read_program_number(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])

"""
Make random edits, small merges and full merges in some branches of two servers, of which one collects before a command. A program also gets an origin with a larger
number, as a copy from another store can give it one. Compare the answers of the servers with each other, and the programs with the model. Return how many steps of
each kind there were.
"""
function compare_small_merges(random, step_count)
    counts = Dict(name => 0 for name in (:different, :edits, :small, :full, :conflicts, :refused, :rules, :later, :collects))
    seed = rand(random, 1:1_000_000)
    mktempdir() do folder
        mktempdir() do other_folder
            with_new_server(folder; seed) do send
                with_new_server(other_folder; seed) do send_other
                    run_random_steps!(counts, random, step_count, send, send_other) do query, values...
                        foreach(store -> run_store_query(store, query, values...), (folder, other_folder))
                    end
                end
            end
        end
    end
    return counts
end

function run_random_steps!(change_stores, counts, random, step_count, send, send_other)
    programs, branches, name_count = Dict{Int,ModelProgram}(), Dict{String,Int}(), Ref(0)
    function fail(message)
        counts[:different] += 1
        println(message)
    end
    function ask(arguments...; input = "")
        if rand(random) < 0.3
            counts[:collects] += 1
            code, answer = send_other("collect")
            code == 0 || fail("a collect gives $answer")
        end
        answer, other = (last(server(arguments...; input)) for server in (send, send_other))
        answer == other || fail("after a collect, $(join(arguments, ' ')) gives\n$(other)and without it\n$answer")
        return answer
    end
    function check(branch)
        values, expected = read_functions(ask("show", branch)), programs[branches[branch]].values
        values == expected || fail("the branch $branch has $(sort!(collect(values))), and the model has $(sort!(collect(expected)))")
    end
    "Make an edit, and give the branch the program that it wrote."
    function edit!(branch, name, value)
        answer = value === nothing ? ask("delete", branch, "$name") : ask("set", branch; input = make_text(name, value))
        number, known = read_program_number(answer), branches[branch]
        number == known && return
        values = copy(programs[known].values)
        value === nothing ? delete!(values, name) : (values[name] = value)
        programs[number], branches[branch] = ModelProgram(values, [(known, :all)]), number
    end
    "Merge some functions, or all with `nothing`. `decide` says which value holds for a function with a conflict."
    function merge!(decide, source, target, names)
        from, into = branches[source], branches[target]
        words = names === nothing ? String[] : ["--only"; string.(names)]
        known_names = something(names, union(keys.((programs[from].values, programs[into].values))...))
        # A function that the source does not have must come from a program from which the merge starts.
        lacking = names === nothing ? Symbol[] : filter(names) do name
            haskey(programs[from].values, name) && return false
            return !haskey(programs[into].values, name) || !any(number -> haskey(programs[number].values, name), find_starts(programs, from, into, name))
        end
        if !isempty(lacking)
            counts[:refused] += 1
            answer = ask("merge", source, target, words...)
            answer == "{\"error\": \"the branch $source has no $(first(lacking))\"}\n" || fail("the merge of $lacking gives $answer")
            return
        end
        is_known = names === nothing ? from in find_model_ancestors(programs, into, :all) : all(name -> find_starts(programs, from, into, name) == Set(from), names)
        is_moved = names === nothing && into in find_model_ancestors(programs, from, :all)
        values, conflicts = merge_model(decide, programs, from, into, known_names)
        answer = ask("merge", source, target, words...)
        if !isempty(conflicts)
            counts[:conflicts] += length(conflicts)
            slots = sort!([Symbol(found[1]) for found in eachmatch(r"\{\"slot\": \"(\w+)\(Int\)\", \"part\"", answer)])
            slots == conflicts || return fail("the merge of $source $from into $target $into has the conflicts $slots, and the model has $conflicts:\n$answer")
            removed = [string(name) for name in conflicts if decide(name) === nothing]
            input = join((make_text(name, decide(name)) for name in conflicts if decide(name) !== nothing), "\n")
            answer = ask("merge", source, target, removed..., words..., "-"; input)
        end
        contains(answer, "\"program\"") && !contains(answer, "\"conflicts\"") || return fail("the merge of $source $from into $target $into gives $answer")
        number = read_program_number(answer)
        if is_known || is_moved
            number == (is_known ? into : from) || fail("the merge of $source $from into $target $into made the program $number")
        else
            programs[number] = ModelProgram(values, [(into, :all); names === nothing ? (from, :all) : [(from, name) for name in names]])
        end
        branches[target] = number
        check(target)
    end
    "Say that the program of a branch was made from the one of another branch with a larger number, which was not made from it."
    function add_later_origin!()
        numbers = sort!(unique(values(branches)))
        pairs = [(number, origin) for number in numbers for origin in numbers if number < origin && !(number in find_model_ancestors(programs, origin, :any))]
        isempty(pairs) && return
        counts[:later] += 1
        number, origin = rand(random, pairs)
        change_stores("INSERT OR IGNORE INTO origins VALUES (?, ?, 0)", number, origin)
        push!(programs[number].origins, (origin, :all))
    end
    choose_names(source, target) =
        (known = sort!(collect(union(keys.((programs[branches[source]].values, programs[branches[target]].values))...))); unique(rand(random, known, rand(random, 1:3))))
    choose_value() = rand(random) < 0.15 ? nothing : rand(random, 1:3)

    names = [Symbol("f$index") for index in 1:4]
    answer = ask("set", "main"; input = join((make_text(name, 1) for name in names), "\n"))
    number = read_program_number(answer)
    programs[number], branches["main"], name_count[] = ModelProgram(Dict(name => 1 for name in names), []), number, length(names)
    for branch in ("a", "b", "c")
        ask("branch", branch, "main")
        branches[branch] = number
    end
    for step in 1:step_count
        source, target = first(shuffle(random, sort!(collect(keys(branches)))), 2)
        kind = rand(random)
        if kind < 0.45
            counts[:edits] += 1
            values = programs[branches[target]].values
            # A new function gets a new name, because a name that comes back is another function.
            if isempty(values) || rand(random) < 0.15
                edit!(target, Symbol("f$(name_count[] += 1)"), rand(random, 1:3))
            else
                # An old text can come back.
                edit!(target, rand(random, sort!(collect(keys(values)))), choose_value())
            end
        elseif kind < 0.8
            counts[:small] += 1
            names = choose_names(source, target)
            isempty(names) || merge!(name -> hash((name, step)) % 4 == 0 ? nothing : Int(hash((step, name)) % 3 + 1), source, target, names)
        elseif kind < 0.92
            counts[:full] += 1
            merge!(name -> hash((name, step)) % 4 == 0 ? nothing : Int(hash((step, name)) % 3 + 1), source, target, nothing)
        elseif kind < 0.95
            # Small merges in any order and then the full one give the program of one full merge with the same decisions.
            counts[:rules] += 1
            decide(name) = Int(hash((step, name)) % 3 + 1)
            foreach(branch -> (ask("branch", branch, target); branches[branch] = branches[target]), ("x", "y"))
            for _ in 1:rand(random, 1:3)
                names = filter(name -> haskey(programs[branches[source]].values, name), choose_names(source, "x"))
                isempty(names) || merge!(decide, source, "x", names)
            end
            merge!(decide, source, "x", nothing), merge!(decide, source, "y", nothing)
            texts = [replace(ask("show", branch), r"^# program \d+" => "") for branch in ("x", "y")]
            allequal(texts) || fail("small merges and a full one give another program than one full merge")
            foreach(branch -> (ask("delete-branch", branch); delete!(branches, branch)), ("x", "y"))
        elseif kind < 0.97
            # A branch goes away, and a new one with its name starts from another branch.
            ask("delete-branch", target), ask("branch", target, source)
            branches[target] = branches[source]
        else
            add_later_origin!()
        end
        counts[:different] > 0 && return
    end
end
