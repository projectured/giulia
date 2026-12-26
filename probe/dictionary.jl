# Measure 8 of plan/pending/the-program-gets-its-memory-back.md: a dictionary with 10,000 texts, against the `Dict` of Julia.
#
#   julia --project --threads auto server/build.jl
#   julia --startup-file=no --project probe/dictionary.jl
#
# The same program runs as an executable of Giulia and in stock Julia. It looks up each text with another text that is equal, in an order that is not the one of
# the keys. Then it deletes each key and puts it in again. A time is the least of many rounds, in ns for each key. The memory is the largest memory of a process
# with 101 dictionaries less that of one with 1 dictionary, so the texts and the process do not count. A search of the memory after each dictionary frees the arrays
# that were too small.
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("GitUse", "NewServerUse")

const PROGRAM = """
function make_texts(count::Int, step::Int)::Vector{String}
    texts = String[]
    for number in 1:count
        push!(texts, string("name ", (number * step) % count))
    end
    return texts
end

function make_table(texts::Vector{String})::Dict{String,Int}
    table = Dict{String,Int}()
    for text in texts
        table[text] = length(table)
    end
    return table
end

function look_up(table::Dict{String,Int}, texts::Vector{String})::Int
    total = 0
    for text in texts
        total = total + table[text]
    end
    return total
end

function put_again(table::Dict{String,Int}, texts::Vector{String})::Int
    for text in texts
        delete!(table, text)
        table[text] = 5
    end
    return length(table)
end

function measure(arguments::Vector{String})::Int
    count = 10000
    rounds = parse(Int, arguments[2])
    if arguments[1] == "memory"
        tables = Dict{String,Int}[]
        texts = make_texts(count, 1)
        for round in 1:rounds
            push!(tables, make_table(texts))
            GC.gc()
        end
        println(length(tables))
        return 0
    end
    texts = make_texts(count, 7919)
    table = make_table(make_texts(count, 1))
    total = 0
    best_look_up = 1000000000
    best_put = 1000000000
    for round in 1:rounds
        start = Int(time_ns())
        total = total + look_up(table, texts)
        best_look_up = min(best_look_up, Int(time_ns()) - start)
    end
    for round in 1:rounds
        start = Int(time_ns())
        total = total + put_again(table, texts)
        best_put = min(best_put, Int(time_ns()) - start)
    end
    println(best_look_up / count, " ", best_put / count, " ", total)
    return 0
end
"""

"The largest memory of a command in kB."
read_largest_memory(command) = parse(Int, split(read(`sh -c $("/usr/bin/time -f %M \"\$@\" 2>&1 >/dev/null") sh $command`, String))[end])

mktempdir() do folder
    git(folder, "init", "-q", "-b", "main")
    cp(joinpath(dirname(@__DIR__), "library"), joinpath(folder, "library"))
    commit_folder(folder)
    store, path, source = mkpath(joinpath(folder, "store")), joinpath(folder, "measure"), joinpath(folder, "measure.jl")
    with_new_server(store; seed = 1) do send
        send("load", joinpath(folder, "library"), "main")
        answer = last(send("set", "main"; input = PROGRAM))
        contains(answer, "\"errors\": []") || error(answer)
        code, answer = send("build", "main", "measure(Vector{String})", path)
        code == 0 || error(answer)
    end
    write(source, PROGRAM * "measure(ARGS)\n")
    commands = ["Giulia" => `$path`, "Julia" => `$(Base.julia_cmd()) --startup-file=no $source`]
    # The two programs run in turn, so that other work on the machine slows down both.
    runs = [parse.(Float64, split(read(`$command time 300`, String))[1:2]) for _ in 1:5 for (_, command) in commands]
    times = [min.(runs[1:2:end]...), min.(runs[2:2:end]...)]
    memory = [(read_largest_memory(`$command memory 101`) - read_largest_memory(`$command memory 1`)) / 100 for (_, command) in commands]
    for (index, name) in enumerate(["look up, ns", "delete and put, ns"])
        println(rpad(name, 22), "Giulia ", round(times[1][index]; digits = 1), "   Julia ", round(times[2][index]; digits = 1), "   ratio ", round(times[1][index] / times[2][index]; digits = 2))
    end
    println(rpad("memory, kB", 22), "Giulia ", round(memory[1]; digits = 1), "   Julia ", round(memory[2]; digits = 1), "   ratio ", round(memory[1] / memory[2]; digits = 2))
end
