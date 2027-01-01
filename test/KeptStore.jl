# A store that one process makes before the test files, and that stays for the next run while its key is the same. A file that uses it starts with a copy. `PreparedStore` has the store with the server, and
# `PreparedMerge` the one with the compiler in a program.

using Giulia: compute_key, compute_runtime_version, with_folder_lock

read_kept(folder, name) = (path = joinpath(folder, name); isfile(path) ? read(path, String) : "")

# The socket and the lock belong to the server that made the store.
copy_store(from, to) = foreach(name -> cp(joinpath(from, name), joinpath(mkpath(to), name)), filter(name -> !(name in ("socket", "lock")), readdir(from)))

"Make the store of a folder in place of an older one. `fill_store` makes it in an empty folder and returns its problems. The key comes last, so a store without a key is not complete."
function make_kept_store(fill_store, folder, key)
    foreach(name -> rm(joinpath(folder, name); recursive = true), filter(!=("lock"), readdir(folder)))
    mktempdir() do new_folder
        problems = fill_store(new_folder)
        copy_store(new_folder, joinpath(folder, "files"))
        write(joinpath(folder, "problems"), join(problems, '\n'))
    end
    write(joinpath(folder, "key"), key)
end

"""
Call a function while the store of a folder is there, and no other process makes or copies it. A store of another key is made again. With `is_checked`, a store with problems is too, because
a busy machine can also give a problem.
"""
with_kept_store(action, fill_store, folder, find_key; is_checked = false) = with_folder_lock(folder) do
    key = find_key()
    read_kept(folder, "key") == key && !(is_checked && read_kept(folder, "problems") != "") || make_kept_store(fill_store, folder, key)
    action()
end
