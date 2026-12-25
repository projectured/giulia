# A chain of calls that is too long for one test in Giulia. The types and the messages of the checker are in `CheckerTest.gl`, and the folder `comparison` compares the
# types with stock Julia.

@testset "a long chain of calls" begin
    text = join("function f$i()\n return f$(i + 1)()\nend\n" for i in 1:10_000) * "function f10001()\n return 1\nend\n"
    @test Giulia.check_program(Giulia.make_program(text))["f1()"].result_type == "Int"
end
