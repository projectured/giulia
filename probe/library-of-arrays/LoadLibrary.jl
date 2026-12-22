# Defines the groups of this folder and those of `library/` in the module `Library` of stock Julia, without the small numbers behind the names.

read_group(path) = replace(read(path, String), r"[₀-₉]+" => "")
const NEW_GROUPS = [joinpath(@__DIR__, "$name.gl") for name in ("array", "function", "order")]
const OLD_GROUPS = [joinpath(dirname(dirname(@__DIR__)), "library", "library", "$name.gl") for name in ("number", "character", "text")]

list_definitions(path) = filter(part -> part isa Expr, Meta.parseall(read_group(path); filename = path).args)

"The name and the number of the arguments of a method, or `nothing` for another definition."
function get_method_head(definition)
    definition.head === :function || return nothing
    head = definition.args[1]
    while head.head in (:where, :(::))
        head = head.args[1]
    end
    arguments = filter(part -> !(part isa Expr && part.head === :parameters), head.args[2:end])
    return head.args[1], length(arguments)
end

const Library = Module(:Library)
let definitions = reduce(vcat, map(list_definitions, [OLD_GROUPS; NEW_GROUPS]))
    names = unique(first(head) for head in map(get_method_head, definitions) if head !== nothing)
    foreach(name -> Core.eval(Library, Expr(:function, name)), names)          # so that no definition takes the function of Julia
    foreach(definition -> Core.eval(Library, definition), definitions)
    # The group for dictionaries has this method in Giulia.
    Core.eval(Library, :(in(item, items::Set) = Base.in(item, items)))
end
