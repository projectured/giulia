# The folder for the files of a process of the tests. A process that gets `SIGKILL` removes nothing, so another process must do it. `Workers.jl` and the comparisons
# in the folder `comparison` load this file.

# The files are on the disk, because `/tmp` can be in the memory. The name of a folder has the process that removes it: its namespace of processes, its
# number and its start time. The path is short, because the path of a socket has at most 107 bytes.
const PLACE_OF_FOLDERS = "/var/tmp"
const NAME_OF_FOLDER = r"^giulia-(\d+)-(\d+)-(\d+)-\w{6}$"

"A file of a process in `/proc`. The text is empty when the process ended before or during the read."
function read_process_file(process, name)
    try
        return read("/proc/$process/$name", String)
    catch exception
        exception isa Union{SystemError,Base.IOError} || rethrow()
        return ""
    end
end

"""
When a process started, in ticks of the clock of the system, or `nothing` when the process has ended. The system gives the number of a process that ended to
another one, and only the number and the start time together name one process.
"""
function read_start_time(process)
    status = read_process_file(process, "stat")
    isempty(status) && return nothing
    # The name of the program is in parentheses, and it can hold spaces. The start time is the 22nd field, and the third one follows the name.
    return parse(Int, split(status[findlast(')', status)+1:end])[20])
end

"The number of the namespace of processes of this process. A process sees only the processes of its own namespace, and a sandbox or a container can have another one."
get_process_namespace() = Int(stat("/proc/self/ns/pid").inode)

"""
Make a folder for the files of this process, or of a process that it starts. This process removes it, at the latest at its own end. When this process has no
chance to do so, the next call in any process of the same namespace does it.
"""
function make_process_folder()
    remove_left_folders()
    return mktempdir(PLACE_OF_FOLDERS; prefix = "giulia-$(get_process_namespace())-$(getpid())-$(read_start_time(getpid()))-")
end

"Remove the folders whose process has ended. A folder of another namespace stays, because this process can not see whether its process runs."
function remove_left_folders()
    for name in readdir(PLACE_OF_FOLDERS)
        found = match(NAME_OF_FOLDER, name)
        found === nothing && continue
        namespace, process, start_time = parse.(Int, found.captures)
        namespace == get_process_namespace() && read_start_time(process) != start_time && remove_folder(joinpath(PLACE_OF_FOLDERS, name))
    end
end

"Remove a folder, and return whether this was possible. It is not when a process still writes into the folder, or when the folder belongs to another user."
function remove_folder(folder)
    try
        # A test can leave a folder that nobody can write into.
        Base.Filesystem.prepare_for_deletion(folder)
        rm(folder; recursive = true, force = true)
        return true
    catch exception
        exception isa Base.IOError || rethrow()
        return false
    end
end
