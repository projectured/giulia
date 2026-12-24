# The definitions of the folder `test` that a comparison uses. Its files load the package of `src/`, so a comparison takes only the definitions that need nothing of it.

"The name that an expression of a file defines, or the text of a test set, or `nothing`."
function find_defined_name(expression)
    Meta.isexpr(expression, :macrocall) && expression.args[1] === GlobalRef(Core, Symbol("@doc")) && return find_defined_name(expression.args[end])
    Meta.isexpr(expression, :macrocall) && expression.args[1] === Symbol("@testset") && return expression.args[3]
    Meta.isexpr(expression, (:module, :struct)) && return find_defined_name(expression.args[2])
    Meta.isexpr(expression, (:const, :(=), :function, :call, :where, :abstract, :curly, :(<:))) && return find_defined_name(expression.args[1])
    return expression isa Symbol ? string(expression) : nothing
end

"""
Evaluate definitions and test sets of a file of the folder `test`: those with the names that a caller gives, or without names each definition of the file.
Each name must be there, so a name that another branch changes gives an error here.
"""
function load_test_definitions(file, names...)
    missing_names = Set{String}(names)
    path = joinpath(dirname(@__DIR__), "test", "$file.jl")
    for expression in Meta.parseall(read(path, String); filename = path).args
        name = find_defined_name(expression)
        is_wanted = isempty(names) ? !(name in (nothing, "load_helpers")) : name in names
        is_wanted || continue
        delete!(missing_names, name)
        Core.eval(Main, expression)
    end
    isempty(missing_names) || error("$file.jl does not define $(join(missing_names, ", "))")
    return nothing
end
