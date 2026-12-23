# Checks what LLVM can write beside the machine code for the list of the calls that waited, part 4 of step 3 of the plan
# plan/pending/the-program-gets-its-memory-back.md: how far the stack pointer is from the return address of the frame at each call, and which
# expression each call is, also inside the copy of a small function.
#
# The functions of a program are compiled in these forms from one text:
#   now      as the compiler does it
#   frames   with the attribute `uwtable`, so the object file has the section `.eh_frame`, and without the frame pointer of a `try`
#   calls    as `frames`, and each call has a number, so the object file has the section `.debug_line`
#   apart    as `calls`, and LLVM joins no two calls
# Each call of the text gets its place among the calls of its function as its line. The optimizer copies the small functions and keeps for each call
# the calls that lead to it. After the optimizer, each such chain gets one number, and the number is the line that the object file has.
#
# The report says for each form how many blocks differ from `now`, the instructions of LLVM, the sizes, and what the call instructions of the machine
# code say: the register that gives the place of the frame, how many calls have no expression, and how many jumps take the place of a call.
#
# Run: julia --project --startup-file=no probe/frame-table.jl <folder for the results> [general] <file>...
using Giulia: Giulia, GENERAL_PROCESSOR, TARGET_TRIPLE, get_processor, libllvm, make_code_block, parse_llvm_text, with_target_machine

const COMPILER = Giulia.Compiler
const FOLDER = ARGS[1]
const FORMS = ["now", "frames", "calls", "apart"]
const Address = Ptr{Cvoid}

function write_texts(source)
    program = COMPILER.make_program()
    reading = COMPILER.read_definitions(source, program.names)
    isempty(reading.error_lines) || error("the source has errors: ", first(reading.error_messages))
    foreach(((index, definition),) -> COMPILER.set_definition!(program, definition.slot, COMPILER.get_read_definition_text(reading, index)), enumerate(reading.definitions))
    COMPILER.update_program!(program)
    functions = filter(definition -> COMPILER.find_function_name(program, definition.slot) != 0, reading.definitions)
    numbers = Dict{Int,Int}()
    get_number(slot) = get!(() -> length(numbers) + 1, numbers, slot)
    texts = map(functions) do definition
        code = COMPILER.read_code(program, Giulia.ask_compiler(COMPILER, program, COMPILER.ASK_CODE, definition.slot))
        COMPILER.fill_slot_numbers(code.text, get_number.(code.slots))
    end
    return [program.names.texts[definition.slot] for definition in functions][.!isempty.(texts)], filter(!isempty, texts)
end

"The text with the frame data, and without the frame pointer in a handler."
function change_text(text)
    text = replace(text, "attributes #0 = { nounwind " => "attributes #0 = { nounwind uwtable ")
    return replace(text, r"  (%\S+) = call ptr @llvm\.frameaddress\.p0\(i32 0\)\n  store ptr \1, ptr \S+\n" => "")
end

# ------------------------------------------------------------------------------------------------------------------- the numbers of the calls

list_functions(llvm_module) = walk(@ccall(libllvm.LLVMGetFirstFunction(llvm_module::Address)::Address), f -> @ccall libllvm.LLVMGetNextFunction(f::Address)::Address)
function list_instructions(f)
    blocks = walk(@ccall(libllvm.LLVMGetFirstBasicBlock(f::Address)::Address), block -> @ccall libllvm.LLVMGetNextBasicBlock(block::Address)::Address)
    return reduce(vcat, [walk(@ccall(libllvm.LLVMGetFirstInstruction(block::Address)::Address), i -> @ccall libllvm.LLVMGetNextInstruction(i::Address)::Address) for block in blocks];
                  init = Address[])
end
function walk(first, next)
    list = Address[]
    while first != C_NULL
        push!(list, first)
        first = next(first)
    end
    return list
end
is_call(instruction) = @ccall(libllvm.LLVMIsACallInst(instruction::Address)::Address) != C_NULL
get_name(value) = (size = Ref{Csize_t}(0); unsafe_string(@ccall(libllvm.LLVMGetValueName2(value::Address, size::Ptr{Csize_t})::Ptr{UInt8}), size[]))
set_place(instruction, place) = @ccall libllvm.LLVMInstructionSetDebugLoc(instruction::Address, place::Address)::Cvoid

"Give each function of the program in the module a scope, whose line is its place in the module, and each call in it its place among the calls."
function number_calls!(context, llvm_module, is_apart)
    builder = @ccall libllvm.LLVMCreateDIBuilder(llvm_module::Address)::Address
    file = @ccall libllvm.LLVMDIBuilderCreateFile(builder::Address, "f"::Cstring, 1::Csize_t, ""::Cstring, 0::Csize_t)::Address
    @ccall libllvm.LLVMDIBuilderCreateCompileUnit(builder::Address, 1::Cint, file::Address, ""::Cstring, 0::Csize_t, 1::Cint, ""::Cstring, 0::Csize_t, 0::Cuint, ""::Cstring,
                                                  0::Csize_t, 3::Cint, 0::Cuint, 0::Cint, 0::Cint, ""::Cstring, 0::Csize_t, ""::Cstring, 0::Csize_t)::Address
    type = @ccall libllvm.LLVMDIBuilderCreateSubroutineType(builder::Address, file::Address, C_NULL::Address, 0::Cuint, 0::Cint)::Address
    number = @ccall libllvm.LLVMConstInt(@ccall(libllvm.LLVMInt32TypeInContext(context::Address)::Address)::Address, 3::Culonglong, 0::Cint)::Address
    @ccall libllvm.LLVMAddModuleFlag(llvm_module::Address, 1::Cint, "Debug Info Version"::Cstring, 18::Csize_t, @ccall(libllvm.LLVMValueAsMetadata(number::Address)::Address)::Address)::Cvoid
    kind = @ccall libllvm.LLVMGetEnumAttributeKindForName("nomerge"::Cstring, 7::Csize_t)::Cuint
    apart = @ccall libllvm.LLVMCreateEnumAttribute(context::Address, kind::Cuint, 0::Culonglong)::Address
    main = C_NULL
    for (place, f) in enumerate(list_functions(llvm_module))
        instructions = list_instructions(f)
        if is_apart
            foreach(call -> @ccall(libllvm.LLVMAddCallSiteAttribute(call::Address, typemax(Cuint)::Cuint, apart::Address)::Cvoid), filter(is_call, instructions))
        end
        # A function that only calls another one through the table is a part of the call.
        (occursin(r"^f\d+$", get_name(f)) && length(instructions) > 5 || main == C_NULL && !isempty(instructions)) || continue
        main == C_NULL && (main = f)
        scope = @ccall libllvm.LLVMDIBuilderCreateFunction(builder::Address, file::Address, "f"::Cstring, 1::Csize_t, ""::Cstring, 0::Csize_t, file::Address, place::Cuint, type::Address,
                                                           0::Cint, 1::Cint, place::Cuint, 0::Cint, 1::Cint)::Address
        @ccall libllvm.LLVMSetSubprogram(f::Address, scope::Address)::Cvoid
        for (index, call) in enumerate(filter(is_call, instructions))
            set_place(call, make_place(context, index, scope, C_NULL))
        end
    end
    @ccall libllvm.LLVMDIBuilderFinalize(builder::Address)::Cvoid
    @ccall libllvm.LLVMDisposeDIBuilder(builder::Address)::Cvoid
    return main
end

make_place(context, line, scope, caller) = @ccall libllvm.LLVMDIBuilderCreateDebugLocation(context::Address, line::Cuint, 0::Cuint, scope::Address, caller::Address)::Address

"Give each chain of calls in a function a number, which becomes the line of the call. Return the chains: the function and the call of each step, the outer one first."
function number_chains!(context, main)
    chains = Vector{Tuple{Int,Int}}[]
    scope = @ccall libllvm.LLVMGetSubprogram(main::Address)::Address
    for instruction in list_instructions(main)
        place = @ccall libllvm.LLVMInstructionGetDebugLoc(instruction::Address)::Address
        place == C_NULL && continue
        if !is_call(instruction)
            set_place(instruction, C_NULL)
            continue
        end
        chain = Tuple{Int,Int}[]
        while place != C_NULL
            step_scope = @ccall libllvm.LLVMDILocationGetScope(place::Address)::Address
            pushfirst!(chain, (@ccall(libllvm.LLVMDISubprogramGetLine(step_scope::Address)::Cuint), @ccall(libllvm.LLVMDILocationGetLine(place::Address)::Cuint)))
            place = @ccall libllvm.LLVMDILocationGetInlinedAt(place::Address)::Address
        end
        number = findfirst(==(chain), chains)
        number === nothing && (push!(chains, chain); number = length(chains))
        set_place(instruction, make_place(context, number, scope, C_NULL))
    end
    return chains
end

"The object file of a text in a form, and the chains of the calls."
function compile_form(text, machine, form)
    context = @ccall libllvm.LLVMContextCreate()::Address
    options = @ccall libllvm.LLVMCreatePassBuilderOptions()::Address
    llvm_module = parse_llvm_text(context, text)
    main = form in ("calls", "apart") ? number_calls!(context, llvm_module, form == "apart") : C_NULL
    failure = @ccall libllvm.LLVMRunPasses(llvm_module::Address, "verify,default<O2>"::Cstring, machine::Address, options::Address)::Address
    failure == C_NULL || error(unsafe_string(@ccall libllvm.LLVMGetErrorMessage(failure::Address)::Cstring))
    chains = main == C_NULL ? Vector{Tuple{Int,Int}}[] : number_chains!(context, main)
    buffer, message = Ref{Address}(C_NULL), Ref{Cstring}(C_NULL)
    status = @ccall libllvm.LLVMTargetMachineEmitToMemoryBuffer(machine::Address, llvm_module::Address, 1::Cint, message::Ptr{Cstring}, buffer::Ptr{Address})::Cint
    status == 0 || error(unsafe_string(message[]))
    object = copy(unsafe_wrap(Array, @ccall(libllvm.LLVMGetBufferStart(buffer[]::Address)::Ptr{UInt8}), @ccall(libllvm.LLVMGetBufferSize(buffer[]::Address)::Csize_t)))
    @ccall libllvm.LLVMDisposeMemoryBuffer(buffer[]::Address)::Cvoid
    @ccall libllvm.LLVMDisposePassBuilderOptions(options::Address)::Cvoid
    @ccall libllvm.LLVMContextDispose(context::Address)::Cvoid
    return object, chains
end

# ----------------------------------------------------------------------------------------------------------------- the sections of an object file

"The sections with their places in the block, as `make_code_block` gives them: the function first, and then the others."
function place_sections(object)
    sections, size = Giulia.read_sections(object), 0
    main = Giulia.find_function_section(object, sections)
    for section in sort(sections; by = section -> section !== main)
        (section.flags & 2 == 0 || isempty(section.range) || section.name == ".eh_frame") && continue
        size += mod(-size, section.alignment)
        section.place = size
        size += length(section.range)
    end
    return sections
end

function get_section(object, name)
    sections = filter(section -> section.name == name, Giulia.read_sections(object))
    return isempty(sections) ? UInt8[] : object[only(sections).range]
end

function read_leb!(stream, is_signed = false)
    value, shift = 0, 0
    while true
        byte = read(stream, UInt8)
        value |= Int(byte & 0x7f) << shift
        shift += 7
        byte & 0x80 == 0 && return is_signed && byte & 0x40 != 0 ? value - (1 << shift) : value
    end
end

"The places in the block that the address at each place of a section names: a dictionary from the place in the section."
function read_references(object, name)
    sections = place_sections(object)
    symbols = first(only(filter(section -> section.type == 2, sections)).range) - 1
    entries = get_section(object, name)
    read_entry(place) = (symbol = symbols + 24 * Giulia.read_number(UInt32, entries, place + 12);
                         Giulia.read_number(UInt64, entries, place) => sections[Giulia.read_number(UInt16, object, symbol + 6) + 1].place +
                         Giulia.read_number(UInt64, object, symbol + 8) + Giulia.read_number(Int64, entries, place + 16))
    return Dict(read_entry(place) for place in 0:24:length(entries) - 1)
end

"""
The rows of `.eh_frame`: the place from which a row holds, the register, and its distance to the end of the frame. Each function starts with the
register 7, the stack pointer, and the distance 8. The size of the code too.
"""
function read_frame_rows(object)
    stream, references = IOBuffer(get_section(object, ".eh_frame")), read_references(object, ".rela.eh_frame")
    rows, place, register, distance, kept, size = Tuple{Int,Int,Int}[], 0, 7, 8, Tuple{Int,Int}[], 0
    while !eof(stream)
        record_size = read(stream, UInt32)
        record_size == 0 && break
        record_end = position(stream) + record_size
        is_common = read(stream, UInt32) == 0
        if is_common
            skip(stream, 1); readuntil(stream, 0x00); read_leb!(stream); read_leb!(stream, true); read_leb!(stream); skip(stream, read_leb!(stream))
        else
            place, register, distance = references[position(stream)], 7, 8
            skip(stream, 4); size = max(size, place + Int(read(stream, UInt32))); skip(stream, read_leb!(stream))
            push!(rows, (place, register, distance))
        end
        while position(stream) < record_end
            code = read(stream, UInt8)
            before = place, register, distance
            if code >> 6 == 1 place += code & 0x3f
            elseif code == 0x02 place += read(stream, UInt8)
            elseif code == 0x03 place += read(stream, UInt16)
            elseif code == 0x04 place += read(stream, UInt32)
            elseif code >> 6 == 2 read_leb!(stream)
            elseif code >> 6 == 3 || code == 0x00
            elseif code == 0x0a push!(kept, (register, distance))
            elseif code == 0x0b register, distance = pop!(kept)
            elseif code == 0x0c register = read_leb!(stream); distance = read_leb!(stream)
            elseif code == 0x0d register = read_leb!(stream)
            elseif code == 0x0e distance = read_leb!(stream)
            elseif code == 0x10 read_leb!(stream); skip(stream, read_leb!(stream))
            elseif code == 0x0f skip(stream, read_leb!(stream)); register = -1
            else error("the instruction $code of the frames is not known") end
            before[2:3] == (register, distance) || push!(rows, (place, register, distance))
        end
        seek(stream, record_end)
    end
    return sort!(rows; by = first), size
end

"The rows of `.debug_line`: the place from which a row holds, and its line."
function read_line_rows(object)
    stream, references = IOBuffer(get_section(object, ".debug_line")), read_references(object, ".rela.debug_line")
    skip(stream, 4); read(stream, UInt16) == 4 || error("another version of the lines"); header_size = read(stream, UInt32); start = position(stream)
    unit, _, _ = read(stream, UInt8), read(stream, UInt8), read(stream, UInt8)
    line_base, line_range, opcode_base = Int(read(stream, Int8)), Int(read(stream, UInt8)), Int(read(stream, UInt8))
    seek(stream, start + header_size)
    rows, place, line = Tuple{Int,Int}[], 0, 1
    while !eof(stream)
        code = read(stream, UInt8)
        if code >= opcode_base
            place += (code - opcode_base) ÷ line_range * unit
            line += line_base + (code - opcode_base) % line_range
            push!(rows, (place, line))
        elseif code == 0
            size = read_leb!(stream); kind = read(stream, UInt8); skip(stream, size - 1)
            kind == 1 && ((place, line) = (0, 1))
            kind == 2 && (place = references[position(stream) - 8])
        elseif code == 1 push!(rows, (place, line))
        elseif code == 2 place += read_leb!(stream) * unit
        elseif code == 3 line += read_leb!(stream, true)
        elseif code in (4, 5, 12) read_leb!(stream)
        elseif code == 8 place += (255 - opcode_base) ÷ line_range * unit
        elseif code == 9 place += read(stream, UInt16)
        end
    end
    return sort!(rows; by = first, alg = Base.MergeSort)
end

# ------------------------------------------------------------------------------------------------------------------------------- the report

leb_size(value) = max(1, cld(ndigits(value; base = 2), 7))

"The place after each call instruction of the code of some functions, and the number of the jumps that end a function with a call."
function find_returns(codes)
    path = joinpath(FOLDER, "code.bin")
    write(path, reduce(vcat, codes))
    starts = cumsum([0; length.(codes)])
    returns, jumps, is_after_call = [Int[] for _ in codes], 0, false
    for line in eachline(`objdump -D -b binary -m i386:x86-64 --no-show-raw-insn $path`)
        matched = match(r"^\s*([0-9a-f]+):\s+(\S+)\s*(.*)$", line)
        matched === nothing && continue
        place = parse(Int, matched[1]; base = 16)
        index = searchsortedlast(starts, place)
        if is_after_call
            owner = searchsortedlast(starts, place - 1)
            push!(returns[owner], place - starts[owner])
        end
        is_after_call = startswith(matched[2], "call")
        jumps += startswith(matched[2], "jmp") && occursin(r"^\*.*\(%r", matched[3])
    end
    return returns, jumps
end

function report_calls(objects, all_chains)
    rows_and_sizes = [read_frame_rows(object) for object in objects]
    returns, jumps = find_returns([make_code_block(object)[1:size] for (object, (_, size)) in zip(objects, rows_and_sizes)])
    registers, unknown, table_size, call_count, largest = Dict{Int,Int}(), 0, 0, 0, 0
    for (object, (rows, _), chains, places) in zip(objects, rows_and_sizes, all_chains, returns)
        lines = isempty(chains) ? Tuple{Int,Int}[] : read_line_rows(object)
        before = 0
        for place in places
            _, register, distance = rows[searchsortedlast(rows, (place - 1, typemax(Int), 0))]
            registers[register] = get(registers, register, 0) + 1
            number = isempty(lines) ? 0 : lines[searchsortedlast(lines, (place - 1, typemax(Int)))][2]
            unknown += number == 0 || any(((_, call),) -> call == 0, chains[number])
            call_count += 1
            largest = max(largest, distance)
            table_size += leb_size(place - before) + leb_size(distance ÷ 8) + leb_size(number)
            before = place
        end
        table_size += sum(chain -> sum(((f, call),) -> leb_size(f) + leb_size(call), chain) + 1, chains; init = 0)
    end
    all_registers = Dict{Int,Int}()
    foreach(((rows, _),) -> foreach(((_, register, _),) -> all_registers[register] = get(all_registers, register, 0) + 1, rows), rows_and_sizes)
    println("         ", call_count, " calls, registers at the calls ", registers, ", at all places ", all_registers, ", largest frame ", largest, " bytes, calls without an expression ", unknown,
            ", jumps to a function ", jumps, ", chains ", sum(length, all_chains), " (", count(chain -> length(chain) > 1, reduce(vcat, all_chains)), " in copies), table ", table_size, " bytes")
end

"The instructions of this thread in user mode in a call."
function count_instructions(action)
    attributes = Ref((UInt32(0), UInt32(64), UInt64(1), UInt64(0), UInt64(0), UInt64(0), UInt64(32 | 64), UInt32(0), UInt32(0), UInt64(0)))
    counter = Cint(@ccall syscall(298::Clong; attributes::Ptr{Cvoid}, 0::Cint, (-1)::Cint, (-1)::Cint, 8::Culong)::Clong)
    result, total = action(), Ref{UInt64}(0)
    @ccall read(counter::Cint, total::Ptr{UInt64}, 8::Csize_t)::Cssize_t
    @ccall close(counter::Cint)::Cint
    return result, Int(total[])
end

function main()
    is_general = ARGS[2] == "general"
    files = ARGS[(is_general ? 3 : 2):end]
    slots, texts = write_texts(join(read.(files, String), "\n"))
    println(join(basename.(files[1:min(end, 3)]), ' '), ": ", length(texts), " functions, ", count(contains("setjmp"), texts), " with a `try`, ", sum(sizeof, texts), " bytes of text")
    # LLVM follows the values of the variables for a debugger. Its older pass for this ends at once in a function without variables, and the newer one does not.
    options = ["giulia", "-experimental-debug-variable-locations=false"]
    @ccall libllvm.LLVMParseCommandLineOptions(length(options)::Cint, options::Ptr{Cstring}, C_NULL::Ptr{Cvoid})::Cvoid
    with_target_machine(is_general ? GENERAL_PROCESSOR : get_processor()) do machine
        foreach(form -> compile_form(texts[1], machine, form), FORMS)
        blocks, first_count = Dict(), 0
        for form in FORMS
            changed = form == "now" ? texts : change_text.(texts)
            results, instructions = count_instructions(() -> [compile_form(text, machine, form) for text in changed])
            form == "now" && (first_count = instructions)
            objects = first.(results)
            blocks[form] = make_code_block.(objects)
            different = findall(index -> blocks[form][index] != blocks["now"][index], eachindex(texts))
            println(rpad(form, 8), " ", round(instructions / 1e9; digits = 2), " G instructions (", round(100 * (instructions / first_count - 1); digits = 1), " %), blocks ",
                    sum(length, blocks[form]), " bytes, ", length(different), " differ, .eh_frame ", sum(o -> length(get_section(o, ".eh_frame")), objects), " bytes, .debug_line ",
                    sum(o -> length(get_section(o, ".debug_line")), objects), " bytes")
            isempty(different) || println("         the first ones: ", join(first(slots[different], 4), ", "))
            form == "now" || report_calls(objects, last.(results))
            form == "calls" && println("         blocks that differ from `frames`: ", count(index -> blocks["calls"][index] != blocks["frames"][index], eachindex(texts)))
        end
    end
end

main()
