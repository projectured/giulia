# The random comparison of the errors: an error in one function gives no other function an error or a warning of its own. The types of the calls behind a blocked call are not known, so the
# checker must not take such a value for one of another type. An own error of a function behind a blocked call stays.

load_helpers("LanguageRun", "LanguageText", "RandomLanguageProgram")

const LIBRARY_GROUPS = filter(endswith(".gl"), readdir(joinpath(dirname(@__DIR__), "library", "library")))
"The functions that the statements call."
const ERROR_HELPERS = """
    abstract type Shape end
    struct Item <: Shape
        size::Int
        name::String
        inner::Vector{Int}
    end
    struct Dot <: Shape
        size::Int
    end
    function Base.:(==)(a::Item, b::Item)
        return a.size == b.size
    end
    function give_place(count::Int)
        return max(count, 1)
    end
    function give_range(count::Int)
        return 1:count
    end
    function find_item(items::Vector{Item}, count::Int)
        for item in items
            item.size == count && return item
        end
        return nothing
    end
    function make_item(size::Int)
        return Item(size, "item", [size])
    end
    function make_shape(size::Int)::Shape
        if size > 1
            return Dot(size)
        end
        return make_item(size)
    end
    function is_wide(item::Item)
        return item.size > 2
    end
    function fail(name::String)
        throw(ArgumentError(name))
    end
    function stop_at(item::Item)
        item isa Item && throw(ArgumentError("an item"))
        return item
    end
    function note(item::Item)
        push!(item.inner, item.size)
        return nothing
    end
    function scale(count::Int)
        return 2 * count
    end
    function give_name(item::Item)
        return item.name
    end
    function collect_sizes(find_size::F, items::Vector{Item})::Vector{Int} where {F}
        sizes = Int[]
        for item in items
            push!(sizes, find_size(item))
        end
        return sizes
    end
    function take_items(items::Vector{Item})
        return length(items)
    end
    function take_item(item::Item)
        return item.size
    end
    function take_numbers(numbers::Vector{Int})
        return length(numbers)
    end
    function take_names(names::Vector{String})
        return length(names)
    end
    function take_number(number::Int)
        return number
    end
    function take_name(name::String)
        return ncodeunits(name)
    end
    function take_all(items::Item...)
        return length(items)
    end
    function take_flag(flag::Bool)
        if flag
            return 1
        end
        return 0
    end
    function take_same(first::T, second::T) where {T}
        if first === second
            return 1
        end
        return 0
    end
    """
const RANGES = ["2:end", "1:(end - 1)", "give_place(count):end", "give_range(count)", "1:give_place(count)"]
const PLACES = ["1", "end", "give_place(count)", "scale(count)"]
"""
Statements of a method with `items::Vector{Item}`, `names::Vector{String}`, `item::Item` and `count::Int`. Each one is right, and most of them would have an error for a value of another type.
`NUMBER` makes the names of the variables different.
"""
const ERROR_FORMS = [
    "count = count + take_items(items[RANGE])",
    "count = count + take_item(items[PLACE])",
    "count = count + take_names(names[RANGE])",
    "count = count + take_name(names[PLACE])",
    "count = count + take_name(names[PLACE][RANGE])",
    "count = count + take_all(items[RANGE]...)",
    "count = count + length((items[RANGE]..., item))",
    "count = count + take_items(Item[items[RANGE]..., item])",
    "count = count + take_numbers([1, scale(count)])",
    "count = count + take_numbers([scale(count), 1])",
    "count = count + take_items([item, make_item(count)])",
    "count = count + take_flag(item == items[PLACE])",
    "count = count + take_flag(count > 2 && is_wide(item))",
    "count = count + take_flag(!is_wide(item) || item != make_item(count))",
    "textNUMBER = \"small\"\nif is_wide(item)\n    textNUMBER = give_name(item)\nend\ncount = count + take_name(textNUMBER)",
    "count = count + take_name(string(scale(count)))",
    "count = count + take_same(item, items[PLACE])",
    "count = count + take_numbers(item.inner[RANGE])",
    "is_wide(item) && note(item)",
    "is_wide(item) || fail(\"wide\")",
    "(!(item isa Item && item.size == scale(count)) && take_flag(item == item) == 1) || (count = count + take_items(items[RANGE]))",
    "foundNUMBER = find_item(items, count)\nfoundNUMBER === nothing && fail(\"no item\")\ncount = count + take_item(foundNUMBER)",
    "foundNUMBER = find_item(items, count)\nif foundNUMBER === nothing\n    foundNUMBER = make_item(count)\nend\ncount = count + foundNUMBER.size",
    "foundNUMBER = nothing\nfor other in items\n    if is_wide(other)\n        foundNUMBER = other\n    end\nend\nif foundNUMBER !== nothing\n    count = count + take_item(foundNUMBER)\nend",
    "lastNUMBER = nothing\nwhile count < 3\n    lastNUMBER = make_item(count)\n    count = count + 1\nend\nlastNUMBER === nothing || (count = count + take_item(lastNUMBER))",
    "nextNUMBER = nothing\nwhile count < 3\n    if nextNUMBER === nothing\n        nextNUMBER = find_item(items, count)\n    else\n        nextNUMBER = make_item(take_item(nextNUMBER))\n    end\n    count = count + 1\nend",
    "firstNUMBER = items[PLACE]\nfunction visitNUMBER(size)::Int\n    if size < 1 || firstNUMBER == item\n        return 0\n    end\n    return visitNUMBER(size - 1) + take_item(make_item(size))\nend\ncount = count + visitNUMBER(2)",
    "sizesNUMBER = collect_sizes(other -> scale(other.size), items)\ncount = count + take_numbers(sizesNUMBER)",
    "pickNUMBER = other -> begin\n    is_wide(other) && return other\n    return make_item(other.size)\nend\ncount = count + take_item(pickNUMBER(item))",
    "sharedNUMBER = 0\nforeach(items) do other\n    sharedNUMBER = sharedNUMBER + take_item(other)\nend\ncount = count + scale(sharedNUMBER)",
    "for (place, other) in enumerate(items[RANGE])\n    count = count + scale(place) + take_item(other)\nend",
    "for name in names[RANGE]\n    count = count + take_name(name)\nend",
    "shapeNUMBER = make_shape(count)\nif shapeNUMBER isa Item\n    count = count + take_item(shapeNUMBER)\nend",
    "shapeNUMBER = make_shape(count)\nshapeNUMBER isa Item || fail(\"a dot\")\ncount = count + take_item(shapeNUMBER)",
    "try\n    count = count + scale(count)\n    fail(\"always\")\ncatch exception\n    exception isa ArgumentError || rethrow()\n    count = count + take_item(item)\nend",
    "if count > 90\n    count = count + stop_at(item).size\nend",
    "if is_wide(item)\n    count = count + take_number(stop_at(item).inner[PLACE])\nend",
    "if count > 90\n    stoppedNUMBER = stop_at(item)\n    count = count + take_item(stoppedNUMBER)\nend",
    "keptNUMBER = item\nwhile count < 3\n    count = count + take_item(keptNUMBER)\n    is_wide(item) && (keptNUMBER = stop_at(item))\nend",
    "stopNUMBER = () -> stop_at(item).size\nif count > 90\n    count = count + stopNUMBER()\nend",
    "for other in items\n    is_wide(other) && (count = count + stop_at(other).size)\nend",
    "pairNUMBER = (scale(count), give_name(item))\nsizeNUMBER, nameNUMBER = pairNUMBER\ncount = count + sizeNUMBER + take_name(nameNUMBER)"]
"The heads of the methods. In one with a type parameter, the check of the method knows less, and each exact code has a check of its own."
const ERROR_HEADS = ["(items::Vector{Item}, names::Vector{String}, item::Item, count::Int)", "(items::Vector{Item}, names::Vector{String}, item::Item, count::Int, other::T) where {T}",
                     "(items::Vector{T}, names::Vector{String}, item::T, count::Int) where {T<:Shape}", "(items::Vector{Item}, names::Vector{String}, item, count::Int)"]
"A function for each program, and a statement with an error that depends on no other function."
const OWN_TEXT = "struct Own\n    size::Int\nend\nfunction take_own(own::Own)\n    return own.size\nend\n"
const OWN_ERROR = "take_own(1)"
const OWN_MESSAGE = "there is no take_own(Int)"

"A method with random statements, and its call in a test."
function make_error_method(random, name)
    head = rand(random, eachindex(ERROR_HEADS))
    # An item of an open type fits no argument of the type `Item` for sure, so such a method has only statements without this item.
    forms = head > 2 ? filter(form -> !contains(form, r"\bitem\b|items\["), ERROR_FORMS) : ERROR_FORMS
    head == 3 && filter!(form -> !contains(form, r"\bitems\b"), forms)
    lines = String[]
    for number in 1:rand(random, 2:6)
        form = replace(rand(random, forms), "RANGE" => rand(random, RANGES), "PLACE" => rand(random, PLACES), "NUMBER" => "_$number")
        append!(lines, split(form, '\n'))
    end
    rest = head == 2 ? ", \"other\"" : ""
    return "function $name$(ERROR_HEADS[head])\n" * join("    $line\n" for line in lines) * "    return count\nend\n" *
           "function test_$name()\n    item = make_item(3)\n    return $name([item, make_item(1)], [\"one\", \"two\"], item, 1$rest) > 0\nend\n"
end

"The head of the one method of the library that the reader takes only with its own body, so it can not get a statement."
const FIXED_METHOD = "function Base.getindex(kind::Type, values...)\n"

"Put a statement before a random line of a function where the text stays right."
function add_statement(random, text, statement)
    lines = split(chomp(text), '\n')
    first_line = findfirst(line -> !startswith(line, r"function|    (?:requires|provides|declares|keeps)\b"), lines)
    for place in shuffle(random, first_line:length(lines))
        changed = join([lines[1:place-1]; "    $statement"; lines[place:end]], '\n')
        reading = Compiler.read_definitions(changed, Compiler.make_program().names)
        length(reading.definitions) == 1 && isempty(reading.error_lines) && !endswith(lines[place-1], r"[-+*/|&=,(]") && return changed
    end
    error("no place for a statement in\n$text")
end

"The errors and the warnings of each method, and of each exact code that the methods reach."
function read_all_messages(program)
    messages = Dict{String,Tuple{Vector{String},Vector{String}}}()
    waiting = list_all_methods(program)
    while !isempty(waiting)
        slot = pop!(waiting)
        haskey(messages, slot) && continue
        text = get_answer(program, Compiler.ASK_FUNCTION, slot)
        answer = Compiler.read_function_answer(program, text)
        messages[slot] = (collect(answer.error_messages), collect(answer.warning_messages))
        called_slots = [program.names.texts[called] for called in answer.called_slots]
        # A call that selects its method in the run can run the code of each method that fits it, and the body of a method with keywords is a code of its own. Behind an error, a function can
        # name such a code itself, and its messages are not new.
        for call in filter(startswith("select "), called_slots)
            append!(called_slots, split(get_answer(program, Compiler.ASK_POSSIBLE_SLOTS, chopprefix(call, "select ")), '\n'))
        end
        append!(waiting, filter(contains(r"^[^ ;]*\(.*; |\) where \{"), called_slots))
    end
    return messages
end

"The method whose body a code is, such as `draw(Int)` for `draw(Int; width::Int)`. Each other code is itself."
get_keyword_method(name) = replace(name, r"^([^ ;]*\([^;]*); .*\)$" => s"\1)")

"The errors of a method."
read_errors(program, slot) = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot)).error_messages

"""
Put an error into some functions of a program, one after the other, and count the messages that another function gets. For some of them, a second function has an own error too, which must stay.
`blocked` counts the functions that the errors block.
"""
function compare_errors_of(random, text; function_count)
    counts = Dict(name => 0 for name in (:programs, :errors, :blocked, :own, :different))
    program = ask_about(text * "\n" * OWN_TEXT)
    before = read_all_messages(program)
    wrong = [(slot, first(messages)) for (slot, messages) in before if !isempty(first(messages))]
    isempty(wrong) || error("the program has errors: $wrong\n$text")
    counts[:programs] += 1
    texts = Dict(slot => get_answer(program, Compiler.ASK_SOURCE, slot) for slot in list_all_methods(program))
    set_text(slot, text) = Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
    slots = sort!([slot for (slot, text) in texts if contains(text, '\n') && !startswith(slot, "test_") && !contains(text, FIXED_METHOD)])
    for slot in shuffle(random, slots)[1:min(end, function_count)]
        # The answers after each error leave their memory in the region of the program.
        Giulia.CompilerMemory.get_used_size(Giulia.CompilerMemory.get_region(program)) > 2^30 && (program = move_program!(program))
        # Without its written result type, an error in the function hides the result type from the callers. Some functions need this type.
        open_text = replace(texts[slot], r"^(.*\))::[^() ]+(?=\n| where )" => s"\1")
        if open_text != texts[slot]
            set_text(slot, open_text)
            Compiler.update_program!(program)
            all(isempty ∘ first, values(read_all_messages(program))) || (open_text = texts[slot])
        end
        changed = [slot => add_statement(random, open_text, "missing_definition()")]
        other = rand(random, slots)
        if other != slot && rand(random) < 0.5
            set_text(other, add_statement(random, texts[other], OWN_ERROR))
            Compiler.update_program!(program)
            # A statement in code that never runs has no error.
            errors = read_errors(program, other)
            length(errors) == 1 && contains(only(errors), OWN_MESSAGE) ? push!(changed, other => get_answer(program, Compiler.ASK_SOURCE, other)) : set_text(other, texts[other])
        end
        foreach(change -> set_text(change...), changed)
        Compiler.update_program!(program)
        after = read_all_messages(program)
        counts[:errors] += 1
        for (name, (errors, warnings)) in sort!(collect(after); by = first)
            method = get_keyword_method(name)
            # The function with the error can get more messages, because other values follow from this error. In code that never runs, it gets none.
            method == slot && (isempty(errors) || any(contains("missing_definition"), errors)) && continue
            # The code for a call with some of the keywords only calls the body, so it has no error of its own.
            is_keyword_call = method != name && isempty(errors)
            expected = is_keyword_call ? String[] : method == slot ? ["missing_definition"] : length(changed) == 2 && method == other ? [OWN_MESSAGE] : String[]
            known = haskey(before, name) ? last(before[name]) : String[]
            counts[:own] += expected == [OWN_MESSAGE]
            # A general code has each error of its method as a warning.
            new_warnings = filter(warning -> !contains(warning, "missing_definition") && !contains(warning, OWN_MESSAGE), setdiff(warnings, known))
            is_same = length(errors) == length(expected) && all(contains.(errors, expected)) && isempty(new_warnings)
            counts[:blocked] += is_same && isempty(errors) && !isempty(Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, name)).obstacles)
            is_same && continue
            counts[:different] += 1
            println("an error in $slot$(length(changed) == 2 ? ", and an own error in $other" : ""): $name has the errors $errors and the new warnings $new_warnings\n",
                    join([get(Dict(changed), name, get(texts, name, "")); last.(changed)], '\n'), "\n")
        end
        foreach(change -> set_text(first(change), texts[first(change)]), changed)
    end
    free_program!(program)
    return counts
end

"Compare a program with the statements above and the library, and a random program of the whole language."
function compare_errors(random, method_count, function_count)
    statements = ERROR_HELPERS * join(make_error_method(random, "run_$number") for number in 1:method_count)
    library = join(read_library_group.(LIBRARY_GROUPS), '\n')
    counts = compare_errors_of(random, library * "\n" * statements; function_count)
    text, _ = make_language_program(random)
    other = compare_errors_of(random, TEXT_FUNCTIONS * text; function_count)
    return mergewith(+, counts, other)
end
