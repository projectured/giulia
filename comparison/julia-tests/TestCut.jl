# The cut of a test file: each check becomes a program of its own, with the code that it needs.

"""
One check as a program of its own.

- `definitions`: the texts at the top level: types, functions, constants, and each variable that one of them reads.
- `body`: the statements of the test function.
- `names`: all names in both, for the choice of the checks.
"""
struct Cut
    definitions::Vector{String}
    body::String
    names::Set{String}
end

struct Check
    file::String
    line::Int
    kind::String
    text::String
    path::Vector{Node}                       # from the statement at the top level down to the check
    before::Vector{Node}                     # the statements at the top level before it
    after::Vector{Node}                      # and behind it
end

"Each check of a test file, in the order of the file."
function find_checks(path::String)
    text = read(path, String); file = first(splitext(basename(path)))
    tree = JS.parseall(Node, text; version = v"1.14", filename = file); empty!(MODULES)
    statements = get_children(tree)
    checks = Check[]
    function walk(node, path, before, after)
        path = [path; node]
        if is_check(node)
            line = count(==(UInt8('\n')), view(codeunits(text), 1:first(get_range(node)))) + 1
            push!(checks, Check(file, line, get_check_kind(node), get_text(node), path, before, after))
            return
        end
        foreach(part -> walk(part, path, before, after), get_children(node))
    end
    # the statements of a module are those of a file
    function walk_all(statements, before, after)
        for (index, statement) in enumerate(statements)
            earlier, later = [before; statements[1:index-1]], [statements[index+1:end]; after]
            get_kind(statement) == K"module" && (MODULES[get_text(get_children(statement)[end-1])] = statement)
            get_kind(statement) == K"module" ? walk_all(get_children(get_children(statement)[end]), earlier, later) : walk(statement, Node[], earlier, later)
        end
    end
    walk_all(statements, Node[], Node[])
    return checks
end

"The values of a check, without the name of the macro."
get_check_values(node::Node) = get_children(node)[2:end]
is_option(node) = get_kind(node) == K"=" && get_text(get_children(node)[1]) in ("broken", "skip", "context")

"Without `@inferred`, whose claim is about the compiler."
function strip_inferred(node::Node)
    text = get_text(node); start = first(get_range(node)); edits = Tuple{UnitRange{Int}, String}[]
    function walk(part)
        if is_macro_call(part, "inferred")
            values = get_check_values(part)
            push!(edits, (get_range(part) .- start .+ 1, string("(", strip_inferred(values[end]), ")")))
        else
            foreach(walk, get_children(part))
        end
    end
    walk(node)
    return replace_ranges(text, edits)
end

"Replace ranges of bytes in a text. A range inside of another one does nothing. When a line has nothing more, it goes too."
function replace_ranges(text::String, edits)
    bytes = codeunits(text); result = IOBuffer(); place = 1
    is_blank(byte) = byte == UInt8(' ') || byte == UInt8('\t')
    for (range, new_text) in sort(edits; by = edit -> (first(edit[1]), -last(edit[1])))
        first(range) < place && continue                # inside of a range that is gone
        if isempty(new_text)
            start, stop = first(range), last(range)
            while stop < length(bytes) && is_blank(bytes[stop + 1]); stop += 1; end
            stop < length(bytes) && bytes[stop + 1] == UInt8(';') && (stop += 1)
            while start > place && is_blank(bytes[start - 1]); start -= 1; end
            is_line = (start == 1 || bytes[start - 1] == UInt8('\n')) && stop < length(bytes) && bytes[stop + 1] == UInt8('\n')
            range = is_line ? (start:stop + 1) : (first(range):stop)
        end
        write(result, view(bytes, place:first(range)-1), new_text)
        place = last(range) + 1
    end
    write(result, view(bytes, place:length(bytes)))
    return String(take!(result))
end

"""
The text of a check in its place. `place` is `last` when nothing stands around it in the test function, `block` inside a loop or another block, and
`function` inside a function or a closure of the test, where a `return` would not reach the test function. `is_opposite` gives a check that fails where
this one passes. It shows that the check runs.
"""
function write_check(node::Node, place::Symbol, is_opposite::Bool)
    kind = get_check_kind(node); values = get_check_values(node)
    stop = place == :function ? "error(\"this check failed\")" : "return false"
    if kind == "test"
        text = strip_inferred(values[1])
        options = [get_text(value) for value in values[2:end]]
        isempty(options) || (text = write_with_options(values[1], options))
        place == :last && return is_opposite ? "return !($text)" : "return ($text)"
        return string("if ", is_opposite ? "" : "!", "($text)\n$stop\nend")
    elseif kind == "test_throws"
        # Giulia takes only a call as a statement, so each other value goes to a variable
        text = strip_inferred(values[2]); is_statement = get_kind(values[2]) in (K"call", K"block", K"let", K"=", K"macrocall")
        type = get_kind(values[1]) == K"call" ? get_text(get_children(values[1])[1]) : get_text(values[1])
        is_thrown = "is_thrown"
        return "$is_thrown = false\ntry\n$(is_statement ? text : "unused = ($text)")\ncatch thrown\n$is_thrown = thrown isa $type\nend\nif $(is_opposite ? "" : "!")$is_thrown\n$stop\nend"
    elseif kind == "test_nowarn"
        return is_opposite ? stop : strip_inferred(values[1])
    end
    return nothing
end

"`@test a ≈ b atol = 1` is a call with a keyword."
function write_with_options(value::Node, options)
    parts = get_children(value)
    get_kind(value) == K"call" && length(parts) == 3 || return get_text(value)
    return JS.is_infix_op_call(value) ? string(get_text(parts[2]), "(", get_text(parts[1]), ", ", get_text(parts[3]), "; ", join(options, ", "), ")") :
        string(get_text(parts[1]), "(", get_text(parts[2]), ", ", get_text(parts[3]), "; ", join(options, ", "), ")")
end

"""
Cut a check out. Each level takes what the one before it takes, and more:

1. only the statements that the check needs, with the first definition of a type that the file defines again;
2. all statements before it in its test sets and blocks, each definition of such a type, and each method of an imported function that it names;
3. the checks before it there, as plain values;
4. each statement at the top level that names something needed, or that calls a function that uses a needed variable;
5. the checks among them, as plain values.

With `is_random`, each level also takes the statements before the check that choose the random numbers. The result is `nothing` when the check stands in a quote or
in a macro.
"""
function cut_check(check::Check, level::Int; is_opposite = false, is_random = false)
    path = check.path
    any(node -> get_kind(node) in (K"macro", K"quote", K"generator", K"comprehension"), path) && return nothing
    definitions = Node[]; statements = Node[]
    root = path[1]; start = first(get_range(root))
    needed = copy(find_names(path[end])); names = copy(needed)
    extended, later_types = level == 1 ? (find_imported_functions(check.before), find_later_types(check.before)) : (Set{String}(), Set{Int}())
    edits = Tuple{UnitRange{Int}, String}[]
    is_wanted(part) = is_needed(part, needed, extended) || is_random && is_random_choice(part)
    remove!(range, text = "") = push!(edits, (range .- start .+ 1, text))
    take!(part) = (forget_value!(needed, part); union!(needed, find_names(part)); union!(names, find_names(part)))
    place = :last; called = Set{String}()                                         # the functions with the check, which a later statement must call
    for index in length(path)-1:-1:1
        node = path[index]; inner = path[index + 1]; kind = get_kind(node)
        if is_test_set(node)
            # the function gives the scope of the test set; the head of a loop stays
            range = get_range(node); inner_range = get_range(inner)
            if get_kind(inner) == K"block"
                remove!(first(range):first(inner_range)+4)                        # up to `begin`
                remove!(last(inner_range)-2:last(range))                          # `end`
            else
                remove!(first(range):first(inner_range)-1)
            end
        elseif kind == K"block"
            index > 1 && is_test_set(path[index - 1]) || (place = place == :last ? :block : place)
            is_behind = true
            for part in reverse(get_children(node))
                if part === inner
                    is_behind = false
                elseif is_behind
                    is_call = !isempty(called) && !isdisjoint(find_names(part), called)
                    is_call ? (has_check(part) ? replace_checks!(remove!, part) : nothing; take!(part)) : remove!(get_range(part))
                elseif is_collection(part)
                    remove!(get_range(part))
                elseif !is_definition(part) && has_check(part) ? level >= 3 : level > 1 || is_wanted(part)
                    is_top_definition(part) ? (push!(definitions, part); remove!(get_range(part))) : replace_checks!(remove!, part)
                    take!(part)
                else
                    remove!(get_range(part))
                end
            end
        else
            kind in (K"function", K"->", K"do") && (place = :function)
            place == :last && (place = :block)
            kind == K"function" && (called = Set(get_defined_names(node)))
            setdiff!(needed, kind in (K"function", K"->", K"do", K"let", K"for") ? find_own_names(node) : ())
            for part in get_children(node)
                part === inner && continue
                has_check(part) ? replace_checks!(remove!, part) : (union!(needed, find_names(part)); union!(names, find_names(part)))
            end
            kind in (K"function", K"->", K"do", K"let", K"for") && setdiff!(needed, find_own_names(node))
        end
    end
    # the top level of the file: definitions, and statements that go into the function
    is_function = get_kind(strip_docstring(root)) == K"function"
    calls = String[]
    if is_function
        # the call can stand in another function, which the file calls
        place_of_call = findfirst(check.after) do part
            isdisjoint(find_names(part), called) && return false
            is_definition(part) && union!(called, get_defined_names(part))
            return !is_definition(part)
        end
        if place_of_call !== nothing
            push!(calls, write_plain(check.after[place_of_call])); take!(check.after[place_of_call])
            for part in reverse(check.after[1:place_of_call-1])
                is_definition(part) && is_needed(part, needed, extended) && (push!(definitions, part); take!(part))
            end
        end
    end
    users = level >= 4 ? find_users(check, needed) : Set{String}()
    for part in reverse(check.before)
        (is_import(part) || is_collection(part) || first(get_range(part)) in later_types) && continue
        is_taken = is_wanted(part) || level >= 4 && !is_definition(part) && has_call(part) && (shares_name(part, needed) || !isdisjoint(find_names(part), users))
        is_taken && (level == 5 || !has_check(part) || is_definition(part)) || continue
        push!(is_definition(part) ? definitions : statements, part); take!(part)
    end
    read_by_definitions = reduce(union, map(find_names, is_function ? [definitions; root] : definitions); init = Set{String}())
    is_global(part) = !isdisjoint(get_defined_names(part), read_by_definitions) || has_global_definition(part)
    globals = filter(is_global, statements); filter!(!is_global, statements)
    top = sort!([definitions; globals]; by = part -> first(get_range(part)))
    new_text = write_check(path[end], length(path) == 1 ? :last : place, is_opposite)
    new_text === nothing && return nothing
    remove!(get_range(path[end]), new_text)
    # the statements that stay have no `@inferred` either; the edit of a part that is gone does nothing
    foreach(part -> remove!(get_range(part), strip_inferred(part)), find_inferred(root))
    foreach(part -> any(node -> node === part, path) || remove!(get_head_range(part)), find_test_sets(root))
    foreach(part -> remove!(get_range(part)), find_collections(root))
    text = replace_ranges(get_text(root), edits)
    lines = [map(write_plain, reverse(statements)); is_function ? calls : [text]; place == :last && check.kind == "test" ? String[] : ["return true"]]
    clean(text) = String(rstrip(lstrip(text, '\n')))                                     # a text of many lines keeps its spaces and its empty lines
    top_texts = remove_older_methods(top)
    is_function && push!(top_texts, clean(text))
    return Cut(top_texts, clean(join(lines, '\n')), names)
end

"The functions of the file that use a needed variable. A call of them can change it, as a function that writes into a needed `IOBuffer`."
function find_users(check, needed)
    variables = Set{String}()
    foreach(part -> union!(variables, is_definition(part) && get_kind(part) != K"const" ? find_global_names(part) : get_defined_names(part)), check.before)
    intersect!(variables, needed)
    uses(part) = is_definition(part) && !isdisjoint(find_names(part), variables)
    return reduce(union!, (get_defined_names(part) for part in check.before if uses(part)); init = Set{String}())
end

"A plain assignment gives a variable all of its value, so no earlier value of it is needed."
function forget_value!(needed, part)
    get_kind(part) == K"=" || return
    target = get_children(part)[1]
    get_kind(target) == K"Identifier" && delete!(needed, get_text(target))
end

"Whether a statement defines something of the file from the inside, as `let count = 0; global f() = count; end`, or a method of a function of a module."
has_global_definition(node) = !isempty(find_global_names(node)) || any(has_global_definition, get_children(node)) ||
    get_kind(node) == K"function" && !isempty(get_children(node)) && isempty(find_target_names(get_children(node)[1])) && is_method_of_module(get_children(node)[1])
is_method_of_module(node) = get_kind(node) in (K"where", K"::") ? is_method_of_module(get_children(node)[1]) :
    get_kind(node) == K"call" && get_kind(get_children(node)[1]) == K"."

has_call(node) = get_kind(node) in (K"call", K"dotcall") || any(has_call, get_children(node))
"Each check in a statement as a plain value."
replace_checks!(remove!, part) = foreach(other -> remove!(get_range(other), write_plain_value(other)), collect_checks(part))
"The text of a statement with a plain value for each check."
function write_plain(part::Node)
    edits = Tuple{UnitRange{Int}, String}[]
    remove!(range, text) = push!(edits, (range .- first(get_range(part)) .+ 1, text))
    replace_checks!(remove!, part)
    for node in find_inferred(part)
        remove!(get_range(node), strip_inferred(node))
    end
    foreach(node -> remove!(get_head_range(node), ""), find_test_sets(part))
    foreach(node -> remove!(get_range(node), ""), find_collections(part))
    return replace_ranges(get_text(part), edits)
end

find_inferred(node) = is_macro_call(node, "inferred") ? [node] : reduce(vcat, map(find_inferred, get_children(node)); init = Node[])
find_test_sets(node) = [is_test_set(node) ? [node] : Node[]; reduce(vcat, map(find_test_sets, get_children(node)); init = Node[])]
"The part of a test set before its `begin`, `for` or `let`."
get_head_range(node) = first(get_range(node)):first(get_range(get_children(node)[end]))-1
collect_checks(node) = is_check(node) ? [node] : reduce(vcat, map(collect_checks, get_children(node)); init = Node[])
function write_plain_value(node)
    get_check_kind(node) == "test" && return string("unused = (", strip_inferred(get_check_values(node)[1]), ")")
    get_check_kind(node) == "test_throws" && return "try\nunused = ($(strip_inferred(get_check_values(node)[2])))\ncatch\nend"       # it can change a value before it throws
    return get_check_kind(node) == "test_nowarn" ? strip_inferred(get_check_values(node)[1]) : "nothing"
end

"Whether a statement gives a value to a needed name, or can change one. `extended` has the functions of other modules whose methods count only by the types of their arguments."
function is_needed(part::Node, needed::Set{String}, extended::Set{String})
    defined = get_defined_names(part)
    any(name -> name in needed && !(name in extended), defined) && return true
    is_definition(part) && issubset(defined, extended) && return names_needed_type(part, needed)
    is_definition(part) && return false
    return shares_name(part, needed) && has_change(part)
end

"Whether a statement chooses the random numbers after it, such as `Libc.srand(1)`. It names nothing that the check needs."
is_random_choice(node::Node) = get_kind(node) == K"call" && last(split(get_text(get_children(node)[1]), '.')) in ("srand", "seed!")

"The functions behind `import`, such as `+` of `import Base: +` or of `import Base.+`. A method of the file with this name is one of the other module."
function find_imported_functions(parts)
    names = Set{String}()
    for part in parts
        get_kind(part) == K"import" || continue
        text = replace(get_text(part), r"^import\s+" => "")
        found = match(r"^[\w.]*\w\s*:(.*)$"s, text)
        for name in split(found === nothing ? text : found[1], ',')
            push!(names, match(r"^\s*(?:\w+\.)*:?\(?(.*?)\)?\s*$"s, name)[1])
        end
    end
    return names
end

"""
The places of the definitions that give the name of a type to another type: each struct but the first one with its name, and a `const` such as `const Point = old_Point`. A test
file does this to see that Julia allows it, and its later checks need only the first type.
"""
function find_later_types(parts)
    first_places = Dict{String,Int}(); places = Set{Int}()
    for part in parts
        node = strip_docstring(part); place = first(get_range(part))
        if get_kind(node) == K"struct"
            get!(first_places, first(get_defined_names(node)), place) == place || push!(places, place)
        elseif get_kind(node) == K"const" && any(name -> haskey(first_places, name), get_defined_names(node))
            push!(places, place)
        end
    end
    return places
end

"Whether a statement names something needed that the file makes. A name of Julia, such as `Dict`, connects no statements."
shares_name(part, needed) = any(name -> name in needed && !isdefined(Base, Symbol(name)), find_names(part))

"Whether a method of a function of another module, such as `Base.length(x::Stack) = 1`, has a needed name in the types of its arguments."
function names_needed_type(part::Node, needed)
    part = strip_docstring(part)
    get_kind(part) == K"function" && !isempty(get_children(part)) || return false
    types = Set{String}()
    walk(node) = get_kind(node) == K"::" ? foreach(child -> collect_names!(types, child), get_children(node)[end:end]) : foreach(walk, get_children(node))
    walk(get_children(part)[1])
    setdiff!(types, find_type_parameters(get_children(part)[1]))
    return any(name -> name in needed && !isdefined(Base, Symbol(name)), types)
end

"Of two methods with one signature, Julia has the later one."
function remove_older_methods(parts::Vector{Node})
    get_key(part) = (part = strip_docstring(part); get_kind(part) == K"function" && !isempty(get_children(part)) ? get_text(get_children(part)[1]) : string(first(get_range(part))))
    keys = map(get_key, parts)
    return [write_plain(part) for (index, part) in enumerate(parts) if !(keys[index] in keys[index+1:end])]
end
