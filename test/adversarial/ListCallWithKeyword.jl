# A call has a list whose count only the run knows, and a keyword: `draw(items...; size = 7)`. One method of the function has the keyword. Another method has no such
# keyword, and it has a default value or takes each number of values. The values select the method, as in Julia (fault 152).

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call with a list and a keyword that not each method has" begin
    first_method = "function draw(x::Int, others...; size = 1)\n    return size + length(others)\nend\n\n"
    others = ["a default value" => "function draw(text::String = \"a\")\n    return 0\nend\n\n", "each number of values" => "function draw(texts::String...)\n    return 0\nend\n\n"]
    uses = """
        function test_known_count()
            return draw(1, 2; size = 7) == 8
        end

        function test_no_keyword()
            return draw([1, 2]...) == 2
        end

        function test_list_and_keyword()
            return draw([1, 2]...; size = 7) == 8
        end

        function run_draw()
            println(draw([1, 2]...; size = 7))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (name, method)) in enumerate(others)
                @testset "$name" begin
                    branch = "edit-$place"
                    send("branch", branch, "main")
                    code, answer = send("set", branch, "--all"; input = first_method * method * uses)
                    @test code == 0 && contains(answer, "\"errors\": []") && !contains(answer, "a fault in the server")
                    _, answer = send("test", branch, "--all")
                    @test contains(answer, "\"passed\": 3")
                    file = joinpath(folder, branch)
                    code, _ = send("build", branch, "run_draw()", file)
                    @test code == 0 && read(ignorestatus(`$file`), String) == "8\n"
                end
            end
        end
    end
end
