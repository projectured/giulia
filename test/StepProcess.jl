# The run process that stops after each instruction and lists the calls there. `StepSamples.c` describes it.

"Compile the process into a folder, and return its path."
build_step_process(folder) = build_test_process(folder, "StepSamples", ("WaitingCalls.c", "Samples.c"))

"""
Compile a C file of the tests, which has the function `main`, with the files of the run process into a folder, and return the path of the program. The C file
replaces the files of the run process with the names in `replaced`. `more` has more options of the compiler, and `path` is the program.
"""
function build_test_process(folder, name, replaced; more = ``, path = joinpath(folder, name))
    runtime = joinpath(dirname(@__DIR__), "runtime")
    sources = filter(source -> endswith(source, ".c") && !(source in ("Main.c", "ExecutableMain.c", replaced...)), readdir(runtime))
    options = `-std=c11 -D_GNU_SOURCE -O2 -ffp-contract=off -DRUNTIME_VERSION='"test"' $more`
    objects = asyncmap([joinpath(@__DIR__, "$name.c"); joinpath.(runtime, sources)]) do source
        object = "$path-$(basename(source)).o"
        run(`cc $options -ffunction-sections -fdata-sections -c $source -o $object`)
        object
    end
    run(`cc $more -Wl,--gc-sections -o $path $objects`)
    return path
end

"The counts of the only run in a report of the process."
function read_step_report(path)
    stop_count, right, unknown, outside, wrong = parse.(Int, split(read(path, String)))
    return (; stop_count, right, unknown, outside, wrong)
end
