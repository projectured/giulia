# The part of the tests of the server in Giulia about what an answer to an edit says, the results that stay, the facts, the levels and the uses of fields. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerEditProgramTest")])
