# How often does the projectured editor use a field of a value whose struct the compiler does not know? The type analysis of
# Julia looks at each method of the sources for its declared types, and this program writes down the type of `x` in each `x.name`.
#
# Run in the folder of projectured-julia, with the compiled packages (julia --startup-file=no
# --compiled-modules=existing --project=environment/all <path>/count-open-fields.jl). It needs about 7 minutes.
#
# The methods that macros make count too. A name in a module, such as `Base.length`, is no field, and the variables of a closure are
# no fields of a struct. All structs that one `@document` makes are one family, because their fields are the same things.
include("editor-codes.jl")
const CC = Base.Compiler

struct FieldInterpreter <: CC.AbstractInterpreter
    native::CC.NativeInterpreter
end
CC.InferenceParams(interpreter::FieldInterpreter) = CC.InferenceParams(interpreter.native)
CC.OptimizationParams(interpreter::FieldInterpreter) = CC.OptimizationParams(interpreter.native)
CC.get_inference_world(interpreter::FieldInterpreter) = CC.get_inference_world(interpreter.native)
CC.get_inference_cache(interpreter::FieldInterpreter) = CC.get_inference_cache(interpreter.native)
CC.cache_owner(::FieldInterpreter) = :count_open_fields

const uses = Dict{Tuple{Method,Int},Tuple{Any,Symbol}}()          # a method and a statement => the type of `x`, and the name
const current_method = Ref{Method}()
function CC.abstract_call_known(interpreter::FieldInterpreter, f, arginfo::CC.ArgInfo, si::CC.StmtInfo,
                                vtypes::Union{CC.VarTable,Nothing}, sv::CC.AbsIntState, limit::Int)
    types = arginfo.argtypes
    if f === getproperty && length(types) == 3 && types[3] isa Core.Const && types[3].val isa Symbol && sv isa CC.InferenceState &&
       sv.linfo.def === current_method[] && sv.linfo.specTypes == current_method[].sig
        uses[(current_method[], sv.currpc)] = (CC.widenconst(types[2]), types[3].val)
    end
    return @invoke CC.abstract_call_known(interpreter::CC.AbstractInterpreter, f, arginfo::CC.ArgInfo, si::CC.StmtInfo,
                                          vtypes::Union{CC.VarTable,Nothing}, sv::CC.AbsIntState, limit::Int)
end

function find_type_parameters(signature)
    parameters = Any[]
    while signature isa UnionAll; push!(parameters, signature.var); signature = signature.body; end
    return Core.svec(parameters...)
end

editor = filter(method -> occursin("/source/", string(method.file)), find_editor_methods())
world = Base.get_world_counter()
for method in editor
    current_method[] = method
    match = Base._which(method.sig; world, raise = false)
    parameters = match === nothing || match.method !== method ? find_type_parameters(method.sig) : match.sparams
    CC.typeinf_code(FieldInterpreter(CC.NativeInterpreter(world)), method, method.sig, parameters, false)
end
filter!(use -> !(use[2][1] <: Module) || use[2][1] === Union{}, uses)

const structs = Set{Core.TypeName}(); const seen = Set{Module}()
function collect_structs!(m::Module)
    m in seen && return
    push!(seen, m)
    for name in names(m; all = true)
        isdefined(m, name) && !startswith(string(name), "#") || continue
        value = getfield(m, name)
        value isa Module && parentmodule(value) === m && collect_structs!(value)
        value isa Type || continue
        type = Base.unwrap_unionall(value)
        type isa DataType && isstructtype(type) && !isabstracttype(type) && parentmodule(type) === m && push!(structs, type.name)
    end
end
foreach(entry -> startswith(entry[1].name, "Projectured") && collect_structs!(entry[2]), collect(Base.loaded_modules))
get_plain_type(name::Core.TypeName) = Base.unwrap_unionall(name.wrapper)
function find_family(name::Core.TypeName)                          # `AText` is above each struct that `@document struct Text` makes
    above = supertype(get_plain_type(name)).name; text = string(above.name)
    return startswith(text, "A") && length(text) > 2 && endswith(string(name.name), text[2:end]) ? above : name
end
const structs_of_field = Dict{Symbol,Vector{Core.TypeName}}()
for name in structs, field in fieldnames(get_plain_type(name)); push!(get!(structs_of_field, field, []), name); end
count_families(names) = length(unique(find_family.(names)))

split_union(type) = type isa Union ? [split_union(type.a); split_union(type.b)] : Any[type]
function classify(type, field::Symbol)
    types = filter(part -> part !== Nothing, split_union(type))
    if length(types) == 1
        plain = Base.unwrap_unionall(types[1])
        plain isa DataType && isstructtype(plain) && !isabstracttype(plain) && return "known struct"
    end
    families = count_families([name for name in get(structs_of_field, field, Core.TypeName[]) if any(part -> typeintersect(name.wrapper, part) !== Union{}, types)])
    return families == 0 ? "open, and no struct of the editor has the name" : families == 1 ? "open, one family can be meant" : "open, more than one family can be meant"
end
classes = [classify(type, field) for (type, field) in values(uses)]
println(length(editor), " methods, ", length(uses), " uses `x.name`")
for class in sort!(unique(classes)); println("  ", class, ": ", count(==(class), classes), ", ", round(100 * count(==(class), classes) / length(classes); digits = 1), " %"); end
println(length(structs), " structs, ", length(structs_of_field), " names of fields, ", count(names -> count_families(names) == 1, values(structs_of_field)), " of them in one family only")
