# The conditions that the assistant wrote for 50 methods of the compiler: count 2 of step 1 of the plan
# plan/pending/a-method-says-what-it-requires-and-provides.md. The file also writes the copy of the source with these conditions as `if` and
# `error`, for count 3.
#
# The 50 methods are a sample of the 772 methods of the compiler program: `randperm(Xoshiro(20261219), 772)[1:50]` over the methods in
# the order of the files of `src/CompilerInJulia.jl`. The list below names them, so the sample does not depend on the generator.
#
# Each condition has a class:
#   said      the plan can say it: an expression that gives a `Bool` and reads the arguments, the result and the things of the program
#   before    it needs the value of an argument before the call, which the plan does not have
#   none      the method gets no condition: what it does is clear from its name and its types
# A condition of the class `said` passes a rule in a program when each function that it calls only reads by this rule there. A condition
# can call a helper of its own; the helper is a function more of the program, and the rule checks it too.
#
# A provides calls the result `result`.
#
# Run: julia --startup-file=no probe/conditions-of-50-methods.jl
#      julia --startup-file=no probe/conditions-of-50-methods.jl --write <folder>
#      julia --startup-file=no probe/conditions-of-50-methods.jl --source
# The second form writes the files of the compiler with the checks into `<folder>/compiler`. It writes each condition of the class `said`
# that rule 2 passes in the compiler program: a `requires` after the signature, and a `provides` before each `return` and before the end of
# a function that gives no value. The third form writes each condition of the class `said` that the compiler accepts into the source of this
# checkout, as a `requires` or a `provides` of its method: step 6 of the plan.
include("count-reading-functions.jl")

struct Condition
    place::String                 # the file and the line of the method
    method::String
    kind::Symbol                  # `:requires`, `:provides`, or `:none`
    text::String                  # the condition, or what it says when its class is not `said`
    class::Symbol
    level::Int
end

requires(place, method, text; level = 1) = Condition(place, method, :requires, text, :said, level)
provides(place, method, text; level = 2) = Condition(place, method, :provides, text, :said, level)
before(place, method, text) = Condition(place, method, :provides, text, :before, 2)
nothing_to_say(place, method) = Condition(place, method, :none, "", :none, 0)

const NAME_RANGE = "name >= 1 && name <= length(program.names.texts)"

const CONDITIONS = [
    requires("Text.gl:16", "is_byte_in", "byte >= -1 && byte <= 255"),
    provides("Text.gl:54", "make_text", "ncodeunits(result) == length(bytes)"),
    requires("Token.gl:300", "skip_quoted!", "peek(lexer, 0) == 34 || peek(lexer, 0) == 96"),
    provides("Token.gl:300", "skip_quoted!", "lexer.place >= 1 && lexer.place <= ncodeunits(lexer.text) + 1"),
    before("Token.gl:300", "skip_quoted!", "the place of the lexer is after the place before the call"),
    nothing_to_say("Node.gl:66", "has_break"),
    requires("Note.gl:152", "take_comments!", "stop >= 1"),
    provides("Note.gl:152", "take_comments!", "ncodeunits(result) == 0 || get_byte(result, ncodeunits(result)) != 10"),
    provides("Note.gl:152", "take_comments!", "reader.next >= 1 && reader.next <= length(reader.comments) + 1"),
    before("Note.gl:152", "take_comments!", "`reader.next` is not smaller than before the call"),
    provides("Parser.gl:356", "parse_expression!", "parser.place >= 1 && parser.place <= length(parser.tokens)"),
    before("Parser.gl:356", "parse_expression!", "the parser took at least one token, or it has a fault"),
    requires("Parser.gl:943", "find_escaped_byte", "letter >= 0 && letter <= 255"),
    provides("Parser.gl:943", "find_escaped_byte", "result >= 0 && result <= 127"),
    requires("Reader.gl:236", "check_definition!", "node.name >= 1 && node.name <= length(reading.names.texts)"),
    before("Reader.gl:236", "check_definition!", "the reading has no fewer errors than before the call"),
    requires("Reader.gl:260", "check_name!", "name >= 1 && name <= length(reading.names.texts)"),
    requires("Reader.gl:260", "check_name!", "line >= 0"),
    before("Reader.gl:260", "check_name!", "the reading has at most one error more than before the call"),
    requires("Reader.gl:612", "check_c_call!", "node.kind == NODE_C_CALL"),
    requires("Reader.gl:612", "check_c_call!", "length(node.children) >= 3"),
    provides("Printer.gl:81", "end_line!", "printer.line_start == length(printer.bytes)"),
    provides("Printer.gl:81", "end_line!", "printer.bytes[length(printer.bytes)] == UInt8(10)"),
    before("Printer.gl:81", "end_line!", "the printer has one byte more than before the call"),
    requires("Printer.gl:99", "remove_bytes!", "count >= 0"),
    provides("Printer.gl:99", "remove_bytes!", "length(printer.bytes) <= count"),
    requires("Printer.gl:455", "print_c_call!", "node.kind == NODE_C_CALL"),
    requires("Printer.gl:455", "print_c_call!", "rest >= 0"),
    requires("Printer.gl:455", "print_c_call!", "length(node.children) >= 1"),
    requires("Question.gl:429", "compute_name_role", NAME_RANGE),
    provides("Question.gl:429", "compute_name_role", "result == \"\" || result == ROLE_TEST || result == ROLE_OTHER"),
    requires("Question.gl:445", "describe_missing_thing", NAME_RANGE),
    requires("Question.gl:445", "describe_missing_thing", "role != \"\""),
    provides("Question.gl:445", "describe_missing_thing", "ncodeunits(result) > 0"),
    provides("Question.gl:520", "answer_waiting!", "length(program.waiting) == 0"),
    requires("Question.gl:527", "find_marked_parts!", "length(program.part_marks) <= length(program.part_names)"),
    provides("Question.gl:527", "find_marked_parts!", "result >= 1 && result <= length(program.names.texts)"),
    requires("Question.gl:539", "compute_text", "kind >= 1 && kind <= KIND_COUNT"),
    requires("Question.gl:539", "compute_text", NAME_RANGE),
    requires("Layout.gl:209", "ask_layout", NAME_RANGE),
    requires("Layout.gl:209", "ask_layout", "ask_tree(program, name).kind == NODE_STRUCT || ask_tree(program, name).kind == NODE_MUTABLE_STRUCT"; level = 2),
    requires("Layout.gl:230", "ask_llvm_type", "type >= 1 && type <= length(program.names.texts)"),
    provides("Layout.gl:230", "ask_llvm_type", "ncodeunits(result) > 0"),
    requires("Checker.gl:82", "compute_function", "slot >= 1 && slot <= length(program.names.texts)"),
    provides("Checker.gl:82", "compute_function", "result != \"\" || program.needed != 0 || ask_tree(program, slot).kind != NODE_FUNCTION"),
    requires("Checker.gl:372", "check_new_value!", "type >= 0 && found >= 0"),
    requires("Checker.gl:372", "check_new_value!", "length(node.children) >= 2"),
    requires("Checker.gl:528", "describe_operator", "node.name >= 1 && node.name <= length(checker.program.names.texts)"),
    provides("Checker.gl:528", "describe_operator", "ncodeunits(result) >= 3"),
    requires("LlvmHelper.gl:74", "get_needed_helpers", "helper >= 1 && helper <= HELPER_COUNT"),
    provides("LlvmHelper.gl:74", "get_needed_helpers", "!has_number(result, helper)"),
    requires("LlvmText.gl:163", "set_request_flag!", "variable >= 1"),
    before("LlvmText.gl:163", "set_request_flag!", "the writer has one line more for each result that is the variable"),
    requires("LlvmText.gl:261", "append_arguments!", "has_no_empty_text(types)"),
    before("LlvmText.gl:261", "append_arguments!", "the bytes end with the old bytes and the text of each argument"),
    requires("LlvmText.gl:650", "write_call!", "node.target >= 0"),
    provides("LlvmText.gl:650", "write_call!", "ncodeunits(result) > 0"),
    requires("LlvmOperation.gl:344", "write_codeunit!", "length(node.children) == 2"),
    provides("LlvmOperation.gl:344", "write_codeunit!", "starts_with(result, \"%\")"),
    requires("CFunction.gl:6", "get_c_slot!", "name >= 1 && name <= length(names.texts)"),
    requires("CFunction.gl:6", "get_c_slot!", "library >= 1 && library <= length(names.texts)"),
    provides("CFunction.gl:6", "get_c_slot!", "starts_with(get_text(names, result), C_SLOT_START)"),
    requires("CFunction.gl:38", "write_c_function", "starts_with(get_text(program.names, slot), C_SLOT_START)"),
    requires("Description.gl:24", "get_slot_type", "starts_with(get_text(names, slot), TYPE_SLOT_START)"),
    provides("Description.gl:24", "get_slot_type", "result >= 1 && result <= length(names.texts)"),
    requires("Description.gl:72", "is_pointer_type", "type >= 1 && type <= length(program.names.texts)"),
    requires("CodeText.gl:65", "finish_module!", "length(writer.callers) == length(writer.slots)"),
    provides("CodeText.gl:65", "finish_module!", "result != \"\" || writer.program.needed != 0"),
    before("CodeText.gl:158", "add_helpers!", "the bytes end with the old bytes and the text of each helper"),
    requires("Thing.gl:333", "remove_links!", "index >= 1 && index <= length(bound.things)"),
    provides("Thing.gl:333", "remove_links!", "length(load_thing!(bound, index).uses) == 0 && load_thing!(bound, index).slot == 0"),
    requires("Thing.gl:381", "add_links!", "index >= 1 && index <= length(bound.things)"),
    provides("Thing.gl:381", "add_links!", "definition.tree.kind == NODE_FUNCTION_NAME || load_thing!(bound, index).slot != 0"),
    provides("NoStore.gl:42", "copy_marks", "length(result) == length(program.part_marks)"),
    nothing_to_say("NoStore.gl:125", "load_open_field_users!"),
    nothing_to_say("Binder.gl:46", "set_text!"),
    requires("Binder.gl:125", "set_definitions!", "has_thing_for_each_definition(edits)"),
    requires("Binder.gl:154", "refuse_shared_name!", "length(things) >= 2"),
    provides("Binder.gl:154", "refuse_shared_name!", "bound.fault != \"\""),
    provides("Binder.gl:161", "list_exact_names", "length(result) == length(things)"),
    provides("Binder.gl:161", "list_exact_names", "is_sorted_texts(result)"),
    provides("Binder.gl:304", "describe_thing_kind", "result != \"\""),
    requires("Binder.gl:457", "change_uses!", "from != to"),
    requires("Binder.gl:457", "change_uses!", "to >= 1 && to <= length(bound.program.names.texts)"),
    provides("Binder.gl:457", "change_uses!", "!has_use_of(bound, index, from, is_field)"),
    requires("Edit.gl:5", "find_byte", "byte >= 0 && byte <= 255"),
    provides("Edit.gl:5", "find_byte", "result >= 0 && result <= ncodeunits(text)"),
    provides("Edit.gl:5", "find_byte", "result == 0 || get_byte(text, result) == byte"),
    requires("Edit.gl:155", "find_meant_thing!", "reference != \"\""),
    provides("Edit.gl:155", "find_meant_thing!", "result != 0 || bound.fault != \"\""),
    provides("Edit.gl:413", "sort_things", "length(result) == length(things)"),
    provides("Edit.gl:413", "sort_things", "has_each_number(result, things)"),
    provides("Edit.gl:413", "sort_things", "is_sorted_things(bound, result)"),
    nothing_to_say("Load.gl:398", "read_group_comment"),
    requires("Load.gl:407", "remove_group_number", "ncodeunits(name) >= 4 && get_text_part(name, ncodeunits(name) - 2, ncodeunits(name)) == \".gl\""),
    provides("Load.gl:407", "remove_group_number", "ncodeunits(result) >= 4 && get_text_part(result, ncodeunits(result) - 2, ncodeunits(result)) == \".gl\""),
    requires("Merge.gl:48", "merge_things!", "base_count >= 0"),
    provides("Merge.gl:48", "merge_things!", "length(result) == 0 || bound.fault == \"\""),
]

# The conditions that were wrong when the assistant first wrote them. The precompile of the copy runs the compiler in Julia over its own
# source, and the tests of the copy run the other methods, so each of these stopped a run.
const CORRECTED = [
    ("Text.gl:16", "is_byte_in", "byte >= 0 && byte <= 255", "`peek` gives -1 at the end of the text, and `read_number!` passes it on"),
    ("Binder.gl:46", "set_text!", "group_name == \"\" || is_group_name(group_name)",
     "the method refuses a wrong name of a group with a message, so the name is an input and no condition; the condition stops the run instead"),
    ("Load.gl:407", "remove_group_number", "is_group_name(name), and is_group_name(result)",
     "a name of a load has a short number, as `motion₁.gl`, and `is_group_name` refuses its bytes; the method needs only the ending `.gl`"),
]

# The helpers that some conditions call. Each one goes to the end of its file.
const HELPERS = [
    "LlvmText.gl" => """
        # Whether each text of a list has a byte.
        function has_no_empty_text(texts::Vector{String})
            for text in texts
                if text == ""
                    return false
                end
            end
            return true
        end
        """,
    "Binder.gl" => """
        # Whether each edit has a thing for each of its definitions.
        function has_thing_for_each_definition(edits::Vector{TextEdit})
            for edit in edits
                if length(edit.things) < length(edit.reading.definitions)
                    return false
                end
            end
            return true
        end
        """,
    "Binder.gl" => """
        # Whether the texts of a list are in the order of `is_before`.
        function is_sorted_texts(texts::Vector{String})
            for index in 2:length(texts)
                if is_before(texts[index], texts[index - 1])
                    return false
                end
            end
            return true
        end
        """,
    "Binder.gl" => """
        # Whether the content of a thing uses a name: as a field, or as another name.
        function has_use_of(bound::BoundProgram, index::Int, name::Int, is_field::Bool)
            names = bound.program.names
            definition = read_content(bound, index)
            for use in collect_uses(names, definition.tree)
                if use.role != USE_OWNER && use.role != USE_MEMBER && (use.role == USE_FIELD) == is_field && get_used_name(names, use) == name
                    return true
                end
            end
            return false
        end
        """,
    "Edit.gl" => """
        # Whether a list has each number of another list, and no number more.
        function has_each_number(numbers::Vector{Int}, others::Vector{Int})
            if length(numbers) != length(others)
                return false
            end
            for number in others
                if !has_number(numbers, number)
                    return false
                end
            end
            return true
        end
        """,
    "Edit.gl" => """
        # Whether the things of a list are in the order of `is_placed_before`.
        function is_sorted_things(bound::BoundProgram, things::Vector{Int})
            for index in 2:length(things)
                if is_placed_before(bound, things[index], things[index - 1])
                    return false
                end
            end
            return true
        end
        """,
]

# ------------------------------------------------------------------------------------------------------------------ the rules

"The functions of the program that an expression calls, as name and count of arguments."
function find_calls(node, calls = Set{Tuple{Symbol,Int}}())
    node isa Expr || return calls
    node.head === :call && node.args[1] isa Symbol && push!(calls, (node.args[1], length(node.args) - 1))
    foreach(part -> find_calls(part, calls), node.args)
    return calls
end

"The methods of the helpers, as the reader of the probe reads a file."
function read_helpers()
    methods = Method[]
    for (file, text) in HELPERS
        node = Meta.parse(text)
        signature = node.args[1]
        arguments = signature.args[2:end]
        push!(methods, Method(signature.args[1], "compiler", file, 0, [a.args[1] for a in arguments], [a.args[2] for a in arguments], :Any, node.args[2]))
    end
    return methods
end

"For each condition, whether it passes rule 1, rule 2 and rule 2 with the kept reads, in the program."
function check_conditions(paths::Vector{String})
    methods, structs = read_methods(paths)
    append!(methods, read_helpers())
    rules = [isempty.(first(check_rule_1(methods; reads = Set{Symbol}()))),
             [isempty(s.writes) for s in check_rule_2(methods, structs; reads = Set{Symbol}())],
             [isempty(s.writes) for s in check_rule_2(methods, structs; reads = KEPT)]]
    function passes(rule, call)
        indices = [index for (index, method) in enumerate(methods) if (method.name, length(method.arguments)) == call]
        return all(index -> rule[index], indices)
    end
    return [condition.class === :said && all(call -> passes(rule, call), find_calls(Meta.parse(condition.text))) for condition in CONDITIONS, rule in rules]
end

function count_conditions()
    programs = read_program_paths()
    results = Dict(program => check_conditions(paths) for (program, paths) in programs)
    stated = filter(condition -> condition.kind !== :none, CONDITIONS)
    methods = unique(condition.place for condition in CONDITIONS)
    println(length(methods), " methods, ", count(place -> any(c -> c.place == place && c.kind !== :none, CONDITIONS), methods), " of them with a condition")
    println(length(stated), " conditions: ", count(c -> c.kind === :requires, stated), " requires, ", count(c -> c.kind === :provides, stated), " provides")
    for class in (:said, :before)
        chosen = filter(c -> c.class === class, stated)
        println("  ", rpad(class, 8), length(chosen), " (", round(Int, 100length(chosen) / length(stated)), " %): ",
                count(c -> c.kind === :requires, chosen), " requires, ", count(c -> c.kind === :provides, chosen), " provides")
    end
    println("conditions that the plan can say, for each rule, in each program; and in both, because the compiler program and the server program share these files:")
    is_stated = [condition.kind !== :none for condition in CONDITIONS]
    for (column, rule) in enumerate(["rule 1", "rule 2", "rule 2, kept"])
        compiler, server = results["compiler"][:, column], results["server"][:, column]
        both = compiler .& server
        cells = [string(count(passes .& is_stated), " (", round(Int, 100count(passes .& is_stated) / length(stated)), " %)") for passes in (compiler, server, both)]
        println("  ", rpad(rule, 14), "compiler ", rpad(cells[1], 11), "server ", rpad(cells[2], 11), "both ", cells[3])
    end
    println(length(CORRECTED), " conditions were wrong when the assistant first wrote them:")
    foreach(((place, method, text, reason),) -> println("  ", place, " ", method, ": ", text, ": ", reason), CORRECTED)
    println("the conditions of the class said that a rule refuses:")
    for (index, condition) in enumerate(CONDITIONS)
        condition.class === :said || continue
        refused = [string(rule, " in ", program) for (column, rule) in enumerate(["rule 1", "rule 2", "rule 2, kept"])
                   for program in ("compiler", "server") if !results[program][index, column]]
        isempty(refused) || println("  ", condition.place, " ", condition.method, ": ", condition.text, ": ", join(refused, ", "))
    end
    return results
end

# ------------------------------------------------------------------------------------------------------------------ the copy

"The place of the end of an expression that starts at `start` in `text`: the brackets are closed, and the line ends."
function find_expression_end(text::String, start::Int)
    depth, index, quoted = 0, start, false
    while index <= ncodeunits(text)
        byte = codeunit(text, index)
        if quoted
            byte == UInt8('\\') && (index += 1)
            byte == UInt8('"') && (quoted = false)
        elseif byte == UInt8('"')
            quoted = true
        elseif byte in (UInt8('('), UInt8('['), UInt8('{'))
            depth += 1
        elseif byte in (UInt8(')'), UInt8(']'), UInt8('}'))
            depth -= 1
        elseif byte == UInt8('\n') && depth == 0
            return prevind(text, index)
        end
        index += 1
    end
    return ncodeunits(text)
end

check_lines(indent, condition, method) = string(indent, "if !(", condition, ")\n", indent, "    error(\"a broken condition of ", method, "\")\n", indent, "end\n")

"The text of a method with its checks."
function add_checks(definition::String, method::String, requires::Vector{String}, provides::Vector{String}, has_value::Bool)
    signature_end = find_expression_end(definition, 1)
    body = definition[signature_end+2:end]
    checks = join(check_lines("    ", condition, method) for condition in requires)
    isempty(provides) && return string(definition[1:signature_end], "\n", checks, body)
    lines = String[]
    rest = body
    while true
        found = findfirst(r"^( *)return( |$)"m, rest)
        found === nothing && break
        indent = match(r"^( *)return"m, rest[found]).captures[1]
        expression_start = last(found) + (rest[last(found)] == ' ' ? 1 : 0)
        expression_end = find_expression_end(rest, expression_start)
        push!(lines, rest[1:first(found)-1])
        if has_value
            push!(lines, string(indent, "result = ", rest[expression_start:expression_end], "\n"))
            foreach(condition -> push!(lines, check_lines(indent, condition, method)), provides)
            push!(lines, string(indent, "return result"))
        else
            foreach(condition -> push!(lines, check_lines(indent, condition, method)), provides)
            push!(lines, string(indent, "return"))
        end
        rest = rest[nextind(rest, expression_end):end]
    end
    if !has_value                                                 # the end of the function
        @assert endswith(rest, "end")
        rest = string(rest[1:end-3], join(check_lines("    ", condition, method) for condition in provides), "end")
    end
    return string(definition[1:signature_end], "\n", checks, join(lines), rest)
end

function write_copy(folder::String, results)
    written = 0
    files = Dict{String,String}()
    for path in read_program_paths()[1][2]
        files[basename(path)] = read(path, String)
    end
    # A check adds lines, so the methods of a file change from the last one to the first one.
    places = sort(unique(condition.place for condition in CONDITIONS); by = place -> (split(place, ":")[1], -parse(Int, split(place, ":")[2])))
    for place in places
        file, line = split(place, ":")
        chosen = [index for (index, condition) in enumerate(CONDITIONS) if condition.place == place && results["compiler"][index, 2]]
        isempty(chosen) && continue
        lines = split(files[file], "\n")
        start = parse(Int, line)
        stop = findnext(==("end"), lines, start)
        definition = join(lines[start:stop], "\n")
        method = CONDITIONS[chosen[1]].method
        requires = [CONDITIONS[index].text for index in chosen if CONDITIONS[index].kind === :requires]
        provides = [CONDITIONS[index].text for index in chosen if CONDITIONS[index].kind === :provides]
        has_value = occursin(r"^ *return [^\n]"m, definition)
        checked = add_checks(definition, method, requires, provides, has_value)
        files[file] = join([lines[1:start-1]; checked; lines[stop+1:end]], "\n")
        written += length(chosen)
    end
    for (file, text) in HELPERS
        files[file] = string(files[file], "\n", text)
    end
    mkpath(joinpath(folder, "compiler"))
    foreach(((file, text),) -> write(joinpath(folder, "compiler", file), text), files)
    println("wrote ", written, " conditions and ", length(HELPERS), " helpers into ", joinpath(folder, "compiler"))
end

# ------------------------------------------------------------------------------------------------------------------ the source

# The commit of the source of step 1, whose lines the places of `CONDITIONS` count.
const STEP_1_SOURCE = "a180eb9"

"""
The text of a condition as the first line of a body: the level is there when it is not the default. A `provides` names the result `result`, when the
method gives a value.
"""
function write_condition_line(condition::Condition, has_value::Bool)
    default_level = condition.kind === :requires ? 1 : 2
    level = condition.level == default_level ? "" : ", $(condition.level)"
    condition.kind === :requires && return "    requires($(condition.text)$level)\n"
    has_value || return "    provides($(condition.text)$level)\n"
    return "    provides(result -> $(condition.text)$level)\n"
end

"""
Write each condition of the class `said` into the source of this checkout, as the first lines of the body of its method, and the helpers at the
end of their files. A method is the one whose first line is the line of its place in the source of step 1. Each condition of `LEFT_OUT` stays
out, because the compiler refuses it.
"""
function write_source_conditions()
    files = Dict(basename(path) => read(path, String) for path in read_program_paths()[1][2])
    written, helper_count = 0, 0
    for place in unique(condition.place for condition in CONDITIONS)
        chosen = [condition for condition in CONDITIONS
                  if condition.place == place && condition.class === :said && !((condition.method, condition.text) in LEFT_OUT)]
        isempty(chosen) && continue
        file, line = split(place, ":")
        old_lines = split(read(`git -C $ROOT show $STEP_1_SOURCE:compiler/$file`, String), "\n")
        first_line = old_lines[parse(Int, line)]
        lines = split(files[file], "\n")
        found = findall(==(first_line), lines)
        length(found) == 1 || error("the first line of $place is $(length(found)) times in the source: $first_line")
        text = join(lines[1:only(found)-1], "\n") * "\n"
        rest = join(lines[only(found):end], "\n")
        signature_end = find_expression_end(rest, 1)
        definition = rest[1:something(findfirst(r"^end$"m, rest), length(rest):length(rest)).stop]
        has_value = occursin(r"^ *return [^\n]"m, definition)
        conditions = join(write_condition_line(condition, has_value) for condition in sort(chosen; by = condition -> condition.kind !== :requires))
        files[file] = string(text, rest[1:signature_end], "\n", conditions, rest[signature_end+2:end])
        written += length(chosen)
    end
    # A helper goes into the source when a condition there calls it.
    texts = [condition.text for condition in CONDITIONS if condition.class === :said && !((condition.method, condition.text) in LEFT_OUT)]
    for (file, text) in HELPERS
        name = match(r"function (\w+)\(", text).captures[1]
        any(condition -> occursin("$name(", condition), texts) || continue
        files[file] = string(rstrip(files[file], '\n'), "\n\n", text)
        helper_count += 1
    end
    foreach(((file, text),) -> write(joinpath(ROOT, "compiler", file), text), files)
    println("wrote ", written, " conditions and ", helper_count, " helpers into ", joinpath(ROOT, "compiler"))
end

# The conditions of the class `said` that the compiler refuses, each with its method and its text.
const LEFT_OUT = [
    # The condition calls `ask_tree`, whose answer can ask the method again, and the compiler then needs a written result type.
    ("ask_layout", "ask_tree(program, name).kind == NODE_STRUCT || ask_tree(program, name).kind == NODE_MUTABLE_STRUCT"),
    ("compute_function", "result != \"\" || program.needed != 0 || ask_tree(program, slot).kind != NODE_FUNCTION"),
    # `has_use_of` can change `bound` in both programs.
    ("change_uses!", "!has_use_of(bound, index, from, is_field)"),
    # `load_thing!` reads the store in the server program, so it can change `bound` there.
    ("sort_things", "is_sorted_things(bound, result)"),
    ("remove_links!", "length(load_thing!(bound, index).uses) == 0 && load_thing!(bound, index).slot == 0"),
    ("add_links!", "definition.tree.kind == NODE_FUNCTION_NAME || load_thing!(bound, index).slot != 0"),
]

results = count_conditions()
index = findfirst(==("--write"), ARGS)
index === nothing || write_copy(ARGS[index+1], results)
"--source" in ARGS && write_source_conditions()
