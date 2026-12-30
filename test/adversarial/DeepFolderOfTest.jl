# The process that deletes the files of a test never ends when the test made more folders inside each other than a process can open. It uses a full core, it ignores
# SIGTERM, and the real folder stays. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/DeepFolderOfTest.jl
#
# `delete_tree` of `runtime/TestFolder.c` keeps one open file for each level. At the limit, `openat` fails, so the innermost folders stay. Each level above then tries 100
# times to delete its folder, and each of these rounds starts the 100 rounds of the level below again.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the files of a test go away when it made 1,100 folders inside each other" begin
    # Each step puts the folder `top` into a new one, so no path is long.
    program = """
        function test_deep()
            call_system(:mkdir, "/tmp/giulia-test/top", 511)
            for step in 1:1100
                call_system(:mkdir, "/tmp/giulia-test/new", 511)
                call_system(:rename, "/tmp/giulia-test/top", "/tmp/giulia-test/new/a")
                call_system(:rename, "/tmp/giulia-test/new", "/tmp/giulia-test/top")
            end
            return call_system(:getmode, "/tmp/giulia-test/top/a/a") > 0
        end
        """
    # The usual limit of a process of systemd and of a login: 1,024 open files.
    run(`prlimit --nofile=1024 --pid $(getpid())`)
    mktempdir() do folder
        mktempdir() do place
            withenv("TMPDIR" => place) do
                with_new_server(folder) do send
                    code, _ = send("set", "main"; input = program)
                    @test code == 0
                    code, answer = send("test", "main", "--all")
                    @test (code, contains(answer, "\"passed\": 1")) == (0, true)
                    @test timedwait(() -> isempty(readdir(place)), 20) == :ok
                end
            end
            # The process has a session of its own, and only this signal ends it. Its command has the folder of the store.
            run(ignorestatus(`pkill -KILL -f $folder`))
            foreach(name -> run(`rm -rf $(joinpath(place, name))`), readdir(place))
        end
    end
end
