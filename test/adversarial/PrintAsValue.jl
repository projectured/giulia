# `print` or `showerror` as a value, as in `sprint(print, label)`, and an own `Base.show` with an error, such as a field that does not exist. `print` calls this `show`.
# The edit shows the error of the `show`. Then no test of the branch runs, also no test without a print: "a fault in the server: the machine code of … or of a
# function after it: the machine code has no function". `sprint(show, label)` and `string(label)` are right: only the test that uses them is blocked.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/PrintAsValue.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "print as a value beside an own show with an error stops no other test" begin
    for name in ("show", "print", "showerror")
        program = """
            struct Label
                name::String
            end

            function Base.show(io::IO, label::Label)
                print(io, label.nme)
            end

            function write_text(action, value)
                io = IOBuffer()
                action(io, value)
                return String(Base.take!(io))
            end

            function test_text()
                return write_text($name, 1) == "1"
            end

            function test_sum()
                return 1 + 1 == 2
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                _, answer = send("set", "main"; input = program)
                @test contains(answer, "Label has no field nme")
                _, answer = send("test", "main", "--all")
                @test !contains(answer, "a fault in the server")
                # `test_sum` prints nothing. The error of the `show` can block `test_text`.
                @test contains(answer, "\"passed\": 1") || contains(answer, "\"passed\": 2")
            end
        end
    end
end
