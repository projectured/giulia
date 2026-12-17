# Which methods of the library of Julia does the projectured editor need? The type analysis of Julia starts at each method of
# the sources of the editor, for its declared types, and this program writes down each method that the analysis goes into.
#
# Run in the folder of projectured-julia, with the compiled packages (julia --startup-file=no
# --compiled-modules=existing --project=environment/all <path>/count-library.jl). It needs about 10 minutes.
#
# The count has calls that only an error reaches, such as the print of a message. It misses a call whose method the analysis does not
# find, because a type is not known. So it is an estimate. The lines are those of the definition, without its comment above.
include("editor-codes.jl")
const CC = Base.Compiler

struct LibraryInterpreter <: CC.AbstractInterpreter
    native::CC.NativeInterpreter
end
CC.InferenceParams(interpreter::LibraryInterpreter) = CC.InferenceParams(interpreter.native)
CC.OptimizationParams(interpreter::LibraryInterpreter) = CC.OptimizationParams(interpreter.native)
CC.get_inference_world(interpreter::LibraryInterpreter) = CC.get_inference_world(interpreter.native)
CC.get_inference_cache(interpreter::LibraryInterpreter) = CC.get_inference_cache(interpreter.native)
CC.cache_owner(::LibraryInterpreter) = :count_library

const callers = Dict{Method,Set{Method}}()                        # a method => the methods that call it
function CC.abstract_call_method(interpreter::LibraryInterpreter, method::Method, @nospecialize(signature), parameters::Core.SimpleVector,
                                 hard_limit::Bool, si::CC.StmtInfo, sv::CC.AbsIntState)
    caller = sv isa CC.InferenceState ? sv.linfo.def : nothing
    caller isa Method && push!(get!(callers, method, Set{Method}()), caller)
    return @invoke CC.abstract_call_method(interpreter::CC.AbstractInterpreter, method::Method, signature::Any, parameters::Core.SimpleVector,
                                           hard_limit::Bool, si::CC.StmtInfo, sv::CC.AbsIntState)
end

function find_type_parameters(signature)
    parameters = Any[]
    while signature isa UnionAll; push!(parameters, signature.var); signature = signature.body; end
    return Core.svec(parameters...)
end

editor = filter(method -> occursin("/source/", string(method.file)), find_editor_methods()); const editor_set = Set(editor)
world = Base.get_world_counter()
for method in editor
    match = Base._which(method.sig; world, raise = false)
    parameters = match === nothing || match.method !== method ? find_type_parameters(method.sig) : match.sparams
    CC.typeinf_code(LibraryInterpreter(CC.NativeInterpreter(world)), method, method.sig, parameters, false)
end

get_root_name(method) = string(nameof(Base.moduleroot(method.module)))
library = filter(method -> !startswith(get_root_name(method), "Projectured"), collect(keys(callers)))
is_called_by_editor(method) = any(caller -> startswith(get_root_name(caller), "Projectured"), callers[method])

const texts = Dict{String,Union{Nothing,Vector{String}}}()
function count_lines(method)
    path = Base.find_source_file(string(method.file)); path === nothing && return 0
    lines = get!(() -> isfile(path) ? readlines(path) : nothing, texts, path)
    (lines === nothing || !(1 <= method.line <= length(lines))) && return 0
    text = join(lines[method.line:min(end, method.line + 400)], "\n")
    stop = try Meta.parse(text, 1; raise = false)[2] catch; return 1 end
    return max(1, count(==('\n'), rstrip(text[1:min(prevind(text, stop), lastindex(text))])) + 1)
end
function find_c_calls(method)                                     # the C functions that the method names itself
    method.isva && method.name === :ccall && return String[]
    code = try Base.uncompressed_ast(method) catch; return String[] end
    found = String[]
    for statement in code.code
        call = statement isa Expr && statement.head === :(=) ? statement.args[2] : statement
        call isa Expr && call.head === :foreigncall || continue
        name = call.args[1]; push!(found, name isa QuoteNode ? string(name.value) : string(name))
    end
    return found
end

println(length(editor), " methods of the editor, ", length(library), " methods of the library, ", count(is_called_by_editor, library), " of them called by the editor itself")
println(sum(count_lines, unique(method -> (method.file, method.line), library)), " lines in ", length(unique(method -> (method.file, method.line), library)), " definitions")
calls = Dict(method => find_c_calls(method) for method in library)
is_of_julia(name) = occursin(r"\b:?i?jl_", name)
println(count(!isempty, values(calls)), " methods call C themselves, ", count(names -> any(is_of_julia, names), values(calls)), " of them the runtime of Julia, with ",
        length(unique(name for names in values(calls) for name in names if is_of_julia(name))), " of its functions and ", length(unique(name for names in values(calls) for name in names if !is_of_julia(name))), " others")
println("\nby package:")
for root in sort!(unique(get_root_name.(library)); by = root -> -count(method -> get_root_name(method) == root, library))[1:min(end, 25)]
    chosen = filter(method -> get_root_name(method) == root, library); places = unique(method -> (method.file, method.line), chosen)
    println("  ", rpad(root, 26), lpad(length(chosen), 6), " methods ", lpad(sum(count_lines, places), 7), " lines")
end
println("\nBase by file:")
base = filter(method -> get_root_name(method) in ("Base", "Core"), library)
for file in sort!(unique(string(method.file) for method in base); by = file -> -count(method -> string(method.file) == file, base))[1:min(end, 45)]
    chosen = filter(method -> string(method.file) == file, base); places = unique(method -> (method.file, method.line), chosen)
    println("  ", rpad(basename(file), 26), lpad(length(chosen), 6), " methods ", lpad(sum(count_lines, places), 7), " lines, ", count(is_called_by_editor, chosen), " called by the editor")
end
