# The functions of the folder `library`: with random arguments, Giulia, stock Julia with the same code, and the functions of stock Julia give the same results. And random
# programs of the whole language call these functions too.

using Dates: Dates

include_comparison("LanguageComparison")
load_test_definitions("LibraryCalls", "read_groups", "CALL_LIBRARY")
load_test_definitions("MatrixPrograms", "MATRIX_LIBRARY")
foreach(load_test_definitions, ("DateComparison", "MatrixComparison", "LibraryComparison"))

"The class, the width and the cases of each character."
compare_chosen_calls() = @test !compare_characters().is_different
