# Which calls of the library functions of Julia does Giulia refuse? The probe gives the numbers for the plan the-library-gets-the-functions-that-it-lacks.md.
#
#   julia --project probe/missing-library-functions.jl [<more.gl>]
#
# Each line of `FORMS` has the number of an entry of the list in the plan and a call. The number 0 stands for a call that Giulia had at the first measure, and `-` for one that
# is no value in the language. The probe loads the library of this folder into a new store, writes one function and one test for each call, and compares the print of the value with
# the print of stock Julia. With `more.gl`, the library also gets the functions of this file, so a person can see which calls they add. The calls run beside the whole library, because
# a call can have other methods there. The probe changes no file.
using Giulia
include("../test/Setup.jl")
load_helpers("GitUse", "NewServerUse")

const FORMS = [(String(entry), String(call)) for (entry, call) in split.(split(raw"""
8 floor(Int32, 2.5)
8 ceil(Int32, 2.5)
0 floor(Int, 2.5)
8 typemax(UInt32)
8 typemax(UInt64)
3 max(Int32(1), Int32(2))
3 max(1, Int32(2))
3 max(Float32(1), Float32(2))
3 max(UInt8(1), UInt8(2))
3 max('a', 'b')
3 max("a", "b")
3 max(1, 2, 3, 4)
3 max(1.0, 2.0, 3.0, 4.0)
0 clamp(2.5, 0, 2)
7 clamp(1, 0.5, 2.5)
7 clamp(2.5, 0, 2.0)
0 mod(2.5, 2)
0 mod(5, 2.5)
0 mod1(5, 3)
0 fld(5, 3)
0 cld(5, 3)
0 divrem(5, 3)
11 minmax(3, 1)
0 ndigits(123)
0 log10(100)
0 isinteger(2.0)
0 isinteger(2)
0 iszero(0)
0 isfinite(2.5)
11 trailing_zeros(UInt64(8))
11 count_ones(UInt64(7))
0 sind(30.0)
11 sincosd(30.0)
0 rad2deg(3.0)
0 deg2rad(90.0)
0 atan(1.0)
0 atan(1.0, 2.0)
0 hypot(3, 4)
6 first(Dict(1 => 2))
6 first(values(Dict(1 => 2)))
6 only(values(Dict(1 => 2)))
6 maximum(values(Dict(1 => 2)))
6 maximum(x -> x + 1, values(Dict(1 => 2)))
6 maximum(x -> first(x), keys(Dict((1, 2) => 2)); init = 0)
0 sum(x -> x + 1, [1, 2]; init = 0)
6 sum(x -> x + 1, values(Dict(1 => 2)))
2 map(x -> x + 1, [1, 2])
0 map(x -> x + 1, (1, 2))
2 map((x, y) -> x + y, [1, 2], [3, 4])
2 map((x, y, z) -> x + y + z, [1, 2], [3, 4], [5, 6])
2 map((x, y, z) -> x + y + z, (1, 2), (3, 4), (5, 6))
2 map(x -> x + 1, 1:3)
11 vcat(Pair{Int,Any}[1 => 2], [3 => 4])
0 vcat([1, 2], 3)
0 vcat(1, [2, 3])
0 join([:a, :b], ",")
0 join((1, "a"), ",")
4 get((a = 1,), :b, 2)
4 get(() -> 3, (a = 1,), :b)
4 get([1, 2], 3, 0)
4 get((1, 2), 3, 0)
0 haskey((a = 1,), :a)
5 collect(Int, [1, 2])
5 collect(Any, (1, 2))
5 collect((1, 2))
- collect(x + 1 for x in [1, 2])
- collect(enumerate(["a"]))
- collect(zip([1], [2]))
11 similar([1, 2], 2)
11 argmax([1, 3, 2])
0 argmin([3, 1, 2])
11 findlast(x -> x > 1, (1, 2, 3))
11 findfirst(x -> x > 1, (1, 2, 3))
0 findlast(x -> x > 1, [1, 2, 3])
0 zeros(Int, 2)
0 zeros(2)
0 fill(1, 2)
0 ones(2)
0 trues(2)
0 unique!([1, 1, 2])
11 unique((1, 1, 2))
11 prepend!([1], [2])
0 searchsortedlast([1, 3], 2)
0 sortperm([3, 1, 2])
0 sortperm([3, 1, 2]; rev = true)
0 sort([3, 1]; by = x -> -x)
0 issorted([1, 2])
0 reduce(+, [1, 2])
0 reduce((x, y) -> x * y, [2, 3]; init = 1)
11 mapreduce(x -> x + 1, +, [1, 2])
0 foldl((x, y) -> x - y, [5, 1])
0 merge((a = 1,), (b = 2,))
0 merge(Dict(1 => 2), Dict(3 => 4))
0 merge!(Dict(1 => 2), Dict(3 => 4))
0 isidentifier("abc")
0 isidentifier(:abc)
11 iscntrl('\n')
11 isvalid('a')
0 lpad("a", 3)
0 rpad("a", 3)
0 lpad(5, 3, '0')
0 uppercasefirst("abc")
11 titlecase("ab cd")
11 escape_string("a\n")
11 ismissing(1)
0 homedir() isa String
0 getpid() isa Int32
1 Sys.username() isa String
0 nameof(Int)
10 convert(Float64, 1)
10 convert(Int, 2.0)
10 convert(Any, 1)
0 summary([1, 2])
0 sprint(show, 1)
12 sprint(io -> escape_raw_string(io, "a"))
0 escape_raw_string("a", '"')
11 extrema([3, 1])
11 axes([1, 2], 1)
9 (function () items = [1, 2, 3]; items[[3, 1]] = [8, 9]; return items end)()
9 (function () items = [1, 2, 3]; items[1:2] = [8, 9]; return items end)()
3 maximum(codeunits("abc"))
6 collect(Base.Iterators.take([3, 1, 2], 2))
11 symdiff([1, 2], [2, 3])
0 popat!([1, 2], 1)
0 sum((1, 2))
0 sum(Any[1, 2])
0 count(isspace, "a b")
"""  , "\n"; keepempty = false), " "; limit = 2)]
const ENTRIES = first.(FORMS)
const CALLS = last.(FORMS)

module Stock
using Base: isidentifier, escape_raw_string
end

"The value of a call in stock Julia, as `repr` prints it."
function find_expected_print(call)
    try
        return repr(Core.eval(Stock, Meta.parse("(() -> $call)()")))
    catch exception
        return "throws " * sprint(showerror, exception)
    end
end

"The text of a function and of its test. A call that starts with `(function` has several statements."
function write_form(number, expected)
    # `take` is a function of the library in Giulia, without the module.
    call = replace(CALLS[number], "Base.Iterators." => "")
    statements = match(r"^\(function \(\) (.*) end\)\(\)$", call)
    body = statements === nothing ? "return repr($call)" : replace(statements[1], "; " => "\n    ", "return items" => "return repr(items)")
    return "function use_form_$number()\n    $body\nend\n\nfunction test_form_$number()\n    return use_form_$number() == $(repr(expected))\nend\n"
end

"""
Give all the calls to the server in one edit. Return its answer, and the messages for the calls that the reader refuses. Such a call hides the errors of the others, so the
edit goes again without it.
"""
function ask_for_forms(ask, expected)
    waiting = collect(eachindex(CALLS)); refused = Dict{Int,String}()
    for round in 1:6
        texts = [write_form(number, expected[number]) for number in waiting]
        answer = ask("set", "library", "forms.gl", "--whole", "--all"; input = join(texts, "\n"))
        found = length(refused)
        if !contains(answer, "\"slot\"")
            ends = cumsum(count(==('\n'), text) + 1 for text in texts)
            for error in eachmatch(r"\"line\": (\d+), \"message\": \"((?:[^\"\\]|\\.)*)\"", answer)
                place = findfirst(>=(parse(Int, error[1])), ends)
                place === nothing || get!(refused, waiting[place], error[2])
            end
        end
        length(refused) == found && return answer, refused
        filter!(number -> !haskey(refused, number), waiting)
    end
    error("the reader refuses a call in each of 6 rounds")
end

function print_report(answer, refused, expected)
    contains(answer, "\"passed\": ") || error("the server did not run the tests: $(first(answer, 600))")
    errors = Dict(parse(Int, m[1]) => m[2] for m in eachmatch(r"\"slot\": \"use_form_(\d+)\(\)\", \"line\": \d+, \"message\": \"((?:[^\"\\]|\\.)*)\"", answer))
    failed = Set(parse(Int, m[1]) for m in eachmatch(r"\"test\": \"test_form_(\d+)\(\)\", \"(?!error_in)", answer) if !haskey(errors, parse(Int, m[1])))
    for entry in unique(sort(ENTRIES; by = entry -> something(tryparse(Int, entry), 99)))
        numbers = findall(==(entry), ENTRIES)
        missing_ones = filter(number -> haskey(errors, number) || haskey(refused, number), numbers)
        println("entry ", entry, ": ", length(missing_ones), " of ", length(numbers), " calls are missing")
        foreach(number -> println("    ", CALLS[number], "  =>  ", first(get(errors, number, get(refused, number, "")), 130)), missing_ones)
    end
    # The entries of a dictionary have another order than in Julia, so the print of `merge` differs.
    for number in sort!(collect(failed))
        println("another result: ", CALLS[number], ", in Julia ", expected[number])
    end
    println(length(CALLS), " calls: ", length(CALLS) - length(errors) - length(refused) - length(failed), " as in Julia, ", length(errors), " missing, ", length(refused),
            " refused by the reader, ", length(failed), " with another result")
end

mktempdir() do folder
    # The server reads the history of the folder that it loads, so a folder with one commit is faster than this repository.
    git(folder, "init", "-q", "-b", "main")
    cp(joinpath(dirname(@__DIR__), "library"), joinpath(folder, "library"))
    commit_folder(folder)
    mktempdir() do store
        with_new_server(store; seed = 430) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            contains(ask("load", joinpath(folder, "library"), "library"), "\"errors\": []") || println("the load of the library has errors")
            if !isempty(ARGS)
                answer = ask("set", "library", "more.gl", "--whole", "--all"; input = read(only(ARGS), String))
                place = findfirst(r"\"errors\": |\"error\": ", answer)
                println("more.gl: ", first(answer[(place === nothing ? 1 : first(place)):end], 1500))
            end
            expected = find_expected_print.(CALLS)
            print_report(ask_for_forms(ask, expected)..., expected)
        end
    end
end
