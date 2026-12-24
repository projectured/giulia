# Programs with addresses of C for the tests of both servers.

# A program whose state has a symbol and addresses of C, and the first lines of its run.
const ADDRESS_STATE_PROGRAM = """
    struct Link
        next::Ptr{Link}
        size::Int
    end

    struct State
        name::Symbol
        next::Ptr{Link}
        place::Ptr{Int}
        count::Cshort
    end

    function make_state()
        return State(:size, Ptr{Link}(C_NULL), Ptr{Int}(C_NULL + 40), Cshort(0))
    end

    function advance(state::State)
        return State(Symbol("a b"), state.next + 1, state.place - 8, state.count - Cshort(1))
    end
    """

const ADDRESS_STATE_LINES = [
    """{"step": 0, "state": {"name": ":size", "next": "Ptr{Link}(0x0000000000000000)", "place": "Ptr{Int64}(0x0000000000000028)", "count": 0}}""",
    """{"step": 1, "state": {"name": "Symbol(\\"a b\\")", "next": "Ptr{Link}(0x0000000000000001)", "place": "Ptr{Int64}(0x0000000000000020)", "count": -1}}""",
    """{"step": 2, "state": {"name": "Symbol(\\"a b\\")", "next": "Ptr{Link}(0x0000000000000002)", "place": "Ptr{Int64}(0x0000000000000018)", "count": -2}}"""]

# An edit of the struct behind an address. The state holds no value of it, so the program that runs takes the edit.
const ADDRESS_STATE_EDIT = "struct Link\n    next::Ptr{Link}\n    size::Int\n    count::Int\nend"

"The next line of a run that is no state."
read_edit_line(process) = (while startswith((line = readline(process);), "{\"step\": ") end; line)

# Tests that read or write the memory of C. An address comes from a pure function of C, or from a number, so only the use of the memory says that
# a test can give something else each time. `test_address` uses no memory, so its result is kept.
const C_MEMORY_PROGRAM = """
    const LIBC = "libc.so.6"
    const LIBC_strchr_is_pure = true

    struct Mark
    end

    function find_letter(text::String, letter::Char)
        return ccall((:strchr, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Cint), text, Cint(letter))
    end

    function test_address()
        return find_letter("abc", 'x') == C_NULL
    end

    function test_read()
        return unsafe_load(find_letter("abc", 'b')) == UInt8(98)
    end

    function test_text()
        return unsafe_string(find_letter("abc", 'b')) == "bc"
    end

    function test_number()
        return unsafe_load(Ptr{Mark}(C_NULL + 8)) === Mark()
    end

    function test_write()
        declares(outside_effect)
        unsafe_store!(Ptr{Mark}(C_NULL + 8), Mark())
        return true
    end
    """

const C_MEMORY_ANSWER =
    """{"passed": 5, "outside_count": 1, "problems": [], "blocked": [], "compiled": [], "ran": ["test_number()", "test_read()", "test_text()", "test_write()"]}\n"""
