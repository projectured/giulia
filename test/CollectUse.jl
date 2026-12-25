# A `collect`, or another action, at a chosen moment of a request.

using Giulia: run_query!

load_helpers("NewServerUse", "ServerUse")

# The numbers of the signals that stop a process and let it go on.
const STOP_SIGNAL, CONTINUE_SIGNAL = 19, 18

has_open_store(process) = any(name -> endswith(try readlink("/proc/$(process.id)/fd/$name") catch; "" end, "store.sqlite"), try readdir("/proc/$(process.id)/fd") catch; String[] end)

"""
Send a command, and call `action` after the request read the store and before it writes. The request waits for this test, which writes. Then it stands still until the
end of `action`. Return the text of its answer.
"""
function act_before_write(action, folder, arguments...; options...)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    foreach(command -> run_query!(database, command), ("PRAGMA busy_timeout = 60000", "BEGIN IMMEDIATE"))
    answer = @async send_command(folder, arguments...; options...)
    sleep(0.3)
    # The server and a request that waits for its copy have the store open too, and they are older.
    server = only(process.id for process in list_process_tree(getpid()) if process.depth == 1 && endswith(rstrip(process.command), " start $folder"))
    writer = last(filter(has_open_store, list_process_tree(server))).id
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
