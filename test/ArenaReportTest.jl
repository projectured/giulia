# The report of an executable about its arenas. A block that keeps its values too long, or that joins without a need, gives the same results, so only these numbers show it.

load_helpers("ExecutableTaskComparison")

const REPORTED_LIBRARY = join(map(read_library_file, ("pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl", "path.gl", "file.gl", "stream.gl")), "\n")

const REPORTED_TEXT = REPORTED_LIBRARY * "\nstruct EOFError <: Exception\nend\n" * """
    mutable struct Item
        name::String
        value::Any
    end
    struct Fault <: Exception
        name::String
    end
    struct Shelf
        numbers::Dict{Int,Int}
        names::Set{String}
        file::IOStream
    end
    function make_name(number::Int)
        return string("a name ", number)
    end
    function fill_memory(count::Int)              # each array has two pages of 64 KB for its elements
        total = 0
        for number in 1:count
            total = total + length(Vector{Int}(undef, 10000))
        end
        return total
    end
    function run_mode(mode::String, old::Item, number::Int)
        if mode == "garbage"
            run_in_arena(() -> fill_memory(12))
        elseif mode == "result"
            old.value = run_in_arena() do
                fill_memory(12)
                return [number, 1]
            end
        elseif mode == "text"
            run_in_arena() do
                old.name = make_name(number)
                fill_memory(12)
            end
        elseif mode == "beside"
            run_in_arena() do
                name = make_name(number)
                old.value = make_beside(() -> Item(name, name), old)
                fill_memory(12)
            end
        elseif mode == "exception"
            try
                run_in_arena() do
                    fill_memory(12)
                    run_in_arena() do
                        fill_memory(12)
                        throw(Fault(make_name(number)))
                    end
                end
            catch exception
                exception isa Fault && (old.name = exception.name)
            end
        elseif mode == "inner"
            run_in_arena() do
                run_in_arena(() -> fill_memory(12))
                fill_memory(1)
            end
        elseif mode == "write"
            run_in_arena() do
                fill_memory(12)
                old.value = [number]
            end
        elseif mode == "limit"
            run_in_arena(() -> fill_memory(125); search_after = 1000000)
        end
        return nothing
    end
    # An older dictionary, set and file of the library take room for more keys and bytes inside of the blocks.
    function fill_shelf(shelf::Shelf, count::Int)::Bool
        for number in 1:count
            run_in_arena() do
                fill_memory(12)
                for place in 1:20
                    shelf.numbers[20 * number + place] = place
                end
                push!(shelf.names, make_name(number))
                for place in 1:1000
                    if read(shelf.file, UInt8) != UInt8('a')
                        throw(Fault("another byte"))
                    end
                end
                if rem(number, 50) == 0
                    seek(shelf.file, 1000)
                    empty!(shelf.names)
                end
            end
        end
        return length(shelf.numbers) == 20 * count && shelf.numbers[50] == 10 && length(shelf.names) == rem(count, 50) && make_name(count) in shelf.names
    end
    function main(arguments::Vector{String})::Int
        count = parse(Int, arguments[2])
        if arguments[1] == "library"
            if fill_shelf(Shelf(Dict{Int,Int}(), Set{String}(), open(arguments[3])), count)
                return 0
            end
            return 1
        end
        old = Item("old", nothing)
        for number in 1:count
            run_mode(arguments[1], old, number)
        end
        return 0
    end
    """

@testset "the report of an executable counts the blocks, the joins and the searches" begin
    mktempdir() do folder
        with_new_server(folder) do send
            path = build_program(send, folder, "arenas", REPORTED_TEXT, "main")
            @test path != ""
            path == "" && return
            "The numbers of the report after `count` blocks of a mode: the searches, the blocks, the joins, and the bytes that joined."
            function read_report(mode, count, arguments...)
                report = joinpath(folder, "report")
                rm(report; force = true)
                settings = ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing, "GIULIA_SEARCH_REPORT" => report)
                @test withenv(() -> run_executable(path, mode, string(count), arguments...), settings...) == (0, "", "")
                found = match(r"^searches (\d+) longest_ns \d+ threads \d+(?: blocks (\d+) joins (\d+) joined_bytes (\d+))?\n$", read(report, String))
                @test !isnothing(found)
                return isnothing(found) ? nothing : Tuple(isnothing(part) ? -1 : parse(Int, part) for part in found.captures)
            end
            @test read_report("nothing", 3) == (0, -1, -1, -1)
            # Each block makes about 1.5 MB of garbage. Its end frees them, so 450 MB of garbage need no search.
            for (mode, blocks) in ("garbage" => 300, "result" => 300, "text" => 300, "beside" => 300, "exception" => 600, "inner" => 600)
                @test (mode, read_report(mode, 300)) == (mode, (0, blocks, 0, 0))
            end
            bytes_path = joinpath(folder, "bytes")
            write(bytes_path, "a"^100_000)
            @test read_report("library", 330, bytes_path) == (0, 330, 0, 0)
            # The arena has 24 pages for the elements of its arrays, and one for its small values.
            @test read_report("write", 10) == (0, 10, 10, 10 * 25 * 65536)
            # A search starts at each 16th page: 1,000,000 bytes have 15.3 pages.
            @test read_report("limit", 1) == (250 ÷ 16, 1, 0, 0)
        end
    end
end
