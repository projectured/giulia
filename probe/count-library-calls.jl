# How many methods of the library of Julia stand behind one simple call? The type analysis of Julia starts at the call, and this program counts
# the methods that it goes into. Some of them run only after an error.
#
# Run: julia --startup-file=no <path>/count-library-calls.jl
const CC = Base.Compiler
struct CallInterpreter <: CC.AbstractInterpreter
    native::CC.NativeInterpreter
    number::Int                                                   # each call has its own cache, so no method is missing
end
CC.InferenceParams(interpreter::CallInterpreter) = CC.InferenceParams(interpreter.native)
CC.OptimizationParams(interpreter::CallInterpreter) = CC.OptimizationParams(interpreter.native)
CC.get_inference_world(interpreter::CallInterpreter) = CC.get_inference_world(interpreter.native)
CC.get_inference_cache(interpreter::CallInterpreter) = CC.get_inference_cache(interpreter.native)
CC.cache_owner(interpreter::CallInterpreter) = (:count_library_calls, interpreter.number)
const found = Set{Method}()
function CC.abstract_call_method(interpreter::CallInterpreter, method::Method, @nospecialize(signature), parameters::Core.SimpleVector,
                                 hard_limit::Bool, si::CC.StmtInfo, sv::CC.AbsIntState)
    push!(found, method)
    return @invoke CC.abstract_call_method(interpreter::CC.AbstractInterpreter, method::Method, signature::Any, parameters::Core.SimpleVector,
                                           hard_limit::Bool, si::CC.StmtInfo, sv::CC.AbsIntState)
end
const world = Base.get_world_counter()
const calls = Any[(sum, Vector{Int}), (sort!, Vector{Int}), (split, String, Char), (join, Vector{String}, String), (string, Float64), (push!, Vector{Int}, Int),
                  (map, typeof(abs), Vector{Int}), (get, Dict{String,Int}, String, Int), (replace, String, Pair{String,String})]
for (number, (called, types...)) in enumerate(calls)
    empty!(found); match = Base._which(Tuple{typeof(called),types...}; world); push!(found, match.method)
    CC.typeinf_code(CallInterpreter(CC.NativeInterpreter(world), number), match.method, match.spec_types, match.sparams, false)
    println(called, "(", join(types, ", "), "): ", length(found), " methods")
end
