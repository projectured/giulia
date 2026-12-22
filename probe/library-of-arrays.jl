# Do the functions of the folder library-of-arrays/ give the results of Julia? They are the groups for arrays, for functions that take a function,
# and for the order, which go into `library/` when Giulia has closures, type parameters, ranges and dictionaries. Stock Julia runs them here, in a
# module of their own together with the groups of `library/`, beside its own functions.
#
# Each kind of call gets random arguments. Equal means: the same result with the same type and the same bits, the same exception type, the same
# changes of the arguments, the same argument as the result, and for a function as an argument the same calls in the same order. Two `NaN`s are
# equal (decision 9 of the plan of the values). At the end, the program says which functions no kind of call has.
#
# Run: julia --startup-file=no probe/library-of-arrays.jl [<seed, 1>] [<arguments of each kind, 10000>] [<a part of the name of the kinds>]
#
# 8 processes share the kinds. Each function that is an argument has the same type `GivenFunction`, so Julia compiles one code for all of them.
using Random

const SEED = parse(Int, get(ARGS, 1, "1"))
const COUNT = parse(Int, get(ARGS, 2, "10000"))
const CHOSEN = get(ARGS, 3, "")
const PROCESS_COUNT = 8
const PROCESS = parse(Int, get(ARGS, 4, "0"))          # 0 is the process that starts the others

include(joinpath("library-of-arrays", "LoadLibrary.jl"))

# The random values

struct Point
    x::Int
    y::Int
end

const PIECES = ["", "a", "b", "ab", "B", "é", "日", "😀", "\xc3", "\xff", "a,b"]
const SPECIAL_INTS = [0, 1, -1, typemax(Int), typemin(Int)]
const SPECIAL_FLOATS = [0.0, -0.0, Inf, -Inf, NaN, -NaN, 1.0, -1.0, 0.1, floatmax(Float64), nextfloat(0.0), 1.0e308]

draw(random, ::Type{Int}) = rand(random) < 0.9 ? rand(random, -5:5) : rand(random, SPECIAL_INTS)
draw(random, ::Type{Float64}) = rand(random) < 0.7 ? rand(random, -5:5) / 4 : rand(random) < 0.5 ? randn(random) : rand(random, SPECIAL_FLOATS)
draw(random, ::Type{String}) = join(rand(random, PIECES, rand(random, 0:3)))
draw(random, ::Type{Char}) = rand(random, ['a', 'b', 'B', 'é', '日', '😀', "\xff"[1]])
draw(random, ::Type{Bool}) = rand(random, Bool)
draw(random, ::Type{Int32}) = rand(random, Int32[1, -1, 7, typemax(Int32)])
draw(random, ::Type{UInt8}) = rand(random, UInt8)
draw(random, ::Type{Symbol}) = rand(random, [:a, :b, :c, :ab])
draw(random, ::Type{Point}) = Point(rand(random, 1:3), rand(random, 1:3))
draw(random, ::Type{Nothing}) = nothing
draw(random, ::Type{Vector{T}}) where {T} = draw_list(random, T)
draw(random, ::Type{Tuple{A,B}}) where {A,B} = (draw(random, A), draw(random, B))
draw(random, ::Type{Union{Nothing,T}}) where {T} = rand(random) < 0.4 ? nothing : draw(random, T)
draw(random, ::Type{Any}) = draw(random, rand(random, Any[Int, Float64, String, Bool, Symbol, Point, Nothing]))

function draw_length(random)
    choice = rand(random)
    return choice < 0.8 ? rand(random, 0:6) : choice < 0.99 ? rand(random, 0:70) : rand(random, 900:2600)
end

"The length of a list whose sum depends on the order of the additions. Half of them are at a place where the order changes."
draw_long_length(random) = rand(random, Bool) ? rand(random, 0:3000) : rand(random, [2, 6, 16, 18, 34, 66, 1024, 1025, 2048, 2049, 2050]) + rand(random, -1:1)

draw_list(random, ::Type{T}, count = draw_length(random)) where {T} = T[draw(random, T) for _ in 1:count]
draw_range(random) = (from = rand(random, -5:5); from:(from + rand(random, -3:12)))
draw_step_range(random) = rand(random, -5:5):rand(random, [-3, -2, -1, 1, 2, 3]):rand(random, -5:5)
draw_count(random) = rand(random, -1:9)
"A place in a list, or beside it."
draw_place(random, items) = rand(random, 0:(length(items) + 2))
draw_place_range(random, items) = (from = rand(random, 0:(length(items) + 1)); from:(from + rand(random, -1:4)))

const ELEMENTS = [Int, Float64, String, Bool, Symbol, Point, Any, Union{Nothing,Int}, Vector{Int}, Tuple{Int,String}]
"The types whose values have an order in Julia."
const ORDERED = [Int, Float64, String, Bool, Char, Symbol, Vector{Int}, Tuple{Int,String}]
draw_items(random) = draw_list(random, rand(random, ELEMENTS))
draw_ordered(random) = draw_list(random, rand(random, ORDERED))
"A collection that is no array: a tuple, a text, a set of values or a rule."
draw_other(random) = (choice = rand(random, 1:4);
                      choice == 1 ? draw_tuple(random) : choice == 2 ? draw(random, String) :
                      choice == 3 ? Set(draw_list(random, Int, rand(random, 0:5))) : draw_rule(random))
"A tuple with values of one type, or of a few lists of types, because each list of types costs Julia a compile of each function."
draw_tuple(random) = rand(random, Bool) ? Tuple(draw_list(random, Symbol, rand(random, 0:4))) :
                     Tuple(draw(random, T) for T in rand(random, [(Int, String), (Float64, Nothing, Int), (Point,), (Bool, Bool, Bool)]))
draw_rule(random) = (item for item in draw_list(random, rand(random, [Int, String, Symbol])))
draw_collection(random) = (choice = rand(random); choice < 0.6 ? draw_items(random) : choice < 0.7 ? draw_range(random) : choice < 0.8 ? draw_step_range(random) : draw_other(random))

"A test of one value, which sometimes throws, or gives no `Bool`."
function draw_test(random)
    choice = rand(random)
    choice < 0.04 && return item -> 1
    choice < 0.08 && return item -> item isa Number && item > 2 ? throw(DomainError(item)) : false
    limit = rand(random, 0:3)
    return rand(random, [item -> item isa Number && item > limit, item -> hash(item) % 3 == limit % 3, item -> item == limit, item -> item isa String, item -> true, item -> false])
end

"A change of one value into a value of one type or of two types."
draw_change(random) = rand(random, [item -> (item,), item -> string(item), item -> item isa Number ? 1 : "no", item -> hash(item) % 7, item -> nothing, item -> item,
                                    item -> item isa Number && item > 4 ? throw(DomainError(item)) : 5])
"A change of one value into a number."
draw_number_change(random) = (scale = rand(random, -3:3); rand(random, [item -> scale * Int(hash(item) % 100), item -> Int(hash(item) % 1000) / 7 - scale, item -> hash(item) % 2 == 0]))

# The kinds of calls

struct Kind
    name::Symbol
    label::String
    draw::Function                                  # gives the arguments, and the keywords
    has_log::Bool                                   # whether the calls of a function that is an argument must be the same
end

const KINDS = Kind[]
"Add a kind of call. `draw_arguments` gives a tuple, or a tuple and the keywords."
function add_kind!(draw_arguments, name, label; has_log = true)
    push!(KINDS, Kind(name, label, random -> (drawn = draw_arguments(random); drawn isa Tuple{Tuple,NamedTuple} ? drawn : (drawn, (;))), has_log))
end

foreach(name -> add_kind!(random -> (draw_collection(random),), name, "a collection"), (:isempty, :only, :collect, :unique))
add_kind!(random -> (draw_collection(random),), :first, "a collection")
add_kind!(random -> (rand(random) < 0.7 ? draw_items(random) : rand(random) < 0.5 ? draw_range(random) : draw_step_range(random),), :last, "a list or a range")
add_kind!(random -> (rand(random) < 0.5 ? draw(random, String) : draw_tuple(random),), :last, "a text or a tuple")
foreach(name -> add_kind!(random -> (draw_items(random), draw_count(random)), name, "a list, a count"), (:first, :last))
foreach(name -> add_kind!(random -> (rand(random) < 0.5 ? draw_range(random) : draw_step_range(random), draw_count(random)), name, "a range, a count"), (:first, :last))
foreach(name -> add_kind!(random -> (draw(random, String), draw_count(random)), name, "a text, a count"), (:first, :last))
add_kind!(random -> (rand(random) < 0.8 ? draw_items(random) : draw_range(random),), :eachindex, "a list or a range")
add_kind!(random -> (Any, draw_collection(random)), :collect, "Any, a collection")
add_kind!(random -> (Float64, draw_list(random, Int)), :collect, "Float64, a list of Int")
add_kind!(random -> (T = rand(random, ELEMENTS); (draw(random, rand(random) < 0.8 ? T : Any), draw_list(random, T))), :in, "a value, a list")
add_kind!(random -> (draw(random, Any), draw_range(random)), :in, "a value, a range")
add_kind!(random -> (draw(random, Int), draw_step_range(random)), :in, "a value, a range with a step")
add_kind!(random -> (draw(random, Symbol), Tuple(draw_list(random, Symbol, rand(random, 0:4)))), :in, "a symbol, a tuple")
add_kind!(random -> (draw(random, Char), draw(random, String)), :in, "a character, a text")
add_kind!(random -> (draw(random, String), draw(random, String)), :in, "a text, a text")
add_kind!(random -> (T = rand(random, ELEMENTS); (draw_list(random, T), draw_list(random, T))), :append!, "two lists of one type")
add_kind!(random -> (Any[], draw_collection(random)), :append!, "a list of Any, a collection")
add_kind!(random -> (draw_list(random, Float64), draw_list(random, Int)), :append!, "a list of Float64, a list of Int")
add_kind!(random -> (items = draw_items(random); (items, items)), :append!, "a list, the same list")
add_kind!(random -> (T = rand(random, ELEMENTS); (draw_list(random, T), draw_list(random, T))), :vcat, "two lists of one type")
add_kind!(random -> (lists = (draw_list(random, Any), draw_items(random)); rand(random, Bool) ? lists : reverse(lists)), :vcat, "a list, a list of Any")
add_kind!(random -> (draw_list(random, Int), rand(random, Bool) ? draw_range(random) : draw_list(random, Union{Nothing,Int})), :vcat, "a list of Int, a range or a wider list")
add_kind!(random -> (T = rand(random, [Int, String, Symbol, Point]); (draw(random, T), draw_list(random, rand(random, Bool) ? T : Any))), :vcat, "a value, a list")
add_kind!(random -> (T = rand(random, [Int, String, Symbol, Point]); (draw_list(random, rand(random, Bool) ? T : Any), draw(random, T))), :vcat, "a list, a value")
foreach(n -> add_kind!(random -> (T = rand(random, ELEMENTS); Tuple(draw_list(random, T) for _ in 1:n)), :vcat, "$n lists of one type"), 3:4)
add_kind!(random -> (T = rand(random, ELEMENTS); items = draw_list(random, T); (items, draw_place(random, items), draw(random, T))), :insert!, "a list, a place, a value")
add_kind!(random -> (items = draw_list(random, Float64); (items, draw_place(random, items), draw(random, Int))), :insert!, "a list of Float64, a place, an Int")
add_kind!(random -> (T = rand(random, ELEMENTS); (draw_list(random, T), draw(random, T))), :pushfirst!, "a list, a value")
foreach(name -> add_kind!(random -> (draw_items(random),), name, "a list"), (:popfirst!, :empty!, :unique!))
add_kind!(random -> (items = draw_items(random); (items, draw_place(random, items))), :deleteat!, "a list, a place")
add_kind!(random -> (items = draw_items(random); (items, draw_place_range(random, items))), :deleteat!, "a list, places")
add_kind!(random -> (items = draw_items(random); (items, rand(random, -1:length(items)))), :resize!, "a list, a smaller count")
add_kind!(random -> (rand(random) < 0.7 ? draw_items(random) : draw_range(random),), :reverse, "a list or a range")
add_kind!(random -> (draw(random, rand(random, ELEMENTS)), draw_count(random)), :fill, "a value, a count")
add_kind!(random -> (draw_count(random),), :zeros, "a count")
add_kind!(random -> (rand(random, [Int, Float64, Int32, UInt8]), draw_count(random)), :zeros, "a type, a count")

foreach(name -> add_kind!(random -> (draw_test(random), draw_collection(random)), name, "a test, a collection"), (:any, :all, :count))
foreach(name -> add_kind!(random -> (draw_list(random, rand(random) < 0.95 ? Bool : Any),), name, "a list of Bool"), (:any, :all))
add_kind!(random -> (draw_change(random), draw_collection(random)), :foreach, "a function, a collection")
add_kind!(random -> (draw_test(random), rand(random) < 0.8 ? draw_items(random) : draw_range(random)), :filter, "a test, a list or a range")
add_kind!(random -> (draw_change(random), rand(random) < 0.8 ? draw_items(random) : draw_range(random)), :map, "a function, a list or a range")
add_kind!(random -> (draw_change(random), draw_rule(random)), :map, "a function, a rule")
add_kind!(random -> (rand(random, [(a, b) -> (a, b), (a, b) -> string(a, b), (a, b) -> a == b]), draw_items(random), draw_list(random, rand(random, [Int, String]))), :map, "a function, two lists")
foreach(name -> add_kind!(random -> (draw_test(random), rand(random) < 0.8 ? draw_items(random) : draw_range(random)), name, "a test, a list or a range"), (:findfirst, :findlast))
add_kind!(random -> (draw_test(random), draw_tuple(random)), :findfirst, "a test, a tuple")
foreach(name -> add_kind!(random -> (letter = draw(random, Char); (rand(random, [other -> other == letter, other -> other != letter]), draw(random, String))), name, "a test, a text"), (:findfirst, :findlast))
foreach(name -> add_kind!(random -> (draw(random, Char), draw(random, String)), name, "a character, a text"), (:findfirst, :findlast))
foreach((:maximum, :minimum)) do name
    add_kind!(random -> (draw_list(random, rand(random, [Int, Float64, String])),), name, "a list")
    add_kind!(random -> (rand(random) < 0.5 ? draw_range(random) : (item for item in draw_list(random, Int)),), name, "a range or a rule")
    add_kind!(random -> ((draw_list(random, Int),), (; init = draw(random, Int))), name, "a list, init")
    add_kind!(random -> (draw_number_change(random), draw_items(random)), name, "a function, a list")
    add_kind!(random -> ((item -> Int(hash(item) % 50), draw_items(random)), (; init = 0)), name, "a function, a list, init")
end
add_kind!(random -> (T = rand(random, [Int, String]); (T == Int ? rand(random, [+, *, -]) : *, draw_list(random, T, max(1, draw_length(random))))), :reduce, "a function, a list")
add_kind!(random -> (rand(random, [vcat, (a, b) -> vcat(a, b)]), draw_list(random, Vector{Int}, rand(random, 1:6))), :reduce, "vcat, lists")
add_kind!(random -> ((vcat, [draw_list(random, Int) for _ in 1:rand(random, 0:5)]), (; init = Int[])), :reduce, "vcat, lists, init")
add_kind!(random -> (((a, b) -> 3 * a - b, (item for item in draw_list(random, Int))), (; init = draw(random, Int))), :reduce, "a function, a rule, init")
foreach(init -> add_kind!(random -> (arguments = (rand(random, [(a, b) -> a - 2 * b, -]), rand(random) < 0.7 ? draw_list(random, Int) : Tuple(draw_list(random, Int, rand(random, 0:4))));
                                     init ? (arguments, (; init = draw(random, Int))) : arguments), :foldr, init ? "a function, a list, init" : "a function, a list"), (false, true))
add_kind!(random -> ((a, b) -> (a, b), draw_list(random, Symbol, rand(random, 1:6))), :foldr, "a function that makes pairs, a list")
foreach(T -> add_kind!(random -> (draw_list(random, T),), :sum, "a list of $T"), (Int, Float64, Bool, Int32, UInt8))
add_kind!(random -> ([rand(random) < 0.9 ? randn(random) * 10.0^rand(random, -9:9) : draw(random, Float64) for _ in 1:draw_long_length(random)],), :sum, "a long list of Float64")
add_kind!(random -> (number -> number / 7, [rand(random, 1:1000) for _ in 1:draw_long_length(random)]), :sum, "a function, a long list")
add_kind!(random -> ((a, b) -> a - 3 * b, [rand(random, 1:1000) for _ in 1:max(1, draw_long_length(random))]), :reduce, "a function, a long list")
add_kind!(random -> (rand(random) < 0.5 ? draw_range(random) : draw_step_range(random),), :sum, "a range")
foreach(T -> add_kind!(random -> ((draw_list(random, T),), (; init = zero(T))), :sum, "a list of $T, init"), (Int, Float64))
add_kind!(random -> (items = draw_list(random, rand(random, [Int, Float64, Bool])); (isempty(items) ? (1,) : (item for item in items),)), :sum, "a rule")
add_kind!(random -> (((item for item in draw_list(random, rand(random, [Int, Float64]))),), (; init = 0)), :sum, "a rule, init")
add_kind!(random -> (draw_number_change(random), draw_items(random)), :sum, "a function, a list")
add_kind!(random -> ((draw_number_change(random), draw_items(random)), (; init = 0)), :sum, "a function, a list, init")
add_kind!(random -> (draw_number_change(random), draw_tuple(random)), :sum, "a function, a tuple")
foreach(n -> add_kind!(random -> Tuple(rand(random) < 0.9 ? draw(random, Union{Nothing,rand(random, [Int, String])}) : Some(draw(random, Union{Nothing,Int})) for _ in 1:n), :something, "$n values"), 1:4)

const ORDERS = [(;), (; rev = true), (; by = item -> hash(item) % 5), (; by = item -> hash(item) % 5, rev = true), (; lt = (a, b) -> isless(b, a)), (; by = string),
                (; by = item -> hash(item) % 40 == 0 ? throw(DomainError(item)) : 1)]
foreach(name -> add_kind!(random -> ((draw_ordered(random),), rand(random, ORDERS)), name, "a list with an order"; has_log = false), (:sort!, :sort, :sortperm, :issorted))
foreach(name -> add_kind!(random -> (draw_list(random, rand(random, [Point, Any])),), name, "a list without an order"), (:sort!, :sort))
# Without a keyword, Julia gives a range here, and the library a list.
add_kind!(random -> ((draw_range(random),), rand(random, ORDERS[2:end])), :sortperm, "a range, an order"; has_log = false)
add_kind!(random -> (T = rand(random, ORDERED); (sort!(draw_list(random, T)), draw(random, T))), :searchsortedlast, "a sorted list, a value")
add_kind!(random -> (draw_list(random, Int), draw(random, Int)), :searchsortedlast, "a list that is not sorted, a value")
add_kind!(random -> (rand(random) < 0.5 ? draw_list(random, Float64) : draw_ordered(random),), :argmin, "a list")
add_kind!(random -> (draw_number_change(random), rand(random) < 0.7 ? draw_items(random) : draw_range(random)), :argmin, "a function, a list or a range")

# The comparison

struct Thrown
    name::Symbol
end

"The outcome of a call: the result, the arguments after it, the calls of the functions among them, and the argument that is the result."
struct Outcome
    result::Any
    arguments::Any
    log::Vector{Any}
    place::Int
end

"A function that is an argument. It notes the values of each call."
struct GivenFunction <: Function
    change::Any
    log::Vector{Any}
end
(given::GivenFunction)(items...) = (push!(given.log, items); given.change(items...))

"The arguments of one call: a list is a copy, because the call can change it, and one list at two places stays one list."
function copy_arguments(@nospecialize(arguments), log)
    copies = IdDict{Any,Any}()
    return Any[argument isa Vector ? get!(() -> copy(argument), copies, argument) :
               argument isa Function && !(argument in (vcat, +, *, -)) ? GivenFunction(argument, log) : argument for argument in arguments]
end

function run_call(@nospecialize(called), kind, @nospecialize(arguments), @nospecialize(keywords))
    log, order_log = Any[], Any[]
    given = copy_arguments(arguments, log)
    given_keywords = [name => value isa Function ? GivenFunction(value, order_log) : value for (name, value) in pairs(keywords)]
    result = try
        called(given...; given_keywords...)
    catch exception
        exception isa InterruptException && rethrow()
        Thrown(nameof(typeof(exception)))
    end
    place = Base.findfirst(argument -> argument isa Vector && argument === result, given)
    return Outcome(result, result isa Thrown ? nothing : filter(argument -> argument isa Vector, given), kind.has_log ? log : Any[], place === nothing ? 0 : place)
end

"Whether two values have the same type and the same parts. A range without a step has one type in the library, and two in Julia."
function is_same(@nospecialize(a), @nospecialize(b))
    a === b && return true
    a isa Base.OneTo && b isa UnitRange && return a == b
    typeof(a) == typeof(b) || return false
    a isa Float64 && return isnan(a) && isnan(b)
    a isa Vector && return length(a) == length(b) && have_same_items(a, b)
    a isa Set && return a == b
    a isa Union{Number,Symbol,Type} && return false
    return fieldcount(typeof(a)) > 0 && all(place -> is_same(getfield(a, place), getfield(b, place)), 1:fieldcount(typeof(a)))
end

function have_same_items(@nospecialize(a), @nospecialize(b))
    for place in 1:length(a)
        is_same(a[place], b[place]) || return false
    end
    return true
end

describe(outcome) = first(repr(outcome.result), 200) * (outcome.place == 0 ? "" : ", the argument $(outcome.place)") * (isempty(outcome.log) ? "" : ", after $(length(outcome.log)) calls")

"Run each kind with `count` random arguments, and print the shortest calls that differ. The last line has the counts for the process that started this one."
function compare_kinds(kinds, count)
    all_different = all_thrown = 0
    for kind in kinds
        random = MersenneTwister(hash((kind.name, kind.label), UInt(SEED)))
        of_julia, own = getglobal(Base, kind.name), getglobal(Library, kind.name)
        different = Tuple{String,String,String}[]
        thrown = 0
        start = time()
        for _ in 1:count
            arguments, keywords = kind.draw(random)
            expected = run_call(of_julia, kind, arguments, keywords)
            given = run_call(own, kind, arguments, keywords)
            thrown += expected.result isa Thrown
            is_same(expected, given) || push!(different, (first(repr(arguments), 200) * (isempty(keywords) ? "" : " $keywords"), describe(expected), describe(given)))
        end
        time() - start > 5 && println("$(kind.name) of $(kind.label): $(round(time() - start; digits = 1)) s")
        all_different += length(different)
        all_thrown += thrown
        flush(stdout)
        isempty(different) && continue
        println("$(kind.name) of $(kind.label): $(length(different)) of $count differ")
        for (arguments, expected, given) in first(sort!(different; by = part -> length(first(part))), 3)
            println("    $arguments\n        Julia: $expected\n        own:   $given")
        end
    end
    println("counts $(length(kinds) * count) $all_thrown $all_different")
end

# These functions are parts of the others. Julia has no function with their names, or the group for numbers has a comparison of its own.
const PARTS = (:check_count, :join_types, :delete_items!, :fold_from_left, :fold_in_halves, :widen_number, :add_numbers, :add_list, :add_floats_in_halves,
               :add_floats_in_rows, :is_before, :sort_part!, :merge_halves!, :is_smaller, :identity, :max, :min)
const HEADS = filter(!isnothing, map(get_method_head, reduce(vcat, map(list_definitions, NEW_GROUPS))))
const MISSING = setdiff(unique(first.(HEADS)), PARTS, [kind.name for kind in KINDS])
PROCESS == 0 && !isempty(MISSING) && println("no kind of call has: ", join(MISSING, ", "))

const CHOSEN_KINDS = filter(kind -> occursin(CHOSEN, "$(kind.name) of $(kind.label)"), KINDS)
if PROCESS == 0
    command = Cmd(`$(Base.julia_cmd()) --startup-file=no $(@__FILE__) $SEED $COUNT $CHOSEN`)
    counts, finished = zeros(Int, 3), Ref(0)
    @sync for number in 1:PROCESS_COUNT
        @async for line in eachline(ignorestatus(`$command $number`))
            found = match(r"^counts (\d+) (\d+) (\d+)$", line)
            found === nothing ? println(line) : (counts .+= parse.(Int, found.captures); finished[] += 1)
        end
    end
    println("$(counts[1]) calls of $(length(CHOSEN_KINDS)) kinds, $(counts[2]) of them throw in Julia, $(counts[3]) differ", finished[] == PROCESS_COUNT ? "" : ", and a process ended before its end")
    exit(counts[3] == 0 && isempty(MISSING) && finished[] == PROCESS_COUNT ? 0 : 1)
end
compare_kinds(CHOSEN_KINDS[PROCESS:PROCESS_COUNT:end], COUNT)
