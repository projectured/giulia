# The part of the tests of the server in Giulia about what an answer to an edit says, declarations, facts, levels, the uses of fields and computed constants. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerEditProgramTest")])
