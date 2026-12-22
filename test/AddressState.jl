# A program whose state has a symbol and addresses of C, and the first lines of its run, for the tests of both servers.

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
