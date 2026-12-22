# What does stock Julia give for each function that is an operation of the language, and for each list of types of the language? And what does Giulia accept
# today?
#
# For each function and each list of types, the probe asks Julia whether a method fits, and runs the function with some values of each type. A list is in one
# of these groups:
#   same           Giulia accepts it today, and gives the type of Julia
#   other type     Giulia accepts it today, and gives another type than Julia. This must not occur.
#   numbers        only Julia accepts it, and each value is a number, a `Bool` or a `Char`: section 5 of the plan
#   fallback       only Julia accepts it, with a method that takes each type: `==`, `!=`, `<` and so on without a method for the types
#   only Julia     each other list that only Julia accepts: the list of proposal P2
#   always throws  a method of Julia fits, and it throws for each value of the probe
#   no method      no method of Julia fits, or the one that fits only asks for a method that does not exist, as `<` asks for `isless`
# The second table is for a place with a type, such as a field or an element: which value `convert` takes.
#
# Run: julia --startup-file=no --compile=min -O0 --project probe/operations-of-julia.jl [<file for the whole list>]
# Julia then interprets the code of the probe, because it runs each function only a few times for each list of types. Build the package before, without the two
# flags: `julia --project -e 'using Giulia'`. Else they make the build slow too. The probe needs about 70 s.
using Giulia: make_program, check_program, is_valid

struct Point; x::Int; y::Int; end
mutable struct Counter; count::Int; end
const DEFINITIONS = "struct Point\n x::Int\n y::Int\nend\nmutable struct Counter\n count::Int\nend\n"

# ── the types and their values ─────────────────────────────────────────────
const WHOLE = [Int, Int32, Int16, Int8, UInt64, UInt32, UInt16, UInt8]
const FLOATS = [Float64, Float32]
const NUMBERS = [WHOLE; FLOATS; Bool; Char]
make_values(::Type{T}) where {T<:Integer} = T[1, 2, 0, typemax(T), typemin(T)]
make_values(::Type{T}) where {T<:AbstractFloat} = T[1, 2, 0.5, -0.0, Inf]
make_values(::Type{Bool}) = [true, false]
make_values(::Type{Char}) = ['a', '\0', 'é']
make_values(::Type{Symbol}) = [:a, :b]
make_values(::Type{String}) = ["ab", "", "é"]
make_values(::Type{Ptr{T}}) where {T} = [Ptr{T}(0), Ptr{T}(8)]
make_values(::Type{Nothing}) = [nothing]
make_values(::Type{DataType}) = [Int, String]
make_values(::Type{Vector{Int}}) = [[1, 2], [3]]
make_values(::Type{Vector{Float64}}) = [[1.0, 2.0], [3.5]]
make_values(::Type{Vector{UInt8}}) = [UInt8[1, 2], UInt8[3]]
make_values(::Type{Vector{String}}) = [["a", "b"], ["c"]]
make_values(::Type{Vector{Any}}) = [Any[1, "a"], Any[nothing]]
make_values(::Type{Point}) = [Point(1, 2)]
make_values(::Type{Counter}) = [Counter(1)]
const ARRAYS = [Vector{Int}, Vector{Float64}, Vector{UInt8}, Vector{String}, Vector{Any}]
const TYPES = Any[NUMBERS; Symbol; String; Ptr{Nothing}; Ptr{UInt8}; Nothing; DataType; ARRAYS; Point; Counter]
get_class(T) = T in WHOLE ? "whole number" : T in FLOATS ? "float" : T <: Ptr ? "address" : T === Vector{Any} ? "array of `Any`" : T <: Vector ? "array" :
    T in (Point, Counter) ? "struct" : string("`", T, "`")
show_type(T) = T === Ptr{Nothing} ? "Ptr{Cvoid}" : replace(string(T), "Main." => "", r"\bInt64\b" => "Int")

# ── the functions ──────────────────────────────────────────────────────────
# Each function with the numbers of its arguments, and how a program of Giulia writes the call.
round_to_int(a) = round(Int, a)
reinterpret_as_int(a) = reinterpret(Int, a)
const FUNCTIONS = Any[
    (getindex, 1, "a[]"), (getindex, 2, "a[b]"), (getindex, 3, "a[b, c]"), (setindex!, 2, "a[] = b"), (setindex!, 3, "a[c] = b"),
    (length, 1, "length(a)"), (push!, 2, "push!(a, b)"), (pop!, 1, "pop!(a)"), (copy, 1, "copy(a)"), (codeunit, 2, "codeunit(a, b)"), (ncodeunits, 1, "ncodeunits(a)"),
    (!, 1, "!a"), (-, 1, "-a"), (sqrt, 1, "sqrt(a)"), (round, 1, "round(a)"),
    (Int, 1, "Int(a)"), (UInt8, 1, "UInt8(a)"), (Float64, 1, "Float64(a)"), (Bool, 1, "Bool(a)"), (Char, 1, "Char(a)"), (Symbol, 1, "Symbol(a)"), (String, 1, "String(a)"),
    (round_to_int, 1, "round(Int, a)"), (reinterpret_as_int, 1, "reinterpret(Int, a)"),
    ((f, 2, "a $f b") for f in (+, -, *, /, ^, &, |, <<, >>>, <, >, <=, >=, ==, !=))..., (div, 2, "div(a, b)"), (rem, 2, "rem(a, b)"), (xor, 2, "xor(a, b)")]
is_statement(call) = startswith(call, "push!") || startswith(call, "a[") && endswith(call, "= b")

const THROWN = Dict{Any,Set{Any}}()                                       # the types of the exceptions for a list of types
# What Julia does: the types of the results for all values, or an empty list when each run throws. `nothing` when there is no method.
function run_julia(f, types)
    hasmethod(f, Tuple{types...}) || return nothing
    results = Set{Any}(); has_method = false; key = (f, types)
    values = Any[make_values(T) for T in types]
    f === (^) && types[2] <: Integer && types[2] !== Bool && (values[2] = types[2][1, 2, 0])                # a text to a large power fills the memory
    for arguments in Iterators.product(values...)
        try
            push!(results, typeof(f(deepcopy(arguments)...))); has_method = true
        catch exception
            exception isa MethodError || (has_method = true; push!(get!(Set{Any}, THROWN, key), typeof(exception)))
        end
    end
    return has_method ? sort!(collect(results); by = string) : nothing
end
is_fallback(f, types) = f in (round_to_int, reinterpret_as_int) ? false : (m = which(f, Tuple{types...}); all(p -> p === Any || p isa TypeVar && p.ub === Any, Base.unwrap_unionall(m.sig).parameters[2:end]))

# What Giulia does today: the type of the result, or `nothing` when it refuses the method.
function write_method(name, call, types)
    arguments = join((string("abc"[j], "::", show_type(T)) for (j, T) in enumerate(types)), ", ")
    return is_statement(call) ? "function $name($arguments)\n $call\n return 1\nend\n" : "function $name($arguments)\n return $call\nend\n"
end
can_read(call, count) = try; make_program(write_method("f", call, fill(Int, count))); true; catch; false; end
const READ_FORMS = Dict(call => can_read(call, count) for (_, count, call) in FUNCTIONS)
function ask_giulia(calls)
    answers = Vector{Any}(nothing, length(calls)); read = filter(i -> READ_FORMS[calls[i][1]], eachindex(calls))
    for part in Iterators.partition(read, 1000)
        checks = check_program(make_program(DEFINITIONS * join(write_method("f$i", calls[i]...) for i in part)))
        for i in part
            check = checks[replace(string("f$i(", join(map(show_type, calls[i][2]), ", "), ")"), "Cvoid" => "Nothing")]
            is_valid(check) && (answers[i] = check.result_type)
        end
    end
    return answers
end

# ── the operations ─────────────────────────────────────────────────────────
rows = Any[]
for (f, count, call) in FUNCTIONS, types in Iterators.product(ntuple(_ -> TYPES, count)...); push!(rows, (f, call, collect(Any, types))); end
println(length(rows), " lists of types for ", length(FUNCTIONS), " forms and ", length(TYPES), " types")
println("the reader of Giulia refuses these forms for each type: ", join((call for (_, _, call) in FUNCTIONS if !READ_FORMS[call]), ", ")); flush(stdout)
t = time(); ours = ask_giulia([(call, types) for (_, call, types) in rows]); println("Giulia: ", round(time() - t; digits = 1), " s"); flush(stdout)
t = time(); theirs = [run_julia(f, types) for (f, _, types) in rows]; println("Julia: ", round(time() - t; digits = 1), " s"); flush(stdout)
function find_group((f, call, types), mine, results)
    mine === nothing || return results !== nothing && !isempty(results) && (is_statement(call) || mine == "Any" || map(string, results) == [replace(mine, r"\bInt\b" => "Int64")]) ? "same" : "other type"
    results === nothing && return "no method"
    isempty(results) && return "always throws"
    all(in(NUMBERS), types) && return "numbers"
    return is_fallback(f, types) ? "fallback" : "only Julia"
end
groups = map(find_group, rows, ours, theirs)
const GROUPS = ["same", "other type", "numbers", "fallback", "only Julia", "always throws", "no method"]
println("\n", rpad("form", 16), join(lpad.(GROUPS, 15)))
for (f, count, call) in FUNCTIONS
    println(rpad(call, 16), join(lpad(sum(i -> rows[i][2] == call && groups[i] == g, eachindex(rows)), 15) for g in GROUPS))
end
println(rpad("all", 16), join(lpad(sum(==(g), groups), 15) for g in GROUPS))
for i in eachindex(rows); groups[i] == "other type" && println("OTHER TYPE: ", rows[i][2], " ", rows[i][3], " Giulia ", ours[i], ", Julia ", theirs[i]); end

function show_classes(group)
    println("\n── ", group, " ──")
    found = Dict{Any,Dict{Any,Int}}()
    for i in eachindex(rows)
        groups[i] == group && (group != "fallback" || !(rows[i][1] in (==, !=))) || continue
        key = (rows[i][2], join(map(get_class, rows[i][3]), ", ")); inner = get!(Dict{Any,Int}, found, key)
        result = group == "always throws" ? join(sort!([string(E) for E in THROWN[(rows[i][1], rows[i][3])]]), " or ") : join(map(show_type, something(theirs[i], [])), " or "); inner[result] = get(inner, result, 0) + 1
    end
    order = Dict(call => i for (i, (_, _, call)) in enumerate(FUNCTIONS))
    for ((call, classes), results) in sort!(collect(found); by = p -> (order[p[1][1]], p[1][2]))
        println(rpad(call, 14), rpad(classes, 58), join((string(r, " (", n, ")") for (r, n) in first(sort!(collect(results); by = last, rev = true), 6)), ", "))
    end
end
foreach(show_classes, ["only Julia", "fallback", "always throws"])
println("the other lists of the group \"fallback\" are `==` and `!=`, which take each pair of types")

# The type of the result for two numbers, as a table of the first type and the second type.
function show_numbers(f)
    println("\n── `", f, "` of two numbers ──"); short = map(show_type, NUMBERS)
    println(rpad("", 9), join(lpad.(short, 9)))
    for A in NUMBERS
        cells = map(NUMBERS) do B
            results = run_julia(f, Any[A, B]); results === nothing ? "-" : isempty(results) ? "throws" : join(map(show_type, results), "/")
        end
        println(rpad(show_type(A), 9), join(lpad.(cells, 9)))
    end
end
foreach(show_numbers, [+, -, *, /, ^, div, rem, &, <<, <, ==])
println("\nfunctions with the same table: ", join((string(f, " as ", g) for (f, g) in ((|, &), (xor, &), (>>>, <<), (>, <), (<=, <), (>=, <), (!=, ==))
    if all(run_julia(f, Any[A, B]) == run_julia(g, Any[A, B]) for A in NUMBERS, B in NUMBERS)), ", "))

# ── a place with a type ────────────────────────────────────────────────────
println("\n── a value of the type of the column goes into a place with the type of the row ──")
println("y: each value of the probe, some: some of them, throws: none, -: `convert` has no method")
const PLACES = Any[TYPES; Any; Union{Nothing,Float64}; Union{Nothing,Int}; Exception]
function fill_place(T, S)
    S <: T && return "y"
    hasmethod(convert, Tuple{Type{T},S}) || return "-"
    taken = count(make_values(S)) do value
        try; convert(T, value) isa T; catch; false; end
    end
    return taken == 0 ? "throws" : taken == length(make_values(S)) ? "y" : "some"
end
const SHORT = Dict("Vector{Float64}" => "[Float]", "Vector{Int}" => "[Int]", "Vector{UInt8}" => "[UInt8]", "Vector{String}" => "[String]", "Vector{Any}" => "[Any]", "Ptr{Cvoid}" => "Ptr", "Ptr{UInt8}" => "PtrU8",
                   "DataType" => "DataTyp")
shorten(name) = get(SHORT, name, name)
println(rpad("", 24), join(lpad(shorten(show_type(S)), 9) for S in TYPES))
for T in PLACES; println(rpad(show_type(T), 24), join(lpad(fill_place(T, S), 9) for S in TYPES)); end

if !isempty(ARGS)
    open(ARGS[1], "w") do io
        for i in eachindex(rows); groups[i] == "no method" || println(io, join([rows[i][2], join(map(show_type, rows[i][3]), ", "), groups[i], something(ours[i], ""), join(map(show_type, something(theirs[i], [])), " or ")], "\t")); end
    end
end
