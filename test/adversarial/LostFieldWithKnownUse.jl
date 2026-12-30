# A struct loses a field. When the compiler knows one use of this field, the answer to `set` and to `merge` names none of its open uses and none of its texts:
#
#   function get_known(label::Label)      # an error, which the answer has
#       return label.tall
#   end
#   function get_open(item::Item)         # a use that only the run finds, which the answer does not have
#       return item.tall
#   end
#
# Without `get_known`, the answer has `get_open(Item)` under `open_uses`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/LostFieldWithKnownUse.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the answer to an edit that takes a field from a struct lists its open uses beside a use that the compiler knows" begin
    structs(fields) = """
        abstract type Item end
        struct Label <: Item
        $(join("    $field::Int\n" for field in fields))end
        struct Icon <: Item
            tall::Int
        end
        function make_label()::Item
            return Label($(join(1:length(fields), ", ")))
        end
        """
    open_use = """
        function get_open(item::Item)
            return item.tall
        end
        function get_by_value(item::Item)
            name = :tall
            return getfield(item, name)
        end
        function test_open()
            return get_open(make_label()) == 2
        end
        function test_by_value()
            return get_by_value(make_label()) == 2
        end
        """
    known_use = """
        function get_known(label::Label)
            return label.tall
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            for (branch, uses) in ("open-only" => open_use, "with-known" => open_use * known_use)
                send("branch", branch, "main")
                code, answer = send("set", branch; input = structs(["size", "tall"]) * uses)
                @test code == 0 && contains(answer, "\"passed\": 2")
                send("branch", "$branch-edit", branch)
                for (what, answer) in ("set" => send("set", "$branch-edit"; input = structs(["size"]))[2], "merge" => send("merge", "$branch-edit", branch)[2])
                    @testset "$branch, $what" begin
                        # The two tests stop now, so the answer must name the two uses.
                        @test contains(answer, "a value of Label has no field tall")
                        @test contains(answer, "\"open_uses\": [{\"field\": \"Label.tall\", \"definitions\": [{\"slot\": \"get_open(Item)\"")
                        @test contains(answer, "\"texts\": [{\"field\": \"Label.tall\", \"definitions\": [{\"slot\": \"get_by_value(Item)\"")
                    end
                end
            end
        end
    end
end
