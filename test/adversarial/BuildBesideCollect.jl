# A `build` that works while a `collect` ends writes a wrong executable, and its answer says that all is good. The build stores the new machine code in the middle of
# its work, and its next read sees the store after the `collect`. The memory of the program can not read this state. So a type has its long number as its name, such as
# `~qlkbnt55ri`, and a field that the run finds by its name is gone: `cell.first` throws a `FieldError`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/BuildBesideCollect.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an executable is right when a collect ends during its build" begin
    method_count = 40
    # Each round has new code in each method, so the build has to compile it, and each `collect` has the old code to delete.
    program(round) = """
        struct Cell
            first::Int
            second::Int
        end

        function open_value(x)::Any
            return x
        end

        """ * join("""
        function compute_$number(value::Int)
            total = value
            for index in 1:value
                total = total * $(number + 2) + $round
            end
            return total
        end

        """ for number in 1:method_count) * """
        function main_run()
            cell = open_value(Cell(3, 4))
            println(cell.first, " ", cell.second)
            println(cell)
            total = 0
        """ * join("    total = total + compute_$number(0)\n" for number in 1:method_count) * """
            println(total)
            return 0
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            path = joinpath(folder, "program")
            outputs, faults = String[], String[]
            for round in 1:12
                send("set", "main"; input = program(round))
                is_built = Ref(false)
                collects = @async while !is_built[]
                    _, collected = send("collect")
                    contains(collected, "a fault in the server") && push!(faults, collected)
                end
                code, answer = send("build", "main", "main_run()", path)
                is_built[] = true
                wait(collects)
                contains(answer, "a fault in the server") && push!(faults, answer)
                code == 0 && push!(outputs, read(ignorestatus(`$path`), String))
            end
            @test isempty(faults)
            @test length(outputs) == 12
            @test unique(outputs) == ["3 4\nCell(3, 4)\n0\n"]
        end
    end
end
