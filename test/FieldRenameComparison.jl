# The random comparison of the lists in the answer to a new name of a field: a test that a new name breaks ran a definition that the answer lists.

load_helpers("InstanceUse", "LanguageRun", "NewServerUse", "RandomEdit", "ServerUse", "SystemComparison")

"Functions that find a field in a value of an open type, or by a name that is a value, with a test for each one. `W1` to `W3` and `take_named` are in the programs of the helper `SystemComparison`."
const FOUND_FIELD_PROGRAM = """
    function read_first(holder)
        return holder.x1
    end
    function has_second(holder)
        return hasfield(typeof(holder), :x2)
    end
    function get_type_name(holder)
        return fieldtype(typeof(holder), :x2) === Int
    end
    function is_second_defined(holder)
        return isdefined(holder, :x2)
    end
    function change_first!(holder)
        return setfield!(holder, :x1, W1(7))
    end
    function choose_field(is_first::Bool)
        if is_first
            return :x1
        end
        return :x2
    end
    function make_field_name()
        return "x2"
    end
    function find_or_zero(holder)
        try
            return holder.x2
        catch
            return 0
        end
    end
    function has_named_second(type::DataType)
        return hasfield(type, :x2)
    end
    function get_exact_first(holder::T) where {T}
        return holder.x1
    end
    function has_exact_first(holder::T) where {T}
        return hasfield(T, :x1)
    end
    const FOUND_NAME = :x2
    function get_constant(holder)
        return getfield(holder, FOUND_NAME)
    end
    function read_default(holder, value = holder.x1)
        return value
    end
    function read_keyword(holder; value = holder.x2)
        return value
    end
    function test_found_1()
        return read_first(W1(3)) === 3 && read_first(W2(4, 5)) === 4
    end
    function test_found_2()
        return has_second(W2(1, 2)) && !has_second(W1(1))
    end
    function test_found_3()
        return get_type_name(W3(1, W1(2)))
    end
    function test_found_4()
        return is_second_defined(W3(1, W1(2))) && !is_second_defined(W1(1))
    end
    function test_found_5()
        return change_first!(W2(1, 2)) === W1(7) && change_first!(W3(1, W1(2))) === W1(7)
    end
    function test_found_6()
        return take_named(W2(3, 4), choose_field(true)) === 3 && take_named(W2(3, 4), Symbol(make_field_name())) === 4
    end
    function test_found_7()
        return find_or_zero(W2(3, 4)) === 4 && find_or_zero(W1(3)) === 0
    end
    function test_found_8()
        return has_named_second(typeof(W2(1, 2))) && has_named_second(W3) && !has_named_second(W1)
    end
    function test_found_9()
        return get_exact_first(W2(5, 2)) === 5 && get_exact_first(W1(6)) === 6
    end
    function test_found_10()
        return has_exact_first(W2(5, 2)) && has_exact_first(W1(6))
    end
    function test_found_11()
        return get_constant(W2(5, 2)) === 2
    end
    function test_found_12()
        return read_default(W2(5, 2)) === 5 && read_default(W1(6)) === 6
    end
    function test_found_13()
        return read_keyword(W2(5, 2)) === 2
    end
    """

"The code that runs the use in a definition, when it has another name than the definition: a constant has no code, and a default value is in the code of the call without it."
const RUN_CODES = Dict("FOUND_NAME" => "get_constant(Any)", "read_default(Any, Any)" => "default read_default(Any)")

"""
A method with a type parameter that reads a field, with an open call and with a call that gives it an exact code for one struct. The run can give the method a value of each struct. Only sometimes a test
runs the open call: without one, no test says that a new name breaks the use, so the lists alone must have it. Return the text and the name of the field.
"""
function make_general_use(random)
    values = Dict("W1" => "W1(3)", "W2" => "W2(4, 5)", "W3" => "W3(1, W1(2))")
    field, owners = rand(random, ("x1" => ["W1", "W2", "W3"], "x2" => ["W2", "W3"]))
    exact, open = shuffle(random, owners)
    # With a second method, the open call asks for the method in the run.
    other_method = rand(random, Bool) ? "function read_general(holder::String)\n    return 0\nend\n" : ""
    test = rand(random, Bool) ? "function test_general()\n    return count_general(Any[$(values[open])]) == 1\nend\n" : ""
    text = """
        function read_general(holder::T) where {T}
            return holder.$field
        end
        function count_general(holders::Vector{Any})
            count = 0
            for holder in holders
                read_general(holder)
                count = count + 1
            end
            return count
        end
        function read_exact()
            return read_general($(values[exact]))
        end
        """
    return text * other_method * test, field
end

"""
The text of a random program with tests of the open uses, whose definitions have no error, and the name of the field that its method `read_general` reads. In a random program, a function can call itself
without a written result type. The comparison then takes the next program, because the uses of a field in a program with an error do not say what a new name breaks.
"""
function make_field_program(random)
    while true
        general_use, general_field = make_general_use(random)
        text = join([make_tested_program(random), OPEN_WRITE_PROGRAM, FIELD_NAME_PROGRAM, FOUND_FIELD_PROGRAM, general_use], "\n")
        any(((_, _, message),) -> endswith(message, r" calls itself (and has no|through .*, and none of them has a) written result type"), find_errors(ask_about(text))) || return text, general_field
    end
end

"The entries of one list of an answer, each definition with the number of its tests."
get_listed_uses(answer, list) = [(; field = found["field"], slot = entry["slot"], tests = entry["tests"]) for found in get(answer, list, []) for entry in found["definitions"]]

"The tests in an answer that do not pass."
list_problems(answer) = Set(problem["test"] for problem in get(answer, "tests", Dict("problems" => []))["problems"])

"""
Give each field of a random program another name, in a random order, and then the old one again, in both servers. The new name comes from `rename`, or from a new text of the struct. Then each use
that the compiler knows is an error. After the old name, the tests that passed before pass again. After a new name:

- Each other test that does not pass used a definition of the lists `open_uses` and `texts`, and the entry of the definition counts tests. Or the answer has a warning about a definition that it used.
- When its run stopped because a struct has no such field, the place where it stopped is in such an entry. Only a function that gets the name from its caller is not.
- An entry counts no more tests than those that ran.
- `uses` has the method `read_general` before the new name, when the method reads a field with this name. So a use that no test runs is not lost without a word.
- `open_uses` has the definitions that `uses` gave for the field before the new name, but for those about which the answer has a warning or an error. It has another definition only when an error there or in a
  function that it calls hides the type of an object.

Sometimes another branch gets a new open use, a new text with the name, or both, before the new name. Its merge then lists these definitions, and no use that the branch had before. Return how often
each of these occurred.
"""
function compare_field_renames(random)
    counts = Dict(name => 0 for name in (:different, :renames, :broken, :stopped, :open_uses, :texts, :counted, :reported, :merges, :texts_of_structs, :general_uses))
    seed, last_number = rand(random, 1:1_000_000), Ref{Function}(() -> 0)
    with_server(; draw_seed = () -> UInt64(seed + last_number[]())) do server
        last_number[] = () -> first(only(Giulia.run_query!(server.store.database, "SELECT COALESCE(MAX(seq), 0) FROM sqlite_sequence WHERE name = 'programs'")))
        with_new_server(mktempdir(); seed) do send
            function ask(arguments...; input = "")
                words = arguments[1] in ("branch", "delete-branch", "show") ? arguments : (arguments..., "--all")
                expected = ask_server(server, words...; input)
                code, text = send(words...; input)
                compare_results("in the answer to $(join(arguments, ' '))", string(code == 0, remove_versions(text)), string(expected.is_good, expected.text)) || (counts[:different] += 1)
                return read_json_answer((code, text))
            end
            text, general_field = make_field_program(random)
            answer = ask("set", "main"; input = text)
            answer["code"] == 0 && isempty(answer["errors"]) || error("the first program is not good: $answer")
            # Some tests of the helper `SystemComparison` stop in Julia too.
            old_problems = list_problems(answer)
            definitions = make_named_program(Giulia.get_branch_state!(server, "main").checked).definitions
            fields = sort!([(slot, field.name) for (slot, definition) in definitions if definition isa StructDefinition for field in definition.fields])
            # A second new name of a field finds kept results, and the lists count only the tests that ran.
            for (index, (owner, name)) in enumerate(shuffle(random, fields))
                counts[:different] > 0 && break
                is_merged = rand(random) < 0.2
                is_merged && ask("branch", "agent-$index", "main")
                uses = ask("uses", "main", "$owner.$name")
                if name == general_field
                    any(startswith("read_general("), list_open_slots(uses)) || error("the open uses of $owner.$name do not have `read_general`: $uses")
                    counts[:general_uses] += 1
                end
                struct_text = rand(random) < 0.4 ? ask("show", "main", owner)["text"] : nothing
                counts[:texts_of_structs] += struct_text !== nothing
                answer = struct_text === nothing ? ask("rename", "main", "$owner.$name", "z$index") : ask("set", "main"; input = replace(struct_text, Regex("^ +\\K$name(?=::|\$)", "m") => "z$index"))
                check_lost_uses!(counts, answer, "$owner.$name", old_problems)
                check_same_uses(ask, uses, answer, "$owner.$name")
                if is_merged
                    brings_use, brings_text = rand(random, ((true, false), (false, true), (true, true)))
                    late_use = brings_use ? "function late_$index(value)\n    return value.$name\nend\n" : ""
                    late_text = brings_text ? "function late_name_$index()\n    return :$name\nend\n" : ""
                    ask("set", "agent-$index"; input = late_use * late_text)
                    merged = ask("merge", "agent-$index", "main")
                    late, late_names = get_listed_uses(merged, "open_uses"), get_listed_uses(merged, "texts")
                    # Another struct with the name keeps the use good. Without one, it is an error.
                    is_known = any(((other, field),) -> field == name && other != owner, fields)
                    [(use.field, use.slot) for use in late] == (is_known && brings_use ? [("$owner.$name", "late_$index(Any)")] : []) || error("the merge of late_$index lists $late")
                    [(use.field, use.slot) for use in late_names] == (brings_text ? [("$owner.$name", "late_name_$index()")] : []) || error("the merge of late_name_$index lists $late_names")
                    brings_use && ask("delete", "main", "late_$index")
                    brings_text && ask("delete", "main", "late_name_$index")
                    ask("delete-branch", "agent-$index")
                    counts[:merges] += 1
                end
                answer = struct_text === nothing ? ask("rename", "main", "$owner.z$index", name) : ask("set", "main"; input = struct_text)
                haskey(answer, "open_uses") || haskey(answer, "texts") ? error("the old name of $owner.$name leaves something behind") : nothing
                issubset(list_problems(answer), old_problems) || error("a test does not pass with the old name of $owner.$name: $answer")
                counts[:renames] += 1
            end
        end
    end
    return counts
end

"The errors and the warnings of an answer that name a field, such as `W1 has no field x1`, `W1 has no field x1₂₅` and `a value of T2 can be no struct with a field x2`."
list_reports(answer, name) = [entry for list in ("errors", "warnings") for entry in get(answer, list, []) if contains(entry["message"], Regex("field $name(?![a-z0-9_])"))]

"Whether a definition has an error at a line with a name."
function has_error_line(shown, name)
    lines = split(shown["text"], '\n')
    return any(entry -> contains(lines[entry["line"]], Regex("\\b$name(?![a-z0-9_])")), shown["errors"])
end

"The definitions with an open use in an answer of `uses`."
list_open_slots(uses) = [entry["slot"] for found in get(uses, "open_uses", []) for entry in found["definitions"]]

"Stop when the open uses of a field before its new name are other ones than those that the answer to the new name lists or reports."
function check_same_uses(ask, uses, answer, field)
    before, lost = Set(list_open_slots(uses)), Set(use.slot for use in get_listed_uses(answer, "open_uses"))
    for slot in setdiff(lost, before)
        shown = ask("show", "main", slot)
        shown["blocked_by"] !== nothing || !isempty(shown["errors"]) || error("the new name of $field has an open use in $slot, which has no error, and `uses` does not give it")
    end
    name = last(split(field, '.'))
    # The message about an exact code starts with its method, such as `get_exact_first(T) with T = W1`. Another error can stand at the line of the use, as in `if item.x2` when only fields with an `Int`
    # have this name.
    is_named(report, slot) = report["slot"] == slot || startswith(report["message"], first(split(slot, '(')) * "(")
    is_reported(slot) = any(report -> is_named(report, slot), list_reports(answer, name)) || has_error_line(ask("show", "main", slot), name)
    missing_slots = filter(!is_reported, setdiff(before, lost))
    isempty(missing_slots) || error("`uses` gives the open uses $missing_slots of $field, and the answer to the new name does not have them: $answer")
end

"Stop when a test that a new name of a field broke ran no definition of the lists."
function check_lost_uses!(counts, answer, field, old_problems)
    open_uses, texts = get_listed_uses(answer, "open_uses"), get_listed_uses(answer, "texts")
    counts[:open_uses] += length(open_uses)
    counts[:texts] += length(texts)
    all(use -> use.field == field, [open_uses; texts]) || error("the lists of $field have another field")
    # A program without an open use of the name has no results in its answer.
    tests = get(answer, "tests", nothing)
    tests === nothing && return isempty(open_uses) || error("the answer has open uses of $field and no results of tests")
    counted = Set(get(RUN_CODES, use.slot, use.slot) for use in [open_uses; texts] if use.tests > 0)
    counts[:counted] += length(counted)
    all(use -> use.tests <= tests["ran_count"], [open_uses; texts]) || error("an entry of $field counts more tests than ran")
    # In a method with type parameters, the check of an exact code can find the use. The answer then has a warning or an error about the caller, and no open use.
    reported = [report["slot"] for report in list_reports(answer, last(split(field, '.')))]
    # A general code and an exact code have the name of their method, such as `read_general(Any) where {*}` and `has_exact_first(Any) where {W1}`.
    get_method(slot) = replace(slot, r" where \{.*" => "")
    for problem in tests["problems"]
        problem["test"] in old_problems && continue
        counts[:broken] += 1
        isdisjoint(reported, problem["used"]) || (counts[:reported] += 1; continue)
        used = get_method.(problem["used"])
        isdisjoint(counted, used) && error("$(problem["test"]) does not pass after the new name of $field, and the lists have no definition that it used: $problem\nopen uses: $open_uses\ntexts: $texts")
        if problem["outcome"] == "stopped" && contains(problem["reason"], "has no field")
            counts[:stopped] += 1
            # The call at the end of a function is a jump, so the first entry can be the call of the function that stopped. `take_named` gets the name from its caller.
            call = first(problem["calls"])
            is_listed = get_method(call["method"]) in counted || any(slot -> startswith(get(call, "expression", ""), first(split(slot, '(')) * "("), counted)
            is_listed || call["method"] == "take_named(Any, Symbol)" ||
                error("$(problem["test"]) stopped in $(call["method"]) after the new name of $field, and the lists do not have it: $problem\nopen uses: $open_uses\ntexts: $texts")
        end
    end
end
