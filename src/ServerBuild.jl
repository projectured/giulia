# Makes the server, which is a program in the folders `compiler` and `server`: the executable `giulia`, and beside it the folder `seed`
# with the machine code. The tests use it. A clone starts from the seed in git instead, which `giulia write-seed` writes.

const ROOT_FOLDER = dirname(@__DIR__)
# The files that make a block of machine code from a text for LLVM. A block holds only for their version.
const BLOCK_FILES = ["server/Llvm.gl", "server/CodeBlock.gl", "server/CallTable.gl", "server/FrameSizes.gl"]
const SERVER_FOLDER = joinpath(ROOT_FOLDER, "server")

# The functions of the compiler have the slots before this one, so that a new one changes no number of the server.
const FIRST_SERVER_SLOT = 8193

# The server keeps no text, array or struct between two events, so its state holds only numbers.
const SERVER_STATE = "ServerState"

"""
Put the files that the server reads beside the executable: the tools of an agent, which `tools/groups` names, and the parser as a function for a program, which
`parser/groups` names.
"""
function write_program_files(folder::String)
    for groups in ("tools/groups", "parser/groups", "parser/compiler-groups"), path in [groups; filter(!isempty, readlines(joinpath(ROOT_FOLDER, groups)))]
        mkpath(dirname(joinpath(folder, path)))
        cp(joinpath(ROOT_FOLDER, path), joinpath(folder, path); force = true)
    end
end

"The files of the server, which `server/groups` names in their order."
read_server_paths() = [joinpath(ROOT_FOLDER, line) for line in readlines(joinpath(SERVER_FOLDER, "groups")) if !isempty(line)]

"The source of the server. `starts` has the first byte of each file, and its path."
function read_server_source()
    paths = read_server_paths()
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
    write_program_files(folder)
    source, starts = read_server_source()
    program = check_server(source, starts)
    slots = [program.names.texts[slot] for slot in list_server_slots(program)]
    compiler_paths = filter(path -> startswith(relpath(path, ROOT_FOLDER), "compiler/"), read_server_paths())
    compiler_source = join((read(path, String) for path in compiler_paths), '\n')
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
    # The server prints for the person, so each type, each field and each block of methods has the names of the source, which have no long numbers.
    type_names = Pair{Int,String}[numbers[slot] => Compiler.get_julia_type_name(program, get_name(chopprefix(slot, Compiler.TYPE_SLOT_START)))
                                  for slot in filter(is_type_slot, slots)]
    block_names = Pair{Int,String}[numbers[slot] => Compiler.make_methods_names(program, get_name(slot))
                                   for slot in filter(slot -> startswith(slot, Compiler.METHODS_SLOT_START), slots)]
    table_bytes = IOBuffer()
    write(table_bytes, table)
    field_names = find_field_names(program, Dict{String,Int}(slot => numbers[slot] for slot in slots))
    call_names = find_call_names(program, Dict{String,Int}(slot => numbers[slot] for slot in slots))
    write_slot_names(table_bytes, [type_names; block_names; field_names; call_names])
    write_file!(joinpath(folder, "seed", "code"), code)
    write_file!(joinpath(folder, "seed", "table"), take!(table_bytes))
    write_file!(joinpath(folder, "seed", "llvm-version"), codeunits(string(get_llvm_version())))
    block_source = bytes2hex(sha256(join(read(joinpath(ROOT_FOLDER, name), String) for name in BLOCK_FILES)))
    # The tests never start the server of a clone from this seed, so it names the build as its maker.
    head = "program $(bytes2hex(sha256(source)))\nmaker the build of the tests\nblocks $block_source\n"
    write_file!(joinpath(folder, "seed", "source"), codeunits(head * write_parts(program, numbers, part_slots, part_count)))
    return joinpath(folder, "giulia")
end

# A server that runs keeps the old file. A file with the same bytes stays, so that the server still has the file at the path open.
function write_file!(path::String, bytes)
    isfile(path) && read(path) == bytes && return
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
    for (index, definition) in enumerate(reading.definitions)
        Compiler.set_definition!(program, definition.slot, Compiler.get_read_definition_text(reading, index))
    end
    # Only the program moves to other memory, so nothing of `reading` can be in use after this.
    checked = [(; definition.slot, definition.first) for definition in reading.definitions if !is_plain_constant(definition.tree)]
    program = answer_program!(program)
    errors = String[]
    for (slot, first_byte) in checked
        code_slot = Compiler.find_code_slot(program, slot)
        is_function = Compiler.find_function_name(program, code_slot) != 0
        answer = is_function ? Compiler.read_function_answer(program, ask_compiler(Compiler, program, Compiler.ASK_FUNCTION, code_slot)) : Compiler.ask_layout(program, slot)
        for (line, message) in zip(Compiler.find_lines(program, slot, answer.error_nodes), answer.error_messages)
            path, first_line = split(find_source_line(source, starts, Int(first_byte)), ':')
            push!(errors, string(path, ':', parse(Int, first_line) + line - 1, ": ", message))
        end
    end
    isempty(errors) || fail(errors)
    return program
end

"Whether a tree is a constant without an answer, which has a literal as its value."
is_plain_constant(tree) = tree.kind == Compiler.NODE_CONSTANT && Compiler.is_literal(tree.children[1])

# The compiler frees no memory while it works. So the build asks it about this many definitions at a time. When the program uses more than this much memory after them, and more than
# three times what it holds, it moves to other memory.
const ANSWERED_COUNT = 100
const USED_MEMORY = 1 << 28

"""
Find the answers about a program. The program that comes back has them, and no value of the old one can be in use. The code of a function reads which functions call each other in a
circle, and for this the compiler needs the calls of each function. So the calls come first, in parts too. The program uses two regions in turn, because new memory of the system costs
more time than a region that is clear again.
"""
function answer_program!(program)
    slots = collect(Int, program.changed_slots)
    program.changed_slots = Int[]
    Compiler.update_program!(program)
    ask_calls!(program, slot) = Compiler.find_function_name(program, slot) == 0 || Compiler.find_answer!(program, Compiler.get_question!(program, Compiler.ASK_CALLS, slot))
    answer_calls!(program, part) = foreach(slot -> ask_calls!(program, slot), part)
    answer_all!(program, part) = (program.changed_slots = part; Compiler.update_program!(program))
    other_region, limit = CompilerMemory.Region(), USED_MEMORY
    for answer! in (answer_calls!, answer_all!), part in Iterators.partition(slots, ANSWERED_COUNT)
        answer!(program, collect(part))
        region = CompilerMemory.get_region(program)
        CompilerMemory.get_used_size(region) > limit || continue
        program, other_region = CompilerMemory.move_value!(program, other_region), region
        limit = max(USED_MEMORY, 3 * CompilerMemory.get_used_size(CompilerMemory.get_region(program)))
    end
    CompilerMemory.free_memory!(other_region)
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

"""
The number of each slot. A slot keeps the number that it has in a file, so the build compiles few functions again. The numbers have no gap: the server copies, clears and reads one
mark for each number up to the largest one of a function of the compiler, at each question. With a gap, the instructions of a request depend on the builds before in this folder.
"""
function number_slots!(path::String, slots::Vector{String}, parts::Set{String})
    known = isfile(path) ? Dict(slot => parse(Int, number) for (number, slot) in split.(readlines(path), ' '; limit = 2)) : Dict{String,Int}()
    part_count = count(in(parts), slots)
    part_numbers, server_numbers = 1:part_count, range(FIRST_SERVER_SLOT; length = length(slots) - part_count)
    numbers = Dict{String,Int}(slot => known[slot] for slot in slots if get(known, slot, 0) in (slot in parts ? part_numbers : server_numbers))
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
before the program table, which `get_marks` in `runtime/Server.c` gives.
"""
function write_parts(program, numbers::Dict{String,Int}, slots::Vector{String}, part_count::Int)
    lines = fill("", part_count)
    for slot in slots
        code = ask_compiler(Compiler, program, Compiler.ASK_CODE, Compiler.get_number!(program.names, slot))
        lines[part_count+1-numbers[slot]] = string(slot, '\t', bytes2hex(sha256(code)))
    end
    return join(lines, '\n') * "\n"
end
