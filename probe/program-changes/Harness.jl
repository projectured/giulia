# The processes of the probe: each one runs the small program, takes commands from a pipe, and ends each answer with the line `ready`.

mutable struct ProbeProcess
    process::Base.Process
    name::String
end

function start_process(name)
    path = joinpath(FOLDER, name)
    return ProbeProcess(open(pipeline(`$path`; stderr = joinpath(FOLDER, "$name.errors")), "r+"), name)
end

"Send a command and return the lines of its answer. A process that ends or that needs more than 20 s ends the probe with the text of its errors."
function ask(probe::ProbeProcess, command)
    lines = String[]
    timer = Timer(_ -> kill(probe.process, Base.SIGKILL), 20)
    println(probe.process, command)
    flush(probe.process)
    while true
        line = readline(probe.process; keep = true)
        if isempty(line)
            wait(probe.process)
            error("the process `$(probe.name)` ended at `$command`, $(probe.process): ", join(lines, "\n"), "\n", last(read(joinpath(FOLDER, "$(probe.name).errors"), String), 3000))
        end
        line == "ready\n" && break
        push!(lines, chomp(line))
    end
    close(timer)
    return lines
end

ask_line(probe, command) = join(ask(probe, command), "\n")

function stop_process(probe::ProbeProcess)
    close(probe.process.in)
    wait(probe.process)
    return probe.process.exitcode
end

const PROGRAMS = Dict{String,Int}()
read_programs() = for line in eachline(joinpath(FOLDER, "programs"))
    name, number = split(line)
    PROGRAMS[name] = parse(Int, number)
end

const FAULTS = String[]
function check(name, found, expected)
    found == expected && return true
    push!(FAULTS, name)
    println("FAULT ", name, "\n  found:    ", first(repr(found), 600), "\n  expected: ", first(repr(expected), 600))
    return false
end
