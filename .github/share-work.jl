# Shares the tests of a run between jobs, so that no job needs more than 10 minutes for its tests, and a run shows a fault early:
#
#   julia .github/share-work.jl <folder of times> [test-files] <kind>...
#
# `test-files` stands for all test files, and each kind for a random comparison or for a comparison with stock Julia by commands. The output has a line for each group of jobs, such
# as `first=["test-files:1/12","test-files:2/12 closures"]`. A job has some works, and `test-files:1/12` is the first of twelve parts of its files or rounds. The groups:
#
# - `early` has the comparisons by commands. They do not use the build, so they run beside it.
# - `first` has the test files, because most faults are there.
# - `second` has the random comparisons, which wait for the jobs of `first`. When all jobs fit on the machines at the same time, they are in `first`, and nothing waits.
#
# The folder has the times of the last runs, a file `<run>.tsv` for each one. Its lines are such as `proof	550`: the seconds of all parts of a work together. The median of the
# last five times counts, so one slow machine changes nothing. A work without such a time has the one in `.github/times.tsv`, for example when GitHub gives no answer about the last
# runs. A new work counts 100 s, and the next run knows its time.

# With these seconds as medians, a job ends in 10 minutes also on a machine that needs 15 % more time. GitHub ends a job after 30 minutes, because one machine can be two times slower than another one.
const LONGEST_JOB = 520
# GitHub runs 20 jobs of the account at the same time, and starts them in an order of its own. A round has 18, because another repository or another entry often has one or two jobs. With
# 20, one job then waits for a machine, and the whole next round waits for this job. An entry with more jobs has two full rounds, and never more. The output has a warning when they are full,
# so that somebody makes a comparison cheaper. The jobs then become longer, and the entry still runs.
const MACHINES, MOST_JOBS = 18, 36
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

make_jobs(count) = [(; works = String[], seconds = Ref(0)) for _ in 1:count]

is_too_long(job) = job.seconds[] > LONGEST_JOB && length(job.works) > 1

"""
Give each part to the job of a group with the least time, the longest part first. A part that makes a job too long goes to the next group that has room for it. When no group has room, the
shortest job of all takes it. Return the groups.
"""
function fill_groups!(groups, parts)
    for (work, seconds) in parts
        shortest_jobs = [argmin(job -> job.seconds[], jobs) for jobs in groups if !isempty(jobs)]
        place = findfirst(job -> isempty(job.works) || job.seconds[] + seconds <= LONGEST_JOB, shortest_jobs)
        job = place === nothing ? argmin(job -> job.seconds[], shortest_jobs) : shortest_jobs[place]
        push!(job.works, work)
        job.seconds[] += seconds
    end
    return groups
end

"The jobs of one group for some parts: about 300 s for each job, and more jobs when one would be too long, but not more than `most`."
function share_parts(parts, most)
    isempty(parts) && return make_jobs(0)
    least = min(cld(sum(last, parts), SHORTEST_JOB), length(parts), most)
    for count in least:most
        jobs = only(fill_groups!([make_jobs(count)], parts))
        (count == most || !any(is_too_long, jobs)) && return jobs
    end
end

"The groups of jobs for some works. No job with two works is longer than `LONGEST_JOB`, unless `MOST_JOBS` jobs have no more room. A kind without parts can need more time alone."
function share_works(works, times)
    command_kinds = list_command_kinds()
    make_parts(works) = sort!(reduce(vcat, [split_work(work, get(times, work, NEW_WORK), command_kinds) for work in works]; init = Pair{String,Int}[]); by = last, rev = true)
    commands, files = make_parts(filter(in(command_kinds), works)), make_parts(filter(==("test-files"), works))
    others = make_parts(filter(work -> work != "test-files" && !(work in command_kinds), works))
    early = share_parts(commands, div(MACHINES, 2))
    # In a job with test files, they come first too.
    first = share_parts([files; others], MACHINES - length(early))
    any(is_too_long, first) || return (; early, first, second = make_jobs(0))
    first = share_parts(files, MACHINES)
    early, second = make_jobs(min(MACHINES - length(first), length(commands))), make_jobs(min(MOST_JOBS - MACHINES, length(others)))
    fill_groups!([early, second, first], commands)
    fill_groups!([second, first], others)
    return (; early, first, second)
end

if abspath(PROGRAM_FILE) == @__FILE__
    times = read_times(first(ARGS))
    groups = share_works(ARGS[2:end], times)
    foreach(((name, jobs),) -> println(name, "=[", join(["\"$(join(job.works, ' '))\"" for job in jobs], ','), ']'), pairs(groups))
    jobs = sort!(reduce(vcat, groups); by = job -> job.seconds[], rev = true)
    minutes, most_minutes = cld(sum(job -> job.seconds[], jobs; init = 0), 60), div(MOST_JOBS * LONGEST_JOB, 60)
    minutes > most_minutes && println(stderr, "::warning::the tests need $minutes minutes, and $MOST_JOBS jobs have $most_minutes. Make the comparison cheaper that grew the most.")
    isempty(jobs) || println(stderr, length(jobs), " jobs with ", minutes, " minutes of tests: ", join(["$(length(jobs)) $name" for (name, jobs) in pairs(groups)], ", "), ". The longest one has ",
                             first(jobs).seconds[], " s: ", join(first(jobs).works, ' '), ". New works: ", join(filter(work -> !haskey(times, work), ARGS[2:end]), ' '))
end
