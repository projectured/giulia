# The programs of the probe of the early release, which `early-release.jl` and `early-release-objects.jl` read.

using Giulia: CompilerInJulia
const COMPILE_TEXT = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, read(joinpath(@__DIR__, "..", "test", "CompilerExecutable.jl"), String))[1]
const MEASURE_FOLDER = joinpath(dirname(@__DIR__), "measure")
read_measure(name) = read(joinpath(MEASURE_FOLDER, "$name.gl"), String)
make_start(start, rounds) = "\nfunction run_probe(text::String)\n    $start([\"$rounds\"])\n    return \"\"\nend\n"
# The answer of the run process goes to the standard output, so the number of the program goes to the other one.
const ROUNDS_TEXT = replace(read_measure("Rounds"), "Int32(1), bytes" => "Int32(2), bytes")
make_measure(name, start, rounds) = () -> (ROUNDS_TEXT * "\n" * read_measure(name) * make_start(start, rounds), "run_probe", "")

# The programs that write many references, with the groups of the library that they use.
load_helpers("LanguageText")
const WRITE_GROUPS = join(read_library_group("$name.gl") * "\n" for name in ("pair", "set", "dictionary", "array", "function", "order", "output", "text", "number", "character"))
make_write_program(start, rounds) = () -> (WRITE_GROUPS * ROUNDS_TEXT * "\n" * read(joinpath(@__DIR__, "write-costs.gl"), String) * make_start(start, rounds), "run_probe", "")

function make_facts_text(kind)
    line = "            append_field!(bytes, ask(program, ASK_CODE, definition.slot))\n"
    occursin(line, COMPILE_TEXT) || error("the text of `compile_text` changed")
    # `ask` alone gives an empty text for a question that nobody answered, so the text finds the answer first and stops when there is none.
    return replace(COMPILE_TEXT, line => """
        find_answer!(program, get_question!(program, $kind, definition.slot))
        facts_text = ask(program, $kind, definition.slot)
        if facts_text == ""
            error("a method has no facts")
        end
        append_number_field!(bytes, ncodeunits(facts_text))
""" * line)
end

list_matches(pattern, text) = [match[1] for match in eachmatch(pattern, text)]

"A program some times, where each name that it defines ends with the number of the copy, as in `large-check-times.jl`."
function make_copies(text, count)
    shared = Set([list_matches(r"^ *const (\w+) = \"lib[^\"]*\""m, text); list_matches(r"^ *const (\w+_is_pure)\b"m, text)])
    patterns = (r"^ *function (\w+!?)\("m, r"^ *(?:mutable )?struct (\w+)"m, r"^ *abstract type (\w+)"m, r"^ *const (\w+)"m)
    names = setdiff(Set(Iterators.flatten(list_matches(pattern, text) for pattern in patterns)), shared)
    without_shared = isempty(shared) ? text : replace(text, Regex("^ *const (?:$(join(shared, '|'))) = .*\n", "m") => "")
    rename(name, number) = name in names ? (endswith(name, '!') ? "$(chop(name))_$(number)!" : "$(name)_$number") : name
    copies = [replace(without_shared, r"(?<!\w)[A-Za-z_]\w*(?:!(?!=))?" => name -> rename(name, number)) for number in 2:count]
    return join([text; copies], "\n")
end

"For each program: its text, the function that starts it, and its argument."
const PROGRAMS = Dict(
    "compiler" => () -> (CompilerInJulia.SOURCE * "\n" * COMPILE_TEXT, "compile_text", CompilerInJulia.SOURCE),
    # The same work, and the local facts or the summary of each method: what the code of a method costs more when it reads them.
    "local-facts" => () -> (CompilerInJulia.SOURCE * "\n" * make_facts_text("ASK_LOCAL_FACTS"), "compile_text", CompilerInJulia.SOURCE),
    "facts" => () -> (CompilerInJulia.SOURCE * "\n" * make_facts_text("ASK_SUMMARY"), "compile_text", CompilerInJulia.SOURCE),
    # The same program for a small input, to look at single samples.
    "small" => () -> (CompilerInJulia.SOURCE * "\n" * COMPILE_TEXT, "compile_text", read(joinpath(CompilerInJulia.FOLDER, "Text.gl"), String)),
    # The compiler four times, with other names in each copy, and so about four times as many methods.
    "copies" => () -> (CompilerInJulia.SOURCE * "\n" * COMPILE_TEXT, "compile_text", make_copies(CompilerInJulia.SOURCE, 4)),
    "tree" => make_measure("BinaryTree", "run_binary_tree", 40),
    "sort" => make_measure("Quicksort", "run_quicksort", 40),
    "bodies" => make_measure("Bodies", "run_bodies", 500),
    "fannkuch" => make_measure("Fannkuch", "run_fannkuch", 100),
    "matrix" => make_measure("MatrixProduct", "run_matrix_product", 400),
    "array" => make_measure("GrownArray", "run_grown_array", 100),
    "text" => make_measure("TextWork", "run_text_work", 200),
    "shapes" => make_measure("Shapes", "run_shapes", 2000),
    "text-sort" => make_write_program("run_text_sort", 200),
    "text-dictionary" => make_write_program("run_text_dictionary", 200),
    "reference-loop" => make_write_program("run_reference_loop", 20000))

