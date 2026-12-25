# The command that puts faults into the code: it finds some random faults, says which ones it missed, and refuses a list that does not fit.

"What the command prints, with its errors, and its exit code."
function run_faults(arguments...)
    output = IOBuffer()
    process = run(pipeline(ignorestatus(`$(make_julia_command()) $(joinpath(@__DIR__, "run-faults.jl")) $arguments`); stdout = output, stderr = output))
    return String(take!(output)), process.exitcode
end

@testset "the command of the faults" begin
    @testset "random faults of the reader" begin
        # A fault can make a loop without an end, and then `RequestTest` runs until its limit: 14 s need 350 G instructions, and `RequestTest` needs about 1 s.
        # So the limit is short. `WorkersTest` tests what a process says that reaches its limit.
        # The seed gives the faults, together with the text of the reader. `RequestTest` must find one of them.
        answer, exit_code = run_faults("random", 6, "--seed", 20, "--limit", 8, "--in", "Reader", "--processes", 2, "--", "RequestTest")
        summary = match(r"^(\d+) different faults: (\d+) found, (\d+) missed, "m, answer)
        fault_count, found_count, missed_count = parse.(Int, summary.captures)
        @test fault_count == found_count + missed_count && 1 <= found_count && fault_count <= 6
        missed = [match[1] for match in eachmatch(r"^fault (\d+) was missed: \S+\(.*\), compiler/Reader\.gl:\d+\n  - "m, answer)]
        @test length(missed) == missed_count
        @test exit_code == (missed_count == 0 ? 0 : 1)
        @test contains(answer, "  RequestTest found $found_count")
    end

    @testset "a list or a command that does not fit" begin
        mktempdir() do folder
            path = joinpath(folder, "faults.txt")
            run_list(text) = (write(path, text); run_faults("listed", path, "--", "RequestTest"))
            @test run_list("src/Store.jl\n- no such text\n+ another one\n") == ("the old text of the fault 1 is 0 times in src/Store.jl\n", 2)
            @test run_list("src/Nothing.jl\n- a\n+ b\n") == ("the fault 1 is not the path of a source, lines with `- ` and lines with `+ `\n", 2)
        end
        @test startswith(first(run_faults("random", 3, "--in", "Nothing", "--", "RequestTest")), "the compiler has no file Nothing. Its files are Text, ")
        @test last(run_faults("random", 3)) == 2
    end
end
