# Compares calls of the functions of the library with stock Julia. Each call is a function of one program. Giulia runs this program with the library, and stock Julia runs it with its own functions.

load_helpers("LanguageRun", "LanguageText")

read_groups(names...) = join(map(read_library_group, names), "\n")

"The groups that most functions of the library call."
const CALL_LIBRARY = read_groups("text.gl", "trim.gl", "substring.gl", "order.gl", "range.gl", "list.gl", "array.gl", "number.gl", "function.gl", "character.gl", "output.gl", "search.gl", "some.gl", "pair.gl",
                                 "dictionary.gl", "set.gl", "power.gl", "type.gl", "sum.gl", "reference.gl", "conversion.gl", "view.gl")

"The functions `run_1`, `run_2` and so on. Each one gives the text that a body returns, or the text of its exception."
write_runs(bodies) = join("""
    function body_$index(text::String)::String
        $(replace(chomp(body), "\n" => "\n    "))
    end
    function run_$index(text::String)::String
        try
            return body_$index(text)
        catch exception
            return string("throws ", sprint(showerror, exception))
        end
    end
    """ for (index, body) in enumerate(bodies))

"The body that gives the text of the value of an expression."
write_body(call) = "return string($call)"

"""
Each body with another result in Giulia than in stock Julia, with both results. `text` has the types and the functions that the bodies use, and `julia_head` has what only stock Julia needs before them.
A second round compiles the program as an executable does, where a call with a value of an open type calls the methods itself. `forget` takes a known difference out of the texts of both results.
"""
function compare_bodies(library, text, bodies; julia_head = "", forget = identity)
    differences = []
    for is_direct in (false, true)
        append!(differences, compare_compiled_bodies(library, text, bodies, is_direct, julia_head, forget))
        # A program with the library needs more than 1 GB, and the next one can take this memory.
        GC.gc()
    end
    return differences
end

"The same for one way of the compile. It is a function of its own, so nothing holds the program after it."
@noinline function compare_compiled_bodies(library, text, bodies, is_direct, julia_head, forget)
    program = text * write_runs(bodies)
    found = find_differences(compile_program(library * "\n" * program; is_direct, starts = RUN_FUNCTIONS), julia_head * program, ["run_$index" => "" for index in eachindex(bodies)])
    return [bodies[parse(Int, chopprefix(call.first, "run_"))] => (expected, result.outcome, result.text) for (call, expected, result) in found
            if first(expected) != result.outcome || forget(expected[2]) != forget(result.text)]
end
