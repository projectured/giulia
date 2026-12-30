# The part of the tests of the server in Giulia about own comparisons, explanations, the end of a request, git and the rules of a branch. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerGitProgramTest")])
