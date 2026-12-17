# Makes the server, which is a program in the folders `compiler` and `server`: the executable `giulia`, and beside it the folder `seed`
# with the machine code.

const SERVER_FILES = ["System", "Sha256", "Json", "Database", "NumberMap", "Sort", "Store", "ProgramStore", "StoredQuestion", "StoredThing", "StoreWrite", "OpenProgram",
                      "Library", "Llvm", "CodeBlock", "Code", "TestRun", "ShowAnswer", "EditAnswer", "MergeAnswer", "QueryAnswer", "ProgramRun", "Explanation", "SaveAnswer", "LoadAnswer", "Collect", "BranchAnswer", "Keeper", "Server", "Usage", "Command"]
# The files that make a block of machine code from a text for LLVM. A block holds only for their version.
const BLOCK_FILES = ["Llvm", "CodeBlock"]
const SERVER_FOLDER = joinpath(dirname(@__DIR__), "server")

# The functions of the compiler have the slots before this one, so that a new one changes no number of the server.
const FIRST_SERVER_SLOT = 2049

# The server keeps no text, array or struct between two events, so its state holds only numbers.
const SERVER_STATE = "ServerState"

# The server has a store in the place of these files.
const COMPILER_PATHS = [joinpath(CompilerInJulia.FOLDER, "$file.gl") for file in CompilerInJulia.FILES if !(file in ("EmptyStore", "NoStore"))]

"The source of the server. `starts` has the first byte of each file, and its path."
function read_server_source()
    paths = [COMPILER_PATHS; [joinpath(SERVER_FOLDER, "$file.gl") for file in SERVER_FILES]]
    source, starts = IOBuffer(), Pair{Int,String}[]
    for path in paths
        push!(starts, position(source) + 1 => path)
        write(source, read(path, String), '\n')
    end
    return String(take!(source)), starts
end

function find_source_line(source::String, starts::Vector{Pair{Int,String}}, place::Int)
    first_place, path = starts[findlast(((start, _),) -> start <= place, starts)]
    return string(relpath(path, dirname(@__DIR__)), ':', 1 + count(==(UInt8('\n')), codeunits(source)[first_place:place-1]))
end

"""
Put the server into a folder. The folder also keeps what makes the next call fast: the code of each function, and the number of each slot.
"""
build_server(folder::String) = with_folder_lock(() -> write_server(folder), folder)

"Call a function while no other process builds into a folder."
function with_folder_lock(action::Function, folder::String)
    mkpath(folder)
    open(joinpath(folder, "lock"), "w") do file
        (@ccall flock(fd(file)::Cint, 2::Cint)::Cint) == 0 || error("can not lock the folder $folder")
        action()
    end
end

function write_server(folder::String)
    mkpath(joinpath(folder, "seed"))
    mkpath(joinpath(folder, "blocks"))
    build_runtime(joinpath(folder, "giulia"))
    source, starts = read_server_source()
    program = check_server(source, starts)
    slots = [program.names.texts[slot] for slot in list_server_slots(program)]
    compiler_source = join((read(path, String) for path in COMPILER_PATHS), '\n')
    parts = Set(program.names.texts[definition.slot] for definition in Compiler.read_definitions(compiler_source, program.names).definitions)
    numbers = number_slots!(joinpath(folder, "slots"), slots, parts)

    get_name(text) = Compiler.get_number!(program.names, text)
    texts = [compute_llvm_text(Compiler, program, get_name(slot), numbers) for slot in slots]
    make_slot, advance_slot = "make_state()", "advance($SERVER_STATE)"
    callers = [ask_compiler(Compiler, program, Compiler.ASK_CALLER, get_name(signature)) for signature in (SERVER_STATE, "$SERVER_STATE\n$SERVER_STATE")]
    blocks = make_server_blocks(joinpath(folder, "blocks"), [texts; callers])

    offsets = cumsum([0; map(block -> round_to_alignment(length(block)), blocks)])
    code = zeros(UInt8, last(offsets))
    foreach((offset, block) -> copyto!(code, offset + 1, block, 1, length(block)), offsets, blocks)
    part_slots = filter(in(parts), slots)
    part_count = maximum(slot -> numbers[slot], part_slots)
    state = Compiler.ask_layout(program, get_name(SERVER_STATE))
    entries = Iterators.flatten((numbers[slot], offset) for (slot, offset) in zip(slots, offsets))
    table = Int[maximum(values(numbers)), length(slots), part_count, numbers[make_slot], offsets[end-2], numbers[advance_slot], offsets[end-1], 8 * length(state.field_names), entries...]
    write_file!(joinpath(folder, "seed", "code"), code)
    write_file!(joinpath(folder, "seed", "table"), reinterpret(UInt8, table))
    write_file!(joinpath(folder, "seed", "parts"), codeunits(write_parts(program, numbers, part_slots, part_count)))
    block_source = bytes2hex(sha256(join(read(joinpath(SERVER_FOLDER, "$name.gl"), String) for name in BLOCK_FILES)))
    write_file!(joinpath(folder, "seed", "block-source"), codeunits(block_source))
    return joinpath(folder, "giulia")
end

# A server that runs keeps the old file.
function write_file!(path::String, bytes)
    write("$path.new", bytes)
    mv("$path.new", path; force = true)
end

"Find the answers about the server, and stop with all its errors."
function check_server(source::String, starts::Vector{Pair{Int,String}})
    program = Compiler.make_program()
    reading = Compiler.read_definitions(source, program.names)
    fail(errors) = error("the compiler does not accept the server:\n", join(errors, '\n'))
    isempty(reading.error_lines) || fail([string(find_source_line(source, starts, findfirst_line(source, line)), ": ", message)
                                          for (line, message) in zip(reading.error_lines, reading.error_messages)])
    for definition in reading.definitions
        Compiler.set_definition!(program, definition.slot, String(codeunits(source)[definition.first:definition.last]))
    end
    Compiler.update_program!(program)
    errors = String[]
    for definition in reading.definitions
        definition.tree.kind == Compiler.NODE_CONSTANT && continue
        is_function = Compiler.find_function_name(program, definition.slot) != 0
        answer = is_function ? Compiler.read_function_answer(program, ask_compiler(Compiler, program, Compiler.ASK_FUNCTION, definition.slot)) :
                 Compiler.ask_layout(program, definition.slot)
        for (line, message) in zip(Compiler.find_lines(program, definition.slot, answer.error_nodes), answer.error_messages)
            path, first_line = split(find_source_line(source, starts, Int(definition.first)), ':')
            push!(errors, string(path, ':', parse(Int, first_line) + line - 1, ": ", message))
        end
    end
    isempty(errors) || fail(errors)
    return program
end

"The place of the first byte of a line."
findfirst_line(source::String, line::Int) = line == 1 ? 1 : findall(==(UInt8('\n')), codeunits(source))[line-1] + 1

"The slots of the functions, and those of the C functions that they call."
function list_server_slots(program)
    slots, index = Int[], 1
    for question in collect(program.questions)
        question.kind == Compiler.ASK_FUNCTION && Compiler.find_function_name(program, question.name) != 0 && !is_c_slot(program.names.texts[question.name]) &&
            push!(slots, question.name)
    end
    while index <= length(slots)
        code = Compiler.read_code(program, ask_compiler(Compiler, program, Compiler.ASK_CODE, slots[index]))
        isempty(code.text) && error("the compiler gives no code for ", program.names.texts[slots[index]])
        foreach(slot -> slot in slots || push!(slots, slot), code.slots)
        index += 1
    end
    return slots
end

"The number of each slot. A slot keeps the number that it has in a file."
function number_slots!(path::String, slots::Vector{String}, parts::Set{String})
    known = isfile(path) ? Dict(slot => parse(Int, number) for (number, slot) in split.(readlines(path), ' '; limit = 2)) : Dict{String,Int}()
    numbers = Dict{String,Int}(slot => known[slot] for slot in slots if haskey(known, slot) && (known[slot] < FIRST_SERVER_SLOT) == (slot in parts))
    used, next_numbers = Set(values(numbers)), Dict(true => 1, false => FIRST_SERVER_SLOT)
    for slot in slots
        haskey(numbers, slot) && continue
        is_part = slot in parts
        while next_numbers[is_part] in used
            next_numbers[is_part] += 1
        end
        numbers[slot] = next_numbers[is_part]
        next_numbers[is_part] += 1
    end
    any(slot -> numbers[slot] >= FIRST_SERVER_SLOT, parts ∩ slots) && error("the compiler has too many functions")
    write(path, join((string(numbers[slot], ' ', slot, '\n') for slot in slots)))
    return numbers
end

"The block of each text for LLVM. The folder has the blocks of the last build."
function make_server_blocks(folder::String, texts::Vector{String})
    names = map(text -> bytes2hex(sha256(text)), texts)
    missing_places = filter(index -> !isfile(joinpath(folder, names[index])), unique(index -> names[index], eachindex(names)))
    next_place = Threads.Atomic{Int}(1)
    @sync for _ in 1:min(length(missing_places), Threads.nthreads(:default))
        Threads.@spawn with_target_machine(GENERAL_PROCESSOR) do machine
            while (place = Threads.atomic_add!(next_place, 1)) <= length(missing_places)
                index = missing_places[place]
                write_file!(joinpath(folder, names[index]), make_code_block(compile_llvm_text(texts[index], machine)))
            end
        end
    end
    foreach(name -> rm(joinpath(folder, name)), setdiff(readdir(folder), names))
    return map(name -> read(joinpath(folder, name)), names)
end

"""
The name and the version of each function of the compiler, with one line for each. The line `n` is for the function whose mark is the byte `n`
of the array that `share_marks` in `runtime/Server.c` gives.
"""
function write_parts(program, numbers::Dict{String,Int}, slots::Vector{String}, part_count::Int)
    lines = fill("", part_count)
    for slot in slots
        code = ask_compiler(Compiler, program, Compiler.ASK_CODE, Compiler.get_number!(program.names, slot))
        lines[part_count+1-numbers[slot]] = string(slot, '\t', bytes2hex(sha256(code)))
    end
    return join(lines, '\n') * "\n"
end
