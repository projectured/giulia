# Chooses the works that a run must do. A work is one test file, or one kind of the comparisons with all its seeds. It does not run again when it was green for the same files:
#
#   julia .github/choose-works.jl <folder of results> <file for the works> [test-files] <kind>...
#
# `test-files` stands for all test files. Each work has a key, the hash of all files that it uses (`find_used_files`). A green result holds for its work and its key, in each run of this
# repository. The folder has the results of the last runs, a file `<run>.tsv` for each one, with such lines: the work, the key, the run that did it, and its seconds.
#
# The command writes the works into the file, in lines of the same form. A work that must run has no run and no seconds there. The output has one line with the works that must run, for
# `share-work.jl`.

using SHA: sha256

# These files belong to each work, because a change of Giulia or of the machine can change each result. The folders of this list do not: a work uses a file there only when it names it.
const FOLDERS_OF_SOME_WORKS = ["test/", "comparison/", "documentation/", "plan/", ".github/"]
const FILES_OF_EACH_RUN = [".github/workflows/tests.yml", ".github/install-libraries.sh"]
# These files name all works, and the helper files that they prepare for the works that load them. So only a name with its ending, such as `Workers.jl`, is a file that they use.
const LISTS_OF_WORKS = ["test/TestFiles.jl", "test/run-comparisons.jl", "test/runtests.jl"]

"The text of each file of the repository."
read_files(root) = Dict(path => read(joinpath(root, path), String) for path in readlines(`git -C $root ls-files`) if isfile(joinpath(root, path)))

is_document(path) = startswith(path, r"documentation/|plan/|[^/]*\.md$|test/.*\.md$")

"Whether a file can change the results of some works only, and not of all."
is_of_some_works(path) = (any(folder -> startswith(path, folder), FOLDERS_OF_SOME_WORKS) || is_document(path)) && !(path in FILES_OF_EACH_RUN)

"The work of each test file, by the name that `runtests.jl` takes, and its file."
list_test_files(files) = Dict(chopsuffix(chopprefix(path, "test/"), ".jl") => path for path in keys(files) if occursin(r"^test/(\w+Test|adversarial/\w+)\.jl$", path))

"The helper file of each kind of `run-comparisons.jl`."
list_random_kinds(files) = Dict(found[1] => "test/$(found[2]).jl" for found in eachmatch(r"^    \"([a-z-]+)\" => \(; helper = \"(\w+)\""m, files["test/run-comparisons.jl"]))

"""
The files of the tests that a file names outside of its comments: as `StoreUse.jl`, in a file of Julia also as `"StoreUse"` for a file of Julia or of C, and as `test/groups` or `"test", "groups"`
for a file without an ending. A word that only looks like a name gives a file too much, and then a work runs that could stay.
"""
function find_named_files(path, text, places)
    text = replace(text, r"^ *#.*"m => "")
    names = endswith(path, ".jl") && !(path in LISTS_OF_WORKS) ? [found[1] for found in eachmatch(r"\"(\w+)\"", text)] : String[]
    words = [[found.match for found in eachmatch(r"[\w-]+\.[a-z]+\b", text)]; names .* ".jl"; names .* ".c"]
    append!(words, found[1] for found in eachmatch(r"\btest/([\w-]+)(?![\w.-])", replace(text, "\", \"" => '/')))
    # A file of `test` uses the folder `comparison` only when its text names it.
    folders = startswith(path, "test/") && !contains(text, r"comparison[\"/]") ? r"test/" : r"test/|comparison/"
    return unique!(filter!(startswith(folders), reduce(vcat, [get(places, word, String[]) for word in words]; init = String[])))
end

"For each file of the tests, the files that it names."
function find_all_named_files(files)
    paths = filter(path -> startswith(path, r"test/|comparison/") && !is_document(path), collect(keys(files)))
    places = Dict{String,Vector{String}}()
    foreach(path -> push!(get!(places, basename(path), String[]), path), paths)
    return Dict(path => find_named_files(path, files[path], places) for path in paths)
end

"The files that some files use: themselves, those that they name, and what these name."
function follow_names(starts, named_files)
    used = Set(starts)
    waiting = collect(starts)
    while !isempty(waiting)
        for path in named_files[pop!(waiting)]
            path in used || (push!(used, path); push!(waiting, path))
        end
    end
    return used
end

"""
The files that each work uses, without those that belong to all works. A comparison with stock Julia by commands uses the whole folder `comparison`. A work whose files name the folder
`documentation` or `.github` uses all files there. A file of the tests that no work uses belongs to each work, because some program of the tests can start it.
"""
function find_used_files(files)
    named_files = find_all_named_files(files)
    starts = Dict{String,Vector{String}}(name => [path, "test/runtests.jl"] for (name, path) in list_test_files(files))
    merge!(starts, Dict(kind => [path, "test/run-comparisons.jl"] for (kind, path) in list_random_kinds(files)))
    command_files = filter(startswith("comparison/"), collect(keys(files)))
    merge!(starts, Dict(found[1] => command_files for found in eachmatch(r"^    ([a-z]+) = \(; file"m, files["comparison/compare.jl"])))
    used = Dict(work => follow_names(paths, named_files) for (work, paths) in starts)
    others = setdiff(keys(named_files), values(used)...)
    for paths in values(used)
        names(folder) = any(path -> contains(files[path], "\"$folder"), paths)
        names_documents, names_github = names("documentation"), names(".github")
        union!(paths, others, filter(path -> names_documents && is_document(path) || names_github && startswith(path, ".github/"), keys(files)))
    end
    return used
end

"The key of each work: the hash of the names and the texts of its files."
function compute_keys(files)
    hashes = Dict(path => bytes2hex(sha256(text)) for (path, text) in files)
    describe(paths) = join("$path $(hashes[path])\n" for path in sort!(collect(paths)))
    of_all = describe(filter(!is_of_some_works, keys(files)))
    return Dict(work => bytes2hex(sha256(of_all * describe(filter(is_of_some_works, paths)))) for (work, paths) in find_used_files(files))
end

"The lines of the results in the files of a folder. A file without such lines, for example because GitHub gave no answer, gives none."
function read_results(folder)
    paths = isdir(folder) ? filter(endswith(".tsv"), readdir(folder; join = true)) : String[]
    return [(; work = words[1], key = words[2], run = words[3], seconds = parse(Float64, words[4])) for path in paths for words in split.(eachline(path), '\t') if length(words) == 4]
end

"The works that some kinds stand for, each one with its key and with its green result of an earlier run, or `nothing`."
function choose_works(kinds, files, results)
    green = Dict((result.work, result.key) => result for result in results)
    all_keys = compute_keys(files)
    works = reduce(vcat, [kind == "test-files" ? sort!(collect(keys(list_test_files(files)))) : [kind] for kind in kinds]; init = String[])
    return [(; work, key = all_keys[work], result = get(green, (work, all_keys[work]), nothing)) for work in works]
end

if abspath(PROGRAM_FILE) == @__FILE__
    kinds, results = ARGS[3:end], read_results(ARGS[1])
    works = choose_works(kinds, read_files(dirname(@__DIR__)), results)
    write(ARGS[2], join("$work\t$key\t$(result === nothing ? "\t" : "$(result.run)\t$(result.seconds)")\n" for (; work, key, result) in works))
    waiting = [work for (; work, result) in works if result === nothing]
    println(join(waiting, ' '))
    old = filter(work -> work.result !== nothing, works)
    isempty(old) || println(stderr, length(old), " of ", length(works), " works do not run again, because they were green for the same files:\n")
    for run in unique(work.result.run for work in old)
        println(stderr, "- the run ", run, ": ", join([work for (; work, result) in old if result.run == run], ", "))
    end
end
