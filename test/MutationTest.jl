# Makes random changes of the example. Each program that the checker accepts must have the types
# that stock Julia finds.

load_helpers("Example", "JuliaComparison", "RandomEdit")

"Whether a definition is a function with an argument that takes each value."
has_open_argument(definition) = definition isa FunctionDefinition && any(argument -> argument.type == "Any", definition.arguments)

"Compare `count` random programs. Return how many of them the reader and the checker accept."
function compare_mutations(random, count)
    tokens = split_tokens(EXAMPLE)
    accepted_count = 0
    for _ in 1:count
        text = mutate(random, tokens)
        definitions = try
            read_definitions(text)
        catch exception
            exception isa ReadException || rethrow()
            continue
        end
        program = make_program(definitions)
        all(is_valid, values(check_program(program))) || continue
        accepted_count += 1
        # The language has functions of its own in the types, such as `language ==(Int, Bool)`.
        types, julia_types = filter(((slot, _),) -> haskey(program.definitions, slot), find_result_types(program)), find_julia_result_types(program)
        # For an operation with a value of an open type, such as `wrap == 0`, Julia finds a wider type, because it counts `missing` and the methods of others.
        accepted_types = ["no result"; any(has_open_argument, values(program.definitions)) ? ["Any", "Union"] : String[]]
        is_equal = all(slot -> julia_types[slot] in (types[slot], accepted_types...), keys(types))
        is_equal || @info "Julia finds other types" text types julia_types
        @test is_equal
    end
    return accepted_count
end

@testset "random changes of the example have the types of Julia" begin
    @test compare_mutations(MersenneTwister(2), 4000) > 100
end
