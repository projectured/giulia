# The sets of restrictions that the assistant wrote for 50 methods of the compiler, and what the facts say about them: the probe of step 1 of the plan
# plan/pending/a-function-keeps-a-set-of-restrictions.md. It measures the assumption that an agent knows which set is enough for a method.
#
# The 50 methods are a sample of the 1,241 methods of the compiler program: `randperm(Xoshiro(20261222), 1241)[1:50]` over the methods in the order
# of the files of `src/CompilerInJulia.jl`, at the commit 6cd621e. The list below names them, so the sample does not depend on the generator.
#
# The assistant wrote each set from the comment above the method, its name and its arguments, without its body and without a fact, and committed the
# sets before the comparison. It used one rule for `reads_only`: a name without `!` changes no argument, as the naming rules say.
#
# The probe checks the source of this checkout with the compiler of the project that runs it, so a checkout of a branch with the fact `ends` gives
# this fact too. It prints for each method the words of its set that are no yes, each with the way to its last cause; the words that the set does
# not have and that are a yes; and the values of each fact for all methods. No fact `exact_types` exists yet: the probe looks for each form
# of the language that makes a value of an open type, and a program without one keeps `exact_types` in each method.
#
# Then it says how many methods would be known to end when the compiler accepted each `while`, each `for` or each cycle of calls, and it asks for the
# facts of a small method that writes only to a value of its own, which holds an argument.
#
#   julia --project=<checkout> probe/sets-of-50-methods.jl
using Giulia
const C = Giulia.CompilerInJulia

const N, E, X, R = "no_outside_effect", "ends", "exact_types", "reads_only"

"The file, the slot and the set of each method."
const SETS = [
    ("WholeText", "is_covered(WholeEdit, Int)",                              [N, E, X, R]),
    ("Checker",   "check_result!(FunctionChecker, Node)",                    [N, E, X]),
    ("Question",  "make_program()",                                          [N, E, X, R]),
    ("CFunction", "is_c_slot(TextTable, Int)",                               [N, E, X, R]),
    ("Subtype",   "remove_type(Program, Int, Int)",                          [N, E, X, R]),
    ("LlvmText",  "write_request_code(FunctionChecker, RequestLayout)",      [N, E, X, R]),
    ("Selection", "make_selected_name(TextTable, Int, Vector{Int})",         [N, E, X, R]),
    ("Summary",   "compute_fact(Program, Int, Int)",                         [N, E, X, R]),
    ("Query",     "add_lines_with!(FoundTexts, Int, String, String)",        [N, E, X]),
    ("Layout",    "read_name_field!(TextReader, Program)",                   [N, E, X]),
    ("Checker",   "leave_scope!(FunctionChecker, Int)",                      [N, E, X]),
    ("NoStore",   "has_answer_text(Program, Int)",                           [N, E, X, R]),
    ("LlvmText",  "write_range_loop!(LlvmWriter, Node)",                     [N, E, X]),
    ("Token",     "is_name_start(Int)",                                      [N, E, X, R]),
    ("Reader",    "read_notes!(Reading, Vector{Token})",                     [N, E, X]),
    ("Keyword",   "find_made_method(Program, Int)",                          [N, E, X, R]),
    ("Printer",   "end_line!(Printer)",                                      [N, E, X]),
    ("LlvmText",  "use_helper!(LlvmWriter, Int)",                            [N, E, X]),
    ("LlvmText",  "get_type_number!(LlvmWriter, Int)",                       [N, E, X]),
    ("Token",     "skip_quoted!(Lexer)",                                     [N, E, X]),
    ("Checker",   "add_winner_warning!(FunctionChecker, Node, Int, String)", [N, E, X]),
    ("NoStore",   "find_input(Program, Int, Int)",                           [N, E, X, R]),
    ("Reader",    "check_variable_name!(Reading, Int, Int)",                 [N, E, X]),
    ("Checker",   "find_new_type!(FunctionChecker, Node)",                   [N, E, X]),
    ("Node",      "is_endless(Node)",                                        [N, E, X, R]),
    ("Summary",   "read_fact_run_change(String)",                            [N, E, X, R]),
    ("Parser",    "get_letter_size(String, Int, Int)",                       [N, E, X, R]),
    ("Summary",   "add_value_bits!(FactSolution, Int, Int)",                 [N, E, X]),
    ("Checker",   "add_scope_name!(FunctionChecker, Int, Int)",              [N, E, X]),
    ("Question",  "compute_answer!(Program, Int)",                           [N, E, X]),
    ("CodeText",  "add_caller!(ModuleWriter, Int)",                          [N, E, X]),
    ("SavedText", "print_group(BoundProgram, Int, Vector{Int}, Bool)",       [N, E, X, R]),
    ("Keyword",   "get_body_slot(TextTable, Int, Vector{Node})",             [N, E, X, R]),
    ("Text",      "append_text!(Vector{UInt8}, String)",                     [N, E, X]),
    ("Parser",    "is_block_start(Parser)",                                  [N, E, X, R]),
    ("Type",      "is_basic_type(Int)",                                      [N, E, X, R]),
    ("Edit",      "has_short_number(String)",                                [N, E, X, R]),
    ("Thing",     "name_new_thing!(BoundProgram, Int, Int)",                 [N, E, X]),
    ("CFunction", "check_c_argument!(FunctionChecker, Node, Int)",           [N, E, X]),
    ("Parser",    "parse_prefix!(Parser)",                                   [N, E, X]),
    ("CFunction", "write_c_function(Program, Int)",                          [N, E, X, R]),
    ("TextTable", "make_text_table()",                                       [N, E, X, R]),
    ("LlvmText",  "write_writes_end!(LlvmWriter)",                           [N, E, X]),
    ("Parser",    "read_quoted_text!(String, Int, Int, Vector{UInt8})",      [N, E, X]),
    ("Printer",   "print_call!(Printer, Node, Int)",                         [N, E, X]),
    ("Parser",    "is_block_end(Token)",                                     [N, E, X, R]),
    ("Question",  "get_question!(Program, Int, Int)",                        [N, E, X]),
    ("LlvmText",  "has_data(FunctionChecker, Int)",                          [N, E, X, R]),
    ("Reader",    "check_loop!(PathReader, Node, Vector{Bool})",             [N, E, X]),
    ("Summary",   "has_outside_effect(Summary)",                             [N, E, X, R]),
]

const SOURCE_FOLDER = joinpath(dirname(@__DIR__), "compiler")

"The source of the compiler in this checkout, in the order of its list of files."
function read_source()
    text = read(joinpath(dirname(@__DIR__), "src", "CompilerInJulia.jl"), String)
    list = text[findfirst("const FILES = [", text)[1]:end]
    files = [name[1] for name in eachmatch(r"\"(\w+)\"", list[1:findfirst(']', list)])]
    return join((read(joinpath(SOURCE_FOLDER, file * ".gl"), String) for file in files), "\n")
end

const FACTS = isdefined(C, :ASK_ENDS) ? [N => C.FACT_NO_OUTSIDE_EFFECT, R => C.FACT_READS_ONLY, E => C.FACT_ENDS] :
                                        [N => C.FACT_NO_OUTSIDE_EFFECT, R => C.FACT_READS_ONLY]
const VALUE_NAMES = Dict(C.FACT_YES => "yes", C.FACT_NO => "no", C.FACT_UNKNOWN => "unknown", C.FACT_DECLARED_YES => "declared yes", C.FACT_DECLARED_NO => "declared no")
const STEP_NAMES = Dict(getfield(C, name) => lowercase(String(name)[6:end]) for name in names(C; all = true) if startswith(String(name), "STEP_"))

function make_program(source)
    program = C.make_program()
    reading = C.read_definitions(source, program.names)
    isempty(reading.error_lines) || error("the source has errors")
    slots = String[]
    for (index, definition) in enumerate(reading.definitions)
        C.set_definition!(program, definition.slot, C.get_read_definition_text(reading, index))
        push!(slots, C.get_text(program.names, definition.slot))
    end
    C.update_program!(program)
    return program, unique(slots)
end

function find_summary(program, slot)
    number = C.get_number!(program.names, slot)
    C.find_answer!(program, C.get_question!(program, C.ASK_SUMMARY, number))
    return C.read_summary(C.ask(program, C.ASK_SUMMARY, number))
end

"The way from a method to the last cause of a value of a fact: the called methods, and the step at the end."
function find_way(program, slot, fact)
    way = String[]
    value = find_summary(program, slot).values[fact]
    while true
        summary = find_summary(program, slot)
        cause = C.find_cause_step(program, C.get_number!(program.names, slot), summary.causes[fact])
        name = cause.name == 0 ? "" : C.get_text(program.names, cause.name)
        is_call = STEP_NAMES[max(cause.kind, 1)] in ("call", "side_call") && cause.kind != 0
        if !is_call || name in way || find_summary(program, name).values[fact] != value
            return push!(way, cause.kind == 0 ? "no step" : is_call ? "$name, in a cycle of calls" : strip("$(STEP_NAMES[cause.kind]) $name"))
        end
        push!(way, name)
        slot = name
    end
end

"The forms of the language in a tree of Julia that make a value of an open type."
function count_open_forms!(counts, tree)
    if tree isa Symbol
        tree in (:Any, :Union, :isa, :hasmethod, :typeof, :DataType, :nothing) && (counts[tree] = get(counts, tree, 0) + 1)
    elseif tree isa Expr
        tree.head == :abstract && (counts[:abstract] = get(counts, :abstract, 0) + 1)
        if tree.head == :function && tree.args[1] isa Expr
            head = tree.args[1].head == :(::) ? tree.args[1].args[1] : tree.args[1]
            untyped = count(argument -> argument isa Symbol, head.args[2:end])
            untyped > 0 && (counts[:untyped_argument] = get(counts, :untyped_argument, 0) + untyped)
        end
        foreach(argument -> count_open_forms!(counts, argument), tree.args)
    end
    return counts
end

"The local facts of each method, with the place of each called method in the list, and the called methods."
function read_calls(program, methods)
    place_of = Dict(name => index for (index, name) in enumerate(methods))
    all_facts, calls = Any[], Vector{Vector{Int}}()
    for name in methods
        number = C.get_number!(program.names, name)
        C.find_answer!(program, C.get_question!(program, C.ASK_LOCAL_FACTS, number))
        facts = C.read_local_facts(program, C.ask(program, C.ASK_LOCAL_FACTS, number))
        called = Int[]
        for step in eachindex(facts.kinds)
            C.is_call_step(facts.kinds[step]) || continue
            facts.places[step] = place_of[C.get_text(program.names, facts.slots[step])]
            push!(called, facts.places[step])
        end
        push!(all_facts, facts)
        push!(calls, unique(called))
    end
    return all_facts, calls
end

"Whether each method is known to end, when the compiler accepts some of the three obstacles: a `while`, a `for` that can change its array, a cycle of calls."
function find_ending(own_while, own_for, calls; accepted)
    count = length(calls)
    is_known = [(:while in accepted || !own_while[method]) && (:for in accepted || !own_for[method]) for method in 1:count]
    # With each cycle accepted, a method ends unless it reaches an obstacle. Without it, a method ends only when all its called methods do.
    if :cycle in accepted
        is_changed = true
        while is_changed
            is_changed = false
            for method in 1:count
                if is_known[method] && !all(is_known[calls[method]])
                    is_known[method] = false
                    is_changed = true
                end
            end
        end
        return is_known
    end
    ends = falses(count)
    is_changed = true
    while is_changed
        is_changed = false
        for method in 1:count
            if !ends[method] && is_known[method] && all(ends[calls[method]])
                ends[method] = true
                is_changed = true
            end
        end
    end
    return ends
end

function count_ending(program, methods)
    all_facts, calls = read_calls(program, methods)
    summaries = [find_summary(program, slot) for slot in methods]
    own_while, own_for = falses(length(methods)), falses(length(methods))
    for (method, facts) in enumerate(all_facts)
        solution = C.make_fact_solution(facts)
        C.solve_local_facts!(solution, facts, summaries)
        for step in eachindex(facts.kinds)
            facts.kinds[step] == C.STEP_WHILE && (own_while[method] = true)
            facts.kinds[step] == C.STEP_FOR && C.is_end_unknown(solution, facts, summaries, step) && (own_for[method] = true)
        end
    end
    sample = [findfirst(==(slot), methods) for (_, slot, _) in SETS]
    known = [summary.values[C.FACT_ENDS] == C.FACT_YES for summary in summaries]
    println("methods with a `while` of their own: $(count(own_while)), with a `for` that can change its array: $(count(own_for))")
    for accepted in ((), (:while,), (:for,), (:cycle,), (:while, :for), (:while, :cycle), (:for, :cycle), (:while, :for, :cycle))
        ends = find_ending(own_while, own_for, calls; accepted)
        accepted == () && (ends == known || error("the count differs from the fact of the compiler"))
        println("  known to end with ", rpad(isempty(accepted) ? "nothing accepted" : join(accepted, ", "), 18), " all methods: ", count(ends), ", the sample: ", count(ends[sample]))
    end
end

const SMALL_SOURCE = """
mutable struct Names
    texts::Vector{String}
end
mutable struct Printer
    names::Names
    bytes::Vector{Int}
end
function count_bytes(names::Names)
    printer = Printer(names, Int[])
    push!(printer.bytes, 1)
    return length(printer.bytes)
end
function count_own_bytes(names::Names)
    bytes = Int[]
    push!(bytes, 1)
    return length(bytes)
end
"""

function main()
    count_open_forms!(Dict{Symbol,Int}(), Meta.parseall("abstract type A end\nfunction f(a, b::Any)\n    return a isa Int\nend")) ==
        Dict(:abstract => 1, :untyped_argument => 1, :Any => 1, :isa => 1) || error("the search for the forms of an open type misses one")
    small, small_slots = make_program(SMALL_SOURCE)
    for slot in filter(slot -> endswith(slot, ')'), small_slots)
        println("$slot: reads_only is $(VALUE_NAMES[find_summary(small, slot).values[C.FACT_READS_ONLY]])")
    end
    source = read_source()
    program, slots = make_program(source)
    println("the forms of an open type in the source: ", count_open_forms!(Dict{Symbol,Int}(), Meta.parseall(source)))
    methods = filter(slot -> endswith(slot, ')'), slots)
    println("all methods: ", length(methods))
    for (word, fact) in FACTS, has_mark in (false, true)
        chosen = filter(slot -> occursin("!(", slot) == has_mark, methods)
        values = [VALUE_NAMES[find_summary(program, slot).values[fact]] for slot in chosen]
        println("  ", rpad(word, 18), has_mark ? "with `!`     " : "without `!`  ", join(("$name $(count(==(name), values))" for name in sort(unique(values))), ", "))
    end
    for (place, (file, slot, set)) in enumerate(SETS)
        slot in methods || error("no method $slot")
        summary = find_summary(program, slot)
        for (word, fact) in FACTS
            value = VALUE_NAMES[summary.values[fact]]
            if word in set && value != "yes"
                println("[$place] $file $slot: $word is $value: ", join(find_way(program, slot, fact), " > "))
            elseif !(word in set) && value == "yes"
                println("[$place] $file $slot: $word is not in the set, and it is a yes")
            end
        end
    end
    isdefined(C, :ASK_ENDS) && count_ending(program, methods)
end

main()
