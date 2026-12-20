# How many methods of the library of Julia stand behind one simple call? The type analysis of Julia starts at the call, and this program counts
# the methods that it goes into, and the lines of their definitions. Some of them run only after an error.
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
const texts = Dict{String,Union{Nothing,Vector{String}}}()
function count_lines(method)                                        # the lines from the first line of the definition to its end
    path = Base.find_source_file(string(method.file)); path === nothing && return 0
    lines = get!(() -> isfile(path) ? readlines(path) : nothing, texts, path)
    (lines === nothing || !(1 <= method.line <= length(lines))) && return 0
    text = join(lines[method.line:min(end, method.line + 400)], "\n")
    stop = try Meta.parse(text, 1; raise = false)[2] catch; return 1 end
    return max(1, count(==('\n'), rstrip(text[1:min(prevind(text, stop), lastindex(text))])) + 1)
end
const world = Base.get_world_counter()
const calls = Any[(sum, Vector{Int}), (sum, Vector{Float64}), (sort!, Vector{Int}), (sort!, Vector{Float64}), (sort!, Vector{String}),
                  (map, typeof(abs), Vector{Int}), (filter, typeof(iseven), Vector{Int}), (findfirst, Base.Fix2{typeof(==),Int}, Vector{Int}),
                  (findfirst, String, String), (split, String, Char), (split, String, String), (join, Vector{String}, String),
                  (join, Vector{Int}, String), (replace, String, Pair{String,String}), (replace, String, Pair{Char,Char}), (push!, Vector{Int}, Int),
                  (string, Int), (string, Float64), (get, Dict{String,Int}, String, Int)]
for (number, (called, types...)) in enumerate(calls)
    empty!(found); match = Base._which(Tuple{typeof(called),types...}; world); push!(found, match.method)
    CC.typeinf_code(CallInterpreter(CC.NativeInterpreter(world), number), match.method, match.spec_types, match.sparams, false)
    places = unique(method -> (method.file, method.line), collect(found))
    println(called, "(", join(types, ", "), "): ", length(found), " methods, ", sum(count_lines, places), " lines")
end
