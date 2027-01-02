# A store whose program took the compiler from the branch `giulia-compiler`, before its build. `RunCodeProgramTest` makes the same merge and checks it, so the limit of this file holds for the merge, and the store
# has no limit of its own. `RunCodeBuildTest` and `NewValueTest` start with a copy.

load_helpers("CompilerMerge", "KeptStore")

const MERGE_FOLDER = joinpath(dirname(@__DIR__), "build", "merge-store")

"""
What makes the store: the run process, LLVM, the processor, the settings of the compiler, the server in the folder `server_folder`, the files beside it that the merge reads, and the program. The
server makes the branch `giulia-compiler` from the files that `parser/groups` and `parser/compiler-groups` name.
"""
function compute_merge_key(server_folder = dirname(get_server_program()))
    read_file(name) = read(joinpath(server_folder, name), String)
    lists = ["parser/groups", "parser/compiler-groups"]
    names = unique(filter(!isempty, reduce(vcat, split(read_file(name), '\n') for name in lists)))
    return compute_key(join([compute_runtime_version(); get(ENV, "GIULIA_SETTINGS", ""); read_file("seed/source"); lists; names; read_file.(lists); read_file.(names); MERGE_PROGRAM; MERGE_COMMAND...], '\n'))
end

"Fill an empty store with the program and the compiler. Return the answer of the merge when it has an error."
fill_merge_store(folder) = with_new_server(folder; search_each = get_search_of_large_server()) do send
    _, merged = merge_compiler(send)
    return has_good_merge(merged) ? String[] : [last(merged)]
end

"Call a function while the store with the merge is there, as `with_kept_store`."
with_merge_store(action; is_checked = false) = with_kept_store(action, fill_merge_store, MERGE_FOLDER, compute_merge_key; is_checked)
