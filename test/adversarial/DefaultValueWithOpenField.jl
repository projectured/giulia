# An open use in the default value of an argument or of a keyword. After a new name of the field, a test stops in this use, and the answer says that no test ran it:
#
#   function read_size(item, size = item.size)
#       return size
#   end
#
#   giulia rename main Label.size height
#   … "open_uses": [{"field": "Label.size", "definitions": [{"slot": "read_size(Any, Any)", "lines": ["…"], "tests": 0}]}] …
#
# `tests` must be 1, and such a definition comes before those without a test. When the default value does not throw, as with `hasfield`, `tests` is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/DefaultValueWithOpenField.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an open use in a default value has the number of its tests" begin
    program(definition, call) = """
        struct Label
            size::Int
        end
        struct Icon
            size::Int
        end
        function make_label()::Any
            return Label(3)
        end
        $definition
        function test_size()
            return $call == 3
        end
        """
    cases = (
        "in the body" => ("function read_size(item)\n    return item.size\nend", "read_size(make_label())"),
        "an argument" => ("function read_size(item, size = item.size)\n    return size\nend", "read_size(make_label())"),
        "a keyword" => ("function read_size(item; size = item.size)\n    return size\nend", "read_size(make_label())"),
        "an argument with a function around the call" => ("function read_size(item, size = item.size)\n    return size\nend\nfunction read(item)\n    return read_size(item)\nend", "read(make_label())"),
    )
    mktempdir() do folder
        with_new_server(folder) do send
            for (index, (what, (definition, call))) in enumerate(cases)
                @testset "$what" begin
                    send("branch", "case-$index", "main")
                    @test contains(send("set", "case-$index"; input = program(definition, call))[2], "\"passed\": 1")
                    answer = send("rename", "case-$index", "Label.size", "height")[2]
                    @test contains(answer, "a value of Label has no field size")
                    @test match(r"\"slot\": \"read_size[^}]*\"tests\": (\d+)", answer)[1] == "1"
                end
            end
        end
    end
end
