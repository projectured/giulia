# A `collect`, or another action, at a chosen moment of a request.

using Giulia: run_query!

load_helpers("NewServerUse", "ServerUse")

# The numbers of the signals that stop a process and let it go on.
const STOP_SIGNAL, CONTINUE_SIGNAL = 19, 18

"Whether a process sleeps for a time, as SQLite does it between two tries to write. The keeper of a store does it too, and only the keeper watches a file."
function sleeps_for_write(process)
    contains(try read("/proc/$process/wchan", String) catch; "" end, "nanosleep") || return false
    return !any(name -> contains(try read("/proc/$process/fdinfo/$name", String) catch; "" end, "inotify"), try readdir("/proc/$process/fdinfo") catch; String[] end)
end

"""
Send a command, and call `action` after the request read the store and before it writes. The request waits for this test, which writes. Then it stands still until the
end of `action`. Return the text of its answer.
"""
function act_before_write(action, folder, arguments...; options...)
    server = only(process.id for process in list_process_tree(getpid()) if process.depth == 1 && endswith(rstrip(process.command), " start $folder"))
    find_sleeping() = filter(sleeps_for_write, [process.id for process in list_process_tree(server)])
    known = find_sleeping()
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    foreach(command -> run_query!(database, command), ("PRAGMA busy_timeout = 60000", "BEGIN IMMEDIATE"))
    answer = @async send_command(folder, arguments...; options...)
    writers = Int[]
    timedwait(() -> !isempty(append!(writers, setdiff(find_sleeping(), known))) || istaskdone(answer), 60.0; pollint = 0.005)
    isempty(writers) && error("the request did not wait for its write: $(istaskdone(answer) ? last(fetch(answer)) : "it has no answer")")
    writer = first(writers)
    ccall(:kill, Cint, (Cint, Cint), writer, STOP_SIGNAL)
    run_query!(database, "COMMIT"), Giulia.close_database!(database)
    try
        action()
    finally
        ccall(:kill, Cint, (Cint, Cint), writer, CONTINUE_SIGNAL)
    end
    return last(fetch(answer))
end

"The same with a `collect`, which deletes a program. `action` runs before the `collect`."
function collect_before_write(folder, arguments...; action = () -> nothing, options...)
    return act_before_write(folder, arguments...; options...) do
        action()
        code, answer = send_command(folder, "collect")
        @test code == 0 && !contains(answer, "{\"deleted\": {\"programs\": 0,")
    end
end
