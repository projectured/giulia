# The random comparison of small merges in the server in the language. A plain model says what each merge must give, and a second server that deletes what it
# does not need gives the same answers.

load_helpers("NewServerUse", "SmallMergeUse")

"The text of a function in the model: the number that it returns, and the function that it calls, or `nothing`."
const ModelText = @NamedTuple{number::Int, called::Union{Nothing,Symbol}}

"""
A program in the model: the text of each function, and the programs that it was made from. The name `:all` in an origin stands for all functions, and another
one for this function alone.
"""
struct ModelProgram
    texts::Dict{Symbol,ModelText}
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

get_text(programs, number, name) = get(programs[number].texts, name, nothing)
find_start_texts(programs, source, target, name) = [get_text(programs, number, name) for number in find_starts(programs, source, target, name)]

"""
A small merge in the model, before its conflicts: the source and the target, the functions that it looks at, those that the command named, or `nothing` with
`--known`, those that get the version of the source in each case, and those that only the source has and that the merged ones reach (`find_reached`).
"""
struct ModelMerge
    source::Int
    target::Int
    names::Vector{Symbol}
    only::Union{Nothing,Vector{Symbol}}
    taken::Set{Symbol}
    reached::Vector{Symbol}
end

"Find what a merge of some functions looks at. With `has_used`, it takes also what they use and the target does not have, and what this uses."
function make_model_merge(programs, source, target, only, has_used, is_replaced)
    is_new(name) = any(!=(get_text(programs, source, name)), find_start_texts(programs, source, target, name))
    names = something(only, filter(is_new, intersect(keys(programs[source].texts), keys(programs[target].texts))))
    merge = ModelMerge(source, target, sort!(collect(names)), only, Set{Symbol}(), Symbol[])
    for name in names
        from, starts = get_text(programs, source, name), find_start_texts(programs, source, target, name)
        is_replaced && from != get_text(programs, target, name) && any(!isnothing, [from; starts]) && push!(merge.taken, name)
    end
    # When only the target changed the function, its version stays.
    comes_from_source(name) = name in merge.taken || get_text(programs, source, name) == get_text(programs, target, name) || is_new(name)
    users = find_reached(programs[source].texts, filter(comes_from_source, list_starts(merge)))
    append!(merge.reached, filter(name -> haskey(users, name), find_absent(programs, source, target, names)))
    for name in (has_used ? merge.reached : [])
        union!(merge.taken, find_needed(programs, source, programs[target].texts, name))
    end
    for name in (has_used ? names : [])
        is_wanted = comes_from_source(name)
        called = something(get_text(programs, is_wanted ? source : target, name), (; called = nothing)).called
        # The target does not know which method of `length` a call needs when it does not have the method.
        is_wanted || called === nothing || !is_length(called) || continue
        union!(merge.taken, find_needed(programs, source, programs[target].texts, called))
    end
    append!(merge.names, sort!(collect(setdiff(merge.taken, merge.names))))
    return merge
end

"""
The functions that only the source has and that a function of the target can use, without those that the merge brings already: each method of `length`, and what a text of the target calls. A function
of the target still calls a function that the target deleted.
"""
function find_absent(programs, source, target, names)
    texts = programs[target].texts
    is_called(name) = any(text -> text.called == name, values(texts))
    return sort!(filter(name -> !haskey(texts, name) && !(name in names) && (is_length(name) || is_called(name)), collect(keys(programs[source].texts))))
end

"The functions from which the server follows the uses, in its order: as the command names them, or with `--known` from the oldest one on."
list_starts(merge) = something(merge.only, sort(merge.names; by = get_age))

"The functions that some functions of a program reach, also through functions that both programs have, each one with the first function that calls it (decision 334)."
function find_reached(texts, starts)
    users, waiting = Dict{Symbol,Symbol}(), filter(name -> haskey(texts, name), starts)
    listed = Set(waiting)
    while !isempty(waiting)
        name = popfirst!(waiting)
        called = texts[name].called
        (called === nothing || !haskey(texts, called) || called in listed) && continue
        users[called] = name
        push!(listed, called)
        push!(waiting, called)
    end
    return users
end

"A called function that a program has and some texts do not have, with what it uses and they do not have, and so on."
function find_needed(programs, source, texts, called)
    needed = Symbol[]
    while called !== nothing && haskey(programs[source].texts, called) && !haskey(texts, called) && !(called in needed)
        push!(needed, called)
        called = get_text(programs, source, called).called
    end
    return needed
end

"""
The merge of some functions in the model. Return the texts of the merged program, and the functions with a conflict. `decide` gives the text that holds for one
of them, or `nothing` for none.
"""
function merge_model(decide, programs, source, target, names, taken = ())
    texts, conflicts = copy(programs[target].texts), Symbol[]
    for name in names
        from, into = get_text(programs, source, name), get_text(programs, target, name)
        starts = name in taken ? [into] : find_start_texts(programs, source, target, name)
        (from == into || all(==(from), starts)) && continue
        is_conflict = !all(==(into), starts)
        is_conflict && push!(conflicts, name)
        text = is_conflict ? decide(name) : from
        text === nothing ? delete!(texts, name) : (texts[name] = text)
    end
    return texts, sort!(conflicts)
end

"The report of a small merge in the model, with the same words as the server. `texts` are those of the merged program, and `given` has the functions of the input."
function make_model_report(programs, merge, texts, given, source_name, target_name)
    (; source, target) = merge
    sources, before = programs[source].texts, programs[target].texts
    merged = filter(name -> haskey(texts, name), merge.names)
    missing_things, differ, needed = Dict{String,Vector{Symbol}}(), Dict{String,Vector{Symbol}}(), Set{Symbol}()
    for name in merged
        called = texts[name].called
        called === nothing && continue
        haskey(sources, called) || continue
        if !haskey(texts, called)
            # The source knows only for its own version which method a call selects. For another one, the function is missing, but no text names `length`.
            is_known = texts[name] == get(sources, name, nothing)
            is_known || !is_length(called) || continue
            push!(get!(missing_things, is_known ? show_name(called) : "$called", Symbol[]), name)
            union!(needed, find_needed(programs, source, texts, called))
        elseif sources[called] != texts[called]
            push!(get!(differ, show_name(called), Symbol[]), name)
        end
    end
    # A decision can give another text, which does not need what the text of the source reaches. A function that comes with the missing ones is not in the list.
    users = find_reached(sources, filter(name -> haskey(sources, name) && get(texts, name, nothing) == sources[name], list_starts(merge)))
    for name in setdiff(filter(name -> haskey(users, name) && !haskey(texts, name), merge.reached), needed)
        push!(get!(missing_things, show_name(name), Symbol[]), users[name])
        union!(needed, find_needed(programs, source, texts, name))
    end
    reaches(name) = haskey(sources, name) && (name in merged || sources[name].called !== nothing && reaches(sources[name].called))
    source_tests = filter(name -> is_test(name) && !haskey(texts, name) && !(name in merge.names) && reaches(name), collect(keys(sources)))
    open_names = filter(collect(union(keys(sources), keys(texts)))) do name
        from = get(sources, name, nothing)
        return !(name in merge.names) && from != get(texts, name, nothing) && any(!=(from), find_start_texts(programs, source, target, name))
    end
    function describe(name)
        from, into, now = (get(side, name, nothing) for side in (sources, before, texts))
        now === nothing && return into === nothing ? "$target_name deleted it" : from === nothing ? "$source_name deleted it" : "removed"
        return name in given ? "from the text" : now != from ? "$target_name has a newer version" : now == into ? "the same in both" : "from $source_name"
    end
    show_names(names) = sort!(show_name.(names))
    show_uses(uses) = sort!([name => show_names(users) for (name, users) in uses])
    return make_report(; only = merge.only === nothing ? nothing : sort!([show_name(name) => describe(name) for name in merge.only]),
                       missing_things = show_uses(missing_things), with_used = length(needed), differ = show_uses(differ), source_tests = show_names(source_tests),
                       new_methods = show_names(filter(name -> is_length(name) && !haskey(texts, name), open_names)),
                       deleted = show_names(filter(name -> !haskey(sources, name), open_names)), still_open = length(open_names))
end

# Each third function is a method of the function `length` of the language, for a struct of its own that each branch has: `f3` is `length(S3)`.
const LENGTH_COUNT = 30
const STRUCTS = join(("struct S$index\n value::Int\nend\n" for index in 3:3:LENGTH_COUNT))
get_age(name) = parse(Int, match(r"\d+", string(name)).match)
is_test(name) = startswith(string(name), "test_")
is_length(name) = !is_test(name) && get_age(name) % 3 == 0 && get_age(name) <= LENGTH_COUNT
make_reference(name) = is_length(name) ? "length(S$(get_age(name)))" : string(name)
show_name(name) = is_length(name) ? make_reference(name) : is_test(name) ? "$name()" : "$name(Int)"
make_call(name, argument) = is_length(name) ? "length(S$(get_age(name))($argument))" : "$name($argument)"

function make_text(name, (; number, called))
    is_test(name) && return "function $name()\n return $(called === nothing ? 1 : make_call(called, 1)) > $number\nend"
    head, argument = is_length(name) ? ("Base.length(x::S$(get_age(name)))", "x.value") : ("$name(x::Int)", "x")
    return "function $head\n return $(called === nothing ? "" : "$(make_call(called, argument)) + ")$number\nend"
end

"The name in the model of a function or of `length(S3)`, whose number is `index`."
find_name(name, index) = Symbol(something(name, index === nothing ? nothing : "f$index"))

"The functions of a program, from the text that the server shows. A function that calls a name without a definition there shows the name with its number."
function read_functions(text)
    argument = raw"(?:x|x\.value|1)"
    call = "(?:length\\(S(\\d+)\\($argument\\)\\)|(\\w+?)[₀-₉]*\\($argument\\))"
    pattern = Regex("function (?:(\\w+)\\((?:x::Int)?\\)|Base\\.length\\(x::S(\\d+)\\))\n    return (?:(?:1|$call) [+>] )?(\\d+)\nend")
    return Dict{Symbol,ModelText}(find_name(name, index) => (; number = parse(Int, number),
                                                             called = called_index === called === nothing ? nothing : find_name(called, called_index))
                                  for (name, index, called_index, called, number) in eachmatch(pattern, text))
end

remove_small_numbers(text) = replace(text, r"[₀-₉]+" => "")

"A report with the results of the named functions in the order of their names. The server sorts a name with its small number, which the model does not know."
sort_results(report) = replace(report, r"(?<=^\"only\": \[)[^\]]*" => results -> join(sort!(split(results, r", (?=\{)")), ", "))
read_program_number(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])

"""
Make random edits, small merges and full merges in some branches of two servers, of which one collects before a command. A program also gets an origin with a larger
number, as a copy from another store can give it one. Compare the answers of the servers with each other, and the programs and the reports with the model. Return how
many steps of each kind there were.
"""
function compare_small_merges(random, step_count)
    counts = Dict(name => 0 for name in (:different, :edits, :small, :used, :replaced, :known, :full, :conflicts, :refused, :rules, :later, :collects))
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
        # A collect deletes results of tests, so the server can run a test again. And a new thing can get the small number of one that went away.
        make_plain(text) = remove_small_numbers(replace(text, r"\"(compiled|ran)_count\": \d+" => ""))
        make_plain(answer) == make_plain(other) || fail("after a collect, $(join(arguments, ' ')) gives\n$(other)and without it\n$answer")
        return answer
    end
    function check(branch)
        texts, expected = read_functions(ask("show", branch)), programs[branches[branch]].texts
        texts == expected || fail("the branch $branch has $(sort!(collect(texts); by = first)), and the model has $(sort!(collect(expected); by = first))")
    end
    "Make an edit, and give the branch the program that it wrote."
    function edit!(branch, name, text)
        answer = text === nothing ? ask("delete", branch, make_reference(name)) : ask("set", branch; input = make_text(name, text))
        number, known = read_program_number(answer), branches[branch]
        number == known && return
        texts = copy(programs[known].texts)
        text === nothing ? delete!(texts, name) : (texts[name] = text)
        programs[number], branches[branch] = ModelProgram(texts, [(known, :all)]), number
    end
    """
    Merge the functions `only`, or with `--known` those that both programs have, or all. `decide` says which text holds for a function with a conflict, and
    `options` are the other options of a small merge.
    """
    function merge!(decide, source, target, only, options...)
        from, into = branches[source], branches[target]
        is_small = only !== nothing || "--known" in options
        words = only === nothing ? [options...] : ["--only"; make_reference.(only); options...]
        is_small && push!(words, "--all")
        # A function that the source does not have must come from a program from which the merge starts.
        lacking = only === nothing ? Symbol[] : filter(only) do name
            haskey(programs[from].texts, name) && return false
            return !haskey(programs[into].texts, name) || all(isnothing, find_start_texts(programs, from, into, name))
        end
        if !isempty(lacking)
            counts[:refused] += 1
            answer = ask("merge", source, target, words...)
            answer == "{\"error\": \"the branch $source has no $(make_reference(first(lacking)))\"}\n" || fail("the merge of $lacking gives $answer")
            return
        end
        merge = is_small ? make_model_merge(programs, from, into, only, "--with-used" in options, "--replace" in options) : nothing
        names = is_small ? merge.names : union(keys.((programs[from].texts, programs[into].texts))...)
        texts, conflicts = merge_model(decide, programs, from, into, names, is_small ? merge.taken : ())
        answer = ask("merge", source, target, words...)
        given = filter(name -> decide(name) !== nothing, conflicts)
        if !isempty(conflicts)
            counts[:conflicts] += length(conflicts)
            slots = sort!([find_name(found["name"], found["index"]) for found in eachmatch(r"\{\"slot\": \"(?:length\(S(?<index>\d+)\)|(?<name>\w+)\((?:Int)?\))\", \"part\"", answer)])
            slots == conflicts || return fail("the merge of $source $from into $target $into has the conflicts $slots, and the model has $conflicts:\n$answer")
            input = join((make_text(name, decide(name)) for name in given), "\n")
            answer = ask("merge", source, target, make_reference.(setdiff(conflicts, given))..., words..., "-"; input)
        end
        contains(answer, "\"program\"") && !contains(answer, "\"conflicts\"") || return fail("the merge of $source $from into $target $into gives $answer")
        # The name of a function that went away has its small number when another one still calls it.
        given_report = remove_small_numbers(read_report(answer))
        report = is_small ? make_model_report(programs, merge, texts, given, source, target) : given_report
        sort_results(given_report) == sort_results(report) || fail("the merge of $source $from into $target $into with $words says\n$given_report\nand the model\n$report")
        number = read_program_number(answer)
        if !is_small && (from in find_model_ancestors(programs, into, :all) || into in find_model_ancestors(programs, from, :all))
            is_moved = !(from in find_model_ancestors(programs, into, :all))
            number == (is_moved ? from : into) || return fail("the merge of $source $from into $target $into with $words made the program $number:\n$answer")
        elseif is_small && isempty(merge.taken) && all(name -> all(==(get_text(programs, from, name)), find_start_texts(programs, from, into, name)), names)
            number == into || return fail("the merge of $source $from into $target $into with $words made the program $number:\n$answer")
        else
            haskey(programs, number) && fail("the merge of $source $from into $target $into gives the old program $number")
            programs[number] = ModelProgram(texts, [(into, :all); is_small ? [(from, name) for name in names] : (from, :all)])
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
    "Some functions of two branches, or none when the edits deleted all functions of both."
    function choose_names(source, target)
        known = sort!(collect(union(keys.((programs[branches[source]].texts, programs[branches[target]].texts))...)))
        return isempty(known) ? known : unique(rand(random, known, rand(random, 1:3)))
    end
    "A text of a function, which can call an older one of the branch."
    function choose_text(branch, name)
        older = sort!(filter(other -> !is_test(other) && get_age(other) < get_age(name), collect(keys(programs[branches[branch]].texts))))
        return (; number = rand(random, 1:3), called = isempty(older) || rand(random) < 0.4 ? nothing : rand(random, older))
    end

    names = [Symbol("f$index") for index in 1:4]
    first_text = (; number = 1, called = nothing)
    answer = ask("set", "main"; input = STRUCTS * join((make_text(name, first_text) for name in names), "\n"))
    number = read_program_number(answer)
    programs[number], branches["main"], name_count[] = ModelProgram(Dict(name => first_text for name in names), []), number, length(names)
    for branch in ("a", "b", "c")
        ask("branch", branch, "main")
        branches[branch] = number
    end
    for step in 1:step_count
        source, target = first(shuffle(random, sort!(collect(keys(branches)))), 2)
        kind = rand(random)
        decide(name) = (; number = Int(hash((step, name)) % 3 + 1), called = nothing)
        decide_or_remove(name) = hash((name, step)) % 4 == 0 ? nothing : decide(name)
        if kind < 0.45
            counts[:edits] += 1
            texts = programs[branches[target]].texts
            # A new function gets a new name, because a name that comes back is another function.
            if isempty(texts) || rand(random) < 0.25
                name = Symbol(rand(random) < 0.3 ? "test_" : "f", name_count[] += 1)
                edit!(target, name, choose_text(target, name))
            else
                # An old text can come back.
                name = rand(random, sort!(collect(keys(texts))))
                edit!(target, name, rand(random) < 0.15 ? nothing : choose_text(target, name))
            end
        elseif kind < 0.75
            counts[:small] += 1
            names = choose_names(source, target)
            options = [option for (option, share) in ("--with-used" => 0.3, "--replace" => 0.3) if rand(random) < share]
            counts[:used] += "--with-used" in options
            counts[:replaced] += "--replace" in options
            isempty(names) || merge!(decide_or_remove, source, target, names, options...)
        elseif kind < 0.82
            counts[:known] += 1
            merge!(decide_or_remove, source, target, nothing, "--known", (rand(random) < 0.3 ? ("--with-used",) : ())...)
        elseif kind < 0.92
            counts[:full] += 1
            merge!(decide_or_remove, source, target, nothing)
        elseif kind < 0.95
            # Small merges in any order and then the full one give the program of one full merge with the same decisions.
            counts[:rules] += 1
            foreach(branch -> (ask("branch", branch, target); branches[branch] = branches[target]), ("x", "y"))
            for _ in 1:rand(random, 1:3)
                names = filter(name -> haskey(programs[branches[source]].texts, name), choose_names(source, "x"))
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
