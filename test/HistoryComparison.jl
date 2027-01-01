# The random comparison of a branch with a history and a new branch: after edits of a method and of its struct, a branch gives the errors, the blocked functions and the outcomes of the tests
# that a new branch with the same text gives. The store keeps the slots that the compiler made for the programs before, such as `default get_item(Row)`, and such a slot must not block a
# function of the program now.

load_helpers("LanguageRun", "NamedProgram", "NewServerUse", "ServerUse")

const ITEM_TESTS = """
    function open_it(x)::Any
        return x
    end
    function apply(action, x)
        return action(x)
    end
    function apply_two(action, x, y)
        return action(x, y)
    end
    function test_open()
        return get_item(open_it(Row([1, 2]))) == 1
    end
    function test_open_two()
        return get_item(open_it(Row([1, 2])), 2) == 2
    end
    function test_open_both()
        return get_item(open_it(Row([1, 2])), open_it(2)) == 2
    end
    function test_exact()
        return get_item(Row([1, 2])) == 1
    end
    function test_value()
        return apply(get_item, open_it(Row([1, 2]))) == 1
    end
    function test_value_two()
        return apply_two(open_it(get_item), open_it(Row([1, 2])), 2) == 2
    end
    """
const KEYWORD_TESTS = """
    function test_keyword()
        return get_item(open_it(Row([1, 2])); shift = 1) == 2
    end
    function test_exact_keyword()
        return get_item(Row([1, 2]); shift = 1) == 2
    end
    """
"""
The head and the body of `get_item`: type parameters, limits, default values, keywords, closures and conditions that come and go, and some errors. The method with `T(0)` has an error only in its
codes, because no call gives a type to `T`, and the one with `check_item` has no error, but its codes call a method with one.
"""
const ITEM_METHODS = [
    "row::Row, place::Int = 1)" => "return row.items[place]",
    "row::Row{T}, place::Int = 1) where {T}" => "return row.items[place]",
    "row::Row{T}, place::Int = 1) where {T<:Integer}" => "return row.items[place]",
    "row::Row{T}, place::Int = 1) where {T<:AbstractString}" => "return row.items[place]",
    "row::Row, place::Int = 1; shift::Int = 0)" => "return row.items[place + shift]",
    "row::Row{T}, place::Int = 1; shift::Int = 0) where {T}" => "return row.items[place + shift]",
    "row::Row{T}, place::Int = 1; shift::T = 0) where {T}" => "return row.items[place + shift]",
    "row::Row{S}, place::T = 1) where {S,T<:Integer}" => "return row.items[place]",
    "row::Row, place::Int)" => "return row.items[place]",
    "row::Row, place::Int = 1)" => "action = x -> row.items[x]\n    return action(place)",
    "row::Row{T}, place::Int = 1) where {T}" => "action = x -> row.items[x]::T\n    return action(place)",
    "row::Row{T}, place::Int = 1) where {T}" => "requires(place > 0)\n    return row.items[place]",
    "row::Row{T}, place::Int = 1) where {T}" => "return row.missing",
    "row::Row, place::Int = \"a\")" => "return row.items[place]",
    "row::Row{T}, place::Int = \"a\") where {T}" => "return row.items[place]",
    "row::Row{S}, place::Int = 1) where {S,T<:Integer}" => "if place > 5\n        return T(0)\n    end\n    return row.items[place]",
    "row::Row{T}, place::T = \"a\") where {T}" => "return row.items[place]",
    "row::Row{T}, place::Int = 1) where {T}" => "return check_item(row.items[place])\nend\nfunction check_item(item)\n    return item\nend\n" *
                                                "function check_item(item::Int)\n    if item > 5\n        return item.missing\n    end\n    return item",
    "row, place::Int = 1)" => "return row.items[place]",
    "row::T, place::Int = 1) where {T}" => "return row.items[place]"]
const ROW_STRUCTS = [
    "struct Row{T}\n    items::Vector{T}\nend\n",
    "struct Row\n    items::Vector{Int}\nend\n",
    "struct Row{T}\n    items::Vector{T}\nend\nmaintains(Row, row -> length(row.items) < 9)\n",
    "struct Row{T}\n    items::Vector{T}\n    function Row{T}(items::Vector{T}, more::Int = 1) where {T}\n        return new{T}(items)\n    end\nend\n" *
    "function Row(items::Vector{T}) where {T}\n    return Row{T}(items)\nend\n",
    "struct Row{T}\n    items::Vector{T}\n    function Row(items::Vector{T}; more::Int = 1) where {T}\n        return new{T}(items)\n    end\nend\n",
    "struct Row\n    items::Vector{Int}\n    function Row(items::Vector{Int}, more::Int = 1)\n        return new(items)\n    end\nend\n"]
const ITEM_NAMES = ("get_item", "take_item")
# Each branch with tests has processes of its own, so after some steps a new server goes on with the same store.
const STEPS_OF_A_SERVER = 25

"""
What a program is: the places of its struct and of its method in the lists, whether the method has a written result type, whether the program has the calls with a keyword, and the name of the
method. With a written result type, a caller of a method with an error has no error of its own, so only the search for the callers blocks it.
"""
struct RowState
    row::Int
    method::Int
    has_result::Bool
    has_keyword::Bool
    name::String
end

function write_state(state::RowState)
    head, body = ITEM_METHODS[state.method]
    state.has_result && (head = replace(head, r"\)(?= where|$)" => ")::Int"))
    tests = ITEM_TESTS * (state.has_keyword ? KEYWORD_TESTS : "")
    return ROW_STRUCTS[state.row] * replace("function get_item($head\n    $body\nend\n" * tests, "get_item" => state.name)
end

draw_state(random, name) = RowState(rand(random, eachindex(ROW_STRUCTS)), rand(random, eachindex(ITEM_METHODS)), rand(random, Bool), rand(random, Bool), name)

"Put a program into a branch. Return the exit code and the answer."
set_state(send, branch, state) = send("set", branch, "--whole"; input = "# group main.gl\n" * write_state(state))

"""
Change the branch `main` from one state into another one: by a new text, by a new name of the method, or by a merge of a branch that has a new method while `main` has a new struct. Return the
new state and the answer.
"""
function change_state(random, send, state::RowState, step)
    way = rand(random, 1:6)
    if way == 1
        name = only(setdiff(ITEM_NAMES, [state.name]))
        return RowState(state.row, state.method, state.has_result, state.has_keyword, name), send("rename", "main", state.name, name)
    end
    next = draw_state(random, way == 2 ? state.name : rand(random, ITEM_NAMES))
    way == 2 || return next, set_state(send, "main", next)
    side = "side$(step)_$(rand(random, 1:10^9))"
    send("branch", side, "main")
    set_state(send, side, RowState(state.row, next.method, next.has_result, state.has_keyword, state.name))
    main = RowState(next.row, state.method, state.has_result, state.has_keyword, state.name)
    set_answer = set_state(send, "main", main)
    answer = send("merge", side, "main")
    # A merge with a conflict changes nothing.
    contains(last(answer), "\"conflicts\": [{") && return main, set_answer
    return RowState(next.row, next.method, next.has_result, state.has_keyword, state.name), answer
end

"""
What the answers about a branch say about its program: the errors, the number of the blocked functions, the outcome of each test, and the tests that are blocked. The answer to an edit finds the
blocked functions from the errors to their callers, and the answer about the tests finds an error in the code that a test reaches.
"""
function read_branch(send, branch, answer)
    errors = match(r"\"errors\": (\[.*?\]), \"blocked_count\": (\d+)"s, answer)
    _, tests = send("test", branch, "--all")
    problems = sort([(String(found[1]), String(found[2])) for found in eachmatch(r"\"test\": \"(\w+)\(\)\", \"outcome\": \"([^\"]*)\"", tests)])
    blocked = sort([String(found[1]) for found in eachmatch(r"\"test\": \"(\w+)\(\)\", \"error_in\"", tests)])
    return (; errors = errors === nothing ? answer : errors[1], blocked_count = errors === nothing ? 0 : parse(Int, errors[2]), passed = match(r"\"passed\": (\d+)", tests)[1], problems, blocked)
end

"The blocked tests without an error of their own."
list_waiting(found) = filter(name -> !contains(found.errors, "\"slot\": \"$name()\""), found.blocked)

"The tests that do not pass in stock Julia, where a text with an error that the compiler finds can run too, or `nothing` when Julia refuses the text."
function list_failed_in_julia(state::RowState)
    text = write_state(state)
    program_module = try define_in_julia(text; is_interpreted = true) catch; return nothing end
    passes(name) = try Base.invokelatest(() -> getglobal(program_module, Symbol(name))()) === true catch; false end
    return filter(!passes, [String(name[1]) for name in eachmatch(r"^function (test_\w+)\(\)"m, text)])
end

"""
Compare after each of some random edits. An answer is `silent` when it has a blocked test and no error that says why, or no list of errors at all, and it is `short` when it counts fewer
blocked functions than the tests that wait for a method without an error. A test that runs passes when it passes in stock Julia. `blocked` counts the states with a blocked test, `waiting` those
where a blocked test has no error of its own, and `freed` the edits after which a blocked test runs again. `held` counts the states without a comparison.
"""
function compare_histories(random, count)
    known, different, silent, short, wrong, blocked, waiting, freed, held = Dict{RowState,Any}(), 0, 0, 0, 0, 0, 0, 0, 0
    state, before = draw_state(random, first(ITEM_NAMES)), String[]
    mktempdir() do folder
        for steps in Iterators.partition(1:count, STEPS_OF_A_SERVER)
            with_new_server(folder; seed = draw_server_seed(random)) do send
                first(steps) == 1 && send("branch", "empty", "main")
                answer = set_state(send, "main", state)
                for step in steps
                    now = read_branch(send, "main", last(answer))
                    fresh, failed = get!(known, state) do
                        branch = "new$(length(known))"
                        send("branch", branch, "empty")
                        (read_branch(send, branch, last(set_state(send, branch, state))), list_failed_in_julia(state))
                    end
                    is_silent = !startswith(now.errors, "[") || !isempty(now.blocked) && now.errors == "[]"
                    is_short = now.blocked_count < length(list_waiting(now))
                    is_wrong = failed !== nothing && !issetequal(setdiff(failed, now.blocked), first.(now.problems))
                    if now != fresh || is_silent || is_short || is_wrong
                        println("step $step, $state:\n$(write_state(state))\nthe branch: $now\na new branch: $fresh\nfailed in Julia: $failed\n")
                    end
                    different += now != fresh
                    silent += is_silent
                    short += is_short
                    wrong += is_wrong
                    blocked += !isempty(now.blocked)
                    waiting += !isempty(list_waiting(now))
                    freed += !isempty(setdiff(before, now.blocked))
                    before = now.blocked
                    state, answer = change_state(random, send, state, step)
                    while contains(last(send("show", "main")), r"\.items[₀-₉]")
                        # A merge can bring a use that holds the field of one struct. That is another text.
                        state, answer = change_state(random, send, state, step)
                        held += 1
                    end
                end
            end
        end
    end
    return (; steps = count, states = length(known), blocked, waiting, freed, held, different, faults = silent + short + wrong)
end
