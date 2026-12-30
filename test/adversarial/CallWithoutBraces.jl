# The call `Box(value)` without braces hides its value from the facts of a method. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CallWithoutBraces.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call of a struct with type parameters and without braces gives its values to the facts" begin
    # `Box(counter)` holds `counter`, as `Box{Counter}(counter)` does.
    program = """
        struct Box{T}
            value::T
        end

        mutable struct Holder{T}
            value::T
        end

        mutable struct Counter
            count::Int
        end

        function is_ready(counter::Counter)
            box = Box(counter)
            box.value.count = box.value.count + 1
            return true
        end

        function get_count(counter::Counter)
            requires(is_ready(counter))
            return counter.count
        end

        function test_condition()
            return get_count(Counter(0)) == 0
        end
        """
    make_method(word, body) = "function find(counter::Counter, other::Counter)\n    keeps($word)\n$(join("    " .* body, '\n'))\nend\n"
    steps = [("reads_only", ["box = Box(counter)", "box.value.count = 5", "return 1"]),
             ("reads_only", ["box = Holder(counter)", "box.value.count = 5", "return 1"]),
             ("reads_only", ["boxes = [Box(counter)]", "boxes[1].value.count = 5", "return 1"]),
             ("makes_nothing", ["box = Holder(1)", "return box.value"]),
             ("fresh_result", ["box = Box(counter)", "return box.value"])]
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = program)
            # The condition changes the counter, so the compiler must refuse it. Now the test passes at the safety level 0 and fails at the level 2.
            @test contains(answer, "keeps `reads_only` of `condition`")
            @test first(send("test", "main", "--safety", "0")) == first(send("test", "main", "--safety", "2"))
            for (word, body) in steps
                braces = replace.(body, "Box(counter)" => "Box{Counter}(counter)", "Holder(counter)" => "Holder{Counter}(counter)", "Holder(1)" => "Holder{Int}(1)")
                for text in (braces, body)
                    _, answer = send("set", "main"; input = make_method(word, text))
                    @test (text, contains(answer, "`find(Counter, Counter)` keeps `$word`")) == (text, true)
                end
            end
        end
    end
end
