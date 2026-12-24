# Random programs of the whole language: Giulia and stock Julia give the same results, and what the compiler says about each method holds in the run of stock Julia.

module CompilerInJulia
const FOLDER = joinpath(dirname(@__DIR__), "compiler")
end

include("ProgramRun.jl")
load_test_definitions("StockJulia")
foreach(load_test_definitions, ("RandomOperation", "RandomProgram", "RandomTypeParameter", "RandomLanguageProgram"))
load_test_definitions("LanguageText", "TEXT_FUNCTIONS")
load_test_definitions("LanguageRun", "find_thrown_types", "can_throw", "run_in_julia", "describe_wrong_index", "NUMBER_MESSAGES", "describe_in_julia", "define_struct_prints",
                      "define_in_julia", "sort_unions", "is_same", "JULIA_PROGRAMS", "find_differences", "has_reached_limit")
load_test_definitions("KeptObjects"; except = ("describe_body_slot", "read_definition", "is_open_result"))
load_test_definitions("LanguageComparison", "TEXT_MODULE", "CHECKED_TEXT_MODULE", "compare_language_programs", "is_no_winner", "is_missing_operation", "list_exact_types",
                      "compare_selections", "find_julia_selection", "write_julia_signature", "write_slot_type", "normalize_signature")
