# The name of a version of a program that is equal in each store: part 1 of step 1 of plan/pending/a-store-copies-the-versions-of-another-store.md.
# `probe/VersionName.gl` has the function in the language of Giulia, with two forms of LtHash and the short sum.
#
#   check    The functions in stock Julia against the package SHA, against the test vectors of BLAKE2Xb, and against their machine code from Giulia.
#            The vectors are the file testvectors/blake2-kat.json of https://github.com/BLAKE2/BLAKE2. The argument is its path.
#   costs    The time of a term, for parts of some sizes, and of the hash of the sum. Giulia runs each loop in a run process.
#   stores   Two stores of the server in the language get the same random commands: edits, edits of older programs, merges and tests. The second store
#            has more programs and other answers of the compiler, so its numbers differ. The probe reads the rows of each new program, makes its
#            name from the name and the sum of its parent, and compares the names. At the end, the second store runs `collect`, and the probe
#            makes the sum of each program that stays again from all its parts.
#   parts    How many parts a program of 10,000 functions has, and their sizes.
#   sizes    The bytes that the three hashes of a version and the sum of a line add to a database, with 100,000 versions and 1,000 lines.
#
#   julia --startup-file=no --project probe/version-names.jl check <path of the vectors>
#   julia --startup-file=no --project probe/version-names.jl costs
#   julia --startup-file=no --project probe/version-names.jl stores <commands> <seed>
#   julia --startup-file=no --project probe/version-names.jl parts [<functions>]
#   julia --startup-file=no --project probe/version-names.jl sizes
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
foreach(name -> delete!(ENV, name), ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
load_helpers("LanguageRun", "LanguageText")
const KIND = ARGS[1]
KIND in ("stores", "parts") && load_helpers("ServerComparison")
using Random: randstring

const PROJECT_FOLDER = dirname(@__DIR__)
const NAME_TEXT = TEXT_FUNCTIONS * read(joinpath(PROJECT_FOLDER, "server", "Sha256.gl"), String) * read(joinpath(@__DIR__, "VersionName.gl"), String)

"The functions of the name in stock Julia."
module VersionName end
Core.eval(VersionName, :(requires(_...) = nothing; provides(_...) = nothing; declares(_...) = nothing))
include_string(VersionName, NAME_TEXT, "VersionName.gl")
const FORMS = (("short sum", VersionName.change_short_sum!, 8, 4), ("LtHash with BLAKE2Xb", VersionName.change_sum!, 256, 8), ("LtHash with SHA-256", VersionName.change_sum_with_sha!, 256, 8))

# ------------------------------------------------------------------------------------------------------------------------------- the check

const CHECK_PROGRAM = NAME_TEXT * """
    function show_states(text::String)
        work = make_hash_work()
        short = make_words(8)
        long = make_words(LANE_WORDS)
        other = make_words(LANE_WORDS)
        size = 0
        while size < 400
            bytes = make_part_bytes(text, 3, get_text_part(text, 1, size))
            is_added = rem(size, 3) != 0
            change_short_sum!(work, short, bytes, is_added)
            change_sum!(work, long, bytes, is_added)
            change_sum_with_sha!(work, other, bytes, is_added)
            size = size + 37
        end
        return combine_texts([compute_state_hash(short, 4), compute_state_hash(long, 8), compute_state_hash(other, 8)])
    end
    """

function check_functions(path)
    work = VersionName.make_hash_work()
    text = read(path, String)
    vectors = [(hex2bytes(found[1]), found[2]) for found in eachmatch(r"\"hash\": \"blake2xb\",\s*\"in\": \"(\w*)\",\s*\"key\": \"\",\s*\"out\": \"(\w*)\"", text)]
    checked = 0
    for (input, output) in vectors
        size = length(output) ÷ 2
        rem(size, 64) == 0 || continue
        root = VersionName.compute_blake_root(work, input, size)
        blocks = map(0:size÷64-1) do block
            VersionName.make_blake_block!(work, root, block, size)
            bytes2hex(reinterpret(UInt8, copy(work.hash)))
        end
        join(blocks) == output || error("BLAKE2Xb gives other bytes for the size $size")
        checked += 1
    end
    println("BLAKE2Xb: $checked test vectors of $(length(vectors)) have whole blocks, and each one is equal")
    random = MersenneTwister(1)
    for size in [0:130; 1000]
        bytes = rand(random, UInt8, size)
        VersionName.compute_sha_words!(work, bytes)
        join(string(word; base = 16, pad = 8) for word in work.hash) == bytes2hex(Giulia.sha256(bytes)) || error("SHA-256 gives other bytes for the size $size")
    end
    # A sum gets back what it had when each term goes away again, in another order.
    parts = [VersionName.make_part_bytes("~k3f9a2m7qd", part, randstring(random, rand(random, 0:300))) for part in 1:50]
    for (name, change!, word_count, _) in FORMS
        sum = rand(random, name == "short sum" ? (UInt64(0):UInt64(2)^32-1) : UInt64, word_count)
        start = copy(sum)
        foreach(bytes -> change!(work, sum, bytes, true), parts)
        sum == start && error("the terms change nothing")
        foreach(bytes -> change!(work, sum, bytes, false), shuffle(random, parts))
        sum == start || error("$name: the terms do not go away")
    end
    language_module = Module()
    Core.eval(language_module, :(requires(_...) = nothing; provides(_...) = nothing; declares(_...) = nothing))
    include_string(language_module, CHECK_PROGRAM)
    argument = randstring(random, 400)
    (result,) = run_calls(compile_program(CHECK_PROGRAM), ["show_states" => argument]; time_limit = 60.0)
    result.outcome == Giulia.passed && result.text == Core.eval(language_module, :(show_states($argument))) || error("the machine code gives another result: $(result.text)")
    println("SHA-256, the way back of each sum, and the machine code of Giulia: equal")
end

# ------------------------------------------------------------------------------------------------------------------------------- the costs

const COST_PROGRAM = NAME_TEXT * """
    function read_numbers(text::String)
        numbers = [0]
        for index in 1:ncodeunits(text)
            if get_byte(text, index) == 32
                push!(numbers, 0)
            else
                numbers[length(numbers)] = 10 * numbers[length(numbers)] + get_byte(text, index) - 48
            end
        end
        return numbers
    end

    function make_value(size::Int)
        bytes = UInt8[]
        for index in 1:size
            push!(bytes, UInt8(97 + rem(index, 26)))
        end
        return make_text(bytes)
    end

    # Each argument has the count of the terms and the size of a value.
    function add_short_terms(text::String)
        numbers = read_numbers(text)
        work = make_hash_work()
        sum = make_words(8)
        value = make_value(numbers[2])
        for index in 1:numbers[1]
            change_short_sum!(work, sum, make_part_bytes("~k3f9a2m7qd", index, value), rem(index, 2) == 0)
        end
        return compute_state_hash(sum, 4)
    end

    function add_terms(text::String)
        numbers = read_numbers(text)
        work = make_hash_work()
        sum = make_words(LANE_WORDS)
        value = make_value(numbers[2])
        for index in 1:numbers[1]
            change_sum!(work, sum, make_part_bytes("~k3f9a2m7qd", index, value), rem(index, 2) == 0)
        end
        return compute_state_hash(sum, 8)
    end

    function add_terms_with_sha(text::String)
        numbers = read_numbers(text)
        work = make_hash_work()
        sum = make_words(LANE_WORDS)
        value = make_value(numbers[2])
        for index in 1:numbers[1]
            change_sum_with_sha!(work, sum, make_part_bytes("~k3f9a2m7qd", index, value), rem(index, 2) == 0)
        end
        return compute_state_hash(sum, 8)
    end

    # The hash of a sum with the words of the size, and the name.
    function make_names(text::String)
        numbers = read_numbers(text)
        sum = make_words(numbers[2])
        name = ""
        for index in 1:numbers[1]
            sum[1] = UInt64(index)
            name = compute_version_name(compute_state_hash(sum, 8), compute_origins_hash([name, "a"]))
        end
        return name
    end

    # What a request needs one time.
    function make_works(text::String)
        count = 0
        for index in 1:read_numbers(text)[1]
            count = count + length(make_hash_work().blake_order)
        end
        return make_number_text(count)
    end
    """

function measure_costs()
    program = compile_program(COST_PROGRAM)
    run_once(name, count, size) = @elapsed begin
        (result,) = run_calls(program, [name => "$count $size"]; time_limit = 60.0)
        result.outcome == Giulia.passed || error("$name: $(result.outcome) $(result.text)")
    end
    "The time of one call in microseconds, from runs with `count` and `2 count` calls. It is the median of 9 rounds."
    function measure(name, count, size)
        run_once(name, count, size)
        times = sort!([1e6 * (run_once(name, 2count, size) - run_once(name, count, size)) / count for _ in 1:9])
        return string(round(times[5]; digits = 1), " (", round(first(times); digits = 1), " to ", round(last(times); digits = 1), ")")
    end
    println("The time of one term in microseconds, for a part with a value of some bytes: the median of 9 rounds, and the range")
    println(rpad("bytes", 24), join(lpad(size, 24) for size in (10, 100, 300, 1000, 5000)))
    for (label, name, count) in (("short sum", "add_short_terms", 20000), ("LtHash with BLAKE2Xb", "add_terms", 4000), ("LtHash with SHA-256", "add_terms_with_sha", 1500))
        println(rpad(label, 24), join(lpad(measure(name, count, size), 24) for size in (10, 100, 300, 1000, 5000)))
    end
    println("the hash of a sum of 32 bytes, and the name:      ", measure("make_names", 4000, 4))
    println("the hash of a sum of 2,048 bytes, and the name:   ", measure("make_names", 1000, 256))
    println("the tables that a request makes one time:         ", measure("make_works", 2000, 0))
end

# ------------------------------------------------------------------------------------------------------------------------------ the stores

"What the probe knows about the programs of a store. A store would have this in its tables."
struct NamedStore
    folder::String
    states::Dict{Int,Dict{Tuple{String,Int},String}}
    sums::Dict{Int,Vector{Vector{UInt64}}}
    names::Dict{Int,Vector{String}}
end

make_named_store(folder) = NamedStore(folder, Dict(0 => Dict()), Dict(0 => [zeros(UInt64, count) for (_, _, count, _) in FORMS]), Dict())

"The changes of some programs: the program, the long number of the thing, the part, and the value as a text, or `nothing`."
read_changes(folder, first) = read_parts_query(folder, """
    SELECT program, (SELECT text FROM texts WHERE number = thing), part,
           CASE WHEN version = 0 THEN NULL WHEN part = 4 THEN CAST(version AS TEXT) ELSE (SELECT text FROM texts WHERE number = version) END
    FROM changes WHERE program >= ?""", first)

"Give each new program of a store its name, from the sum of its parent and its own changes."
function name_new_programs!(store, work)
    first = maximum(keys(store.states)) + 1
    changes = read_changes(store.folder, first)
    origins = read_parts_query(store.folder, "SELECT program, origin FROM origins WHERE program >= ?", first)
    for (number, parent) in read_parts_query(store.folder, "SELECT number, parent FROM programs WHERE number >= ? ORDER BY number", first)
        state, sums = copy(store.states[parent]), map(copy, store.sums[parent])
        for (_, thing, part, value) in Iterators.filter(row -> row[1] == number, changes)
            for (is_added, text) in ((false, get(state, (thing, part), nothing)), (true, value))
                text === nothing && continue
                bytes = VersionName.make_part_bytes(thing, part, String(text))
                foreach(((_, change!, _, _), sum) -> change!(work, sum, bytes, is_added), FORMS, sums)
            end
            value === nothing ? delete!(state, (thing, part)) : (state[(thing, part)] = value)
        end
        store.states[number], store.sums[number] = state, sums
        store.names[number] = make_names(sums, [store.names[origin] for (program, origin) in origins if program == number])
    end
end

make_names(sums, origins) = [VersionName.compute_version_name(VersionName.compute_state_hash(sum, size), VersionName.compute_origins_hash(String[names[form] for names in origins]))
                             for (form, ((_, _, _, size), sum)) in enumerate(zip(FORMS, sums))]

"The sums of a program from nothing, by the rows that the store has now."
function compute_sums(store, work, number, parents, changes)
    line = Int[]
    while number != 0
        pushfirst!(line, number)
        number = parents[number]
    end
    state = Dict{Tuple{String,Int},Any}()
    foreach(program -> foreach(((_, thing, part, value),) -> state[(thing, part)] = value, get(changes, program, [])), line)
    filter!(((_, value),) -> value !== nothing, state)
    sums = [zeros(UInt64, count) for (_, _, count, _) in FORMS]
    for ((thing, part), value) in state
        bytes = VersionName.make_part_bytes(thing, part, String(value))
        foreach(((_, change!, _, _), sum) -> change!(work, sum, bytes, true), FORMS, sums)
    end
    return state, sums
end

function compare_stores(command_count, start_seed)
    random, work = MersenneTwister(start_seed), VersionName.make_hash_work()
    counts = Dict(name => 0 for name in (:commands, :refused, :programs, :merges, :rename_programs, :kept_programs, :changed_parts))
    seed, program_count = 1000 + rand(random, 1:1_000_000), Ref{Function}(() -> 0)
    with_server(; draw_seed = () -> UInt64(seed + program_count[]())) do server
        program_count[] = () -> first(only(run_query!(server.store.database, "SELECT COALESCE(MAX(seq), 0) FROM sqlite_sequence WHERE name = 'programs'")))
        mktempdir() do first_folder
            mktempdir() do second_folder
                stores = [make_named_store(first_folder), make_named_store(second_folder)]
                processes = [start_new_server(first_folder; seed), start_new_server(second_folder; seed)]
                send(store, arguments, input) = send_request(store.folder, arguments, input)
                try
                    start = ["set", "main", "--from", "1"], "function f(x::Int)\n    return x\nend\nfunction g(x::Int)\n    return f(x)\nend\n"
                    answer_request!(server, start...)
                    foreach(store -> send(store, start...), stores)
                    # The second store gets more programs in another branch. They make no new thing, and its server starts again so that the seeds agree.
                    send(stores[2], ["branch", "x", "main"], "")
                    foreach(1:6) do index
                        code, answer = send(stores[2], ["rename", "x", "--from", string(1 + index), isodd(index) ? "f" : "h", isodd(index) ? "h" : "f"], "")
                        code == 0 || error(answer)
                    end
                    send(stores[2], ["delete-branch", "x"], "")
                    kill(processes[2], Base.SIGKILL)
                    wait(processes[2])
                    processes[2] = start_new_server(second_folder; seed = seed - 6, settings = "copy limit=0")
                    counts[:rename_programs] = 6
                    move_number(number) = number > 2 ? number + 6 : number
                    foreach(store -> name_new_programs!(store, work), stores)
                    branches = ["main", "b1", "b2"]
                    for branch in branches[2:3]
                        answer_request!(server, ["branch", branch, "main"], "")
                        foreach(store -> send(store, ["branch", branch, "main"], ""), stores)
                    end
                    for _ in 1:command_count
                        branch = rand(random, branches)
                        arguments, input = rand(random) < 0.2 ? choose_random_merge(random, server, branches, branch) : choose_random_command(random, server, branches, branch)
                        other_arguments = copy(arguments)
                        "--from" in arguments && (other_arguments[4] = string(move_number(parse(Int, arguments[4]))))
                        server.store.last_number[] = find_last_stored_number(server.store)
                        answer = answer_request!(server, arguments, input)
                        empty!(server.branches)
                        codes = [first(send(store, words, input)) for (store, words) in zip(stores, (arguments, other_arguments))]
                        allequal([codes; Int(!answer.is_good)]) || error("the servers do not agree about $(join(arguments, ' '))")
                        counts[:commands] += 1
                        counts[:refused] += !answer.is_good
                        answer.is_good && arguments[1] == "branch" && push!(branches, arguments[2])
                        answer.is_good && arguments[1] == "delete-branch" && filter!(!=(arguments[2]), branches)
                    end
                    foreach(store -> name_new_programs!(store, work), stores)
                    compare_names!(counts, stores, move_number)
                    # After a `collect`, the names stay, and the parts of a program give its sum again.
                    code, answer = send(stores[2], ["collect"], "")
                    code == 0 || error(answer)
                    changes = Dict{Int,Vector{Any}}()
                    foreach(row -> push!(get!(() -> [], changes, row[1]), row), read_changes(second_folder, 1))
                    parents = Dict(Tuple(row) for row in read_parts_query(second_folder, "SELECT number, parent FROM programs"))
                    for number in keys(parents)
                        state, sums = compute_sums(stores[2], work, number, parents, changes)
                        state == stores[2].states[number] || error("the program $number has another state after `collect`")
                        sums == stores[2].sums[number] || error("the program $number has another sum after `collect`")
                        counts[:kept_programs] += 1
                    end
                finally
                    foreach(process -> (kill(process, Base.SIGKILL); wait(process)), processes)
                end
            end
        end
    end
    println("two stores, seed $start_seed: ", join(("$name $count" for (name, count) in sort!(collect(counts); by = first)), ", "))
end

function compare_names!(counts, stores, move_number)
    (first_store, second_store) = stores
    length(second_store.names) == length(first_store.names) + counts[:rename_programs] || error("the stores have other counts of programs")
    contents = [Dict() for _ in FORMS]
    for (number, names) in first_store.names
        second_store.states[move_number(number)] == first_store.states[number] || error("the program $number has another state in the second store")
        second_store.names[move_number(number)] == names || error("the program $number has another name in the second store")
        counts[:programs] += 1
    end
    origins = read_parts_query(first_store.folder, "SELECT program, COUNT(*) FROM origins GROUP BY program")
    counts[:merges] = count(>(1), last.(origins))
    counts[:changed_parts] = only(only(read_parts_query(first_store.folder, "SELECT COUNT(*) FROM changes")))
    # Two programs of a store have one name only when they have the same state and the same origins.
    get_origin_names(number) = sort!([first_store.names[origin][1] for (origin,) in read_parts_query(first_store.folder, "SELECT origin FROM origins WHERE program = ?", number)])
    for (form, found) in enumerate(contents), number in keys(first_store.names)
        content = (first_store.states[number], get_origin_names(number))
        get!(found, first_store.names[number][form], content) == content || error("two programs have one name")
    end
end

# ------------------------------------------------------------------------------------------------------------------------------- the parts

function count_parts(function_count)
    mktempdir() do folder
        process = start_new_server(folder)
        try
            text = join("function work_$index(x::Int)\n    return x + $index$(join((" + work_$next(x)" for next in (2index, 2index + 1) if next <= function_count)))\nend\n" for index in 1:function_count)
            code, answer = send_request(folder, ["set", "main", "--from", "1"], text)
            code == 0 || error(first(answer, 1000))
            for (part, count, size) in read_parts_query(folder, """
                SELECT part, COUNT(*), SUM(CASE WHEN part = 4 THEN LENGTH(version) ELSE (SELECT LENGTH(text) FROM texts WHERE number = version) END)
                FROM changes WHERE version != 0 GROUP BY part""")
                println("the part $part: $count things, $(round(size / count; digits = 1)) bytes on average")
            end
        finally
            kill(process, Base.SIGKILL)
            wait(process)
        end
    end
end

# ------------------------------------------------------------------------------------------------------------------------------- the sizes

"The bytes of a database with the tables of a text and some rows, for each row."
function measure_size(tables, insert, row_count, make_row)
    mktempdir() do folder
        path = joinpath(folder, "sizes.sqlite")
        database = Giulia.open_database(path)
        foreach(table -> run_query!(database, table), tables)
        run_query!(database, "BEGIN")
        foreach(index -> run_query!(database, insert, make_row(index)...), 1:row_count)
        foreach(query -> run_query!(database, query), ("COMMIT", "VACUUM"))
        Giulia.close_database!(database)
        return filesize(path) / row_count
    end
end

function measure_sizes()
    random = MersenneTwister(1)
    programs = "CREATE TABLE programs (number INTEGER PRIMARY KEY AUTOINCREMENT, parent INTEGER NOT NULL, line INTEGER NOT NULL"
    by_line = "CREATE INDEX programs_by_line ON programs (line, number)"
    # A blob goes in as its digits of base 16, because `run_query!` binds texts and numbers.
    make_hash() = bytes2hex(rand(random, UInt8, 32))
    today = measure_size(["$programs)", by_line], "INSERT INTO programs VALUES (?, ?, ?)", 100_000, index -> (index, index - 1, 1 + index ÷ 1000))
    hashes = ", name BLOB NOT NULL, state_hash BLOB NOT NULL, origins_hash BLOB NOT NULL)"
    insert = "INSERT INTO programs VALUES (?, ?, ?, unhex(?), unhex(?), unhex(?))"
    for (label, index_query) in (("an index on the whole name", "CREATE UNIQUE INDEX programs_by_name ON programs (name)"),
                                 ("an index on its first 8 bytes", "CREATE INDEX programs_by_name ON programs (substr(name, 1, 8))"))
        size = measure_size(["$programs$hashes", by_line, index_query], insert, 100_000, index -> (index, index - 1, 1 + index ÷ 1000, make_hash(), make_hash(), make_hash()))
        println("the three hashes of a version, with $label: $(round(size - today; digits = 1)) bytes")
    end
    for size in (32, 2048)
        bytes = measure_size(["CREATE TABLE sums (line INTEGER PRIMARY KEY, sum BLOB NOT NULL)"], "INSERT INTO sums VALUES (?, unhex(?))", 1000, index -> (index, bytes2hex(rand(random, UInt8, size))))
        println("a sum of $size bytes for a line: $(round(bytes; digits = 1)) bytes")
    end
end

if KIND == "check"
    check_functions(ARGS[2])
elseif KIND == "costs"
    measure_costs()
elseif KIND == "stores"
    compare_stores(parse(Int, ARGS[2]), parse(Int, ARGS[3]))
elseif KIND == "sizes"
    measure_sizes()
else
    count_parts(length(ARGS) > 1 ? parse(Int, ARGS[2]) : 10_000)
end
