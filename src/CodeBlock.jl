# Takes the machine code out of an object file. The result is one block of bytes that runs at each
# address, so it holds no address. LLVM puts constants and jump tables into sections beside the
# code. The block holds these sections too, and the distances between them are fixed.

"""
The machine code of a function needs something outside its block, or an address.
"""
struct CodeBlockException <: Exception
    message::String
end

Base.showerror(io::IO, exception::CodeBlockException) = print(io, "CodeBlockException: ", exception.message)

"A section of an object file in the 64-bit ELF format. `place` is its offset in the block, or -1."
mutable struct ObjectSection
    const name::String
    const type::Int
    const flags::Int
    const range::UnitRange{Int}
    const information::Int
    const alignment::Int
    place::Int
end

const SECTION_PROGRAM, SECTION_SYMBOLS, SECTION_RELOCATIONS = 1, 2, 4
const FLAG_WRITE, FLAG_MEMORY = 1, 2
const SYMBOL_GLOBAL = 1
const RELOCATION_PC32, RELOCATION_PLT32 = 2, 4            # both hold a distance from their own place
const BLOCK_ALIGNMENT = 64

read_number(type::DataType, bytes::Vector{UInt8}, offset::Integer) = Int(only(reinterpret(type, bytes[offset+1:offset+sizeof(type)])))

function read_sections(object::Vector{UInt8})
    table, count, names_index = read_number(UInt64, object, 0x28), read_number(UInt16, object, 0x3c), read_number(UInt16, object, 0x3e)
    names_offset = read_number(UInt64, object, table + 64names_index + 0x18)
    return map(0:count-1) do index
        header = table + 64index
        name_start = names_offset + read_number(UInt32, object, header) + 1
        offset, size = read_number(UInt64, object, header + 0x18), read_number(UInt64, object, header + 0x20)
        ObjectSection(String(object[name_start:findnext(==(0x00), object, name_start)-1]), read_number(UInt32, object, header + 4),
                      read_number(UInt64, object, header + 8), offset+1:offset+size, read_number(UInt32, object, header + 0x2c),
                      read_number(UInt64, object, header + 0x30), -1)
    end
end

"""
Make the block of the function that an object file gives to others. This function starts at the first byte, and its helpers come
after it.
"""
function make_code_block(object::Vector{UInt8})
    sections = read_sections(object)
    block = UInt8[]
    function_section = find_function_section(object, sections)
    for section in sort(sections; by = section -> section !== function_section)
        (section.flags & FLAG_MEMORY == 0 || isempty(section.range) || section.name == ".eh_frame") && continue
        section.type == SECTION_PROGRAM && section.flags & FLAG_WRITE == 0 || throw(CodeBlockException("the code needs the section $(section.name)"))
        section.alignment <= BLOCK_ALIGNMENT || throw(CodeBlockException("the section $(section.name) needs the alignment $(section.alignment)"))
        append!(block, zeros(UInt8, mod(-length(block), section.alignment)))
        section.place = length(block)
        append!(block, object[section.range])
    end
    isempty(block) && throw(CodeBlockException("there is no code"))
    for section in sections
        section.type == SECTION_RELOCATIONS && resolve_references!(block, object, sections, section)
    end
    return block
end

# LLVM puts a function that it expects to run only a few times, such as one that always ends with an error, into another section.
function find_function_section(object::Vector{UInt8}, sections::Vector{ObjectSection})
    symbols = sections[findfirst(section -> section.type == SECTION_SYMBOLS, sections)].range
    for symbol in first(symbols)-1:24:last(symbols)-1
        owner = read_number(UInt16, object, symbol + 6)
        if object[symbol+5] >> 4 == SYMBOL_GLOBAL && 0 < owner < length(sections)
            read_number(UInt64, object, symbol + 8) == 0 || throw(CodeBlockException("the function is not at the start of its section"))
            return sections[owner+1]
        end
    end
    throw(CodeBlockException("there is no function"))
end

# Each entry says: write the distance from this place to a symbol.
function resolve_references!(block::Vector{UInt8}, object::Vector{UInt8}, sections::Vector{ObjectSection}, relocations::ObjectSection)
    user = sections[relocations.information+1]
    user.place < 0 && return                              # a section that the block leaves out
    symbols = first(sections[findfirst(section -> section.type == SECTION_SYMBOLS, sections)].range) - 1
    for entry in first(relocations.range)-1:24:last(relocations.range)-1
        place = user.place + read_number(UInt64, object, entry)
        type, symbol = read_number(UInt32, object, entry + 8), symbols + 24read_number(UInt32, object, entry + 12)
        owner = read_number(UInt16, object, symbol + 6)
        is_inside = 0 < owner < length(sections) && sections[owner+1].place >= 0
        type in (RELOCATION_PC32, RELOCATION_PLT32) && is_inside || throw(CodeBlockException("the code holds an address or needs something outside it"))
        target = sections[owner+1].place + read_number(UInt64, object, symbol + 8) + read_number(Int64, object, entry + 16)
        block[place+1:place+4] = reinterpret(UInt8, [Int32(target - place)])
    end
end
