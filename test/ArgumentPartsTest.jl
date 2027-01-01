# An argument of a method that is taken apart into names, as in `add((a, b)) = a + b`. Stock Julia runs the same programs.

load_helpers("CallComparison", "LibraryCalls")

const PART_METHODS = """
    function open_value(value)::Any
        return value
    end
    add((a, b)) = a + b
    add_all((a, b)::Tuple{Int,Int}, c) = a + b + c
    add_open(@nospecialize((a, b)::Tuple), c) = a + b + c
    first_of((a,)) = a
    second_of((_, place)::Tuple{Nothing,Any}) = place
    second_of((_, place)::Tuple{Int,Any}) = string("a number and ", place)
    join_inner((a, (b, c)), d) = (a, b, c, d)
    function swap((a, b), (c, d))
        a, b = b, a
        return (a, b, c, d)
    end
    add_default((a, b)::Tuple{Int,Int} = (1, 2)) = a + b
    add_pair(x, (a, b) = (x, 3)) = (x, a, b)
    add_later((a, b), c = 4) = (a, b, c)
    function add_keyword((a, b); c = 1, others...)
        return (a, b, c, length(others))
    end
    name_types((a, b)::Pair{K,V}) where {K,V} = (K, V, a, b)
    keep_whole((a, b)::T) where {T} = (T, a)
    function count_parts((lines, count)::Tuple{Vector{Int},Int})
        for _ in 1:count
            push!(lines, count)
        end
        return length(lines)
    end
    make_adder((a, b)) = c -> a + b + c
    function make_counter((count, step))
        advance = () -> (count += step; count)
        advance()
        return (advance(), count)
    end
    function add_checked((a, b)::Tuple{Int,Int}, limit::Int)
        a > limit && return -1
        return a + b
    end
    struct Range2
        first::Int
        last::Int
        Range2((first, last)) = new(first, last)
    end
    struct Adder
        size::Int
    end
    (adder::Adder)((a, b)) = adder.size + a + b
    write_pair((one, two)::Pair) = string(one, " => ", two)
    write_pairs(pairs) = join([write_pair(pair) for pair in pairs], ", ")
    apply(action, value) = action(value)
    # A local function and an arrow, where the argument has a default value.
    function call_local(k)
        add((x, y) = (1, 2)) = x + 10y
        return (add(), add((k, k)))
    end
    function call_local_later(k)
        add(a, (x, (y, z)) = (a, (2, 3)); scale = 2) = scale * (a + x + y + z)
        return (add(k), add(k, (4, (5, 6))), add(k; scale = 1), add(k, (4, (5, 6)); scale = 1))
    end
    function call_arrow(k)
        add = ((x, y) = (k, 2)) -> x + y
        return (add(), add((5, 6)))
    end
    function call_changed(k)
        count = k
        add((x, y) = (count, 1)) = (count += x; count + y)
        return (add(), add(), add((7, 8)), count)
    end
    """

const PART_CALLS = [
    "add((1, 2))", "add([3, 4])", "add(5 => 6)", "add((1, 2, 3))", "add((1.5, 2))", "add(open_value((1, 2)))", "add(open_value([1.5, 2.5]))", "add((x = 1, y = 2))", "add_all((1, 2), 3)", "add_all(open_value((1, 2)), 3)",
    "add_open((1, 2), 3)", "add_open(open_value((1, 2.5)), 3)", "first_of((1, 2))", "first_of([4])", "second_of((nothing, 3))", "second_of((1, 3))", "second_of(open_value((nothing, \"a\")))", "second_of(open_value((1, \"a\")))",
    "join_inner((1, (2, 3)), 4)", "join_inner(open_value((1, (2, 3))), 4)", "swap((1, 2), (3, 4))", "swap(open_value((1, 2)), [3, 4])",
    "add_default()", "add_default((4, 5))", "add_pair(1)", "add_pair(1, (5, 6))", "add_later((1, 2))", "add_later((1, 2), 3)", "add_keyword((1, 2))", "add_keyword((1, 2); c = 3)", "add_keyword(open_value((1, 2)); c = 3, d = 4)",
    "name_types(1 => \"a\")", "name_types(open_value(1 => 2.5))", "keep_whole((1, 2))", "keep_whole(open_value((1, \"a\")))", "count_parts(([1], 3))", "make_adder((1, 2))(3)", "make_counter((1, 2))",
    "add_checked((1, 2), 5)", "add_checked((7, 2), 5)", "Range2((1, 2)).last", "Range2([1, 2]).last", "Adder(1)((2, 3))", "write_pairs([1 => 2, 3 => 4])", "write_pairs(open_value([1 => \"a\"]))", "apply(add, (1, 2))", "apply(add, [1.5, 2])",
    "call_local(3)", "call_local(open_value(2.5))", "call_local_later(3)", "call_arrow(3)", "call_changed(3)", "map(add, [(1, 2), (3, 4)])", "apply(Range2, (3, 4)).first", "hasmethod(add_all, Tuple{Tuple{Int,Int},Int})", "hasmethod(second_of, Tuple{Tuple{String,Int}})"]

@testset "a method takes an argument apart as stock Julia" begin
    @test compare_bodies(CALL_LIBRARY, PART_METHODS, ["return repr(open_value($call))" for call in PART_CALLS]) == []
end

@testset "the exceptions of an argument that is taken apart" begin
    calls = ["add((1,))", "add([1])", "add(open_value((1,)))", "add(open_value([1]))", "add_all(open_value((1, 2.5)), 3)", "second_of(open_value((\"a\", 3)))"]
    list_kinds(call) = "try\n        return repr($call)\n    catch exception\n        return string(typeof(exception))\n    end"
    @test compare_bodies(CALL_LIBRARY, PART_METHODS, map(list_kinds, calls)) == []
end

@testset "the errors of an argument that is taken apart" begin
    find_messages(text) = [last(split(message, "`: "; limit = 2)) for message in Compiler.read_definitions(text, Compiler.make_program().names).error_messages]
    @test find_messages("add((a, b), a) = a\n") == ["there are two arguments with the name a"]
    @test find_messages("add(a, (a, b)) = a\n") == ["there are two arguments with the name a"]
    # As in Julia, a default value does not see these names: it takes the thing `a` of the program.
    @test find_messages("add((a, b), c = a) = c\n") == []
    @test find_messages("function add((a, b)::Tuple{Int,Int})\n    requires(a > 0)\n    return a + b\nend\n") ==
          ["a condition can not use a yet, because the method takes this name out of an argument; give the argument a name, and use it here"]
    # An argument without a name has its place in the message.
    @test find_messages("function run_it()\n    add((a, b) = (1, 2), (c, d) = (a, b)) = a + d\n    return add()\nend\n") ==
          ["the default value of the argument 2 names a, which is no argument before it; Julia takes the variable around the closure here, so give the argument a another name"]
    @test last.(find_errors(ask_about("function run_it()\n    add((a, b)::Tuple{Int,Int} = \"a\") = a\n    return add()\nend\n"))) == ["the argument 1 needs Tuple{Int,Int}, the value gives String"]
end
