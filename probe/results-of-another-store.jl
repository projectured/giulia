# How large are the results of the tests of a program in a stream between two stores, and what do they cost? Part 2 of step 1 of
# plan/pending/the-test-results-go-with-a-version.md.
#
#   julia --project probe/results-of-another-store.jl make <folder> [<functions, 10000>] [<tests, 2000>]
#   julia --project probe/results-of-another-store.jl test <folder> [<runs, 5>]
#   julia --project probe/results-of-another-store.jl edits <folder> [<edits, 40>]
#   julia --project probe/results-of-another-store.jl hash <folder> [<runs, 5>]
#
# `make` gives the program to the server in the language in `<folder>/alice`, and brings it through git into `<folder>/bob`. The functions stand in
# trees of 1,000, so a function reaches the functions under it. One test in 100 calls the first function of a tree, one in 10 reaches about 125 functions, and
# each other one reaches from 1 to about 60. The code of a function has about the size of one of the compiler.
#
# `test` times the first `giulia test` in three copies of the store of bob: as it is, with the results of alice, and with the results and the code of alice. No
# server can bring results today, so the probe writes the rows of alice into the store of bob, with the numbers of bob. `edits` changes one function of alice
# after the other, and counts what a copy after each edit brings. `hash` times the hash of the code texts, in the language.
#
# Build the server first: julia --project server/build.jl

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))
load_helpers("LanguageRun", "LanguageText")
using Giulia: close_database!, open_database, run_commands!, run_query!
using Random: Xoshiro

const PROJECT = dirname(@__DIR__)
const MODE, FOLDER = ARGS[1], abspath(ARGS[2])
get_argument(index, default) = length(ARGS) >= index ? parse(Int, ARGS[index]) : default
const TREE_SIZE = 1000

get_median(values) = sort(values)[cld(length(values), 2)]
show_spread(values; digits = 1) = "$(round(get_median(values); digits)) ($(round(minimum(values); digits)) to $(round(maximum(values); digits)))"

# --------------------------------------------------------------------------------------------------------------------------- the program

"A function of a tree. `places` has the numbers of the functions that it calls, and `extra` is a number that an edit changes."
function make_function_text(number, extra = number)
    tree, place = divrem(number - 1, TREE_SIZE)
    called = [tree * TREE_SIZE + next for next in (2place + 2, 2place + 3) if next <= TREE_SIZE]
    return """
        function work_$number(x::Int)
            total = x
            for index in 1:3
                if rem(total + index, 7) < 3
                    total = total + index * $extra
                else
                    total = xor(total, index + $number)
                end
            end
            values = [total, x, $number]
            for value in values
                total = total + value
            end
            return (total$(join(" + work_$other(x)" for other in called))) & 1048575
        end
        """
end

function make_program_text(function_count, test_count)
    random = Xoshiro(1)
    tests = map(1:test_count) do index
        tree = TREE_SIZE * rand(random, 0:function_count÷TREE_SIZE-1)
        places = index % 100 == 0 ? [1] : index % 10 == 0 ? [rand(random, 8:15)] : rand(random, 60:TREE_SIZE, rand(random, 1:4))
        "function test_$index()\n    return $(join(("work_$(tree + place)($index)" for place in places), " + ")) >= 0\nend\n"
    end
    return join(make_function_text(number) for number in 1:function_count) * join(tests)
end

# ---------------------------------------------------------------------------------------------------------------------------- the server

"Call a function with a server of a folder, and with its process."
function with_server_of(action, folder)
    process = open(pipeline(`$(joinpath(PROJECT, "build", "giulia")) start $folder`; stderr))
    try
        startswith(readline(process), "The server is ready.") || error("the server did not start")
        return action(process)
    finally
        kill(process)
        wait(process)
    end
end

function run_command(folder, arguments...; input = "")
    answer = IOBuffer()
    run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(arguments))`); stdin = IOBuffer(input), stdout = answer))
    return String(take!(answer))
end

function read_program_number(answer)
    found = match(r"^\{\"program\": (\d+)", answer)
    found === nothing && error(first(answer, 1000))
    return found[1]
end

count_in_list(answer, name) = (list = match(Regex("\"$name\": \\[([^\\]]*)\\]"), answer)[1]; isempty(list) ? 0 : count("\", \"", list) + 1)

run_git(folder, arguments...) = run(pipeline(addenv(`git -C $folder $(collect(String, arguments))`, "GIT_AUTHOR_NAME" => "agent", "GIT_AUTHOR_EMAIL" => "agent",
                                                    "GIT_COMMITTER_NAME" => "agent", "GIT_COMMITTER_EMAIL" => "agent"); stdout = devnull))

"The time of an action, printed with a name."
function time_step(action, name)
    time = @elapsed result = action()
    println(name, ": ", round(time; digits = 1), " s")
    return result
end

function make_stores(function_count, test_count)
    alice, bob, files = joinpath.(FOLDER, ("alice", "bob", "files"))
    foreach(mkpath, (alice, bob, files))
    text = make_program_text(function_count, test_count)
    write(joinpath(FOLDER, "functions"), string(function_count))
    with_server_of(alice) do _
        answer = time_step(() -> run_command(alice, "set", "main", "--from", "1"; input = text), "`set` of alice")
        write(joinpath(FOLDER, "program"), read_program_number(answer))
        run_git(files, "init", "-q")
        time_step(() -> run_command(alice, "save", "main", files), "`save` of alice")
        run_git(files, "add", "-A")
        run_git(files, "commit", "-q", "-m", "program")
    end
    with_server_of(bob) do _
        answer = time_step(() -> run_command(bob, "load", files, "main"), "`load` of bob")
        occursin("\"commits\"", answer) || error(first(answer, 1000))
    end
end

"Copy the folder of a stopped server, without its socket."
function copy_store(from, to)
    rm(to; recursive = true, force = true)
    mkpath(to)
    foreach(name -> cp(joinpath(from, name), joinpath(to, name)), filter(!=("socket"), readdir(from)))
    return to
end

"Call a function with the database of a store."
function with_database(action, folder)
    database = open_database(joinpath(folder, "store.sqlite"))
    try
        return action(database)
    finally
        close_database!(database)
    end
end

# A row holds a list of numbers with 4 bytes for each one.
read_numbers(hex) = Int.(reinterpret(Int32, hex2bytes(hex)))
write_hex(numbers) = bytes2hex(reinterpret(UInt8, Vector{Int32}(numbers)))
read_one(database, query, parameters...) = only(only(run_query!(database, query, parameters...)))

"""
The results of a store: the number of the code text of the test, the names of the slots that ran, the numbers of the machine and of the code texts, and
the outcome. `store` is the name of the database in a query.
"""
function read_results(database, store = "main")
    rows = run_query!(database, "SELECT test, hex(slots), hex(codes), outcome FROM $store.runs JOIN $store.results ON run = number ORDER BY number")
    return [(; test, slots = read_numbers(slots), codes = read_numbers(codes), outcome) for (test, slots, codes, outcome) in rows]
end

# ----------------------------------------------------------------------------------------------------------------------- the first `test`

"Write the results of the store of alice into a copy of the store of bob, with the numbers of bob."
function bring_results(alice, bob)
    with_database(bob) do database
        run_commands!(database, "ATTACH DATABASE '$(joinpath(alice, "store.sqlite"))' AS alice; BEGIN")
        results = read_results(database, "alice")
        needed = sort!(unique([number for result in results for number in Iterators.flatten((result.test, result.slots, result.codes))]))
        run_commands!(database, "CREATE TEMP TABLE needed (number INTEGER PRIMARY KEY)")
        foreach(number -> run_query!(database, "INSERT INTO needed VALUES (?)", number), needed)
        run_commands!(database, "INSERT INTO main.texts (hash, text) SELECT hash, text FROM alice.texts AS other WHERE number IN (SELECT number FROM needed)
                                 AND NOT EXISTS (SELECT 1 FROM main.texts AS own WHERE own.hash = other.hash AND own.text = other.text)")
        numbers = Dict(number => own for (number, own) in run_query!(database, "SELECT other.number, own.number FROM needed JOIN alice.texts AS other ON other.number = needed.number
                                                                                JOIN main.texts AS own ON own.hash = other.hash AND own.text = other.text"))
        for result in results
            pairs = sort!([numbers[slot] => numbers[code] for (slot, code) in zip(result.slots, result.codes[2:end])])
            slots, codes = write_hex(first.(pairs)), write_hex([numbers[first(result.codes)]; last.(pairs)])
            run_query!(database, "INSERT OR IGNORE INTO main.runs (test, slots) VALUES (?, unhex(?))", numbers[result.test], slots)
            run = read_one(database, "SELECT number FROM main.runs WHERE test = ? AND slots = unhex(?)", numbers[result.test], slots)
            run_query!(database, "INSERT OR REPLACE INTO main.results VALUES (?, unhex(?), ?)", run, codes, result.outcome)
        end
        run_commands!(database, "COMMIT; DETACH DATABASE alice")
        return length(results), length(needed)
    end
end

"The seconds of processor time of a process and of all its children that ended."
function read_processor_time(process)
    fields = split(last(split(read("/proc/$(getpid(process))/stat", String), ')')))
    return sum(parse(Int, fields[index]) for index in 12:15) / 100
end

function measure_test(folder)
    with_server_of(folder) do process
        start = read_processor_time(process)
        time = @elapsed answer = run_command(folder, "test", "main")
        sleep(0.2)
        used = read_processor_time(process) - start
        again = @elapsed run_command(folder, "test", "main")
        return (; time, used, again, passed = parse(Int, match(r"\"passed\": (\d+)", answer)[1]), compiled = count_in_list(answer, "compiled"), ran = count_in_list(answer, "ran"))
    end
end

function measure_first_tests(count)
    alice, bob = joinpath.(FOLDER, ("alice", "bob"))
    with_results = copy_store(bob, joinpath(FOLDER, "with-results"))
    println("rows and texts that the probe wrote: ", bring_results(alice, with_results))
    for (name, source, runs) in (("the program and the results", with_results, count), ("the program", bob, 1))
        measures = [measure_test(copy_store(source, joinpath(FOLDER, "try"))) for _ in 1:runs]
        rm(joinpath(FOLDER, "try"); recursive = true)
        println(name, ", ", runs, " runs: first `test` ", show_spread([measure.time for measure in measures]; digits = 2), " s, processor time ",
                show_spread([measure.used for measure in measures]; digits = 2), " s, second `test` ", show_spread([1000measure.again for measure in measures]), " ms; ",
                first(measures).passed, " passed, ", first(measures).compiled, " compiled, ", first(measures).ran, " ran")
    end
end

# ---------------------------------------------------------------------------------------------------------------------- the bytes of a stream

"The bytes of a number that is written with 7 bits in each byte."
count_number_bytes(number) = max(1, cld(64 - leading_zeros(number), 7))

"""
The bytes of each result of a stream, and the bytes of its table of names, which has each name of a slot one time, with its size. A result is the place of
its test in the table, the count of its slots, the distance between each two places, a hash of 32 bytes, and the outcome in one byte.
"""
function count_stream_bytes(results, names)
    slots = sort!(unique(slot for result in results for slot in result.slots))
    places = Dict(slot => place for (place, slot) in enumerate(slots))
    sizes = map(results) do result
        order = sort!([places[slot] for slot in result.slots])
        5 + count_number_bytes(length(order)) + sum(count_number_bytes, diff([0; order])) + 32 + 1
    end
    return sizes, sum(1 + ncodeunits(names[slot]) for slot in slots)
end

"The bytes of each result with the names as texts and the hash with 64 digits, one on each line."
count_text_bytes(results, names) = [sum(1 + ncodeunits(names[slot]) for slot in result.slots) + 65 + 7 for result in results]

read_names(database) = Dict{Int,String}(number => text for (number, text) in run_query!(database, "SELECT number, text FROM texts WHERE length(text) < 200"))

function show_stream(name, results, names, code_sizes)
    sizes, table = count_stream_bytes(results, names)
    texts = count_text_bytes(results, names)
    codes = unique(code for result in results for code in result.codes[2:end])
    println(name, ": ", length(results), " results")
    println("  slots of a result: ", show_spread([length(result.slots) for result in results]; digits = 0))
    println("  bytes of a result with places: ", show_spread(sizes; digits = 0), ", all ", sum(sizes), "; the table of names ", table, "; both for each result ", (sum(sizes) + table) ÷ length(results))
    println("  bytes of a result with names: ", show_spread(texts; digits = 0), ", all ", sum(texts))
    println("  the code of these results: ", length(codes), " texts with ", sum(code_sizes[code] for code in codes), " bytes")
end

read_code_sizes(database) = Dict{Int,Int}(number => size for (number, size) in run_query!(database, "SELECT number, length(CAST(text AS BLOB)) FROM texts"))

function measure_edits(count)
    alice = copy_store(joinpath(FOLDER, "alice"), joinpath(FOLDER, "alice-edits"))
    number = read(joinpath(FOLDER, "program"), String)
    with_database(show_first_copy, alice)
    random = Xoshiro(2)
    function_count = parse(Int, read(joinpath(FOLDER, "functions"), String))
    edits = [rand(random, 1:function_count) for _ in 1:count]
    read_keys() = with_database(database -> Set((run, codes) for (run, codes) in run_query!(database, "SELECT run, hex(codes) FROM results")), alice)
    times, new_keys, known = Float64[], [], read_keys()
    with_server_of(alice) do _
        for (index, edited) in enumerate(edits)
            time = @elapsed answer = run_command(alice, "set", "main", "--from", number; input = make_function_text(edited, 100000 + index))
            number = read_program_number(answer)
            push!(times, 1000time)
            keys = read_keys()
            push!(new_keys, setdiff(keys, known))
            known = keys
        end
    end
    with_database(alice) do database
        names, code_sizes = read_names(database), read_code_sizes(database)
        slots = Dict{Int,Vector{Int}}(run => read_numbers(slots) for (run, slots) in run_query!(database, "SELECT number, hex(slots) FROM runs"))
        rows = map(new_keys) do keys
            isempty(keys) && return nothing
            new = [(; slots = slots[run], codes = read_numbers(codes)) for (run, codes) in keys]
            sizes, table = count_stream_bytes(new, names)
            codes = unique(code for result in new for code in result.codes[2:end])
            (; results = length(new), bytes = sum(sizes) + table, texts = length(codes), text_bytes = sum(code_sizes[code] for code in codes))
        end
        reached = filter(!isnothing, rows)
        println("\n", count, " edits of one function, `set` ", show_spread(times), " ms; ", length(reached), " of them ran a test")
        for (name, values) in ("new results" => [row.results for row in reached], "bytes in the stream" => [row.bytes for row in reached],
                               "code texts to hash" => [row.texts for row in reached], "bytes of these texts" => [row.text_bytes for row in reached])
            println("  ", name, ": ", show_spread(values; digits = 0))
        end
    end
    rm(alice; recursive = true)
end

"Print the bytes of all results, as the first copy brings them."
function show_first_copy(database)
    names, code_sizes = read_names(database), read_code_sizes(database)
    results = read_results(database)
    show_stream("the first copy", results, names, code_sizes)
end

# --------------------------------------------------------------------------------------------------------------------------- the hash

# BLAKE2b comes from the probe of the names of versions.
const HASH_PROGRAM = read(joinpath(PROJECT, "server", "Sha256.gl"), String) * read(joinpath(@__DIR__, "VersionName.gl"), String) * """
    function read_size(text::String, start::Int)
        size = 0
        for place in start:(start + 7)
            size = 10 * size + get_byte(text, place) - 48
        end
        return size
    end
    function hash_texts(text::String)::String
        place = 1
        hashes = UInt8[]
        while place < ncodeunits(text)
            size = read_size(text, place)
            append_text!(hashes, compute_text_sha256(get_text_part(text, place + 8, place + 7 + size)))
            place = place + 8 + size
        end
        return compute_sha256(hashes)
    end
    function hash_with_blake(text::String)::String
        place = 1
        work = make_hash_work()
        sum = UInt64(0)
        while place < ncodeunits(text)
            size = read_size(text, place)
            bytes = UInt8[]
            append_text!(bytes, get_text_part(text, place + 8, place + 7 + size))
            start_blake!(work, UInt64(64 + 65536 + 16777216), UInt64(0), UInt64(0))
            add_blake_bytes!(work, bytes)
            sum = xor(sum * UInt64(3), work.hash[1])
            place = place + 8 + size
        end
        return make_number_text(Int(sum >>> 1))
    end
    function take_texts(text::String)::String
        place = 1
        count = 0
        while place < ncodeunits(text)
            size = read_size(text, place)
            count = count + ncodeunits(get_text_part(text, place + 8, place + 7 + size))
            place = place + 8 + size
        end
        return make_number_text(count)
    end
    """

join_with_sizes(texts) = join(lpad(ncodeunits(text), 8, '0') * text for text in texts)

"The first 8 bytes of the BLAKE2b of each text, joined as `hash_with_blake` joins them. The command `b2sum` gives them."
function join_blake_hashes(texts)
    mktempdir() do folder
        paths = map(enumerate(texts)) do (index, text)
            path = joinpath(folder, string(index))
            write(path, text)
            path
        end
        sum = UInt64(0)
        for part in Iterators.partition(paths, 1000), line in readlines(`b2sum $part`)
            sum = xor(sum * UInt64(3), only(reinterpret(UInt64, hex2bytes(line[1:16]))))
        end
        return string(sum >>> 1)
    end
end

"""
The milliseconds of a call of a function that makes the hash of each text, without the time of a call that only takes the texts apart. The result must be
`expected`.
"""
function time_hash(program, name, texts, expected, count)
    argument = join_with_sizes(texts)
    measure(name) = @elapsed(results = run_calls(program, [name => argument]; time_limit = 60.0)), only(results)
    times = map(1:count) do _
        whole, result = measure(name)
        rest, taken = measure("take_texts")
        result.outcome == Giulia.passed && taken.outcome == Giulia.passed || error("a call did not end well: $(result.text) $(taken.text)")
        result.text == expected || error("the hash is wrong")
        1000(whole - rest)
    end
    return times
end

function measure_hash(count)
    program = compile_program(TEXT_FUNCTIONS * HASH_PROGRAM)
    with_database(joinpath(FOLDER, "alice")) do database
        names = read_names(database)
        results = read_results(database)
        codes = unique(code for result in results for code in result.codes[2:end])
        texts = Dict{Int,String}(number => read_one(database, "SELECT text FROM texts WHERE number = ?", number) for number in codes)
        function report(name, list)
            sha = bytes2hex(Giulia.sha256(join(bytes2hex(Giulia.sha256(text)) for text in list)))
            println(name, ": ", length(list), " texts with ", sum(ncodeunits, list), " bytes, SHA-256 ", show_spread(time_hash(program, "hash_texts", list, sha, count)),
                    " ms, BLAKE2b ", show_spread(time_hash(program, "hash_with_blake", list, join_blake_hashes(list), count)), " ms")
        end
        report("the code of all results", [texts[code] for code in codes])
        largest = argmax(result -> length(result.slots), results)
        report("the code of the test with the most functions", [texts[code] for code in largest.codes[2:end]])
        # The name of a result has the name of each slot with the 64 digits of the hash of its code.
        make_name(result) = join(sort!([names[slot] * " " * bytes2hex(Giulia.sha256(texts[code])) for (slot, code) in zip(result.slots, result.codes[2:end])]), '\n')
        report("the names of all results", [make_name(result) for result in results])
        report("the name of the test with the most functions", [make_name(largest)])
    end
end

if MODE == "make"
    make_stores(get_argument(3, 10_000), get_argument(4, 2_000))
elseif MODE == "test"
    measure_first_tests(get_argument(3, 5))
elseif MODE == "edits"
    measure_edits(get_argument(3, 40))
elseif MODE == "hash"
    measure_hash(get_argument(3, 5))
else
    error("the first argument is `make`, `test`, `edits` or `hash`")
end
