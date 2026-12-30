# Shares the tests of a run between jobs, so that no job needs more than 10 minutes for its tests:
#
#   julia .github/share-work.jl <folder of times> [test-files] <kind>...
#
# `test-files` stands for all test files, and each kind for a random comparison or for a comparison with stock Julia by commands. The output has a line for each job, the
# longest one first. GitHub does not start them in this order. A line has the works of the job, such as `proof:1/2 closures`, and `proof:1/2` is the first of two parts of its rounds.
#
# The folder has the times of the last runs, a file `<run>.tsv` for each one. Its lines are such as `proof	550`: the seconds of all parts of a work together. The median of the
# last five times counts, so one slow machine changes nothing. A work without such a time has the one in `.github/times.tsv`, for example when GitHub gives no answer about the last
# runs. A new work counts 100 s, and the next run knows its time.

# With these seconds as medians, a job ends in 10 minutes also on a machine that needs 15 % more time. GitHub ends a job after 30 minutes, because one machine can be two times slower than another one.
const LONGEST_JOB = 520
# GitHub runs 20 jobs at the same time. So an entry with more jobs has two full rounds of them, and never more. The output has a warning when the work needs more
# than 90 % of their time, so that somebody makes a comparison cheaper before they are full. When they are full, the jobs become longer, and the entry still runs.
const MACHINES, MOST_JOBS = 20, 40
# A job needs about 40 s before its tests, so a shorter job costs more than it gives. A longer part fits badly into the time that a job has left.
const SHORTEST_JOB = LONGEST_PART = 300
const NEW_WORK = 100

"The works and their seconds in the lines of a file."
read_seconds(path) = [string(found[1]) => parse(Int, found[2]) for found in map(line -> match(r"^([a-z-]+)\t(\d+)$", line), eachline(path)) if found !== nothing]

"The median of the last five times of each work in the files of a folder, or its time in `times.tsv`. The number of a run grows, so the last run has the largest one."
function read_times(folder)
    times = Dict{String,Vector{Int}}()
    paths = isdir(folder) ? filter(endswith(".tsv"), readdir(folder; join = true)) : String[]
    for path in sort(paths; by = path -> parse(Int, first(splitext(basename(path)))), rev = true), (work, seconds) in read_seconds(path)
        push!(get!(times, work, Int[]), seconds)
    end
    return merge(Dict(read_seconds(joinpath(@__DIR__, "times.tsv"))), Dict(work => (last_times = sort(first(values, 5)); last_times[cld(length(last_times), 2)]) for (work, values) in times))
end

"The comparisons with stock Julia by commands. Each one makes its rounds in three processes, and has no parts."
list_command_kinds() = [found[1] for found in eachmatch(r"^    ([a-z]+) = \(; file"m, read(joinpath(dirname(@__DIR__), "comparison", "compare.jl"), String))]

"A work, or its parts when it needs more time than a part has."
function split_work(work, seconds, whole_kinds)
    (seconds <= LONGEST_PART || work in whole_kinds) && return [work => seconds]
    count = cld(seconds, LONGEST_PART)
    return ["$work:$part/$count" => cld(seconds, count) for part in 1:count]
end

"Give each part to the job with the least time, the longest part first. Return the works and the seconds of each job."
function fill_jobs(parts, count)
    jobs = [(; works = String[], seconds = Ref(0)) for _ in 1:count]
    for (work, seconds) in parts
        job = argmin(job -> job.seconds[], jobs)
        push!(job.works, work)
        job.seconds[] += seconds
    end
    return [(; job.works, seconds = job.seconds[]) for job in jobs]
end

"The count of jobs for some seconds: at most one job for each machine, or two rounds of them when these jobs would be too long."
choose_job_count(seconds) = seconds <= MACHINES * LONGEST_JOB ? min(cld(seconds, SHORTEST_JOB), MACHINES) : MOST_JOBS

is_too_long(job) = job.seconds > LONGEST_JOB && length(job.works) > 1

"The jobs for some works. No job with two works is longer than `LONGEST_JOB`, unless `MOST_JOBS` jobs are too few. A kind without parts can need more time alone."
function share_works(works, times)
    whole_kinds = list_command_kinds()
    parts = sort!(reduce(vcat, [split_work(work, get(times, work, NEW_WORK), whole_kinds) for work in works]; init = Pair{String,Int}[]); by = last, rev = true)
    isempty(parts) && return fill_jobs(parts, 0)
    count = min(choose_job_count(sum(last, parts)), length(parts))
    while true
        jobs = fill_jobs(parts, count)
        (count >= MOST_JOBS || !any(is_too_long, jobs)) && return sort!(jobs; by = job -> job.seconds, rev = true)
        count += 1
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    times = read_times(first(ARGS))
    jobs = share_works(ARGS[2:end], times)
    foreach(job -> println(join(job.works, ' ')), jobs)
    minutes, most_minutes = cld(sum(job -> job.seconds, jobs; init = 0), 60), div(MOST_JOBS * LONGEST_JOB, 60)
    minutes > 0.9 * most_minutes && println(stderr, "::warning::the tests need $minutes minutes, and $MOST_JOBS jobs have $most_minutes. Make the comparison cheaper that grew the most.")
    isempty(jobs) || println(stderr, length(jobs), " jobs with ", minutes, " minutes of tests. The longest one has ", first(jobs).seconds, " s: ", join(first(jobs).works, ' '),
                             ". New works: ", join(filter(work -> !haskey(times, work), ARGS[2:end]), ' '))
end
