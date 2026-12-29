# The tests of the server in Giulia: the program of the server and these tests are a program in a branch of its own, and so are the tests of programs that run.

load_helpers("TestPrograms")

@testset "each program has the files of the server" begin
    for (; files) in SERVER_TEST_PROGRAMS
        @test filter(!startswith("test/"), files) == list_files("server/groups")
    end
end

"The start of each definition in a file: the kind and the name, and for a method also its arguments."
list_definitions(name) = [found.match for found in eachmatch(r"^(?:(?:const|struct|mutable struct|abstract type) \w+|function [^)]*\))"m, read_project_file(name))]

# A test file that defines a name of the server changes the server without an error, because the last text of a definition counts.
@testset "no two files of a program have one definition" begin
    for (; files) in SERVER_TEST_PROGRAMS
        known = Set{String}()
        is_repeated(definition) = definition in known || (push!(known, definition); false)
        @test filter(is_repeated, reduce(vcat, list_definitions.(files))) == []
    end
end

test_server_programs()
