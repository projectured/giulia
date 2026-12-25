# The choice of the checks: which ones test the language, and why each other one does not count.

"""
The class of a check and the reason for it. The class is `counts`, `implementation`, `asks the compiler`, `no check`, `refused by Julia` or `broken in Julia`. The
function [`make_row`](@ref) finds the class `can not be cut`, because only a run in stock Julia shows it.
"""
function choose_class(check::Check, cut::Union{Cut, Nothing}, imported::Set{String})
    values = get_check_values(check.path[end])
    listed = findfirst(entry -> entry.file == check.file && entry.check == join_lines(check.text), IMPLEMENTATION_CHECKS)
    listed === nothing || return "implementation", IMPLEMENTATION_CHECKS[listed].reason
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
        occursin(Regex("^\\s*(const )?$(found[1])\\b(?!\\.)", "m"), text) || return "implementation", string("a field of a type or of a task: .", found[1])        # a struct of the file can have this field
    end
    for name in sort!(filter(!asks_compiler, collect(names)))
        own_name = last(split(name, '.'))
        haskey(IMPLEMENTATION_NAMES, own_name) && return "implementation", string(IMPLEMENTATION_NAMES[own_name], ": ", own_name)
        found = match(r"^(Base|Core)\.(.+)$", name)
        found === nothing || is_public(found[2], found[1] == "Core" ? Core : Base) || return "implementation", string("a name that Julia keeps for itself: ", name)
        isdefined(Test, Symbol(name)) && Base.ispublic(Test, Symbol(name)) && !isdefined(Base, Symbol(name)) && !any(part -> name in get_defined_names(part), check.before) && return "implementation", "the package Test: " * name
        name in imported && isdefined(Base, Symbol(name)) && !Base.ispublic(Base, Symbol(name)) && return "implementation", string("a name that Julia keeps for itself: Base.", name)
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
