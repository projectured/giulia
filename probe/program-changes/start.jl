# Makes the store of the probe with an executable for each version of the small program. The folder gets the file `programs`, with the name and the number of the program of each version.
#
#   julia --project probe/program-changes/start.jl <folder> [--new]
include(joinpath(dirname(dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))
include("versions.jl")

function show_step(name, action; shows_all = false)
    time = @elapsed code, answer = action()
    println(name, ": exit code ", code, ", ", round(time; digits = 1), " s")
    (code != 0 || shows_all || !contains(answer, "\"errors\": []") && contains(answer, "\"errors\"")) && println(first(something(findfirst("\"errors\": [", answer), 1:0) == 1:0 ? answer : answer[findfirst("\"errors\": [", answer)[1]:end], 1500))
    flush(stdout)
    return code == 0 ? answer : ""
end

# A copy of the library in a repository with one commit: `load` brings each commit of the history, and the probe needs only the last one.
function copy_library()
    copy = joinpath(FOLDER, "library")
    rm(copy; recursive = true, force = true)
    cp(joinpath(dirname(dirname(@__DIR__)), "library"), copy)
    run(`git -C $copy init --quiet`)
    run(`git -C $copy add .`)
    run(`git -C $copy -c user.name=probe -c user.email=probe commit --quiet -m library`)
    return copy
end

const FOLDER = ARGS[1]
const STORE = joinpath(FOLDER, "store")
"--new" in ARGS && rm(STORE; recursive = true, force = true)
mkpath(STORE)
time = @elapsed get_server_program()
println("the build of the server: ", round(time; digits = 1), " s")
flush(stdout)
with_new_server(STORE) do send
    program = read(joinpath(@__DIR__, "program.gl"), String)
    branches = last(send("branches"))
    versions = [[(name, "main", edit) for (name, edit) in [VERSIONS; REFUSED_VERSIONS]]; [(version.name, version.base, version.edit) for version in RANDOM_VERSIONS[2:end]]]
    for name in first.(versions)
        contains(branches, "\"$name\"") && show_step("delete $name", () -> send("delete-branch", name))
    end
    contains(branches, "\"giulia-compiler\"") && show_step("merge", () -> send("merge", "giulia-compiler", "main", "--known", "--with-used"; limit = 120))
    show_step("set", () -> send("set", "main"; input = program, limit = 120))
    if !contains(branches, "\"library\"")
        show_step("load the library", () -> send("load", copy_library(), "library"; limit = 120)) == "" && error("the last step failed")
        show_step("merge the library", () -> send("merge", "library", "main"; limit = 120)) == "" && error("the last step failed")
    end
    show_step("merge", () -> send("merge", "giulia-compiler", "main", "--only", "compiler_change_program!", "compiler_open_program_changer", "run_code", "showerror", "--with-used"; limit = 120)) == "" && error("the last step failed")
    open(joinpath(FOLDER, "programs"), "w") do file
        for (name, base, edit) in versions
            show_step("branch $name", () -> send("branch", name, base)) == "" && error("the last step failed")
            isempty(edit) || show_step("set $name", () -> send("set", name; input = edit, limit = 120)) == "" && error("the last step failed")
            answer = show_step("build $name", () -> send("build", name, "run_probe()", joinpath(FOLDER, name); limit = 280))
            isempty(answer) && error("the last step failed")
            println(file, name, " ", match(r"\"program\": (\d+)", answer)[1])
            flush(file)
        end
    end
end
