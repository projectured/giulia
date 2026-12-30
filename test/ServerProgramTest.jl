# The tests of the server in Giulia: the program of the server and these tests are a program in a branch of its own, and so are the tests of programs that run.

load_helpers("PreparedStore")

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

check_branch(SERVER_BRANCH, read_server_problems())

@testset "each thing that makes the prepared store changes its key" begin
    key = compute_store_key()
    @test key == compute_store_key() && key == read_prepared("key")
    @test key != withenv(compute_store_key, "GIULIA_SETTINGS" => "copy limit=1")
    @test last(list_prepared_tests()) == "test/WholeServerTest.gl"
end

# The branches start with the server, so they get only the other files.
test_programs_after_server([(; program..., files = filter(startswith("test/"), program.files)) for program in SERVER_TEST_PROGRAMS])
