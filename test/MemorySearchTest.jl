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

@testset "a search finds each page that a copy of the process shares, and reads only pages that can be shared" begin
    mktempdir() do folder
        path = build_test_process(folder, "MemorySearch", ("Machine.c", "Samples.c", "ProfileRun.c"))
        for way in ("copies", "direct")
            @test readlines(`$path $way`) == ["before 0", "beside the copy 1", "in the copy 1", "after the copy 0"]
        end
    end
end

@testset "the spare memory of a process is its garbage and its free pages, and not its living values" begin
    mktempdir() do folder
        path = build_test_process(folder, "MemorySearch", ("Machine.c", "Samples.c", "ProfileRun.c"))
        @test readlines(`$path spare`) == ["before a search: written much, spare much", "only living values: written much, spare none", "in a copy: written much, spare none",
                                           "with garbage: written much, spare much", "with free pages: written much, spare much", "after the pages went back: written much, spare none"]
    end
end
