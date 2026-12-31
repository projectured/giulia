# The part of the random programs of `RandomLanguageProgram.jl` with the short forms of Julia: updates, chains of comparisons, loops with more than one variable, products without a sign,
# numbers with another base, marks, and blocks, tests and assignments in the place of a value. Many values write a number into a log, so the text of a run shows the order of the steps and how often each one ran.

const SHORT_FORM_DEFINITIONS = """
    "The numbers of the steps that ran, in their order."
    mutable struct FormLog
        text::String
    end

    mutable struct FormBox
        "A number that the updates change."
        count::Int
        open
    end

    struct FormShelf
        items::Vector{Int}
        log::FormLog
    end

    Base.getindex(shelf::FormShelf, place::Int) = shelf.items[note_form!(shelf.log, 91, place)]

    @inline function Base.setindex!(shelf::FormShelf, value::Int, place::Int)
        shelf.items[note_form!(shelf.log, 92, place)] = value
        return shelf
    end

    run_form(value::Int, action) = action(value)

    Base.in(item::Int, shelf::FormShelf) = item == note_form!(shelf.log, 94, shelf.items[1])

    Base.lastindex(shelf::FormShelf) = note_form!(shelf.log, 93, length(shelf.items))

    "The value, after its number is in the log."
    function note_form!(log::FormLog, step::Int, value::T) where {T}
        log.text = string(log.text, step, " ")
        return value
    end

    "The value, or an error for a large one."
    function check_form!(log::FormLog, step::Int, value::Int)
        log.text = string(log.text, step, "! ")
        9 < value % 16 && error("large")
        return value
    end
    """

const FORM_UPDATES = ["+", "+", "-", "*", "&", "|", "<<", ">>", ">>>", "÷", "%"]
# The functions that two of the signs call by another name.
const SIGN_NAMES = Dict("÷" => "div", "%" => "rem")
const FORM_COMPARISONS = ["<", "<=", ">", ">=", "==", "!=", "≤", "≥", "≠", "===", "!=="]

"What the text at a place of a program can use: the variables that a statement can change, those that it can only read, and whether a loop is around it."
struct FormPlace
    variables::Vector{String}
    others::Vector{String}
    in_loop::Bool
end

mutable struct FormWriter
    const random::MersenneTwister
    const updates::Vector{String}            # the signs of the updates; one of them can have a value that only the run knows
    step::Int                                # the last number for the log
    loop_count::Int                          # the variables of the loops of this program, so each one has its own name
    local_count::Int                         # the variables of each `let` and of each `local`
    value_depth::Int                         # how many values are around the statements of a block; there, a value can stand in an index
end

form_chance(writer, part) = rand(writer.random) < part
next_step!(writer) = writer.step += 1
next_local!(writer) = "v$(writer.local_count += 1)"

"A whole number. An operation has brackets around it, so each text can be the part of another one."
function write_form_number(writer, place, depth)
    random = writer.random
    depth > 0 && form_chance(writer, 0.2) && return write_form_block_value(writer, place, depth)
    kind = depth == 0 ? rand(random, 1:3) : rand(random, 1:12)
    kind == 1 && return string(rand(random, 0:9))
    kind == 2 && return rand(random, [place.variables; place.others])
    kind == 3 && return "box.count"
    deeper() = write_form_number(writer, place, depth - 1)
    kind <= 6 && return "note_form!(log, $(next_step!(writer)), $(deeper()))"
    kind == 7 && return "$(rand(random, ("items", "shelf")))[$(write_form_index(writer, place, depth - 1))]"
    kind == 8 && return "($(write_based_number(random)) $(rand(random, ("+", "&", "|"))) $(deeper()))"
    kind == 9 && return "($(deeper()) $(rand(random, ("+", "-", "*"))) $(write_form_product(writer, place, depth - 1)))"
    kind == 10 && return "($(write_form_product(writer, place, depth - 1)) - $(deeper()))"
    kind == 11 && return rand(random, ("@inline(", "@inbounds(")) * "note_form!(log, $(next_step!(writer)), $(deeper())))"
    return "check_form!(log, $(next_step!(writer)), $(deeper()))"
end

"""
A whole number from a block, from `test ? value : other` or from an assignment, in parentheses. The assignment changes a variable that the values around it can read, so the result shows the order
of the steps. No `begin` is in it, because `begin` in an index is the first place of the list.
"""
function write_form_block_value(writer, place, depth)
    random = writer.random
    value(inner = place) = write_form_number(writer, inner, depth - 1)
    function statement(inner = place)
        writer.value_depth += 1
        text = write_form_block(writer, inner, 0, 0, 1)
        writer.value_depth -= 1
        return text
    end
    kind = rand(random, 1:10)
    kind <= 2 && return "($(write_form_condition(writer, place, 0)) ? $(value()) : $(value()))"
    kind <= 4 && return "($(rand(random, place.variables)) = $(value());)"
    if kind == 5
        block = "($(replace(statement(), "\n" => "; ")); $(value()))"
        return form_chance(writer, 0.3) ? "@inbounds($block)" : block
    elseif kind == 6
        first_name, second_name = next_local!(writer), next_local!(writer)
        inner = FormPlace([place.variables; first_name; second_name], place.others, place.in_loop)
        return "(let $first_name = $(value()), $second_name = $first_name + $(value())\n$(statement(inner))\n$(value(inner))\nend)"
    end
    if kind == 10
        # The block of a closure, where the value needs a `return`. No loop of the function is around it.
        name, new_name = next_local!(writer), next_local!(writer)
        others = [place.others; name]
        inner = FormPlace([place.variables; new_name], others, false)
        head = "$name -> $(rand(random, ("", "", "@inbounds ")))let $new_name = $name + $(value(FormPlace(place.variables, others, false)))"
        return "(run_form($(value()), $head\n$(statement(inner))\nreturn $(value(inner))\nend)::Int)"
    end
    kind == 7 && return "(if $(write_form_condition(writer, place, 0))\n$(statement())\n$(value())\nelse\n$(value())\nend)"
    kind == 8 && return "(try\n$(statement())\ncheck_form!(log, $(next_step!(writer)), $(value()))\ncatch\n$(value())\nend)"
    return "($(write_form_condition(writer, place, 0)) ? $(value()) : (note_form!(log, $(next_step!(writer)), 0); $(value())))"
end

"A number directly before a name, a bracket or a read, as in `2x`, `3(x + 1)` and `2items[1]`."
function write_form_product(writer, place, depth)
    value = write_form_number(writer, place, depth)
    return string(rand(writer.random, 2:9), isdigit(first(value)) || startswith(value, '@') ? "($value)" : value)
end

"A whole number with the base 16, 2 or 8. It has at most 32 bits, so a sum with an `Int` is an `Int`."
function write_based_number(random)
    base, sign, longest = rand(random, ((16, "0x", 8), (2, "0b", 32), (8, "0o", 10)))
    return sign * string(rand(random, 0:255); base, pad = rand(random, 1:longest))
end

"The place of an element. Each of the lists has four elements."
function write_form_index(writer, place, depth)
    kind = rand(writer.random, 1:(depth == 0 ? 2 : 5))
    kind == 1 && return string(rand(writer.random, 1:4))
    kind == 2 && return rand(writer.random, ("end", "end - 1"))
    kind == 3 && return "note_form!(log, $(next_step!(writer)), $(write_form_index(writer, place, depth - 1)))"
    return "1 + $(write_form_number(writer, place, depth - 1)) & 3"
end

"A chain of two to four comparisons, or two chains with `&&` or `||` between them."
function write_form_condition(writer, place, depth)
    random = writer.random
    depth > 0 && form_chance(writer, 0.3) &&
        return "$(rand(random, ("", "!")))($(write_form_condition(writer, place, depth - 1))) $(rand(random, ("&&", "||"))) $(write_form_condition(writer, place, depth - 1))"
    values = [write_form_number(writer, place, depth) for _ in 1:rand(random, 2:5)]
    text = first(values)
    for value in values[2:end]
        text *= " $(rand(random, FORM_COMPARISONS)) $value"
    end
    # Behind the last value, a chain can ask for the first item of the shelf or for a type.
    return text * rand(random, ("", "", "", " in shelf", " isa Int"))
end

"The place that an update changes. A closed one has a known type, and only the run knows the type of an open one."
function write_form_target(writer, place, depth)
    kind = rand(writer.random, 1:9)
    kind <= 2 && return rand(writer.random, place.variables)
    kind == 3 && return "box.count"
    kind == 4 && return "note_form!(log, $(next_step!(writer)), box).count"
    kind == 5 && return "box.open.items[$(write_form_index(writer, place, depth))]"
    kind == 6 && return "box.open[$(rand(writer.random, 1:4))]"
    list = rand(writer.random, ("items", "shelf", "note_form!(log, $(next_step!(writer)), items)", "note_form!(log, $(next_step!(writer)), shelf)"))
    return "$list[$(write_form_index(writer, place, depth))]"
end

"The heads of a loop: one to three, where a later one can use the variables before it. It gives the text and the place for the statements of the loop."
function write_form_heads(writer, place, count)
    heads, names = String[], String[]
    for _ in 1:count
        name = "i$(writer.loop_count += 1)"
        # No `break` and no `continue` stands in the head of a loop.
        inner = FormPlace(place.variables, [place.others; names], false)
        kind = rand(writer.random, 1:4)
        sign = rand(writer.random, (" in ", " = "))
        # A variable can hold a value of an open type, and a range in a `for` needs an exact one.
        list = kind == 1 ? "items" : kind == 2 ? "1:3" : kind == 3 ? "1:note_form!(log, $(next_step!(writer)), $(rand(writer.random, 0:3)))" : "($(write_form_number(writer, inner, 1)) & 3)::Int:2:5"
        push!(heads, "$name$sign$list")
        push!(names, name)
    end
    # A statement can change the variable of the last head, and no other one.
    return join(heads, ", "), FormPlace([place.variables; last(names)], [place.others; names[1:end-1]], true)
end

"Some statements, each one in lines of its own. `heads` is the count of the loops that can still stand in each other."
function write_form_block(writer, place, depth, heads, count = rand(writer.random, 1:3))
    lines = String[]
    for _ in 1:count
        if form_chance(writer, 0.15)
            place = write_form_block_statement!(lines, writer, place, depth, heads)
            continue
        end
        kind = rand(writer.random, 1:12)
        if kind <= 5
            sign = rand(writer.random, writer.updates)
            value = write_form_number(writer, place, 2)
            # No division by 0, and no shift by a large number.
            value = sign in ("÷", "%") ? "$value | 1" : sign in ("<<", ">>", ">>>") ? "$value & 7" : value
            push!(lines, "$(rand(writer.random, ("", "", "", "@inbounds ", "@inline ")))$(write_form_target(writer, place, 2)) $sign= $value")
        elseif kind <= 7 && heads > 0
            head_count = rand(writer.random, 1:heads)
            text, inner = write_form_heads(writer, place, head_count)
            push!(lines, "for $text", write_form_block(writer, inner, max(depth - 1, 0), heads - head_count), "end")
        elseif kind == 8 && depth > 0
            push!(lines, "if $(write_form_condition(writer, place, 1))", write_form_block(writer, place, depth - 1, heads), "elseif $(write_form_condition(writer, place, 1))",
                  write_form_block(writer, place, depth - 1, heads), "end")
        elseif kind == 9 && depth > 0
            push!(lines, "try", write_form_block(writer, place, depth - 1, heads), "catch", write_form_block(writer, place, 0, 0), "end")
        elseif kind == 10 && place.in_loop
            push!(lines, "$(write_form_condition(writer, place, 1)) && $(rand(writer.random, ("break", "continue")))")
        else
            push!(lines, "x += Int($(write_form_condition(writer, place, 1)))")
        end
    end
    return join(lines, "\n")
end

"""
Add a statement with a block in the place of its value, or with new variables. Return the place for the statements behind it, which can use the variables of a `local`.
"""
function write_form_block_statement!(lines, writer, place, depth, heads)
    random = writer.random
    value(inner = place) = write_form_number(writer, inner, 1)
    block(inner = place) = write_form_block(writer, inner, max(depth - 1, 0), 0, 1)
    name = rand(random, place.variables)
    kind = rand(random, 1:11)
    if kind == 1
        push!(lines, "$name = if $(write_form_condition(writer, place, 1))", block(), value(), "elseif $(write_form_condition(writer, place, 0))", value(), "else", block(), value(), "end")
    elseif kind == 2 && writer.value_depth == 0
        push!(lines, "$name = $(rand(random, ("", "@inbounds ")))begin", block(), value(), "end")
    elseif kind == 3
        push!(lines, "$name = $(rand(random, place.variables)) = $(value())")
    elseif kind == 4
        push!(lines, "$(write_form_condition(writer, place, 1)) ? note_form!(log, $(next_step!(writer)), $(value())) : check_form!(log, $(next_step!(writer)), $(value()))")
    elseif kind == 5
        # The value of the new variable can name the older one, and the older one keeps its value.
        push!(lines, "let $name = $(value())", block(), "end")
    elseif kind == 6 || kind == 7
        new_name = next_local!(writer)
        push!(lines, "local $new_name = $(value())")
        return FormPlace([place.variables; new_name], place.others, place.in_loop)
    elseif kind == 8 && heads > 0
        # The test runs before each pass, also behind a `continue`.
        counter = next_local!(writer)
        push!(lines, "local $counter = 0", "while ($counter += 1;) <= $(rand(random, 1:4))", block(FormPlace(place.variables, [place.others; counter], true)), "end")
    elseif kind == 10
        # A short function whose block has lines of its own. In an index, no `begin` can stand.
        argument, new_name = next_local!(writer), next_local!(writer)
        inner = FormPlace([place.variables; new_name], [place.others; argument], false)
        is_let = writer.value_depth > 0 || form_chance(writer, 0.5)
        push!(lines, "add_$new_name($argument) = $(rand(random, ("", "", "@inline ")))$(is_let ? "let" : "begin\n") $new_name = $argument + 1", block(inner), "return $(value(inner))", "end", "$name = add_$new_name($(value()))")
    elseif kind == 11
        # A new variable that has its value behind a `try`, because each part gives it one or leaves the loop.
        new_name = next_local!(writer)
        push!(lines, "local $new_name$(rand(random, ("", "::Int")))", "try", block(), "$new_name = check_form!(log, $(next_step!(writer)), $(value()))", "catch")
        push!(lines, place.in_loop && form_chance(writer, 0.3) ? "continue" : "$new_name = $(value())")
        form_chance(writer, 0.3) && push!(lines, "finally", "note_form!(log, $(next_step!(writer)), 0)")
        push!(lines, "end")
        return FormPlace([place.variables; new_name], place.others, place.in_loop)
    else
        push!(lines, "$name = try", "check_form!(log, $(next_step!(writer)), $(value()))", "catch", value(), "finally", "note_form!(log, $(next_step!(writer)), 0)", "end")
    end
    return place
end

"""
The definitions with the short forms, and the run `name`, which gives the log and the last values. No update has a sign of `closed_names`: the program has an own method of it that gives no value,
and an update of a place whose type only the run knows could reach this method.
"""
function make_short_forms(random, name, closed_names)
    writer = FormWriter(random, filter(sign -> !(get(SIGN_NAMES, sign, sign) in closed_names), FORM_UPDATES), 0, 0, 0, 0)
    block = write_form_block(writer, FormPlace(["x", "y"], ["z"], false), 2, 3, rand(random, 3:8))
    return SHORT_FORM_DEFINITIONS * """

        function $name(text::String)
            log = FormLog("")
            z = ncodeunits(text)
            x = 0
            y = 1
            items = [z, 3, 0b101 + 0x02, 2z]
            shelf = FormShelf([4, 5, 6, 7], log)
            box = FormBox(2, shelf)
            $block
            return string(log.text, "| ", x, " ", y, " ", box.count, " ", items, " ", shelf.items)
        end
        """
end
