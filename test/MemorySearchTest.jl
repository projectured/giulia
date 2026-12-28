# The search for free memory in a process without a program.

load_helpers("StepProcess")

@testset "no old address in a frame of the search keeps a value alive" begin
    mktempdir() do folder
        path = build_test_process(folder, "MemorySearch", ("Machine.c", "Samples.c", "ProfileRun.c"))
        for way in ("search", "request")
            @test readchomp(`$path $way`) == "0"
        end
    end
end
