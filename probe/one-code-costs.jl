# How fast is the projectured editor when each method has one machine code for its declared types? And for how many
# methods must each exact type have its own code, so that the editor is about as fast as in Julia today?
#
# Run in the folder of projectured-julia, with the compiled packages (julia --startup-file=no
# --compiled-modules=existing --project=environment/all <path>/one-code-costs.jl ...):
#   exact              one code for each exact type, as Julia does it
#   one                one code for each method
#   search <file>      writes the methods into a file, the most important one first; it needs about 25 minutes
#   mixed <file> <n>   one code for each method, but the first <n> methods of the file have exact codes
# A method whose arguments are all exact, or have a type parameter, always stays as it is.
include("editor-codes.jl")
mode = ARGS[1]; editor = find_editor_methods(); open_methods = filter(has_open_argument, editor)
chosen = mode == "mixed" ? Set(readlines(ARGS[2])[1:parse(Int, ARGS[3])]) : Set{String}()
foreach(m -> define_again!(m, mode in ("one", "mixed") && has_open_argument(m) && !(get_key(m) in chosen)), editor)
println(mode, ": ", length(editor), " methods, ", length(open_methods), " with an argument that is not exact, ", length(chosen), " chosen"); flush(stdout)
measure()
is_used(m) = any(i -> i !== nothing && isdefined(i, :cache), collect(Base.specializations(m)))          # also when it is only copied
println(count(is_used, find_editor_methods()), " methods of the editor are used")

# Each method alone gets one code, and the instructions of a key press say what it costs.
function count_press()
    host = open_json(); for _ in 1:4; press_key!(host); end
    return median([press_key!(host).instructions for _ in 1:11]) / 1e6
end
if mode == "search"
    used = filter(m -> has_open_argument(m) && is_used(m), find_editor_methods()); costs = Float64[]
    start = Base.invokelatest(count_press); println(length(used), " methods to try, ", round(start; digits = 1), " M instructions with exact codes"); flush(stdout)
    for m in used
        define_again!(m, true); push!(costs, Base.invokelatest(count_press) - start); define_again!(m, false)
    end
    order = sortperm(costs; rev = true); write(ARGS[2], join([get_key(used[i]) for i in order], "\n"))
    for i in first(order, 20); println(lpad(round(costs[i]; digits = 1), 7), " M  ", show_short(used[i])); end
end
