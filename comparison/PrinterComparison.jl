# The printer writes a definition as a text. The reader makes the same tree and the same notes of this text, the printer then writes the same bytes, and the parser of
# Julia reads the same program.

include_comparison("ReaderComparison")
include_comparison("LanguageComparison")
load_test_definitions("LanguageText", "DESCRIPTION_FUNCTIONS", "LANGUAGE_PROGRAM")
load_test_definitions("LanguageComparison", "describe_reading", "read_text", "BREAK_TOKENS", "split_kinds", "find_wrong_lines", "find_comment_words", "find_printer_fault",
                      "compare_printed", "LAYOUT_PIECES", "change_layout", "compare_random_prints")

"The printed texts of the compiler, of the programs of the language, and of each piece at each place."
function compare_chosen_prints()
    texts = [CLOSURE_PROGRAM, TUPLE_PROGRAM, NAMED_TUPLE_PROGRAM, TYPE_PARAMETER_PROGRAM, JOINED_TEXT_PROGRAM, TASK_PROGRAM, MAINTAINED_PROGRAM, LANGUAGE_PROGRAM]
    append!(texts, read(joinpath(ROOT_FOLDER, file), String) for file in list_compiler_files())
    @test compare_printed(texts) == (; accepted = length(texts), different = 0)
    (; accepted, different) = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test different == 0
    @test accepted > 1000
end
