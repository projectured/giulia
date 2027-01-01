# Builds the program with the checks of `StructChangeChecks.gl`, and runs it. A program changes itself only as an executable with the compiler, so `giulia test` can not run these checks.

load_helpers("ProgramEditUse")

@testset "structs and calls of the file, in a program that changes itself" begin
    checks = read_project_file("test/StructChangeChecks.gl")
    forms = replace(match(r"const FORMS_TEXT = \"\"\"\n(.*?)\"\"\""s, checks)[1], "%" => "", r"^    "m => "")
    program = join("# group $name\n\n$(read_project_file(name))\n" for name in ["test/ChangingProgram.gl", "test/ChangeChecks.gl", "test/StructChangeChecks.gl"]) * "\n" * forms
    outcomes = mktempdir() do folder
        path = joinpath(folder, "changes")
        build_from_prepared_store(joinpath(folder, "store"), path; branch = "prepared-tests", program, start = "run_struct_checks()")
        # As the other programs with the whole server, it searches for free memory seldom, because the compiler makes many values.
        readlines(addenv(`$path`, "GIULIA_SEARCH_EACH" => "1000000"))
    end
    @test filter(!endswith(" passed"), outcomes) == String[]
    # A check without an outcome is not in the list `STRUCT_CHECKS`.
    @test sort(outcomes) == sort(["$(found[1]) passed" for found in eachmatch(r"^function (check_\w+)\(\)"m, checks)])
end
