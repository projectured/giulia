# The run process that stops after each instruction and lists the calls there. `StepSamples.c` describes it.

"Compile the process into a folder, and return its path."
function build_step_process(folder)
    runtime = joinpath(dirname(@__DIR__), "runtime")
    sources = filter(name -> endswith(name, ".c") && !(name in ("Main.c", "ExecutableMain.c", "WaitingCalls.c", "Samples.c")), readdir(runtime))
    options = `-std=c11 -D_GNU_SOURCE -O2 -ffp-contract=off -DRUNTIME_VERSION='"test"'`
    objects = asyncmap([joinpath(@__DIR__, "StepSamples.c"); joinpath.(runtime, sources)]) do path
        object = joinpath(folder, "$(basename(path)).o")
        run(`cc $options -ffunction-sections -fdata-sections -c $path -o $object`)
        object
    end
    path = joinpath(folder, "step")
    run(`cc -Wl,--gc-sections -o $path $objects`)
    return path
end

"The counts of the only run in a report of the process."
function read_step_report(path)
    stop_count, right, unknown, outside, wrong = parse.(Int, split(read(path, String)))
    return (; stop_count, right, unknown, outside, wrong)
end
