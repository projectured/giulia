load_helpers("LanguageComparison", "LanguageRun", "LanguageText")
const BASE = TEXT_FUNCTIONS * """
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    struct Steps <: AbstractVector{Int}
        last::Int
    end
    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function size(items::Steps)
        return (items.last,)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    function Base.getindex(items::Steps, place::Int)::Int
        return place
    end
    struct Money <: Number
        size::Int
    end
    @noinline function get_open(value)
        return value
    end
    """
const LIBRARY = """
    function Base.length(items::A)::Int where {A<:AbstractVector}
        return size(items)[1]
    end
    function Base.iterate(items::A) where {A<:AbstractVector}
        return iterate(items, 1)
    end
    function Base.iterate(items::A, place::Int) where {A<:AbstractVector}
        if place > length(items)
            return nothing
        end
        return (items[place], place + 1)
    end
"""
const USES = """
    function sum_vector(items::AbstractVector{Int})
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    function walk(items)
        shown = ""
        for item in items
            shown = string(shown, item, ";")
        end
        return shown
    end
    function steps(items)
        shown = ""
        next = iterate(items)
        while next !== nothing
            item, state = next
            shown = string(shown, item, ";")
            next = iterate(items, state)
        end
        return shown
    end
    function fill(count::Int)
        items = Vector{Int}(undef, count)
        for place in 1:count
            items[place] = place
        end
        return items
    end
    function run_small(text::String)
        shown = ""
        for value in Any[[1, 2], Track{Int}([1, 2]), Steps(2), Track{String}(["a", text]), Any[text, 1], (1, "b"), (a = 1, b = 2), text, "aé€😀\\xe2\\x82\\xff\\xf0\\xc0z", 5, 'c', 2.5, true, Money(3), Int[], (), ""]
            shown = string(shown, walk(value), steps(value), "|")
        end
        return shown
    end
    function run_array(text::String)
        return string(sum_vector(fill(3000000)))
    end
    function run_steps(text::String)
        return string(sum_vector(Steps(3000000)))
    end
    function run_wrong(text::String)
        value = get_open(:a)
        try
            return walk(value)
        catch exception
            return string(typeof(exception), "x")
        end
    end
"""

const PLAIN = ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing)
const COUNT = 3000000
const MORE = """
    function sum_exact(items::A) where {A<:AbstractVector{Int}}
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    function count_vector(items::AbstractVector{Int})
        total = 0
        for item in items
            total = total + 1
        end
        return total
    end
    function run_fill(text::String)
        return string(length(fill($COUNT)))
    end
    function run_array(text::String)
        return string(sum_vector(fill($COUNT)))
    end
    function run_count(text::String)
        return string(count_vector(fill($COUNT)))
    end
    function run_exact(text::String)
        return string(sum_exact(fill($COUNT)))
    end
    function run_steps(text::String)
        return string(sum_vector(Steps($COUNT)))
    end
    function run_exact_steps(text::String)
        return string(sum_exact(Steps($COUNT)))
    end
"""
for (name, library) in ("without" => "", "with" => LIBRARY)
    println("FORM ", name)
    more = library == "" ? replace(MORE, r"function run_exact_steps.*"s => "") : MORE
    program = compile_program(BASE * library * replace(USES, r"function run_array.*?end\n"s => "", r"function run_steps.*?end\n"s => "") * more)
    withenv(PLAIN...) do
        run_calls(program, ["run_fill" => "x"])
        for name in ("run_fill", "run_array", "run_count", "run_exact", "run_steps", "run_exact_steps")
            library == "" && occursin("steps", name) && continue
            time = @elapsed result = only(run_calls(program, [name => "x"]; time_limit = 60.0))
            println("  ", name, " ", result.outcome, " ", result.text, " ", round(1e9 * time / COUNT; digits = 1), " ns for each pass")
        end
    end
end
@test false
