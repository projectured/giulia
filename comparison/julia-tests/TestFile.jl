# The tree of a test file of Julia: the names that some code takes from the outside, and the names that it defines.

const JS = Base.JuliaSyntax
using Base.JuliaSyntax: @K_str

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
