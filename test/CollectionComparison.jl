# Random bodies of functions that call the library and the language with collections and texts of many types. Stock Julia runs the same bodies, and `compare_bodies` of `LibraryCalls` compares
# the texts that they give, also of an exception.

const COLLECTION_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")

"The functions that the bodies call."
const BODY_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end

    """

const NUMBER_PIECES = ["1", "22", "-3", "+7", "0", "0x1f", "0b11", "9223372036854775807", "9223372036854775808", "300", "1.5", "-0.25", "1e3", "1e999", "true", "false", "inf", "x", "é", "-", " ", ""]

"A `parse` or a `tryparse` of a text of the type `String` or `SubString{String}`, which is known to the compiler or not."
function make_parse_body(random)
    text = join(rand(random, NUMBER_PIECES, rand(random, 1:3)), rand(random, ["", " "]))
    first = rand(random, collect(eachindex(text * " ")))
    last = rand(random, [prevind(text, first); collect(eachindex(text))])
    part = rand(random, [repr(text), "SubString($(repr(text)), $first, $last)", "strip($(repr(text)))", "split($(repr(text)), ' ')[end]"])
    type = rand(random, ["Int", "UInt8", "Int32", "Float64", "Bool"])
    value = rand(random, [part, "open_value($part)::AbstractString"])
    return "return repr($(rand(random, ["parse", "tryparse"]))($type, $value))"
end

const BODY_MAKERS = [make_parse_body]

"""
Compare the texts that `count` random bodies give in Giulia with those of stock Julia, in an executable or in an instance. Return how many bodies there are, and how many of them have another text.
"""
function compare_random_collections(random, count)
    bodies = unique([rand(random, BODY_MAKERS)(random) for _ in 1:count])
    calls = ["run_$index" => "" for index in eachindex(bodies)]
    differences = find_differences(BODY_FUNCTIONS * write_runs(bodies), calls; known_text = COLLECTION_LIBRARY, is_direct = rand(random, Bool))
    for ((name, _), expected, result) in first(differences, 3)
        println("$(bodies[parse(Int, chopprefix(name, "run_"))]) gives $(repr(result.text)) in Giulia, and $(repr(expected[2])) in Julia")
    end
    return (; bodies = length(bodies), different = length(differences))
end
