# The table of the calls behind a block of the code file, and the comparison of the sizes of the frames in a file of `giulia build` with it.

load_helpers("NewServerUse", "StoreUse")

function read_packed_number(table)
    number, shift = 0, 0
    while true
        byte = read(table, UInt8)
        number |= Int(byte & 0x7f) << shift
        byte < 0x80 && return number
        shift += 7
    end
end

"The table of a block: the place of each row with one more than the words between the stack pointer and the return address, and the place of each call with its chain."
function read_call_table(block)
    size, frame_size = Int.(reinterpret(UInt32, block[1:8]))
    table = IOBuffer(block[9+size+frame_size:end])
    read_rows(read_value) = (place = 0; [(place += read_packed_number(table), read_value()) for _ in 1:read_packed_number(table)])
    read_chain() = (copies = [(read_packed_number(table), read_packed_number(table)) for _ in 1:read_packed_number(table)]; (read_packed_number(table), copies))
    frames, calls = read_rows(() -> read_packed_number(table)), read_rows(read_chain)
    @test eof(table)
    return (; size, frames, calls)
end

"""
The blocks of a file of `giulia build`, and then the code that calls the start function: for each one its code, and its sizes in the form of `server/FrameSizes.gl`. A size
has its place in the block, and whether the frame of a function starts there.
"""
function read_frame_sizes(path)
    bytes = read(path)
    read_words(place, count) = collect(reinterpret(Int, bytes[place+1:place+8*count]))
    list = only(read_words(length(bytes) - 16, 1))
    _, block_count, _, start_caller, _, code_place, code_size, source_size, condition_size, _, _, end_text_count, _, frame_size = read_words(list, 14)
    entries = [read_words(list + 14 * 8, 2 * block_count)[2:2:end]; start_caller]
    place = list + 14 * 8 + 16 * (block_count + end_text_count)
    name_count = only(read_words(place, 1))
    place += 8
    for _ in 1:name_count
        place += 16 + last(read_words(place, 2))
    end
    place += source_size + condition_size
    others = IOBuffer(bytes[place+1:place+frame_size])
    ends = [entries[2:end] .& 0xffffffff; code_size]
    blocks = map(entries, ends) do entry, last_place
        number = entry >> 32
        sizes = [(; place = 0, size = number >> 2, starts = number & 2 != 0)]
        while isodd(number)
            number = read_packed_number(others)
            kind = number >> 1 & 3
            other = kind == 3 ? read_packed_number(others) : 0
            size = (last(sizes).size + 1, first(sizes).size, 2, other >> 1)[kind+1]
            push!(sizes, (; place = last(sizes).place + number >> 3, size, starts = kind == 2 || isodd(other)))
        end
        return (; code = bytes[code_place+(entry&0xffffffff)+1:code_place+last_place], sizes)
    end
    @test eof(others)
    return blocks
end

"The size of the frame at an instruction that is no call, as `find_running_size` of `runtime/FrameSizes.h` finds it."
function find_running_size(code, row, place)
    row.starts || return row.size
    size, next = 1, row.place
    while next < place
        code[next+1] == 0x41 && (next += 1)
        next == place && break
        code[next+1] & 0xf8 == 0x50 || return row.size
        size, next = size + 1, next + 1
    end
    return size
end

"""
Compare the sizes of the frames in a file of `giulia build` with all rows of the tables in its store, at each byte of the code. Return the count of the places that a call can
have, and a text for each place with another size. A size at a call is even. The size between the pushes at the start of a function and the subtraction behind them
belongs to no call, and neither does the size 1 behind an instruction that returns.
"""
function compare_frame_sizes(path, folder)
    drop_zeros(code) = code[1:something(findlast(!iszero, code), 0)]
    bytes = read(get_code_path(folder))
    blocks = [bytes[place-7:place+size] for (place, size) in run_store_query(folder, "SELECT place, size FROM code")]
    stored = Dict(drop_zeros(get_block_code(block)) => block for block in blocks)
    count, faults = 0, String[]
    for (number, (; code, sizes)) in enumerate(read_frame_sizes(path))
        rows = read_call_table(stored[drop_zeros(code)]).frames
        note(place, found, expected) = push!(faults, "block $number, place $place: the size $found, and the table has $expected")
        for (index, (first_place, size)) in enumerate(rows)
            next_place, next_size = index < length(rows) ? rows[index+1] : (length(code), 0)
            find_size(place) = sizes[findlast(row -> row.place <= place, sizes)]
            if size != 1 || first_place == 0
                found = find_running_size(code, find_size(first_place), first_place)
                found == size || note(first_place, found, size)
            end
            iseven(size) && !(next_size > size && next_place <= first_place + 7) || continue
            for place in first_place:next_place-1
                count += 1
                found = find_size(place).size
                found == size || note(place, found, size)
            end
        end
    end
    return count, faults
end
