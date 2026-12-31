# The functions of the folder `library`: with random arguments, Giulia, stock Julia with the same code, and the functions of stock Julia give the same results. And random
# programs of the whole language call these functions too. Random bodies give them collections and texts of many types.

using Dates: Dates

include_comparison("LanguageComparison")
load_test_definitions("LibraryCalls", "read_groups", "CALL_LIBRARY", "write_runs")
load_test_definitions("MatrixPrograms", "MATRIX_LIBRARY")
foreach(load_test_definitions, ("DateComparison", "MatrixComparison", "LibraryComparison", "CollectionComparison"))

"The class, the width and the cases of each character."
compare_chosen_calls() = @test !compare_characters().is_different

"One round: random calls of each function, random programs, and random bodies with collections."
function compare_library_round(random, call_count, program_count, body_count)
    calls, collections = compare_library(random, call_count, program_count), compare_random_collections(random, body_count)
    return (; calls..., collections.bodies, different = calls.different + collections.different)
end
