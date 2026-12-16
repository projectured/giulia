# Makes the machine code of functions and puts it into the code file, one time for each key.

"""
The place of the machine code of a function in the code file, or `nothing`.
"""
function find_code(store::Store, key::String)
    rows = run_query!(store.database, "SELECT offset FROM code WHERE key = ?", key)
    return isempty(rows) ? nothing : only(only(rows))::Int
end

"Put a block at the end of the code file. Return its offset."
function add_code!(store::Store, key::String, block::Vector{UInt8})
    last_end = only(only(run_query!(store.database, "SELECT MAX(offset + size) FROM code")))
    offset = BLOCK_ALIGNMENT * cld(something(last_end, 0), BLOCK_ALIGNMENT)
    seek(store.code_file, offset)
    write(store.code_file, block)
    flush(store.code_file)
    run_query!(store.database, "INSERT INTO code VALUES (?, ?, ?, ?)", key, offset, length(block), bytes2hex(sha256(block)))
    return offset
end

# After a loss of power, the database can know code that did not reach the code file. The compiler
# makes this code again.
function remove_damaged_code!(store::Store)
    for (key, offset, size, hash) in run_query!(store.database, "SELECT key, offset, size, hash FROM code")
        seek(store.code_file, offset)
        bytes2hex(sha256(read(store.code_file, size))) == hash || run_query!(store.database, "DELETE FROM code WHERE key = ?", key)
    end
end

function get_code!(store::Store, input, make_text::Function)
    key = compute_key(input)
    offset = find_code(store, key)
    offset === nothing || return offset, false
    return add_code!(store, key, make_code_block(compile_llvm_text(make_text()))), true
end

"""
Make sure that the store has the machine code of functions of a checked program. Return the offset of
each function in the code file, and the slots of those that the compiler made now.
"""
function compile_functions!(store::Store, program::Program, checks::Dict{String,Check}, slots)
    offsets = Dict{String,Int}()
    compiled = String[]
    run_transaction!(store.database) do
        for slot in slots
            input = make_compile_input(program, checks, slot)
            called_slots = values(input.called_slots)
            slot_numbers = SlotNumbers(name => get_slot_number!(store, name) for name in Iterators.flatten(((slot,), called_slots)))
            offsets[slot], is_new = get_code!(store, input, () -> write_llvm_function(input, slot_numbers))
            is_new && push!(compiled, slot)
        end
    end
    return offsets, compiled
end

"""
Make sure that the store has the code that calls a function of a signature from outside. Return its
offset in the code file.
"""
function compile_signature!(store::Store, program::Program, argument_types::Vector{String}, result_type::String)
    input = make_signature_input(program, argument_types, result_type)
    return run_transaction!(store.database) do
        first(get_code!(store, input, () -> write_llvm_signature(input)))
    end
end
