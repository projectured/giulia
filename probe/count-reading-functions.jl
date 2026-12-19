# Counts the functions of `compiler/` and `server/` that only read, by the two rules of section 7 of the plan
# plan/pending/a-method-says-what-it-requires-and-provides.md: count 1 of its step 1.
#
#   rule 1   a method only reads when its body has no assignment to a field or to an element, no call of `push!`, `pop!`, `fix_address!`,
#            `free_address!`, `GC.gc`, `objectid` or `ccall`, and each method that it calls only reads. The source has no declaration of a
#            pure C function, so each `ccall` counts.
#   rule 2   as rule 1, but a method can change a value that it made itself, and a value that a method that it called made.
#
# Each rule has the variant `ask`, in which a call of `ask` is a read. `ask` keeps the answers of the compiler in the program: a check that
# asks a question gives the program a question more, and the open question a read more, but no answer changes. Rule 2 also has the variant
# `kept`, in which a call of a method of the list `KEPT` is a read.
#
# The files of `compiler/` belong to two programs: the compiler program, with `NoStore.gl`, and the server program, with the files of the
# store. A call goes to a method of its own program, so the probe counts each program alone.
#
# The probe reads the source with the parser of Julia, and does not use the compiler. Its limits:
#   - a call goes to each method with its name and its count of arguments, because the probe does not know the types of the arguments;
#   - rule 2 does not follow the order of the statements: a local variable holds each value that one of its assignments gives it;
#   - a value has two sets of sources: its own one, and the one of the values that it holds. A source is a value that the method made,
#     an argument, or a value outside of the method. A value of a plain type holds no source.
# So the probe passes no method that a correct rule refuses, and it can refuse a method that a finer rule passes.
#
# Run: julia --startup-file=no probe/count-reading-functions.jl [--list] [--reached] [--writers] [--why <function> ...]
#   --list      the functions with `is_` or `has_` that each rule refuses
#   --reached   for each function with `is_` or `has_` that rule 2 refuses, the methods with a write of their own that it reaches
#   --writers   all such methods, and not only the first 15
#   --why       the chain of reasons by rule 2 of each method of the named functions
const ROOT = dirname(@__DIR__)
const PLAIN_TYPES = Set([:Int, :UInt8, :Int32, :UInt32, :UInt64, :Bool, :String, :Nothing, :Cvoid, :Ptr])
const LANGUAGE_WRITES = Set([:push!, :pop!])                    # change their first argument
const LANGUAGE_EFFECTS = Set([:fix_address!, :free_address!, :objectid, :ccall])
const LANGUAGE_READS = Set([:length, :codeunit, :ncodeunits, :div, :rem, :xor, :error, :copy])

# The methods that keep what they read, so that a later read is faster: the answers of the compiler, the table of names, the entries of the
# things of a bound program, and the reads of the store with SQLite. The variant `kept` counts their writes as reads. This list is a choice
# of the probe: each of these methods also changes a value that a later read can see, such as the number of a new name.
const KEPT = Set([:ask, :get_number!, :get_thing!, :get_named_things!,
                  :load_thing!, :load_members!, :load_users!, :load_named_things!, :get_stored_thing!, :read_thing!, :read_links!, :load_name!,
                  :load_names!, :find_name_number!, :set_name_number!, :load_question!, :get_answer_text!, :prepare_query!, :prepare_statement,
                  :bind_number!, :bind_text!, :bind_numbers!, :next_row!, :end_rows!, :read_number_column, :read_text_column,
                  :read_numbers_column, :check_database, :read_c_text, :read_memory, :read_text, :find_stored_text, :read_version])

struct Method
    name::Symbol
    folder::String
    file::String
    line::Int
    arguments::Vector{Symbol}
    types::Vector{Any}
    result_type::Any              # the promise of the type of the result, or `:Any`
    body::Any
end

struct StructType
    is_mutable::Bool
    types::Vector{Any}
end

# ------------------------------------------------------------------------------------------------------------------ the source

"The files of the compiler program, which `src/CompilerInJulia.jl` names, and those of the server program, which `server/groups` names."
function read_program_paths()
    text = read(joinpath(ROOT, "src", "CompilerInJulia.jl"), String)
    list = match(r"const FILES = (\[[^\]]*\])", text).captures[1]
    compiler = [joinpath(ROOT, "compiler", name * ".gl") for name in eval(Meta.parse(list))]
    server = [joinpath(ROOT, line) for line in readlines(joinpath(ROOT, "server", "groups")) if !isempty(line)]
    return ["compiler" => compiler, "server" => server]
end

function read_methods(paths::Vector{String})
    methods, structs = Method[], Dict{Symbol,StructType}()
    for path in paths
        folder, file = basename(dirname(path)), basename(path)
        tree = Meta.parseall(read(path, String); filename = path)
        line = 0
        for node in tree.args
            if node isa LineNumberNode
                line = node.line
            elseif node isa Expr && node.head === :function
                signature, result_type = node.args[1], :Any
                signature.head === :(::) && ((signature, result_type) = signature.args)
                arguments = signature.args[2:end]
                push!(methods, Method(signature.args[1], folder, file, line, [a isa Expr ? a.args[1] : a for a in arguments],
                                      [a isa Expr ? a.args[2] : :Any for a in arguments], result_type, node.args[2]))
            elseif node isa Expr && node.head === :struct
                name = node.args[2] isa Expr ? node.args[2].args[1] : node.args[2]
                fields = [f for f in node.args[3].args if f isa Expr && f.head === :(::)]
                structs[name] = StructType(node.args[1], [f.args[2] for f in fields])
            end
        end
    end
    return methods, structs
end

"Whether a value of the type holds no value that can change."
function is_plain_type(type, structs, seen = Set{Symbol}())
    type in PLAIN_TYPES && return true
    type isa Expr && type.head === :curly && type.args[1] === :Ptr && return true
    type isa Symbol && haskey(structs, type) || return false
    type in seen && return true
    push!(seen, type)
    struct_type = structs[type]
    return !struct_type.is_mutable && all(field -> is_plain_type(field, structs, seen), struct_type.types)
end

# ------------------------------------------------------------------------------------------------------------------ rule 1

"The reasons in the body of a method itself, and the calls of methods of the program, as name and count of arguments."
function find_direct_writes(method::Method, function_names::Set{Symbol}; reads::Set{Symbol})
    reasons, calls = Set{String}(), Set{Tuple{Symbol,Int}}()
    function walk(node)
        node isa Expr || return
        if node.head in (:(=), :+=, :-=, :*=, :|=, :&=, :<<=, :>>=) && node.args[1] isa Expr
            target = node.args[1]
            target.head === :. && push!(reasons, "an assignment to a field")
            target.head === :ref && push!(reasons, "an assignment to an element")
        elseif node.head === :call
            callee = node.args[1]
            if callee isa Expr && callee.head === :. && callee.args[1] === :GC
                push!(reasons, "GC.gc")
            elseif callee in LANGUAGE_WRITES || callee in LANGUAGE_EFFECTS
                push!(reasons, callee === :ccall ? "ccall $(node.args[2].args[1].value)" : string(callee))
            elseif callee isa Symbol && callee in function_names && !(callee in reads)
                push!(calls, (callee, length(node.args) - 1))
            end
        end
        foreach(walk, node.args)
    end
    walk(method.body)
    return reasons, calls
end

# ------------------------------------------------------------------------------------------------------------------ rule 2

# A source of a value: `:made` for a value that the method made, `:outside`, or the position of an argument.
const Sources = Set{Any}

struct Summary
    writes::Sources               # the sources whose values the method can change: `:outside` and positions of arguments
    own::Sources                  # the sources of the result
    inner::Sources                # the sources of the values that the result holds
    reasons::Set{String}          # what in the body changes a value that the method did not make
end
Summary() = Summary(Sources(), Sources(), Sources(), Set{String}())

mutable struct Walk
    method::Method
    structs::Dict{Symbol,StructType}
    methods::Dict{Tuple{Symbol,Int},Vector{Int}}
    definitions::Vector{Method}
    summaries::Vector{Summary}
    reads::Set{Symbol}            # the methods whose writes count as reads
    own::Dict{Symbol,Sources}
    inner::Dict{Symbol,Sources}
    writes::Sources
    reasons::Set{String}
    result_own::Sources
    result_inner::Sources
    is_changed::Bool
end

function add!(set::Set, values)
    count = length(set)
    union!(set, values)
    return length(set) != count
end

function add_local!(walk::Walk, name::Symbol, own, inner)
    changed = add!(get!(walk.own, name, Sources()), own) | add!(get!(walk.inner, name, Sources()), inner)
    walk.is_changed |= changed
end

function add_write!(walk::Walk, sources, reason::String)
    outside = setdiff(sources, [:made])
    isempty(outside) && return
    union!(walk.writes, outside)
    push!(walk.reasons, reason)
end

"The local variable that holds the value of `node`, if one does: `a` for `a.b[i].c`."
function find_root(node)
    while node isa Expr && node.head in (:., :ref)
        node = node.args[1]
    end
    return node isa Symbol ? node : nothing
end

is_type_name(node, structs) = node isa Symbol && (node in PLAIN_TYPES || node === :Vector || haskey(structs, node)) ||
                              node isa Expr && node.head === :curly

"The own sources and the inner sources of the value of `node`, and the writes of its parts into `walk`."
function find_sources!(walk::Walk, node)
    node isa Symbol || node isa Expr || return (Sources(), Sources())
    if node isa Symbol
        haskey(walk.own, node) && return (walk.own[node], walk.inner[node])
        return (Sources(), Sources())               # a constant, a function or a type: the source has no constant that can change
    end
    head = node.head
    if head === :(=) || head in (:+=, :-=, :*=, :|=, :&=, :<<=, :>>=)
        target, value = node.args
        own, inner = find_sources!(walk, value)
        if target isa Symbol
            add_local!(walk, target, own, inner)
        elseif target isa Expr && target.head === :(::)
            add_local!(walk, target.args[1], own, inner)
        elseif target isa Expr && target.head === :tuple
            foreach(name -> add_local!(walk, name, union(own, inner), union(own, inner)), target.args)
        elseif target isa Expr && target.head in (:., :ref)
            target_own, _ = find_sources!(walk, target.args[1])
            target.head === :ref && foreach(index -> find_sources!(walk, index), target.args[2:end])
            add_write!(walk, target_own, target.head === :. ? "an assignment to a field" : "an assignment to an element")
            root = find_root(target)
            root === nothing || !haskey(walk.own, root) || add_local!(walk, root, Sources(), union(own, inner))
        end
        return (own, inner)
    elseif head === :for
        specification = node.args[1]
        for part in (specification.head === :block ? specification.args : [specification])
            _, inner = find_sources!(walk, part.args[2])
            add_local!(walk, part.args[1], inner, inner)
        end
        find_sources!(walk, node.args[2])
        return (Sources(), Sources())
    elseif head === :return
        length(node.args) == 1 || return (Sources(), Sources())
        own, inner = find_sources!(walk, node.args[1])
        walk.is_changed |= add!(walk.result_own, own) | add!(walk.result_inner, inner)
        return (Sources(), Sources())
    elseif head === :.
        _, inner = find_sources!(walk, node.args[1])
        return (inner, inner)
    elseif head === :ref
        if is_type_name(node.args[1], walk.structs)             # `UInt8[]` and `Int[1, 2]`
            inner = Sources()
            foreach(element -> union!(inner, union(find_sources!(walk, element)...)), node.args[2:end])
            return (Sources([:made]), inner)
        end
        _, inner = find_sources!(walk, node.args[1])
        foreach(index -> find_sources!(walk, index), node.args[2:end])
        return (inner, inner)
    elseif head === :vect
        inner = Sources()
        foreach(element -> union!(inner, union(find_sources!(walk, element)...)), node.args)
        return (Sources([:made]), inner)
    elseif head === :call
        return find_call_sources!(walk, node)
    elseif head in (:block, :if, :elseif, :while, :&&, :||, :comparison, :tuple, :local, :(::), :let, :string, :curly)
        own, inner = Sources(), Sources()
        for part in node.args
            part_own, part_inner = find_sources!(walk, part)
            if head in (:if, :elseif, :tuple)                    # the value of an `if` can come from each branch
                union!(own, part_own)
                union!(inner, part_inner)
            end
        end
        return (own, inner)
    elseif head in (:break, :continue, :line)
        return (Sources(), Sources())
    end
    error("the probe does not know `$head` in $(walk.method.file), line $(walk.method.line)")
end

function find_call_sources!(walk::Walk, node::Expr)
    callee = node.args[1]
    arguments = [find_sources!(walk, argument) for argument in node.args[2:end]]
    every(index) = union(arguments[index]...)
    if callee isa Expr && callee.head === :. && callee.args[1] === :GC
        add_write!(walk, [:outside], "GC.gc")
        return (Sources(), Sources())
    elseif callee isa Expr && callee.head === :curly                # `Vector{UInt8}()`
        return (Sources([:made]), Sources())
    elseif callee === :push!
        add_write!(walk, arguments[1][1], "push!")
        root = find_root(node.args[2])
        root === nothing || !haskey(walk.own, root) || add_local!(walk, root, Sources(), union(every.(2:length(arguments))...))
        return (Sources(), Sources())
    elseif callee === :pop!
        add_write!(walk, arguments[1][1], "pop!")
        return (arguments[1][2], arguments[1][2])
    elseif callee === :copy
        return (Sources([:made]), arguments[1][2])
    elseif callee in LANGUAGE_EFFECTS
        add_write!(walk, [:outside], callee === :ccall ? "ccall $(node.args[2].args[1].value)" : string(callee))
        return (Sources(), Sources())
    elseif callee in LANGUAGE_READS || !(callee isa Symbol)
        return (Sources(), Sources())
    elseif haskey(walk.structs, callee)
        # A field of a plain type holds no value that can change.
        struct_type = walk.structs[callee]
        inner = union(Sources(), (every(index) for index in 1:length(arguments)
                                  if index > length(struct_type.types) || !is_plain_type(struct_type.types[index], walk.structs))...)
        return (struct_type.is_mutable ? Sources([:made]) : Sources(), inner)
    elseif !haskey(walk.methods, (callee, length(arguments)))
        return (Sources(), Sources())                            # an operator or the conversion of a number
    end
    own, inner = Sources(), Sources()
    for index in walk.methods[(callee, length(arguments))]
        summary, definition = walk.summaries[index], walk.definitions[index]
        # An argument of a plain type, and a result of a plain type, hold no value that can change.
        carry(position) = is_plain_type(definition.types[position], walk.structs) ? Sources() : every(position)
        map_sources(sources) = union(Sources(), (source isa Int ? carry(source) : Sources([source]) for source in sources)...)
        if !is_plain_type(definition.result_type, walk.structs)
            union!(own, map_sources(summary.own))
            union!(inner, map_sources(summary.inner))
        end
        for source in (callee in walk.reads ? Sources() : summary.writes)
            if source === :outside
                add_write!(walk, [:outside], "a call of $callee")
            else
                add_write!(walk, carry(source), "a call of $callee")
                # The method can put each other argument into the argument that it changes.
                root = find_root(node.args[1+source])
                others = [carry(other) for other in 1:length(arguments) if other != source]
                root === nothing || !haskey(walk.own, root) || isempty(others) || add_local!(walk, root, Sources(), union(others...))
            end
        end
    end
    return (own, inner)
end

function summarize(method::Method, structs, methods, definitions, summaries; reads::Set{Symbol})
    walk = Walk(method, structs, methods, definitions, summaries, reads, Dict(), Dict(), Sources(), Set{String}(), Sources(), Sources(), true)
    for (position, (name, type)) in enumerate(zip(method.arguments, method.types))
        sources = is_plain_type(type, structs) ? Sources() : Sources([position])
        walk.own[name], walk.inner[name] = copy(sources), copy(sources)
    end
    while walk.is_changed                                         # a local variable can get a value from a later statement
        walk.is_changed = false
        find_sources!(walk, method.body)
    end
    return Summary(walk.writes, walk.result_own, walk.result_inner, walk.reasons)
end

# ------------------------------------------------------------------------------------------------------------------ the counts

"Whether each method only reads by rule 1, and the reasons of the methods that do not, with the methods that cause them."
function check_rule_1(methods::Vector{Method}; reads::Set{Symbol})
    function_names = Set(method.name for method in methods)
    table = Dict{Tuple{Symbol,Int},Vector{Int}}()
    foreach(((index, method),) -> push!(get!(table, (method.name, length(method.arguments)), Int[]), index), enumerate(methods))
    direct = [find_direct_writes(method, function_names; reads) for method in methods]
    causes = [Set{Int}(isempty(reasons) ? Int[] : [index]) for (index, (reasons, _)) in enumerate(direct)]
    is_changed = true
    while is_changed                                              # the causes of a method reach each method that calls it
        is_changed = false
        for (index, (_, calls)) in enumerate(direct), call in calls, callee in get(table, call, Int[])
            is_changed |= add!(causes[index], causes[callee])
        end
    end
    return causes, [reasons for (reasons, _) in direct]
end

function check_rule_2(methods::Vector{Method}, structs; reads::Set{Symbol})
    table = Dict{Tuple{Symbol,Int},Vector{Int}}()
    foreach(((index, method),) -> push!(get!(table, (method.name, length(method.arguments)), Int[]), index), enumerate(methods))
    summaries = [Summary() for _ in methods]
    is_changed = true
    while is_changed
        is_changed = false
        for (index, method) in enumerate(methods)
            summary = summarize(method, structs, table, methods, summaries; reads)
            old = summaries[index]
            if summary.writes != old.writes || summary.own != old.own || summary.inner != old.inner || summary.reasons != old.reasons
                summaries[index] = Summary(union(old.writes, summary.writes), union(old.own, summary.own), union(old.inner, summary.inner),
                                           union(old.reasons, summary.reasons))
                is_changed = true
            end
        end
    end
    return summaries
end

kind_of(name::Symbol) = (text = string(name); startswith(text, "is_") || startswith(text, "has_") ? "is_, has_" :
                         startswith(text, "get_") ? "get_" : startswith(text, "find_") ? "find_" : startswith(text, "compute_") ? "compute_" :
                         endswith(text, "!") ? "… !" : "other")
const KINDS = ["is_, has_", "get_", "find_", "compute_", "other", "… !"]

"A function only reads when each of its methods does."
function count_functions(methods::Vector{Method}, passes::AbstractVector{Bool})
    functions = Dict{Tuple{String,Symbol},Bool}()
    for (method, pass) in zip(methods, passes)
        key = (method.folder, method.name)
        functions[key] = get(functions, key, true) && pass
    end
    return functions
end

function report(program::String, methods, results)
    println(rpad("$program program", 22), rpad("count", 7), join((rpad(name, 15) for (name, _) in results)))
    tables = [count_functions(methods, passes) for (_, passes) in results]
    for folder in unique(method.folder for method in methods), kind in [KINDS; "all"]
        keys_of_kind = [key for key in keys(tables[1]) if key[1] == folder && (kind == "all" || kind_of(key[2]) == kind)]
        isempty(keys_of_kind) && continue
        total = length(keys_of_kind)
        cells = [(passed = count(key -> table[key], keys_of_kind); rpad("$passed ($(round(Int, 100passed / total)) %)", 15)) for table in tables]
        println(rpad("  $folder/, $kind", 22), rpad(total, 7), join(cells))
    end
end

function check_program(program::String, paths::Vector{String})
    methods, structs = read_methods(paths)
    println("\n", program, " program: ", length(paths), " files, ", length(methods), " methods, ", length(structs), " structs")
    causes_1, _ = check_rule_1(methods; reads = Set{Symbol}())
    causes_1a, _ = check_rule_1(methods; reads = Set([:ask]))
    summaries_2 = check_rule_2(methods, structs; reads = Set{Symbol}())
    summaries_2a = check_rule_2(methods, structs; reads = Set([:ask]))
    summaries_2k = check_rule_2(methods, structs; reads = KEPT)
    results = ["rule 1" => isempty.(causes_1), "rule 1, ask" => isempty.(causes_1a), "rule 2" => [isempty(s.writes) for s in summaries_2],
               "rule 2, ask" => [isempty(s.writes) for s in summaries_2a], "rule 2, kept" => [isempty(s.writes) for s in summaries_2k]]
    report(program, methods, results)

    # By rule 2 with `ask` as a read: the methods with a write of their own that the methods with is_ or has_ reach.
    predicates = [index for (index, method) in enumerate(methods) if kind_of(method.name) == "is_, has_"]
    has_own_write(index) = any(reason -> !startswith(reason, "a call of "), summaries_2a[index].reasons)
    by_name = Dict{Symbol,Vector{Int}}()
    foreach(((index, method),) -> push!(get!(by_name, method.name, Int[]), index), enumerate(methods))
    function find_writers(index, found = Set{Int}(), seen = Set{Int}())
        index in seen && return found
        push!(seen, index)
        has_own_write(index) && push!(found, index)
        for reason in summaries_2a[index].reasons, other in (startswith(reason, "a call of ") ? get(by_name, Symbol(reason[11:end]), Int[]) : Int[])
            isempty(summaries_2a[other].writes) || find_writers(other, found, seen)
        end
        return found
    end
    writers = Dict{Int,Int}()
    for index in predicates
        isempty(summaries_2a[index].writes) && continue
        foreach(writer -> writers[writer] = get(writers, writer, 0) + 1, find_writers(index))
    end
    if "--reached" in ARGS
        println("each method with is_ or has_ that does not pass rule 2 with ask as a read, and the methods with a write of their own that it reaches:")
        for index in predicates
            isempty(summaries_2a[index].writes) && continue
            method = methods[index]
            println("  ", method.folder, "/", method.file, ":", method.line, " ", method.name, ": ",
                    join(sort(unique(string(methods[writer].name) for writer in find_writers(index))), " "))
        end
    end
    shown = "--writers" in ARGS ? length(writers) : min(15, length(writers))
    println("the methods with a write of their own that most methods with is_ or has_ reach, by rule 2 with ask as a read:")
    for (writer, count) in first(sort(collect(writers); by = last, rev = true), shown)
        method = methods[writer]
        reasons = filter(reason -> !startswith(reason, "a call of "), summaries_2a[writer].reasons)
        println("  ", rpad(count, 5), method.name, "(", join(method.types, ", "), ") in ", method.file, ":", method.line, ": ", join(sort(collect(reasons)), ", "))
    end

    # The chain of reasons by rule 2 of each method with a name that follows `--why`.
    index = findfirst(==("--why"), ARGS)
    if index !== nothing
        function explain(method_index, depth, seen)
            method_index in seen && return
            push!(seen, method_index)
            method, summary = methods[method_index], summaries_2a[method_index]
            println("  "^depth, method.name, "(", join(method.types, ", "), ") in ", method.file, ":", method.line, ": writes ",
                    join(sort(string.(collect(summary.writes))), ", "), "; ", join(sort(collect(summary.reasons)), ", "))
            depth < 6 || return
            for reason in summary.reasons
                startswith(reason, "a call of ") || continue
                for other in get(by_name, Symbol(reason[11:end]), Int[])
                    isempty(summaries_2a[other].writes) || explain(other, depth + 1, seen)
                end
            end
        end
        for name in ARGS[index+1:end], method_index in get(by_name, Symbol(name), Int[])
            explain(method_index, 0, Set{Int}())
        end
    end
    if "--list" in ARGS
        for (name, passes) in results
            println("methods with is_ or has_ that do not pass $name:")
            for index in predicates
                passes[index] && continue
                method = methods[index]
                println("  ", method.folder, "/", method.file, ":", method.line, " ", method.name)
            end
        end
    end
end

# The file `conditions-of-50-methods.jl` includes this file, and uses its functions alone.
if abspath(PROGRAM_FILE) == @__FILE__
    foreach(((program, paths),) -> check_program(program, paths), read_program_paths())
end
