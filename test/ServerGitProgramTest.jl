# The part of the tests of the server in Giulia about git, the rules of a branch, explanations, and programs that run. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerGitProgramTest")])
