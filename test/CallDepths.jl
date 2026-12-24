# Counts the calls that wait in stock Julia, and compares them with the depth of the calls that the compiler finds. Only the methods of the text count here. The
# compiler also counts a method that it makes, such as that of a default value, so its number can be larger, and never smaller.

load_helpers("KeptObjects", "LanguageText")

"""
The check of a program: what gives the depth of a slot, the depths that it gave, the faults, the calls that went as deep as their depth, for a depth above 1,
and the calls that ended the run because the declared depth of their method lets no more calls wait.
"""
mutable struct DepthCheck
    find_depth::Any
    const depths::Dict{String,Int}
    const faults::Set{String}
    exact::Int
    refused::Int
end

const DEPTH_CHECK = DepthCheck(nothing, Dict{String,Int}(), Set{String}(), 0, 0)

"Start the check of a program. `find_depth` gives the depth of the calls of a slot, or 0 when it is not known."
function start_depth_check!(find_depth)
    foreach(empty!, (DEPTH_CHECK.depths, DEPTH_CHECK.faults))
    DEPTH_CHECK.find_depth, DEPTH_CHECK.exact, DEPTH_CHECK.refused = find_depth, 0, 0
    return DEPTH_CHECK
end

"The slots of the calls of a task that wait, the outermost one first. Each task has a stack of its own."
get_waiting_calls() = get!(() -> String[], task_local_storage(), :waiting_calls)::Vector{String}

"Count a call that starts. The run checks a declared depth before the body, so a call that is one too many ends the run and does not wait."
function enter_call(slot, has_depth)
    waiting = push!(get_waiting_calls(), slot)
    if has_depth && get(Giulia.ACTIVE_MEASURES[], (slot, ()), 0) == 1
        DEPTH_CHECK.refused += 1
        return
    end
    for (place, caller) in enumerate(waiting)
        # A call with the type of a closure as a type parameter has no slot here.
        depth = caller == "" ? 0 : get!(() -> DEPTH_CHECK.find_depth(caller), DEPTH_CHECK.depths, caller)
        found = length(waiting) - place + 1
        depth == 0 || found <= depth || push!(DEPTH_CHECK.faults, "$found calls wait in a call of $caller, and its depth is $depth")
        DEPTH_CHECK.exact += depth > 1 && found == depth
    end
end

"Whether the body of a method in stock Julia checks a declared depth."
has_depth_check(body) = body isa GlobalRef ? body.name === :check_depth : body isa Expr && any(has_depth_check, body.args)

"A definition of a program after a change, with the count of the calls of its method."
function add_depth_check(expression, change = identity)
    changed = change(expression)
    Meta.isexpr(expression, :function) || return changed
    head, body = changed.args
    return Expr(:function, head, quote
        $enter_call($(describe_run_slot(expression.args[1])), $(has_depth_check(body)))
        try
            $body
        finally
            pop!($get_waiting_calls())
        end
    end)
end

const DEPTH_FUNCTIONS = 1:4

"""
A random program whose functions call each other with a smaller number, and its calls. Some functions declare a depth, so the declared depths cut each cycle of
calls or not, and a run stays in them or not.
"""
function make_depth_program(random)
    function make_function(index)
        declaration = rand(random) < 0.6 ? "    declares(ends, depth = $(rand(random, 1:5)))\n" : ""
        calls = ["count_$(rand(random, DEPTH_FUNCTIONS))(number - $(rand(random, 1:2)))" for _ in 1:rand(random, 0:2)]
        return "function count_$index(number::Int)::Int\n$declaration    if number <= 0\n        return 1\n    end\n    return $(join([calls; "1"], " + "))\nend\n"
    end
    starts = [(index, number) for index in DEPTH_FUNCTIONS for number in (0, rand(random, 1:4), rand(random, 5:7))]
    runs = join("function run_$(index)_$number(text::String)\n    return make_number_text(count_$index($number))\nend\n" for (index, number) in starts)
    return TEXT_FUNCTIONS * join(map(make_function, DEPTH_FUNCTIONS)) * runs, ["run_$(index)_$number" => "" for (index, number) in starts]
end

"""
Run `count` random programs with declared depths, and compare each call with stock Julia, also the call that ends the run. The calls that wait in stock Julia are
never more than the depth that the compiler finds. `change` can make each depth wrong, which shows that the check finds a wrong one.
"""
function compare_call_depths(random, count; change = identity)
    different = exact = refused = 0
    for _ in 1:count
        text, calls = make_depth_program(random)
        program = ask_about(text)
        errors = find_errors(program)
        isempty(errors) || error("$(join(errors, '\n')) in the program:\n$text")
        check = start_depth_check!(slot -> change(only(read_call_depths(program, [slot]))))
        differences = find_differences(text, calls; safety_level = 2, is_interpreted = true, change = add_depth_check)
        different, exact, refused = different + length(differences) + length(check.faults), exact + check.exact, refused + check.refused
        isempty(differences) || println("The calls differ from stock Julia: $differences\nin the program:\n$text\n")
        isempty(check.faults) || change !== identity || println("The calls go deeper than the compiler says: ", join(check.faults, '\n'), "\nin the program:\n$text\n")
    end
    return (; exact, refused, different)
end
