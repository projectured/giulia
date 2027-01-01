# A store that has the server with its machine code. A new store checks and compiles the whole server, which costs more than the tests of one file. So a file whose programs hold the
# server or the compiler starts with a copy of this store.

load_helpers("KeptStore", "TestPrograms")

const STORE_FOLDER = joinpath(dirname(@__DIR__), "build", "store")

"The branch of the prepared store that has the server. The programs of tests start with it, because in two branches that start empty, equal functions have other numbers and other code."
const SERVER_BRANCH = "server"

"The files with tests that the prepared store gets behind the server: the helpers and the first file with tests, whose run makes the machine code of the server."
function list_prepared_tests()
    names = filter(startswith("test/"), first(SERVER_TEST_PROGRAMS).files)
    return names[1:findfirst(endswith("Test.gl"), names)]
end

"""
What makes the prepared store: its files with their names, the run process, LLVM, the processor, the settings of the compiler, and the server in the folder `server_folder`. Two builds of
the same files can give their functions other numbers, and then each server is another compiler for a store.
"""
function compute_store_key(server_folder = dirname(get_server_program()))
    names = [list_files("server/groups"); list_prepared_tests()]
    server_source = read(joinpath(server_folder, "seed", "source"), String)
    return compute_key(join([compute_runtime_version(); get(ENV, "GIULIA_SETTINGS", ""); server_source; names; read_project_file.(names)], '\n'))
end

"Fill an empty store with the server and the first file with tests. Return what is wrong with the program of the server."
fill_server_store(folder) = with_new_server(folder; search_each = string(first(SERVER_TEST_PROGRAMS).search_each)) do send
    [give_files(send, SERVER_BRANCH, list_files("server/groups")); give_files(send, "prepared-tests", list_prepared_tests(); base = SERVER_BRANCH)]
end

read_prepared(name) = read_kept(STORE_FOLDER, name)

"Call a function while the prepared store is there, as `with_kept_store`."
with_prepared_store(action; is_checked = false) = with_kept_store(action, fill_server_store, STORE_FOLDER, compute_store_key; is_checked)

"What is wrong with the program of the server, as texts."
read_server_problems() = with_prepared_store(() -> filter(!isempty, split(read_prepared("problems"), '\n')))

"""
The problems of some programs of tests in a copy of the prepared store. Each branch starts with the server. The files of a program without the server take its place in one edit, and the
functions that both have keep their machine code. Without a `search_each`, the server has no setting that checks its memory.
"""
find_problems_after_server(programs) = mktempdir() do folder
    with_prepared_store(() -> copy_store(joinpath(STORE_FOLDER, "files"), folder))
    search_each = first(programs).search_each
    settings = search_each === nothing ? [name => nothing for name in ("GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY")] : ["GIULIA_SEARCH_EACH" => string(search_each)]
    withenv(settings...) do
        with_new_server(folder) do send
            [find_branch_problems(send, program; base = SERVER_BRANCH) for program in programs]
        end
    end
end

"Check that each test of some programs passes in a copy of the prepared store."
test_programs_after_server(programs) = foreach((program, problems) -> check_branch(program.branch, problems), programs, find_problems_after_server(programs))
