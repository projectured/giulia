# A store that has the server with its machine code. A new store checks and compiles the whole server, which costs more than the tests of one file. So a file whose programs hold the
# server or the compiler starts with a copy of this store.

using Giulia: compute_key, compute_runtime_version, with_folder_lock

load_helpers("TestPrograms")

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

# The socket and the lock belong to the server that made the store.
copy_store(from, to) = foreach(name -> cp(joinpath(from, name), joinpath(mkpath(to), name)), filter(name -> !(name in ("socket", "lock")), readdir(from)))

"Make the prepared store in place of an older one. The key comes last, so a store without a key is not complete. `problems` says what is wrong with the program of the server."
function make_prepared_store(key)
    foreach(name -> rm(joinpath(STORE_FOLDER, name); recursive = true), filter(!=("lock"), readdir(STORE_FOLDER)))
    mktempdir() do folder
        problems = with_new_server(folder; search_each = string(first(SERVER_TEST_PROGRAMS).search_each)) do send
            [give_files(send, SERVER_BRANCH, list_files("server/groups")); give_files(send, "prepared-tests", list_prepared_tests(); base = SERVER_BRANCH)]
        end
        copy_store(folder, joinpath(STORE_FOLDER, "files"))
        write(joinpath(STORE_FOLDER, "problems"), join(problems, '\n'))
    end
    write(joinpath(STORE_FOLDER, "key"), key)
end

read_prepared(name) = (path = joinpath(STORE_FOLDER, name); isfile(path) ? read(path, String) : "")

"""
Call a function while the prepared store is there, and no other process makes or copies it. A store of another key is made again. With `is_checked`, a store with problems is too, because
a busy machine can also give a problem.
"""
with_prepared_store(action; is_checked = false) = with_folder_lock(STORE_FOLDER) do
    key = compute_store_key()
    read_prepared("key") == key && !(is_checked && read_prepared("problems") != "") || make_prepared_store(key)
    action()
end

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
