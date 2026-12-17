# A method with a type parameter has exact code for the types that the compiler knows, and one general code for all
# others. How often does the projectured editor need the general code, and what does it cost?
#
# It looks at the methods that have a type parameter today, at the first 200 methods of one-code-costs.jl, and at the
# library of Julia for arrays, dictionaries, sets and iterators. All other methods stay as they are in `count`, and have
# one code in `cost`.
# Run in the folder of projectured-julia, as one-code-costs.jl, whose search writes <methods>:
#   count <methods> <out> <example>...     runs examples, and writes each list of types with the number of its calls
#   share <out>...                         which lists of types does an example need that the others did not give?
#   cost <methods> exact|general <before> <out>...   a key press in the JSON example, when only the example <before>
#                                          ran. `general`: each new list of types runs general code. `exact`: the same
#                                          switches, but with exact codes.
include("editor-codes.jl")
using ProjecturedKernelTest: walk_printer_output, walk_repl_loop
mode = ARGS[1]; const FIRST_WORLD = Base.get_world_counter()
print_list(list) = Base.invoke_in_world(FIRST_WORLD, show_list, list)                     # without the switches of the library
read_rows(files) = [split(l, '\t') for f in files for l in eachline(f)]                  # example, calls, method, values
add_switches!(methods, chosen) = count(m -> (m.sig isa UnionAll || get_key(m) in chosen) && add_switch!(m, !(m.sig isa UnionAll)), methods)
walk_example(walk, name; options...) = (e = get_example(name); walk(e.document, e.projection; options...))

if mode == "count"
    COUNTS_CALLS[] = true; chosen = Set(readlines(ARGS[2])[1:200])
    println("switches: ", add_switches!(find_editor_methods(), chosen), " in the editor, ", add_switches!(find_library_methods(), chosen), " in the library")
    out = open(ARGS[3], "w")
    # The keys of `walk_repl_loop` start with an endless recursion in the XML example, so it is only printed.
    for name in ARGS[4:end]
        fill!(CALLS, 0); t = time(); Base.invokelatest(walk_example, walk_printer_output, name)
        name == "xml" || try Base.invokelatest(walk_example, walk_repl_loop, name; onevent = (_...) -> time() - t > 60 && error("time"))
        catch e; e isa ErrorException && e.msg == "time" || rethrow(); end
        calls = copy(CALLS); used = findall(>(0), calls)
        for i in used; println(out, name, '\t', calls[i], '\t', print_list(LISTS[i])); end; flush(out)
        println(rpad(name, 30), length(used), " lists, ", sum(calls), " calls, ", round(time() - t; digits = 1), " s"); flush(stdout)
    end
elseif mode == "share"
    needs = Dict{String,Dict{String,Int}}()
    for r in read_rows(ARGS[2:end]); get!(needs, r[1], Dict())[r[3] * "\t" * r[4]] = parse(Int, r[2]); end
    names_ = sort!(collect(keys(needs))); println(length(names_), " examples, ", length(reduce(union, keys.(values(needs)))), " lists; one example needs ", median(length.(values(needs))), " in the median")
    using Random; Random.seed!(1)
    println("examples before | new lists: median, most | their share of the calls: median, most")
    for n in filter(<(length(names_)), unique([1, 2, 4, 8, 16, 32, length(names_) - 1]))
        found = map(1:500) do _
            picked = shuffle(names_)[1:n+1]; seen = reduce(union, [keys(needs[e]) for e in picked[2:end]]); need = needs[picked[1]]
            lists = [l for l in keys(need) if !(l in seen)]; (length(lists), 100 * sum(Int[need[l] for l in lists]) / sum(values(need)))
        end
        println(lpad(n, 4), lpad(median(first.(found)), 8), lpad(maximum(first.(found)), 7), lpad(round(median(last.(found)); digits = 4), 10), " %", lpad(round(maximum(last.(found)); digits = 2), 7), " %")
    end
elseif mode == "cost"
    chosen = Set(readlines(ARGS[2])[1:200]); rows = read_rows(ARGS[5:end]); get_list(r) = r[3] * "\t" * r[4]
    union!(KNOWN, get_list(r) for r in rows if r[1] == ARGS[4]); USES_GENERAL[] = ARGS[3] == "general"
    new = Set(r[3] for r in rows if r[1] == "json" && !(get_list(r) in KNOWN))
    has_new(m) = get_key(m) in new; editor = find_editor_methods(); library = filter(has_new, find_library_methods())
    foreach(m -> define_again!(m, has_open_argument(m) && !(get_key(m) in chosen)), filter(!has_new, editor))
    println(ARGS[3], ", only ", ARGS[4], " before: ", add_switches!(filter(has_new, editor), chosen), " switches in the editor, ", add_switches!(library, chosen), " in the library"); flush(stdout)
    Base.invokelatest(measure); println(count(l -> !(print_list(l) in KNOWN), LISTS), " new lists of types")
end
