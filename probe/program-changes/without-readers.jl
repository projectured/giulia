# The control of the walk that finds the codes with a change: without the rows of `build_readers`, it must miss some of them, and the comparison with all functions in `random-changes.jl` must see it.
#
#   julia --project probe/program-changes/without-readers.jl <folder>
include(joinpath(dirname(dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")

const STORE = joinpath(ARGS[1], "store")
change_store(command) = run_store_query(STORE, command)

change_store("CREATE TABLE kept_readers AS SELECT * FROM build_readers")
output = IOBuffer()
try
    change_store("DELETE FROM build_readers")
    command = `$(Base.julia_cmd()) --startup-file=no $(joinpath(@__DIR__, "random-changes.jl")) $(ARGS[1]) 1000 1`
    run(pipeline(ignorestatus(command); stdout = output, stderr = output))
finally
    change_store("INSERT INTO build_readers SELECT * FROM kept_readers")
    change_store("DROP TABLE kept_readers")
end
text = String(take!(output))
missed = match(r"the walk from [^\n]*missed [^\n]*", text)
println(missed === nothing ? "the comparison found no missed code without the rows:\n$text" : "without the rows: $(first(missed.match, 200))")
exit(missed === nothing ? 1 : 0)
