# own-memory-rules.jl: a model of the rules of documentation/design/memory-with-threads.md, which random programs attack.
#
#   julia -t 4 probe/own-memory-rules.jl hold 100000          all rules hold: no run can fail
#   julia -t 4 probe/own-memory-rules.jl faults 20000         takes one rule out at a time: the random programs must find each fault
#   julia probe/own-memory-rules.jl show <seed> [<rule>]      prints the operations of one run
#
# Each random program runs on two machines at the same time. The machine with the rules has numbered places as its memory, and a
# reference is the number of a place. The machine of Julia has the twins: one memory, in which nothing becomes free. After each
# operation, `check_values` walks through all values that a task can reach, in both machines together.
#
# The model has no closed arena, no `Owned`, no `Counted` and no `fork`. An operation of a task is one step, so the model says nothing
# about the order of the memory accesses of two processors.

using Random

# ---------------------------------------------------------------------------------------------------------------- the rules

const RULES = [
    :checks_each_write => "a write between two values of one block has the check",
    :checks_first_values_beside => "the first values of the fields have the check inside of make_beside",
    :checks_first_value_of_a_variable => "the first value of a shared variable has the check",
    :takes_the_joined_memory => "after a join, the task takes the memory that its arena joined",
    :opens_an_arena_only_at_a_check => "a new arena never opens between the two parts of a list",
    :joins_for_a_text_of_c => "a text whose address C has joins, and is not copied",
    :keeps_only_common_copies => "the table of the copied texts holds only common copies",
    :arena_search_empties_the_copies => "a search of an arena empties the table of the copied texts",
    :common_search_empties_the_copies => "a search of the common memory empties the table of the copied texts",
    :end_empties_the_copies => "the end of a block empties the table of the copied texts",
    :weak_keeps_a_text => "a WeakRef in an arena keeps a text",
    :weak_keeps_a_copied_text => "a WeakRef in the common memory keeps a text that was copied",
    :weak_outside_joins => "a WeakRef outside of the arena makes the arena join",
    :start_brings_values => "the arena joins for the values of a new task",
    :start_brings_scoped_values => "the arena joins for the scoped values of a new task",
    :notify_brings_the_value => "the arena joins for a value that notify gives to a task",
    :end_drops_touched_values => "the end of a block leaves no touched value of the arena",
    :end_drops_the_last_exception => "the end of a block leaves no last exception of the arena",
    :end_joins_for_c => "the arena joins when the result reaches a value whose address C has, or when a value is fixed",
    :copy_keeps_the_number => "the copy of the result keeps the number of objectid",
    :copy_corrects_weak => "a WeakRef in the result gets the copy of its value, or nothing",
    :weak_text_in_the_result_joins => "a WeakRef in the result to a text makes the arena join",
    :arena_lies_in_the_innermost_one => "a new arena lies below the innermost one, also inside of make_beside",
    :search_reads_the_callers => "a search of an arena reads the stack before the start of the block",
    :search_reads_scoped_values => "a search of an arena reads the scoped values",
    :search_reads_touched_values => "a search of an arena reads the touched values",
    :search_reads_the_exception => "a search of an arena reads the last exception",
    :search_reads_fixed_values => "a search of an arena reads the values with a fixed address",
    :search_reads_inner_arenas => "a search of an arena reads and corrects the arenas inside of it",
    :outer_search_empties_inner_weak => "a search of an outer arena empties each WeakRef to a value of an inner arena that it did not reach",
    :loan_stops_the_search => "an arena has no search while a loan of its values is open",
    :loan_stops_searches_around_it => "the arenas around a lent value have no search either",
    :common_search_waits => "a search of the common memory waits for the end of each search of an arena",
    :common_search_reads_waiting_tasks => "a search of the common memory reads a task that waits, when something can wake it",
    :common_search_reads_words_of_helpers => "the words of a helper count for the arenas of its parent, and not only the lent values",
    :lost_task_joins_for_a_fixed_value => "the arena of a task that nothing can wake joins when it holds a value with a fixed address",
    :sync_waits_after_an_error => "a @sync with a loan waits for its helpers after an error",
    :sync_waits_itself => "the loan ends with the @sync, and not with the block",
    :helper_has_an_arena => "a helper runs in an arena of its own",
    :failed_helper_joins => "the arena joins when the exception of a helper holds a lent value",
    :result_is_copied_once => "the result of a task is copied one time, at its end",
    :refuses_beside_a_lent_value => "make_beside with a lent value is an error",
    :lent_value_is_only_read => "the task that lent a value only reads it",
    :lends_only_in_its_own_block => "the @sync of a loan stands in the innermost block",
    :helper_copies_a_long_text => "a helper copies a long text, and takes no page out of the arena of its parent",
]

# ---------------------------------------------------------------------------------------------------------------- the values

@enum Kind::UInt8 NODE LIST ELEMENTS VARIABLE TEXT RECORD WEAK CONDITION TASK

can_change(kind::Kind) = kind !== TEXT && kind !== RECORD

"The value in the machine of Julia. A copy that no program can see has the same twin as its original."
mutable struct Twin
    kind::Kind
    fields::Vector{Union{Nothing,Twin}}
    content::Int
    number::Int          # the answer of `objectid`, or 0 before the first question
    c_address::Int       # the place whose address C has, or 0
    was_copied::Bool
    walk::Int            # the last walk that reached it
    place::Int           # where this walk found it
end

Twin(kind::Kind, fields, content::Int) = Twin(kind, fields, content, 0, 0, false, 0, 0)

"A memory. The common one has no parent. A join is one write into `joined`, and the values keep their record."
mutable struct Memory
    parent::Union{Nothing,Memory}
    owner::Int           # the number of its task, or 0
    joined::Union{Nothing,Memory}
end

function find_memory(memory::Memory)::Memory
    while memory.joined !== nothing
        memory = memory.joined
    end
    return memory
end

"Does a value of `inner` live at most as long as one of `outer`? Then it can refer to it."
function is_around(outer::Memory, inner::Memory)::Bool
    outer = find_memory(outer)
    memory = find_memory(inner)
    while true
        memory === outer && return true
        memory.parent === nothing && return false
        memory = find_memory(memory.parent)
    end
end

mutable struct Slot
    is_free::Bool
    kind::Kind
    memory::Memory
    fields::Vector{Int}  # places, and 0 for nothing. A list has one field: the place of its elements.
    content::Int
    size::Int
    number::Int
    has_c_address::Bool
    maker::Int           # the block that made it
    twin::Twin           # only for the check, and for what the compiler refuses
    mark::Int
    walk::Int
end

"A word on the stack of a task, with the value that Julia has there."
mutable struct Word
    place::Int
    twin::Twin
end

mutable struct Sync
    helpers::Vector{Int}
    lent::Vector{Word}
    lent_twins::Vector{Twin}
end

mutable struct Block
    number::Int
    wants_arena::Bool
    arena::Union{Nothing,Memory}
    room_left::Int       # the values that it still makes in the joined memory, before a new arena opens
    beside::Union{Nothing,Memory}
    variables::Vector{Word}
    scoped::Vector{Word}
    sync::Union{Nothing,Sync}
    late_helpers::Vector{Int}
end

struct Search
    memory::Memory
    mark::Int
    moves::Vector{Pair{Int,Int}}
end

mutable struct Worker
    number::Int
    base::Memory         # the memory below its first block
    blocks::Vector{Block}
    self::Word
    exception::Union{Nothing,Word}
    touched::Vector{Word}
    copies::Dict{Int,Int}
    state::Symbol        # :runs, :unwinds, :waits, :ended or :lost
    condition::Union{Nothing,Twin}
    unwinds_to::Int
    catches_inside::Bool
    search::Union{Nothing,Search}
    parent::Int          # of a helper with a loan, or 0
    lent_twins::Vector{Twin}
end

mutable struct Machine
    fault::Symbol
    random::Xoshiro
    common::Memory
    slots::Vector{Slot}
    free::Vector{Int}
    tasks::Vector{Worker}
    fixed::Vector{Word}
    next_number::Int
    next_block::Int
    mark::Int
    walk::Int
    events::Dict{Symbol,Int}
    trace::Union{Nothing,Vector{String}}
end

struct RuleBroken <: Exception
    text::String
end

fail(text::String) = throw(RuleBroken(text))
is_out(machine::Machine, rule::Symbol) = machine.fault === rule
count!(machine::Machine, event::Symbol) = (machine.events[event] = get(machine.events, event, 0) + 1; nothing)
note!(machine::Machine, parts...) = machine.trace === nothing ? nothing : (push!(machine.trace, string(parts...)); nothing)
choose(machine::Machine, count::Int) = rand(machine.random, 1:count)
is_chance(machine::Machine, share::Float64) = rand(machine.random) < share
is_common(machine::Machine, slot::Slot) = find_memory(slot.memory) === machine.common
is_fixed(machine::Machine, place::Int) = any(word -> word.place == place, machine.fixed)

const SHORT = 32
const MIDDLE = 1_000
const LONG = 20_000      # a text of more than 16 KB has pages of its own

# ------------------------------------------------------------------------------------------------ where a task takes memory

describe_memory(machine::Machine, memory::Memory) = find_memory(memory) === machine.common ? "common" : "an arena of task $(find_memory(memory).owner)"

"The innermost memory of a task: its innermost open arena, or what this arena joined."
function find_innermost(task::Worker)::Memory
    for block in Iterators.reverse(task.blocks)
        block.arena === nothing || return find_memory(block.arena)
    end
    return find_memory(task.base)
end

function find_room(machine::Machine, task::Worker)::Memory
    block = task.blocks[end]
    block.beside === nothing || return find_memory(block.beside)
    if is_out(machine, :takes_the_joined_memory) && block.wants_arena && block.arena === nothing
        return machine.common
    end
    return find_innermost(task)
end

"A check of the code: the task sees that an arena joined, and opens a new one when it took enough of the joined memory."
function pass_check!(machine::Machine, task::Worker)
    for block in task.blocks
        if block.arena !== nothing && block.arena.joined !== nothing
            block.arena = nothing
            block.room_left = choose(machine, 5) - 1
        end
    end
    block = task.blocks[end]
    if block.wants_arena && block.arena === nothing && block.room_left <= 0 && block.beside === nothing
        block.arena = Memory(find_innermost(task), task.number, nothing)
        count!(machine, :arena_again)
    end
    return nothing
end

function allocate!(machine::Machine, task::Worker, memory::Memory, kind::Kind, fields::Vector{Int}, content::Int, size::Int, twin::Twin)::Int
    memory = find_memory(memory)
    memory === machine.common || memory.owner == task.number || fail("task $(task.number) takes memory from the arena of task $(memory.owner)")
    isempty(task.blocks) || (task.blocks[end].room_left -= 1)
    maker = isempty(task.blocks) ? 0 : task.blocks[end].number
    slot = Slot(false, kind, memory, fields, content, size, 0, false, maker, twin, 0, 0)
    if isempty(machine.free)
        push!(machine.slots, slot)
        return length(machine.slots)
    end
    place = pop!(machine.free)
    machine.slots[place] = slot
    return place
end

function release!(machine::Machine, place::Int)
    machine.slots[place].is_free = true
    push!(machine.free, place)
    return nothing
end

# --------------------------------------------------------------------------------------------- a write, the copy and the join

function join!(machine::Machine, task::Worker, memory::Memory, holder::Memory)
    holder = find_memory(holder)
    memory = find_memory(memory)
    while memory !== holder
        memory.parent === nothing && fail("task $(task.number) joins two memories that are not below each other")
        memory.owner == task.number || count!(machine, :join_by_a_helper)
        parent = find_memory(memory.parent)
        memory.joined = parent
        memory = parent
    end
    count!(machine, holder === machine.common ? :join_common : :join_outer)
    note!(machine, "    task ", task.number, " joins an arena into ", describe_memory(machine, holder))
    return nothing
end

function is_copyable(machine::Machine, place::Int, holder::Memory, bytes::Base.RefValue{Int})::Bool
    slot = machine.slots[place]
    is_around(slot.memory, holder) && return true
    if slot.kind === TEXT
        (slot.has_c_address || is_fixed(machine, place)) && !is_out(machine, :joins_for_a_text_of_c) && return false
        return holder === machine.common || slot.size <= 64
    elseif slot.kind === RECORD
        bytes[] += slot.size
        return bytes[] <= 64 && all(field -> field == 0 || is_copyable(machine, field, holder, bytes), slot.fields)
    end
    return false
end

function copy_unchanging!(machine::Machine, task::Worker, place::Int, holder::Memory)::Int
    slot = machine.slots[place]
    memory = find_memory(slot.memory)
    is_around(memory, holder) && return place
    slot.twin.was_copied = true
    if slot.kind === RECORD
        fields = Int[field == 0 ? 0 : copy_unchanging!(machine, task, field, holder) for field in slot.fields]
        count!(machine, :copy_record)
        return allocate!(machine, task, holder, RECORD, fields, slot.content, slot.size, slot.twin)
    end
    if slot.size == LONG && holder === machine.common && (memory.owner == task.number || is_out(machine, :helper_copies_a_long_text))
        memory.owner == task.number || fail("task $(task.number) takes a page out of the arena of task $(memory.owner)")
        slot.memory = holder
        count!(machine, :long_text_leaves)
        return place
    end
    uses_table = holder === machine.common || is_out(machine, :keeps_only_common_copies)
    if uses_table && haskey(task.copies, place)
        count!(machine, :copy_again)
        return task.copies[place]
    end
    copy = allocate!(machine, task, holder, TEXT, Int[], slot.content, slot.size, slot.twin)
    count!(machine, :copy_text)
    uses_table && (task.copies[place] = copy)
    return copy
end

"The check at a write: gives the place that a value of `holder` can refer to."
function bring!(machine::Machine, task::Worker, place::Int, holder::Memory; is_weak::Bool=false)::Int
    holder = find_memory(holder)
    slot = machine.slots[place]
    is_around(slot.memory, holder) && return place
    if !is_weak && is_copyable(machine, place, holder, Ref(0))
        return copy_unchanging!(machine, task, place, holder)
    end
    is_weak && is_out(machine, :weak_outside_joins) && return place
    join!(machine, task, slot.memory, holder)
    return place
end

function check_race(machine::Machine, task::Worker, twin::Twin)
    for helper in machine.tasks
        (helper.parent == 0 || helper.state === :ended) && continue
        if (helper.parent == task.number || helper.number == task.number) && any(lent -> lent === twin, helper.lent_twins)
            fail("task $(task.number) changes a value that helper $(helper.number) reads")
        end
    end
    return nothing
end

"The part of a value that holds its elements: the value itself, or the second part of a list."
get_holding_place(machine::Machine, place::Int) = machine.slots[place].kind === LIST ? machine.slots[place].fields[1] : place

function write_field!(machine::Machine, task::Worker, holder::Word, index::Int, value::Union{Nothing,Word})
    check_race(machine, task, holder.twin)
    slot = machine.slots[get_holding_place(machine, holder.place)]
    place = 0
    if value !== nothing
        place = value.place
        source = machine.slots[place]
        has_check = true
        if is_out(machine, :checks_each_write) && source.maker == slot.maker == task.blocks[end].number
            has_check = false
        elseif is_out(machine, :checks_first_value_of_a_variable) && holder.twin.kind === VARIABLE && holder.twin.content == 0
            has_check = false
        end
        has_check && (place = bring!(machine, task, place, slot.memory))
    end
    slot.fields[index] = place
    holder.twin.fields[index] = value === nothing ? nothing : value.twin
    holder.twin.kind === VARIABLE && (holder.twin.content = 1)
    return nothing
end

"`push!`: the new block of elements lies in the memory of the list."
function push_element!(machine::Machine, task::Worker, list::Word, value::Word)
    check_race(machine, task, list.twin)
    header = machine.slots[list.place]
    place = bring!(machine, task, value.place, header.memory)
    fields = push!(copy(machine.slots[header.fields[1]].fields), place)
    header.fields[1] = allocate!(machine, task, header.memory, ELEMENTS, fields, 0, 16, list.twin)
    push!(list.twin.fields, value.twin)
    return nothing
end

# ---------------------------------------------------------------------------------------------------------------- new values

function make_value!(machine::Machine, task::Worker, kind::Kind, values::Vector{Union{Nothing,Word}}, size::Int; memory=find_room(machine, task))::Word
    twin = Twin(kind, Union{Nothing,Twin}[value === nothing ? nothing : value.twin for value in values], kind === TEXT ? (machine.next_number += 1) : 0)
    is_beside = task.blocks[end].beside !== nothing
    fields = Int[]
    for value in values
        if value === nothing
            push!(fields, 0)
        elseif is_beside && !is_out(machine, :checks_first_values_beside)
            push!(fields, bring!(machine, task, value.place, memory; is_weak=kind === WEAK))
        else
            push!(fields, value.place)
        end
    end
    kind === LIST || return Word(allocate!(machine, task, memory, kind, fields, twin.content, size, twin), twin)
    place = allocate!(machine, task, memory, LIST, Int[0], 0, 16, twin)
    if is_out(machine, :opens_an_arena_only_at_a_check)
        pass_check!(machine, task)
        memory = find_room(machine, task)
    end
    machine.slots[place].fields[1] = allocate!(machine, task, memory, ELEMENTS, fields, 0, 16, twin)
    return Word(place, twin)
end

function keep_word!(machine::Machine, task::Worker, word::Word)
    # The compiler can put the code of a block into its caller, so a variable of the block can lie in the frame of the caller.
    index = length(task.blocks) > 1 && is_chance(machine, 0.1) ? length(task.blocks) - 1 : length(task.blocks)
    variables = task.blocks[index].variables
    push!(variables, word)
    note!(machine, "    task ", task.number, " holds ", word.twin.kind, " ", word.place, " in ", describe_memory(machine, machine.slots[word.place].memory), " fields ", machine.slots[word.place].fields)
    length(variables) > 8 && deleteat!(variables, choose(machine, 8))
    return nothing
end

# ------------------------------------------------------------------------------------------------------------- the copy at an end

"""
Gives the place of the result, or of the exception, in `target`. The values of `dying` are copied, and a value that can not change of
the arena of a parent too. The arena joins for a value that can not be copied.
"""
function copy_out!(machine::Machine, task::Worker, place::Int, dying::Memory, target::Memory)::Int
    place == 0 && return 0
    found = Int[]
    while true
        dying = find_memory(dying)
        target = find_memory(target)
        empty!(found)
        joins = nothing
        waiting = Int[place]
        weak = Int[]
        while !isempty(waiting) && joins === nothing
            next = pop!(waiting)
            slot = machine.slots[next]
            (next in found || is_around(slot.memory, target)) && continue
            memory = find_memory(slot.memory)
            is_for_c = (slot.has_c_address || is_fixed(machine, next)) && !is_out(machine, :end_joins_for_c)
            is_lent = memory !== dying && can_change(slot.kind)
            if is_for_c || is_lent
                is_lent && is_out(machine, :failed_helper_joins) && continue
                joins = memory
                break
            end
            push!(found, next)
            if slot.kind === WEAK
                slot.fields[1] == 0 || push!(weak, slot.fields[1])
            else
                append!(waiting, Iterators.filter(!=(0), slot.fields))
            end
        end
        for next in weak
            joins === nothing || break
            slot = machine.slots[next]
            is_around(slot.memory, target) && continue
            is_text = slot.kind === TEXT && !is_out(machine, :weak_text_in_the_result_joins)
            (is_text || find_memory(slot.memory) !== dying) && (joins = find_memory(slot.memory))
        end
        joins === nothing && break
        join!(machine, task, joins, target)
    end
    isempty(found) && return place
    copies = Dict{Int,Int}()
    for next in found
        slot = machine.slots[next]
        copy = allocate!(machine, task, target, slot.kind, Int[], slot.content, slot.size, slot.twin)
        is_out(machine, :copy_keeps_the_number) || (machine.slots[copy].number = slot.number)
        is_out(machine, :end_joins_for_c) && (machine.slots[copy].has_c_address = slot.has_c_address)
        find_memory(slot.memory) === dying || (slot.twin.was_copied = true)
        copies[next] = copy
    end
    for next in found
        slot = machine.slots[next]
        fields = machine.slots[copies[next]].fields
        for field in slot.fields
            if field == 0 || haskey(copies, field)
                push!(fields, field == 0 ? 0 : copies[field])
            elseif slot.kind === WEAK && !is_around(machine.slots[field].memory, target) && !is_out(machine, :copy_corrects_weak)
                push!(fields, 0)
            else
                push!(fields, field)
            end
        end
    end
    count!(machine, :result_copied)
    return copies[place]
end

"The end of the innermost block. `word` is its result or the exception that leaves it. The word then names a value outside of the block."
function end_block!(machine::Machine, task::Worker, word::Union{Nothing,Word}, target::Union{Nothing,Memory})
    block = task.blocks[end]
    arena = block.arena === nothing || block.arena.joined !== nothing ? nothing : block.arena
    if arena !== nothing && !is_out(machine, :end_joins_for_c) && any(fixed -> find_memory(machine.slots[fixed.place].memory) === arena, machine.fixed)
        join!(machine, task, arena, arena.parent)
        arena = nothing
    end
    pop!(task.blocks)
    if arena !== nothing
        target === nothing && (target = find_innermost(task))
        # A large result joins, so that its bytes are not in the memory two times.
        if word !== nothing && find_memory(machine.slots[word.place].memory) === arena && is_chance(machine, 0.15)
            join!(machine, task, arena, target)
            count!(machine, :result_joined)
        end
        push!(task.blocks, block)                     # the copy still counts for the block
        word === nothing || (word.place = copy_out!(machine, task, word.place, arena, target))
        pop!(task.blocks)
        arena.joined === nothing || (arena = nothing)
    end
    is_out(machine, :end_empties_the_copies) || empty!(task.copies)
    arena === nothing && return nothing
    is_inside(other) = other !== word && find_memory(machine.slots[other.place].memory) === arena
    foreach(other -> filter!(!is_inside, other.variables), task.blocks)      # variables of the block in the frame of a caller
    is_out(machine, :end_drops_touched_values) || filter!(!is_inside, task.touched)
    if task.exception !== nothing && task.exception !== word && is_inside(task.exception) && !is_out(machine, :end_drops_the_last_exception)
        task.exception = nothing
    end
    for (place, slot) in enumerate(machine.slots)
        !slot.is_free && find_memory(slot.memory) === arena && release!(machine, place)
    end
    count!(machine, :block_freed)
    return nothing
end

function end_task!(machine::Machine, task::Worker, word::Word, is_failure::Bool)
    while !isempty(task.blocks)
        end_block!(machine, task, word, length(task.blocks) == 1 ? machine.common : nothing)
    end
    index = is_failure ? 2 : 1
    can_keep = is_failure && is_out(machine, :failed_helper_joins)
    place = can_keep ? word.place : bring!(machine, task, word.place, machine.common)
    machine.slots[task.self.place].fields[index] = place
    task.self.twin.fields[index] = word.twin
    task.state = :ended
    task.exception = nothing
    empty!(task.touched)
    count!(machine, is_failure ? :task_failed : :task_ended)
    return nothing
end

# ------------------------------------------------------------------------------------------------------------------- searches

get_words(block::Block) = Iterators.flatten((block.variables, block.scoped))

"May a search of the arena of the block with this index run? A loan of an inner block can hold addresses of each arena around it."
function can_search(machine::Machine, task::Worker, index::Int)::Bool
    is_out(machine, :loan_stops_the_search) && return true
    arena = find_memory(task.blocks[index].arena)
    for later in index:length(task.blocks)
        sync = task.blocks[later].sync
        sync === nothing && continue
        any(number -> machine.tasks[number].state !== :ended, sync.helpers) || continue
        is_out(machine, :loan_stops_searches_around_it) || return false
        any(word -> find_memory(machine.slots[word.place].memory) === arena, sync.lent) && return false
    end
    return true
end

"The first half of a search of an arena and of all arenas inside of it: it marks, and copies some live values to new places of their memories."
function start_search!(machine::Machine, task::Worker, index::Int)
    arena = find_memory(task.blocks[index].arena)
    machine.mark += 1
    mark = machine.mark
    words = Int[]
    for (number, block) in enumerate(task.blocks)
        number < index && is_out(machine, :search_reads_the_callers) && continue
        append!(words, (word.place for word in block.variables))
        is_out(machine, :search_reads_scoped_values) || append!(words, (word.place for word in block.scoped))
    end
    is_out(machine, :search_reads_touched_values) || append!(words, (word.place for word in task.touched))
    task.exception === nothing || is_out(machine, :search_reads_the_exception) || push!(words, task.exception.place)
    is_out(machine, :search_reads_fixed_values) || append!(words, (word.place for word in machine.fixed))
    waiting = copy(words)
    marked = Int[]
    while !isempty(waiting)
        place = pop!(waiting)
        place == 0 && continue
        slot = machine.slots[place]
        slot.mark == mark && continue
        memory = find_memory(slot.memory)
        if is_out(machine, :search_reads_inner_arenas)
            memory === arena || continue
        else
            memory.owner == task.number && is_around(arena, memory) || continue
        end
        slot.mark = mark
        push!(marked, place)
        append!(waiting, get_kept_fields(machine, slot))
    end
    moves = Pair{Int,Int}[]
    for place in marked
        slot = machine.slots[place]
        (place in words || slot.has_c_address || is_fixed(machine, place) || is_chance(machine, 0.5)) && continue
        copy = allocate!(machine, task, slot.memory, slot.kind, Base.copy(slot.fields), slot.content, slot.size, slot.twin)
        machine.slots[copy].number = slot.number
        machine.slots[copy].maker = slot.maker
        machine.slots[copy].mark = mark
        push!(moves, place => copy)
    end
    task.search = Search(arena, mark, moves)
    is_around_loan = any(block -> block.sync !== nothing && is_running(machine, block.sync.helpers), task.blocks[index:end])
    is_around_loan && count!(machine, :search_around_a_loan)
    count!(machine, index == length(task.blocks) ? :search_arena : :search_outer_arena)
    return nothing
end

"The fields that keep their values: all, but not that of a WeakRef to a value that can change."
function get_kept_fields(machine::Machine, slot::Slot)::Vector{Int}
    slot.kind === WEAK || return slot.fields
    place = slot.fields[1]
    place == 0 && return Int[]
    text = machine.slots[place]
    text.kind === TEXT || return Int[]
    if is_common(machine, slot)
        keeps = text.twin.was_copied && !is_out(machine, :weak_keeps_a_copied_text)
    else
        keeps = !is_out(machine, :weak_keeps_a_text)
    end
    return keeps ? slot.fields : Int[]
end

function correct_fields!(machine::Machine, slot::Slot, new_places::Dict{Int,Int}, is_dead)
    for (index, field) in enumerate(slot.fields)
        field == 0 && continue
        if haskey(new_places, field)
            slot.fields[index] = new_places[field]
        elseif slot.kind === WEAK && is_dead(field)
            slot.fields[index] = 0
        end
    end
    return nothing
end

"The second half: it corrects the references and frees the rest."
function finish_search!(machine::Machine, task::Worker)
    search = task.search
    task.search = nothing
    new_places = Dict(search.moves)
    covers(slot) = is_out(machine, :outer_search_empties_inner_weak) ? find_memory(slot.memory) === search.memory : is_around(search.memory, slot.memory)
    is_dead(place) = covers(machine.slots[place]) && machine.slots[place].mark != search.mark
    for slot in machine.slots
        slot.is_free || slot.mark != search.mark || correct_fields!(machine, slot, new_places, is_dead)
    end
    for (place, slot) in enumerate(machine.slots)
        slot.is_free && continue
        is_around(search.memory, slot.memory) || continue
        (slot.mark != search.mark || haskey(new_places, place)) && release!(machine, place)
    end
    is_out(machine, :arena_search_empties_the_copies) || empty!(task.copies)
    return nothing
end

"The search of the common memory. It stops all tasks, so it is one step."
function search_common!(machine::Machine)
    machine.mark += 1
    mark = machine.mark
    pinned = Set{Int}(word.place for word in machine.fixed)
    common = Int[word.place for word in machine.fixed if is_common(machine, machine.slots[word.place])]
    reached = Set{Int}()
    function read_place!(task::Worker, first_place::Int)
        waiting = Int[first_place]
        while !isempty(waiting)
            place = pop!(waiting)
            place == 0 && continue
            slot = machine.slots[place]
            if is_common(machine, slot)
                push!(common, place)
                continue
            end
            owner = find_memory(slot.memory).owner
            if owner != task.number
                is_out(machine, :common_search_reads_words_of_helpers) && continue
                read_place!(machine.tasks[owner], place)
                continue
            end
            slot.mark == mark && continue
            slot.mark = mark
            append!(waiting, get_kept_fields(machine, slot))
        end
    end
    function read_task!(task::Worker)
        task.number in reached && return
        push!(reached, task.number)
        words = Int[task.self.place]
        for block in task.blocks
            append!(words, (word.place for word in get_words(block)))
        end
        append!(words, (word.place for word in task.touched))
        task.exception === nothing || push!(words, task.exception.place)
        union!(pinned, words)
        for word in machine.fixed
            find_memory(machine.slots[word.place].memory).owner == task.number && push!(words, word.place)
        end
        if is_out(machine, :common_search_reads_words_of_helpers)
            for block in task.blocks
                block.sync === nothing || append!(words, (word.place for word in block.sync.lent))
            end
        end
        foreach(place -> read_place!(task, place), words)
    end
    foreach(task -> task.state in (:runs, :unwinds) && read_task!(task), machine.tasks)
    while true
        if isempty(common)
            is_out(machine, :lost_task_joins_for_a_fixed_value) && break
            # Each fixed value that has no mark now lies in the arena of a task that nothing can wake.
            index = findfirst(word -> machine.slots[word.place].mark != mark, machine.fixed)
            index === nothing && break
            slot = machine.slots[machine.fixed[index].place]
            is_common(machine, slot) || join!(machine, machine.tasks[find_memory(slot.memory).owner], slot.memory, machine.common)
            push!(common, machine.fixed[index].place)
            count!(machine, :join_of_a_lost_task)
        end
        place = pop!(common)
        slot = machine.slots[place]
        slot.mark == mark && continue
        slot.mark = mark
        if slot.kind === CONDITION && !is_out(machine, :common_search_reads_waiting_tasks)
            foreach(task -> task.state === :waits && task.condition === slot.twin && read_task!(task), machine.tasks)
        end
        for field in get_kept_fields(machine, slot)
            field != 0 && is_common(machine, machine.slots[field]) && push!(common, field)
        end
    end
    new_places = Dict{Int,Int}()
    live = Int[place for (place, slot) in enumerate(machine.slots) if !slot.is_free && slot.mark == mark && is_common(machine, slot)]
    for place in live
        slot = machine.slots[place]
        (place in pinned || slot.has_c_address || slot.kind === TASK || is_chance(machine, 0.6)) && continue
        copy = isempty(machine.free) ? length(push!(machine.slots, slot)) : pop!(machine.free)
        machine.slots[copy] = Slot(false, slot.kind, machine.common, slot.fields, slot.content, slot.size, slot.number, false, slot.maker, slot.twin, mark, 0)
        new_places[place] = copy
    end
    is_dead(place) = machine.slots[place].mark != mark
    for (place, slot) in enumerate(machine.slots)
        slot.is_free || slot.mark != mark || haskey(new_places, place) || correct_fields!(machine, slot, new_places, is_dead)
    end
    for (place, slot) in enumerate(machine.slots)
        !slot.is_free && (slot.mark != mark || haskey(new_places, place)) && release!(machine, place)
    end
    for task in machine.tasks
        is_out(machine, :common_search_empties_the_copies) || empty!(task.copies)
        if task.state === :waits && !(task.number in reached)
            task.state = :lost
            empty!(task.blocks)
            count!(machine, :task_lost)
        end
    end
    count!(machine, :search_common)
    return nothing
end

# ------------------------------------------------------------------------------------------------------------------- the check

function check_values(machine::Machine)
    machine.walk += 1
    walk = machine.walk
    waiting = Tuple{Int,Twin}[]
    weak = Tuple{Int,Twin}[]
    reached = Set{Int}()
    function visit(place::Int, twin::Union{Nothing,Twin}, holder::Union{Nothing,Slot})
        if place == 0 || twin === nothing
            place == 0 && twin === nothing || fail("a reference is empty in one machine only")
            return
        end
        slot = machine.slots[place]
        slot.is_free && fail("a reference leads to the free place $place ($(twin.kind))")
        slot.twin === twin || fail("place $place has another value than in Julia ($(twin.kind))")
        holder === nothing || is_around(slot.memory, holder.memory) || fail("a $(holder.kind) refers to a $(slot.kind) of a memory that ends before it")
        push!(waiting, (place, twin))
        return
    end
    function visit_task(task::Worker)
        task.number in reached && return
        push!(reached, task.number)
        words = Word[task.self]
        for block in task.blocks
            append!(words, get_words(block))
        end
        append!(words, task.touched)
        task.exception === nothing || push!(words, task.exception)
        for word in words
            visit(word.place, word.twin, nothing)
            owner = find_memory(machine.slots[word.place].memory).owner
            owner in (0, task.number, task.parent) || fail("task $(task.number) holds a value in the arena of task $owner")
        end
    end
    foreach(word -> visit(word.place, word.twin, nothing), machine.fixed)
    foreach(task -> task.state in (:runs, :unwinds) && visit_task(task), machine.tasks)
    while !isempty(waiting)
        place, twin = pop!(waiting)
        slot = machine.slots[place]
        if can_change(twin.kind)
            twin.walk == walk && twin.place != place && fail("a $(twin.kind) exists two times")
            twin.number == slot.number || fail("objectid of a $(twin.kind) is another number than before")
            twin.c_address == 0 || twin.c_address == place || fail("C has the address of the old place of a $(twin.kind)")
        elseif twin.c_address != 0
            old = machine.slots[twin.c_address]
            (old.is_free || old.twin !== twin) && fail("C has the address of a TEXT that is free")
        end
        twin.walk = walk
        twin.place = place
        slot.walk == walk && continue
        slot.walk = walk
        if twin.kind === LIST
            elements = machine.slots[slot.fields[1]]
            (elements.is_free || elements.kind !== ELEMENTS || elements.twin !== twin) && fail("the elements of a LIST are free")
            is_around(elements.memory, slot.memory) || fail("the elements of a LIST lie in a memory that ends before it")
            slot = elements
        elseif twin.kind === WEAK
            push!(weak, (place, twin))
            continue
        elseif twin.kind === CONDITION
            foreach(task -> task.state === :waits && task.condition === twin && visit_task(task), machine.tasks)
            any(task -> task.state === :lost && task.condition === twin, machine.tasks) && fail("a task is gone, but something can wake it")
        elseif twin.kind === TEXT
            slot.content == twin.content || fail("a TEXT has the contents of another one")
        end
        length(slot.fields) == length(twin.fields) || fail("a $(twin.kind) has another count of values than in Julia")
        for index in eachindex(slot.fields)
            visit(slot.fields[index], twin.fields[index], slot)
        end
    end
    for (place, twin) in weak
        target = twin.fields[1]
        slot = machine.slots[place]
        if slot.fields[1] == 0
            target === nothing && continue
            target.walk == walk && fail("a WeakRef is empty, but its $(target.kind) is in use")
            twin.fields[1] = nothing
        else
            kept = machine.slots[slot.fields[1]]
            (kept.is_free || kept.twin !== target) && fail("a WeakRef leads to a free or another value")
            is_around(kept.memory, slot.memory) || fail("a WeakRef leads to a memory that ends before it")
        end
    end
    return nothing
end

# ------------------------------------------------------------------------------------------------------- what the compiler refuses

"Is it a value that this task only reads, because it lent it or got it as a loan?"
function is_lent(machine::Machine, task::Worker, twin::Twin)::Bool
    any(lent -> lent === twin, task.lent_twins) && return true
    is_out(machine, :lent_value_is_only_read) && return false
    return any(block -> block.sync !== nothing && any(lent -> lent === twin, block.sync.lent_twins), task.blocks)
end

"The twins of the values in arenas that this place reaches."
function find_arena_twins(machine::Machine, places::Vector{Int})::Vector{Twin}
    machine.mark += 1
    twins = Twin[]
    waiting = copy(places)
    while !isempty(waiting)
        place = pop!(waiting)
        place == 0 && continue
        slot = machine.slots[place]
        (slot.mark == machine.mark || is_common(machine, slot)) && continue
        slot.mark = machine.mark
        push!(twins, slot.twin)
        append!(waiting, slot.fields)
    end
    return twins
end

"Does a helper keep a lent value that can change, when it puts this one into the common memory?"
function reaches_loan(machine::Machine, task::Worker, place::Int)::Bool
    task.parent == 0 && return false
    return any(twin -> can_change(twin.kind) && any(lent -> lent === twin, task.lent_twins), find_arena_twins(machine, Int[place]))
end

# ----------------------------------------------------------------------------------------------------------- the random programs

get_all_words(task::Worker) = Word[word for block in task.blocks for word in block.variables]

function pick_word(machine::Machine, task::Worker, is_good=word -> true)::Union{Nothing,Word}
    words = filter(is_good, get_all_words(task))
    return isempty(words) ? nothing : words[choose(machine, length(words))]
end

is_holder(word::Word) = word.twin.kind in (NODE, LIST, VARIABLE)

"A value to write into `holder`, but none that the compiler refuses for a helper."
function pick_value(machine::Machine, task::Worker, holder_is_common::Bool)::Union{Nothing,Word}
    return pick_word(machine, task, word -> !holder_is_common || !reaches_loan(machine, task, word.place))
end

function start_task!(machine::Machine, task::Worker, sync::Union{Nothing,Sync})
    is_helper = sync !== nothing
    length(count_open(machine)) >= 5 && return
    values = Word[]
    for _ in 1:choose(machine, 3)-1
        value = pick_word(machine, task, word -> !reaches_loan(machine, task, word.place))
        value === nothing && break
        place = is_out(machine, :start_brings_values) ? value.place : bring!(machine, task, value.place, machine.common)
        push!(values, Word(place, value.twin))
    end
    scoped = Word[]
    for block in task.blocks, word in block.scoped
        place = is_out(machine, :start_brings_scoped_values) ? word.place : bring!(machine, task, word.place, machine.common)
        push!(scoped, Word(place, word.twin))
    end
    number = length(machine.tasks) + 1
    twin = Twin(TASK, Union{Nothing,Twin}[nothing, nothing], 0)
    self = Word(allocate!(machine, task, machine.common, TASK, Int[0, 0], 0, 16, twin), twin)
    lent_twins = Twin[]
    if is_helper
        for _ in 1:choose(machine, 2)
            value = pick_word(machine, task, word -> !is_common(machine, machine.slots[word.place]))
            value === nothing && break
            push!(values, Word(value.place, value.twin))
            push!(sync.lent, Word(value.place, value.twin))
            append!(lent_twins, find_arena_twins(machine, Int[value.place]))
        end
        append!(sync.lent_twins, lent_twins)
        push!(sync.helpers, number)
    end
    base = is_helper ? find_innermost(task) : machine.common
    has_arena = is_helper ? !is_out(machine, :helper_has_an_arena) : is_chance(machine, 0.6)
    is_helper && !has_arena && (base = machine.common)
    arena = has_arena ? Memory(base, number, nothing) : nothing
    block = Block(machine.next_block += 1, has_arena, arena, 0, nothing, values, scoped, nothing, Int[])
    push!(machine.tasks, Worker(number, base, Block[block], self, nothing, Word[], Dict{Int,Int}(), :runs, nothing, 0, false, nothing,
                                is_helper ? task.number : 0, lent_twins))
    keep_word!(machine, task, Word(self.place, twin))
    count!(machine, is_helper ? :helper_started : :task_started)
    note!(machine, "    starts task $number", is_helper ? " as a helper" : "", " with ", [word.place for word in values])
    return
end

count_open(machine::Machine) = filter(task -> task.state in (:runs, :unwinds, :waits), machine.tasks)

function throw_exception!(machine::Machine, task::Worker, word::Word)
    task.exception = word
    task.state = :unwinds
    task.unwinds_to = choose(machine, length(task.blocks) + 1) - 1
    task.catches_inside = is_chance(machine, 0.3)
    task.blocks[end].beside = nothing
    count!(machine, :throw)
    unwind!(machine, task)
    return nothing
end

is_running(machine::Machine, helpers::Vector{Int}) = any(number -> machine.tasks[number].state !== :ended, helpers)

"Leaves the blocks up to the `catch`. It waits at a `@sync` whose helpers still run."
function unwind!(machine::Machine, task::Worker)
    while true
        block = task.blocks[end]
        is_last = length(task.blocks) == task.unwinds_to
        is_last && task.catches_inside && break
        if block.sync !== nothing
            if is_running(machine, block.sync.helpers)
                if is_out(machine, :sync_waits_itself)
                    append!(block.late_helpers, block.sync.helpers)
                elseif !is_out(machine, :sync_waits_after_an_error)
                    count!(machine, :wait_after_an_error)
                    return nothing
                end
            end
            block.sync = nothing
        end
        is_last && break
        is_running(machine, block.late_helpers) && return nothing
        word = task.exception
        if length(task.blocks) == 1
            end_task!(machine, task, word, true)
            return nothing
        end
        end_block!(machine, task, word, nothing)
        task.blocks[end].beside = nothing
    end
    task.state = :runs
    keep_word!(machine, task, Word(task.exception.place, task.exception.twin))
    return nothing
end

const OPERATIONS = [
    :make_node => 14, :make_list => 5, :make_variable => 4, :make_text => 9, :make_record => 6, :make_weak => 5, :make_condition => 2,
    :write => 22, :push => 8, :read => 14, :forget => 8, :touch => 3, :number => 3, :fix => 1, :unfix => 1, :give_to_c => 2,
    :open_block => 7, :end_block => 6, :open_beside => 5, :close_beside => 4, :open_scoped => 3, :close_scoped => 2,
    :start_task => 3, :open_sync => 5, :start_helper => 9, :close_sync => 5, :fetch => 3, :wait => 2, :notify => 4, :throw => 3, :end_task => 2,
    :search_arena => 7, :search_common => 4,
]

"The mix of one program: some operations are rare in it, and some come often."
choose_mix(random) = Symbol[name for (name, weight) in OPERATIONS for _ in 1:weight*rand(random, (0, 0, 1, 1, 2, 3, 8))]

function run_operation!(machine::Machine, task::Worker, operation::Symbol)
    block = task.blocks[end]
    values(count) = Union{Nothing,Word}[is_chance(machine, 0.2) ? nothing : pick_value(machine, task, block.beside !== nothing) for _ in 1:count]
    if operation === :make_node
        keep_word!(machine, task, make_value!(machine, task, NODE, values(2), 32))
    elseif operation === :make_list
        keep_word!(machine, task, make_value!(machine, task, LIST, Union{Nothing,Word}[word for word in values(choose(machine, 3) - 1) if word !== nothing], 16))
    elseif operation === :make_variable
        keep_word!(machine, task, make_value!(machine, task, VARIABLE, Union{Nothing,Word}[nothing], 16))
    elseif operation === :make_text
        keep_word!(machine, task, make_value!(machine, task, TEXT, Union{Nothing,Word}[], (SHORT, SHORT, MIDDLE, LONG)[choose(machine, 4)]))
    elseif operation === :make_record
        is_small(word) = word.twin.kind in (TEXT, RECORD) || is_chance(machine, 0.3)
        fields = Union{Nothing,Word}[pick_word(machine, task, word -> is_small(word) && !(block.beside !== nothing && reaches_loan(machine, task, word.place))) for _ in 1:2]
        keep_word!(machine, task, make_value!(machine, task, RECORD, fields, 16))
    elseif operation === :make_weak
        value = pick_word(machine, task, word -> word.twin.kind in (NODE, LIST, TEXT) && !(block.beside !== nothing && reaches_loan(machine, task, word.place)))
        value === nothing && return
        keep_word!(machine, task, make_value!(machine, task, WEAK, Union{Nothing,Word}[value], 16))
        # Often the variables go, and then only the WeakRef names the value.
        is_chance(machine, 0.5) && foreach(other -> filter!(word -> word.twin !== value.twin, other.variables), task.blocks)
    elseif operation === :make_condition
        block.beside === nothing && keep_word!(machine, task, make_value!(machine, task, CONDITION, Union{Nothing,Word}[], 16; memory=machine.common))
    elseif operation === :write || operation === :push
        holder = pick_word(machine, task, word -> is_holder(word) && (operation === :write || word.twin.kind === LIST) && !is_lent(machine, task, word.twin))
        holder === nothing && return
        holder_slot = machine.slots[holder.place]
        value = pick_value(machine, task, find_memory(holder_slot.memory).owner != task.number)
        if operation === :push
            value === nothing || push_element!(machine, task, holder, value)
        else
            count = length(holder.twin.fields)
            count == 0 && return
            write_field!(machine, task, holder, choose(machine, count), is_chance(machine, 0.15) ? nothing : value)
        end
        note!(machine, "    ", operation, " ", holder.place, " <- ", value === nothing ? 0 : value.place)
    elseif operation === :read
        wants_weak = is_chance(machine, 0.2)
        holder = pick_word(machine, task, word -> !isempty(word.twin.fields) && (!wants_weak || word.twin.kind === WEAK))
        holder === nothing && return
        slot = machine.slots[get_holding_place(machine, holder.place)]
        index = choose(machine, length(slot.fields))
        slot.fields[index] == 0 || keep_word!(machine, task, Word(slot.fields[index], machine.slots[slot.fields[index]].twin))
    elseif operation === :forget
        variables = task.blocks[choose(machine, length(task.blocks))].variables
        isempty(variables) || deleteat!(variables, choose(machine, length(variables)))
    elseif operation === :touch
        value = pick_word(machine, task, word -> word.twin.kind === NODE && !is_lent(machine, task, word.twin))
        if value === nothing || length(task.touched) > 2
            empty!(task.touched)
        else
            push!(task.touched, Word(value.place, value.twin))
        end
    elseif operation === :number
        value = pick_word(machine, task, word -> can_change(word.twin.kind))
        value === nothing && return
        value.twin.number == 0 && (value.twin.number = machine.slots[value.place].number = (machine.next_number += 1))
    elseif operation === :fix
        value = pick_word(machine, task, word -> word.twin.kind in (NODE, TEXT) && !word.twin.was_copied)
        value === nothing || is_fixed(machine, value.place) || push!(machine.fixed, Word(value.place, value.twin))
    elseif operation === :unfix
        value = pick_word(machine, task, word -> any(fixed -> fixed.twin === word.twin, machine.fixed))
        value === nothing && return
        is_fixed(machine, value.place) || fail("free_address! gets a value that is not fixed")
        filter!(word -> word.place != value.place, machine.fixed)
    elseif operation === :give_to_c
        value = pick_word(machine, task, word -> word.twin.kind in (NODE, TEXT) && !word.twin.was_copied && word.twin.c_address == 0)
        value === nothing && return
        machine.slots[value.place].has_c_address = true
        value.twin.c_address = value.place
    elseif operation === :open_block
        length(task.blocks) >= 4 && return
        parent = is_out(machine, :arena_lies_in_the_innermost_one) ? find_room(machine, task) : find_innermost(task)
        push!(task.blocks, Block(machine.next_block += 1, true, Memory(parent, task.number, nothing), 0, nothing, Word[], Word[], nothing, Int[]))
        count!(machine, :block_opened)
    elseif operation === :end_block
        (length(task.blocks) == 1 || block.sync !== nothing || block.beside !== nothing || is_running(machine, block.late_helpers)) && return
        value = isempty(block.variables) ? nothing : block.variables[choose(machine, length(block.variables))]
        word = value === nothing ? nothing : Word(value.place, value.twin)
        end_block!(machine, task, word, nothing)
        word === nothing || keep_word!(machine, task, word)
    elseif operation === :open_beside
        block.beside === nothing || return
        refuses = !is_out(machine, :refuses_beside_a_lent_value)
        container = pick_word(machine, task, word -> is_holder(word) && !(refuses && is_lent(machine, task, word.twin)))
        container === nothing || (block.beside = find_memory(machine.slots[container.place].memory))
    elseif operation === :close_beside
        block.beside = nothing
    elseif operation === :open_scoped
        value = pick_word(machine, task, word -> task.parent == 0 || !reaches_loan(machine, task, word.place))
        value === nothing || length(block.scoped) > 2 || push!(block.scoped, Word(value.place, value.twin))
    elseif operation === :close_scoped
        isempty(block.scoped) || pop!(block.scoped)
    elseif operation === :start_task
        task.parent == 0 && start_task!(machine, task, nothing)
    elseif operation === :open_sync
        task.parent == 0 && block.sync === nothing && block.wants_arena && (block.sync = Sync(Int[], Word[], Twin[]))
    elseif operation === :start_helper
        sync = block.sync
        if sync === nothing && is_out(machine, :lends_only_in_its_own_block)
            for outer in task.blocks
                sync = something(outer.sync, Some(sync))
            end
        end
        sync === nothing || start_task!(machine, task, sync)
    elseif operation === :close_sync
        sync = block.sync
        (sync === nothing || is_running(machine, sync.helpers)) && return
        block.sync = nothing
        for number in sync.helpers
            self = machine.tasks[number].self
            slot = machine.slots[self.place]
            (slot.is_free || slot.twin !== self.twin || self.twin.fields[2] === nothing) && continue
            count!(machine, :helper_error_thrown)
            throw_exception!(machine, task, Word(slot.fields[2], self.twin.fields[2]))
            break
        end
    elseif operation === :fetch
        value = pick_word(machine, task, word -> word.twin.kind === TASK && word.twin.fields[1] !== nothing)
        value === nothing && return
        place = machine.slots[value.place].fields[1]
        twin = value.twin.fields[1]
        if is_out(machine, :result_is_copied_once) && machine.slots[place].kind === NODE
            slot = machine.slots[place]
            place = allocate!(machine, task, machine.common, NODE, copy(slot.fields), 0, slot.size, twin)
            machine.slots[place].number = slot.number
        end
        keep_word!(machine, task, Word(place, twin))
        count!(machine, :fetch)
    elseif operation === :wait
        condition = pick_word(machine, task, word -> word.twin.kind === CONDITION)
        (condition === nothing || task.parent != 0 || length(count_open(machine)) < 2) && return
        any(other -> other.sync !== nothing, task.blocks) && return
        task.state = :waits
        task.condition = condition.twin
        count!(machine, :wait)
    elseif operation === :notify
        condition = pick_word(machine, task, word -> word.twin.kind === CONDITION)
        value = pick_value(machine, task, true)
        (condition === nothing || value === nothing) && return
        for other in machine.tasks
            other.state === :waits && other.condition === condition.twin || continue
            place = is_out(machine, :notify_brings_the_value) ? value.place : bring!(machine, task, value.place, machine.common)
            other.state = :runs
            other.condition = nothing
            keep_word!(machine, other, Word(place, value.twin))
            count!(machine, :notify)
        end
    elseif operation === :throw
        block.beside = nothing
        throw_exception!(machine, task, make_value!(machine, task, NODE, values(2), 32))
    elseif operation === :end_task
        (task.number == 1 || any(other -> other.sync !== nothing || is_running(machine, other.late_helpers), task.blocks)) && return
        value = pick_word(machine, task, word -> !reaches_loan(machine, task, word.place))
        value === nothing && return
        block.beside = nothing
        end_task!(machine, task, Word(value.place, value.twin), false)
    elseif operation === :search_arena
        indexes = [index for (index, other) in enumerate(task.blocks) if other.arena !== nothing && other.arena.joined === nothing]
        isempty(indexes) && return
        index = is_chance(machine, 0.4) ? indexes[end] : indexes[choose(machine, length(indexes))]
        can_search(machine, task, index) || return
        start_search!(machine, task, index)
        is_chance(machine, 0.6) && finish_search!(machine, task)
    elseif operation === :search_common
        any(other -> other.search !== nothing, machine.tasks) && !is_out(machine, :common_search_waits) && return
        search_common!(machine)
    end
    return
end

function make_machine(seed::Int, fault::Symbol, has_trace::Bool)::Machine
    common = Memory(nothing, 0, nothing)
    machine = Machine(fault, Xoshiro(seed), common, Slot[], Int[], Worker[], Word[], 0, 1, 0, 0, Dict{Symbol,Int}(), has_trace ? String[] : nothing)
    twin = Twin(TASK, Union{Nothing,Twin}[nothing, nothing], 0)
    block = Block(1, false, nothing, 0, nothing, Word[], Word[], nothing, Int[])
    main = Worker(1, common, Block[block], Word(1, twin), nothing, Word[], Dict{Int,Int}(), :runs, nothing, 0, false, nothing, 0, Twin[])
    main.self = Word(allocate!(machine, main, common, TASK, Int[0, 0], 0, 16, twin), twin)
    push!(machine.tasks, main)
    keep_word!(machine, main, make_value!(machine, main, NODE, Union{Nothing,Word}[nothing, nothing], 32))
    keep_word!(machine, main, make_value!(machine, main, LIST, Union{Nothing,Word}[], 16))
    keep_word!(machine, main, make_value!(machine, main, CONDITION, Union{Nothing,Word}[], 16))
    return machine
end

"Runs one random program. The answer is the number of its steps, or the text of the broken rule."
function run_program(seed::Int, fault::Symbol; has_trace::Bool=false)
    machine = make_machine(seed, fault, has_trace)
    step = 0
    mix = choose_mix(machine.random)
    try
        for _ in 1:(100, 160, 400)[choose(machine, 3)]
            step += 1
            tasks = filter(task -> task.state in (:runs, :unwinds), machine.tasks)
            isempty(tasks) && break
            task = tasks[choose(machine, length(tasks))]
            pass = task.search === nothing && task.state === :runs
            operation = task.search !== nothing ? :finish_search : task.state === :unwinds ? :unwind : mix[choose(machine, length(mix))]
            note!(machine, step, ": task ", task.number, " ", operation, " in block ", length(task.blocks))
            pass && pass_check!(machine, task)
            if operation === :finish_search
                finish_search!(machine, task)
            elseif operation === :unwind
                unwind!(machine, task)
            else
                run_operation!(machine, task, operation)
            end
            check_values(machine)
        end
    catch exception
        exception isa RuleBroken || (exception isa BoundsError && fault !== :none) || (println("seed $seed, step $step"); rethrow())
        return machine, step, exception isa RuleBroken ? exception.text : "a reference leads to no place"
    end
    return machine, step, nothing
end

# ----------------------------------------------------------------------------------------------------------------------- the runs

function run_many(first_seed::Int, count::Int, fault::Symbol)
    events = Dict{Symbol,Int}()
    failures = Tuple{Int,Int,String}[]
    steps = Threads.Atomic{Int}(0)
    guard = ReentrantLock()
    next = Threads.Atomic{Int}(0)
    @sync for _ in 1:Threads.nthreads()
        Threads.@spawn begin
            own_events = Dict{Symbol,Int}()
            while true
                index = Threads.atomic_add!(next, 1)
                (index >= count || (fault !== :none && !isempty(failures))) && break
                machine, step, text = run_program(first_seed + index, fault)
                # A program shows the fault only when it passes with all rules.
                text === nothing || fault === :none || run_program(first_seed + index, :none)[3] === nothing || (text = nothing)
                Threads.atomic_add!(steps, step)
                mergewith!(+, own_events, machine.events)
                text === nothing || @lock guard push!(failures, (step, first_seed + index, text))
            end
            @lock guard mergewith!(+, events, own_events)
        end
    end
    return min(next[], count), steps[], events, sort!(failures)
end

function main(arguments::Vector{String})
    command = isempty(arguments) ? "hold" : arguments[1]
    if command == "show"
        fault = length(arguments) > 2 ? Symbol(arguments[3]) : :none
        machine, step, text = run_program(parse(Int, arguments[2]), fault; has_trace=true)
        foreach(println, machine.trace)
        println(text === nothing ? "$step steps, and each rule holds" : "BROKEN at step $step: $text")
        return 0
    end
    count = length(arguments) > 1 ? parse(Int, arguments[2]) : 2_000
    if command == "hold"
        first_seed = length(arguments) > 2 ? parse(Int, arguments[3]) : 1
        seconds = @elapsed runs, steps, events, failures = run_many(first_seed, count, :none)
        println("$runs random programs, $steps steps, $(round(seconds; digits=1)) s, $(length(failures)) failures")
        foreach(event -> println("  ", rpad(event.first, 24), event.second), sort!(collect(events); by=first))
        foreach(failure -> println("  step $(failure[1]), seed $(failure[2]): $(failure[3])"), first(failures, 12))
        return isempty(failures) ? 0 : 1
    end
    missed = 0
    for (rule, text) in RULES
        seconds = @elapsed runs, steps, events, failures = run_many(1, count, rule)
        missed += isempty(failures)
        answer = isempty(failures) ? "NOT FOUND in $runs programs" : "found after $(lpad(runs, 5)) programs, seed $(failures[1][2]): $(failures[1][3])"
        println(rpad(rule, 40), answer, "  ($(round(seconds; digits=1)) s)")
    end
    println("$(length(RULES)) rules taken out, $missed faults not found")
    return missed == 0 ? 0 : 1
end

abspath(PROGRAM_FILE) == @__FILE__() && exit(main(ARGS))
