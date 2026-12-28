# The report of an executable about its arenas. A block that keeps its values too long, or that joins without a need, gives the same results, so only these numbers show it.

load_helpers("ExecutableTaskComparison")

const REPORTED_TEXT = """
    mutable struct Item
        name::String
        value::Any
    end
    struct Fault <: Exception
        name::String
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
    function main(arguments::Vector{String})::Int
        old = Item("old", nothing)
        for number in 1:parse(Int, arguments[2])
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
            function read_report(mode, count)
                report = joinpath(folder, "report")
                rm(report; force = true)
                settings = ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing, "GIULIA_SEARCH_REPORT" => report)
                @test withenv(() -> run_executable(path, mode, string(count)), settings...) == (0, "", "")
                found = match(r"^searches (\d+) longest_ns \d+ threads \d+(?: blocks (\d+) joins (\d+) joined_bytes (\d+))?\n$", read(report, String))
                @test !isnothing(found)
                return isnothing(found) ? nothing : Tuple(isnothing(part) ? -1 : parse(Int, part) for part in found.captures)
            end
            @test read_report("nothing", 3) == (0, -1, -1, -1)
            # Each block makes about 1.5 MB of garbage. Its end frees them, so 450 MB of garbage need no search.
            for (mode, blocks) in ("garbage" => 300, "result" => 300, "text" => 300, "beside" => 300, "exception" => 600, "inner" => 600)
                @test (mode, read_report(mode, 300)) == (mode, (0, blocks, 0, 0))
            end
            # The arena has 24 pages for the elements of its arrays, and one for its small values.
            @test read_report("write", 10) == (0, 10, 10, 10 * 25 * 65536)
            # A search starts at each 16th page: 1,000,000 bytes have 15.3 pages.
            @test read_report("limit", 1) == (250 ÷ 16, 1, 0, 0)
        end
    end
end
