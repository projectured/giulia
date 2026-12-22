# The list of the calls that waited when a run ended. The table of a block names the expression of each call in it, also in the copies of small functions.

load_helpers("LanguageRun", "LanguageText")

"The table of a block: the place of each row with the words between the stack pointer and the return address, and the place of each call with its chain."
function read_call_table(block)
    size = only(reinterpret(Int, block[1:8]))
    table = IOBuffer(block[9+size:end])
    function read_packed_number()
        number, shift = 0, 0
        while true
            byte = read(table, UInt8)
            number |= Int(byte & 0x7f) << shift
            byte < 0x80 && return number
            shift += 7
        end
    end
    read_rows(read_value) = (place = 0; [(place += read_packed_number(), read_value()) for _ in 1:read_packed_number()])
    read_chain() = (count = read_packed_number(); call = read_packed_number(); (call, [(read_packed_number(), read_packed_number()) for _ in 1:count]))
    frames, calls = read_rows(read_packed_number), read_rows(read_chain)
    @test eof(table)
    return (; size, frames, calls)
end

"The table of the code of a function, with the slots of its numbers."
function read_function_table(program, slot)
    code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
    block = make_stored_block(Compiler.fill_slot_numbers(code.text, collect(1:length(code.slots))))
    return (; read_call_table(block)..., slots = program.names.texts[code.slots])
end

get_call_nodes(program, slot) = parse.(Int, split(get_answer(program, Compiler.ASK_CALL_NODES, slot), '\n'; keepempty = false))

"The number of the calls in the text for LLVM of a function, without its copies."
count_calls(llvm_text) = count(r"^  (%\S+ = )?(tail )?call "m, match(r"^define (?!internal).*?^}"ms, llvm_text).match)

const CHAIN_PROGRAM = """
    struct Oops <: Exception
        code::Int
    end

    function check(x::Int)
        if x > 3
            throw(Oops(x))
        end
        return x + 1
    end

    function check_twice(x::Int)
        return check(x) + check(x * 2)
    end

    function pick(values::Vector{Int}, x::Int)
        try
            return values[check_twice(x)]
        catch
            return div(x, length(values))
        end
    end

    function outer(x::Int, y::Int = check(x))
        return x + y
    end

    function wide(x::Int; y::Int = 1)
        return check(x) + y
    end
    """

@testset "the table of a block names the expression of each call" begin
    program = ask_about(CHAIN_PROGRAM)
    reading = Compiler.read_definitions(CHAIN_PROGRAM, program.names)
    trees = Dict(program.names.texts[definition.slot] => definition.tree for definition in reading.definitions)
    trees["wide(Int; y::Int)"] = trees["wide(Int)"]
    function show_step(slot, call)
        node = get(get_call_nodes(program, slot), call, 0)
        found = node == 0 ? nothing : Compiler.find_node(trees[slot], node)
        return "$(first(split(slot, '('))): $(found === nothing ? "" : CHAIN_PROGRAM[found.first:found.last])"
    end
    "The different chains of a function, the innermost expression first."
    function show_chains(slot)
        (; calls, slots) = read_function_table(program, slot)
        return unique(join(reverse([show_step(slot, call); [show_step(slots[number], step) for (number, step) in copies]]), " < ") for (_, (call, copies)) in calls)
    end
    # The first call of a function looks whether its test must stop, and belongs to no expression.
    @test show_chains("check(Int)") == ["check: throw(Oops(x))"]
    @test show_chains("check_twice(Int)") ==
          ["check_twice: ", "check: throw(Oops(x)) < check_twice: check(x)", "check: throw(Oops(x)) < check_twice: check(x * 2)"]
    @test ["check_twice: check(x * 2) < pick: check_twice(x)", "pick: values[check_twice(x)]", "pick: div(x, length(values))"] ⊆
          show_chains("pick(Vector{Int}, Int)")
    # The code of a slot without a definition has calls without an expression.
    @test show_chains("default outer(Int)") ⊇ ["check: throw(Oops(x)) < default outer: ", "default outer: "]
    @test "wide: " in show_chains("wide(Int)")
    @test "check: throw(Oops(x)) < wide: check(x)" in show_chains("wide(Int; y::Int)")
end

@testset "each call of the example of the language has an expression and a frame" begin
    program = ask_about(LANGUAGE_PROGRAM)
    slots = filter(endswith(')'), get_slots(program))
    for slot in slots
        code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
        nodes = get_call_nodes(program, slot)
        # The code of a definition with keywords or with default values can be a small code, whose tree the compiler makes.
        @test isempty(nodes) || length(nodes) == count_calls(code.text)
        (; size, frames, calls) = read_function_table(program, slot)
        @test issorted(first.(frames)) && issorted(first.(calls)) && first(frames) == (0, 0)
        for (place, (call, _)) in calls
            # The stack pointer is a multiple of 16 at a call, and the return address lies at the end of the frame. A function that ends with a call
            # can jump to the other function, and then it has no frame left.
            distance = last(frames[searchsortedlast(frames, place; by = first)])
            @test place < size && (isodd(distance) || distance == 0) && call > 0 && (isempty(nodes) || call <= length(nodes))
        end
    end
end
