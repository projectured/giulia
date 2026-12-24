# Can `IdSet` be plain code of the library, before `Dict`, `IdDict` and `Set`? The design is in section 18 of
# plan/pending/the-program-gets-its-memory-back.md, "`IdSet` comes first".
#
#   sh runtime/compile.sh giulia
#   julia --startup-file=no probe/identity-set.jl <folder for the store>
#
# The probe has three forms of the set. In the first one, the table and the methods have type parameters. In the second one, the table holds each key as a
# value of the type `Any`, and no method has a type parameter. In the third one, the set holds its keys, and the hashes and the places stand in an index
# without type parameters. Each test runs in stock Julia, with the `IdSet` of Julia and with each form, and then in Giulia with each form. The first start
# compiles the server from the seed, which takes about 100 s. Each later start takes a moment.
#
# A time is the difference of two commands, one with 100 rounds more than the other, and each one is the least of 6. So it is right to a few ns. More
# rounds end at the limit of the time of a test.
include(joinpath(dirname(@__DIR__), "test", "InstanceUse.jl"))        # read_json_answer

"What the forms share: the table of the places, and the hash of 31 bits. The highest bit is always 1, so 0 can say that a place is empty."
const SHARED_CODE = """
abstract type AbstractSet{T} end

function make_places(size::Int)::Vector{UInt32}
    places = Vector{UInt32}(undef, size)
    for place in 1:size
        places[place] = UInt32(0)
    end
    return places
end

function mix_identity(number::UInt64)::UInt32
    return UInt32(xor(number, number >>> 31) & UInt64(2147483647)) | UInt32(2147483648)
end

function put_place!(places::Vector{UInt32}, hash::UInt32, number::Int)
    mask = length(places) - 1
    place = (Int(hash) & mask) + 1
    while places[place] != UInt32(0)
        place = (place & mask) + 1
    end
    places[place] = UInt32(number)
    return
end
"""

const FORM_WITH_PARAMETERS = """
mutable struct KeyTable{K}
    keys::Vector{K}
    hashes::Vector{UInt32}
    places::Vector{UInt32}
    count::Int
    added::Int

    function KeyTable{K}() where {K}
        return new(K[], UInt32[], make_places(8), 0, 0)
    end
end

function make_room!(table::KeyTable{K}) where {K}
    places = make_places(2 * length(table.places))
    number = 1
    while number <= length(table.hashes)
        put_place!(places, table.hashes[number], number)
        number = number + 1
    end
    table.places = places
    return
end

function find_same_key(table::KeyTable{K}, key::S, hash::UInt32)::Int where {K, S}
    places = table.places
    mask = length(places) - 1
    place = (Int(hash) & mask) + 1
    number = Int(places[place])
    while number != 0
        if table.hashes[number] == hash && table.keys[number] === key
            return number
        end
        place = (place & mask) + 1
        number = Int(places[place])
    end
    return 0
end

function add_key!(table::KeyTable{K}, key::K, hash::UInt32) where {K}
    if 3 * (length(table.hashes) + 1) > 2 * length(table.places)
        make_room!(table)
    end
    push!(table.keys, key)
    push!(table.hashes, hash)
    put_place!(table.places, hash, length(table.hashes))
    table.count = table.count + 1
    table.added = table.added + 1
    return
end

mutable struct IdSet{T} <: AbstractSet{T}
    table::KeyTable{T}

    function IdSet{T}() where {T}
        return new(KeyTable{T}())
    end
end

function Base.length(set::IdSet{T})::Int where {T}
    return set.table.count
end

function isempty(set::IdSet{T})::Bool where {T}
    return set.table.count == 0
end

function Base.in(key::S, set::IdSet{T})::Bool where {T, S}
    return find_same_key(set.table, key, mix_identity(objectid(key))) != 0
end

function Base.push!(set::IdSet{T}, key::S) where {T, S}
    if !(key isa T)
        throw(ArgumentError("the key has another type than the set"))
    end
    hash = mix_identity(objectid(key))
    if find_same_key(set.table, key, hash) == 0
        add_key!(set.table, key, hash)
    end
    return set
end

function Base.iterate(set::IdSet{T}, place::Int = 1) where {T}
    if place > length(set.table.keys)
        return nothing
    end
    return (set.table.keys[place], place + 1)
end

function Base.:(==)(a::IdSet{S}, b::IdSet{T})::Bool where {S, T}
    if length(a) != length(b)
        return false
    end
    for key in a.table.keys
        if !(key in b)
            return false
        end
    end
    return true
end
"""

const FORM_WITH_OPEN_KEYS = """
mutable struct KeyTable
    keys::Vector{Any}
    hashes::Vector{UInt32}
    places::Vector{UInt32}
    count::Int
    added::Int

    function KeyTable()
        return new(Any[], UInt32[], make_places(8), 0, 0)
    end
end
function make_room!(table::KeyTable)
    places = make_places(2 * length(table.places))
    number = 1
    while number <= length(table.hashes)
        put_place!(places, table.hashes[number], number)
        number = number + 1
    end
    table.places = places
    return
end

function find_same_key(table::KeyTable, key, hash::UInt32)::Int
    places = table.places
    mask = length(places) - 1
    place = (Int(hash) & mask) + 1
    number = Int(places[place])
    while number != 0
        if table.hashes[number] == hash && table.keys[number] === key
            return number
        end
        place = (place & mask) + 1
        number = Int(places[place])
    end
    return 0
end

function add_key!(table::KeyTable, key, hash::UInt32)
    if 3 * (length(table.hashes) + 1) > 2 * length(table.places)
        make_room!(table)
    end
    push!(table.keys, key)
    push!(table.hashes, hash)
    put_place!(table.places, hash, length(table.hashes))
    table.count = table.count + 1
    table.added = table.added + 1
    return
end

mutable struct IdSet{T} <: AbstractSet{T}
    table::KeyTable

    function IdSet{T}() where {T}
        return new(KeyTable())
    end
end

function Base.length(set::IdSet)::Int
    return set.table.count
end

function Base.in(key, set::IdSet)::Bool
    return find_same_key(set.table, key, mix_identity(objectid(key))) != 0
end

function Base.push!(set::IdSet, key)
    hash = mix_identity(objectid(key))
    if find_same_key(set.table, key, hash) == 0
        add_key!(set.table, key, hash)
    end
    return set
end
"""

const FORM_WITH_INDEX = """
mutable struct KeyIndex
    hashes::Vector{UInt32}
    places::Vector{UInt32}
    count::Int
    added::Int

    function KeyIndex()
        return new(UInt32[], make_places(8), 0, 0)
    end
end

function find_number(index::KeyIndex, hash::UInt32, skipped::Int)::Int
    places = index.places
    mask = length(places) - 1
    place = (Int(hash) & mask) + 1
    number = Int(places[place])
    left = skipped
    while number != 0
        if index.hashes[number] == hash
            if left == 0
                return number
            end
            left = left - 1
        end
        place = (place & mask) + 1
        number = Int(places[place])
    end
    return 0
end

function add_hash!(index::KeyIndex, hash::UInt32)
    if 3 * (length(index.hashes) + 1) > 2 * length(index.places)
        places = make_places(2 * length(index.places))
        for number in 1:length(index.hashes)
            put_place!(places, index.hashes[number], number)
        end
        index.places = places
    end
    push!(index.hashes, hash)
    put_place!(index.places, hash, length(index.hashes))
    index.count = index.count + 1
    index.added = index.added + 1
    return
end

mutable struct IdSet{T} <: AbstractSet{T}
    keys::Vector{T}
    index::KeyIndex

    function IdSet{T}() where {T}
        return new(T[], KeyIndex())
    end
end

function Base.length(set::IdSet{T})::Int where {T}
    return set.index.count
end

function isempty(set::IdSet{T})::Bool where {T}
    return set.index.count == 0
end

function Base.in(key::S, set::IdSet{T})::Bool where {T, S}
    hash = mix_identity(objectid(key))
    skipped = 0
    number = find_number(set.index, hash, 0)
    while number != 0
        if set.keys[number] === key
            return true
        end
        skipped = skipped + 1
        number = find_number(set.index, hash, skipped)
    end
    return false
end

function Base.push!(set::IdSet{T}, key::S) where {T, S}
    if !(key isa T)
        throw(ArgumentError("the key has another type than the set"))
    end
    hash = mix_identity(objectid(key))
    skipped = 0
    number = find_number(set.index, hash, 0)
    while number != 0
        if set.keys[number] === key
            return set
        end
        skipped = skipped + 1
        number = find_number(set.index, hash, skipped)
    end
    push!(set.keys, key)
    add_hash!(set.index, hash)
    return set
end

function Base.iterate(set::IdSet{T}, place::Int = 1) where {T}
    if place > length(set.keys)
        return nothing
    end
    return (set.keys[place], place + 1)
end

function Base.:(==)(a::IdSet{S}, b::IdSet{T})::Bool where {S, T}
    if length(a) != length(b)
        return false
    end
    for key in a.keys
        if !(key in b)
            return false
        end
    end
    return true
end
"""

const THINGS = """
abstract type Thing end

mutable struct Node <: Thing
    value::Int
end

struct Point <: Thing
    x::Int
    y::Int
end

struct Link
    thing::Thing
    place::Int
end

function make_things(count::Int)::Vector{Link}
    links = Link[]
    for value in 1:count
        push!(links, Link(Node(value), value))
    end
    return links
end
"""

const TESTS = [
    "a whole number and a float" => """
function test_check()
    set = IdSet{Int}()
    push!(set, 1)
    push!(set, 1)
    push!(set, 300)
    return length(set) == 2 && 1 in set && 300 in set && !(2 in set) && !(1.0 in set)
end
""",
    "a text" => """
function test_check()
    set = IdSet{String}()
    push!(set, "pear")
    return "pear" in set && string("pe", "ar") in set && !("apple" in set)
end
""",
    "a struct that can not change" => """
function test_check()
    set = IdSet{Point}()
    push!(set, Point(1, 2))
    return Point(1, 2) in set && !(Point(2, 1) in set)
end
""",
    "a struct that can change" => """
function test_check()
    set = IdSet{Node}()
    node = Node(1)
    push!(set, node)
    node.value = 5
    return node in set && !(Node(5) in set) && !(Node(1) in set)
end
""",
    "the growth to 10,000 objects, with a search of the memory" => """
function test_check()
    set = IdSet{Node}()
    nodes = Node[]
    numbers = UInt64[]
    for value in 1:10000
        node = Node(value)
        push!(nodes, node)
        push!(set, node)
        push!(numbers, objectid(node))
        if value % 2500 == 0
            GC.gc()
        end
    end
    GC.gc()
    for value in 1:10000
        node = nodes[value]
        if !(node in set) || objectid(node) != numbers[value] || Node(value) in set
            return false
        end
        push!(set, node)
    end
    return length(set) == 10000
end
""",
    "the order of a loop" => """
function test_check()
    set = IdSet{Int}()
    for value in 1:100
        push!(set, (value * 37) % 101)
    end
    push!(set, 37)
    place = 1
    for key in set
        if key != (place * 37) % 101
            return false
        end
        place = place + 1
    end
    return place == 101
end
""",
    "the cells: a value of an abstract type in a set of this type" => """
function keep_first!(links::Vector{Link})::Int
    seen = IdSet{Thing}()
    kept = 0
    for link in links
        if !(link.thing in seen)
            push!(seen, link.thing)
            kept = kept + 1
            links[kept] = link
        end
    end
    return kept
end

function test_check()
    links = make_things(100)
    for place in 1:50
        push!(links, links[place * 2])
    end
    kept = keep_first!(links)
    return kept == 100 && links[100].place == 100
end
""",
    "the cells: 10,000 objects of an abstract type, and a search of the memory" => """
function test_check()
    links = make_things(10000)
    seen = IdSet{Thing}()
    for link in links
        push!(seen, link.thing)
    end
    GC.gc()
    for link in links
        if !(link.thing in seen)
            return false
        end
    end
    return length(seen) == 10000 && !(Node(1) in seen) && !(Point(1, 1) in seen)
end
""",
    "three kinds of values in a set of the type Any" => """
function test_check()
    set = IdSet{Any}()
    node = Node(1)
    push!(set, 1)
    push!(set, Point(1, 2))
    push!(set, "pear")
    push!(set, node)
    push!(set, nothing)
    push!(set, 1.0)
    return length(set) == 6 && 1 in set && 1.0 in set && Point(1, 2) in set && "pear" in set && node in set && nothing in set && !(true in set) && !(Node(1) in set)
end
""",
    "a control, which must fail" => """
function test_check()
    set = IdSet{Int}()
    push!(set, 1)
    return 2 in set
end
""",
    "a key of another type throws, and the set stays as it was" => """
function test_check()
    set = IdSet{Float64}()
    values = Any[1.5, 1, "pear"]
    thrown = 0
    for value in values
        try
            push!(set, value)
        catch
            thrown = thrown + 1
        end
    end
    return thrown == 2 && length(set) == 1 && 1.5 in set && !(1 in set) && !(1.0 in set)
end
""",
    "two sets with the same keys are equal" => """
function test_check()
    first = IdSet{Int}()
    second = IdSet{Int}()
    for value in 1:20
        push!(first, value)
        push!(second, 21 - value)
    end
    is_equal = first == second
    push!(second, 30)
    return is_equal && first != second
end
""",
    "two equal sets of an abstract type" => """
function test_check()
    first = IdSet{Thing}()
    second = IdSet{Thing}()
    node = Node(1)
    push!(first, node)
    push!(first, Point(1, 2))
    push!(second, Point(1, 2))
    push!(second, node)
    is_equal = first == second
    push!(second, Node(1))
    return is_equal && first != second
end
""",
    "2,000 random series with 40 objects of an abstract type, beside a plain list" => """
function test_check()
    links = make_things(40)
    seed = 7
    for series in 1:2000
        set = IdSet{Thing}()
        is_there = Bool[]
        for place in 1:40
            push!(is_there, false)
        end
        count = 0
        for step in 1:(series % 60)
            seed = (seed * 1103515245 + 12345) % 2147483648
            place = div(seed, 65536) % 40 + 1
            if (links[place].thing in set) != is_there[place]
                return false
            end
            if div(seed, 1048576) % 3 > 0
                push!(set, links[place].thing)
                if !is_there[place]
                    is_there[place] = true
                    count = count + 1
                end
            end
            if length(set) != count
                return false
            end
        end
    end
    return true
end
""",
]

"The test that measures: it puts 10,000 objects into a new set and asks for each one, in each round."
write_time_test(kind, rounds) = replace("""
function test_check()
    links = make_things(10000)
    nodes = KIND[]
    for link in links
        thing = link.thing
        if thing isa Node
            push!(nodes, thing)
        end
    end
    found = 0
    for round in 1:ROUNDS
        set = IdSet{KIND}()
        for node in nodes
            push!(set, node)
        end
        for node in nodes
            if node in set
                found = found + 1
            end
        end
    end
    return found == 10000 * ROUNDS
end
""", "KIND" => kind, "ROUNDS" => string(rounds))

const FORMS = ["a table with type parameters" => FORM_WITH_PARAMETERS, "a table with keys of the type Any" => FORM_WITH_OPEN_KEYS,
               "an index without type parameters" => FORM_WITH_INDEX]

"The result of a test in stock Julia, with a form of the set, or with the `IdSet` of Julia."
function run_in_julia(form, test)
    space = Module(:Probe)
    form === nothing && Core.eval(space, :(using Base: IdSet))
    try
        Base.include_string(space, string(form === nothing ? "" : SHARED_CODE * form, THINGS, test))
        return string(Base.invokelatest(() -> Base.invokelatest(getglobal(space, :test_check))))
    catch thrown
        return first(sprint(showerror, thrown), 80)
    end
end

"The answer of Giulia for a test, and the seconds of the command."
function run_in_giulia(send, form, test, number)
    branch = "probe-$number"
    program = send("branch", branch, "library")["program"]
    seconds = @elapsed answer = send("set", branch, "--from", string(program), "--all"; input = string(SHARED_CODE, form, THINGS, test))
    send("delete-branch", branch)
    isempty(answer["errors"]) || return "refused: " * answer["errors"][1]["message"], seconds
    answer["tests"]["passed"] == 1 && return "true", seconds
    problem = answer["tests"]["problems"][1]
    return problem["outcome"] == "failed" ? "false" : string(problem["outcome"], ": ", get(problem, "reason", "")), seconds
end

function run_probe(send)
    number = 0
    for (name, test) in TESTS
        println(name, "\n    Julia, the `IdSet` of Julia: ", run_in_julia(nothing, test))
        for (title, form) in FORMS
            occursin("for key in set", test) && form === FORM_WITH_OPEN_KEYS && continue           # this form has no `iterate`
            answer, _ = run_in_giulia(send, form, test, number += 1)
            println("    ", title, ": Julia ", run_in_julia(form, test), ", Giulia ", answer)
        end
    end
    for (kind, title) in ("Node" => "keys of an exact type", "Thing" => "keys of an abstract type")
        space = Module(:Times); Core.eval(space, :(using Base: IdSet))
        Base.include_string(space, THINGS * write_time_test(kind, 100))
        action = Base.invokelatest(getglobal, space, :test_check)
        Base.invokelatest(action)
        println(title, ", ns for each `push!` or `in`\n    Julia, the `IdSet` of Julia: ", round(Int, 1e9 * minimum(@elapsed(Base.invokelatest(action)) for _ in 1:6) / 2e6))
        for (form_title, form) in FORMS
            answers = [run_in_giulia(send, form, write_time_test(kind, rounds), number += 1) for _ in 1:6 for rounds in (1, 101)]
            place = findfirst(answer -> answer[1] != "true", answers)
            times = map(last, answers)
            println("    ", form_title, ": ", place === nothing ? round(Int, 1e9 * (minimum(times[2:2:end]) - minimum(times[1:2:end])) / 2e6) : answers[place][1])
        end
    end
end

function with_server(action, folder)
    root = dirname(@__DIR__); store = joinpath(folder, "store"); is_new = !isdir(store); mkpath(folder)
    server = open(Cmd(`$(joinpath(root, "giulia")) start $store`; dir = root))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        function send(arguments...; input = "")
            output = IOBuffer()
            process = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $(collect(String, arguments))`); stdin = IOBuffer(input), stdout = output))
            return read_json_answer((process.exitcode, String(take!(output))))
        end
        is_new && send("load", joinpath(root, "library"), "library")
        return action(send)
    finally
        kill(server); wait(server)
    end
end

with_server(run_probe, only(ARGS))
