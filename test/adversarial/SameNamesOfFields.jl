# The answer of an edit does not say that a struct got two fields with one name. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/SameNamesOfFields.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "`same_names` has two fields of a struct with one name, after a rename and after a merge" begin
    program = """
        struct Point
            left::Int
            top::Int
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            foreach(name -> send("branch", name, "main"), ("alice", "bob", "carol"))
            # Two functions with one name are in the answer. The guide of the commands says it for each thing.
            code, answer = send("rename", "carol", "Point.left", "top")
            @test (code, contains(answer, "\"same_names\"")) == (0, true)
            @test first(send("rename", "alice", "Point.left", "place")) == 0
            @test first(send("rename", "bob", "Point.top", "place")) == 0
            code, answer = send("merge", "alice", "bob")
            @test (code, contains(answer, "\"same_names\"")) == (0, true)
        end
    end
end
