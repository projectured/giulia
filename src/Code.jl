# Makes the machine code of functions and puts it into the code file, one time for each key.

"""
The place of the machine code of a function in the code file, or `nothing`.
"""
function find_code(store::Store, key::String)
    offset = get(store.code_offsets, key, nothing)
    offset === nothing || return offset
    rows = run_query!(store.database, "SELECT offset FROM code WHERE key = ?", key)
    return isempty(rows) ? nothing : store.code_offsets[key] = only(only(rows))::Int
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

"""
Make sure that the store has the machine code of functions of a checked program. Return the offset of
each function in the code file, and the slots of those that the compiler made now.
"""
function compile_functions!(store::Store, checked::CheckedProgram, slots)
    offsets = Dict{String,Int}()
    compiled = String[]
    change_store!(store) do
        for slot in slots
            key = checked.keys[slot]
            offset = find_code(store, key)
            if offset === nothing
                input = make_compile_input(checked.program, checked.checks, slot)
                slot_numbers = SlotNumbers(name => get_slot_number!(store, name) for name in (slot, values(input.called_slots)...))
                offset = add_code!(store, key, make_code_block(compile_llvm_text(write_llvm_function(input, slot_numbers))))
                push!(compiled, slot)
            end
            offsets[slot] = offset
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
    key = compute_key(input)
    return change_store!(store) do
        @something find_code(store, key) add_code!(store, key, make_code_block(compile_llvm_text(write_llvm_signature(input))))
    end
end
