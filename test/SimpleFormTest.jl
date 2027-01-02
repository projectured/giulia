# The simple forms of Julia that have the tree of a longer form: an update such as `items[f(x)] += 1`, a chain of comparisons, a loop with more than one variable, a mark before a value, a number
# with another base and a product without `*`. Each program runs in Giulia and in stock Julia, and both give the same text. `note!` writes the order of the steps into it. `FormMemoryTest.jl` runs the updates and the chains with a search for free memory at each new value.

load_helpers("SimpleForms")

# The loops with more than one variable. A `break` ends all of them.
const LOOP_BODIES = [
    "for i in 1:count, j in i:3\nall = string(all, i, j, \" \")\nend";
    "for i = 1:count, j in items, k = (i, j)\nj == 5 && continue\nk == 7 && break\nall = string(all, i, j, k, \" \")\nend";
    "for (i, item) in enumerate(items), (j, other) in zip(1:i, items)\nj == 3 && break\nall = string(all, i, item, j, other, \" \")\nend";
    "for i in 1:3, j in 1:3\ntry\nj == 2 && break\nall = string(all, i, j)\nfinally\nall = string(all, \"f\")\nend\nend";
    "for i in 1:3, j in 1:3\ntry\ntry\nj == 2 && i == 2 && break\nj == 1 && continue\nall = string(all, i, j)\nfinally\nall = string(all, \"f\")\nend\nfinally\nall = string(all, \"g\")\nend\nend";
    "for i in 1:3, j in 1:3\nplace = 0\nwhile true\nplace += 1\nplace == j && break\nend\nall = string(all, place)\nplace == 2 && break\nend";
    "for k in 1:2\nfor i in 1:3, j in 1:3\nj == 2 && break\nall = string(all, k, i, j, \" \")\nend\nk == 1 && continue\nall = string(all, \"last\")\nend";
    "for i in 1:3, j in 1:3\nfor k in 1:3, l in 1:3\nl == 2 && break\nall = string(all, i, j, k, l, \" \")\nend\ni == 2 && break\nend";
    "for i in note!(log, \"outer \", items), j in note!(log, \"inner \", 1:2)\nall = string(all, i, j, \" \")\nend";
    "for list in Any[items, (1, 2.5)], item in list\nitem isa Float64 && break\nall = string(all, item isa Int)\nend";
    "for i in 1:2, i in 5:6\nall = string(all, i)\nend";
    # The last variable can get another value, also from a `catch`.
    "for i in 1:2, j in 1:2\nall = string(all, i, j)\ntry\nerror(\"three\")\ncatch j\nall = string(all, j isa ErrorException)\nend\nall = string(all, j isa Int)\nj = 7\nall = string(all, j)\nend";
    # A variable of the block with the name of an outer loop variable.
    "for i in 1:2, j in 1:2\nif j == 1\nlocal i = 5\ni += j\nall = string(all, i)\nend\nend";
    "for i in 1:2, j in 1:2\nlocal i\ntry\nerror(\"three\")\ncatch i\nall = string(all, i isa ErrorException)\nend\nall = string(all, i isa Int, j)\nend";
    "for i in 1:2, j in 1:2\nlet i = i + 5\ni += j\nall = string(all, i)\ntry\nerror(\"three\")\ncatch i\nend\nall = string(all, i isa Int)\nend\nall = string(all, i, \" \")\nend";
    "for i in 1:2, j in 1:2\nfor i in 5:6\ntry\nerror(\"three\")\ncatch i\nend\nall = string(all, i isa Int)\nend\nall = string(all, i, \" \")\nend";
    "for i in 1:2, j in 1:2\nget = () -> begin\nlocal i = 3\ni += j\nreturn i\nend\nall = string(all, i, get(), \" \")\nend";
    "for _ in 1:2, (_, j) in [(1, 2), (3, 4)], k in 1:2\n_ = j\ntry\nerror(\"three\")\ncatch _\nall = string(all, j, k, \" \")\nend\nend"]

const OTHER_BODIES = [
    # Marks change nothing.
    "@inbounds items[1] = 4\n@inbounds items[2] += @inline double(count)\n@inbounds for i in 1:2, j in 1:2\nall = string(all, items[i + j - 1])\nend\n@inbounds return string(all, items[3])";
    "total = 0\n@inbounds @simd for i in eachindex(items)\ntotal += items[i]\nend\n@simd ivdep for i in 1:2\ntotal += i\nend\nall = string(total, @inbounds(items[1]) + 1, @inbounds items[1] + 1)";
    "@inbounds(items[2] = 9)\n@inbounds (items[3] = count)\nvalue = @inbounds(items[1] = 8)\n@inbounds((items[1] += 2))\nall = string(items[1], items[2], items[3], value)";
    "get = (@inline double(count)) + 1\nall = string(get)\n@inline note!(log, \"called\", 0)";
    # Numbers with another base, whose type comes from their digits.
    "all = string(0x1f, 0x01f, 0x1ffff, 0x1_ffff_ffff, 0b101, 0b1_0000_0000, 0o17, 0o777, 0x0f == 15, 0xff + 0x01, 0xff + 1, -0x01)";
    "values = Any[0x1f, 0x01f, 0x00001, 0x1ffffffff, 0b101, 0b100000000, 0o17, 0o777]\nfor value in values\nall = string(all, value isa UInt8, value isa UInt16, value isa UInt32, value isa UInt64)\nend";
    # Products without a sign, which join their values before each other operator but `^`.
    "all = string(2count, 2(count + 1), 3count^2, 2.5count, -2count, 12 / 2count, 2^2count, 2count * 3, 7 - 2count, 2items[1], 2box.count, 2double(count), 1 < 2count < 7, 2count ÷ 4, 12 ÷ 2count)";
    # Symbols of the operators.
    "all = string(:+, :(==), :end, :+ === Symbol(\"+\"), :(==) == Symbol(\"==\"))";
    # Lists in a tuple, in an array and in a call.
    "parts = (items..., count)\nall = string(length(parts), parts[4], length([items..., 1, items...]), add_all(items...), add_all(1, items..., 2), add_all((count,)...))";
    "values = (count == 3, 1 < count < 4, items..., 2count)\nall = string(length(values), values[2], values[6])";
    # Constants with a computed value.
    "all = string(MASK, MASK isa UInt8, WIDE, IS_SMALL, LAST_ITEM, PAIR_COUNT)";
    # Short methods in a method.
    "triple(x) = 3x\nadd(x, y = 2x) = x + y\nall = string(triple(count), add(1), add(1, 5), map(x -> 2x, (1, 2, 3))[3])"]

@testset "an update gives the result of stock Julia, and each value in its place runs one time" begin
    @test find_wrong_forms(UPDATE_BODIES) == []
end

@testset "a chain of comparisons" begin
    @test find_wrong_forms(CHAIN_BODIES) == []
end

# Stock Julia does not check what a struct maintains.
@testset "a chain in the condition of a struct" begin
    text = make_form_program(["small = Small(count)\nsmall.size += 7\nall = string(small.size)", "all = string(Small(-count).size)"])
    for result in run_calls(compile_program("$FORM_LIBRARY\n$text"; starts = RUN_FUNCTIONS), ["run_1" => "abc", "run_2" => "abc"])
        @test result.outcome == Giulia.stopped && contains(result.text, "0 <= small.size < 10")
    end
end

@testset "a loop with more than one variable" begin
    @test find_wrong_forms(LOOP_BODIES) == []
end

@testset "marks, numbers, products, symbols, lists and short methods" begin
    @test find_wrong_forms(OTHER_BODIES) == []
end
