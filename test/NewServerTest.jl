load_helpers("NewServerUse")

@testset "the server in the language" begin
    @testset "a wrong command gives the help" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test send("tset", "main") == (1, Giulia.USAGE)
                # Many agents ask at the same time, and some leave before the answer.
                answers = asyncmap(_ -> send("what"), 1:200; ntasks = 40)
                @test all(==((1, Giulia.USAGE)), answers)
                @test !success(pipeline(`$(get_server_program()) start $folder`; stdout = devnull, stderr = devnull))
                @test send("what") == (1, Giulia.USAGE)
            end
            # A new server takes the store of one that ended.
            with_new_server(send -> (@test send("what") == (1, Giulia.USAGE)), folder)
        end
    end
end
