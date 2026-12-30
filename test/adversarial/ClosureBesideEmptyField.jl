# A method of a struct calls a closure of its own, and a `new` in the same method leaves a field without a value. When the struct has a `maintains`, no test of the branch runs:
# "a fault in the server: the machine code of … has no function". The edit gives no error. The closure needs no use of the new value, and its call can stand before the `new`.
# Without the `maintains`, or with a value for each field, all is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ClosureBesideEmptyField.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method with a closure and a new that leaves a field empty runs beside the condition of the struct" begin
    program = """
        mutable struct Cell
            size::Int
            text::String

            function Cell(size::Int)
                count = () -> size + 1
                cell = new(count())
                cell.text = "a"
                return cell
            end

            function Cell(size::Int, texts::Vector{String})
                cell = new(size)
                action = () -> push!(texts, "b")
                for index in 1:2
                    action()
                end
                cell.text = texts[1]
                return cell
            end
        end

        maintains(Cell, cell -> cell.size < 100)

        function test_before()
            cell = Cell(1)
            return cell.size == 2 && cell.text == "a"
        end

        function test_after()
            texts = String[]
            return Cell(1, texts).text == "b" && length(texts) == 2
        end

        function test_broken()
            try
                Cell(99)
            catch problem
                return problem isa ConditionError
            end
            return false
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "\"passed\": 4")
        end
    end
end
