# The random comparison of the functions that can not run. The memory of a holder keeps them until something changes that they come from. So after each step, a branch must give what a new
# branch with the same text gives. The functions `step_…` have written result types. So a caller of a function with an error has no error of its own, and only the search for the
# callers blocks it. The functions `list_…` have no written result type. So while one has an error, a function `read_…` does not know all values of the object whose field it reads.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const OBSTACLE_HELPERS = """
    function open_it(x)::Any
        return x
    end
    function apply(action, x, depth::Int)::Int
        return action(x, depth)
    end
    struct Box{T}
        item::T
    end
    struct Entry
        path::Int
    end
    function find_entry(entry::Entry, step)::Any
        return entry
    end
    function Base.Generator(change, items)
        return [change(item) for item in items]
    end
    """
const OBSTACLE_NAMES = ["step_$letter" for letter in 'a':'l']
"The arguments of a method, in one list for each type. A call with a value of an open type can select each of them, and a method replaces the one with the same type."
const OBSTACLE_HEADS = [["(x::Int, depth::Int)::Int", "(x::Int, depth::Int = 2)::Int", "(x::Int, depth::Int; shift::Int = 0)::Int"], ["(x::String, depth::Int)::Int"],
                        ["(x, depth::Int)::Int", "(x::T, depth::Int)::Int where {T}"], ["(x::Integer, depth::Int)::Int"], ["(x::Box{T}, depth::Int)::Int where {T}"],
                        ["(x::Box{T}, depth::Int)::Int where {T<:Integer}"], ["(x::T, depth::Int)::Int where {T<:AbstractString}"]]
"What a method calls: a function with an exact value or with a value of an open type, or a function that is a value. The name `missing_number` is an error of the method."
const OBSTACLE_CALLS = ["NAME(x, depth - 1)", "NAME(open_it(x), depth - 1)", "NAME(1, depth - 1)", "NAME(open_it(\"a\"), depth - 1)", "NAME(open_it(Box(1)), depth - 1)",
                        "apply(NAME, open_it(1), depth - 1)", "apply(open_it(NAME), open_it(x), depth - 1)", "apply((y, d) -> NAME(y, d), open_it(x), depth - 1)", "missing_number"]
"What gives the object of a read another value, mostly of an open type. Without the type of the call of NAME, the object seems to have the type of its first value, and the item of a generator has no type."
const OBJECT_CHANGES = ["for step in NAME(value)\n        entry = find_entry(entry, step)\n    end", "entry = find_entry(entry, NAME(value))",
                        "if length(NAME(value)) > 1\n        entry = find_entry(entry, value)\n    end", "entry = Entry((item.path for item in NAME(value))[1])"]
"After so many steps, a new server goes on with the same store."
const STEPS_BEFORE_NEW_SERVER = 20

function make_obstacle_method(random, name, heads = rand(random, OBSTACLE_HEADS); can_fail = rand(random) < 0.05)
    calls = [replace(rand(random, OBSTACLE_CALLS[1:end-!can_fail]), "NAME" => rand(random, OBSTACLE_NAMES)) for _ in 1:rand(random, (0, 0, 1, 1, 2))]
    return "function $name$(rand(random, heads))\n    if depth < 1\n        return 0\n    end\n    return $(join(["0"; calls], " + "))\nend\n"
end

function make_list_function(random, letter)
    return "function list_$letter(value::Int)\n    return [Entry(value)$(rand(random) < 0.4 ? ", missing_number" : "")]\nend\n"
end

function make_read_function(random, letter)
    change = replace(rand(random, OBJECT_CHANGES), "NAME" => "list_$(rand(random, 'a':'d'))")
    return "function read_$letter(value::Int)\n    entry = Entry(value)\n    $change\n    return entry.path\nend\n"
end

function make_obstacle_program(random)
    methods = [make_obstacle_method(random, name, heads) for name in OBSTACLE_NAMES for heads in shuffle(random, OBSTACLE_HEADS)[1:2]]
    tests = ["function test_$(name)_$place()\n    return $name($value, 3) >= 0\nend\n" for name in OBSTACLE_NAMES for (place, value) in enumerate(("1", "open_it(\"a\")", "open_it(Box(2))"))]
    reads = [make(random, letter) for letter in 'a':'d' for make in (make_list_function, make_read_function)]
    append!(tests, ["function test_read_$letter()\n    return read_$letter(1) == 1\nend\n" for letter in 'a':'d'])
    return "# group main.gl\n" * OBSTACLE_HELPERS * join(methods) * join(reads) * join(tests)
end

"""
Change a branch by one edit: a function that gives a list or reads a field, a method with a new body or with new types, a method less, or another name of a function, which can change the
order of the names.
"""
function change_obstacles(random, send, branch)
    way = rand(random)
    if way < 0.25
        make = way < 0.17 ? make_list_function : make_read_function
        return send("set", branch, "--all"; input = make(random, rand(random, 'a':'d')))
    end
    way < 0.7 && return send("set", branch, "--all"; input = make_obstacle_method(random, rand(random, OBSTACLE_NAMES)))
    if way < 0.85
        methods = unique(found.match for found in eachmatch(r"step_\w+\([^\"()]*\)", last(send("list", branch, "step_", "--all"))))
        return isempty(methods) ? (1, "") : send("delete", branch, String(rand(random, sort!(methods))), "--all")
    end
    return send("rename", branch, rand(random, OBSTACLE_NAMES), "step_$(rand(random, 'a':'z'))_$(rand(random, 1:9))", "--all")
end

"The errors and the number of the blocked functions, which the answer to an edit has, and what the tests give, with the function that stops each blocked one."
function read_obstacles(send, branch, answer)
    contains(answer, "\"left_out\"") && error("the answer to an edit of $branch is not complete: $answer")
    errors = match(r"\"errors\": (\[.*?\]), \"blocked_count\": (\d+)"s, answer)
    tests = last(send("test", branch, "--all"))
    problems = sort!([(String(found[1]), String(found[2])) for found in eachmatch(r"\"test\": \"(\w+)\(\)\", \"outcome\": \"([^\"]*)\"", tests)])
    blocked = sort!([(String(found[1]), String(found[2])) for found in eachmatch(r"\"test\": \"(\w+)\(\)\", \"error_in\": \"([^\"]*)\"", tests)])
    return (; errors = errors === nothing ? "" : String(errors[1]), blocked_count = errors === nothing ? -1 : parse(Int, errors[2]), problems, blocked)
end

"The functions with an error, or `nothing` when the state has no answer to an edit."
list_error_slots(state) = state.blocked_count == -1 ? nothing : [found[1] for found in eachmatch(r"\{\"slot\": \"([^\"]*)\"", state.errors)]

"Whether each blocked test names a function with an error."
names_errors(state) = state.blocked_count == -1 || issubset(last.(state.blocked), list_error_slots(state))

"""
Compare after each of some random steps. A step edits the branch `main`, or a new branch from the same holder, which can come back with a merge. `blocked` counts the states with a blocked
test, and `moved` those where the same functions as before have an error and where other tests are blocked, so only the search can say what changed.
"""
function compare_obstacles(random, step_count)
    counts = Dict(name => 0 for name in (:steps, :refused, :merges, :held, :blocked, :moved, :different))
    slots_before, blocked_before = nothing, String[]
    mktempdir() do folder
        for steps in Iterators.partition(1:step_count, STEPS_BEFORE_NEW_SERVER)
            with_new_server(folder; seed = draw_server_seed(random)) do send
                if first(steps) == 1
                    send("branch", "empty", "main")
                    code, answer = send("set", "main", "--whole"; input = make_obstacle_program(random))
                    code == 0 || error("the first program was refused: $answer")
                end
                for step in steps
                    counts[:steps] += 1
                    changed = [("main", change_obstacles(random, send, "main"))]
                    if rand(random) < 0.2
                        side = "side_$step"
                        send("branch", side, "main")
                        push!(changed, (side, change_obstacles(random, send, side)))
                        if rand(random) < 0.5
                            changed[1] = ("main", change_obstacles(random, send, "main"))
                            read_obstacles(send, "main", "")
                            push!(changed, ("main", send("merge", side, "main", "--all")))
                            counts[:merges] += 1
                        end
                    end
                    for (branch, (code, answer)) in unique(first, reverse(changed))
                        counts[:refused] += code != 0
                        now = read_obstacles(send, branch, code == 0 ? answer : "")
                        # An item has a known type only while its list has no error. So its use has a number, and the text shows it behind an error. A new branch does not know this number.
                        text = replace(last(send("show", branch)), r"item\.path[₀-₉]+" => "item.path")
                        if contains(replace(text, r"\.path[₀-₉]+" => ""), r"\w[₀-₉]")
                            # Two things have one name after a merge. That is another text. But a field with a number is a difference, because no program has two fields with one name.
                            counts[:held] += 1
                            continue
                        end
                        new_branch = "new_$(step)_$branch"
                        send("branch", new_branch, "empty")
                        code_of_new, answer_of_new = send("set", new_branch, "--whole", "--all"; input = text)
                        fresh = read_obstacles(send, new_branch, code_of_new == 0 ? answer_of_new : "")
                        if now.blocked_count == -1
                            fresh = (; fresh..., errors = now.errors, blocked_count = -1)
                        end
                        if code_of_new != 0 || now != fresh || !names_errors(now)
                            counts[:different] += 1
                            println("step $step, branch $branch:\n$text\nthe branch: $now\na new branch: $(code_of_new == 0 ? fresh : answer_of_new)\n")
                        end
                        counts[:blocked] += !isempty(now.blocked)
                        if branch == "main"
                            counts[:moved] += list_error_slots(fresh) == slots_before && first.(fresh.blocked) != blocked_before
                            slots_before, blocked_before = list_error_slots(fresh), first.(fresh.blocked)
                        end
                        send("delete-branch", new_branch)
                    end
                end
            end
        end
    end
    return counts
end
