# Checks the rules of the table of the measures with made rows: the step, the record, the limit and its reason, and the history.

load_helpers("MeasureTable")

make_test_row(; kind = :exact, limit = nothing, step = MeasureStep(0.5, 0), record = 1000.0, reason = "") =
    MeasureRow("instructions of a run", "instructions", kind, limit, step, record, reason)

@testset "the table of the measures" begin
    @testset "a value within the step of its record" begin
        @test isempty(find_problems(make_test_row(), 1004; mode = "exact"))
        @test isempty(find_problems(make_test_row(), 996; mode = "exact"))
        @test isempty(find_problems(make_test_row(), 1005; mode = "exact"))
    end
    @testset "a value better than its record by more than its step" begin
        problems = find_problems(make_test_row(), 990; mode = "exact")
        @test length(problems) == 1 && startswith(only(problems), "better than its record 1_000")
    end
    @testset "a value worse than its record by more than its step" begin
        problems = find_problems(make_test_row(), 1006; mode = "exact")
        @test length(problems) == 1 && startswith(only(problems), "worse than its record 1_000")
    end
    @testset "a step with a least number of units" begin
        row = make_test_row(; step = MeasureStep(2, 512), record = 1400.0)
        @test isempty(find_problems(row, 1708; mode = "exact"))
        @test length(find_problems(row, 1913; mode = "exact")) == 1
        @test is_within_step(MeasureStep(0, 0), 3, 3) && !is_within_step(MeasureStep(0, 0), 3, 4)
    end
    @testset "an exact row without a record" begin
        @test find_problems(make_test_row(; record = nothing), 1000; mode = "exact") == ["no record yet: write it with `record`"]
        @test isempty(find_problems(make_test_row(; record = nothing), 1000; mode = "times"))
    end
    @testset "a run of the times compares no record" begin
        @test isempty(find_problems(make_test_row(), 2000; mode = "times"))
        @test isempty(find_problems(make_test_row(; kind = :time, record = nothing), 2000; mode = "exact"))
    end
    @testset "a value over its limit" begin
        row = make_test_row(; kind = :time, limit = 50.0, record = nothing)
        @test isempty(find_problems(row, 50; mode = "times"))
        @test find_problems(row, 51; mode = "times") == ["over its limit 50 instructions, and the row has no reason"]
        reasoned = make_test_row(; kind = :time, limit = 50.0, record = nothing, reason = "open: does not hold on 2026-12-20")
        @test isempty(find_problems(reasoned, 51; mode = "times"))
        @test length(find_problems(make_test_row(; limit = 999.0), 1000; mode = "exact")) == 1
    end
    @testset "an exact run judges no time, and no record of another configuration" begin
        @test isempty(find_problems(make_test_row(; kind = :time, limit = 50.0, record = nothing), 51; mode = "exact"))
        @test isempty(find_problems(make_test_row(), 2000; mode = "exact", is_same_configuration = false))
        @test length(find_problems(make_test_row(; limit = 999.0), 2000; mode = "exact", is_same_configuration = false)) == 1
        @test_throws ErrorException find_problems(make_test_row(), 1000; mode = "daily")
    end
    @testset "a new record" begin
        @test make_recorded_row(make_test_row(), 990, nothing).record == 990
        @test make_recorded_row(make_test_row(), 1003, nothing).record == 1003
        @test_throws ErrorException make_recorded_row(make_test_row(), 1100, nothing)
        worse = make_recorded_row(make_test_row(), 1100, "the owner agreed on 2026-12-20: the checks of the conditions")
        @test worse.record == 1100 && startswith(worse.reason, "the owner agreed")
        @test make_recorded_row(make_test_row(; record = nothing), 1100, nothing).record == 1100
        @test_throws ErrorException make_recorded_row(make_test_row(; kind = :time, record = nothing), 10, nothing)
        @test make_recorded_row(make_test_row(; kind = :time, record = nothing), 10, "open").reason == "open"
    end
    @testset "the steps as text" begin
        @test read_step("0.5 %") == MeasureStep(0.5, 0) && read_step("2 % 512") == MeasureStep(2, 512) && read_step("0") == MeasureStep(0, 0)
        @test write_step(MeasureStep(0.5, 0)) == "0.5 %" && write_step(MeasureStep(2, 512)) == "2 % 512"
        @test_throws ErrorException read_step("two")
    end
    @testset "the table as a file" begin
        mktempdir() do folder
            path = joinpath(folder, "record.tsv")
            rows = [make_test_row(), MeasureRow("`save`, 10,000 functions", "ms", :time, 50.0, MeasureStep(10, 0), nothing, "open: 159.3 ms")]
            write_measure_table(path, MeasureTable("processor znver5", rows, ["# The measures."]))
            table = read_measure_table(path)
            @test table.configuration == "processor znver5" && table.comments == ["# The measures."] && table.rows == rows
            @test find_row(table, "`save`, 10,000 functions") == 2 && find_row(table, "no such row") === nothing
            write(path, read(path, String) * "instructions of a run\tinstructions\texact\t\t0.5 %\t\t\n")
            @test_throws ErrorException read_measure_table(path)
        end
    end
    @testset "the history" begin
        mktempdir() do folder
            path = joinpath(folder, "history", "history.tsv")
            first_time, second_time = DateTime(2026, 12, 20, 19), DateTime(2026, 12, 20, 20)
            lines = [HistoryLine(first_time, "d49a7fa", "measures", "exact", "instructions of a run", 1000, 1, 1000, 1000, 9.1, "processor znver5"),
                     HistoryLine(second_time, "d49a7fa", "measures", "exact", "instructions of a run", 1001, 1, 1001, 1001, 8.0, "processor znver5"),
                     HistoryLine(second_time, "d49a7fa", "measures", "times", "instructions of a run", 1100, 5, 1090, 1110, 0.3, "processor znver5")]
            add_history_lines!(path, lines[1:1])
            add_history_lines!(path, lines[2:3])
            history = read_history(path)
            @test history == lines
            @test find_newest_line(history, "instructions of a run", "d49a7fa", "exact").value == 1001
            @test find_newest_line(history, "instructions of a run", "other", "exact") === nothing
        end
        @test make_median_result("a", [3, 1, 2, 5]) == MeasureResult("a", 2, 4, 1, 5)
        @test make_least_result("a", [3, 1, 2, 5]) == MeasureResult("a", 1, 4, 1, 5)
    end
end
