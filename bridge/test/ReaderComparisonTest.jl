# Compares the new reader with that of the prototype, which uses the parser of Julia.

"The reader of the prototype."
module PrototypeReader
include("../../src/Definition.jl")
include("../../src/Reader.jl")
end

"The definitions of a text, or its errors."
function read_with(reader, text)
    try
        return reader.read_definitions(text)
    catch exception
        exception isa reader.ReadException || rethrow()
        return exception.errors
    end
end

# The two readers have types of their own, so their results are compared as texts. An expression has no line here: after a new
# line, the prototype gives it the line before.
describe(value) = repr(value)
describe(value::Set) = describe(sort!(collect(value)))
describe(value::Vector) = string("[", join(map(describe, value), " "), "]")
function describe(value::Union{Giulia.Definition,Giulia.Statement,Giulia.Expression,Giulia.TypedName,PrototypeReader.Definition,
                               PrototypeReader.Statement,PrototypeReader.Expression,PrototypeReader.TypedName})
    is_expression = value isa Union{Giulia.Expression,PrototypeReader.Expression}
    parts = [describe(getfield(value, name)) for name in fieldnames(typeof(value)) if !(name === :index || is_expression && name === :line)]
    return string(nameof(typeof(value)), "(", join(parts, ", "), ")")
end

is_rejected(result) = result isa Union{Vector{Giulia.CodeError},Vector{PrototypeReader.CodeError}}

# The new reader rejects on purpose what the prototype accepts here: a name with other letters than those of ASCII, `in`, `isa`
# and `where` as names, and a keyword as a type.
const STRICTER_RULES = r"[^\x00-\x7f]|\b(in|isa|where)\b|::\s*(break|return|continue|function)\b"

"Read texts with both readers. Return how many texts both accept with equal trees, both reject, and how many differ."
function compare_readers(texts)
    accepted = rejected = different = 0
    for text in texts
        expected, result = read_with(PrototypeReader, text), read_with(Giulia, text)
        if is_rejected(expected) && is_rejected(result)
            rejected += 1
        elseif !is_rejected(expected) && !is_rejected(result) && describe(expected) == describe(result)
            accepted += 1
        elseif is_rejected(expected) || !occursin(STRICTER_RULES, text)
            different += 1
            println("The readers differ:\n$text\nthe parser of Julia: $(describe(expected))\nthe new reader: $(describe(result))")
        end
    end
    return (; accepted, rejected, different)
end

# Tokens from the whole syntax of Julia.
const JULIA_TOKENS = [
    EXTRA_TOKENS; "[ ] { } ; : && || ! -> => \" ' 0x1 1.5 2_0 1__2 007 # #= =# for while begin do in isa where @m \$ ? += ... .. .+ -- % / ^ <= != === mutable" |> split;
    "abstract type const _ ` \\ | ~ let try module quote global <: |> & a! a!=b 1e5 2f 3x \"a\" 'c' break import macro .x ::Int ÷ é .= () [1] // << > :a (x,)" |> split;
    "\n# c\n"; "\r"; "\t"; "end end"; "9223372036854775808"; "-9223372036854775808"; "- 1"; "x ? 1 : 2"]

@testset "the reader agrees with the parser of Julia" begin
    random = MersenneTwister(11)
    count = parse(Int, get(ENV, "GIULIA_READER_TEXTS", "1000"))
    programs = [make_random_program(random) for _ in 1:count]
    @test compare_readers(programs) == (; accepted = count, rejected = 0, different = 0)
    sources = [split_tokens(text) for text in [split(EXAMPLE, "\n\n"); [make_random_program(random; struct_count = 1, function_count = 1) for _ in 1:30]]]
    append!(empty!(EXTRA_TOKENS), JULIA_TOKENS)
    result = compare_readers(mutate(random, rand(random, sources)) for _ in 1:(10 * count))
    @test result.different == 0
    @test result.accepted > div(count, 3) && result.rejected > 5 * count
end
