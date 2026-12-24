# Cuts each check out of test files of stock Julia, runs it alone in stock Julia, and gives the same text to Giulia. It is step 1 of the plan
# the-tests-of-julia-measure-the-language.md. It answers how many checks can be cut out, whether the choice of the checks is right, which reasons Giulia
# gives, and how much time a check needs.
#
#   julia --startup-file=no probe/tests-of-julia.jl <folder of the results> [--giulia <tasks>] [--every <n>] [--first <n>] <name>...
#
# `--every 10` takes only each tenth check, for a quick look at a large file, and `--first 2` starts with the second one. So two processes with `--every 2`
# can share a file. `core:3153` takes only the check in this line. The file `current` in the folder of the results names the check that runs now, for a check that does not end.
# A name is that of a test file without `.jl`, such as `tuple`. The files are those of the Julia that runs the probe. With `--giulia`, the file `giulia`
# in the root folder of the checkout must be there (`sh runtime/compile.sh giulia`), and the number says how many commands run at the same time. The
# folder gets `checks.tsv` with a row for each check, and `texts` with the text that each check gets.

const JS = Base.JuliaSyntax
using Base.JuliaSyntax: @K_str
using Test

include(joinpath(@__DIR__, "..", "test", "InstanceUse.jl"))        # read_json_value

const TEST_FOLDER = joinpath(Sys.BINDIR, "..", "share", "julia", "test")

# ── the tree of a file ──────────────────────────────────────────────────────

const Node = JS.SyntaxNode
get_children(node::Node) = something(JS.children(node), Node[])
get_kind(node::Node) = JS.kind(node)
get_range(node::Node) = JS.byte_range(node)
get_text(node::Node) = String(JS.sourcetext(node))
is_macro_call(node, name) = get_kind(node) == K"macrocall" && get_text(get_children(node)[1]) in ("@" * name, name)

const CHECK_MACROS = ["test", "test_throws", "test_broken", "test_skip", "test_logs", "test_warn", "test_nowarn", "test_deprecated", "test_parseerror", "test_loweringerror"]
is_check(node) = any(name -> is_macro_call(node, name), CHECK_MACROS)
get_check_kind(node) = CHECK_MACROS[findfirst(name -> is_macro_call(node, name), CHECK_MACROS)]
is_test_set(node) = is_macro_call(node, "testset")
has_check(node) = is_check(node) || any(has_check, get_children(node))

"""
The names that some code takes from the outside: variables, functions, types, and macros with their `@`. The arguments and the own variables of a function, of
a `let` or of a loop are not in it, and the name of a field or of a keyword is not either.
"""
function collect_names!(names::Set{String}, node::Node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"Identifier"
        push!(names, get_text(node))
    elseif kind == K"quote" && length(parts) == 1 && isempty(get_children(parts[1]))
        # `:a` is a symbol and no variable
    elseif is_check(node) || is_test_set(node) || is_macro_call(node, "inferred")
        foreach(part -> collect_names!(names, part), parts[2:end])                # the tool replaces the mark of a test
    elseif kind == K"macro_name"
        text = get_text(node)
        push!(names, startswith(text, "@") ? text : "@" * text)
        foreach(part -> get_kind(part) == K"." && collect_names!(names, part), parts)        # `@Module.name`
    elseif kind == K"StrMacroName" || kind == K"CmdMacroName"
        push!(names, string("@", get_text(node), kind == K"StrMacroName" ? "_str" : "_cmd"))
    elseif kind == K"cmdstring"
        push!(names, "Cmd")
    elseif kind == K"."
        text = get_text(node)
        # `Base.front` and `Core.Compiler.f` stay one name, so that the choice can ask whether it is public
        occursin(r"^(Base|Core)(\.(@?[\w!]+|:?\(?[^\w\s.()]+\)?))+$", text) ? push!(names, text) : isempty(parts) || collect_names!(names, parts[1])
    elseif kind in (K"function", K"->", K"do", K"macro", K"let", K"for", K"generator") && !isempty(parts)
        inner = Set{String}()
        foreach(part -> collect_names!(inner, part), parts)
        setdiff!(inner, find_own_names(node))
        kind == K"macro" || union!(inner, find_global_names(node))
        union!(names, inner)
    elseif kind == K"where"
        inner = Set{String}()
        foreach(part -> collect_names!(inner, part), parts)
        union!(names, setdiff!(inner, find_type_parameters(node)))
    elseif kind == K"block"
        foreach(part -> is_collection(part) || collect_names!(names, part), parts)
    elseif kind == K"struct"
        inner = collect_names!(Set{String}(), parts[1])
        foreach(part -> collect_field_names!(inner, part), get_children(parts[end]))
        union!(names, setdiff!(inner, find_type_parameters(parts[1])))
    elseif kind in (K"call", K"dotcall", K"tuple", K"parameters", K"ref", K"curly")
        for part in parts
            get_kind(part) == K"=" && !isempty(get_children(part)) ? collect_names!(names, get_children(part)[2]) : collect_names!(names, part)
        end
    else
        foreach(part -> collect_names!(names, part), parts)
    end
    return names
end

"A call such as `GC.gc(false)`. It changes no value, so the tool leaves it away."
is_collection(node) = get_kind(node) == K"call" && startswith(get_text(node), "GC.")
find_collections(node) = reduce(vcat, map(find_collections, get_children(node)); init = get_kind(node) == K"block" ? filter(is_collection, get_children(node)) : Node[])

"The names that a field of a struct takes from the outside. A field can have the name of its type, as in `struct Pair; First::First; end`."
function collect_field_names!(names, node)
    kind = get_kind(node); parts = get_children(node)
    kind == K"Identifier" && return
    kind == K"::" && return collect_names!(names, parts[end])
    kind == K"const" && return collect_field_names!(names, parts[1])
    kind == K"doc" && return collect_field_names!(names, parts[end])
    is_macro_call(node, "atomic") && return collect_field_names!(push!(names, "@atomic"), parts[end])
    kind == K"=" && get_kind(parts[1]) in (K"Identifier", K"::") && return (collect_field_names!(names, parts[1]); collect_names!(names, parts[2]))
    return collect_names!(names, node)
end

"The arguments, the type parameters and the own variables of a function, a closure, a `let` or a loop."
function find_own_names(node::Node)
    kind = get_kind(node); parts = get_children(node); own = Set{String}()
    if kind in (K"function", K"macro")
        union!(own, find_argument_names(parts[1]), find_type_parameters(parts[1]))
        length(parts) > 1 && union!(own, find_defined_names(parts[2]))
    elseif kind == K"->"
        union!(own, find_target_names(parts[1]), find_argument_names(parts[1]), find_defined_names(parts[2]))
    elseif kind == K"do"
        foreach(part -> union!(own, get_kind(part) == K"tuple" ? find_argument_names(part) : find_defined_names(part)), parts[2:end])
    elseif kind == K"let"
        foreach(part -> union!(own, find_defined_names(part), find_target_names(part)), get_children(parts[1])); union!(own, find_defined_names(parts[2]))
    else
        collect_loop_names!(own, node)
    end
    return setdiff!(own, find_global_names(node))
end

function collect_loop_names!(own, node)
    get_kind(node) == K"in" && return union!(own, find_target_names(get_children(node)[1]))
    kind = get_kind(node)
    kind in (K"for", K"generator", K"iteration", K"filter") && foreach(part -> collect_loop_names!(own, part), get_children(node))
    return own
end

function find_argument_names(node::Node)
    kind = get_kind(node); parts = get_children(node)
    kind in (K"where", K"::") && !isempty(parts) && get_kind(parts[1]) in (K"call", K"where", K"::", K"tuple") && return find_argument_names(parts[1])
    kind == K"call" && return reduce(vcat, map(find_target_names, parts); init = String[])
    kind in (K"tuple", K"block") && return reduce(vcat, map(find_target_names, parts); init = String[])
    return String[]
end

function find_type_parameters(node::Node)
    kind = get_kind(node); parts = get_children(node)
    kind == K"where" && return [find_type_parameters(parts[1]); find_limited_names(parts[2])]
    kind == K"curly" && return reduce(vcat, map(find_limited_names, parts[2:end]); init = String[])
    kind in (K"<:", K"::") && !isempty(parts) && return find_type_parameters(parts[1])
    return String[]
end
find_limited_names(node) = get_kind(node) == K"braces" ? reduce(vcat, map(find_limited_names, get_children(node)); init = String[]) :
    get_kind(node) == K"comparison" ? find_target_names(get_children(node)[3]) : get_kind(node) == K">:" ? find_target_names(get_children(node)[1]) : find_target_names(node)

"The names after a `global` in some code."
find_global_names(node::Node) = get!(GLOBAL_NAMES, node) do
    get_kind(node) == K"global" && return reduce(vcat, map(find_target_names, get_children(node)); init = String[])
    return reduce(vcat, map(find_global_names, get_children(node)); init = String[])
end

# A file has thousands of statements, and each check asks for the names of all statements before it. Nobody changes a kept value.
const NAMES = IdDict{Node,Set{String}}()
const DEFINED_NAMES = IdDict{Node,Vector{String}}()
const GLOBAL_NAMES = IdDict{Node,Vector{String}}()
find_names(node::Node) = get!(() -> collect_names!(Set{String}(), node), NAMES, node)
get_defined_names(node::Node) = get!(() -> find_defined_names(node), DEFINED_NAMES, node)

"The definition behind a docstring or behind a macro such as `@noinline`, `@kwdef` or `Base.@nospecializeinfer`."
function strip_docstring(node)
    kind = get_kind(node); parts = get_children(node)
    kind == K"doc" && return strip_docstring(parts[end])
    kind == K"macrocall" && length(parts) > 1 && !is_check(node) && !is_test_set(node) || return node
    inner = strip_docstring(parts[end])
    return get_kind(inner) in (K"function", K"struct") ? inner : node
end
is_enumeration(node) = is_macro_call(strip_docstring(node), "enum")

"The name that a signature, a type or the left side of an assignment defines. A method of a function of another module defines no name."
function find_target_names(node::Node)
    kind = get_kind(node)
    kind == K"Identifier" && return [get_text(node)]
    kind == K"call" && get_kind(get_children(node)[find_callee(node)]) == K"::" && return String[]        # a method of the values of a type
    kind in (K"call", K"curly", K"where", K"::", K"<:", K"=", K"op=") && return isempty(get_children(node)) ? String[] : find_target_names(get_children(node)[kind == K"call" ? find_callee(node) : 1])
    kind == K"function" && return isempty(get_children(node)) ? String[] : find_target_names(get_children(node)[1])
    kind in (K"tuple", K"parameters", K"...", K"macrocall", K"const", K"global") && return reduce(vcat, map(find_target_names, get_children(node)); init = String[])
    return String[]
end
"The place of the function in a call: an operator stands between its values."
find_callee(node) = JS.is_infix_op_call(node) ? 2 : 1

const DEFINITION_KINDS = (K"function", K"struct", K"abstract", K"primitive", K"macro", K"const", K"module", K"typegroup")

"The names that a statement gives a value, also inside of a loop or of a branch."
function find_defined_names(node::Node)
    node = strip_docstring(node); kind = get_kind(node); parts = get_children(node)
    isempty(parts) && return String[]                                             # also a quoted `=`
    is_enumeration(node) && return reduce(vcat, map(find_enumeration_names, parts[2:end]); init = String[])
    kind in (K"using", K"import") && return find_imported_names(node)
    kind == K"module" && return find_target_names(parts[end-1])
    kind in (K"abstract", K"primitive", K"struct") && return find_target_names(parts[1])
    kind == K"function" && return isempty(parts) ? String[] : [find_target_names(parts[1]); find_global_names(node)]
    kind == K"macro" && return ["@" * name for name in find_target_names(parts[1])]
    kind in (K"=", K"op=") && return find_target_names(parts[1])
    kind in (K"let", K"->", K"do", K"generator", K"comprehension", K"call", K"dotcall") && return find_global_names(node)
    return reduce(vcat, map(find_defined_names, parts); init = String[])
end

"The type and the values of an `@enum`, which can stand in a `begin` … `end`."
find_enumeration_names(node) = get_kind(node) == K"block" ? reduce(vcat, map(find_enumeration_names, get_children(node)); init = String[]) : find_target_names(node)

"Whether a statement can change a value that a variable has: a call of a function with `!`, or an assignment to an element or to a field."
has_change(node::Node) = get!(() -> find_change(node), CHANGES, node)
const CHANGES = IdDict{Node,Bool}()
function find_change(node::Node)
    kind = get_kind(node); parts = get_children(node)
    kind in (K"=", K"op=", K".=", K".op=") && !isempty(parts) && get_kind(parts[1]) in (K"ref", K".") && return true
    kind in (K".=", K".op=") && return true
    kind == K"call" && any(name -> endswith(name, "!") && name != "!", find_names(parts[1])) && return true
    return any(find_change, parts)
end

is_own_import(node) = get_kind(node) in (K"using", K"import") && occursin(r"^(using|import)\s+\.", get_text(node))
is_import(node) = get_kind(node) in (K"using", K"import", K"export", K"public") && !is_own_import(node)
is_definition(node) = get_kind(strip_docstring(node)) in DEFINITION_KINDS || is_enumeration(node) || is_own_import(node)
"Whether a definition must stand at the top level, although the file has it in a test set or in a `let`: a type, a macro, or a method of a function of a module."
is_top_definition(node) = get_kind(strip_docstring(node)) in (K"struct", K"abstract", K"primitive", K"typegroup", K"macro") || is_enumeration(node) || is_own_import(node) ||
    get_kind(node) == K"function" && !isempty(get_children(node)) && is_method_of_module(get_children(node)[1])

"The modules of the file, by name."
const MODULES = Dict{String,Node}()

"The names that `using .M`, `import .M: x` or `import .M.x as y` brings from a module of the file."
function find_imported_names(node::Node)
    names = String[]
    get_name(item) = get_text(get_children(item)[end])                            # of a path, or behind `as`
    for item in get_children(node)
        if get_kind(item) == K":"
            append!(names, map(get_name, get_children(item)[2:end]))
        else
            name = get_name(item); push!(names, name)
            get_kind(node) == K"using" && haskey(MODULES, name) || continue
            exports = filter(part -> get_kind(part) == K"export", get_children(get_children(MODULES[name])[end]))
            foreach(part -> append!(names, map(get_text, get_children(part))), exports)
        end
    end
    return names
end

# ── the cut ─────────────────────────────────────────────────────────────────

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

function find_checks(file::String)
    text = read(joinpath(TEST_FOLDER, file * ".jl"), String)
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

1. only the statements that the check needs;
2. all statements before it in its test sets and blocks;
3. the checks before it there, as plain values;
4. each statement at the top level that names something needed, or that calls a function that uses a needed variable;
5. the checks among them, as plain values.

The result is `nothing` when the check stands in a quote or in a macro.
"""
function cut_check(check::Check, level::Int; is_opposite = false)
    path = check.path
    any(node -> get_kind(node) in (K"macro", K"quote", K"generator", K"comprehension"), path) && return nothing
    definitions = Node[]; statements = Node[]
    root = path[1]; start = first(get_range(root))
    needed = copy(find_names(path[end])); names = copy(needed)
    edits = Tuple{UnitRange{Int}, String}[]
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
                elseif !is_definition(part) && has_check(part) ? level >= 3 : level > 1 || is_needed(part, needed)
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
                is_definition(part) && is_needed(part, needed) && (push!(definitions, part); take!(part))
            end
        end
    end
    users = level >= 4 ? find_users(check, needed) : Set{String}()
    for part in reverse(check.before)
        (is_import(part) || is_collection(part)) && continue
        is_taken = is_needed(part, needed) || level >= 4 && !is_definition(part) && has_call(part) && (shares_name(part, needed) || !isdisjoint(find_names(part), users))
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

function is_needed(part::Node, needed::Set{String})
    defined = get_defined_names(part)
    any(in(needed), defined) && return true
    is_definition(part) && isempty(defined) && return names_needed_type(part, needed)
    is_definition(part) && return false
    return shares_name(part, needed) && has_change(part)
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
    return any(name -> name in needed && !isdefined(Base, Symbol(name)), types)
end

"Of two methods with one signature, Julia has the later one."
function remove_older_methods(parts::Vector{Node})
    get_key(part) = (part = strip_docstring(part); get_kind(part) == K"function" && !isempty(get_children(part)) ? get_text(get_children(part)[1]) : string(first(get_range(part))))
    keys = map(get_key, parts)
    return [write_plain(part) for (index, part) in enumerate(parts) if !(keys[index] in keys[index+1:end])]
end

# ── the choice ──────────────────────────────────────────────────────────────

const COMPILER_NAMES = Set(split("eval @eval include include_string evalfile Meta invokelatest @invokelatest macroexpand @macroexpand"))
const IMPLEMENTATION_NAMES = Set(split("code_typed code_lowered code_llvm code_native Compiler Intrinsics precompile methods which functionloc ccall cglobal llvmcall @ccall unsafe_load unsafe_store! pointer pointer_from_objref Libdl Sys Cmd run @allocated @allocations @timed GC @which typeintersect fieldoffset stacktrace backtrace catch_backtrace InteractiveUtils"))

# the fields of a type, of a method table and of a task, which are no part of the language
const IMPLEMENTATION_FIELDS = r"\.(n_uninitialized|body|types|parameters|mt|sticky|instance|wrapper|layout|lb|ub)\b"

"The class of a check and the reason for it. The class is `counts`, `implementation`, `asks the compiler`, `no check`, `refused by Julia` or `broken in Julia`."
function choose_class(check::Check, cut::Union{Cut, Nothing}, imported::Set{String})
    values = get_check_values(check.path[end])
    check.kind in ("test_parseerror", "test_loweringerror") && return "refused by Julia", check.kind
    (check.kind in ("test_broken", "test_skip") || any(is_option, values)) && return "broken in Julia", check.kind
    check.kind in ("test_logs", "test_warn", "test_deprecated") && return "implementation", "the text of the log"
    check.kind == "test_throws" && !(is_type(values[1]) || get_kind(values[1]) == K"call" && is_type(get_children(values[1])[1])) && return "implementation", "the text of an exception"
    any(node -> get_check_kind(node) in ("test_logs", "test_warn", "test_deprecated"), reduce(vcat, map(collect_checks, values))) && return "implementation", "the text of the log"
    get_text(values[1]) == "false" && return "no check", "it marks a place that the run must not reach"
    any(node -> get_kind(node) in (K"macro", K"quote"), check.path) && return "asks the compiler", "it stands in a quote or in a macro"
    names = cut === nothing ? find_names(check.path[end]) : cut.names
    asks_compiler(name) = last(split(name, '.')) in COMPILER_NAMES
    text = cut === nothing ? check.text : write_program(cut)
    for found in eachmatch(IMPLEMENTATION_FIELDS, text)
        occursin(Regex("^\\s*(const )?$(found[1])\\b(?!\\.)", "m"), text) || return "implementation", "the field ." * found[1]        # a struct of the file can have this field
    end
    for name in sort!(filter(!asks_compiler, collect(names)))
        name in IMPLEMENTATION_NAMES && return "implementation", name
        found = match(r"^(Base|Core)\.(.+)$", name)
        found === nothing || is_public(found[2], found[1] == "Core" ? Core : Base) || return "implementation", name
        isdefined(Test, Symbol(name)) && Base.ispublic(Test, Symbol(name)) && !isdefined(Base, Symbol(name)) && !any(part -> name in get_defined_names(part), check.before) && return "implementation", "the package Test: " * name
        name in imported && isdefined(Base, Symbol(name)) && !Base.ispublic(Base, Symbol(name)) && return "implementation", "Base." * name
    end
    for name in sort!(collect(names))
        asks_compiler(name) && return "asks the compiler", name
    end
    return "counts", ""
end

is_type(node) = get_kind(node) in (K"Identifier", K"curly", K".")

"Whether each part of a path such as `Broadcast.broadcasted` or `:(==)` is public in its module."
function is_public(path, owner::Module)
    for part in split(path, '.')
        name = Symbol(strip(part, ['(', ')', ':', ' ']))
        isdefined(owner, name) || return true
        Base.ispublic(owner, name) || return false
        next = getglobal(owner, name)
        next isa Module || return true
        owner = next
    end
    return true
end

"The names after the `:` of `using Base: notnothing` in the statements before a check."
function find_names_of_base(check::Check)
    names = Set{String}()
    for part in check.before
        is_import(part) && occursin(r"^(using|import)\s+(Base|Core)[\w.]*\s*:", get_text(part)) && union!(names, find_names(part), strip.(split(last(split(get_text(part), ':'; limit = 2)), r"[,\s]+")))
    end
    return names
end

# ── stock Julia ─────────────────────────────────────────────────────────────

const FUNCTION_NAME = "test_check"
write_program(cut::Cut) = string(join(cut.definitions, "\n\n"), isempty(cut.definitions) ? "" : "\n\n", "function ", FUNCTION_NAME, "()\n", cut.body, "\nend\n")

"Run a cut in a new module. The result is `passed`, or what went wrong."
function run_in_julia(check::Check, cut::Cut)
    julia_module = Module(:Check); Core.eval(julia_module, :(using Test))
    # each check runs one time, so its compilation costs more than its run; and Julia 1.14.0-beta2.37 does not end when it compiles `invoke` of a builtin
    Core.eval(julia_module, :(Base.Experimental.@compiler_options compile=min optimize=0 infer=false))
    for part in check.before
        is_import(part) || continue
        try Base.include_string(julia_module, get_text(part)) catch end            # a helper file of the tests is not there
    end
    return try
        # `include_string` would read the text with the syntax of an older version
        tree = JS.parseall(Expr, write_program(cut); version = v"1.14", filename = "check.jl")
        foreach(part -> Core.eval(julia_module, part), tree.args)
        value = Base.invokelatest(Base.invokelatest(getglobal, julia_module, Symbol(FUNCTION_NAME)))
        value === true ? "passed" : string("gives ", first(repr(value), 80))
    catch exception
        exception isa LoadError && (exception = exception.error)
        first(replace(sprint(showerror, exception), r"\s+" => " "), 200)
    end
end

# ── Giulia ──────────────────────────────────────────────────────────────────

"""
Start a server, and call `action` with a function that sends a command. The store stays in the folder of the results: the first start compiles the
server from the seed, and each later start needs only a moment. A store of another version of Giulia must be deleted by hand.
"""
function with_server(action, folder)
    root = dirname(@__DIR__); program = joinpath(root, "giulia"); store = joinpath(folder, "store"); is_new = !isdir(store)
    server = open(Cmd(`$program start $store`; dir = root))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        function send(arguments...; input = "")
            output = IOBuffer()
            process = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $(collect(String, arguments))`); stdin = IOBuffer(input), stdout = output))
            text = String(take!(output))
            return try
                read_json_answer((process.exitcode, text))
            catch
                Dict{String,Any}("code" => process.exitcode, "text" => text)
            end
        end
        if is_new
            answer = send("load", joinpath(root, "library"), "library")
            haskey(answer, "program") || error("the library does not load: $answer")
        end
        return action(send)
    finally
        kill(server); wait(server)
    end
end

"""
The reason of a message of Giulia, without the code of the check. A name of Julia that Giulia does not have is a function, a type or a value of `Base`,
and each other reason is a form of the language.
"""
function read_reason(message::AbstractString)
    found = match(r"^there is no (?:function or struct|variable or constant|type) (@?[^\s{]+)", message)
    if found !== nothing
        name = found[1]; symbol = Symbol(name)
        isdefined(Base, symbol) || return "another name", name
        value = getglobal(Base, symbol)
        return value isa Type ? "a type of Base" : value isa Function ? "a function of Base" : "a value of Base", name
    end
    text = replace(message, r"^`(?:[^`]|``)*`: " => "")                    # the code that the message is about
    text == "this is not in the language" && return "a form", string("not in the language: ", describe_form(message))
    occursin(r"^the operators are", text) && return "a form", string("an operator: ", describe_form(message))
    text = replace(text, r"^a type is `Int`.*" => "a type that Giulia does not have", r"it gets .*" => "it gets …", r"^(\w+) is a variable here" => "a name is a variable here",
        r"^a path reads \w+ before" => "a path reads a variable before", r"a local function has one method, and \w+" => "a local function has one method, and f")
    return "a form", String(first(text, 110))
end

"The form of the code in a message, as the parser of Julia names it."
function describe_form(message)
    code = match(r"^`((?:[^`]|``)*)`: ", message)
    code === nothing && return "?"
    startswith(code[1], r"let\b") && return "let"
    startswith(code[1], "@") && return "a macro of Base"
    tree = try JS.parsestmt(Node, String(code[1]); version = v"1.14", ignore_errors = true) catch; return "?" end
    while get_kind(tree) == K"wrapper" && !isempty(get_children(tree))
        tree = get_children(tree)[1]
    end
    kind = get_kind(tree)
    kind in (K"call", K"dotcall") && JS.is_infix_op_call(tree) && return string(get_text(get_children(tree)[2]), kind == K"dotcall" ? " with a dot" : "")
    return string(kind)
end

"What Giulia says about the text of a check: `passes`, `refused` or `differs`, with all messages, and the seconds of the commands."
function ask_giulia(send, text::String, number::Int)
    branch = "check-$number"; start = time()
    program = send("branch", branch, "library")["program"]
    answer = send("set", branch, "--from", string(program), "--all"; input = text)
    send("delete-branch", branch)
    seconds = time() - start
    errors = get(answer, "errors", nothing)
    errors === nothing && return "refused", first(string(answer), 300), seconds
    isempty(errors) || return "refused", join(unique(String[entry["message"] for entry in errors]), " ⏎ "), seconds
    tests = answer["tests"]
    tests["passed"] == 1 && return "passes", "", seconds
    isempty(tests["problems"]) && return "refused", string("blocked: ", first(string(tests), 300)), seconds
    problem = tests["problems"][1]
    return "differs", string(problem["outcome"], ": ", get(problem, "exception", ""), " ", get(problem, "reason", "")), seconds
end

# ── the run ─────────────────────────────────────────────────────────────────

mutable struct Row
    const check::Check
    const cut::Union{Cut, Nothing}
    const level::Int
    const class::String
    const reason::String
    const julia::String
    const times::NTuple{2,Float64}           # the seconds of the cuts, and those of stock Julia
    giulia::String
    message::String
    seconds::Float64
end

function make_row(check::Check)
    cut_time = julia_time = 0.0
    function cut(level; is_opposite = false)
        result = @timed cut_check(check, level; is_opposite); cut_time += result.time
        return result.value
    end
    function run(made)
        result = @timed run_in_julia(check, made); julia_time += result.time
        return result.value
    end
    make(made, level, class, reason, julia = "") = Row(check, made, level, class, reason, julia, (cut_time, julia_time), "", "", 0)
    first_cut = cut(1)
    class, reason = choose_class(check, first_cut, find_names_of_base(check))
    class == "counts" || return make(first_cut, 0, class, reason)
    first_cut === nothing && return make(nothing, 0, "can not be cut", "it stands in a comprehension")
    results = String[]
    for level in 1:5
        made = level == 1 ? first_cut : cut(level)
        # a function that turns the garbage collector off fills the memory
        "GC" in made.names && return make(made, 0, "implementation", "GC")
        result = run(made)
        result == "passed" && run(cut(level; is_opposite = true)) == "passed" && (result = "the check does not run")
        push!(results, result)
        result == "passed" && return make(made, level, "counts", "", result)
    end
    reason = join((string(level, ": ", first(result, 90)) for (level, result) in enumerate(results)), " / ")
    return make(first_cut, 0, "can not be cut", reason, reason)
end

function count_values(values)
    counts = Dict{Any,Int}()
    foreach(value -> counts[value] = get(counts, value, 0) + 1, values)
    return sort!(collect(counts); by = pair -> (-pair[2], string(pair[1])))
end

function main(arguments)
    folder = arguments[1]; files = arguments[2:end]
    function take_option!(name, default)
        place = findfirst(==(name), files)
        place === nothing && return default
        value = parse(Int, files[place + 1]); deleteat!(files, place:place+1)
        return value
    end
    tasks = take_option!("--giulia", 0); every = take_option!("--every", 1); first_check = take_option!("--first", 1)
    mkpath(joinpath(folder, "texts"))
    start = time()
    rows = Row[]
    lines = Dict(String(name) => parse(Int, line) for (name, line) in (split(file, ':') for file in files if occursin(':', file)))
    files = map(file -> String(first(split(file, ':'))), files)
    for file in files
        redirect_stdio(stdout = devnull, stderr = devnull) do
            checks = find_checks(file)[first_check:every:end]
            haskey(lines, file) && filter!(check -> check.line == lines[file], checks)
            for check in checks
                write(joinpath(folder, "current"), string(check.file, ":", check.line, "\n"))
                push!(rows, try
                    make_row(check)
                catch exception
                    exception isa InterruptException && rethrow()
                    place = findfirst(frame -> endswith(string(frame.file), "tests-of-julia.jl"), stacktrace(catch_backtrace()))
                    line = place === nothing ? 0 : stacktrace(catch_backtrace())[place].line
                    Row(check, nothing, 0, "the tool fails", string(first(sprint(showerror, exception), 100), " in line ", line), "", (0.0, 0.0), "", "", 0)
                end)
            end
        end
    end
    println("stock Julia ", VERSION, ": ", length(rows), " checks in ", round(time() - start; digits = 1), " s, ", round(sum(row -> row.times[1], rows); digits = 1), " s for the cuts and ",
        round(sum(row -> row.times[2], rows); digits = 1), " s in stock Julia")
    slow = sort(rows; by = row -> -sum(row.times))
    println("the slowest: ", join((string(row.check.file, ":", row.check.line, " ", round.(row.times; digits = 1)) for row in first(slow, 5)), ", "))
    counted = filter(row -> row.class == "counts", rows)
    if tasks > 0
        start = time()
        with_server(abspath(folder)) do send
            println("the server and the library: ", round(time() - start; digits = 1), " s"); start = time()
            asyncmap(enumerate(counted); ntasks = tasks) do (number, row)
                row.giulia, row.message, row.seconds = ask_giulia(send, write_program(row.cut), number)
            end
        end
        println("Giulia: ", length(counted), " checks in ", round(time() - start; digits = 1), " s with ", tasks, " tasks")
    end
    open(joinpath(folder, "checks.tsv"), "w") do output
        println(output, join(("file", "line", "kind", "class", "reason", "level", "julia", "giulia", "message", "seconds", "text"), '\t'))
        clean(text) = replace(string(text), r"\s+" => " ")
        for row in rows
            println(output, join(map(clean, (row.check.file, row.check.line, row.check.kind, row.class, row.reason, row.level, row.julia, row.giulia, row.message, round(row.seconds; digits = 3), row.check.text)), '\t'))
            row.cut === nothing || write(joinpath(folder, "texts", "$(row.check.file)-$(row.check.line).gl"), write_program(row.cut))
        end
    end
    for file in files
        own = filter(row -> row.check.file == file, rows)
        println("\n", file, ": ", join(("$count $class" for (class, count) in count_values(row.class for row in own)), ", "))
        println("  cut at level: ", join(("$level: $count" for (level, count) in count_values(row.level for row in own if row.class == "counts")), ", "))
        tasks > 0 && println("  Giulia: ", join(("$count $result" for (result, count) in count_values(row.giulia for row in own if row.class == "counts")), ", "))
    end
    println("\nout of the number:")
    foreach(((class, count),) -> println("  ", count, "  ", class[1], ": ", class[2]), count_values((row.class, row.reason) for row in rows if row.class != "counts"))
    tasks > 0 || return
    refused = [unique(map(read_reason, split(row.message, " ⏎ "))) for row in counted if row.giulia == "refused"]
    alone = Dict(count_values(only(reasons) for reasons in refused if length(reasons) == 1))
    println("\nrefused, by the kind of the first reason: ", join(("$count $kind" for (kind, count) in count_values(first(reasons)[1] for reasons in refused)), ", "))
    println("\nthe reasons: checks that have it, and checks that have no other one")
    all_reasons = count_values(Iterators.flatten(refused))
    println("  ", length(all_reasons), " different reasons")
    foreach(((reason, count),) -> println("  ", lpad(count, 4), lpad(get(alone, reason, 0), 5), "  ", reason[1], ": ", reason[2]), all_reasons)
    println("\npasses:")
    foreach(row -> println("  ", row.check.file, ":", row.check.line, "  ", first(replace(row.check.text, r"\s+" => " "), 120)), filter(row -> row.giulia == "passes", counted))
    println("\ndiffers:")
    foreach(row -> println("  ", row.check.file, ":", row.check.line, "  ", row.message, "  ", first(replace(row.check.text, r"\s+" => " "), 120)), filter(row -> row.giulia == "differs", counted))
end

main(ARGS)
