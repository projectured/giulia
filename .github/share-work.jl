# Shares the tests of a run between jobs, so that no job needs more than 10 minutes for its tests, and a run shows a fault early:
#
#   julia .github/share-work.jl <folder of results> <work>...
#
# A work is a test file, a random comparison, or a comparison with stock Julia by commands. The output has a line for each group of jobs, such as
# `first=["test-files:1/12","test-files:2/12 closures"]`. A job has some works, and `test-files:1/12` is the first of twelve parts of the test files. The line `files=` names the files of
# each part, with `;` between two parts. A comparison such as `closures:1/3` has a third of its rounds. The groups:
#
# - `early` has the comparisons by commands. They do not use the build, so they run beside it.
# - `first` has the test files, because most faults are there.
# - `second` has the random comparisons, which wait for the jobs of `first`. When all jobs fit on the machines at the same time, they are in `first`, and nothing waits.
#
# The folder has the results of the last runs, a file `<run>.tsv` for each one. A line starts with its work and ends with the seconds of all its parts together, and the median of the
# last five counts, so one slow machine changes nothing. A work without such a line has the seconds in `.github/times.tsv`, for example when GitHub gives no answer about the last runs. A
# new work counts 100 s, and the next run knows its seconds.

include(joinpath(dirname(@__DIR__), "test", "TestFiles.jl"))

# With these seconds as medians, a job ends in 10 minutes also on a machine that needs 15 % more time. GitHub ends a job after 30 minutes, because one machine can be two times slower than another one.
const LONGEST_JOB = 520
# GitHub runs 20 jobs of the account at the same time, and starts them in an order of its own. A round has 18, because another repository or another entry often has one or two jobs. With
# 20, one job then waits for a machine, and the whole next round waits for this job. An entry with more jobs has two full rounds, and never more. The output has a warning when they are full,
# so that somebody makes a comparison cheaper. The jobs then become longer, and the entry still runs.
const MACHINES, MOST_JOBS = 18, 36
# A job needs about 40 s before its tests, so a shorter job costs more than it gives. A longer part fits badly into the time that a job has left.
const SHORTEST_JOB = LONGEST_PART = 300
const NEW_WORK = 100
# A machine runs the files of a part at the same time. In a complete run, it did 3.4 to 3.9 seconds of files in each second.
const FILES_AT_A_TIME = 3.7
# A machine needs 55 s for the prepared store, as long as for 200 s of files.
const PREPARED_STORE = 200

"The works and their seconds in the lines of a file."
read_seconds(path) = [string(found[1]) => round(Int, parse(Float64, found[2])) for found in map(line -> match(r"^([\w/-]+)\t(?:.*\t)?([\d.]+)$", line), eachline(path)) if found !== nothing]

"The median of the last five times of each work in the files of a folder, or its time in `times.tsv`. The number of a run grows, so the last run has the largest one."
function read_times(folder)
    times = Dict{String,Vector{Int}}()
    paths = isdir(folder) ? filter(endswith(".tsv"), readdir(folder; join = true)) : String[]
    for path in sort(paths; by = path -> parse(Int, first(splitext(basename(path)))), rev = true), (work, seconds) in read_seconds(path)
        push!(get!(times, work, Int[]), seconds)
    end
    return merge(Dict(read_seconds(joinpath(@__DIR__, "times.tsv"))), Dict(work => (last_times = sort(first(values, 5)); last_times[cld(length(last_times), 2)]) for (work, values) in times))
end

"The comparisons with stock Julia by commands. Each one makes its rounds in three processes."
list_command_kinds() = [found[1] for found in eachmatch(r"^    ([a-z]+) = \(; file"m, read(joinpath(dirname(@__DIR__), "comparison", "compare.jl"), String))]

# Of the comparisons by commands, only `library` has parts: almost all of its time goes to its rounds. In the others, the chosen programs need much of it, and one process makes them all.
const COMMAND_KIND_WITH_PARTS = "library"

"""
A work, or its parts when it needs more time than a part has. More parts than machines would give two parts to one machine. Each part of a comparison by commands builds its programs again,
so such a part can be as long as a job.
"""
function split_work(work, seconds, command_kinds)
    longest = work in command_kinds ? LONGEST_JOB : LONGEST_PART
    (seconds <= longest || work in command_kinds && work != COMMAND_KIND_WITH_PARTS) && return [work => seconds]
    count = min(cld(seconds, longest), MACHINES)
    return ["$work:$part/$count" => cld(seconds, count) for part in 1:count]
end

make_jobs(count) = [(; works = String[], seconds = Ref(0)) for _ in 1:count]

"""
Share some test files between parts, so that the parts have about the same seconds: the longest file first, each one to the part with the least seconds. Each machine with a file that
uses the prepared store makes this store, so these files are in one part when they fit there, and in two when they do not. The files of `MEMORY_OF_FILES` come before the other ones, so each
of them has a part of its own while there are enough. Inside a part, the files have the order of `TEST_FILES`.
"""
function share_files(names, times, count)
    parts, get_seconds = make_jobs(count), name -> get(times, name, NEW_WORK)
    names = sort(names; by = get_seconds, rev = true)
    store_files = filter(uses_prepared_store, names)
    fit_together = PREPARED_STORE + sum(get_seconds, store_files; init = 0) <= cld(sum(get_seconds, names), count)
    store_parts = parts[1:min(isempty(store_files) ? 0 : fit_together ? 1 : 2, count)]
    foreach(part -> part.seconds[] += PREPARED_STORE, store_parts)
    memory_files = filter(name -> haskey(MEMORY_OF_FILES, name), setdiff(names, store_files))
    for (some_names, some_parts) in (store_files => store_parts, memory_files => parts, setdiff(names, store_files, memory_files) => parts), name in some_names
        part = argmin(part -> part.seconds[], some_parts)
        push!(part.works, name)
        part.seconds[] += get_seconds(name)
    end
    return [put_apart(intersect(TEST_FILES, part.works, store_files), setdiff(intersect(TEST_FILES, part.works), store_files)) for part in parts]
end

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
    times, names = read_times(first(ARGS)), intersect(TEST_FILES, ARGS[2:end])
    works = [isempty(names) ? [] : ["test-files"]; setdiff(ARGS[2:end], names)]
    # A part has one file or more.
    times["test-files"] = min(round(Int, sum(name -> get(times, name, NEW_WORK), names; init = 0) / FILES_AT_A_TIME), LONGEST_PART * length(names))
    groups = share_works(works, times)
    foreach(((name, jobs),) -> println(name, "=[", join(["\"$(join(job.works, ' '))\"" for job in jobs], ','), ']'), pairs(groups))
    part_count = count(startswith("test-files"), reduce(vcat, [job.works for jobs in groups for job in jobs]; init = String[]))
    println("files=", join(join.(part_count == 0 ? [] : share_files(names, times, part_count), ' '), ';'))
    jobs = sort!(reduce(vcat, groups); by = job -> job.seconds[], rev = true)
    minutes, most_minutes = cld(sum(job -> job.seconds[], jobs; init = 0), 60), div(MOST_JOBS * LONGEST_JOB, 60)
    minutes > most_minutes && println(stderr, "::warning::the tests need $minutes minutes, and $MOST_JOBS jobs have $most_minutes. Make the comparison cheaper that grew the most.")
    isempty(jobs) || println(stderr, length(jobs), " jobs with ", minutes, " minutes of tests: ", join(["$(length(jobs)) $name" for (name, jobs) in pairs(groups)], ", "), ". The longest one has ",
                             first(jobs).seconds[], " s: ", join(first(jobs).works, ' '), ". New works: ", join(filter(work -> !haskey(times, work), [names; works]), ' '))
end
