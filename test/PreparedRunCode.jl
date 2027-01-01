# The program of `RUN_CODE_PROGRAM` from a copy of the prepared store, whose compiler is checked and has its machine code. `RunCodeProgramTest` and `RunCodeBuildTest` make the program as a person does, with
# a merge of the branch `giulia-compiler`, and that start needs four times the instructions.

load_helpers("RunCodePrograms", "ProgramEditUse")

"The branch of the prepared store that gets the program."
const RUN_CODE_BRANCH = "prepared-tests"

"The same program for a branch that has the compiler with no prefix in its names."
const PREPARED_RUN_CODE_PROGRAM = replace(RUN_CODE_PROGRAM, "compiler_" => "", "COMPILER_LIBC" => "LIBC")

"Make the program and start it. `check` gets a function that sends a text to the program and gives its answer, and the folder of the store."
with_run_code_program(check) = mktempdir() do folder
    store, path = joinpath(folder, "store"), joinpath(folder, "run")
    build_from_prepared_store(store, path; branch = RUN_CODE_BRANCH, program = PREPARED_RUN_CODE_PROGRAM, start = "answer_texts()")
    run_code_program(ask -> check(ask, store), path)
end
