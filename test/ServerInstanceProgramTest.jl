# The part of the tests of the server in Giulia about instances, the file of a build, the names that an answer shows, and own operations. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerInstanceProgramTest")])
