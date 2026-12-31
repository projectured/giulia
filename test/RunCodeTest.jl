# `run_code` runs a `Code` in the process of a program: each text gives what stock Julia gives, an error leaves the program in work, and a `collect` of the store does not hurt a program that
# runs. The program takes it from the branch `giulia-compiler`, whose names do not meet the names of the program.

load_helpers("NewServerUse")

"Definitions that mean the same in both languages."
const RUN_CODE_THINGS = """
    struct Point{T}
        x::T
        y::T
    end

    struct Hidden{T}
        value::T
    end

    # The type of the result is one that only the run makes, when the type of the value is one.
    function hide(value::T) where {T}
        return Hidden{T}(value)
    end

    function double(x)
        return x * 2
    end

    function point_of(deep)
        return deep.value.value
    end

    function ignore(x)
        return
    end

    function make_scale(factor)
        return x -> x * factor
    end

    function greet(name::String)
        println("hello ", name)
    end

    function sum_with(f, count::Int)
        total = 0.0
        for index in 1:count
            total = total + f(index)
        end
        return total
    end

    function apply_all(f, items)
        found = Any[]
        for item in items
            push!(found, f(item))
        end
        return found
    end

    # A call changes the list, so the list shows how often the code calls it.
    function next_number(numbers::Vector{Int})
        push!(numbers, length(numbers) + 1)
        return length(numbers)
    end

    function next_index(numbers::Vector{Int})
        return 1 + rem(next_number(numbers), 2)
    end

    # A loop without an end that no new code compiles.
    function count_up(place::Point{Int})
        total = place.x
        while true
            total = total + 1
        end
    end

    # The recursions fill the stack. No code of the program calls them, so their machine code comes while the program runs.
    function call_deep(left::Int)::Int
        if left < 1
            return end_deep(-left)
        end
        return call_deep(left - 1) + call_deep(-1)
    end

    function end_deep(left::Int)::Int
        if left < 1
            return 1
        end
        return end_deep(left - 1) + end_deep(left - 2)
    end

    # The same two functions with other names, so the first call of `end_late` can come at each depth.
    function call_late(left::Int)::Int
        if left < 1
            return end_late(-left)
        end
        return call_late(left - 1) + call_late(-1)
    end

    function end_late(left::Int)::Int
        if left < 1
            return 1
        end
        return end_late(left - 1) + end_late(left - 2)
    end

    function fits_stack(left::Int)
        try
            call_deep(left)
            return true
        catch
            return false
        end
    end

    # Calls `end_late` for the first time when no function of the run process has enough stack, at ten depths down to the last bytes. Gives how many of these calls throw.
    function count_full_stacks()
        low = 0
        high = 1000000
        while high - low > 1
            middle = (low + high) ÷ 2
            if fits_stack(middle)
                low = middle
            else
                high = middle
            end
        end
        count = 0
        for place in 0:9
            try
                call_late(low - place)
            catch exception
                if exception isa StackOverflowError
                    count = count + 1
                end
            end
        end
        return count
    end

    const LIMIT = 40

    # The compiler has a struct and a function with these names too.
    struct Node
        name::String
    end

    function get_text(node::Node, count::Int)
        return string(node.name, count)
    end
    """

const GIVEN_NAMES = """(; rho = 0.8, small = 1.5f0, count = 3, byte = UInt8(200), name = "pipe", letter = 'é', flag = true, kind = :round, nil = nothing, T = Int, point = Point{Int}(1, 2),
    deep = hide(hide(Point{Float64}(1.5, 2.0))), list = [1.5, 2.5], mixed = Any[1, "b", 'c'], pair = (1, "b"), named = (; size = 2, tag = "x"), triple = double, closure = x -> x + 1, value = Val(3), pi = 3,
    LIMIT2 = 1, given_values = 7, shout = x -> println("<", x, ">"), scale = make_scale(3), functions = Any[double, ignore], throw_text = () -> error("own"), numbers = Int[],
    print = x -> println("[", x, "]"), sleep = x -> x * 2, length = 5, tools = (; double, greet),
    make = Point{Int}, say = greet, Family = Point, Maybe = Union{Int,Nothing}, Row = @NamedTuple{size::Int}, hidden_type = typeof(hide(Point{Float64}(1.5, 2.0))))"""

"""
A program that reads texts, each with a byte 4 behind it, and writes for each one what it gives, or the type of the exception and its text. A text with a byte 5 at its start is one of Julia,
and `convert_julia_code` gives its code.
"""
const RUN_CODE_PROGRAM = """
    $RUN_CODE_THINGS
    # The value of `list[end] += 1` needs this method, which the library has.
    function Base.lastindex(items::Vector{T})::Int where {T}
        return length(items)
    end

    function read_next_text()
        bytes = UInt8[]
        byte = compiler_make_bytes(1)
        while compiler_read_bytes!(0, byte, 1, 1) == 1 && byte[1] != 4
            push!(bytes, byte[1])
        end
        return compiler_make_text(bytes)
    end

    function describe_exception(exception::Any)
        io = IOBuffer()
        showerror(io, exception)
        return string("! ", nameof(typeof(exception)), " ", String(Base.take!(io)))
    end

    function answer_text(text::String, names::NamedTuple)
        if text == "forget"
            compiler_forget_program!(compiler_get_new_code())
            return "forgotten"
        end
        try
            if ncodeunits(text) > 0 && compiler_get_byte(text, 1) == 5
                return repr(run_code(convert_julia_code(parse_written_code(compiler_get_text_part(text, 2, ncodeunits(text)))), names))
            end
            return repr(run_code(parse_code(text), names))
        catch exception
            return describe_exception(exception)
        end
    end

    function answer_texts()
        names = $GIVEN_NAMES
        while true
            text = read_next_text()
            if text == ""
                return
            elseif text == "lists"
                println(repr(run_code(parse_code("a - b"), [:b, :a, :unused], Any[1, 3.5, "c"])), " ", repr(run_code(5)), " ", repr(run_code(parse_code("run_code(6)"))))
                f = run_code(parse_code("G -> G * sqrt(2 * G)"))
                println(f(0.5), " ", repr(run_code(parse_code("f(2) + f(0.5)"), (; f))))
                try
                    run_code(parse_written_code("1 < 2 < 3"))
                catch exception
                    println(describe_exception(exception))
                end
            elseif text == "hook"
                for code in ["while true\\n    x = 1\\nend", "try\\n    count_up(place)\\nfinally\\n    println(name)\\nend", "begin\\n    count = 0\\n    while count < 10\\n        count = count + 1\\n    end\\n    count\\nend"]
                    calls = Any[]
                    hook = () -> begin
                        push!(calls, 1)
                        if length(calls) == 4
                            throw(InterruptException())
                        end
                    end
                    try
                        println(repr(run_code(parse_code(code), (; name = "end", place = Point{Int}(1, 2)); hook)), " ", length(calls) < 4)
                    catch exception
                        println(describe_exception(exception), " ", length(calls))
                    end
                end
            else
                println(answer_text(text, names))
            end
            print("\\x04")
            ccall((:fflush, COMPILER_LIBC), Int32, (Int,), 0)
        end
    end
    """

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
    "(a, b) = (1, 2)", "begin\n    greet(name)\n    greet(\"b\")\nend", "typeof(rho)", "get_text(Node(name), count)", "Node(\"a\")", "point isa Point{Int}", "'a'", "-count",
    # Functions as values. `shout` gives no value in Giulia.
    "scale(count)", "scale(count) + 1", "[closure(x) for x in list if count > 5]", "shout(count)", "if count > 1\n    shout(name)\nend", "try\n    shout(name)\nfinally\n    shout(count)\nend", "sum_with(scale, 3)", "sum_with(x -> scale(x) * rho, 3)", "apply_all(closure, list)",
    "[scale(1), closure(2)]", "functions[1](4)", "begin\n    add = x -> x + count\n    add(add(3))\nend", "apply_all(x -> begin\n    y = x + 1\n    return y * y\nend, [1, 2])", "count = \"a\"",
    "try\n    throw_text()\ncatch e\n    e.msg\nend", "((x, y) -> x + y)(count, 4)",
    # A value that runs one time.
    "1 < next_number(numbers) < 3", "list[next_index(numbers)] += 1", "begin\n    list[next_index(numbers)] *= 2\n    list\nend", "list[end] -= 1", "list[end - next_index(numbers) + 1] += rho", "begin\n    1 < next_number(numbers) < 3\n    numbers\nend",
    "begin\n    total = 0\n    for i in 1:3, j in 1:3\n        i * j == 4 && break\n        total += i * j\n    end\n    total\nend",
    # A given value with a name of the language, and a list of functions that is used as a module.
    "print(count)", "sleep(count) + 1", "length + 1", "begin\n    print(name)\n    length\nend", "(; length)", "((x; size) -> x + size)(1; size = length)", "((x; size = length) -> x + size)(1)", "((x, y = count; size = y + count) -> x + size)(1)", "((x; count = 2, size = count) -> x + size)(1) + count", "\"\$length\"", "sum_with(sleep, 3)", "sum_with(x -> sleep(x) + length, 3)",
    "tools.double(rho)", "tools.greet(name)", "begin\n    length = 7\n    length + 1\nend",
    "0x1f + byte", "1 < 0x02 < count", "begin\n    total = 0\n    for i in 1:2:9\n        total += i\n    end\n    total\nend", "\"\$(\"a\")b\$count\"",
    # A task: its value, its one statement, or its block.
    "fetch(@async(mixed[1]::Int))", "fetch(@async(double(count)::Int))", "fetch(@async(fetch(@async(1 + 2))::Int))", "fetch(@async(flag ? count : 5))", "fetch(@async(2 < count < 10))", "fetch(@async(x -> x + count))(3)", "fetch(@async(flag && count > 1))",
    "fetch(@async begin\n    x = mixed[1]::Int\n    return x::Int\nend)", "fetch(@async (x = 3; x * count))", "wait(@async begin\n    flag && println(count)\nend)", "begin\n    task = @async for i in 1:2\n        println(i)\n    end\n    wait(task)\nend", "fetch(@async if flag\n    return 1\nelse\n    return 2\nend)",
    # A given type is a function, and so is a given function with another name.
    "make(3, 4)", "make(count, 4).y", "T(3.0) + 1", "point isa make", "say(name)", "[make(x, x) for x in 1:2]", "begin\n    make = 3\n    make + 1\nend", "Family(rho, 2.0)", "apply_all(triple, [1, 2])", "(() -> make(1, 2))()",
    # A given type stands in the text of a type, and a name that the code gives a value is a variable of the code.
    "((x::T) -> x + 1)(count)", "make[point]", "Family{T}(3, 4)", "Union{T,Nothing}[1, nothing]", "count isa Maybe", "make === Point{Int}", "hidden_type(point_of(deep))", "((x::Row) -> x.size)((size = 2,))", "sum_with(T -> T * 2.0, 3)",
    "let T = x -> x + 1\n    T(3)\nend", "try\n    error(\"no\")\ncatch make\n    make.msg\nend", "begin\n    total = 0\n    for T in 1:3\n        total += T\n    end\n    total\nend", "(; make = 3).make", "((x; T = 2) -> x + T)(1)",
    # A type that only a value holds, so the file does not have the list of its constructors.
    "typeof(Any[point][1])(3, 4)", "typeof(mixed[1])(2.0)", "typeof(Any[deep.value][1])(Point{Float64}(1.0, 2.0)).value.x", "begin\n    kind = Any[Hidden][1]\n    kind{Int}(3).value\nend",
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
    "try\n    f(x) = x * 2\n    f(count)\ncatch\n    0\nend", "begin\n    f = let\n        g(x) = x + 1\n    end\n    f(count)\nend", "(let\n    g(x) = x + 1\nend)(count)"]

"Texts with an empty list from a rule, and what the program gives. By decision 288 the list has the type that the compiler knows, and stock Julia takes the type of its own analysis."
const EMPTY_LIST_TEXTS = ["[x + 0.5 for x in Any[]]" => "Float64[]"]

"Texts of Julia, whose tree has short forms, and in which a function gives the value of its last statement."
const JULIA_TEXTS = ["1 < count < 4", "count + 1 + count", "count * 2 * rho + 1", "begin\n    x = 1\n    x += count\n    x\nend", "begin\n    list[1] *= 2\n    list[1]\nend",
    "if count > 5\n    1\nelseif count > 2\n    name\nelse\n    3\nend", "sum_with(3) do x\n    x * rho\nend", "0x1f + byte", "1 < next_number(numbers) < 3", "let f(x) = x * 2, y = count\n    f(y)\nend", "flag ? count : name",
    "sum_with(3) do x\n    y = x * rho\n    y + 1\nend", "apply_all(x -> begin\n    y = x + 1\n    y * y\nend, [1, 2])", "begin\n    f = x -> (y = 2x; double(y))\n    f(2)\nend", "apply_all(x -> if x > 1\n    y = x * 2\n    y + 1\nelse\n    0\nend, [1, 2])",
    "let f(x) = begin\n        y = x\n        y * 2\n    end\n    f(count)\nend", "apply_all(x -> try\n    error(\"no\")\ncatch\n    x\nend, [1, 2])", "sum_with(x -> let y = x\n    y * 2\nend, 3)",
    "let\n    function f(x)\n        y = 2x\n        double(y)\n    end\n    f(2)\nend", "fetch(@async begin\n    x = count\n    x + 1\nend)", "fetch(@async (x = 3; x * count))", "fetch(@async let y = 2\n    y * count\nend)",
    "begin\n    count > 5 || return \"small\"\n    name\nend"]

"Texts that throw an exception, and what the program says about it."
const WRONG_TEXTS = ["TextTable(1)" => "! UndefVarError UndefVarError: `TextTable` not defined", "foo + 1" => "! UndefVarError UndefVarError: `foo` not defined", "foo(count)" => "! UndefVarError UndefVarError: `foo` not defined",
    "count + \"a\"" => "! CodeException CodeException(1, \"`+` needs two numbers, it gets Int and String\")", "count(4)" => "! CodeException CodeException(1, \"a call needs a function, count gives Int\")", "length(4)" => "! CodeException CodeException(1, \"a call needs a function, length gives Int\")",
    "((x; count = count) -> x + count)(1)" => "! CodeException CodeException(1, \"`count`: the default value of the argument count names count, which is no argument before it",
    "((; length = 2) -> length)()" => "! CodeException CodeException(1, \"`length` is a given value, a name of the language and the keyword of a closure; give the keyword or the value another name\")",
    "1 + println(count)" => "! CodeException CodeException(1, \"`println(count)`: this call gives no value\")", "error(\"no\")" => "! ErrorException no", "!flag || error(\"no\")" => "! ErrorException no", "x::Int = 3" => "! CodeException CodeException(1, \"a variable of the instance has the type of its last value, so write no type here\")", "mixed[9]" => "! BoundsError ", "throw_text()" => "! ErrorException own",
    "call_deep(1000000)" => "! StackOverflowError StackOverflowError:",
    # The language itself has a `show`, and the last value in a closure needs a `return`.
    "show(count)" => "! CodeException CodeException(1, \"`show(count)`: `show` needs 2 values", "x -> begin\n    y = x + 1\n    y * y\nend" => "! CodeException CodeException(1, \"`y * y`: nothing uses this value",
    "x -> begin\n    count\nend" => "! CodeException CodeException(1, \"`count`: nothing uses this value",
    "1 + shout(count)" => "! CodeException CodeException(1, \"closure ", "begin\n    greet(string(count))\n    count = \"a\"\nend" => "! CodeException ",
    "make(1)" => "! MethodError MethodError: no method matching Point{Int64}(::Int64)",
    "Row((size = 2,))" => "! MissingFormError Giulia has no call of this type that only the run knows yet",
    # A name in the text of the type has another value in the code, so `make` is a variable.
    "begin\n    Point = 3\n    make[Point]\nend" => "! CodeException CodeException(1, \"an index needs an array or a text, make gives DataType\")",
    # Only the run finds the function here.
    "1 + functions[2](count)" => "! MissingFormError the called function gives no value, and the place of its call needs one",
    "greet(count)" => "! CodeException CodeException(1, \"there is no greet(Int); greet exists as greet(String)\")",
    "x = count > 5 ? 1 : return 3" => "! CodeException CodeException(1, \"`run_code` can not run a `return` in the middle of a value; write it as a statement, such as `x > 3 && return x`\")",
    "begin\n    return name\n    count\nend" => "! CodeException CodeException(1, \"`count`: this can never run, because no path before it continues\")",
    "function f(x)\n    return x\nend" => "! CodeException CodeException(1, \"`run_code` can not run a definition, and this code has a `function`\")",
    # The top of a request holds no `local`.
    "begin\n    local x = count\n    x + 1\nend" => "! CodeException CodeException(1, \"`x = count`: `local x` makes a new variable of a function, a loop, a `let` or a `try`",
    "begin\n    const A = 1\n    A\nend" => "! CodeException CodeException(1, \"`run_code` can not run a definition, and this code has a `const`\")"]

@testset "run_code" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "run")
        mkdir(store)
        # Only the server searches less often. The program with the new code has the settings of the tests.
        with_new_server(store; search_each = get_search_of_large_server()) do send
            code, answer = send("set", "main"; input = RUN_CODE_PROGRAM, limit = 120)
            @test code == 0 && contains(answer, "there is no function or struct run_code; `giulia merge giulia-compiler <branch> --only run_code parse_code showerror --with-used` brings it into a branch")
            code, answer = send("merge", "giulia-compiler", "main", "--only", "run_code", "parse_code", "parse_written_code", "convert_julia_code", "showerror", "--with-used"; limit = 120)
            @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"blocked_count\": 0")
            code == 0 || (println(answer); return)
            # `ParseCodeTest` checks the same number in the branch `giulia-parser`. So a program can take things from both branches.
            @test read_struct_number(store, find_branch_program(send, "giulia-compiler"), "Code") == "~mpczwxw0sc"
            code, answer = send("build", "main", "answer_texts()", path; limit = 120)
            @test code == 0
            code == 0 || (println(answer); return)

            program = open(`$path`, "r+")
            ask(text) = (write(program, text, '\x04'); flush(program); chop(with_time_limit(() -> readuntil(program, '\x04'; keep = true), program)))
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
                @test startswith(ask("\x05x = 1\n1 // count"), "! CodeException CodeException(2, \"`1 // count`: ")
            end
            @testset "an empty list from a rule is a known difference from stock Julia" begin
                for (text, value) in EMPTY_LIST_TEXTS
                    @test ask(text) == value * "\n" != run_in_julia(text)
                end
            end
            @testset "a text with an error leaves the program in work" begin
                for (text, start) in WRONG_TEXTS
                    @test startswith(ask(text), start) || (println(text, "\n", ask(text)); false)
                    @test ask("count + 1") == "4\n"
                end
            end
            @testset "a function whose first call comes at the end of the stack leaves the program in work" begin
                @test (ask("count_full_stacks()"), ask("call_late(3)")) == ("10\n", "7\n")
            end
            @testset "the names can come in a list, and a value of one code can go into another one" begin
                @test ask("lists") == "2.5 5 6\n0.5 $(repr(2 * sqrt(4) + 0.5))\n! CodeException CodeException(1, \"a `Code` with the head `comparison` and 5 parts is no code of the language; `parse_code` gives the code of a text\")\n"
            end
            @testset "the program calls the hook while new code runs, and an exception of the hook stops the code" begin
                @test ask("hook") == "! InterruptException InterruptException: 4\nend\n! InterruptException InterruptException: 4\n10 true\n"
            end
            @testset "the compiler can forget the program, and the store can change" begin
                @test ask("forget") == "forgotten\n" && ask("hide(deep).value.value.value.x + LIMIT") == "41.5\n" && ask("closure(4)") == "5\n"
                @test first(send("set", "main"; input = "const LIMIT = 50")) == 0
                @test first(send("collect")) == 0
                @test ask("LIMIT + 3") == "43\n" && ask("sum_with(x -> double(x), 4)") == "20.0\n"
            end
            close(program)
            @testset "a program with the compiler of another version can not have new code" begin
                @test first(send("set", "main"; input = "const COMPILER_HASH = \"another version\"")) == 0
                code, answer = send("build", "main", "answer_texts()", path; limit = 120)
                @test code == 1 && contains(answer, "the program has the compiler of another version of Giulia, so it can not run new code; `giulia merge giulia-compiler <branch> --known --with-used` brings")
            end
        end
    end
end

@testset "the files of the branch giulia-compiler" begin
    read_paths(name) = readlines(joinpath(dirname(@__DIR__), name))
    @test read_paths("parser/compiler-groups") == [read_paths("server/groups"); filter(startswith("parser/"), read_paths("parser/groups")); "parser/NewCode.gl"; "parser/RunCode.gl"]
end
