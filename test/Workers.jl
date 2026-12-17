# Runs jobs in many processes at the same time. Each job has its own limits, and a job that ends in a bad way does not stop the others.

const PROCESS_LIMIT = 8
# A process needs about this much memory, so a machine with less free memory gets fewer processes.
const MEMORY_OF_A_PROCESS = 2^30
const WAIT_FOR_PLACE, INTERVAL = 2.0, 0.02
const SIGNAL_KILL, SIGNAL_SHOW = 9, 10

"A command with the name that the answer has for it."
struct Job
    name::String
    command::Cmd
end

"""
How a job ended. `fault` is empty when the exit code is 0. `places` holds the lines that ran when the job reached its time limit or crashed, with
the line of the last call first.
"""
struct JobResult
    job::Job
    fault::String
    places::Vector{String}
    output::String
    time::Float64
end

"The command that starts Julia with the packages of this process."
make_julia_command() = `$(Base.julia_cmd()) --startup-file=no --threads=2 --gcthreads=1 --project=$(Base.active_project())`

"Build the package in a process of its own, so that its time belongs to no job."
build_package() = success(pipeline(`$(make_julia_command()) -e "import Giulia"`; stdout, stderr)) || error("the package has no build")

find_process_count() = clamp(Sys.free_memory() ÷ MEMORY_OF_A_PROCESS, 1, min(PROCESS_LIMIT, Sys.EFFECTIVE_CPU_THREADS))

"""
Run jobs, and call `show_result` with the result of each one when it ends. Return the results in the order of the jobs. `memory_limit` is in
bytes, and it counts the memory that the processes of a job do not share.
"""
run_jobs(show_result, jobs; process_count = find_process_count(), time_limit = 60, memory_limit = 3 * 2^30) =
    asyncmap(jobs; ntasks = process_count) do job
        result = run_job(job; time_limit, memory_limit)
        show_result(result)
        return result
    end

"Run a job in a group of processes of its own. At the end, no process of this group stays."
function run_job(job; time_limit, memory_limit)
    start, fault, output, pipe = time(), "", IOBuffer(), Pipe()
    # The end of this process closes the input of the job, so the job sees it. Through a pipe, also the last line before a crash comes.
    process = open(pipeline(detach(job.command); stdout = pipe, stderr = pipe), "w")
    group = getpid(process)
    close(pipe.in)
    reading = @async while !eof(pipe)
        write(output, readavailable(pipe))
    end
    get_output() = String(take!(copy(output)))
    has_ended(seconds) = timedwait(() -> process_exited(process), seconds; pollint = INTERVAL) == :ok
    while !has_ended(0.1)
        if time() - start > time_limit
            fault = "over the limit of $time_limit s"
            send_signal(group, SIGNAL_SHOW)
            has_ended(WAIT_FOR_PLACE / 2)
            # The signal shows only what runs. The input asks the job for the tasks that wait, and the job can answer when a thread is free.
            isempty(find_places(get_output())) && (println(process); has_ended(WAIT_FOR_PLACE / 2))
        elseif get(get_memory_of_groups(), group, 0) > memory_limit
            fault = "over the limit of $(memory_limit ÷ 2^20) MB of memory"
        end
        isempty(fault) || break
    end
    send_signal(group, SIGNAL_KILL)
    wait(process)
    if isempty(fault) && !success(process)
        fault = process.termsignal == 0 ? "failed" : "ended with the signal $(process.termsignal)"
    end
    # A process that left its group can hold the pipe.
    timedwait(() -> istaskdone(reading), WAIT_FOR_PLACE; pollint = INTERVAL)
    close(pipe)
    return JobResult(job, fault, isempty(fault) ? String[] : find_places(get_output()), get_output(), time() - start)
end

"Send a signal to each process of a group. A group without a process is no error."
send_signal(group, signal) = @ccall kill((-group)::Cint, signal::Cint)::Cint

const MEMORY_OF_GROUPS = Ref((; time = 0.0, sizes = Dict{Int,Int}()))

"The memory that the processes of each group do not share, in bytes. All jobs use one table, which is at most half a second old."
function get_memory_of_groups()
    time() - MEMORY_OF_GROUPS[].time < 0.5 && return MEMORY_OF_GROUPS[].sizes
    sizes = Dict{Int,Int}()
    for name in filter(name -> all(isdigit, name), readdir("/proc"))
        # A process can end between two reads.
        status, memory = try
            read("/proc/$name/stat", String), read("/proc/$name/statm", String)
        catch exception
            exception isa Union{SystemError,Base.IOError} || rethrow()
            continue
        end
        # The name of the program is in parentheses, and it can hold spaces.
        group = parse(Int, split(status[findlast(')', status)+1:end])[3])
        _, resident, shared = parse.(Int, split(memory)[1:3])
        sizes[group] = get(sizes, group, 0) + (resident - shared) * 4096
    end
    MEMORY_OF_GROUPS[] = (; time = time(), sizes)
    return sizes
end

# What Julia prints before the calls of each thread or task: after a crash, for `SIGNAL_SHOW`, and for the input of a job.
const START_OF_CALLS = r"\n=+\nInformation request received|\n(Fault at memory address.*\n)?\n*\[\d+\] signal \d+|\n?thread \(\d+\) \+\+ Task backtraces"

"The lines in the calls that Julia prints, such as `Merge.jl:41`, without those of Julia itself and of the file that runs the tests."
find_places(output) = unique!([basename(found[1]) * ":" * found[2] for found in eachmatch(r" at (/[^:\n]+\.jl):(\d+)", split_output(output)[2])
                               if !occursin(r"/share/julia/|/run-test-file\.jl", found[1])])

"The output of a job, and the calls that Julia printed after it."
function split_output(output)
    found = findfirst(START_OF_CALLS, "\n" * output)
    return found === nothing ? (output, "") : (output[1:prevind(output, first(found))], output[first(found):end])
end

const LINE_LIMIT = 100

"Print what a job printed, without the calls that Julia shows. A long text stays in a file, and only its start is printed."
function show_output(output)
    text = rstrip(first(split_output(output)))
    lines = isempty(text) ? String[] : split(text, '\n')
    foreach(println, first(lines, LINE_LIMIT))
    length(lines) <= LINE_LIMIT && return
    path = tempname(; cleanup = false)
    write(path, output)
    println("  $(length(lines) - LINE_LIMIT) lines more in $path")
end

"""
The options and the other arguments of a command. `defaults` has the name and the value of each option, for example
`(; limit = 60)` for `--limit 60`.
"""
function read_options(arguments, defaults)
    options, others, position = Dict{Symbol,Int}(pairs(defaults)), String[], 1
    while position <= length(arguments)
        name = Symbol(chopprefix(arguments[position], "--"))
        if !startswith(arguments[position], "--")
            push!(others, arguments[position])
            position += 1
        elseif haskey(defaults, name) && (value = tryparse(Int, get(arguments, position + 1, ""))) !== nothing && value > 0
            options[name] = value
            position += 2
        else
            println(stderr, "the options are ", join(("--$name <number>" for name in keys(defaults)), ", "))
            exit(2)
        end
    end
    return NamedTuple(options), others
end
