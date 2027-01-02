# The library groups and the functions of the programs with a call with a dot, for `DottedCallTest.jl`, `DottedUseTest.jl` and `DottedCheckTest.jl`.

load_helpers("Example", "LanguageRun", "LanguageText", "GeneratorUse")

const DOTTED_LIBRARY = string(GENERATOR_LIBRARY, "\n", join(map(read_library_group, ["flags.gl", "substring.gl", "search.gl", "matrix.gl", "pattern.gl", "eachsplit.gl", "match.gl", "dotted.gl"]), "\n"), "\n")

const DOTTED_PROGRAM = TEXT_FUNCTIONS * """
    @noinline function hide(value)::Any
        return value
    end
    function make_grid(height::Int, width::Int)::Matrix{Int}
        grid = Matrix{Int}(undef, height, width)
        for place in 1:height * width
            grid[place] = 10 * place
        end
        return grid
    end
    function make_floats(height::Int, width::Int)::Matrix{Float64}
        grid = Matrix{Float64}(undef, height, width)
        for place in 1:height * width
            grid[place] = 0.0
        end
        return grid
    end
    twice(value::V) where {V} = 2 * value
    half(value::V) where {V} = value > 2 ? value / 2 : value
    describe(value::Number) = string(typeof(value), " 1, ", typeof(value), " ", value)
    function describe(items)
        texts = [string(typeof(items), " ", length(items))]
        for item in items
            push!(texts, string(typeof(item), " ", item))
        end
        return join_texts(texts, ", ")
    end
    function describe_try(call)
        try
            return describe(call())
        catch exception
            return string(typeof(exception))
        end
    end
    """
