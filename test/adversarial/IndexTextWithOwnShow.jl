# Fault 125. A program reads an array with an index that is no number, and catches the exception. Its text has the index as `show` writes it. In a test and in an instance, the text
# has the fields of the index, "invalid index: Label(1) of type Label", and the own `show` does not run. The executable of the same program and stock Julia give
# "invalid index: <label 1> of type Label". So one program has two results. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/IndexTextWithOwnShow.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the text of an index that is no number has the own show of the index" begin
    program = """
    struct Label
        number::Int
    end

    function Base.show(io::IO, label::Label)
        print(io, "<label ", label.number, ">")
    end

    function hide(value)::Any
        return value
    end

    function read_item()::String
        try
            item = hide([1, 2])[hide(Label(1))]
        catch e
            return string(e)
        end
        return ""
    end

    function test_text()
        return contains(read_item(), "<label 1>")
    end

    function main_run()
        println(read_item())
    end
    """
    mktempdir() do folder
        with_new_server(folder) do send
            send("branch", "edit", "main")
            code, _ = send("set", "edit", "--all"; input = replace(program, "contains(read_item(), \"<label 1>\")" => "read_item() == \"ArgumentError(\\\"invalid index: <label 1> of type Label\\\")\""))
            @test code == 0
            _, answer = send("test", "edit", "--all")
            @test contains(answer, "\"passed\": 1")
            file = joinpath(folder, "read-item")
            code, _ = send("build", "edit", "main_run()", file)
            @test code == 0
            @test contains(read(`$file`, String), "<label 1>")
        end
    end
end
