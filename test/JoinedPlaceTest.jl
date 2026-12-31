# The places of a joined list `[first; second]` in a program, the types that a caller knows, and own methods of `vcat`. The programs are compared with stock Julia.

load_helpers("JoinedListUse")

const JOINED_USES = """
    struct Page
        lines::Vector{String}
        rows::Int
    end
    function Base.vcat(page::Page, others::Page...)
        lines = copy(page.lines)
        for other in others
            append!(lines, other.lines)
        end
        return Page(lines, page.rows)
    end
    function count_width(items::Vector{Int}, more::Int)
        joined = [items; more; items]
        width = 0
        for item in joined
            width += item
        end
        return width + joined[1]
    end
    function make_rows(items::Vector{T}, item::S) where {T, S}
        return T[items; item]
    end
    function run_uses(text::String)
        items = [1, 2]
        joined = [items; 3]
        push!(joined, 4)
        lines = ["a"
                 split(text, 'b')
                 "c"]
        parts = String[string(items, joined, count_width(items, 5)), describe(lines), describe([items;]), describe([[items]; [[3]]]), describe(make_rows(items, 2.0)), describe(make_rows(Any[], items))]
        append!(parts, [describe([x + 1 for x in [items; 5] if x > 1]), describe([[x; 0] for x in items]), describe(Pair{Symbol,Any}[:a => 1; [:b => text]]), describe([[1; 2]; [3; 4]])])
        append!(parts, [describe(reduce(vcat, [[1], [2.5], [3]])), describe(vcat(items, items)), describe(vcat()), describe(vcat(1, 2)), string(length([Page([text], 1); Page(["b"], 2)].lines))])
        return join_texts(parts, "; ")
    end
    function run_order(text::String)
        seen = Int[]
        note(x) = (push!(seen, x); x)
        first = [note(1); [note(2), note(3)]; note(4)]
        second = Any[note(5); note(6)]
        return string(seen, first, second)
    end
    function run_errors(text::String)
        try
            return describe(Int[[1]; text])
        catch exception
            return string(typeof(exception))
        end
    end
    function run_other_errors(text::String)
        try
            return describe(Int[[1]; hide([2.5])])
        catch exception
            return string(typeof(exception), " ", sprint(showerror, exception))
        end
    end
    """

@testset "a joined list stands in each place of a value, and an own method of `vcat` takes its parts" begin
    calls = [name => text for name in ("run_uses", "run_order", "run_errors", "run_other_errors") for text in ("abc", "xyz")]
    for is_direct in (false, true)
        program = compile_program(JOINED_LIBRARY * JOINED_PROGRAM * JOINED_USES; is_direct)
        @test find_differences(program, write_for_julia(JOINED_PROGRAM * JOINED_USES), calls) == []
        free_program!(program.questions)
    end
end
