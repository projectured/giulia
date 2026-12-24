# The definitions of the repository that a comparison uses. The files of the folder `test` load the package of `src/`, so a comparison takes only the definitions that need
# nothing of it. And it takes the constants and the readers of the compiler, which read the texts of its answers.

"The name that an expression of a file defines, or the text of a test set, or `nothing`."
function find_defined_name(expression)
    Meta.isexpr(expression, :macrocall) && expression.args[1] === GlobalRef(Core, Symbol("@doc")) && return find_defined_name(expression.args[end])
    Meta.isexpr(expression, :macrocall) && expression.args[1] === Symbol("@testset") && return expression.args[3]
    Meta.isexpr(expression, (:module, :struct)) && return find_defined_name(expression.args[2])
    Meta.isexpr(expression, (:const, :(=), :function, :call, :where, :abstract, :curly, :(<:))) && return find_defined_name(expression.args[1])
    return expression isa Symbol ? string(expression) : nothing
end

"The definitions that this process has, each one as the path of its file and its name."
const LOADED_DEFINITIONS = Set{Tuple{String,String}}()

"""
Evaluate definitions and test sets of a file in a module: those with the names that a caller gives, or without names each definition of the file but those of
`except`. Each name must be there, so a name that another branch changes gives an error here. `is_wanted` can name more definitions, and `change` can change
each one. A definition that the module has already stays.
"""
function load_definitions(path, names = String[]; except = String[], is_wanted = name -> isempty(names), into = Main, change = identity)
    is_loaded(name) = (path, name) in LOADED_DEFINITIONS
    found = Tuple{String,Any}[]
    all_names = Set{String}()
    for expression in Meta.parseall(read(path, String); filename = path).args
        name = find_defined_name(expression)
        name in (nothing, "load_helpers") && continue
        push!(all_names, name)
        (name in names || is_wanted(name)) && !(name in except) && !is_loaded(name) && push!(found, (name, expression))
    end
    missing_names = setdiff([names; except], all_names)
    isempty(missing_names) || error("$path does not define $(join(missing_names, ", "))")
    for (name, expression) in found
        push!(LOADED_DEFINITIONS, (path, name))
        Core.eval(into, change(expression))
    end
    return nothing
end

"Evaluate definitions and test sets of a file of the folder `test`."
load_test_definitions(file, names...; except = String[]) = load_definitions(joinpath(ROOT_FOLDER, "test", "$file.jl"), collect(String, names); except = collect(String, except))
