# The time and the instructions of 1,000,000,000 reads of a computed constant, with the compiler of a store. A new folder gets a new store.
#
#   julia --project probe/program-changes/constant-read.jl <folder> [<folder of another store>]
include(joinpath(dirname(dirname(@__DIR__)), "test", "Setup.jl"))
load_helpers("NewServerUse")
include("Builds.jl")
const PROGRAM = """
const LIST = make_list()

function make_list()
    return [1, 2, 3, 4]
end

@noinline function read_item(index::Int)
    return LIST[index & 3 + 1]
end

function run_reads()
    sum = 0
    for index in 1:1000000000
        sum = sum + read_item(index)
    end
    println(sum)
    return
end
"""
for folder in ARGS
    path = joinpath(folder, "constant-read")
    mkpath(joinpath(folder, "store"))
    get_server_program()
    with_new_server(joinpath(folder, "store")) do send
        contains(last(send("branches")), "\"reads\"") && show_step("delete", () -> send("delete-branch", "reads"))
        contains(last(send("branches")), "\"library\"") || show_step("load", () -> send("load", copy_library(folder), "library"; limit = 120))
        show_step("branch", () -> send("branch", "reads", "library"))
        show_step("set", () -> send("set", "reads"; input = PROGRAM, limit = 120))
        show_step("build", () -> send("build", "reads", "run_reads()", path; limit = 280))
    end
    for pass in 1:3
        output = IOBuffer()
        run(pipeline(`perf stat -x, -e instructions:u,task-clock:u $path`; stderr = output, stdout = devnull))
        lines = split.(split(chomp(String(take!(output))), "\n"), ",")
        println(basename(folder), ": ", join(("$(line[3]) $(line[1])" for line in lines if length(line) > 2), ", "))
    end
end
