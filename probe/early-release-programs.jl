# The programs of the probe of the early release, which `early-release.jl` and `early-release-objects.jl` read.

using Giulia: CompilerInJulia
const COMPILE_TEXT = match(r"const COMPILE_TEXT = \"\"\"\n(.*?)\n    \"\"\""s, read(joinpath(@__DIR__, "..", "test", "SelfCompileTest.jl"), String))[1]
const MEASURE_FOLDER = joinpath(dirname(@__DIR__), "measure")
read_measure(name) = read(joinpath(MEASURE_FOLDER, "$name.gl"), String)
make_start(start, rounds) = "\nfunction run_probe(text::String)\n    $start([\"$rounds\"])\n    return \"\"\nend\n"
# The answer of the run process goes to the standard output, so the number of the program goes to the other one.
const ROUNDS_TEXT = replace(read_measure("Rounds"), "Int32(1), bytes" => "Int32(2), bytes")
make_measure(name, start, rounds) = () -> (ROUNDS_TEXT * "\n" * read_measure(name) * make_start(start, rounds), "run_probe", "")

function make_lean(source)
    old = "    return ask_tree(program, type).kind == NODE_ABSTRACT_TYPE\n"
    count(old, source) == 1 || error("the method `is_abstract_type` changed")
    return replace(source, old => "    text = ask(program, ASK_TREE, type)\n    return text != \"\" && get_byte(text, 1) == NODE_ABSTRACT_TYPE\n")
end

"For each program: its text, the function that starts it, and its argument."
const PROGRAMS = Dict(
    "compiler" => () -> (CompilerInJulia.SOURCE * "\n" * COMPILE_TEXT, "compile_text", CompilerInJulia.SOURCE),
    # The same work, but `is_abstract_type` reads only the kind of the tree, and not the tree.
    "lean" => () -> (make_lean(CompilerInJulia.SOURCE) * "\n" * COMPILE_TEXT, "compile_text", CompilerInJulia.SOURCE),
    # The same program for a small input, to look at single samples.
    "small" => () -> (make_lean(CompilerInJulia.SOURCE) * "\n" * COMPILE_TEXT, "compile_text", read(joinpath(CompilerInJulia.FOLDER, "Text.gl"), String)),
    "tree" => make_measure("BinaryTree", "run_binary_tree", 40),
    "sort" => make_measure("Quicksort", "run_quicksort", 40),
    "bodies" => make_measure("Bodies", "run_bodies", 500),
    "fannkuch" => make_measure("Fannkuch", "run_fannkuch", 100),
    "matrix" => make_measure("MatrixProduct", "run_matrix_product", 400),
    "array" => make_measure("GrownArray", "run_grown_array", 100),
    "text" => make_measure("TextWork", "run_text_work", 200),
    "shapes" => make_measure("Shapes", "run_shapes", 2000))

