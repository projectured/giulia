# A program with `run_code` beside its store: an edit and a `collect` of the store do not hurt a program that runs. `RunCodeProgramTest` has the errors and the hook.

load_helpers("RunCodePrograms")

@testset "run_code in a program whose store changes" begin
    with_run_code_program() do ask, send, path
        @testset "the compiler can forget the program, and the store can change" begin
            @test ask("forget") == "forgotten\n" && ask("hide(deep).value.value.value.x + LIMIT") == "41.5\n" && ask("closure(4)") == "5\n"
            @test first(send("set", "main"; input = "const LIMIT = 50")) == 0
            @test first(send("collect")) == 0
            @test ask("LIMIT + 3") == "43\n" && ask("sum_with(x -> double(x), 4)") == "20.0\n"
        end
    end
end
