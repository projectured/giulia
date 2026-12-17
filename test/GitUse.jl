# A git repository for a test, and the stores that share their programs through it.

load_helpers("LoadComparison", "NamedProgram", "ServerUse")

# The commits of a test have the same time and the same name in each run, so they have the same numbers.
const GIT_SETTINGS = ["GIT_AUTHOR_NAME" => "agent", "GIT_AUTHOR_EMAIL" => "agent", "GIT_COMMITTER_NAME" => "agent", "GIT_COMMITTER_EMAIL" => "agent",
                      "GIT_AUTHOR_DATE" => "2026-01-01T00:00:00Z", "GIT_COMMITTER_DATE" => "2026-01-01T00:00:00Z", "GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_SYSTEM" => "/dev/null"]

"Run git in a folder, and return what it prints. `is_refused` says that git must refuse the command."
function git(folder, arguments...; is_refused = false)
    output = IOBuffer()
    process = run(pipeline(addenv(ignorestatus(`git -C $folder $(collect(String, arguments))`), GIT_SETTINGS...); stdout = output, stderr = output))
    text = String(take!(output))
    success(process) != is_refused || error("git $(join(arguments, ' ')): $text")
    return String(chomp(text))
end

"The answer of a load that found no fault."
make_load_answer(program, commits; branch = "main") = """{"branch": "$branch", "program": $program, "commits": $commits, "errors": [], "blocked_count": 0}\n"""

"Commit all files of a folder, and return the number of the commit."
function commit_folder(folder, message = "edit")
    git(folder, "add", "-A")
    git(folder, "commit", "-q", "--allow-empty", "-m", message)
    return git(folder, "rev-parse", "HEAD")
end

"""
Call a function with the folder of a new git repository, with a function that sends a command to a server and returns its answer, and with some
servers. Each server has a store of its own.
"""
function with_stores(action, count)
    ask(server, arguments...; input = "") = (answer = ask_server(server, arguments...; input); answer.is_good || error(answer.text); answer.text)
    add_server(servers, seed) = length(servers) == count ? mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        action(folder, ask, servers)
    end : with_server(server -> add_server([servers; server], seed + 1); draw_seed = make_seed_source(seed))
    return add_server([], 1)
end

"Whether the branches of two servers have the same program: the same things, and the same files."
function is_same_program(server, other, branch = "main", other_branch = "main")
    programs = [get_checked_program(server.store, branch), get_checked_program(other.store, other_branch)]
    return allequal(get_program_parts(checked.program) for checked in programs) && allequal(map(Giulia.get_files, programs))
end

"Write the file `hash` of a folder again, after a test changed a file in it."
function write_hash(folder)
    files = Giulia.read_folder(folder)
    delete!(files, Giulia.HASH_FILE)
    write(joinpath(folder, Giulia.HASH_FILE), Giulia.compute_files_hash(files) * "\n")
end

"The files of the program of a server, or of a folder, without the file `hash`."
read_program_files(server::Giulia.Server) = Giulia.get_files(get_checked_program(server.store, "main"))
read_program_files(folder::String) = filter(((name, _),) -> name != Giulia.HASH_FILE, Giulia.read_folder(folder))
