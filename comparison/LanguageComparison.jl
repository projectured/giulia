# Random programs of the whole language: Giulia and stock Julia give the same results, and what the compiler says about each method holds in the run of stock Julia.

module CompilerInJulia
const FOLDER = joinpath(dirname(@__DIR__), "compiler")
end

include("ProgramRun.jl")
load_test_definitions("StockJulia")
foreach(load_test_definitions, ("RandomOperation", "RandomProgram", "RandomTypeParameter", "RandomOpenTuple", "RandomLanguageProgram"))
load_test_definitions("LanguageText", "TEXT_FUNCTIONS", "read_library_group")
load_test_definitions("LanguageRun", "find_thrown_types", "can_throw", "run_in_julia", "describe_wrong_index", "NUMBER_MESSAGES", "describe_in_julia", "define_struct_prints",
                      "define_in_julia", "sort_unions", "is_same", "has_reached_limit")
load_test_definitions("ExecutableComparison", "find_file_reason")
load_test_definitions("KeptObjects"; except = ("describe_body_slot", "read_definition", "list_result_objects"))
load_test_definitions("CallDepths")
load_test_definitions("LanguageComparison", "TEXT_MODULE", "CHECKED_TEXT_MODULE", "compare_language_programs", "is_no_winner", "is_missing_operation", "list_exact_types",
                      "compare_selections", "find_julia_selection", "write_julia_signature", "write_slot_type", "normalize_signature")

"""
Run in stock Julia the tests that the language has in its own programs, so that each value that they expect is the one of stock Julia. A full stack has another
rule there, so the test of its case is left out. Two programs name a restriction or declare a fact, which stock Julia leaves out.
"""
function compare_chosen_programs()
    text = join((read(joinpath(ROOT_FOLDER, file), String) for file in eachline(joinpath(ROOT_FOLDER, "test", "language-groups"))), '\n')
    program = define_in_julia(text)
    names = [String(found[1]) for found in eachmatch(r"^function (test_\w+)\(\)"m, text)]
    @test length(names) > 200
    for name in setdiff(names, ["test_language_fail_deep_calls"])
        @test (name, Base.invokelatest(() -> getglobal(program, Symbol(name))())) == (name, true)
    end
    load_test_definitions("LanguageTest", "stock Julia runs a program without its restrictions", "stock Julia runs a method without its `declares`")
end
