# Counts the calls that wait in stock Julia, and compares them with the depth of the calls that the compiler finds. Only the methods of the text count here. The
# compiler also counts a method that it makes, such as that of a default value, so its number can be larger, and never smaller.

load_helpers("KeptObjects")

"The check of a program: what gives the depth of a slot, the depths that it gave, the faults, and the calls that went as deep as their depth, for a depth above 1."
mutable struct DepthCheck
    find_depth::Any
    const depths::Dict{String,Int}
    const faults::Set{String}
    exact::Int
end

const DEPTH_CHECK = DepthCheck(nothing, Dict{String,Int}(), Set{String}(), 0)

"Start the check of a program. `find_depth` gives the depth of the calls of a slot, or 0 when it is not known."
function start_depth_check!(find_depth)
    foreach(empty!, (DEPTH_CHECK.depths, DEPTH_CHECK.faults))
    DEPTH_CHECK.find_depth, DEPTH_CHECK.exact = find_depth, 0
    return DEPTH_CHECK
end

"The slots of the calls of a task that wait, the outermost one first. Each task has a stack of its own."
get_waiting_calls() = get!(() -> String[], task_local_storage(), :waiting_calls)::Vector{String}

function enter_call(slot)
    waiting = push!(get_waiting_calls(), slot)
    for (place, caller) in enumerate(waiting)
        depth = get!(() -> DEPTH_CHECK.find_depth(caller), DEPTH_CHECK.depths, caller)
        found = length(waiting) - place + 1
        depth == 0 || found <= depth || push!(DEPTH_CHECK.faults, "$found calls wait in a call of $caller, and its depth is $depth")
        DEPTH_CHECK.exact += depth > 1 && found == depth
    end
end

"A definition of a program after a change, with the count of the calls of its method."
function add_depth_check(expression, change = identity)
    changed = change(expression)
    Meta.isexpr(expression, :function) || return changed
    head, body = changed.args
    return Expr(:function, head, quote
        $enter_call($(describe_body_slot(expression.args[1])))
        try
            $body
        finally
            pop!($get_waiting_calls())
        end
    end)
end
