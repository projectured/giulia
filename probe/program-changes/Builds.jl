# The steps of the scripts that build versions of the small program.

"Run a command of the server, and print its time, and its answer when it has errors. A command that failed gives an empty text."
function show_step(name, action)
    time = @elapsed code, answer = action()
    println(name, ": exit code ", code, ", ", round(time; digits = 1), " s")
    errors = findfirst("\"errors\": [", answer)
    (code != 0 || errors !== nothing && !contains(answer, "\"errors\": []")) && println(first(errors === nothing ? answer : answer[first(errors):end], 1500))
    flush(stdout)
    return code == 0 ? answer : ""
end

"Make a branch with an edit of another one, and its executable. The file `programs` gets the name and the number of the program."
function build_version(send, file, name, base, edit)
    show_step("branch $name", () -> send("branch", name, base)) == "" && error("the last step failed")
    text = replace(edit, r"# delete .*\n" => "")
    isempty(text) || show_step("set $name", () -> send("set", name; input = text, limit = 280)) == "" && error("the last step failed")
    for found in eachmatch(r"# delete (.*)\n", edit)
        show_step("delete $(found[1])", () -> send("delete", name, found[1])) == "" && error("the last step failed")
    end
    answer = show_step("build $name", () -> send("build", name, "run_probe()", joinpath(FOLDER, name); limit = 280))
    isempty(answer) && error("the last step failed")
    println(file, name, " ", match(r"\"program\": (\d+)", answer)[1])
    flush(file)
end

# A copy of the library in a repository with one commit: `load` brings each commit of the history, and the probe needs only the last one.
function copy_library(folder)
    copy = joinpath(folder, "library")
    rm(copy; recursive = true, force = true)
    cp(joinpath(dirname(dirname(@__DIR__)), "library"), copy)
    run(`git -C $copy init --quiet`)
    run(`git -C $copy add .`)
    run(`git -C $copy -c user.name=probe -c user.email=probe commit --quiet -m library`)
    return copy
end
