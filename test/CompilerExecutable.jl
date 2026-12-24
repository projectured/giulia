# The compiler as an executable: the program of the compiler for a store, with `compile_text` and the start function
# `compile_file`, which reads a file and writes what `compile_text` gives for its text. The probes of the measures build it with `giulia build`.

# Compiles a whole program. The result holds the errors, and the text for LLVM of each function.
const COMPILE_TEXT = """
    function compile_text(text::String)
        program = make_program()
        reading = read_definitions(text, program.names)
        bytes = UInt8[]
        for index in 1:length(reading.error_lines)
            append_number_field!(bytes, reading.error_lines[index])
            append_field!(bytes, reading.error_messages[index])
        end
        for index in 1:length(reading.definitions)
            set_definition!(program, reading.definitions[index].slot, get_read_definition_text(reading, index))
        end
        update_program!(program)
        for definition in reading.definitions
            append_field!(bytes, get_text(program.names, definition.slot))
            if find_function_name(program, definition.slot) == 0
                append_field!(bytes, ask(program, ASK_LAYOUT, definition.slot))
            else
                append_field!(bytes, ask(program, ASK_CODE, definition.slot))
            end
        end
        return make_text(bytes)
    end
    """

const START = "compile_file(Vector{String})"

"The function that reads the input file. Measure 2 changes the text of its error, each time to a new one, so that the store has no code for it."
make_read_function(message) = """
    function read_input_file(path::String)
        file = ccall((:open, PROBE_LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0))
        if file < Int32(0)
            error("$message")
        end
        part = UInt8[]
        for index in 1:65536
            push!(part, UInt8(0))
        end
        bytes = UInt8[]
        count = 1
        while count > 0
            count = ccall((:read, PROBE_LIBC), Int, (Int32, Ptr{UInt8}, Int), file, part, length(part))
            for index in 1:count
                push!(bytes, part[index])
            end
        end
        ccall((:close, PROBE_LIBC), Int32, (Int32,), file)
        if count < 0
            error("can not read the file")
        end
        return String(copy(bytes))
    end
    """

"The start function, and the functions of files that it needs."
const START_TEXT = """
    # group start.gl

    const PROBE_LIBC = "libc.so.6"

    function get_output_address(text::String)
        return ccall((:memcpy, PROBE_LIBC), Int, (Ptr{UInt8}, Ptr{UInt8}, Int), text, text, 0)
    end

    $(make_read_function("can not open the file"))
    function write_all_output(text::String)
        address = get_output_address(text)
        done = 0
        while done < ncodeunits(text)
            count = ccall((:write, PROBE_LIBC), Int, (Int32, Int, Int), Int32(1), address + done, ncodeunits(text) - done)
            if count <= 0
                error("can not write the output")
            end
            done = done + count
        end
        return done
    end

    function compile_file(arguments::Vector{String})::Int
        write_all_output(compile_text(read_input_file(arguments[1])))
        return 0
    end
    """

"The whole program for the store: each file of the compiler in a group of its own, then `compile_text` and the start function."
make_store_text() = join(("# group $file.gl\n" * read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String) for file in CompilerInJulia.FILES), "\n") *
                    "\n# group compile.gl\n\n" * COMPILE_TEXT * "\n" * START_TEXT
