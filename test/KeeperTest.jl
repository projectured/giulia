# The keeper, the process of the server that brings the log of SQLite into the database and keeps the log small.

using Giulia: run_query!

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

# The bytes of a log that is larger than the limit of the keeper, `LOG_LIMIT` in server/Keeper.gl.
const LARGE_LOG = 80_000_000

find_log_size(folder) = filesize(joinpath(folder, "store.sqlite-wal"))

"Make the log of a store large at once. Edits alone need about 10 s for it. Only the keeper brings the log into the database, so this connection must not do it."
function fill_log(folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        foreach(command -> run_query!(database, command), ("PRAGMA busy_timeout = 60000", "PRAGMA wal_autocheckpoint = 0", "CREATE TABLE IF NOT EXISTS large_values(bytes BLOB)",
                                                           "INSERT INTO large_values VALUES (zeroblob($LARGE_LOG))"))
    finally
        Giulia.close_database!(database)
    end
end

"Send edits without a pause until `is_done` or the end of the time. Return the answer of `is_done` and the count of the edits."
function edit_until(is_done, send, seconds)
    last_time = time() + seconds
    for count in 1:typemax(Int)
        code, answer = send("set", "main"; input = "function get_count()::Int\n    return $count\nend\n")
        code == 0 || error("the edit $count failed: $answer")
        is_done() && return true, count
        time() < last_time || return false, count
    end
end

# The two stores are on a disk. In a folder in memory, as `/tmp` can be, the log also gets small when the keeper has no limit, so the test would miss this fault.
@testset "the log of the store gets small while edits come without a pause" begin
    mktempdir("/var/tmp") do folder
        with_new_server(folder) do send
            for _ in 1:2
                fill_log(folder)
                is_small, _ = edit_until(() -> find_log_size(folder) < LARGE_LOG, send, 60)
                @test is_small
            end
        end
    end
end

@testset "a request that reads an old state stops no edit, and the log gets small after its end" begin
    mktempdir("/var/tmp") do folder
        with_new_server(folder) do send
            edit_until(() -> true, send, 60)
            # This connection reads the same state until its end, as a request does while its tests run.
            reader = Giulia.open_database(joinpath(folder, "store.sqlite"))
            count_changes() = only(only(run_query!(reader, "SELECT COUNT(*) FROM changes")))
            try
                run_query!(reader, "BEGIN")
                old_count = count_changes()
                fill_log(folder)
                # The keeper finds the large log in this time, and an edit that waits for the reader does not end.
                edits = @async edit_until(() -> false, send, 5)
                @test timedwait(() -> istaskdone(edits), 60) == :ok
                @test count_changes() == old_count
                @test find_log_size(folder) >= LARGE_LOG
                run_query!(reader, "COMMIT")
                is_finished, edit_count = fetch(edits)
                @test !is_finished && edit_count > 1
            finally
                Giulia.close_database!(reader)
            end
            fill_log(folder)
            is_small, _ = edit_until(() -> find_log_size(folder) < LARGE_LOG, send, 60)
            @test is_small
        end
    end
end
