# The address of an own array: `pointer(items)`, `pointer(items, index)` and `GC.@preserve`. Each call is compared with stock Julia.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const ADDRESS_LIBRARY = CALL_LIBRARY * read_groups("fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl", "codeunits.gl", "pointer.gl")

const ADDRESS_PROGRAM = """
    struct Event
        kind::UInt32
        place::Int32
    end
    function run_value(text::String)
        items = [3, 5, ncodeunits(text)]
        sum = GC.@preserve items unsafe_load(pointer(items)) + unsafe_load(pointer(items, 3))
        return string(sum)
    end
    function run_block(text::String)
        items = [3, 5, ncodeunits(text)]
        GC.@preserve items begin
            address = pointer(items, 2)
            unsafe_store!(address, 7)
            unsafe_store!(address, unsafe_load(address) + items[2], 2)
        end
        return string(items)
    end
    function run_block_value(text::String)
        items = [1.5, 2.5]
        bytes = collect(codeunits(text))
        size = GC.@preserve items bytes begin
            first = unsafe_load(pointer(items, 2))
            first + unsafe_load(pointer(bytes))
        end
        return string(size)
    end
    read_first(items::Vector{Int}) = GC.@preserve items unsafe_load(pointer(items))
    function read_last(items::Vector{Int})
        return GC.@preserve items begin
            address = pointer(items)
            unsafe_load(address, length(items))
        end
    end
    function find_place(items::Vector{Int}, sought::Int)
        GC.@preserve items begin
            address = pointer(items)
            for place in 1:length(items)
                if unsafe_load(address, place) == sought
                    return place
                end
            end
        end
        return 0
    end
    function run_functions(text::String)
        items = [ncodeunits(text), 4, 9]
        return string(read_first(items), " ", read_last(items), " ", find_place(items, 4), " ", find_place(items, 10))
    end
    function run_events(text::String)
        events = [Event(0x00000300, Int32(1)), Event(0x00000400, Int32(ncodeunits(text)))]
        kinds = UInt32[]
        GC.@preserve events for index in 1:length(events)
            event = Ptr{UInt8}(pointer(events, index))
            push!(kinds, unsafe_load(Ptr{UInt32}(event)))
            unsafe_store!(Ptr{Int32}(event + 4), Int32(10) * events[index].place)
        end
        return string(kinds, events[1].place, " ", events[2].place)
    end
    function run_matrix(text::String)
        items = [1 2; 3 4]
        GC.@preserve items unsafe_store!(pointer(items, 3), ncodeunits(text))
        return string(items[1, 2], " ", GC.@preserve(items, unsafe_load(pointer(items, 2))))
    end
    # Each kind of element has the size that C gives it, so the address of the second element shows this element.
    struct Small
        flag::Int8
        size::Int16
        value::Float64
        letter::UInt8
    end
    struct Outer
        first::UInt8
        inner::Small
        next::Ptr{Small}
        last::Int32
    end
    get_sizes() = string(sizeof(Small), " ", sizeof(Outer), " ", sizeof(Ptr{Int}), " ", sizeof(Tuple{UInt8,Int32}), " ", sizeof(Event), " ", sizeof(Bool))
    show_second(items::Vector{T}) where {T} = GC.@preserve items string(unsafe_load(pointer(items, 2)) === items[2], unsafe_load(pointer(items, UInt8(1))) === items[1])
    function run_sizes(text::String)
        small = Small(Int8(1), Int16(ncodeunits(text)), 1.5, 0x07)
        outer = Outer(0x01, small, Ptr{Small}(C_NULL), Int32(5))
        return string(get_sizes(), " ", show_second([small, Small(Int8(0), Int16(3), 2.5, 0x08)]), show_second([outer, Outer(0x02, small, Ptr{Small}(C_NULL), Int32(6))]), show_second([1.5, 2.5]), show_second([1.5f0, 2.5f0]),
                      show_second(UInt8[1, 2]), show_second(Int16[1, 2]), show_second(Int32[1, 2]), show_second(Ptr{Int}[C_NULL, C_NULL]))
    end
    # A block with a `GC.@preserve` in each place of a value, and one that another block or a loop leaves.
    join_values(first, second) = string(first, "-", second)
    function read_places(items::Vector{Int}, limit::Int)
        text = join_values(GC.@preserve(items, unsafe_load(pointer(items))), (GC.@preserve items unsafe_load(pointer(items, 2))) + 1)
        list = [GC.@preserve items unsafe_load(pointer(items, place)) for place in 1:length(items)]
        found = 0
        for place in 1:length(items)
            GC.@preserve items begin
                value = unsafe_load(pointer(items, place))
                value > limit && break
                value == 2 && continue
                found += value
            end
        end
        text = string(text, list, found, GC.@preserve(items, limit > 3 ? unsafe_load(pointer(items)) : 0))
        if GC.@preserve items unsafe_load(pointer(items)) > 0
            GC.@preserve items unsafe_store!(pointer(items), 100)
        end
        last = GC.@preserve items list for item in list
            item > 2 && GC.@preserve items unsafe_store!(pointer(items), item)
        end
        return string(text, items, last === nothing)
    end
    function throw_inside(items::Vector{Int})
        try
            GC.@preserve items begin
                unsafe_load(pointer(items)) > 1 && error("large")
                return "small"
            end
        catch exception
            return GC.@preserve exception items string(exception.msg, unsafe_load(pointer(items)))
        finally
            GC.@preserve items unsafe_store!(pointer(items), 1)
        end
    end
    function run_places(text::String)
        items = [1, 2, ncodeunits(text), 7]
        parts = [read_places(items, 5), read_places([ncodeunits(text), 4], 1), throw_inside(items), throw_inside(items)]
        call = () -> GC.@preserve items begin
            unsafe_store!(pointer(items), 4)
        end
        call()
        # The variable belongs to the closure too, and it gets another array.
        change = () -> (items = [9])
        value = GC.@preserve items begin
            address = pointer(items)
            change()
            items
        end
        push!(parts, string(value, address isa Ptr{Int}))
        nested = [8, 9]
        push!(parts, string(GC.@preserve items nested GC.@preserve nested unsafe_load(pointer(nested)) + unsafe_load(pointer(items))))
        # Values that have no address: a number, `nothing` and a text.
        count = 3
        none = nothing
        push!(parts, string(GC.@preserve count none text count + 1))
        return join(parts, "; ")
    end
    """

const ADDRESS_NAMES = ["run_value", "run_block", "run_block_value", "run_functions", "run_events", "run_matrix", "run_sizes", "run_places"]

@testset "the address of an array is as in stock Julia" begin
    for is_direct in (false, true)
        @test find_differences(compile_program(ADDRESS_LIBRARY * ADDRESS_PROGRAM; is_direct), TEXT_FUNCTIONS * ADDRESS_PROGRAM, [name => text for name in ADDRESS_NAMES for text in ("abc", "x")]) == []
    end
    # A search after each call frees and moves what it can.
    for settings in (("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "1"), ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1"))
        withenv(settings...) do
            @test find_differences(compile_program(ADDRESS_LIBRARY * ADDRESS_PROGRAM), TEXT_FUNCTIONS * ADDRESS_PROGRAM, [name => "abc" for name in ADDRESS_NAMES]) == []
        end
    end
end

"Programs whose array has no name behind its address. `read_later` frees what it can and writes over the free memory, and then it reads the address."
const LIFE_PROGRAM = """
    mutable struct Held
        items::Vector{Int}
        weak::WeakRef
    end
    @noinline function make_held(text::String)
        items = [ncodeunits(text) + place for place in 1:50]
        return Held(items, WeakRef(items))
    end
    @noinline function take_items!(held::Held)
        items = held.items
        held.items = Int[]
        return items
    end
    @noinline function use_memory()
        GC.gc()
        lists = [[-1 for place in 1:50] for list in 1:200]
        return length(lists)
    end
    is_alive(held::Held) = held.weak.value !== nothing
    @noinline function read_later(held::Held, address::Ptr{Int})
        use_memory()
        return string(unsafe_load(address, 3), is_alive(held))
    end
    @noinline function clear_stack(depth::Int)::Int
        return depth == 0 ? 0 : 1 + clear_stack(depth - 1)
    end
    @noinline function read_in_block(held::Held)
        items = take_items!(held)
        address = pointer(items)
        text = GC.@preserve items begin
            read_later(held, address)
        end
        clear_stack(50)
        use_memory()
        return string(text, is_alive(held))
    end
    # The call of `read_later` is the last step of the function, so it could take the place of the frame.
    @noinline function read_in_last_call(held::Held)
        items = take_items!(held)
        address = pointer(items)
        return GC.@preserve items read_later(held, address)
    end
    @noinline function read_in_left_block(held::Held)
        items = take_items!(held)
        address = pointer(items)
        GC.@preserve items begin
            return read_later(held, address)
        end
    end
    @noinline function read_in_loop(held::Held)
        texts = String[]
        for step in 1:2
            items = step == 1 ? take_items!(held) : [1, 2, 3]
            address = pointer(items)
            GC.@preserve items push!(texts, read_later(held, address))
        end
        return join(texts, " ")
    end
    @noinline function read_struct(held::Held)
        pair = (take_items!(held), 1)
        address = pointer(pair[1])
        return GC.@preserve pair read_later(held, address)
    end
    @noinline function read_open_value(held::Held)
        value = Any[take_items!(held)][1]
        address = pointer(value)::Ptr{Int}
        return GC.@preserve value read_later(held, address)
    end
    run_block(text::String) = read_in_block(make_held(text))
    run_last_call(text::String) = read_in_last_call(make_held(text))
    run_left_block(text::String) = read_in_left_block(make_held(text))
    run_loop(text::String) = read_in_loop(make_held(text))
    run_struct(text::String) = read_struct(make_held(text))
    run_open_value(text::String) = read_open_value(make_held(text))
    """

@testset "an array lives until the end of its `GC.@preserve`, and not longer" begin
    for is_direct in (false, true), settings in ((), ("GIULIA_MOVE_ALL" => "1",))
        program = compile_program(ADDRESS_LIBRARY * LIFE_PROGRAM; is_direct)
        withenv(settings...) do
            texts = Dict(result.name => result.text for result in run_calls(program, ["run_block" => "a", "run_last_call" => "a", "run_left_block" => "a", "run_loop" => "a", "run_struct" => "a", "run_open_value" => "a"]))
            @test texts == Dict()
        end
    end
end
