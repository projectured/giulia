# How often an edit of a program with modules needs a word that its link to another module does not have yet. The program is a git repository of Julia packages. Each `using Other` stands
# for a link to the version of `Other` at the time of the link, so a word that `Other` exports later needs a move of the link, or the long form `Other.word`.
#
#   julia --startup-file=no probe/count-link-moves.jl <repository> <number of commits> [--list]
#
# For each commit, the probe takes the definitions that the commit gives or changes, and the words in them that come from a link. It starts with each link at the newest version. With
# `--list`, it prints each move.

const REPOSITORY, COMMIT_COUNT = ARGS[1], parse(Int, ARGS[2])
const IS_LISTED = "--list" in ARGS
git(words...) = read(Cmd(`git -C $REPOSITORY $(collect(words))`), String)

# ------------------------------------------------------------------------------------------------------------------------ what a file has

"A definition at the top level: its names, the words that it uses with their numbers, and the hash of its tree."
struct Definition
    names::Vector{Symbol}
    uses::Vector{Pair{Symbol,Int32}}
    key::UInt
end

"The items of a file or of a module, in their order: `:module`, `:include`, `:using`, `:import`, `:export` and `:definition`."
struct Item
    kind::Symbol
    name::Symbol                             # the module, or the module of a `using` or an `import`
    path::String                             # the file of an `include`
    words::Vector{Symbol}                    # the words of an `export`, or those behind the `:`
    items::Vector{Item}
    definition::Union{Nothing,Definition}
end

remove_lines(node) = node
function remove_lines(node::Expr)
    node.head == :macrocall && return Expr(:macrocall, node.args[1], (remove_lines(argument) for argument in node.args[3:end])...)
    return Expr(node.head, (remove_lines(argument) for argument in node.args if !(argument isa LineNumberNode))...)
end

"The names that a pattern on the left of `=`, an argument or the variable of a loop gives a value."
function add_bound!(bound, node)
    if node isa Symbol
        push!(bound, node)
    elseif node isa Expr && node.head in (:tuple, :parameters, :(...))
        foreach(argument -> add_bound!(bound, argument), node.args)
    elseif node isa Expr && node.head in (:(::), :kw, :(=), :escape) && length(node.args) > 0
        node.head == :(::) && length(node.args) == 1 || add_bound!(bound, node.args[1])
    end
end

get_head(node) = node isa Expr && node.head in (:where, :(::)) && length(node.args) > 0 ? get_head(node.args[1]) : node

function add_bound_names!(bound, node)
    node isa Expr || return
    if node.head in (:function, :->, :(=), :macro) && length(node.args) > 0
        head = get_head(node.args[1])
        if head isa Expr && head.head == :call
            foreach(argument -> add_bound!(bound, argument), head.args[2:end])
        else
            add_bound!(bound, head)
        end
    elseif node.head == :where
        foreach(argument -> add_bound!(bound, argument isa Expr && argument.head in (:<:, :>:) ? argument.args[1] : argument), node.args[2:end])
    elseif node.head in (:for, :let, :generator, :comprehension)
        for part in node.args
            part isa Expr && part.head in (:(=), :block) || continue
            foreach(pair -> pair isa Expr && pair.head == :(=) && add_bound!(bound, pair.args[1]), part.head == :block ? part.args : [part])
        end
    elseif node.head == :struct
        foreach(field -> add_bound!(bound, field isa Expr && field.head == :(=) ? field.args[1] : field), node.args[3].args)
    elseif node.head == :kw
        add_bound!(bound, node.args[1])
    elseif node.head == :catch || node.head == :try
        length(node.args) > 1 && add_bound!(bound, node.args[2])
    end
    foreach(argument -> add_bound_names!(bound, argument), node.args)
end

function add_uses!(uses, node)
    if node isa Symbol
        uses[node] = get(uses, node, 0) + 1
    elseif node isa Expr
        # `Other.word` is the long form, and `object.field` is no word.
        node.head == :. && length(node.args) == 2 && node.args[2] isa QuoteNode && return add_uses!(uses, node.args[1])
        foreach(argument -> add_uses!(uses, argument), node.args)
    end
end

function list_defined(node)
    node isa Expr || return Symbol[]
    head = node.head
    head in (:macrocall, :block, :toplevel) && return reduce(vcat, (list_defined(argument) for argument in node.args[(head == :macrocall ? 2 : 1):end]); init = Symbol[])
    head in (:const, :global) && return list_defined(node.args[1])
    name = head in (:function, :(=)) ? get_head(node.args[1]) : head == :macro ? node.args[1] : head == :struct ? node.args[2] : head in (:abstract, :primitive) ? node.args[1] : nothing
    while name isa Expr && name.head in (:call, :<:, :curly, :where, :(::))
        name = name.args[1]
    end
    name isa Symbol || return Symbol[]
    return [head == :macro ? Symbol("@", name) : name]
end

make_item(kind; name = Symbol(), path = "", words = Symbol[], items = Item[], definition = nothing) = Item(kind, name, path, words, items, definition)
get_last_text(node) = node isa String ? node : node isa Expr && !isempty(node.args) ? get_last_text(node.args[end]) : ""

function add_items!(items, node)
    node isa Expr || return
    if node.head in (:toplevel, :block)
        foreach(argument -> add_items!(items, argument), node.args)
    elseif node.head == :module
        inner = Item[]
        add_items!(inner, node.args[3])
        push!(items, make_item(:module; name = node.args[2], items = inner))
    elseif node.head in (:using, :import)
        for part in node.args
            path, words = part.head == :(:) ? (part.args[1], part.args[2:end]) : (part, nothing)
            path.head == :as && (path = path.args[1])
            names = words === nothing ? Symbol[] : [last((word.head == :as ? word.args[1] : word).args) for word in words]
            push!(items, make_item(words === nothing ? node.head : :import; name = last(path.args), words = names))
        end
    elseif node.head in (:export, :public)
        node.head == :export && push!(items, make_item(:export; words = Symbol[word for word in node.args if word isa Symbol]))
    elseif node.head == :call && node.args[1] == :include
        push!(items, make_item(:include; path = get_last_text(node.args[end])))
    elseif node.head == :macrocall && node.args[1] == GlobalRef(Core, Symbol("@doc"))
        add_items!(items, node.args[end])
    else
        plain = remove_lines(node)
        uses, bound = Dict{Symbol,Int}(), Set{Symbol}()
        add_uses!(uses, plain)
        add_bound_names!(bound, plain)
        defined = list_defined(plain)
        foreach(name -> name in defined || delete!(uses, name), bound)
        push!(items, make_item(:definition; definition = Definition(defined, [word => Int32(count) for (word, count) in uses], hash(plain))))
    end
end

const FILE_ITEMS = Dict{String,Vector{Item}}()
const READER = open(`git -C $REPOSITORY cat-file --batch`, "r+")
function read_items(blob)
    get!(FILE_ITEMS, blob) do
        println(READER, blob)
        text = String(read(READER, parse(Int, split(readline(READER))[3])))
        read(READER, 1)
        items = Item[]
        add_items!(items, Meta.parseall(text))
        return items
    end
end

# ----------------------------------------------------------------------------------------------------------------- the modules of a commit

mutable struct ModuleFacts
    links::Set{Symbol}                       # the modules of `using Other`
    imported::Dict{Symbol,Symbol}            # a word behind `:`, and its module
    exports::Set{Symbol}
    own::Set{Symbol}
    definitions::Dict{UInt,Definition}
end
ModuleFacts() = ModuleFacts(Set{Symbol}(), Dict{Symbol,Symbol}(), Set{Symbol}(), Set{Symbol}(), Dict{UInt,Definition}())

function read_modules(commit)
    files = Dict{String,String}()
    for line in eachline(IOBuffer(git("ls-tree", "-r", commit)))
        details, path = split(line, '\t')
        endswith(path, ".jl") && (files[path] = split(details)[3])
    end
    by_name = Dict{String,Vector{String}}()
    foreach(path -> push!(get!(by_name, basename(path), String[]), path), keys(files))
    modules, included = Dict{Symbol,ModuleFacts}(), Set{String}()
    function find_file(folder, path)
        found = normpath(joinpath(folder, path))
        haskey(files, found) && return found
        paths = filter(other -> endswith(other, "/" * lstrip(path, ['.', '/'])), get(by_name, basename(path), String[]))
        return length(paths) == 1 ? only(paths) : ""
    end
    function visit(items, folder, current)
        for item in items
            if item.kind == :module
                visit(item.items, folder, get!(ModuleFacts, modules, item.name))
            elseif item.kind == :include
                path = find_file(folder, item.path)
                path == "" && continue
                push!(included, path)
                current === nothing || visit(read_items(files[path]), dirname(path), current)
            elseif current === nothing
                continue
            elseif item.kind == :using || item.kind == :import && isempty(item.words)
                item.kind == :using && push!(current.links, item.name)
            elseif item.kind == :import
                foreach(word -> current.imported[word] = item.name, item.words)
            elseif item.kind == :export
                union!(current.exports, item.words)
            else
                union!(current.own, item.definition.names)
                current.definitions[item.definition.key] = item.definition
            end
        end
    end
    for path in sort!(collect(keys(files)))
        startswith(path, r"source/|package/|example/|test/") && any(item -> item.kind == :module, read_items(files[path])) && visit(read_items(files[path]), dirname(path), nothing)
    end
    return modules
end

# -------------------------------------------------------------------------------------------------------------------------- the commits

"A word that a changed definition of `user` uses, and that the link to `owner` does not have."
struct Move
    user::Symbol
    owner::Symbol
    word::Symbol
    use_count::Int
    kind::Symbol                             # :rename, :same_commit or :earlier
end

all_commits = split(git("rev-list", "--topo-order", "--no-merges", "-n", string(COMMIT_COUNT), "HEAD"))
wanted = Set(all_commits)
order = reverse(split(git("rev-list", "--topo-order", "-n", string(3 * COMMIT_COUNT), "HEAD")))
order = order[findfirst(in(wanted), order):end]
parents = Dict(first(words) => words[2:end] for words in split.(split(git("rev-list", "--parents", "-n", string(3 * COMMIT_COUNT), "HEAD"), '\n'; keepempty = false)))

const Pins = Dict{Tuple{Symbol,Symbol},Set{Symbol}}
const MODULES, PINS = Dict{String,Dict{Symbol,ModuleFacts}}(), Dict{String,Pins}()
find_modules(commit) = get!(() -> read_modules(commit), MODULES, commit)
make_pins(modules) = Pins((user, owner) => modules[owner].exports for (user, facts) in modules for owner in facts.links if haskey(modules, owner))
find_pins(commit) = get!(() -> make_pins(find_modules(commit)), PINS, commit)
uses_word(facts, word) = any(definition -> any(use -> first(use) == word, definition.uses), values(facts.definitions))

function find_moves(old, new, pins)
    moves, changed_modules, unsafe = Move[], Set{Symbol}(), Set{Tuple{Symbol,Symbol}}()
    for (user, facts) in new
        old_facts = get(old, user, ModuleFacts())
        changed = [definition for (key, definition) in facts.definitions if !haskey(old_facts.definitions, key)]
        isempty(changed) && continue
        push!(changed_modules, user)
        for owner in facts.links
            haskey(new, owner) && owner in old_facts.links && haskey(pins, (user, owner)) || continue
            exports, pinned = new[owner].exports, pins[(user, owner)]
            old_exports = haskey(old, owner) ? old[owner].exports : Set{Symbol}()
            counts = Dict{Symbol,Int}()
            for definition in changed, (word, count) in definition.uses
                word in exports && !(word in pinned) && !(word in facts.own) && !haskey(facts.imported, word) && (counts[word] = get(counts, word, 0) + count)
            end
            isempty(counts) && continue
            lost = [word for word in setdiff(old_exports, exports) if uses_word(old_facts, word) && !uses_word(facts, word)]
            for (word, count) in counts
                push!(moves, Move(user, owner, word, count, !(word in old_exports) ? (isempty(lost) ? :same_commit : :rename) : :earlier))
            end
            # A move of the link by itself is safe when no word that the module uses gets another meaning. A word that went to another module keeps its meaning by the link to that one, and two
            # links can give one word when they mean one definition, because only one of the two modules defines it.
            others = [other for other in facts.links if other != owner && haskey(new, other)]
            is_plain(word) = !(word in facts.own) && !haskey(facts.imported, word) && uses_word(facts, word)
            get_words(other) = get(pins, (user, other), new[other].exports)
            departed = filter(word -> !(word in exports) && is_plain(word) && !any(other -> word in get_words(other), others), collect(pinned))
            lost_words = filter(word -> !any(other -> word in new[other].exports, others), departed)
            double_words = filter(word -> is_plain(word) && word in new[owner].own && any(other -> word in get_words(other) && word in new[other].own, others), collect(setdiff(exports, pinned)))
            for (reason, words) in ("second-link" => setdiff(departed, lost_words), "lost" => lost_words, "double" => double_words)
                IS_LISTED && !isempty(words) && println(reason, " ", user, " ", owner, " ", join(words, ","))
            end
            isempty(lost_words) && isempty(double_words) || push!(unsafe, (user, owner))
        end
    end
    return moves, changed_modules, unsafe
end

# The place of the last commit in the order that has a commit as a parent.
const LAST_USES = Dict(old => place for (place, commit) in enumerate(order) for old in parents[commit])
results = []
for (place, commit) in enumerate(order)
    new, olds = find_modules(commit), parents[commit]
    pins = Pins()
    for old in olds, (link, words) in find_pins(old)
        pins[link] = haskey(pins, link) ? union(pins[link], words) : words
    end
    moves, changed_modules, unsafe = find_moves(find_modules(first(olds)), new, pins)
    for (link, words) in make_pins(new)
        (!haskey(pins, link) || any(move -> (move.user, move.owner) == link, moves)) && (pins[link] = words)
    end
    PINS[commit] = pins
    if commit in wanted
        old = find_modules(first(olds))
        new_links = sum((length(setdiff(facts.links, get(old, user, ModuleFacts()).links)) for (user, facts) in new if haskey(old, user)); init = 0)
        new_imports = sum((length(setdiff(keys(facts.imported), keys(get(old, user, ModuleFacts()).imported))) for (user, facts) in new if haskey(old, user)); init = 0)
        push!(results, (; commit, moves, changed = length(changed_modules), unsafe, new_links, new_imports))
        IS_LISTED && !isempty(changed_modules) && println("commit ", first(commit, 9), " ", join(sort!(string.(collect(changed_modules))), ","), " ", new_links, " ", new_imports)
        IS_LISTED && for move in moves
            println("move ", first(commit, 9), " ", move.kind, " ", move.user, " ", move.owner, " ", move.word, " ", move.use_count, (move.user, move.owner) in unsafe ? " unsafe" : "")
        end
    end
    # Only the parents of later commits stay.
    for other in collect(keys(MODULES))
        last_use = get(LAST_USES, other, 0)
        last_use <= place && other != commit && (delete!(MODULES, other); delete!(PINS, other))
    end
end

report(label, value) = println(rpad(label, 100), value)
newest = find_modules(last(order))
report("modules, with a link, links between them", (length(newest), count(facts -> !isempty(facts.links), values(newest)), length(make_pins(newest))))
report("commits", length(results))
code = filter(result -> result.changed > 0, results)
report("commits that change a definition in a module", length(code))
report("  of these: that change definitions in more than one module", count(result -> result.changed > 1, code))
has(result, kinds...) = any(move -> move.kind in kinds, result.moves)
report("commits with a word that a link does not have", count(result -> !isempty(result.moves), code))
report("  only words with a new name in this commit", count(result -> has(result, :rename) && !has(result, :same_commit, :earlier), code))
report("  with a word that the same commit adds to the other module", count(result -> has(result, :same_commit), code))
report("  only words that an earlier commit added", count(result -> has(result, :earlier) && !has(result, :same_commit), code))
needs(result) = has(result, :same_commit, :earlier)
moves(result) = filter(move -> move.kind != :rename, result.moves)
links(result) = unique((move.user, move.owner) for move in moves(result))
report("commits that need a move, without new names", count(needs, code))
for limit in (1, 2, 3, 5, 10)
    report("  with at most $limit uses of all new words", count(result -> needs(result) && sum(move.use_count for move in moves(result)) <= limit, code))
end
for limit in (1, 2, 5)
    report("  with at most $limit links to move", count(result -> needs(result) && length(links(result)) <= limit, code))
end
report("links to move in all these commits", sum(length(links(result)) for result in code; init = 0))
report("  where a move gives a used word another meaning or none", sum(length(filter(in(links(result)), collect(result.unsafe))) for result in code; init = 0))
report("commits with a new `using` in a module that was there", count(result -> result.new_links > 0, code))
report("commits with a new word behind `import Other:`", count(result -> result.new_imports > 0, code))
