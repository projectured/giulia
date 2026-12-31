# The scopes of the values in the head of a `let`. Each value is computed around its variable, so it sees the variables before it and none that only the block assigns. Each run is
# compared with stock Julia.

load_helpers("LanguageRun", "LibraryCalls")

using Random: Xoshiro

"The methods of the programs, and constants with the names of the variables. A value that finds a variable in the wrong scope gives another number than the constant."
const LET_METHODS = """
    const a = 100
    const b = 200
    const c = 300
    const d = 400
    function read_late(read)::Int
        try
            return read()
        catch
            return -1
        end
    end
    function describe_run(change, k::Int)
        seen = Int[]
        change(k, seen)
        return string(seen)
    end
    """

"Values of a variable, one for each kind of machine code: the type and the value."
const LET_KINDS = [("Int", "7"), ("Float64", "2.5"), ("Bool", "true"), ("Char", "'b'"), ("String", "\"text\""), ("Symbol", ":mark"), ("Vector{Int}", "[1, 2]"), ("Tuple{Int,String}", "(3, \"part\")"),
                   ("Union{Nothing,Int}", "nothing"), ("Any", "[2.5]")]

"Blocks with a `let` whose head reads a name that its block assigns. `value` and `other` are the arguments of the method, and `name` is a constant too."
const LET_READS = [
    "a closure that runs behind the assignment" => "let d = 1, read = () -> name\nname = value\nreturn string(read(), name)\nend",
    "a closure that runs before the assignment" => "let d = 1, read = () -> name\nfirst = string(read())\nname = value\nreturn string(first, name)\nend",
    "a closure that assigns the name" => "let d = 1, read = () -> (name = other; name)\nname = value\nfirst = string(read())\nreturn string(first, name)\nend",
    "a closure in a call" => "let d = 1, parts = map(part -> string(name, part), [1, 2])\nname = value\nreturn string(parts[1], parts[2], name)\nend",
    "a `let` in the head" => "let d = 1, first = (let e = 2, read = () -> name; name = other; string(read(), name) end)\nname = value\nreturn string(first, name)\nend",
    "a value that reads the name" => "let d = 1, first = string(name)\nname = value\nreturn string(first, name)\nend",
    "the first value" => "let read = () -> name, d = 1\nname = value\nreturn string(read(), name)\nend",
    "the third value" => "let d = 1, name = value, read = () -> name\nname = other\nreturn string(read(), name)\nend",
    "a value that assigns the name" => "let d = 1, first = (name = other;), read = () -> name\nname = value\nreturn string(first, read(), name)\nend",
    "a local function, which is a part of the block" => "let d = 1, read() = name\nfirst = \"no value\"\ntry\nfirst = string(read())\ncatch\nend\nname = value\nreturn string(first, read(), name)\nend",
    "a loop" => "text = \"\"\nfor round in 1:3\nlet d = round, read = () -> name\ntext = string(text, read())\nname = value\ntext = string(text, name, read())\nend\nend\nreturn text"]

"A random `let` with 2 to 4 values in its head. The values and the block read and assign the same names, and the closures in the head run in the block. `reads` has the forms of a read of `NAME`."
function write_random_let(random, reads, depth)
    names = ["a", "b", "c", "d"]
    read_name() = replace(rand(random, reads), "NAME" => rand(random, names))
    count = rand(random, 2:4)
    values = map(1:count) do place
        name, other = rand(random, names), rand(random, names)
        number = rand(random, 1:9)
        value = rand(random, ["$number", read_name(), read_name() * " + $number", "($other = $number;)", "($other = k; $other + $number)", "($other = $number; $(read_name()))"])
        action = rand(random, [read_name(), "($other = $number; $other)", "($other = $(read_name()) + 1; $(read_name()))"])
        return rand(random, ["$name = $value", "$name = $value", "$name::Int = $value", "($name, e) = ($value, $number)", "f$place = () -> $action", "f$place = () -> $action", "f$place() = $action"])
    end
    lines = ["let " * join(values, ", ")]
    called = filter(place -> startswith(values[place], "f"), 1:count)
    for _ in 1:rand(random, 3:6)
        name = rand(random, names)
        push!(lines, rand(random, ["$name = $(rand(random, 1:9))"; "$name = k"; "push!(seen, $(read_name()))"; "k > 1 && ($name = 7)"; ["push!(seen, f$place())" for place in called for _ in 1:3]]))
    end
    depth > 0 && append!(lines, write_random_let(random, reads, depth - 1))
    push!(lines, "push!(seen, $(read_name()))", "end", "push!(seen, $(read_name()))")
    rand(random, Bool) && (lines = ["for i in 1:3"; lines; "end"])
    rand(random, Bool) && pushfirst!(lines, rand(random, ["$(rand(random, names)) = 40", "k > 2 && ($(rand(random, names)) = 50)"]))
    return lines
end

"The text of some programs `<name>_<number>` with random `let`s, and the bodies that run them. `reads` has the forms of a read."
function write_random_programs(random, name, reads, count)
    methods = ["function $(name)_$index(k::Int, seen::Vector{Int})\n$(join(write_random_let(random, reads, rand(random, 0:1)), "\n"))\nreturn 0\nend\n" for index in 1:count]
    return join(methods), ["return string($(join(("describe_run($(name)_$index, $k)" for k in 1:3), ", \"; \", ")))" for index in 1:count]
end

"The forms of a read that asks first."
const ASKING_READS = ["(@isdefined(NAME) ? NAME : 16)", "(@isdefined(NAME) ? NAME : 16)", "read_late(() -> @isdefined(NAME) ? NAME : 17)"]

@testset "a value in the head of a `let` reads the variables of stock Julia" begin
    # One program has all the texts, because each program compiles the library.
    cases = [(block, type, value) for (_, block) in LET_READS for (type, value) in LET_KINDS]
    functions = ["function run_$number(value::$type, other::$type)\n$block\nend\n" for (number, (block, type, _)) in enumerate(cases)]
    bodies = ["return string(run_$number($value, $value))" for (number, (_, _, value)) in enumerate(cases)]
    random_text, random_bodies = write_random_programs(Xoshiro(563), "change", ["read_late(() -> NAME)"], 80)
    asking_text, asking_bodies = write_random_programs(Xoshiro(564), "ask", ASKING_READS, 40)
    text = string(LET_METHODS, "const name = \"program\"\n", join(functions), random_text, asking_text)
    @test compare_bodies(CALL_LIBRARY, text, [bodies; random_bodies; asking_bodies]) == []
    # Without the constant, the closure reads a name that the program does not have.
    errors = find_errors(ask_about(join(functions[1:length(LET_KINDS)])))
    @test length(errors) == length(LET_KINDS) && all(error -> contains(last(error), "name"), errors)
end

@testset "`@isdefined` in the head of a `let` is `false` for a name that no scope around the value assigns" begin
    methods, bodies = write_random_programs(Xoshiro(565), "ask", ASKING_READS, 40)
    @test compare_bodies(CALL_LIBRARY, replace(LET_METHODS, r"const . = \d+\n" => "") * methods, bodies) == []
end
