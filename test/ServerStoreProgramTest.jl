# The part of the tests of the server in Giulia about the store, the search for data that nothing uses, profiles, questions, faults and holders. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerStoreProgramTest")])
