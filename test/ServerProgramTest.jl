# The tests of the server in Giulia: the program of the server and these tests are a program in a branch of its own, and so are the tests of programs that run.

load_helpers("TestPrograms")

@testset "each program has the files of the server" begin
    for (; files) in SERVER_TEST_PROGRAMS
        @test filter(!startswith("test/"), files) == list_files("server/groups")
    end
end

test_server_programs()
