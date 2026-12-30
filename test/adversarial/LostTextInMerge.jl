# A branch gave the field `tall` of `Label` a new name. Then a merge, or an edit of the program from before, brings a definition that has the old name as a value:
#
#   function get_by_value(item::Item)
#       name = :tall
#       return getfield(item, name)
#   end
#
# The answer must have this definition under `texts`, as it does when the merge goes in the other direction. It has it only when the merge also brings an open use such as `item.tall`.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/LostTextInMerge.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a merge that brings the old name of a field as a value lists this text" begin
    structs = """
        abstract type Item end
        struct Label <: Item
            size::Int
            tall::Int
        end
        struct Icon <: Item
            tall::Int
        end
        function make_label()::Item
            return Label(1, 2)
        end
        """
    by_value = """
        function get_by_value(item::Item)
            name = :tall
            return getfield(item, name)
        end
        function test_by_value()
            return get_by_value(make_label()) == 2
        end
        """
    open_use = """
        function get_open(item::Item)
            return item.tall
        end
        """
    text_entry = "\"texts\": [{\"field\": \"Label.tall\", \"definitions\": [{\"slot\": \"get_by_value(Item)\""
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = structs)
            first_program = match(r"\"program\": (\d+)", answer)[1]
            for (branch, uses) in ("with-open" => by_value * open_use, "text-only" => by_value)
                for name in ("$branch-use", "$branch-name", "$branch-edit", "$branch-other")
                    send("branch", name, "main")
                end
                send("set", "$branch-use"; input = uses)
                for name in ("$branch-name", "$branch-edit", "$branch-other")
                    send("rename", name, "Label.tall", "height")
                end
                @testset "$branch, the merge brings the new name" begin
                    send("branch", "$branch-copy", "$branch-use")
                    @test contains(send("merge", "$branch-other", "$branch-copy")[2], text_entry)
                end
                @testset "$branch, the merge brings the text" begin
                    answer = send("merge", "$branch-use", "$branch-name")[2]
                    @test contains(answer, "a value of Label has no field tall")
                    @test contains(answer, text_entry)
                end
                @testset "$branch, an edit of the program from before brings the text" begin
                    answer = send("set", "$branch-edit", "--from", first_program; input = uses)[2]
                    @test contains(answer, "a value of Label has no field tall")
                    @test contains(answer, text_entry)
                end
            end
        end
    end
end
