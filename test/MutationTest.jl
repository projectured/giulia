# Makes random changes of the example. Each program that the checker accepts must have the types
# that stock Julia finds.

using Base: JuliaSyntax

const EXTRA_TOKENS = ["1", "true", "false", "x", "::", "Int", "Bool", "State", "==", "<", "+", "-", "*", "(", ")", ",", ".",
                      "=", "if", "else", "elseif", "end", "return", "\n", "wrap", "advance", "position", "speed", "state"]

split_tokens(text) = [String(codeunits(text)[token.range]) for token in JuliaSyntax.tokenize(text)]

"Change one to three tokens: replace, remove, repeat, or take one of another place."
function mutate(random, tokens)
    tokens = copy(tokens)
    for _ in 1:rand(random, 1:3)
        position = rand(random, eachindex(tokens))
        choice = rand(random, 1:4)
        if choice == 1
            tokens[position] = rand(random, EXTRA_TOKENS)
        elseif choice == 2
            deleteat!(tokens, position)
        elseif choice == 3
            insert!(tokens, position, " " * rand(random, EXTRA_TOKENS) * " ")
        else
            tokens[position] = rand(random, tokens)
        end
    end
    return join(tokens)
end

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
        types, julia_types = find_result_types(program), find_julia_result_types(program)
        is_equal = all(slot -> julia_types[slot] in (types[slot], "no result"), keys(types))
        is_equal || @info "Julia finds other types" text types julia_types
        @test is_equal
    end
    return accepted_count
end

@testset "random changes of the example have the types of Julia" begin
    @test compare_mutations(MersenneTwister(2), 4000) > 100
end
