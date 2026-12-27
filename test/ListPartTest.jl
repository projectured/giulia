# The functions of the library that take a part of a list or put items into it: `view`, `splice!`, `copyto!`, `append!`, `empty`, `first(items, count)` and `last(items, count)`, and the lists of `true` and
# `false` that `falses` and `trues` make. Stock Julia runs the same calls with its own functions.

load_helpers("LibraryCalls")

const PART_LIBRARY = CALL_LIBRARY * read_groups("flags.gl")
const PART_LISTS = ["[10, 20, 30, 40, 50]", "Any[1, \"a\", 2.5, nothing, 'c']", "2:2:10", "[\"a\", \"bb\", \"\", \"d\", \"bb\"]"]

const VIEW_BODIES = ["""
    items = $list
    part = view(items, $places)
    result = string(part, " ", length(part), " ", isempty(part), " ", part == collect(part), " ", hash(part) == hash(collect(part)))
    for item in part
        result = string(result, item, ";")
    end
    return result""" for list in PART_LISTS for places in ("1:5", "2:4", "3:2", "[5, 1, 1]", "Int[]", "4:-1:2", "0:2", "4:6", "[1, 6]")]

# A view names itself by its type in the text of a `BoundsError`, and not as `view(::Vector{Int64}, 2:4) with eltype Int64`.
forget_list_type(text) = replace(text, r"-element .*? at index" => "-element list at index")

@testset "a view of a list reads the items that the list has now, and writes into the list" begin
    changes = [
        "part[1] = 7\nitems[3] = 8\ninner = view(part, 2:3)\ninner[2] = 9.0\nreturn string(items, part, inner, view(inner, 3:2))",
        "part[4] = 7\nreturn string(items)", "return string(part[0])", "part[1] = 1.5\nreturn string(items)",
        "other = view(items, [4, 2])\nother[1] = 7\npush!(items, 6)\nreturn string(items, other, findfirst(==(7), other), any(==(20), other), sum(other), maximum(other), copy(other), sort(other), other[1:1], last(other), 20 in other)",
        "append!(items, part)\nreturn string(items)"]
    @test compare_bodies(PART_LIBRARY, "", [VIEW_BODIES; ["items = [10, 20, 30, 40, 50]\npart = view(items, 2:4)\n$change" for change in changes]]; forget = forget_list_type) == []
    # Stock Julia reads the memory that the list had.
    program = compile_program(PART_LIBRARY * "\n" * write_runs(["items = [10, 20, 30]\npart = view(items, 2:3)\nresize!(items, 2)\nreturn string(length(part), part[1], part[2])"]))
    @test only(run_calls(program, ["run_1" => ""])).text == "throws BoundsError: attempt to access 2-element Vector{Int64} at index [3]"
end

# Each series of 20 random actions works on a list, on a view of it and on a view of this view. A write goes through one of the three.
const VIEW_SERIES = """
    function change_views(seed::Int)::String
        state = seed
        items = [1, 2, 3, 4, 5, 6, 7, 8]
        part = view(items, 2:7)
        inner = view(part, [5, 1, 3])
        none = view(inner, 2:1)
        result = ""
        for step in 1:20
            state = (state * 1103515245 + 12345) % 2147483648
            place = (state >> 8) % 9
            kind = (state >> 16) % 4
            try
                if kind == 0
                    items[place] = step * 10
                elseif kind == 1
                    part[place] = step * 100
                elseif kind == 2
                    inner[place] = step * 1000
                else
                    none[place] = 0
                end
            catch exception
                result = string(result, sprint(showerror, exception), "; ")
            end
            result = string(result, items, part, inner, none, "; ")
        end
        return result
    end
    """

@testset "random writes through views" begin
    @test compare_bodies(PART_LIBRARY, VIEW_SERIES, ["return change_views($(7919seed))" for seed in 1:30]; forget = forget_list_type) == []
end

const CHANGE_CALLS = [
    ["splice!(items, $places, $others)" for places in ("1:0", "2:1", "3:2", "4:3", "0:-1", "5:4", "1:1", "1:2", "2:2", "1:3", "2:4", "3:3", "0:1") for others in ("Int[]", "[7]", "[7, 8]", "(7, 8.0, 9)", "[7, 8, 9, 10]")];
    ["splice!(items, $places)" for places in ("2", "4", "0", "1:2", "2:1", "1:3", "2:4")];
    ["splice!(items, 2, [5, 6])", "copyto!(items, [9, 8])", "copyto!(items, Int[])", "copyto!(items, [1.0, 2.0])", "copyto!(items, [1, 2, 3, 4])", "copyto!(items, Any[1, 2, 3, 4, 5])", "append!(items, [2], [3, 4])", "append!(items, [2], (3, 4), [5])", "empty(items)", "empty(Dict(1 => \"a\"))"]]

@testset "a list gets other items in the place of some" begin
    @test compare_bodies(PART_LIBRARY, "", ["items = [1, 2, 3]\nresult = $call\nreturn string(result, \" \", items)" for call in CHANGE_CALLS]) == []
end

const FLAG_CALLS = ["falses(3)", "trues(2)", "falses(0)", "length(falses(3))", "falses(2) == [false, false]", "sum(trues(3))", "count(trues(3))", "any(falses(3))", "all(trues(3))", "falses(2)[3]", "copy(trues(1))",
                    "typeof(copy(trues(1)))", "typeof(falses(1))", "findall(trues(2))", "hash(falses(2)) == hash([false, false])", "eltype(falses(1))", "findfirst([false, true])", "findfirst(Bool[])"]
const END_CALLS = ["$name($list, $count)" for name in ("first", "last") for list in ("[1, 2, 3]", "1:5", "2:2:10", "Int[]") for count in (0, 2, 9, -1)]
const FLAG_BODIES = ["flags = falses(3)\nflags[2] = true\npush!(flags, true)\nflags[1] = 1\nreturn string(flags, findfirst(flags), count(flags), !flags[1])", "flags = falses(3)\nflags[4] = true\nreturn string(flags)",
                     "flags = trues(3)\nfill!(flags, false)\nother = copy(flags)\nother[1] = true\nreturn string(flags, other, flags == other, flags === flags)"]

@testset "the flags, and the first and the last items" begin
    calls = [FLAG_CALLS; END_CALLS; ["invperm($places)" for places in ("[2, 3, 1]", "Int[]", "[1, 1]", "[0, 1]", "3:-1:1")]]
    @test compare_bodies(PART_LIBRARY, "", [write_body.(calls); FLAG_BODIES]) == []
end

@testset "the keys that stand in only one of two sets" begin
    calls = ["sort(collect(symdiff(Set($first), $second)))" for first in ("[1, 2, 3]", "Int[]") for second in ("Set([3, 4])", "[3, 4, 4, 1]", "Set(Int[])", "2:5")]
    @test compare_bodies(PART_LIBRARY, "", write_body.(calls)) == []
end

@testset "a number and a list with one item have a value without a place" begin
    calls = ["5[]", "2.5[]", "[7][]", "[7, 8][]", ("open_value($value)[]" for value in ("5", "2.5", "true", "UInt8(3)", "[7]", "[7, 8]", "Ref(1)"))...]
    @test compare_bodies(PART_LIBRARY, "function open_value(value)::Any\n    return value\nend\n", write_body.(calls)) == []
end
