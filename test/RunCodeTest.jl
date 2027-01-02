# `run_code` runs a `Code` in the process of a program, and each text gives what stock Julia gives. `RunCodeStoreTest` has the errors and the hook, and `RunCodeProgramTest` and `RunCodeBuildTest` the way of a program to `run_code`.

load_helpers("PreparedRunCode")

# Each text runs one time, so an interpreter needs fewer instructions than a compile.
module RunCodeInJulia
Base.Experimental.@compiler_options compile=min infer=false optimize=0
end
include_string(RunCodeInJulia, RUN_CODE_THINGS)
Core.eval(RunCodeInJulia, :(const GIVEN = $(Meta.parse(GIVEN_NAMES))))

"What stock Julia gives for a text, with the output of the text before it."
function run_in_julia(text)
    # Julia compiles each name of the `let`, so it gets only those that can be in the text.
    names = filter(name -> occursin(string(name), text), keys(RunCodeInJulia.GIVEN))
    code = Expr(:let, Expr(:block, (:($name = GIVEN.$name) for name in names)...), Meta.parse(text))
    mktemp() do path, file
        value = redirect_stdout(() -> repr(Core.eval(RunCodeInJulia, code); context = :module => RunCodeInJulia), file)
        close(file)
        return read(path, String) * value * "\n"
    end
end

"Texts whose value is that of stock Julia."
const SAME_TEXTS = ["rho * 2", "1000.0 * rho / 12", "count * rho / (1 - (1 + rho)^(-count))", "sqrt(rho)", "1 + 1", "name", "count", "letter", "kind", "nil", "T", "small + byte", "pi * 2", "LIMIT + 2", "LIMIT2 + LIMIT",
    "double(rho)", "triple(rho)", "closure(3)", "point.x + point.y", "deep.value.value.x", "hide(deep).value.value.value.y", "Point{Int}(3, 4)", "sum_with(x -> x * rho, 3)", "greet(name)", "println(count)", "x = 5",
    "begin\n    x = 5\n    x * count\nend", "if count > 5\n    \"large\"\nelse\n    \"small\"\nend", "if count > 5\n    \"large\"\nend", "if count > 1\n    \"large\"\nend", "if count > 1\n    println(count)\nelse\n    count + 1\nend",
    "for i in 1:3\n    println(i)\nend", "while true\n    x = 1\n    break\nend", "try\n    error(\"no\")\ncatch e\n    e.msg\nend", "try\n    count\nfinally\n    println(name)\nend", "(count, name)", "(; count, b = 2)", "[1, 2, count]",
    "nil === nothing", "list[2]", "list[end]", "mixed[2]", "mixed[1] = 7", "point === Point{Int}(1, 2)", ":size", "count > 1 && count < 4", "flag || error(\"no\")", "flag && println(name)", "flag && name", "count > 5 && name", "\"count is \$count\"", "pair[2]", "named.size", "value", "given_values + 1",
    "(a, b) = (1, 2)", "begin\n    greet(name)\n    greet(\"b\")\nend", "typeof(rho)", "point isa Point{Int}", "'a'", "-count",
    # Functions as values. `shout` gives no value in Giulia.
    "scale(count)", "scale(count) + 1", "[closure(x) for x in list if count > 5]", "shout(count)", "if count > 1\n    shout(name)\nend", "try\n    shout(name)\nfinally\n    shout(count)\nend", "sum_with(scale, 3)", "sum_with(x -> scale(x) * rho, 3)", "apply_all(closure, list)",
    "[scale(1), closure(2)]", "functions[1](4)", "begin\n    add = x -> x + count\n    add(add(3))\nend", "apply_all(x -> begin\n    y = x + 1\n    return y * y\nend, [1, 2])", "count = \"a\"",
    "try\n    throw_text()\ncatch e\n    e.msg\nend", "((x, y) -> x + y)(count, 4)",
    # A value that runs one time.
    "1 < next_number(numbers) < 3", "list[next_index(numbers)] += 1", "begin\n    list[next_index(numbers)] *= 2\n    list\nend", "list[end] -= 1", "list[end - next_index(numbers) + 1] += rho", "begin\n    1 < next_number(numbers) < 3\n    numbers\nend",
    "begin\n    total = 0\n    for i in 1:3, j in 1:3\n        i * j == 4 && break\n        total += i * j\n    end\n    total\nend",
    # A given value with a name of the language, and a list of functions that is used as a module.
    "print(count)", "sleep(count) + 1", "length + 1", "begin\n    print(name)\n    length\nend", "(; length)", "((x; size) -> x + size)(1; size = length)", "((x; size = length) -> x + size)(1)", "((x, y = count; size = y + count) -> x + size)(1)", "((x; count = 2, size = count) -> x + size)(1) + count", "\"\$length\"", "sum_with(sleep, 3)", "sum_with(x -> sleep(x) + length, 3)",
    # The given function is called with a list of keywords or of values.
    "add(count; more...)", "add(list...)", "add(list...; more...)", "apply_all((x; options...) -> add(x; options...), list)",
    "apply_all(action -> action(count; more...), Any[(x; options...) -> add(x; options...), add])",
    "add(count, Int[]...)", "(x -> (y -> add(x, y; more...))(2))(count)", "((x; options...) -> (y -> add(x, y; options...))(2))(count; scale = 4)", "[add(x; more...) for x in list]", "[add(pair...) for pair in [(1, 2), (3, 4)]]",
    "((items...; options...) -> add(items...; options...))(1, 2; scale = 5)", "add(add(list...)...; more...)", "let f(x) = add(x...)\n    f(list)\nend", "fetch(@async add(list...))", "((add, x) -> add(x...))(triple, [2])",
    "apply_all(add, list)", "((x; options...) -> closure(x; options...))(count)", "begin\n    f = add\n    f(count; more...)\nend", "make([3, 4]...)", "apply_all(x -> sleep([x]...), list)",
    "tools.double(rho)", "tools.greet(name)", "begin\n    length = 7\n    length + 1\nend",
    "0x1f + byte", "1 < 0x02 < count", "begin\n    total = 0\n    for i in 1:2:9\n        total += i\n    end\n    total\nend", "\"\$(\"a\")b\$count\"",
    "invoke(greet, Tuple{String}, name)", "flag ? invoke(greet, Tuple{String}, name) : 2",
    # At the end of the code, a given function that gives no value is called with a list.
    "greet([name]...)", "say([name]...)", "tools.greet([name]...)", "(count; greet([name]...))", "let x = name\n    greet([x]...)\nend", "println([1, 2]...)",
    # A call at the end of a path gives no value, and only the run knows this. The function runs one time, and the value is `nothing`.
    "shout([1]...)", "functions[2]([count]...)", "Any[greet][1]([name]...)", "flag ? functions[2]([count]...) : 2",
    "functions[2](count)", "functions[1](count)", "flag ? functions[2](count) : 2", "(count; functions[2](count))", "Any[greet][1](name)", "let f = functions[2]\n    f(name)\nend",
    "begin\n    if count > 1\n        return functions[2](count)\n    end\n    3\nend", "try\n    functions[2](count)\nfinally\n    shout(name)\nend",
    "try\n    error(\"no\")\ncatch\n    functions[2](count)\nend", "begin\n    functions[2](count)\n    functions[2](name)\nend",
    # A task: its value, its one statement, or its block.
    "fetch(@async(mixed[1]::Int))", "fetch(@async(double(count)::Int))", "fetch(@async(fetch(@async(1 + 2))::Int))", "fetch(@async(flag ? count : 5))", "fetch(@async(2 < count < 10))", "fetch(@async(x -> x + count))(3)", "fetch(@async(flag && count > 1))",
    "fetch(@async begin\n    x = mixed[1]::Int\n    return x::Int\nend)", "fetch(Threads.@spawn begin\n    x = mixed[1]::Int\n    return x::Int\nend)", "fetch(@async (x = 3; x * count))", "wait(@async begin\n    flag && println(count)\nend)", "begin\n    task = @async for i in 1:2\n        println(i)\n    end\n    wait(task)\nend", "fetch(@async if flag\n    return 1\nelse\n    return 2\nend)",
    # A given type is a function, and so is a given function with another name.
    "make(3, 4)", "make(count, 4).y", "T(3.0) + 1", "point isa make", "say(name)", "[make(x, x) for x in 1:2]", "begin\n    make = 3\n    make + 1\nend", "Family(rho, 2.0)", "apply_all(triple, [1, 2])", "(() -> make(1, 2))()",
    # A given type stands in the text of a type, and a name that the code gives a value is a variable of the code.
    "((x::T) -> x + 1)(count)", "make[point]", "Family{T}(3, 4)", "Union{T,Nothing}[1, nothing]", "count isa Maybe", "make === Point{Int}", "hidden_type(point_of(deep))", "((x::Row) -> x.size)((size = 2,))", "sum_with(T -> T * 2.0, 3)",
    "let T = x -> x + 1\n    T(3)\nend", "try\n    error(\"no\")\ncatch make\n    make.msg\nend", "begin\n    total = 0\n    for T in 1:3\n        total += T\n    end\n    total\nend", "(; make = 3).make", "((x; T = 2) -> x + T)(1)",
    # A type that only a value holds, so the file does not have the list of its constructors.
    "typeof(Any[point][1])(3, 4)", "typeof(mixed[1])(2.0)", "typeof(Any[deep.value][1])(Point{Float64}(1.0, 2.0)).value.x", "begin\n    kind = Any[Hidden][1]\n    kind{Int}(3).value\nend",
    # The test of two types as a value and in a closure.
    "apply_all(x -> x <: Integer, Any[Int, String])", "begin\n    test = (<:)\n    (test(Int, Integer), test(String, Integer))\nend",
    # A value of a `primitive type`, also of one that no finished code names.
    "shade", "reinterpret(UInt16, shade) + 0x0001", "reinterpret(Shade, 0x0007)", "reinterpret(Shade, 0x0005) === shade", "(shade == make_shade(5), shade == make_shade(6))", "[shade, make_shade(2)]", "hide(shade).value === shade", "typeof(shade)",
    "shade isa Shade", "hash(shade) == hash(make_shade(5))", "Any[shade, 0x0005]", "reinterpret(Stamp{Int}, 7)", "reinterpret(Float64, reinterpret(Stamp{Shade}, 1.5))", "typeof(reinterpret(Stamp{Point{Int}}, 7))",
    # A `return` ends the code, and its value is the value of the code.
    "return count", "begin\n    count > 5 && return \"early\"\n    name\nend", "count > 5 && return 1", "if flag\n    return name\nelse\n    return count\nend", "try\n    return throw_text()\ncatch\n    return name\nend", "begin\n    x = 1\n    x > count && return x\n    y = \"a\"\n    y\nend", "begin\n    for i in list\n        i > 1 && return i * 2\n    end\n    name\nend",
    "begin\n    try\n        flag && return (count, name)\n    finally\n        println(name)\n    end\n    0\nend", "begin\n    if flag\n        return\n    end\n    count\nend", "while true\n    flag || return 1\n    return [x * 2 for x in list]\nend",
    # A value that nothing uses.
    "begin\n    count\n    count + 1\n    name\nend", "begin\n    count > 1 && count < 4\n    flag && name\n    if flag\n        count\n    else\n        name\n    end\n    for i in 1:1\n    end\nend", "begin\n    (count, name)\n    double(3)\n    rho * 2\nend",
    # A condition, a block and an assignment as a value, and new variables.
    "1 + (flag ? 1 : 2)", "flag ? count : name", "count > 5 ? 1 : count > 2 ? \"some\" : nothing", "(greet(name); 2)", "x = (greet(name); count + 1)", "[flag ? 1 : 2, (x = count; x * 2)]", "sum_with(x -> x > 1 ? 0.5 : rho, 3)", "\"\$(flag ? 1 : 2)\"",
    "let x = count, y = 2\n    x * y\nend", "let\n    count = 7\n    count + 1\nend", "begin\n    let count = count + 1, f(x) = x * 2\n        println(f(count))\n    end\n    count\nend", "let x = count\n    println(x)\nend", "1 + (let x = count\n    x * 2\nend)",
    "let x = 1\n    if flag\n        count\n    else\n        name\n    end\nend", "let length = 2\n    length + 1\nend", "let\n    local x = count\n    x + 1\nend", "let\n    local x = count\nend", "let\n    local x, y = 1, 2\nend", "a = b = count", "begin\n    a = (b = 2) + 1\n    a * b\nend",
    "begin\n    let x = count\n        x\n    end\n    name\nend", "sum_with(x -> let y = x * 2\n    return y\nend, 3)", "sum_with(x -> begin\n    twice(y) = y * 2\n    return twice(x)\nend, 3)", "x -> x",
    # One expression behind the `->` is the value, also `(a; b)`.
    "begin\n    f = x -> (y = 2x; double(y))\n    f(2)\nend", "apply_all(x -> flag ? (y = x; y + 1) : 0, [1, 2])",
    # A local function.
    "let\n    f(x) = (y = 2x; double(y))\n    1 + f(2)\nend", "let\n    function f(x)\n        return x + count\n    end\n    f(2)\nend", "let g(x) = begin\n        h(y) = y + 1\n        return h(x)\n    end\n    g(count)\nend",
    "try\n    f(x) = x * 2\n    f(count)\ncatch\n    0\nend", "begin\n    f = let\n        g(x) = x + 1\n    end\n    f(count)\nend", "(let\n    g(x) = x + 1\nend)(count)",
    # A label and a jump.
    "begin\n    x = 0\n    @label again\n    x += count\n    x < 20 && @goto again\n    x\nend", "begin\n    count > 1 && @goto done\n    x = 1\n    @label done\n    @isdefined(x)\nend",
    "try\n    count > 1 && @goto done\n    x = 1\n    @label done\n    x\ncatch e\n    (e.var, e.scope)\nend", "begin\n    count > 1 && @goto done\n    println(name)\n    @label done\nend",
    "begin\n    for x in list\n        for y in numbers\n            @goto never\n        end\n        x > 2 && @goto found\n    end\n    @label never\n    return \"none\"\n    @label found\n    \"found\"\nend",
    "begin\n    halve = function (x)\n        steps = 0\n        @label again\n        x <= 1 && return steps\n        x = div(x, 2)\n        steps += 1\n        @goto again\n    end\n    halve(count * 20)\nend",
    "if count > 1\n    @goto other\nelse\n    @label other\n    7\nend", "begin\n    x = 0\n    @label again\n    x += 1\n    if x > count\n        x\n    else\n        @goto again\n    end\nend",
    "begin\n    x = count\n    @label again\n    if x > 0\n        x -= 1\n        print(x)\n        @goto again\n    end\nend"]

"Texts with an empty list from a rule, and what the program gives. By decision 288 the list has the type that the compiler knows, and stock Julia takes the type of its own analysis."
const EMPTY_LIST_TEXTS = ["[x + 0.5 for x in Any[]]" => "Float64[]"]

"Texts of Julia, whose tree has short forms, and in which a function gives the value of its last statement."
const JULIA_TEXTS = ["1 < count < 4", "count + 1 + count", "count * 2 * rho + 1", "begin\n    x = 1\n    x += count\n    x\nend", "begin\n    list[1] *= 2\n    list[1]\nend",
    "if count > 5\n    1\nelseif count > 2\n    name\nelse\n    3\nend", "sum_with(3) do x\n    x * rho\nend", "0x1f + byte", "1 < next_number(numbers) < 3", "let f(x) = x * 2, y = count\n    f(y)\nend", "flag ? count : name",
    "sum_with(3) do x\n    y = x * rho\n    y + 1\nend", "apply_all(list) do x\n    add(x; more...)\nend", "apply_all(list) do x\n    add(x, [2]...)\nend", "apply_all(x -> begin\n    y = x + 1\n    y * y\nend, [1, 2])", "begin\n    f = x -> (y = 2x; double(y))\n    f(2)\nend", "apply_all(x -> if x > 1\n    y = x * 2\n    y + 1\nelse\n    0\nend, [1, 2])",
    "let f(x) = begin\n        y = x\n        y * 2\n    end\n    f(count)\nend", "apply_all(x -> try\n    error(\"no\")\ncatch\n    x\nend, [1, 2])", "sum_with(x -> let y = x\n    y * 2\nend, 3)",
    "let\n    function f(x)\n        y = 2x\n        double(y)\n    end\n    f(2)\nend", "fetch(@async begin\n    x = count\n    x + 1\nend)", "fetch(@async (x = 3; x * count))", "fetch(@async let y = 2\n    y * count\nend)",
    "begin\n    count > 5 || return \"small\"\n    name\nend"]

@testset "run_code" begin
    with_run_code_program() do ask, _
        @testset "a text gives what stock Julia gives" begin
            for text in SAME_TEXTS
                text == "x -> x" && continue
                @test (text, ask(text)) == (text, run_in_julia(text))
            end
            @test startswith(ask("x -> x"), "closure ")
        end
        @testset "a tree of the parser of Julia gives what stock Julia gives" begin
            for text in JULIA_TEXTS
                @test (text, ask("\x05" * text)) == (text, run_in_julia(text))
            end
            @test ask("\x05x = 1; x + count") == "4\n"
            refusal = ask("\x05x = 1\n1 // count")
            @test startswith(refusal, "! CodeException CodeException: `1 // count`: ") && endswith(refusal, ", in line 2\n")
        end
        @testset "an empty list from a rule is a known difference from stock Julia" begin
            for (text, value) in EMPTY_LIST_TEXTS
                @test ask(text) == value * "\n" != run_in_julia(text)
            end
        end
    end
end
