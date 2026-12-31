# The errors that an edit from inside of a program brings: the rule of `parser/EditErrors.gl` beside the one with two walks over the whole program.

load_helpers("ProgramEditUse")

"A program with both rules. An edit for which they find other errors ends with a fault."
const COMPARED_RULES = """
    function compare_new_errors(store::Store, bound::BoundProgram, before::KnownErrors)::Vector{Fault}
        faults = list_new_errors(store, bound, before)
        slots = Int[]
        for fault in faults
            push!(slots, fault.slot)
        end
        errors = list_error_definitions(bound)
        broken = Int[]
        divide_definitions!(broken, Int[], errors, list_error_definitions(open_program(store, before.program)))
        if slots != broken
            error(combine_texts(["the short rule finds ", show_slots(bound, slots), ", and the walk over the program finds ", show_slots(bound, broken)]))
        end
        return faults
    end

    function show_slots(bound::BoundProgram, slots::Vector{Int})
        names = String[]
        for slot in slots
            push!(names, show_name(bound, slot))
        end
        return combine_texts(["[", join_texts(names, ", "), "]"])
    end
    """

"The same, and each edit without a difference writes a line `RULES <new errors> <errors from before that got a need> <errors>` into the error output."
const COUNTED_RULES = replace(COMPARED_RULES, "        return faults\n" => """
        needed = 0
        for slot in broken
            for fault in before.faults
                if fault.slot == slot
                    needed = needed + 1
                end
            end
        end
        println(stderr, "RULES ", length(broken), " ", needed, " ", length(errors.slots))
        return faults
""")

"Let the compiler in a program use the function that has both rules."
function use_both_rules(sources)
    call = "faults = list_new_errors(store, bound, before)"
    count(call, sources) == 1 || error("the check of an edit has another text")
    return replace(sources, call => "faults = compare_new_errors(store, bound, before)")
end

build_program_with_both_rules(folder, path; rules = COMPARED_RULES, change_sources = use_both_rules) =
    build_from_prepared_store(folder, path; program = PREPARED_EDITING_PROGRAM * "\n" * rules, change_sources)

"""
Definitions with their variants. The slot `spread Frame1(Tuple)` has the error `Frame1() needs the keyword wide` while the constructor needs the keyword. The program needs the slot only while a definition
has the type as a value and another one calls a type that only the run knows. So an edit of any other definition can give or take the need.
"""
const VARIANTS = [
    ["function Frame$index(; wide::Int$default)\n    return Frame$index(wide, wide)\nend" for default in ("", " = 1")] for index in 1:3] |> frames -> vcat(frames, [
    ["function get_type$index()\n    return $value\nend" for value in ("0", "Frame$index", "Any[Frame1, Frame$index]", "typeof(Frame$index(1, 2))", "make_values()[1]")] for index in 1:3], [
    ["function call_value(value::Any, list::Any)\n    return $value\nend" for value in ("0", "value(list...)", "value(1, 2)", "value(; wide = 1)")],
    ["function pass_value(list::Any)\n    return $value\nend" for value in ("0", "call_value(get_type1(), list)", "get_type2()(list...)", "wrap(get_type3())(list...)")],
    ["function make_values()\n    return $value\nend" for value in ("Any[1]", "Any[draw, Frame2]", "Any[value -> Frame3]", "Any[1, draw]")],
    ["function draw(; scale::Int$default)\n    return scale\nend" for default in ("", " = 2")],
    ["function draw(values::Shape...)\n    return $value\nend" for value in ("0", "Frame1")],
    ["function draw_all(list::Any)\n    return $value\nend" for value in ("0", "draw(list...)", "call_value(draw, list)")],
    ["function wrap(value::T) where T\n    return $value\nend" for value in ("value", "T", "typeof(value)")],
    ["function area(frame::Frame1)\n    return $value\nend" for value in ("frame.wide", "Frame2", "draw", "frame.high + 1")],
    ["function area(frame::Frame2)\n    return $value\nend" for value in ("frame.wide", "Frame3", "frame.high + 1")],
    ["function area(; scale::Int$default)\n    return scale\nend" for default in ("", " = 3")],
    ["function area(values::Shape...)\n    return $value\nend" for value in ("0", "Frame3")],
    ["function measure(value::Any, list::Any)\n    return $value\nend" for value in ("0", "area(value)", "area(list...)", "area(value)(list...)", "value.big")],
    ["function Base.getproperty(frame::Frame1, name::Symbol)\n    return $value\nend" for value in ("getfield(frame, name)", "name == :big ? draw(; scale = 1) : getfield(frame, name)", "name == :big ? draw(frame) : getfield(frame, name)")],
    ["const FRAME_TYPES = $value" for value in ("[1]", "Any[Frame1, Frame3]", "Any[get_type2()]")]])

const FRAMES = "abstract type Shape end\n\n" * join(("""
    struct Frame$index <: Shape
        wide::Int
        high::Int
    end

    function Frame$index(values::Shape...)
        return Frame$index(1, 2)
    end""" for index in 1:3), "\n\n")

"The definitions of the branch before the edits of `FIXED_EDITS`. The slot `spread Frame1(Tuple)` has an error there."
const FIXED_DEFINITIONS = FRAMES * "\n\n" * """
    function Frame1(; wide::Int)
        return Frame1(wide, wide)
    end
    function get_type1()
        return Frame1
    end
    function call_value(value::Any, list::Any)
        return value(list...)
    end
    function sum_area(list::Any)
        return get_area(list...)
    end
    function get_area(values::Shape...)
        return 1
    end"""

"Edits with their outcomes. An edit takes the last need of an error away, another one brings it back, and a new method of `get_area` gives `sum_area`, which does not change, its first call of a code with an error."
const FIXED_EDITS = ["function get_other()\n    return 1\nend" => "version",
                     "function get_type1()\n    return 0\nend" => "version",
                     "function get_type1()\n    return Frame1\nend" => "refused",
                     "function get_type1()\n    return 1\nend" => "version",
                     "function get_area(; scale::Int)\n    return scale\nend" => "refused",
                     "function get_area(; scale::Int = 1)\n    return scale\nend" => "version",
                     "function get_area(frame::Frame3)\n    return Frame1\nend" => "refused",
                     "function get_area(frame::Frame3)\n    return 1\nend" => "version"]

"""
Give the branch `name` of a program that edits itself some definitions, also with errors. An edit of the program can not have an error, and it can not take a branch that exists. So its first edit makes
the branch, and another branch brings the definitions with a merge.
"""
function start_shared_branch(send, editing, name, definitions; base)
    outcome = edit!(editing, "# branch $name\nfunction start_shared()\n    return 1\nend")
    outcome.kind == "version" || error("the first edit: ", outcome.text)
    run_commands(() -> send("branch", "$name-definitions", base), () -> send("set", "$name-definitions"; input = definitions, limit = 60),
                 () -> send("merge", "$name-definitions", name; limit = 60))
end

"Send a text to a program as an edit of the version that its branch has now, which can be that of another agent."
edit_newest!(send, editing, name, text) = edit!(editing, "# from $(find_branch_program(send, name))\n$text")

"The outcomes of `FIXED_EDITS`."
function run_fixed_edits(path, store; base = SERVER_BRANCH)
    return with_new_server(store) do send
        editing = start_editing(path; errors = devnull)
        start_shared_branch(send, editing, "fixed", FIXED_DEFINITIONS; base)
        outcomes = [text => edit_newest!(send, editing, "fixed", text).kind for (text, _) in FIXED_EDITS]
        stop_editing(editing) == 0 || error("the program ended with a fault")
        return outcomes
    end
end

"The name of a definition of the variants, for `giulia delete`."
function get_variant_slot(text)
    startswith(text, "const") && return "FRAME_TYPES"
    line = first(split(text, '\n'))
    return replace(chopprefix(line, "function "), r" = \d+" => "", r" where T$" => "", r"\w+(::|<:)" => "", r"(?<=\()\w+(?=::)" => "")
end

"""
Send random edits of the variants to a program that has both rules. Other agents change the same branch with `giulia set` and `giulia delete`, which take errors too, so the program often has errors that
it does not need. Return the counts: the versions, the refused edits, the edits that gave a need to an error from before, the edits of a program with an error, and the differences.
"""
function compare_error_rules(random, count, path, store; base = SERVER_BRANCH, show_fault = println)
    counts = Dict(name => 0 for name in ("versions", "refused", "needed", "with errors", "agents", "different"))
    lines = tempname()
    with_new_server(store) do send
        editing = start_editing(path; errors = lines)
        draw_text() = join((rand(random, variants) for variants in shuffle(random, VARIANTS)[1:rand(random, (1, 1, 1, 2, 3))]), "\n\n")
        start_shared_branch(send, editing, "shared", FRAMES * "\n\n" * join((rand(random, variants) for variants in VARIANTS), "\n\n"); base)
        for index in 1:count
            if rand(random) < 0.35
                if rand(random) < 0.3
                    send("delete", "shared", get_variant_slot(rand(random, rand(random, VARIANTS))))
                else
                    send("set", "shared"; input = draw_text(), limit = 60)
                end
                counts["agents"] += 1
            end
            text = draw_text()
            outcome = edit_newest!(send, editing, "shared", text)
            if outcome.kind == "fault"
                counts["different"] += 1
                show_fault("edit $index: ", first(outcome.text, 1500), " for\n", text)
                counts["different"] > 3 && break
            else
                counts[outcome.kind == "version" ? "versions" : "refused"] += 1
            end
        end
        stop_editing(editing) == 0 || (counts["different"] += 1; show_fault("the program ended with a fault"))
    end
    for line in eachline(lines)
        rule = match(r"^RULES (\d+) (\d+) (\d+)$", line)
        rule === nothing && (show_fault(line); continue)
        counts["needed"] += rule[2] != "0"
        counts["with errors"] += rule[3] != "0"
    end
    rm(lines)
    return counts
end
