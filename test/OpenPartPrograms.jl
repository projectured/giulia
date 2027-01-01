# The library and the comparison with stock Julia for `OpenPartTest` and `OpenPartTypeTest`.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

# The library for Giulia. Stock Julia has its own functions.
const PART_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n")

"The calls whose result is not that of stock Julia."
function find_part_differences(program, calls; copy_limit = Compiler.COPY_LIMIT)
    text, runs = make_call_program(program, ["string($call)" for call in calls])
    @test find_errors(ask_about(PART_LIBRARY * text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; known_text = PART_LIBRARY, copy_limit)]
end
