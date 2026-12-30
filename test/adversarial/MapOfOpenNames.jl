# Fault 138, on the branch named-tuple-forms (827b4914b). `map(f, size)` of a value whose type only the run knows, where the value is a tuple with names, ends the run with "`map` needs a
# tuple whose names the compiler knows", and no `catch` takes this end (documentation/package/compiler/language.md). In a server, the run throws a `MethodError`, which a `catch` takes, and
# an executable of the same program ends with the message. The probable cause: `write_selection_reason` in runtime/Machine.c looks for the text `map(` at the start of the name, and in a
# server the block has the long number of the function. The test takes the message, or the result of Julia. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/MapOfOpenNames.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "map of a tuple with names whose type only the run knows, in a server" begin
    program = """
        function map(change, items::Tuple)
            return change(items[1])
        end

        function add_one(number)
            return number + 1
        end

        function get_open(value)::Any
            return value
        end

        function has_method_error(size)
            try
                map(add_one, size)
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function test_names()
            return !has_method_error(get_open((width = 1, height = 2)))
        end

        function test_plain()
            return !has_method_error(get_open((1, 2)))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "{\"test\": \"test_plain()\", \"outcome\"")
            @test !contains(answer, "{\"test\": \"test_names()\", \"outcome\": \"failed\"")
        end
    end
end
