# Fault 95. The log of the store, `store.sqlite-wal`, has no limit while requests come one after the other. The keeper brings the log into the database each 10 s with
# `PRAGMA wal_checkpoint(PASSIVE)`. SQLite starts the log again only when the next write finds that the database has each frame of the log. While a client sends one edit
# after the other, there is always a newer frame, so the log only grows: 12 MB in each second with small edits, 34 MB in each second with a new branch for each program, and
# 9.8 GB in 5 minutes. With a pause of 0.3 s between the edits, the log starts again after each write of the keeper. A comment in server/Store.gl says that the log gets
# smaller again when it is larger than 16 MB. The test fails until the repair. On a busy computer the edits have pauses, and the test can be green without the repair:
#
#   julia --project test/runtests.jl test/adversarial/LogOfBusyStore.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

"SQLite writes two new random numbers into the head of the log each time when it starts the log again. The log can also be empty, when the keeper makes it short."
read_log_start(folder) = open(file -> last(read(file, 24), 8), joinpath(folder, "store.sqlite-wal"))

@testset "the log of the store starts again while a client sends edits without a pause" begin
    # The log can grow to some gigabytes, so the folder is on the disk: `/tmp` can be a file system in memory.
    mktempdir("/var/tmp") do folder
        with_new_server(folder) do send
            make_step(number, value) = "function step$number(n::Int)::Int\n    return n + $value\nend\n"
            code, _ = send("set", "main"; input = join((make_step(number, number) for number in 1:20), "\n"))
            @test code == 0
            start = read_log_start(folder)
            first_size = filesize(joinpath(folder, "store.sqlite-wal"))
            last_time = time() + 45
            count = 0
            while time() < last_time && read_log_start(folder) == start
                count += 1
                code, _ = send("set", "main"; input = make_step(count % 20 + 1, count))
                @test code == 0
            end
            # The keeper wrote the log at least three times in 45 s.
            @test read_log_start(folder) != start
            println("$count edits, $(first_size ÷ 1000000) MB of log at the start and $(filesize(joinpath(folder, "store.sqlite-wal")) ÷ 1000000) MB at the end")
        end
    end
end
