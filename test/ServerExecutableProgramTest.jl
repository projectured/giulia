# The part of the tests of the server in Giulia about the errors of operations, the forms of a call, and executables. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerExecutableProgramTest")])
