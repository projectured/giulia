# The functions, the loops and the prints of `Dict`, `IdDict`, `Set` and `IdSet` in small programs, against stock Julia, and the calls that an edit refuses. `DictionaryTest` has the
# random series of edits. Julia has another order of the entries, so no program here shows the order of two entries.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const DICTIONARY_GROUPS = ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const DICTIONARY_LIBRARY = string(join(map(read_library_group, DICTIONARY_GROUPS), "\n"), "\n", TEXT_FUNCTIONS)

"The setting that makes the run process search the memory at each new value, and check each search."
const SEARCH_AT_EACH_VALUE = ("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")

"The bodies of the programs, by what each one uses."
const USES = [
    "set" => """
        set = Set{Int}()
        push!(set, 3)
        push!(set, 4)
        push!(set, 3)
        return string(length(set), 3 in set, 5 in set, 3.0 in set, isempty(set))
        """,
    "set of an array" => """
        return string(length(Set([1, 2, 2])), Set([1, 2]) == Set([2, 1, 1]), Set([1]) == Set([1.0]))
        """,
    # `Dict{Symbol,…}` has 6 types inside each other here, and the pairs in an array have 7.
    "dict with 6 types inside each other" => """
        repaints = Dict{Symbol,Vector{Tuple{Float64,Vector{Tuple{Int,Int,Int,Int}}}}}()
        list = get!(() -> Tuple{Float64,Vector{Tuple{Int,Int,Int,Int}}}[], repaints, :main)
        push!(list, (0.5, [(1, 2, 3, 4)]))
        repaints[:other] = [(1.5, [(5, 6, 7, 8), (9, 10, 11, 12)])]
        count = length(repaints[:main])
        delete!(repaints, :main)
        return string(count, length(repaints), haskey(repaints, :main), repaints[:other][1][2][2][4], length(collect(repaints)), length(merge(repaints, repaints)))
        """,
    # `keys` and `values` make a type with 8 types inside each other for the dictionary of dictionaries.
    "dict with 8 types inside each other in the library" => """
        repaints = Dict{Symbol,Vector{Tuple{Float64,Vector{Tuple{Int,Int,Int,Int}}}}}()
        repaints[:main] = [(1.5, [(5, 6, 7, 8)])]
        windows = Dict([4 => repaints])
        total = 0
        for key in keys(windows)
            total = total + key + length(windows[key])
        end
        return string(total, 4 in keys(windows), length(keys(windows)), length(collect(values(windows))))
        """,
    "set changes a number" => """
        return string(1.5 in Set{Float64}([1, 1.5]), length(Set{Int}([1.0, 1])))
        """,
    "a struct with a dictionary of itself" => """
        entry = make_entry(4)
        open = hide(entry.children)
        return string(count_entries(entry), entry.children[4].name, haskey(entry.children, "4"), haskey(entry.children, "5"), open isa Dict{Any,TreeEntry}, open[4].name, length(open))
        """,
    "a struct with an identity dictionary and a set of itself" => """
        key = Any[1]
        root = TreeFolder(IdDict{Any,TreeFolder}(), nothing, Set{TreeFolder}())
        inner = TreeFolder(IdDict{Any,TreeFolder}(), root, Set([root]))
        root.folders[key] = inner
        root.folders[:self] = root
        return string(root.folders[key] === inner, haskey(root.folders, Any[1]), root.folders[:self].folders[key].above === root, root in inner.shown, inner in inner.shown, length(root.folders))
        """,
    "the names of a tuple with a part of an open type" => """
        options = (size = hide(1), text = "a", make = hide(count_entries))
        shown = string(keys(options), length(keys(options)), :text in keys(options), haskey(options, :size), haskey(options, :other), haskey(options, 3), haskey(options, 4))
        for name in keys(options)
            shown = string(shown, name)
        end
        return shown
        """,
    "set of another type of items" => """
        return string(length(Set{Any}("abca")), length(Set{Char}("abca")))
        """,
    "set delete and pop" => """
        set = Set([1, 2, 3, 4])
        delete!(set, 2)
        delete!(set, 9)
        a = pop!(set, 3)
        b = pop!(set, 9, nothing)
        return string(a, b === nothing, length(set), 1 in set, 2 in set, 3 in set, 4 in set)
        """,
    "set loop" => """
        total = 0
        for item in Set([1, 2, 5])
            total = total + item
        end
        return string(total)
        """,
    "set operations" => """
        a = Set([1, 2, 3])
        b = Set([3, 4])
        return string(length(union(a, b)), length(setdiff(a, b)), length(intersect(a, b)), issubset(Set([3]), a), issubset(a, b), length(filter(x -> x > 1, a)), length(a), length(collect(a)))
        """,
    "set changes" => """
        a = Set([1, 2, 3])
        union!(a, [7, 8])
        setdiff!(a, [1])
        intersect!(a, Set([2, 7, 9]))
        filter!(x -> x != 2, a)
        return string(length(a), 7 in a)
        """,
    "set copy and empty" => """
        a = Set([1, 2, 3])
        b = copy(a)
        push!(b, 4)
        empty!(a)
        push!(a, 9)
        return string(length(a), length(b), 9 in a, 1 in a)
        """,
    "set of the same type" => """
        a = Set{Int}()
        for number in 1:20
            push!(a, number)
        end
        filter!(x -> x % 3 != 0, a)
        b = Set{Int}(a)
        push!(b, 3)
        delete!(b, 1)
        push!(a, 30)
        return string(length(a), 1 in a, 3 in a, 30 in a, length(b), 1 in b, 3 in b, 30 in b, length(union!(b, b)), a == Set(a), Set{Any}(a) == a)
        """,
    "identity set of the same type" => """
        a = IdSet{Any}(Any[1, 1.0, :b, "a"])
        delete!(a, 1)
        b = IdSet{Any}(a)
        push!(b, 1)
        delete!(b, :b)
        push!(a, 5)
        return string(length(a), 1 in a, :b in a, length(b), 1 in b, :b in b, 5 in b, 1.0 in b)
        """,
    "set as key" => """
        a = Set([Set([1, 2]), Set([2, 1]), Set([3])])
        return string(length(a), Set([2, 1]) in a, hash(Set([1, 2])) == hash(Set([2, 1])))
        """,
    "identity set" => """
        a = IdSet{Any}(Any[1, 1.0, "a", 1])
        b = IdSet{Int}()
        push!(b, 1)
        return string(length(a), 1 in a, 2 in a, length(delete!(a, 1)), length(IdSet()))
        """,
    "dict" => """
        d = Dict{String,Int}()
        d["a"] = 1
        d["b"] = 2
        d["a"] = 3
        return string(length(d), d["a"], d["b"], haskey(d, "c"), get(d, "c", 7), get(d, "a", 7))
        """,
    "dict of pairs" => """
        d = Dict(["a" => 1, "b" => 2])
        e = Dict([("a", 1), ("b", 2)])
        return string(d == e, d["b"], length(e))
        """,
    "dict of other types" => """
        d = Dict{Any,Any}(["a" => 1])
        d[1] = 2.5
        d[2.0] = "x"
        return string(d[1.0], d[2], d["a"], length(d))
        """,
    "dict changes a number" => """
        d = Dict{Float64,Float64}()
        d[1] = 2
        return string(d[1], haskey(d, 1))
        """,
    "dict get with a function" => """
        d = Dict{String,Int}()
        a = get(() -> 5, d, "a")
        b = get!(() -> 6, d, "a")
        c = get!(() -> 7, d, "a")
        e = get!(d, "b", 8)
        return string(a, b, c, e, length(d))
        """,
    "dict get! with do" => """
        d = Dict{String,Vector{Int}}()
        push!(get!(d, "a") do
            return Int[]
        end, 5)
        push!(get!(() -> Int[], d, "a"), 6)
        return string(length(d["a"]))
        """,
    "dict delete and pop" => """
        d = Dict([1 => 2, 3 => 4, 5 => 6])
        delete!(d, 1)
        a = pop!(d, 3)
        b = pop!(d, 9, -1)
        c = pop!(d)
        return string(a, b, c.first, c.second, length(d))
        """,
    "dict loop" => """
        total = 0
        for (key, value) in Dict([1 => 2, 3 => 4])
            total = total + key * value
        end
        for entry in Dict([1 => 2])
            total = total + entry.first
        end
        return string(total)
        """,
    "dict keys and values" => """
        d = Dict([1 => 2, 3 => 4])
        a = 0
        for key in keys(d)
            a = a + key
        end
        for value in values(d)
            a = a + 10 * value
        end
        return string(a, 3 in keys(d), 4 in values(d), 4 in keys(d), length(keys(d)), length(values(d)), length(collect(keys(d))), length(collect(values(d))), length(collect(d)))
        """,
    "dict set operations of keys" => """
        d = Dict([1 => 2, 3 => 4])
        e = Dict([1 => 2])
        return string(length(setdiff(keys(d), keys(e))), issubset(keys(e), keys(d)), length(Set(keys(d))), keys(d) == Set([3, 1]))
        """,
    "dict merge" => """
        a = Dict([1 => 2, 3 => 4])
        b = Dict([3 => 5, 6 => 7])
        c = merge(a, b)
        e = merge(+, a, b)
        merge!(a, b)
        return string(length(c), c[3], e[3], a[6], length(a))
        """,
    "dict filter" => """
        a = Dict([1 => 2, 3 => 4])
        b = filter(entry -> entry.second > 2, a)
        filter!(entry -> entry.first < 3, a)
        return string(length(b), b[3], length(a), a[1])
        """,
    "dict equal" => """
        a = Dict([1 => 2, 3 => 4])
        return string(a == Dict([3 => 4, 1 => 2]), a == Dict([1.0 => 2.0, 3.0 => 4.0]), a == Dict([1 => 2]), a == Dict([1 => 2, 3 => 5]), isequal(a, copy(a)), hash(a) == hash(Dict([3 => 4, 1 => 2])), hash(Dict([1 => 1])) == hash(Dict([2 => 2])))
        """,
    "dict NaN" => """
        a = Dict([1 => 0.0 / 0.0])
        return string(a == a, isequal(a, a), haskey(Dict([0.0 / 0.0 => 1]), 0.0 / 0.0), haskey(Dict([0.0 => 1]), -0.0))
        """,
    "dict in" => """
        a = Dict([1 => 2])
        return string((1 => 2) in a, (1 => 3) in a, (2 => 2) in a)
        """,
    "dict push" => """
        a = Dict{Int,Int}()
        push!(a, 1 => 2)
        return string(a[1])
        """,
    "dict of one pair" => """
        a = Dict("a" => 1)
        b = Dict{Symbol,Any}(:i => 2)
        c = Dict{Float64,Any}(1 => 3 => 4)
        d = IdDict(:a => 5)
        e = IdDict{Any,Any}(:b => 6)
        return string(a["a"], typeof(a) === Dict{String,Int}, b[:i], c[1.0].second, length(c), d[:a], typeof(d) === IdDict{Symbol,Int}, e[:b], typeof(e) === IdDict{Any,Any})
        """,
    "dict with a hint about its size" => """
        a = Dict{Int,Int}(1 => 2)
        b = sizehint!(a, 100)
        b[3] = 4
        c = sizehint!(IdDict{Any,Any}(), length(a))
        c[:a] = 5
        return string(a === b, length(a), a[1], a[3], length(c), c[:a])
        """,
    "dict of the same type" => """
        a = Dict{Tuple{Symbol,Int},Int}()
        for number in 1:20
            a[(:a, number)] = number
        end
        for number in 1:3:20
            delete!(a, (:a, number))
        end
        b = Dict{Tuple{Symbol,Int},Int}(a)
        c = Dict{Tuple{Symbol,Int},Int}(Any[a][1])
        b[(:a, 2)] = 50
        delete!(b, (:a, 3))
        for number in 30:60
            c[(:c, number)] = number
        end
        a[(:a, 1)] = 7
        return string(length(a), a[(:a, 1)], a[(:a, 2)], length(b), haskey(b, (:a, 1)), b[(:a, 2)], haskey(b, (:a, 3)), length(c), haskey(c, (:a, 1)), c[(:a, 3)], c[(:c, 60)], Dict(a) == a)
        """,
    "identity dict of the same type" => """
        a = IdDict{Any,Int}()
        a[1] = 2
        a[1.0] = 3
        a["a"] = 4
        a[:b] = 5
        delete!(a, 1)
        b = IdDict{Any,Int}(a)
        c = IdDict{Any,Int}(Any[a][1])
        b[1] = 6
        delete!(c, :b)
        a[:e] = 7
        return string(length(a), haskey(a, 1), length(b), b[1], b[1.0], b[:b], haskey(b, :e), length(c), haskey(c, 1), haskey(c, :b), c[1.0])
        """,
    "dict with the entries of one of another type" => """
        a = Dict{Int,Int}([1 => 2, 2 => 3, 3 => 4])
        delete!(a, 2)
        b = Dict{Any,Any}(a)
        c = Dict{Float64,Float64}(Any[a][1])
        d = IdDict{Any,Any}(Any[b][1])
        e = merge!(Dict{Float64,Int}([3.0 => 9, 5.0 => 6]), a)
        merge!(a, a)
        return string(length(a), length(b), b[3], haskey(b, 2), c[1.0], c[3.0], length(d), d[3], length(e), e[3.0], e[5.0], e[1.0])
        """,
    "dict in a field of an open value, with a tuple as the key" => """
        key = (UInt64(7104739804277045943), 1)
        layouts = NamedTuple[(; spans = Any[1], by_key = Dict{Any,Any}(key => (; kind = :text, key = key, x = 0)), width = 7)]
        found = get(layouts[1].by_key, key, nothing)
        return string(found isa NamedTuple && found.kind === :text && found.key == key, get(layouts[1].by_key, (UInt64(7), 1), nothing) === nothing)
        """,
    "dict as an open value whose value is an index" => """
        maps = NamedTuple[(; children = ["a", "b"])]
        shown = ""
        for values in Any[Dict{Symbol,Any}(:i => 2), Dict{Symbol,Any}(:i => 3)]
            index = values[:i]
            if 1 <= index && index <= length(maps[1].children)
                shown = string(shown, maps[1].children[index])
            else
                shown = string(shown, "no child")
            end
        end
        return shown
        """,
    "identity dict" => """
        a = IdDict{Any,Any}()
        a[1] = 2
        a[1.0] = 3
        a["a"] = 4
        return string(length(a), a[1], a[1.0], haskey(a, 1), length(IdDict()), get(a, 5, 6), pop!(a, 1), length(a))
        """,
    "dict remove in a loop" => """
        d = Dict{Int,Int}()
        for number in 1:50
            d[number] = number * number
        end
        for (key, value) in d
            if value % 2 == 0
                delete!(d, key)
            end
        end
        return string(length(d), haskey(d, 4), haskey(d, 5))
        """,
    "dict open" => """
        values = Any[Dict(["a" => 1]), Set([1, 2]), IdSet{Int}()]
        total = 0
        for value in values
            total = total + length(value)
        end
        return string(total, values[1]["a"], 1 in values[2])
        """,
    "set prints" => """
        return string(Set(["a"]), Set{Any}(Any["a"]), Set{Any}(), Set{Int}(), [Set{Any}([1]), Set{Any}()], Set([1.5f0]), Set([UInt8(1)]), Set([[1]]), Any[Set([1])], Set([Set([1])]))
        """,
    "dict prints" => """
        return string(Dict{Any,Any}(), Dict{Any,Any}([1 => 2]), Dict{Any,Any}([1 => 2 => 3]), Dict{Int,Any}([1 => 2]), Dict([1 => [2]]), Dict([1 => UInt8(2)]), Dict([1 => Dict([2 => 3])]), Dict(["a" => 'b']))
        """,
    "dict prints in arrays" => """
        return string([Dict{Any,Any}([1 => 2]), Dict{Any,Any}()], [Dict([1 => 2])], Dict([1 => Dict{Int,Any}([2 => 3])]), Dict([1 => true]), Dict([1 => 2.5f0]), Any[Dict([1 => 2])], (Dict([1 => 2]),))
        """,
    "dict of structs" => """
        return string(Dict([Place(1) => Place(2)]), Dict{Any,Any}([Place(1) => nothing]), [Place(1) => 2])
        """,
    "keys and values" => """
        d = Dict{Any,Any}([1 => 2])
        return string(keys(Dict([1 => 2])), values(Dict([1 => 2])), keys(d), values(d), keys(Dict{Any,Any}()))
        """,
    "cycles" => """
        d = Dict{Any,Any}()
        d[1] = d
        e = Dict{Any,Any}()
        f = Dict{Any,Any}([1 => e])
        e[2] = f
        return string(d, e)
        """,
    "unions" => """
        return string(Dict{Int,Union{Nothing,Int}}([1 => 2]), Dict{Int,Union{Nothing,Bool}}([1 => true]), Dict{Union{Nothing,Int},Int}([1 => 2]), Set{Union{Nothing,Int}}([1]), [Set{Union{Nothing,Int}}([1])], Pair{Int,Union{Nothing,Bool}}(1, true))
        """,
    "open sets are equal" => """
        a = Any[Set([1]), Dict([1 => 2]), 1 => 2, (1, 2)]
        b = Any[Set([1.0]), Dict([1.0 => 2]), 1.0 => 2, (1, 2)]
        return string(a == b, isequal(a, b), hash(a) == hash(b), a == Any[1])
        """,
    "loops over open values" => """
        table = Dict{Any,Int}(Pair[1 => 2, "a" => 5])
        parts = Any[table, Set{Any}([1, 2]), 1 => 2]
        total = add_entries(Any[1][1], parts[1]) + add_items(Any[1][1], parts[2])
        for (key, value) in Any[1 => 2, (3, 4), [5, 6]]
            total = total * 3 + key * value
        end
        other = parts[1]
        if other isa AbstractDict
            for (key, value) in other
                total = total + value
            end
        end
        if other isa Dict
            for (key, value) in other
                total = total + value
            end
        end
        for part in parts[3]
            total = total * 2 + part
        end
        return string(total)
        """,
    "a key with an own hash" => """
        d = Dict{Name,Int}()
        d[Name("Pear")] = 3
        d[Name("pear")] = 4
        d[Name("Plum")] = 5
        return string(length(d), d[Name("PEAR")], haskey(d, Name("Apple")), length(Set([Name("a"), Name("A")])), length(IdSet{Name}([Name("a"), Name("A"), Name("a")])))
        """,
    "a hash that throws changes nothing" => """
        d = Dict{Any,Int}([1 => 2])
        count = 0
        for key in Any[Bad(1), 5, Bad(2)]
            try
                d[key] = 7
            catch exception
                count = count + 1
            end
        end
        return string(count, length(d), d[1], d[5])
        """,
    "a function of get! that changes the dictionary" => """
        d = Dict{Int,Int}()
        value = get!(d, 1) do
            for number in 2:60
                d[number] = number
            end
            d[1] = 5
            return 6
        end
        return string(value, d[1], length(d), d[60])
        """,
    "values that are arrays" => """
        d = Dict{Vector{Int},Vector{Int}}()
        d[[1, 2]] = [3]
        push!(d[[1, 2]], 4)
        d[Int[]] = Int[]
        return string(length(d), length(d[[1, 2]]), haskey(d, [2, 1]), d[Int[]] == Int[])
        """,
    # Only the run knows the type of `hide(value)`, so it selects the methods that put the entry in. No such method compares a tuple with a type parameter.
    "a tuple as the key of a value of an open type" => """
        d = Dict{Tuple{String,Int},Int}()
        d[("a", 14)] = hide(3)
        d[("a", 14)] = hide(4.0)
        d[("b", 1)] = hide(5)
        push!(d, ("c", 2) => hide(6))
        return string(d[("a", 14)], d[("b", 1)], d[("c", 2)], length(d))
        """,
    "get! of a tuple with a function that gives an open value" => """
        d = Dict{Tuple{String,Int},Int}()
        a = get!(() -> 3, d, ("a", 14))
        b = get!(() -> hide(4.0), d, ("b", 14))
        c = get!(() -> hide(9), d, ("a", 14))
        return string(a, b, c, d[("a", 14)], d[("b", 14)], length(d))
        """,
    "get! of a tuple with a default of an open type" => """
        d = Dict{Tuple{String,Int},Int}()
        a = get!(d, ("a", 14), hide(3))
        b = get!(d, ("b", 14), hide(4.0))
        c = get!(d, ("a", 14), hide(9))
        return string(a, b, c, d[("a", 14)], d[("b", 14)], length(d))
        """,
    "a tuple of an open type as the key" => """
        d = Dict{Tuple{String,Int},Int}()
        d[hide(("a", 14))] = 3
        d[hide(("a", 14))] = hide(4)
        hide(d)[("b", 2)] = 5
        return string(d[("a", 14)], hide(d)[hide(("b", 2))], haskey(d, hide(("a", 14))), length(d))
        """,
    "a tuple of an open type as the value" => """
        d = Dict{String,Tuple{Int,Int}}()
        d["a"] = hide((1, 2))
        b = get!(d, "b", hide((3, 4)))
        c = get!(() -> hide((5, 6)), d, "c")
        return string(d["a"] === (1, 2), b === (3, 4), c === (5, 6), d["b"] === b, d["c"] === c, length(d))
        """,
    "a tuple with names as the key of an open value" => """
        d = Dict{@NamedTuple{a::Int},Int}()
        d[(a = 1,)] = hide(3)
        d[hide((a = 2,))] = hide(4)
        return string(d[(a = 1,)], d[(a = 2,)], length(d))
        """,
    "identity dict with a tuple as the key of an open value" => """
        d = IdDict{Tuple{Int,Int},Int}()
        d[(1, 2)] = hide(3)
        d[hide((1, 2))] = hide(5)
        a = get!(() -> hide(7), d, (3, 4))
        return string(d[(1, 2)], a, d[(3, 4)], length(d))
        """,
    "entries of an open dictionary with a tuple as the key" => """
        d = Dict{Tuple{String,Int},Int}()
        other = Dict{Any,Any}()
        other[("a", 14)] = hide(3)
        other[hide(("b", 1))] = (1, 2)
        a = other[("b", 1)] === (1, 2)
        delete!(other, ("b", 1))
        merge!(d, other)
        return string(a, d[("a", 14)], length(d))
        """,
    "get with a default of another type, of an open type, and without a test for nothing" => """
        d = Dict([1 => Place(5)])
        place = get(d, 1, nothing)
        other = get(d, 2, nothing)
        if other === nothing
            other = Place(7)
        end
        lists = Dict([1 => [8, 9]])
        a = get(lists, 1, nothing)[2] + length(get(lists, 1, nothing)) + get(Dict([1 => 4]), 1, nothing)
        b = string(get(d, 2, "none"), get(d, 2, Int), get(d, 2, hide(1)), get(d, 2, (hide(1), 2)), get(hide(d), 1, nothing).x)
        return string(place.x, get(d, 1, nothing).x, other.x, a, b)
        """,
    "get with a function as the default" => """
        d = Dict{Int,Function}()
        d[1] = x -> 2 * x
        a = string(get(d, 1, x -> x + 1)(4), get(d, 2, x -> x + 1)(4), get(d, 2, hide(x -> x + 2))(4), get(d, hide(2), x -> x + 3)(4), get(hide(d), 2, sqrt)(4.0))
        return string(a, get(Dict([1 => 2]), 1, x -> x), get(Dict{Any,Any}(1 => 3), 1, x -> x), get(() -> x -> x + 4, d, 2)(4))
        """,
    "get with a function that makes the default leaves the type open" => """
        count = get(() -> 0, Dict([1 => 3]), 1)
        if count == 3
            count = "three"
        end
        side = get(() -> Val(:dark), Dict{Int,Any}(1 => 2), 2)
        return string(count, side === Val(:dark))
        """,
    "set of tuples of an open type" => """
        set = Set{Tuple{String,Int}}()
        push!(set, hide(("a", 14)))
        push!(set, ("a", 14))
        return string(length(set), ("a", 14) in set, hide(("a", 14)) in set)
        """,
    # Each closure belongs to one call, so a constructor needs a written result type to take it.
    "a constructor with closures" => """
        step = 10
        add = x -> x + step
        open = Dict{String,Any}("a" => (x -> x + step))
        plain = Dict("a" => (x -> x + step))
        two = Dict("a" => add, "b" => add)
        three = Dict{String,Any}("a" => add, "b" => 2, "c" => (x -> x * step))
        functions = Dict{String,Function}("a" => (x -> x - step), "b" => length)
        return string(open["a"](1), plain["a"](2), two["b"](3), three["c"](4), three["b"], functions["a"](5), functions["b"]("abc"), length(plain), length(three))
        """,
    "a constructor with a list of closures" => """
        step = 10
        pairs = Dict(["a" => (x -> x + step)])
        tuples = Dict([("a", x -> x * step)])
        open = Dict{String,Any}(["a" => (x -> x - step)])
        return string(pairs["a"](1), tuples["a"](2), open["a"](3))
        """,
    "an IdDict with closures" => """
        step = 10
        open = IdDict{Any,Any}(:a => (x -> x + step))
        plain = IdDict(:a => (x -> x * step))
        return string(open[:a](1), plain[:a](2))
        """,
    "a dictionary with a closure that changes its variable" => """
        count = 0
        steps = Dict{String,Any}("a" => (() -> (count = count + 3; count)))
        steps["a"]()
        steps["a"]()
        return string(count, steps["a"]())
        """,
]

const USE_TYPES = """
    struct Place
        x::Int
    end
    struct Name
        text::String
    end
    function Base.:(==)(one::Name, other::Name)
        return lowercase(one.text) == lowercase(other.text)
    end
    function Base.hash(name::Name, seed::UInt64)::UInt64
        return hash(lowercase(name.text), seed)
    end
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    struct Bad
        x::Int
    end
    function Base.hash(value::Bad, seed::UInt64)::UInt64
        error("no hash")
    end
    struct TreeEntry
        name::String
        children::Dict{Any,TreeEntry}
    end
    mutable struct TreeFolder
        folders::IdDict{Any,TreeFolder}
        above::Union{Nothing,TreeFolder}
        shown::Set{TreeFolder}
    end
    function make_entry(depth::Int)::TreeEntry
        entry = TreeEntry(string("e", depth), Dict{Any,TreeEntry}())
        if depth > 0
            entry.children[depth] = make_entry(depth - 1)
            entry.children[string(depth)] = make_entry(depth - 1)
        end
        return entry
    end
    function count_entries(entry::TreeEntry)::Int
        count = 1
        for (key, child) in entry.children
            count = count + count_entries(child)
        end
        return count
    end
    function add_entries(key::Any, table::D)::Int where {D<:AbstractDict}
        total = 0
        for (other, value) in table
            total = total + value
        end
        for other in keys(table)
            total = total + table[other]
        end
        for value in values(table)
            total = total + value
        end
        return total
    end
    function add_items(key::Any, items::U)::Int where {U<:AbstractSet}
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    """

"A program with a function `use_1`, `use_2`, … for each body."
make_use_program(bodies) = string(USE_TYPES, "\n", join(("function use_$place(text::String)\n$body\nend\n" for (place, body) in enumerate(bodies))))

const THROWN = [
    "set refuses a number" => "push!(Set{Int}(), 1.5)\n return 1", "set pop of an unknown key" => "pop!(Set([1]), 5)\n return 1", "set pop of an empty set" => "pop!(Set{Int}())\n return 1",
    "dict unknown key" => "return Dict{String,Int}()[text]", "dict pop of an unknown key" => "pop!(Dict([1 => 2]), 5)\n return 1", "dict pop of an empty one" => "pop!(Dict{Int,Int}())\n return 1",
    "a value of another type" => "d = Dict{Int,String}()\n d[1] = Any[5][1]\n return 1", "a key of another type" => "d = Dict{Int,String}()\n d[Any[text][1]] = text\n return 1",
    "a value of another type for a tuple" => "d = Dict{Tuple{String,Int},Int}()\n d[(\"a\", 14)] = hide(\"x\")\n return 1",
    "identity set refuses a number" => "push!(IdSet{Float64}(), 1)\n return 1", "identity dict refuses a number" => "d = IdDict{Float64,Int}()\n d[1] = 2\n return 1"]

@testset "the functions, the loops and the prints give what those of stock Julia give" begin
    text = make_use_program(last.(USES))
    calls = ["use_$place" => "" for place in eachindex(USES)]
    for is_direct in (false, true)
        program = compile_program(DICTIONARY_LIBRARY * text; is_direct)
        @test [first(USES[place]) for (place, result) in enumerate(run_calls(program, calls)) if result.outcome != Giulia.passed] == []
        @test find_differences(program, TEXT_FUNCTIONS * text, calls) == []
        withenv(() -> (@test find_differences(program, TEXT_FUNCTIONS * text, calls) == []), SEARCH_AT_EACH_VALUE...)
    end
end

@testset "a call throws where that of stock Julia throws" begin
    text = make_use_program(last.(THROWN))
    calls = ["use_$place" => "" for place in eachindex(THROWN)]
    program = compile_program(DICTIONARY_LIBRARY * text)
    program_module = define_in_julia(TEXT_FUNCTIONS * text)
    # The messages about a wrong type have another text in Julia, so only the types of the exceptions are compared.
    for ((name, _), call, result) in zip(THROWN, calls, run_calls(program, calls))
        @test (name, result.outcome, result.exception) == (name, Giulia.stopped, run_in_julia(program_module, call...)[3])
    end
end

# These texts have the order of the program, or they show a type or a message that Julia writes in another way.
@testset "the prints that have no equal text in Julia" begin
    bodies = ["d = Dict{Int,Int}()\n for number in 1:12\n d[13 - number] = number\n end\n delete!(d, 11)\n return repr(d; context = IOContext(IOBuffer(), :limit => true))" =>
                  "Dict(12 => 1, 10 => 3, 9 => 4, 8 => 5, 7 => 6, 6 => 7, 5 => 8, 4 => 9, 3 => 10, 2 => 11…)",
              "return string(IdSet{Int}([2, 1]), IdSet{Any}(), IdDict{Any,Any}([2 => 1]), IdDict{Int,Int}())" => "IdSet{Int64}([2, 1])IdSet{Any}()IdDict{Any, Any}(2 => 1)IdDict{Int64, Int64}()",
              "try\n return string(Dict([\"a\" => 1])[\"b\"])\n catch exception\n return string(sprint(showerror, exception), \" \", exception)\n end" => "KeyError: key \"b\" not found KeyError(\"b\")",
              "d = Dict([1 => 2])\n try\n for (key, value) in d\n d[key + 1] = value\n end\n catch exception\n return sprint(showerror, exception)\n end\n return text" =>
                  "a loop can not go on after a new key in its set or its dictionary; collect the keys first, or put the new keys in after the loop"]
    program = compile_program(DICTIONARY_LIBRARY * make_use_program(first.(bodies)))
    @test [result.text for result in run_calls(program, ["use_$place" => "" for place in eachindex(bodies)])] == last.(bodies)
end

# With one hash for all keys, each search looks at each key. So 2,000 keys need 2 million comparisons, and a search that starts again at each key needs some thousand times as many.
@testset "2,000 keys with one hash" begin
    text = """
        struct Slow
            x::Int
        end
        function Base.hash(value::Slow, seed::UInt64)::UInt64
            return seed
        end
        function run(text::String)
            d = Dict{Slow,Int}()
            for number in 1:2000
                d[Slow(number)] = number
            end
            total = 0
            for number in 1:2000
                total = total + d[Slow(number)]
            end
            for number in 1:2:2000
                delete!(d, Slow(number))
            end
            return string(total, " ", length(d), " ", haskey(d, Slow(1)), " ", d[Slow(2000)])
        end
        """
    result = only(run_calls(compile_program(DICTIONARY_LIBRARY * text), ["run" => ""]; time_limit = 5.0))
    @test (result.outcome, result.text) == (Giulia.passed, "2001000 1000 false 2000")
end

# A struct of the library is a struct of the program, so a program can give it a constructor. Without such a struct, the name belongs to Julia.
@testset "a constructor of the program for a set and for a dictionary" begin
    constructors = """
        struct Basket
            items::Vector{Int}
        end
        function Set(basket::Basket)
            return Set(basket.items)
        end
        function Dict(basket::Basket, value::V) where {V}
            result = Dict{Int,V}()
            for item in basket.items
                result[item] = value
            end
            return result
        end
        """
    run_text = "function run(text::String)\n basket = Basket([1, 2, 2])\n return string(length(Set(basket)), length(Set([5])), length(Dict(basket, text)), Dict([5 => 6]))\nend\n"
    @test only(run_calls(compile_program(DICTIONARY_LIBRARY * constructors * run_text), ["run" => ""])).text == "212Dict(5 => 6)"
    for (text, slot) in ("function Set(x::Int)\n return x\nend\n" => "Set(Int)", "function eval(x::Int)\n return x\nend\n" => "eval(Int)")
        @test find_errors(ask_about(text)) == [(slot, 1, "a function can not have the name $(first(split(slot, '('))), because Julia uses it")]
    end
    own_struct = "struct Set\n x::Int\nend\nfunction Set(a::Int, b::Int)\n return Set(a + b)\nend\nfunction run(text::String)\n return string(Set(3, 4).x)\nend\n"
    @test only(run_calls(compile_program(TEXT_FUNCTIONS * own_struct), ["run" => ""])).text == "7"
end

@testset "get with a default gives the type of the values with that of the default" begin
    program = ask_about("""
        $DICTIONARY_LIBRARY
        struct Tile
            number::Int
        end
        function find_tile(tiles::Dict{Int,Tile})
            return get(tiles, 1, nothing)
        end
        function make_tile(tiles::Dict{Int,Tile})
            tile = get(tiles, 1, nothing)
            if tile === nothing
                tile = Tile(7)
            end
            return tile
        end
        function read_count(counts::Dict{String,Int})
            return get(counts, "a", 0)
        end
        function read_other(counts::Dict{String,Int})
            return get(counts, "a", "none")
        end
        function read_action(counts::Dict{String,Int})
            return get(counts, "a", x -> x)
        end
        """)
    @test find_errors(program) == []
    types = ["read_action(Dict{String,Int})" => "Any", "find_tile(Dict{Int,Tile})" => "Union{Nothing,Tile}", "make_tile(Dict{Int,Tile})" => "Tile", "read_count(Dict{String,Int})" => "Int", "read_other(Dict{String,Int})" => "Any"]
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

const WRONG_USE = """
    struct Loose
        x::Int
    end
    function Base.:(==)(one::Loose, other::Loose)
        return true
    end
    """

@testset "a wrong use of a dictionary says what is missing" begin
    make_wrong_program(body) = "$DICTIONARY_LIBRARY\n$USE_TYPES\n$WRONG_USE\nfunction run(text::String)\n $body\nend\n"
    for (body, message) in ("return length(Dict(1 => 2, 3 => :a))" => "there is no Dict(Pair{Int,Int}, Pair{Int,Symbol}); Dict exists as Dict(), Dict(AbstractDict), Dict(Pair), Dict(Pair{#1,#2}, Pair{#1,#2}, Vararg{Pair{#1,#2}}), Dict(Tuple), Dict(Vector{Pair{#1,#2}}), Dict(Vector{Tuple{#1,#2}})",
                            "return length(Set(1))" => "there is no Set(Int); Set exists as Set(), Set(AbstractSet), Set(Vector)",
                            "return get(Dict([1 => 2]), 1, Val(:a))" => "a type parameter that is the type of a `Val`, as `T` of `f(x::T)`, is not in the language yet; write `x::Val` or `x` in the method",
                            "count = get(Dict([1 => 2]), 1, 0)\n count = text\n return count" => "count is Int, text gives String; write `count::Any = …` at its first value",
                            "return Dict([1 => 2]) + 1" => "`+` needs two numbers, it gets Dict{Int,Int} and Int")
        @test unique(last.(find_errors(ask_about(make_wrong_program(body))))) == [message]
    end
    # A key with an own `==` and without an own `hash` ends the run at its first use.
    for body in ("return length(Set([Loose(1)]))", "d = Dict{Loose,Int}()\n d[Loose(1)] = 2\n return 1", "return haskey(Dict{Any,Int}(), Loose(1))")
        result = only(run_calls(compile_program(make_wrong_program(body)), ["run" => ""]))
        @test (result.outcome, result.exception) == (Giulia.stopped, "MethodError")
        @test startswith(result.text, "there is no method hash(Loose, UInt64), and two equal values need one hash: ")
    end
end
