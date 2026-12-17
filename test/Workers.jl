# Runs jobs in many processes at the same time. Each job has its own limits, and a job that ends in a bad way does not stop the others.
# The processes of the jobs also load this file.

const PROCESS_LIMIT = 8
# A process needs about this much memory, so a machine with less free memory gets fewer processes.
const MEMORY_OF_A_PROCESS = 2^30
const WAIT_FOR_PLACE, INTERVAL = 2.0, 0.02
const SIGNAL_KILL, SIGNAL_SHOW = 9, 10
# The start of the line that a process prints when it ended a piece of its work.
const RESULT_MARK = "#result "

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

find_process_count() = clamp(Int(Sys.free_memory() ÷ MEMORY_OF_A_PROCESS), 1, min(PROCESS_LIMIT, Sys.EFFECTIVE_CPU_THREADS))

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

"""
Run a job in a group of processes of its own. At the end, no process of this group stays. The time limit starts again after each piece
of work that the process ended.
"""
function run_job(job; time_limit, memory_limit)
    start, fault, output, pipe = time(), "", IOBuffer(), Pipe()
    start_of_piece = start
    # The end of this process closes the input of the job, so the job sees it. Through a pipe, also the last line before a crash comes.
    process = open(pipeline(detach(job.command); stdout = pipe, stderr = pipe), "w")
    group = getpid(process)
    close(pipe.in)
    reading = @async for line in eachline(pipe; keep = true)
        write(output, line)
        startswith(line, RESULT_MARK) && (start_of_piece = time())
    end
    get_output() = String(take!(copy(output)))
    has_ended(seconds) = timedwait(() -> process_exited(process), seconds; pollint = INTERVAL) == :ok
    while !has_ended(0.1)
        if time() - start_of_piece > time_limit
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

"""
How a piece of work ended. `text` is what the process said about it. When the process ended before that, `fault` and `places` say why, as
in `JobResult`. `output` is what the process printed during this piece.
"""
struct PieceResult
    name::String
    text::String
    fault::String
    places::Vector{String}
    output::String
end

"""
Do pieces of work in many processes, and call `show_result` with the result of each piece. A process gets at most `piece_count` pieces, and
`make_command` makes its command from them. When a process ends in a piece, another process does the pieces after it.
"""
run_pieces(show_result, make_command, pieces; piece_count, process_count = find_process_count(), limits...) =
    asyncmap(collect(Iterators.partition(pieces, piece_count)); ntasks = process_count) do some_pieces
        while !isempty(some_pieces)
            result = run_job(Job(join(some_pieces, ' '), make_command(some_pieces)); limits...)
            results = split_pieces(result, some_pieces)
            foreach(show_result, results)
            some_pieces = some_pieces[length(results)+1:end]
        end
    end

"The results of the pieces that a process did. When it did not end well, the last one has the fault."
function split_pieces((; fault, places, output), pieces)
    results, start = PieceResult[], 1
    for found in eachmatch(Regex("^$RESULT_MARK(\\S+): (.*)\\n", "m"), output)
        push!(results, PieceResult(found[1], found[2], "", String[], output[start:prevind(output, found.offset)]))
        start = found.offset + ncodeunits(found.match)
    end
    isempty(fault) && length(results) == length(pieces) && return results
    # The end of a process can fail after its last piece.
    length(results) == length(pieces) && pop!(results)
    isempty(fault) && (fault = "the process ended before the piece")
    return push!(results, PieceResult(string(pieces[length(results)+1]), "", fault, places, output[start:end]))
end

"Say in the process of a job that a piece of its work has ended."
function print_result(name, text)
    write(stdout, "\n$RESULT_MARK$name: $text\n")
    flush(stdout)
end

"""
Watch the input of this process, which is a job. A line asks where each task is, also one that waits. The end of the input is the end of the
command that started this process, and then nobody needs this process and those that it started.
"""
watch_input() = Threads.@spawn begin
    while !eof(stdin)
        readline(stdin)
        @ccall jl_print_task_backtraces(false::Cint)::Cvoid
    end
    send_signal(getpid(), SIGNAL_KILL)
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
        (isempty(status) || isempty(memory)) && continue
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

# The files whose lines say nothing about the place of a fault.
const OWN_FILES = r"/share/julia/|/run-test-file\.jl|/run-comparisons\.jl|/test/Workers\.jl"

"The lines in the calls that Julia prints, such as `Merge.jl:41`, without those of Julia itself and of the files that run the jobs."
find_places(output) = unique!([basename(found[1]) * ":" * found[2] for found in eachmatch(r" at (/[^:\n]+\.jl):(\d+)", split_output(output)[2])
                               if !occursin(OWN_FILES, found[1])])

"The output of a job, and the calls that Julia printed after it."
function split_output(output)
    found = findfirst(START_OF_CALLS, "\n" * output)
    return found === nothing ? (output, "") : (output[1:prevind(output, first(found))], output[first(found):end])
end

const FRAME_LIMIT = 8

"The lines of the text of an error. Each call that is not of Julia itself has one line."
function shorten_frames(text)
    lines = split(text, '\n')
    start = something(findfirst(line -> strip(line) == "Stacktrace:", lines), length(lines) + 1)
    frames = String[]
    for index in start+1:length(lines)-1
        call, place = match(r"^\s*\[\d+\] (.*)$", lines[index]), match(r"^\s*@ .*/([^/]+\.jl:\d+)", lines[index+1])
        call === nothing || place === nothing || occursin(OWN_FILES, lines[index+1]) || push!(frames, "  in $(first(call[1], 100)) at $(place[1])")
    end
    return [lines[1:start-1]; first(frames, FRAME_LIMIT)]
end

const LINE_LIMIT, WIDTH_LIMIT = 50, 200

"Print what a job or a piece printed, without the calls that Julia shows. A long text stays in a file, and only the start of it and of its lines is printed."
function show_output(output)
    text = rstrip(first(split_output(output)))
    lines = isempty(text) ? String[] : split(text, '\n')
    shown_lines = [length(line) > WIDTH_LIMIT ? first(line, WIDTH_LIMIT) * " …" : line for line in first(lines, LINE_LIMIT)]
    foreach(println, shown_lines)
    shown_lines == lines && return
    path = tempname(; cleanup = false)
    write(path, output)
    println("  all $(length(lines)) lines are in $path")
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
