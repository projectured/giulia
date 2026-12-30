# The part of the tests of the server in Giulia about `save` and `load`, many agents, the run of a program, `collect`, and the input and the output of a test.
# `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerSaveProgramTest")])
