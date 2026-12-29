# The part of the tests of the server in Giulia about instances, executables, and the operations of a program. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerInstanceProgramTest")])
