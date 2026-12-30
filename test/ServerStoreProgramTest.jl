# The part of the tests of the server in Giulia about profiles, questions, the rows and the form of the store, the values of an answer, faults and holders.
# Its server searches for free memory as the one of an agent, because some of these tests measure memory. `ServerProgramTest.jl` checks the program of all parts.

load_helpers("PreparedStore")

test_programs_after_server([choose_server_part("ServerStoreProgramTest")])
