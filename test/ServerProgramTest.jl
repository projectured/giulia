# The tests of the server in Giulia: the program of the server and these tests are a program in a branch of its own, and so are the tests of programs that run. This file runs the first
# part of the tests of the server, and `SERVER_TEST_PARTS` names the files with the other parts.

load_helpers("PreparedStore")

@testset "each program has the files of the server" begin
    for (; files) in SERVER_TEST_PROGRAMS
        @test filter(!startswith("test/"), files) == list_files("server/groups")
    end
    # New code in an executable has the compiler with its store. Without a file of the server, only a program with new code stops, with the name of a function that it lacks.
    @test filter(in(list_files("server/groups")), list_files("parser/compiler-groups")) == list_files("server/groups")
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
    mktempdir() do folder
        write(joinpath(mkdir(joinpath(folder, "seed")), "source"), "a server with other numbers\n")
        @test key != compute_store_key(folder)
    end
    @test last(list_prepared_tests()) == "test/WholeServerTest.gl"
end

@testset "each file with tests of the server is in one part" begin
    files = filter(startswith("test/"), first(SERVER_TEST_PROGRAMS).files)
    parts = [choose_server_part(name) for (name, _) in SERVER_TEST_PARTS]
    @test reduce(vcat, setdiff(part.files, part.helpers) for part in parts) == files
end

# The branches start with the server, so they get only the other files.
run_tests = last(SERVER_TEST_PROGRAMS)
test_programs_after_server([choose_server_part("ServerProgramTest"), (; run_tests..., files = filter(startswith("test/"), run_tests.files))])
