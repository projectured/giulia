# Makes machine code and puts it into the code file, one time for each key. Many agents can ask for
# code at the same time. A task that makes code does not hold the lock of the store.

"The number of each slot in the program table. The numbers never change in a store."
const SlotNumbers = Dict{String,Int}

function make_compile_work(store::Store, checked::CheckedProgram, key::String, slot::String, kind::Int = Compiler.ASK_CODE)
    text, names = @lock COMPILER_LOCK begin
        text, names = get_llvm_text(use_questions!(checked), slot, kind)
        Compiler.fill_slot_numbers(text, [get_slot_number!(store, name) for name in names]), names
    end
    return CompileWork(key, () -> text, Base.Event(), nothing)
end

make_compile_work(::Store, ::CheckedProgram, key::String, signature::SignatureInput) =
    (text = get_llvm_text(signature); CompileWork(key, () -> text, Base.Event(), nothing))

"""
The place of the machine code with a key in the code file, or `nothing`.
"""
function find_code(store::Store, key::String)
    offset = get(store.code_offsets, key, nothing)
    offset === nothing || return offset
    rows = run_query!(store.database, "SELECT offset FROM code WHERE key = ?", key)
    return isempty(rows) ? nothing : store.code_offsets[key] = only(only(rows))::Int
end

"""
Put a block with its size and the table of its calls, as `make_stored_block` gives it, into the first place of the code file that is large enough. Return
the offset of its code.
"""
function add_code!(store::Store, key::String, block::Vector{UInt8})
    isempty(store.free_places) && append!(store.free_places, find_free_places(store))
    size = round_to_alignment(length(block))
    index = findfirst(place -> length(place) >= size, store.free_places)::Int
    place = store.free_places[index]
    start = first(place)
    length(place) == size ? deleteat!(store.free_places, index) : (store.free_places[index] = start+size:last(place))
    seek(store.code_file, start)
    write(store.code_file, block)
    flush(store.code_file)
    offset = start + BLOCK_START_SIZE
    run_query!(store.database, "INSERT INTO code VALUES (?, ?, ?, ?)", key, offset, length(block) - BLOCK_START_SIZE, bytes2hex(sha256(block)))
    return store.code_offsets[key] = offset
end

round_to_alignment(size::Int) = BLOCK_ALIGNMENT * cld(size, BLOCK_ALIGNMENT)

"The parts of the code file without code, in their order. The last one goes on behind the end of the file. Each one starts with the size of a block."
function find_free_places(store::Store)
    places = UnitRange{Int}[]
    start = BLOCK_ALIGNMENT - BLOCK_START_SIZE
    for (offset, size) in run_query!(store.database, "SELECT offset, size FROM code ORDER BY offset")
        start < offset - BLOCK_START_SIZE && push!(places, start:offset-BLOCK_START_SIZE-1)
        start = offset - BLOCK_START_SIZE + round_to_alignment(BLOCK_START_SIZE + size)
    end
    return push!(places, start:typemax(Int)÷2)
end

# After a loss of power, the database can know code that did not reach the code file. The compiler
# makes this code again.
function remove_damaged_code!(store::Store)
    for (key, offset, size, hash) in run_query!(store.database, "SELECT key, offset, size, hash FROM code")
        seek(store.code_file, offset - BLOCK_START_SIZE)
        bytes2hex(sha256(read(store.code_file, BLOCK_START_SIZE + size))) == hash || run_query!(store.database, "DELETE FROM code WHERE key = ?", key)
    end
end

"""
Get the machine code of the functions in some slots of a checked program, and of the code that calls the functions of
some signatures from outside. Make what the store does not have, or wait for another task that makes it now. The
caller must call `release_code!` with the result.
"""
function use_code!(store::Store, checked::CheckedProgram, slots, signatures::Vector{SignatureInput} = SignatureInput[])
    sources = Pair{String,Any}[]
    foreach(slot -> push!(sources, checked.keys[slot] => slot), slots)
    foreach(signature -> push!(sources, compute_key(signature) => signature), signatures)
    return use_sources!(store, checked, sources)
end

"""
Do the same for keys with their sources. A source is a slot, a signature, or another value that has a method of
`make_compile_work` and of `add_offset!`.
"""
function use_sources!(store::Store, checked::CheckedProgram, sources::Vector{Pair{String,Any}})
    use = CodeUse(Set(first.(sources)), Dict(), [], [])
    get_target()                       # an error of LLVM itself comes here, before another task waits for this one
    own_works, awaited_works = CompileWork[], CompileWork[]
    try
        @lock store.lock begin
            push!(store.code_uses, use)
            for (key, source) in sources
                find_code(store, key) === nothing || continue
                work = get!(store.compile_works, key) do
                    source isa String && push!(use.compiled, source)
                    push!(own_works, make_compile_work(store, checked, key, source))[end]
                end
                push!(awaited_works, work)
            end
        end
        start_works(own_works)
        foreach(work -> wait(work.done), awaited_works)
        # The good code stays in the store also when other code is missing, so the next request does not make it again.
        failed = Dict(work.key => work.result for work in awaited_works if work.result isa Exception)
        change_store!(store) do
            foreach(work -> haskey(failed, work.key) || find_code(store, work.key) !== nothing || add_code!(store, work.key, work.result), awaited_works)
            isempty(failed) && foreach(((key, source),) -> add_offset!(use, source, find_code(store, key)::Int), sources)
        end
        isempty(failed) || throw(make_code_exception(checked, use, sources, failed))
        return use
    catch
        release_code!(store, use)
        rethrow()
    finally
        @lock store.lock foreach(work -> delete!(store.compile_works, work.key), own_works)
    end
end

"The exception about the code that could not be made. It names the first function without code."
function make_code_exception(checked::CheckedProgram, use::CodeUse, sources::Vector{Pair{String,Any}}, failed::Dict{String,<:Any})
    key, source = sources[findfirst(((key, _),) -> haskey(failed, key), sources)]
    name = source isa SignatureInput ? "the code that calls a test" : show_names(checked, source isa String ? source : source.slot)
    others = length(failed) == 1 ? "" : "; the machine code of $(length(failed) - 1) more could not be made"
    compiled = filter(slot -> !haskey(failed, checked.keys[slot]), use.compiled)
    reason = sprint(showerror, failed[key])
    start = startswith(reason, SECTION_REASON) ? NO_BLOCK_START : "the machine code of "
    return MachineCodeException(string(start, name, ": ", reason, others), Set(keys(failed)), compiled)
end

add_offset!(use::CodeUse, slot::String, offset::Int) = use.offsets[slot] = offset
add_offset!(use::CodeUse, ::SignatureInput, offset::Int) = push!(use.callers, offset)

release_code!(store::Store, use::CodeUse) = @lock store.lock delete!(store.code_uses, use)

"Make the code on all threads. The works of other agents get their turn after each function."
function start_works(works::Vector{CompileWork})
    next_index = Threads.Atomic{Int}(1)
    for _ in 1:min(length(works), Threads.nthreads(:default))
        errormonitor(Threads.@spawn with_target_machine() do machine
            while (index = Threads.atomic_add!(next_index, 1)) <= length(works)
                work = works[index]
                work.result = try
                    compile_stored_block(work.write_text(), machine)
                catch exception
                    exception
                end
                notify(work.done)
                yield()
            end
        end)
    end
end
