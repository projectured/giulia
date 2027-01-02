# Runs jobs in many processes at the same time. Each job has its own limits, and a job that ends in a bad way does not stop the others.
# The processes of the jobs also load this file.

include("Depot.jl")
include("ProcessFolder.jl")

const PROCESS_LIMIT = 8
# A process needs about this much memory, so a machine with less free memory gets fewer processes.
const MEMORY_OF_A_PROCESS = 2^30
const WAIT_FOR_PLACE, WAIT_FOR_ROOM, WAIT_AFTER_SIGNAL, INTERVAL = 2.0, 60.0, 10.0, 0.02
const SIGNAL_KILL, SIGNAL_SHOW, SIGNAL_TERMINATE = 9, 10, 15
const OUTPUT_LIMIT = 100 * 2^20
# The start of the line that a process prints when it ended a piece of its work.
const RESULT_MARK = "#result "
# The start of the line with which a process says that it skipped a test, and why.
const SKIP_MARK = "  skipped: "

"A command with the name that the answer has for it. `own_memory` in bytes and `own_instructions` are what this job can use when the limit of all jobs is smaller."
struct Job
    name::String
    command::Cmd
    own_memory::Int
    own_instructions::Int
    Job(name, command; own_memory = 0, own_instructions = 0) = new(name, command, own_memory, own_instructions)
end

"""
How a job ended. `fault` is empty when the exit code is 0. `places` holds the lines that ran when the job reached its time limit or crashed, with
the line of the last call first. `memory` is the most memory that the processes of the job had without files, in bytes. A page that they share
counts one time. `instructions` is the count of the instructions in user mode of the processes of the job that ended before the job, or `nothing`
when this machine can not count them. `old_faults` has the fault of each try before the last one, and all but `memory` is from the last try.
"""
struct JobResult
    job::Job
    fault::String
    places::Vector{String}
    output::String
    time::Float64
    memory::Int
    instructions::Union{Int,Nothing}
    old_faults::Vector{String}
end

# How a job ends when the memory of the machine is full: the system ends it, or a program that guards the memory, such as `earlyoom`. The runner itself never sends SIGTERM.
const ENDED_BY_SYSTEM = "ended by the system, as it does when the memory is full"
const ENDED_BY_GUARD = "ended with the signal $SIGNAL_TERMINATE, as a program that guards the memory does"
const FAULTS_OF_FULL_MEMORY = (ENDED_BY_SYSTEM, ENDED_BY_GUARD)
const ENDED_BY_TIME = "the time of all jobs ended"

"The command that starts Julia with the packages of a project."
make_julia_command(project = Base.active_project()) = `$(Base.julia_cmd()) --startup-file=no --threads=2 --gcthreads=1 --project=$project`

"Build the package in a process of its own, so that its time belongs to no job."
build_package() = success(pipeline(`$(make_julia_command()) -e "import Giulia"`; stdout, stderr)) || error("the package has no build")

find_process_count(memory = MEMORY_OF_A_PROCESS) = clamp(Int(Sys.free_memory() ÷ memory), 1, min(PROCESS_LIMIT, Sys.EFFECTIVE_CPU_THREADS))

"""
Run jobs, and call `show_result` with the result of each one when it ends. Return the results in the order of the jobs. `memory_limit` is in
bytes, and it counts the memory of the processes of a job without files. `instruction_limit` counts the instructions in user mode of the
processes of a job, and a job over it did not pass. The first run of new code also pays for the work of Julia to compile it, so a job over this limit runs one more time, and this
run counts.
"""
run_jobs(show_result, jobs; process_count = find_process_count(), time_limit = 60, memory_limit = 3 * 2^30, instruction_limit = typemax(Int)) =
    asyncmap(jobs; ntasks = process_count) do job
        result = run_job(job; time_limit, memory_limit, instruction_limit)
        endswith(result.fault, " G instructions") && (result = run_job(job; time_limit, memory_limit, instruction_limit))
        show_result(result)
        return result
    end

"""
Run a job in a group of processes of its own, with a folder of its own for temporary files. At the end, no process of this group stays, and no file in this folder.
The time limit starts again after each piece of work that the process ended. When the memory is full, another process can be the one that fills it, so the job gets two more tries.
"""
function run_job(job; limits...)
    result = try_job(job; limits...)
    for _ in 1:2
        result.fault in FAULTS_OF_FULL_MEMORY || break
        timedwait(() -> Sys.free_memory() > 2 * result.memory, WAIT_FOR_ROOM)
        result = try_job(job, [result.old_faults; result.fault], result.memory; limits...)
    end
    return result
end

"Run a job one time, and stop it at `end_time`. `memory` is the most memory that it had in the tries before."
function try_job(job, old_faults = String[], memory = 0; time_limit, memory_limit, instruction_limit = typemax(Int), end_time = Inf)
    start, fault, output, pipe = time(), "", IOBuffer(), Pipe()
    start_of_piece = start
    memory_limit, instruction_limit = max(memory_limit, job.own_memory), max(instruction_limit, job.own_instructions)
    folder = make_process_folder()
    # The end of this process closes the input of the job, so the job sees it. Through a pipe, also the last line before a crash comes.
    process = open(pipeline(detach(make_stopped_command(addenv(job.command, "TMPDIR" => folder))); stdout = pipe, stderr = pipe), "w")
    group = getpid(process)
    push!(GROUPS_OF_JOBS, group)
    close(pipe.in)
    counter = prepare_job_process(group)
    # Julia prints the signal that ends it, with its own number, because a process that the job started can print one too. After a signal of another process, such as SIGTERM, it then runs the
    # actions of `atexit`. One of them can end the process with an exit code. Or it needs a compile while the thread that runs it is in another compile, and then it waits without an end.
    signal, time_of_signal, start_of_signal = 0, Inf, "[$group] signal "
    reading = @async for line in eachline(pipe; keep = true)
        write(output, line)
        startswith(line, RESULT_MARK) && (start_of_piece = time())
        startswith(line, start_of_signal) && (signal = parse(Int, match(r"^\d+", chopprefix(line, start_of_signal)).match))
        signal == 0 || (time_of_signal = time())
    end
    get_output() = String(take!(copy(output)))
    has_ended(seconds) = timedwait(() -> process_exited(process), seconds; pollint = INTERVAL) == :ok
    while !has_ended(0.1)
        time() - time_of_signal > WAIT_AFTER_SIGNAL && break
        # A process can fill much memory in the time for which the table of the groups holds.
        memory = max(memory, get(get_memory_of_groups(), group, 0), something(read_memory(group), 0))
        if time() - start_of_piece > time_limit
            fault = "over the limit of $time_limit s"
            send_signal(group, SIGNAL_SHOW)
            has_ended(WAIT_FOR_PLACE / 2)
            # The signal shows only what runs. The input asks the job for the tasks that wait, and the job can answer when a thread is free.
            isempty(find_places(get_output())) && (ask_for_waiting_tasks(process); has_ended(WAIT_FOR_PLACE / 2))
        elseif memory > memory_limit
            fault = "over the limit of $(memory_limit ÷ 2^20) MB of memory"
        elseif position(output) > OUTPUT_LIMIT
            fault = "over the limit of $(OUTPUT_LIMIT ÷ 2^20) MB of output"
        elseif time() > end_time
            fault = ENDED_BY_TIME
        end
        isempty(fault) || break
    end
    send_signal(group, SIGNAL_KILL)
    wait(process)
    delete!(GROUPS_OF_JOBS, group)
    # A process that left its group can hold the pipe.
    timedwait(() -> istaskdone(reading), WAIT_FOR_PLACE; pollint = INTERVAL)
    if isempty(fault) && !success(process)
        signal == 0 && (signal = process.termsignal)
        fault = signal == 0 ? "failed" : signal == SIGNAL_KILL ? ENDED_BY_SYSTEM : signal == SIGNAL_TERMINATE ? ENDED_BY_GUARD : "ended with the signal $signal"
    end
    close(pipe)
    # A process of the group can still write a file until the signal ends it.
    timedwait(() -> remove_folder(folder), WAIT_FOR_PLACE; pollint = INTERVAL)
    instructions = read_instruction_count!(counter)
    if isempty(fault) && instructions !== nothing && instructions > instruction_limit
        fault = "over the limit of $(instruction_limit ÷ 10^9) G instructions"
    end
    return JobResult(job, fault, isempty(fault) ? String[] : find_places(get_output()), get_output(), time() - start, memory, instructions, old_faults)
end

"The command of a job, behind a shell that stops itself first, so that `prepare_job_process` can prepare the process before the command runs in it."
make_stopped_command(command::Cmd) = Cmd(`sh -c "kill -STOP \$\$ && exec \"\$@\"" sh $(command.exec)`; env = command.env, dir = command.dir)

"""
Switch off the report that the system writes of a crash, for a process and for each one that it starts. The end of a process waits for this report, which can take
many seconds when the system gives it to a program (`core_pattern`). Then only the limit 1 of the size of the report switches it off, and 0 does not.
"""
function switch_off_crash_report(process_id)
    core, limits = Cint(4), Ref((UInt64(0), UInt64(0)))             # `RLIMIT_CORE` of Linux, and the limit of now and the highest one
    @ccall(prlimit(process_id::Cint, core::Cint, C_NULL::Ptr{Cvoid}, limits::Ptr{Cvoid})::Cint) == 0 || return
    limits[] = (min(1, limits[][2]), limits[][2])
    @ccall prlimit(process_id::Cint, core::Cint, limits::Ptr{Cvoid}, C_NULL::Ptr{Cvoid})::Cint
    return
end

"Let the system end a process, and each one that it starts later, before the others when the memory is full."
function offer_to_system(process_id)
    try
        write("/proc/$process_id/oom_score_adj", "1000")
    catch exception
        exception isa SystemError || rethrow()
    end
    return
end

"""
Prepare the first process of a job, which stopped itself, and let it go on. When the memory is full, the system ends this process before the
command that has the results. A counter counts the instructions of the process and of each thread and process that it starts. Return the
counter, or `nothing` when the process ended before its stop or this machine can not count.
"""
function prepare_job_process(process_id)
    timedwait(() -> read_process_state(process_id) in ('T', 'Z', 'X', nothing), WAIT_FOR_ROOM; pollint = INTERVAL / 4)
    read_process_state(process_id) == 'T' || return nothing
    switch_off_crash_report(process_id)
    offer_to_system(process_id)
    counter = open_instruction_counter(process_id)
    @ccall kill(process_id::Cint, SIGNAL_CONTINUE::Cint)::Cint
    return counter
end

"The state of a process, as the letter of `/proc/<process>/stat`: `T` when it stopped, `Z` when it ended. `nothing` when it is gone."
function read_process_state(process_id)
    status = read_process_file(process_id, "stat")
    name_end = findlast(')', status)
    return name_end === nothing || name_end + 2 > ncodeunits(status) ? nothing : status[name_end+2]
end

"""
The layout of `perf_event_attr` of Linux in its first version, which has 64 bytes. The counter counts the instructions in user mode (`event` 1 of
`kind` 0), of each thread and process that the process starts after the counter opened (`flags` 2), without those of the system (`flags` 32 and 64).
"""
struct CounterAttributes
    kind::UInt32
    size::UInt32
    event::UInt64
    sample_period::UInt64
    sample_kind::UInt64
    read_form::UInt64
    flags::UInt64
    wakeup_events::UInt32
    breakpoint_kind::UInt32
    event_extension::UInt64
end

const SYSCALL_OPEN_COUNTER, CLOSE_ON_EXEC = 298, 8
const SIGNAL_CONTINUE = 18

"Open a counter of the instructions in user mode of a process. Return its file descriptor, or `nothing` when this machine can not count."
function open_instruction_counter(process_id)
    attributes = Ref(CounterAttributes(0, sizeof(CounterAttributes), 1, 0, 0, 0, 2 | 32 | 64, 0, 0, 0))
    descriptor = @ccall syscall(SYSCALL_OPEN_COUNTER::Clong; attributes::Ptr{CounterAttributes}, process_id::Cint, (-1)::Cint, (-1)::Cint,
                                CLOSE_ON_EXEC::Culong)::Clong
    return descriptor < 0 ? nothing : Cint(descriptor)
end

"The count of a counter of `open_instruction_counter`, and close it. A count needs the end of the processes that it counts."
function read_instruction_count!(counter)
    counter === nothing && return nothing
    count = Ref{UInt64}(0)
    size = @ccall read(counter::Cint, count::Ptr{UInt64}, sizeof(UInt64)::Csize_t)::Cssize_t
    @ccall close(counter::Cint)::Cint
    return size == sizeof(UInt64) ? Int(count[]) : nothing
end

"Ask a job for its tasks that wait. A job that ended in the meantime closed its input, and its output already has what it said."
function ask_for_waiting_tasks(process)
    try
        println(process)
    catch error
        error isa Base.IOError || rethrow()
    end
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
`make_command` makes its command from them. When a process ends in a piece, another process does the pieces after it. At `end_time`, the pieces that
still run stop, and they and the ones that did not start have no result. Return the results of the processes, in the order of their ends.
"""
function run_pieces(show_result, make_command, pieces; piece_count, process_count = find_process_count(), end_time = Inf, limits...)
    process_results = JobResult[]
    asyncmap(collect(Iterators.partition(pieces, piece_count)); ntasks = process_count) do some_pieces
        while !isempty(some_pieces) && time() < end_time
            result = run_job(Job(join(some_pieces, ' '), make_command(some_pieces)); end_time, limits...)
            push!(process_results, result)
            results = split_pieces(result, some_pieces)
            foreach(show_result, results)
            some_pieces = some_pieces[length(results)+1:end]
        end
    end
    return process_results
end

"The results of the pieces that a process did. When it did not end well, the last one has the fault. The end of the time is no fault of a piece."
function split_pieces((; fault, places, output), pieces)
    results, start = PieceResult[], 1
    for found in eachmatch(Regex("^$RESULT_MARK(\\S+): (.*)\\n", "m"), output)
        push!(results, PieceResult(found[1], found[2], "", String[], output[start:prevind(output, found.offset)]))
        start = found.offset + ncodeunits(found.match)
    end
    (fault == ENDED_BY_TIME || isempty(fault) && length(results) == length(pieces)) && return results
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
# The groups of the jobs that run. The table reads the memory only of their processes, because that read takes about 0.4 ms for each process.
const GROUPS_OF_JOBS = Set{Int}()

"The memory of the processes of each group of a job, as `read_memory` counts it, in bytes. All jobs use one table, which is at most half a second old."
function get_memory_of_groups()
    time() - MEMORY_OF_GROUPS[].time < 0.5 && return MEMORY_OF_GROUPS[].sizes
    sizes = Dict{Int,Int}()
    for name in filter(name -> all(isdigit, name), readdir("/proc"))
        (; parent, group) = @something read_process_relations(name) continue
        group in GROUPS_OF_JOBS && !is_same_memory(parent, parse(Int, name)) || continue
        sizes[group] = get(sizes, group, 0) + something(read_memory(name), 0)
    end
    MEMORY_OF_GROUPS[] = (; time = time(), sizes)
    return sizes
end

# `kcmp` and `KCMP_VM` of Linux.
const SYSCALL_COMPARE_PROCESSES, COMPARE_MEMORY = 312, 1

"The parent and the group of a process, or `nothing` when the process has ended."
function read_process_relations(process)
    status = read_process_file(process, "stat")
    isempty(status) && return nothing
    # The name of the program is in parentheses, and it can hold spaces.
    _, parent, group = split(status[findlast(')', status)+1:end])
    return (; parent = parse(Int, parent), group = parse(Int, group))
end

"""
Whether two processes use one memory. Julia starts a program with `vfork`, so the new process uses the memory of its parent until it has its own program, and
`/proc` shows the whole memory for both. The system call `kcmp` compares them. When the system can not compare, the answer is `false`.
"""
is_same_memory(process, other_process) =
    @ccall(syscall(SYSCALL_COMPARE_PROCESSES::Clong; process::Cint, other_process::Cint, COMPARE_MEMORY::Cint, 0::Culong, 0::Culong)::Clong) == 0

"""
The memory of a process that holds no file, in bytes, or `nothing` when the process has ended. A page that processes share, as a fork shares the pages
of its parent until one of them writes the page, counts for each of them with the part of one process.
"""
function read_memory(process)
    found = match(r"^Pss_Anon:\s+(\d+) kB"m, read_process_file(process, "smaps_rollup"))
    return isnothing(found) ? nothing : parse(Int, found[1]) * 1024
end

# What Julia prints before the calls of each thread or task: after a crash, for `SIGNAL_SHOW`, and for the input of a job.
const START_OF_CALLS = r"\n=+\nInformation request received|\n(Fault at memory address.*\n)?\n*\[\d+\] signal \d+|\n?thread \(\d+\) \+\+ Task backtraces"

# The files whose lines say nothing about the place of a fault.
const OWN_FILES = r"/share/julia/|/run-test-file\.jl|/run-comparisons\.jl|/test/Workers\.jl"

"The lines in the calls that Julia prints, such as `Merge.jl:41`, without those of Julia itself and of the files that run the jobs."
find_places(output) = unique!([basename(found[1]) * ":" * found[2] for found in eachmatch(r" at (/[^:\n]+(?:\.gl|\.jl)):(\d+)", split_output(output)[2])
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
        call, place = match(r"^\s*\[\d+\] (.*)$", lines[index]), match(r"^\s*@ .*/([^/]+(?:\.gl|\.jl):\d+)", lines[index+1])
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
The items of a part, such as `2/3` for the second of three parts: the test files of a machine, or the seeds of a comparison. Of three parts, each one takes
each third item, so all of them get some of the long files, which come first. Stop the command when the text is no part, or when the part has no item.
"""
function select_part(items, text)
    number, count = read_part(items, text)
    return items[number:count:end]
end

"The number of a part and the count of the parts. Stop the command when the text is no part, or when the part has no item."
function read_part(items, text)
    found = match(r"^(\d+)/(\d+)$", text)
    number, count = found === nothing ? (0, 1) : parse.(Int, (found[1], found[2]))
    1 <= number <= min(count, length(items)) || (println(stderr, "$text is no part of $(length(items)) files or rounds. A part is a text such as 2/3"); exit(2))
    return number, count
end

"""
The options and the other arguments of a command. `defaults` has the name and the value of each option, for example
`(; limit = 60)` for `--limit 60`. The value of an option is a number above 0, or a text when its default is a text. An option with the default `false`
has no value, and it is `true` when it is there. A `--` is only there for the reader.
"""
function read_options(arguments, defaults)
    options, others, position = Dict{Symbol,Any}(pairs(defaults)), String[], 1
    while position <= length(arguments)
        argument = arguments[position]
        name, text = Symbol(chopprefix(argument, "--")), get(arguments, position + 1, "")
        position += 1
        argument == "--" && continue
        startswith(argument, "--") || (push!(others, argument); continue)
        get(defaults, name, nothing) isa Bool && (options[name] = true; continue)
        value = !haskey(defaults, name) ? nothing : defaults[name] isa String ? text : tryparse(Int, text)
        if value === nothing || value == "" || value isa Int && value < 1
            println(stderr, "the options are ", join(("--$name$(value isa Bool ? "" : value isa String ? " <text>" : " <number>")" for (name, value) in pairs(defaults)), ", "))
            exit(2)
        end
        options[name] = value
        position += 1
    end
    return NamedTuple(options), others
end
