# Puts the text for LLVM of a function together, with the small functions that it calls.
#
# A call through the program table costs time, and a compiler has many small functions. So a function holds a copy of each small
# function that it calls. The copy marks the slot of the small function, as the function itself does. The copy itself calls each
# function through the table, so a change of a small function reaches only the functions that call it. A large function is always
# called through the table, so a change of it reaches no caller.

# A function is small when its tree has at most this many nodes. The setting `copy limit` changes the number.
const COPY_LIMIT = 20

# The answer about a small function, or "".
function compute_copy(program::Program, slot::Int)
    tree = ask_tree(program, slot)
    limit = COPY_LIMIT
    setting = ask(program, ASK_SETTING, get_number!(program.names, "copy limit"))
    if setting != ""
        limit = read_integer(setting, 1, ncodeunits(setting))
    end
    if tree.kind != NODE_FUNCTION || number_nodes!(tree, 1) > limit + 1
        return ""
    end
    text = ask(program, ASK_FUNCTION, slot)
    if program.needed != 0 || !is_function_valid(read_function_answer(program, text))
        return ""
    end
    return text
end

function is_function_valid(answer::FunctionAnswer)
    return answer.result_type != 0
end

# The module of a function, while its parts come together.
mutable struct ModuleWriter
    program::Program
    slots::Vector{Int}                       # the first one is that of the function itself; the place of a slot is its number in the text
    callers::Vector{String}                  # for each slot, the code that calls it through the table
    helpers::Vector{Int}
    constants::Vector{UInt8}
    bytes::Vector{UInt8}
end

# The answer is a text with the slots whose numbers the code needs, and the text for LLVM. It is "" for a function that is not valid.
function compute_code(program::Program, slot::Int)
    if is_c_slot(program.names, slot)
        return write_code(program, [slot], write_c_function(program, slot))
    end
    text = ask(program, ASK_FUNCTION, slot)
    if program.needed != 0 || text == ""
        return ""
    end
    answer = read_function_answer(program, text)
    if !is_function_valid(answer)
        return ""
    end
    writer = ModuleWriter(program, [slot], [""], Int[], UInt8[], UInt8[])
    add_function!(writer, answer, 1, "define ", " #0 ")
    last_copy = length(writer.slots)         # the copies add the functions that they call after these
    place = 2
    while place <= length(writer.slots)
        copy_text = ""
        if place <= last_copy
            copy_text = ask(program, ASK_COPY, writer.slots[place])
        end
        if program.needed != 0
            return ""
        elseif copy_text == ""
            append_text!(writer.bytes, combine_texts(["define internal ", writer.callers[place]]))
        else
            add_function!(writer, read_function_answer(program, copy_text), place, "define internal ", " alwaysinline #0 ")
        end
        place = place + 1
    end
    add_helpers!(writer)
    return write_code(program, writer.slots, combine_texts([make_text(writer.constants), make_text(writer.bytes)]))
end

# The code of a function for a traced run. It calls each function through the table. The types of what it writes have numbers after those of
# the slots.
function compute_traced_code(program::Program, slot::Int)
    if is_c_slot(program.names, slot)
        return ask(program, ASK_CODE, slot)
    end
    text = ask(program, ASK_FUNCTION, slot)
    if program.needed != 0 || text == ""
        return ""
    end
    answer = read_function_answer(program, text)
    if !is_function_valid(answer)
        return ""
    end
    answer.code = write_function_code(check_function(program, slot, ask_tree(program, slot)), true)
    for type in answer.code.written_types
        push!(answer.called_slots, type)
        push!(answer.code.callers, "")
    end
    writer = ModuleWriter(program, [slot], [""], Int[], UInt8[], UInt8[])
    add_function!(writer, answer, 1, "define ", " #0 ")
    for caller in writer.callers
        if caller != ""
            append_text!(writer.bytes, combine_texts(["define internal ", caller]))
        end
    end
    add_helpers!(writer)
    return write_code(program, writer.slots, combine_texts([make_text(writer.constants), make_text(writer.bytes)]))
end

# Add a function to the module. Its slots get the numbers that they have there.
function add_function!(writer::ModuleWriter, answer::FunctionAnswer, place::Int, start::String, attributes::String)
    numbers = [place - 1]
    for index in 1:length(answer.called_slots)
        slot = answer.called_slots[index]
        number = 1
        while number <= length(writer.slots) && writer.slots[number] != slot
            number = number + 1
        end
        if number > length(writer.slots)
            push!(writer.slots, slot)
            bytes = UInt8[]
            caller_numbers = make_zeros(index + 1)
            caller_numbers[index + 1] = number - 1
            append_filled!(bytes, answer.code.callers[index], caller_numbers, "\$")
            push!(writer.callers, make_text(bytes))
        end
        push!(numbers, number - 1)
    end
    append_filled!(writer.constants, answer.code.constants, numbers, "\$")
    append_text!(writer.bytes, start)
    append_filled!(writer.bytes, answer.code.signature, numbers, "\$")
    append_text!(writer.bytes, attributes)
    append_filled!(writer.bytes, answer.code.body, numbers, "\$")
    for helper in answer.code.helpers
        add_helper!(writer, helper)
    end
end

function add_helper!(writer::ModuleWriter, helper::Int)
    if !has_number(writer.helpers, helper)
        push!(writer.helpers, helper)
        for other in get_needed_helpers(helper)
            add_helper!(writer, other)
        end
    end
end

# The helpers come in the order of their numbers, so that the text does not depend on the order of the calls.
function add_helpers!(writer::ModuleWriter)
    for helper in 1:HELPER_COUNT
        if has_number(writer.helpers, helper)
            append_text!(writer.bytes, write_helper(helper))
        end
    end
    append_text!(writer.bytes, LLVM_ATTRIBUTES)
end

function write_code(program::Program, slots::Vector{Int}, text::String)
    if text == ""
        return ""
    end
    bytes = UInt8[]
    append_number_field!(bytes, length(slots))
    for slot in slots
        append_name_field!(bytes, program, slot)
    end
    append_field!(bytes, text)
    return make_text(bytes)
end

# The text for LLVM of the function in a slot, with the slots whose numbers it needs.
mutable struct CodeText
    slots::Vector{Int}
    text::String                             # "" when the function is not valid
end

function read_code(program::Program, text::String)
    code = CodeText(Int[], "")
    if text != ""
        reader = TextReader(text, 1)
        count = read_number_field!(reader)
        for index in 1:count
            push!(code.slots, read_name_field!(reader, program))
        end
        code.text = read_field!(reader)
    end
    return code
end
