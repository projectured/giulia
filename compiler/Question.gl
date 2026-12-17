# The compiler is a set of questions about one program. A question has a kind and a name, and its answer is a text. A question
# gets each fact through `ask`, which writes down what it read. The questions that an answer read, each with its answer, are its
# record. A known answer holds in a program when each question of its record has the same answer there.
#
# The answers have numbers, and equal answers have the same number. So the comparison of two answers is exact.

const ASK_SOURCE = 1                         # an input: the text of the definition in a slot, or "" when there is none
const ASK_METHODS = 2                        # an input: the slots of the functions with a name, one in each line
const ASK_COMPILER_PART = 3                  # an input: the version of a function of the compiler
const ASK_SETTING = 4                        # an input: the value of a setting, or "" when the compiler decides
const ASK_LIBRARY = 5                        # an input: the version of the library with a file name, such as the hash of the file, or ""
const ASK_NAME = 6                           # an input: the name of the thing with a number, or "" when the program has no such thing
const ASK_CONSTANTS = 7                      # an input: the numbers of the constants with a name, one in each line
const ASK_COMPILER_PARTS = 8                 # the versions of some functions of the compiler
const ASK_TREE = 9                           # the tree of the definition in a slot, without comments and places
const ASK_LAYOUT = 10                        # the fields of a struct
const ASK_RESULT_TYPE = 11                   # the type that the function in a slot gives
const ASK_FUNCTION = 12                      # the types, the calls, the errors and the text for LLVM of the function in a slot
const ASK_COPY = 13                          # the answer about a small function, which its callers copy, or "" for each other one
const ASK_CODE = 14                          # the whole text for LLVM of the function in a slot, with the functions that it copies
const ASK_CALLER = 15                        # the text for LLVM of the code that calls a function of a signature from outside
const ASK_TRACED_CODE = 16                   # as `ASK_CODE`, for a traced run; it copies no function
const KIND_COUNT = 16

const STATE_NEW = 1                          # no answer for this program is known
const STATE_MARKED = 2                       # the answer is from before an edit that the question can reach
const STATE_VALID = 3

# What an answer read: a question, its answer, the next question, its answer, … in the order in which it asked.
struct Record
    reads::Vector{Int}
    answer::Int
end

mutable struct Question
    kind::Int
    name::Int
    state::Int
    answer::Int                              # 0 when there was none yet
    reads::Vector{Int}                       # the record of the answer in this program
    readers::Vector{Int}                     # the questions whose answer read this one
    records::Vector{Record}                  # all known answers, also those from other programs
    is_open::Bool                            # it waits for another question
    is_in_circle::Bool                       # its answer says that functions call each other; it has no record
end

# The questions about one program, which can change. After a change, `update_program!` finds the answers again.
mutable struct Program
    names::TextTable
    answers::TextTable
    numbers::Vector{Int}                     # the number of the question with a kind and a name, or 0
    questions::Vector{Question}
    open_reads::Vector{Vector{Int}}          # what each question that is computed now read; the last one is the innermost
    needed::Int                              # the first question that has no answer yet, and that a computation needs
    circle::Vector{Int}                      # the slots of the functions that call each other, while their answers are computed
    changed_inputs::Vector{Int}
    changed_slots::Vector{Int}
    waiting::Vector{Int}                     # the readers of the answers that changed
    computed::Vector{Int}                    # the questions that were computed since the caller emptied this list
    answered::Vector{Int}                    # the questions that got another record or another input since the caller emptied this list
    part_marks::Vector{UInt8}                # a function of the compiler writes 1 into its byte when it starts
    part_names::Vector{Int}                  # the names of these functions
end

function make_program()
    return Program(make_names(), make_text_table(), Int[], Question[], Vector{Int}[], 0, Int[], Int[], Int[], Int[], Int[], Int[], UInt8[], Int[])
end

# A function can wait for the result type of another one through a long chain of calls. So these questions do not call each
# other: the computation stops, and `find_answer!` continues with the question that it needs.
function is_in_chain(kind::Int)
    return kind >= ASK_RESULT_TYPE && kind <= ASK_CODE
end

function is_input(kind::Int)
    return kind <= ASK_CONSTANTS
end

function get_question!(program::Program, kind::Int, name::Int)
    place = (name - 1) * KIND_COUNT + kind
    while length(program.numbers) < place
        push!(program.numbers, 0)
    end
    if program.numbers[place] == 0
        push!(program.questions, Question(kind, name, STATE_NEW, 0, Int[], Int[], Record[], false, false))
        program.numbers[place] = length(program.questions)
    end
    return program.numbers[place]
end

# Give the answer to a question, and write down that the open question read it. When the answer needs a question of a chain that
# has no answer yet, the text is empty and `program.needed` is not 0.
function ask(program::Program, kind::Int, name::Int)
    number = get_question!(program, kind, name)
    question = program.questions[number]
    if length(program.open_reads) > 0
        reads = program.open_reads[length(program.open_reads)]
        if !has_number(reads, number)
            push!(reads, number)
        end
    end
    if question.state != STATE_VALID
        # The functions that find the other answer do not belong to the record of the open question.
        marks = copy(program.part_marks)
        if !is_in_chain(kind)
            try_answer!(program, number)
        elseif program.needed == 0
            program.needed = number
        end
        for index in 1:length(marks)
            program.part_marks[index] = marks[index]
        end
        if question.state != STATE_VALID
            return ""
        end
    end
    return get_text(program.answers, question.answer)
end

# Find the answer to a question and to all that it needs.
function find_answer!(program::Program, number::Int)
    open = [number]
    program.questions[number].is_open = true
    while length(open) > 0
        top = open[length(open)]
        needed = 0
        if program.questions[top].state != STATE_VALID
            needed = try_answer!(program, top)
        end
        if needed == 0
            program.questions[top].is_open = false
            pop!(open)
        elseif program.questions[needed].is_open
            answer_circle!(program, open, needed)
        else
            program.questions[needed].is_open = true
            push!(open, needed)
        end
    end
end

# Try to answer a question. Return 0, or the question of a chain that must have an answer first.
function try_answer!(program::Program, number::Int)::Int
    question = program.questions[number]
    if is_input(question.kind)
        set_answer!(program, number, Int[], get_number!(program.answers, ""), false)
        return 0
    end
    if question.state == STATE_MARKED && !question.is_in_circle
        outcome = compare_reads!(program, question.reads)
        if outcome > 0
            return outcome
        elseif outcome == READS_FIT
            question.state = STATE_VALID
            return 0
        end
        question.state = STATE_NEW
    end
    index = length(question.records)
    while index > 0
        record = question.records[index]
        outcome = compare_reads!(program, record.reads)
        if outcome > 0
            return outcome
        elseif outcome == READS_FIT
            set_answer!(program, number, record.reads, record.answer, false)
            return 0
        end
        index = index - 1
    end
    return compute_answer!(program, number)
end

const READS_FIT = 0
const READS_DIFFER = -1

# Whether each question of a record has the same answer in this program. The questions are asked in their order, and only after the
# same answers to those before them. So the comparison never asks what a new computation would not ask. The result can also be the
# question of a chain that must have an answer first.
function compare_reads!(program::Program, reads::Vector{Int})::Int
    index = 1
    while index < length(reads)
        question = program.questions[reads[index]]
        if question.state != STATE_VALID
            if is_in_chain(question.kind)
                return reads[index]
            end
            try_answer!(program, reads[index])
        end
        if question.answer != reads[index + 1]
            return READS_DIFFER
        end
        index = index + 2
    end
    return READS_FIT
end

# Compute the answer to a question, and keep it with its record. Return as `try_answer!`.
function compute_answer!(program::Program, number::Int)::Int
    question = program.questions[number]
    needed_before = program.needed
    program.needed = 0
    computation = compute_record!(program, number)
    needed = program.needed
    program.needed = needed_before
    if needed == 0
        push!(question.records, computation)
        push!(program.computed, number)
        set_answer!(program, number, computation.reads, computation.answer, false)
    end
    return needed
end

# Compute an answer with its record. The record also holds the functions of the compiler that ran.
function compute_record!(program::Program, number::Int)::Record
    question = program.questions[number]
    push!(program.open_reads, Int[])
    clear_marks!(program)
    answer = get_number!(program.answers, compute_text(program, question.kind, question.name))
    if length(program.part_marks) > 0 && question.kind != ASK_COMPILER_PARTS
        ask(program, ASK_COMPILER_PARTS, find_marked_parts!(program))
    end
    reads = Int[]
    for read in pop!(program.open_reads)
        push!(reads, read)
        if program.questions[read].state == STATE_VALID
            push!(reads, program.questions[read].answer)
        else
            push!(reads, 0)
        end
    end
    return Record(reads, answer)
end

# Give a question its answer in this program. When it is another one than before, its readers must look at it.
function set_answer!(program::Program, number::Int, reads::Vector{Int}, answer::Int, is_in_circle::Bool)
    question = program.questions[number]
    index = 1
    while index < length(question.reads)
        if !has_read(reads, question.reads[index])
            remove_number!(program.questions[question.reads[index]].readers, number)
        end
        index = index + 2
    end
    index = 1
    while index < length(reads)
        if !has_read(question.reads, reads[index])
            push!(program.questions[reads[index]].readers, number)
        end
        index = index + 2
    end
    question.reads = reads
    push!(program.answered, number)
    question.is_in_circle = is_in_circle
    question.state = STATE_VALID
    if question.answer != answer
        question.answer = answer
        for reader in question.readers
            push!(program.waiting, reader)
        end
    end
end

function has_read(reads::Vector{Int}, number::Int)
    index = 1
    while index < length(reads)
        if reads[index] == number
            return true
        end
        index = index + 2
    end
    return false
end

# The open questions from `needed` to the last one wait for each other. Each of them gets an answer that says so. These answers have
# no record, because they come from all of them together.
function answer_circle!(program::Program, open::Vector{Int}, needed::Int)
    first = length(open)
    while open[first] != needed
        first = first - 1
    end
    slots = Int[]
    for index in first:length(open)
        if program.questions[open[index]].kind == ASK_FUNCTION
            push!(slots, program.questions[open[index]].name)
        end
    end
    computations = Record[]
    start = 1                                # the place in `slots` of the function of a question
    for index in first:length(open)
        program.circle = Int[]
        for distance in 0:(length(slots) - 1)
            push!(program.circle, slots[rem(start + distance - 1, length(slots)) + 1])
        end
        if program.questions[open[index]].kind == ASK_FUNCTION
            start = start + 1
        end
        program.needed = 0
        push!(computations, compute_record!(program, open[index]))
    end
    program.circle = Int[]
    program.needed = 0
    while length(open) >= first
        number = pop!(open)
        computation = pop!(computations)
        push!(program.computed, number)
        program.questions[number].is_open = false
        set_answer!(program, number, computation.reads, computation.answer, true)
    end
end

# Change an input. The answers change with the next `update_program!`.
function set_input!(program::Program, kind::Int, name::Int, text::String)
    number = get_question!(program, kind, name)
    question = program.questions[number]
    answer = get_number!(program.answers, text)
    question.state = STATE_VALID
    if question.answer != answer
        question.answer = answer
        push!(program.changed_inputs, number)
        push!(program.answered, number)
    end
end

# Put a definition into a slot, or remove the one that is there with an empty text.
function set_definition!(program::Program, slot::Int, text::String)
    source = get_question!(program, ASK_SOURCE, slot)
    had_definition = program.questions[source].answer > 0 && get_text(program.answers, program.questions[source].answer) != ""
    set_input!(program, ASK_SOURCE, slot, text)
    push!(program.changed_slots, slot)
    name = find_function_name(program, slot)
    if name != 0 && had_definition != (text != "")
        slots = get_methods(program, name)
        if had_definition
            others = Int[]
            for other in slots
                if other != slot
                    push!(others, other)
                end
            end
            slots = others
        else
            push!(slots, slot)
        end
        texts = String[]
        for other in slots
            push!(texts, get_text(program.names, other))
        end
        sort_texts!(texts)
        set_input!(program, ASK_METHODS, name, join_texts(texts, "\n"))
    end
end

# The name of the function in a slot such as `wrap(Int)`, or 0 for the slot of a struct or of a constant.
function find_function_name(program::Program, slot::Int)
    text = get_text(program.names, slot)
    for index in 1:ncodeunits(text)
        if get_byte(text, index) == 40
            return get_number!(program.names, get_text_part(text, 1, index - 1))
        end
    end
    return 0
end

# The slots of the functions with a name. A question uses `ask_methods`.
function get_methods(program::Program, name::Int)
    question = program.questions[get_question!(program, ASK_METHODS, name)]
    if question.answer == 0
        return Int[]
    end
    return read_lines(program, get_text(program.answers, question.answer))
end

# The name that a person sees for a name of a definition. The sources of a bound program have the number of a thing in its place.
function ask_shown_name(program::Program, name::Int)
    text = get_text(program.names, name)
    if find_thing_number(text) == 0
        return text
    end
    return ask(program, ASK_NAME, name)
end

# Say that a name does not mean what a use needs. `start` starts the message about a name that nothing has.
function describe_missing_thing(program::Program, name::Int, start::String, role::String)
    text = get_text(program.names, name)
    if find_thing_number(text) == 0
        return combine_texts([start, text])
    elseif ask(program, ASK_NAME, name) == ""
        return combine_texts([text, " was deleted"])
    end
    return combine_texts([text, " is no ", role])
end

# The numbers of the names in a text, with one name in each line.
function read_lines(program::Program, text::String)
    names = Int[]
    first = 1
    for index in 1:(ncodeunits(text) + 1)
        if index > ncodeunits(text) || get_byte(text, index) == 10
            if index > first
                push!(names, get_number!(program.names, get_text_part(text, first, index - 1)))
            end
            first = index + 1
        end
    end
    return names
end

# Find the answers after a change. First each question that the change can reach gets a mark. Then the readers of each answer that
# changed look at their record, and an equal answer stops the way. A marked question is compared before its answer is used, because
# two functions that begin to call each other must not both keep an old answer.
function update_program!(program::Program)
    marked = Int[]
    for input in program.changed_inputs
        mark_readers!(program, input, marked)
        for reader in program.questions[input].readers
            push!(program.waiting, reader)
        end
    end
    program.changed_inputs = Int[]
    index = 1
    while index <= length(marked)
        mark_readers!(program, marked[index], marked)
        index = index + 1
    end
    answer_waiting!(program)
    for number in marked
        # An answer from a circle has no record, so it can not be compared.
        if program.questions[number].state == STATE_MARKED && program.questions[number].is_in_circle
            find_answer!(program, number)
            answer_waiting!(program)
        end
    end
    for number in marked
        if program.questions[number].state == STATE_MARKED
            program.questions[number].state = STATE_VALID
        end
    end
    for slot in program.changed_slots
        if find_function_name(program, slot) == 0
            find_answer!(program, get_question!(program, ASK_LAYOUT, slot))
        else
            find_answer!(program, get_question!(program, ASK_FUNCTION, slot))
            find_answer!(program, get_question!(program, ASK_CODE, slot))
        end
    end
    program.changed_slots = Int[]
end

function mark_readers!(program::Program, number::Int, marked::Vector{Int})
    for reader in program.questions[number].readers
        if program.questions[reader].state == STATE_VALID
            program.questions[reader].state = STATE_MARKED
            push!(marked, reader)
        end
    end
end

function answer_waiting!(program::Program)
    while length(program.waiting) > 0
        find_answer!(program, pop!(program.waiting))
    end
end

function clear_marks!(program::Program)
    for index in 1:length(program.part_marks)
        program.part_marks[index] = UInt8(0)
    end
end

# The name of a set of functions of the compiler: the numbers of their names.
function find_marked_parts!(program::Program)
    bytes = UInt8[]
    for index in 1:length(program.part_marks)
        if Int(program.part_marks[index]) != 0
            append_number!(bytes, program.part_names[index])
            append_byte!(bytes, 10)
        end
    end
    return get_number!(program.names, make_text(bytes))
end

function compute_text(program::Program, kind::Int, name::Int)::String
    if kind == ASK_TREE
        return compute_tree(program, name)
    elseif kind == ASK_LAYOUT
        return compute_layout(program, name)
    elseif kind == ASK_RESULT_TYPE
        return compute_result_type(program, name)
    elseif kind == ASK_FUNCTION
        return compute_function(program, name)
    elseif kind == ASK_COPY
        return compute_copy(program, name)
    elseif kind == ASK_CODE
        return compute_code(program, name)
    elseif kind == ASK_CALLER
        return compute_caller(program, name)
    elseif kind == ASK_TRACED_CODE
        return compute_traced_code(program, name)
    elseif kind == ASK_COMPILER_PARTS
        return compute_compiler_parts(program, name)
    end
    error("there is no such question")
end

function compute_compiler_parts(program::Program, name::Int)
    bytes = UInt8[]
    text = get_text(program.names, name)
    number = 0
    for index in 1:ncodeunits(text)
        if get_byte(text, index) == 10
            append_field!(bytes, ask(program, ASK_COMPILER_PART, number))
            number = 0
        else
            number = number * 10 + get_byte(text, index) - 48
        end
    end
    return make_text(bytes)
end

# The tree in a slot. The text of a program can be read, because the store takes no other text.
function compute_tree(program::Program, slot::Int)
    source = ask(program, ASK_SOURCE, slot)
    bytes = UInt8[]
    if source != ""
        append_tree!(bytes, program.names, read_source(program, source))
    end
    return make_text(bytes)
end

function read_source(program::Program, source::String)
    reading = read_definitions(source, program.names)
    if length(reading.definitions) != 1 || length(reading.error_lines) > 0
        error("the source of a slot is not one definition")
    end
    return reading.definitions[1].tree
end

# The tree in a slot, or a `NODE_NONE`. Each call gives a new tree, so the caller can change it.
function ask_tree(program::Program, slot::Int)
    text = ask(program, ASK_TREE, slot)
    if text == ""
        return make_node(NODE_NONE, 0, Node[])
    end
    tree = read_tree!(TextReader(text, 1), program.names)
    number_nodes!(tree, 1)
    return tree
end

# The lines of some nodes of the tree in a slot, counted from the first line of its source.
function find_lines(program::Program, slot::Int, nodes::Vector{Int})
    if length(nodes) == 0
        return Int[]
    end
    source = program.questions[get_question!(program, ASK_SOURCE, slot)]
    tree = read_source(program, get_text(program.answers, source.answer))
    number_nodes!(tree, 1)
    lines = Int[]
    for node in nodes
        push!(lines, find_line(tree, node))
    end
    return lines
end

function find_node(tree::Node, number::Int)::Node
    if tree.number == number
        return tree
    end
    # The numbers in a child come before that of the next child.
    place = length(tree.children)
    while place > 1 && tree.children[place].number > number
        place = place - 1
    end
    return find_node(tree.children[place], number)
end

# The line of the node with a number in a tree, or 0.
function find_line(tree::Node, number::Int)::Int
    if tree.number == number
        return tree.line
    end
    for child in tree.children
        line = find_line(child, number)
        if line != 0
            return line
        end
    end
    return 0
end
