# A second look at the repair of fault 256, 5411a45af on `type-of-an-open-tuple`, before its land: an operator takes a tuple whose type only the run knows, such as `own + (x, 1)` with `x::Any`. Each case is a program
# of its own with own methods for the operator or for a comparison of the parts. Stock Julia gives the results. A stop with "not in the language yet" is no fault, and `LOOK` names a file that gets each such case.
#
#   julia --project test/runtests.jl test/adversarial/OperatorWithOpenTuple.jl

include("programs/PlacePrograms.jl")

const OPERATOR_START = """
    struct Own{T}
        value::T
    end
    function show_result(value)::String
        return string(typeof(value), " ", value)
    end
    """

const PLUS = "function Base.:(+)(first::Own, second::T) where {T}\n return T[second]\nend\n"
const EQUAL = "function Base.:(==)(first::Own, second::Own)::Bool\n return first.value == second.value\nend\n"
const LESS = "function Base.isless(first::Own, second::Own)::Bool\n return isless(second.value, first.value)\nend\n"

# The name, the methods, and the expressions. `x`, `y` and `z` have the type `Any`: a number, a number, and a text.
const OPERATOR_CASES = [
    ("a method for each type, an operator as a value, an assignment of its result, and a pair", PLUS * "function add_to_list(value)\n own = Any[Own(1)]\n own[1] = own[1] + value\n return own\nend\nfunction add_to_variable(value)\n total = 1\n total = total + value\n return total\nend\n",
     ["Own(1) + (x, 1)", "Own(1) + (z, 1)", "Own(1) + (x, z)", "Own(1) + (x, (y, z))", "Own(1) + (a = x,)", "Own(1) + (hide((x, 1)), 1)", "Own(1) + (hide(nothing), 1)", "Own(1) + ()", "Own(1) + x", "2 + x", "(Own(1) + (x, 1))[1][1] + y",
      "[Own(1) + pair for pair in [(x, 1), (x, 2)]]", "[Own(1) + pair for pair in Any[(x, 1), (z, 2)]]", "foldl((own, pair) -> Own(1) + pair, [(x, 1), (x, 2)]; init = Own(1))",
      "add_to_list((x, 1))", "add_to_list((z, 1))", "add_to_variable(x)",
      "(x, 1) => y", "x => (y, 1)", "(x, 1) => (z, 1)", "((x, 1) => y) == ((1, 1) => 2)", "Dict((x, 1) => (z, 1))", "[(x, 1) => y, (y, 2) => x]", "((x, 1) => (z, 1)).first[1]", "((x, 1) => (z, 1)) isa Pair{Tuple{Int,Int},Tuple{String,Int}}"]),
    ("a second method for an own value", PLUS * "function Base.:(+)(first::Own, second::Own)\n return second\nend\n", ["Own(1) + (x, 1)", "Own(1) + hide(Own(1))", "Own(1) + (hide(Own(1)), 1)", "Own(1) + Own((x, 1))"]),
    ("a second method for a number", PLUS * "function Base.:(+)(first::Own, second::Int)\n return second\nend\n", ["Own(1) + (x, 1)", "Own(1) + x", "Own(1) + z", "Own(1) + (x, 1)[1]"]),
    ("the tuple is first and second", PLUS * "function Base.:(+)(first::T, second::Own) where {T}\n return Own{T}(first)\nend\n", ["(x, 1) + Own(1)", "Own(1) + (x, 1)", "(x, z) + Own(z)", "((x, 1) + Own(1)).value[1]", "typeof((x, 1) + Own(1)) === Own{Tuple{Int,Int}}", "(((x, 1) + Own(1)).value, z) + Own(2)"]),
    ("other operators and an own pair", "function Base.:(^)(first::T, second::Own) where {T}\n return T[first]\nend\nfunction Base.:(%)(first::Own, second::T) where {T}\n return Own{T}(second)\nend\nfunction Base.:(|)(first::Own, second::T) where {T}\n return T\nend\nfunction Base.:(&)(first::T, second::Own) where {T}\n return T\nend\n" * "function Base.:(-)(first::Own, second::T) where {T}\n return T[]\nend\nfunction Base.:(*)(first::Own, second::T) where {T}\n return T[second, second]\nend\nfunction Base.:(/)(first::T, second::Own) where {T}\n return T[first]\nend\n" * "function Base.:(=>)(first::Own, second::T) where {T}\n return T[second]\nend\n",
     ["(x, 1) ^ Own(1)", "(z, 1) ^ Own(1)", "x ^ Own(1)", "Own(1) % (x, z)", "Own(1) | (x, (y, z))", "(a = z,) & Own(1)", "3 ^ 2", "7 % 4", "5 | 2", "5 & 4",
      "Own(1) - (x, 1)", "Own(1) * (x, z)", "(x, 1) / Own(2)", "length(Own(1) * (x, z))", "x - y", "x * 2", "x / y",
      "Own(1) => (x, 1)", "(x, 1) => Own(1)", "1 => (x, 1)"]),
    ("the parts have an own equality", EQUAL, ["(Own(x), 1) == (Own(1), 1)", "(hide(Own(1)), x) == (Own(1.0), 1)", "(hide(Own(1)), x) != (Own(2), 1)", "isequal((hide(Own(1)), x), (hide(Own(1)), y))", "(hide(Own(1)), x) in [(Own(1), 1)]", "(hide(Own(1)), x) in Any[2, (Own(1.0), 1)]", "(x, 1) == (y, 1)", "(x, 1) == (x, 1.0)", "(x, 1) == z",
        "(a = x,) == (a = 1,)", "(a = x,) == (b = 1,)", "(hide(Own(1)), x) === (Own(1), 1)"]),
    ("the parts have an own order", LESS * EQUAL, ["(hide(Own(1)), x) < (hide(Own(2)), y)", "(hide(Own(2)), x) < (hide(Own(1)), y)", "isless((x, hide(Own(2))), (1, hide(Own(1))))", "(x, 1) < (y, 1)", "(z, 1) > (\"b\", 1)", "(x, 1) <= (x, 1)", "(x, 1) >= (y, 0)", "cmp((x, 1), (y, 2))", "sort([(x, z), (y, z), (0, z)])", "isless((x,), (x, 1))"]),
    ("an own equality for each type", "function Base.:(==)(first::Own, second::T)::Bool where {T}\n return T === Tuple{Int,Int}\nend\nfunction Base.:(==)(first::Own, second::Own)::Bool\n return false\nend\n",
     ["Own(1) == (x, 1)", "Own(1) != (x, 1)", "Own(1) == (z, 1)", "Own(1) == x", "Own(1) in [(x, 1)]", "Own(1) in Any[(x, 1), 2]", "(Own(1), x) == ((1, 1), 1)", "(Own(1), 1) == ((x, 1), 1)", "isequal(Own(1), (x, 1))", "(x, 1) == (y, 1)", "Own(1) == hide((x, 1))"]),
    ("an own order for each type", "function Base.:(<)(first::Own, second::T) where {T}\n return T\nend\nfunction Base.isless(first::T, second::Own)::Bool where {T}\n return T === Tuple{Int,Int}\nend\n", ["Own(1) < (x, 1)", "(x, 1) > Own(1)", "(x, 1) < Own(1)", "isless((x, 1), Own(1))", "isless((z, 1), Own(1))", "Own(1) > (x, 1)", "(x, 1) < (y, 1)", "x < y"]),
    ("a hash of the parts", EQUAL * "function Base.hash(value::Own, seed::UInt64)\n return hash(value.value, seed)\nend\n", ["hash((x, 1)) == hash((1, 1))", "hash((hide(Own(1)), x)) == hash((Own(1), 1))", "hash((a = x,)) == hash((a = 1,))", "hash((x, z), UInt64(3)) == hash((1, \"a\"), UInt64(3))", "length(Set(Any[(x, 1), (1, 1), (hide(Own(1)), 1), (Own(1), 1)]))",
        "Dict((x, 1) => 2)[(1, 1)]", "Dict{Any,Int}((hide(Own(1)), x) => 2)[(Own(1), 1)]", "haskey(Dict((x, 1) => 2), (y, 1))", "hash((x, 1)) == hash((1.0, 1))"]),
    ("an own `in`", "function Base.in(item::T, list::Own)::Bool where {T}\n return T === Tuple{Int,Int}\nend\n", ["(x, 1) in Own(1)", "(z, 1) in Own(1)", "!((x, 1) in Own(1))", "(x, 1) in [(1, 1)]", "x in Own(1)"]),
    ("a comparison of two own values with a tuple in braces", "function Base.:(<)(first::Own{T}, second::Own{T}) where {T}\n return T\nend\nfunction Base.:(<)(first::Own, second::Own)\n return false\nend\n", ["Own((x, 1)) < Own((y, 1))", "Own((x, 1)) < Own((z, 1))", "Own((x, 1)) < Own((1, 1))", "Own((x, 1)) > Own((z, 1))"]),
]

"The error text without the names of the program."
get_error_line(text) = replace(first(split(text, '\n')), r"\s+" => " ")

@testset "an operator takes a tuple whose type only the run knows" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    wrong = []
    for (name, methods, expressions) in OPERATOR_CASES
        definitions = PLACE_START * OPERATOR_START * methods
        calls = join("function try_$index(text::String)::String\n x = hide(1)\n y = hide(2)\n z = hide(\"a\")\n try\n  return show_result($expression)\n catch exception\n  return string(\"throws \", exception isa MethodError)\n end\nend\n" for (index, expression) in enumerate(expressions))
        refused = Dict{Int,String}()
        for (slot, line, message) in find_errors(ask_about(PLACE_LIBRARY * definitions * calls))
            found = match(r"^try_(\d+)\(", slot)
            found === nothing ? println(report, name, "\t?\t", slot, "\t", get_error_line(message)) : get!(refused, parse(Int, found[1]), get_error_line(message))
        end
        for index in sort!(collect(keys(refused)))
            println(report, name, "\t", expressions[index], "\trefused\t", refused[index])
            occursin("not in the language yet", refused[index]) || push!(wrong, (name, expressions[index], refused[index]))
        end
        taken = [index for index in eachindex(expressions) if !haskey(refused, index)]
        texts = ["function try_" * text for text in split(calls, "function try_"; keepempty = false)]
        differences = find_differences(definitions * join(texts[taken]), ["try_$index" => "a" for index in taken]; known_text = PLACE_LIBRARY)
        for ((slot, _), expected, result) in differences
            expression = expressions[parse(Int, chopprefix(slot, "try_"))]
            println(report, name, "\t", expression, "\tDIFFERENT\t", expected, "\t", get_error_line(string(result.outcome, " ", result.text)))
            # The run says a limit too.
            occursin("not in the language yet", result.text) || push!(wrong, (name, expression, expected, result))
        end
        println(report, name, "\t", length(taken) - length(differences), " same")
        flush(report)
    end
    report === devnull || close(report)
    @test wrong == []
end
