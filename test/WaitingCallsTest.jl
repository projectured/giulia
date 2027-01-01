# The list of the calls that waited when a run ended. The table of a block names the expression of each call in it, also in the copies of small functions.

load_helpers("CallTableUse", "LanguageRun", "LanguageText", "NewServerUse", "ServerUse")

"The table of the code of a function, with the slots of its numbers."
function read_function_table(program, slot; kind = Compiler.ASK_CODE)
    code = Compiler.read_code(program, get_answer(program, kind, slot))
    block = make_stored_block(Compiler.fill_slot_numbers(code.text, collect(1:length(code.slots))))
    return (; read_call_table(block)..., slots = program.names.texts[code.slots])
end

get_call_nodes(program, slot) = parse.(Int, split(get_answer(program, Compiler.ASK_CALL_NODES, slot), '\n'; keepempty = false))

"The number of the calls in the text for LLVM of a function, without its copies."
count_calls(llvm_text) = count(r"^  (%\S+ = )?(tail )?call "m, match(r"^define (?!internal).*?^}"ms, llvm_text).match)

const CHAIN_PROGRAM = """
    struct Oops <: Exception
        code::Int
    end

    function check(x::Int)
        if x > 3
            throw(Oops(x))
        end
        return x + 1
    end

    function check_twice(x::Int)
        return check(x) + check(x * 2)
    end

    function pick(values::Vector{Int}, x::Int)
        try
            return values[check_twice(x)]
        catch
            return div(x, length(values))
        end
    end

    function outer(x::Int, y::Int = check(x))
        return x + y
    end

    function wide(x::Int; y::Int = 1)
        return check(x) + y
    end
    """

@testset "a value with a large alignment gives no frame pointer" begin
    # LLVM keeps a wide register in the frame over a call, and its place has the alignment of the register. The memory of 64 bytes stands for it.
    # `LLVM_TEXT_END` gives the attributes with the number 0.
    make_text(number, attributes) = """
        define void @f(ptr %table) #$number {
          %place = alloca <8 x i64>, align 64
          store volatile <8 x i64> zeroinitializer, ptr %place, align 8
          %call = load ptr, ptr %table
          call void %call(ptr %table)
          ret void
        }
        $attributes"""
    knows_frame(number, attributes) = all(((place, words),) -> words > 0, read_call_table(make_stored_block(make_text(number, attributes))).frames)
    @test knows_frame(0, "")
    line = first(split(CompilerInJulia.LLVM_TEXT_END, '\n'))
    @test !knows_frame(1, replace(line, "#0" => "#1", "\"no-realign-stack\" " => "") * "\n")
end

@testset "the table of a block names the expression of each call" begin
    program = ask_about(CHAIN_PROGRAM)
    reading = Compiler.read_definitions(CHAIN_PROGRAM, program.names)
    trees = Dict(program.names.texts[definition.slot] => definition.tree for definition in reading.definitions)
    trees["wide(Int; y::Int)"] = trees["wide(Int)"]
    function show_step(slot, call)
        node = get(get_call_nodes(program, slot), call, 0)
        found = node == 0 ? nothing : Compiler.find_node(trees[slot], node)
        return "$(first(split(slot, '('))): $(found === nothing ? "" : CHAIN_PROGRAM[found.first:found.last])"
    end
    "The different chains of a function, the innermost expression first."
    function show_chains(slot)
        (; calls, slots) = read_function_table(program, slot)
        return unique(join([[show_step(slots[number], step) for (number, step) in copies]; show_step(slot, call)], " < ")
                      for (_, (call, copies)) in calls if (call, copies) != (0, []))
    end
    # The first call of a function looks whether its test must stop, and belongs to no expression.
    @test show_chains("check(Int)") == ["check: throw(Oops(x))"]
    @test show_chains("check_twice(Int)") ==
          ["check_twice: ", "check: throw(Oops(x)) < check_twice: check(x)", "check: throw(Oops(x)) < check_twice: check(x * 2)"]
    @test ["check_twice: check(x * 2) < pick: check_twice(x)", "pick: values[check_twice(x)]", "pick: div(x, length(values))"] ⊆
          show_chains("pick(Vector{Int}, Int)")
    # The code of a slot without a definition has calls without an expression.
    @test show_chains("default outer(Int)") ⊇ ["check: throw(Oops(x)) < default outer: ", "default outer: "]
    @test "wide: " in show_chains("wide(Int)")
    @test "check: throw(Oops(x)) < wide: check(x)" in show_chains("wide(Int; y::Int)")
    # Only a normal run makes a list, so the code for a traced run has an empty table.
    traced = read_function_table(program, "check_twice(Int)"; kind = Compiler.ASK_TRACED_CODE)
    @test traced.size > 0 && isempty(traced.frames) && isempty(traced.calls)
end

@testset "each call of the example of the language has an expression and a frame" begin
    program = ask_about(LANGUAGE_PROGRAM)
    # The methods with type parameters, also those inside of a struct. They have no code, because a call runs the code for its exact types.
    definitions = Compiler.read_definitions(LANGUAGE_PROGRAM, program.names).definitions
    open_slots = Set(program.names.texts[definition.slot] for definition in definitions if Compiler.has_type_parameters(definition.tree))
    slots = filter(endswith(')'), get_slots(program))
    for slot in slots
        code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
        @test isempty(code.text) == (slot in open_slots)
        isempty(code.text) && continue
        nodes = get_call_nodes(program, slot)
        # The code of a definition with keywords or with default values can be a small code, whose tree the compiler makes.
        @test isempty(nodes) || length(nodes) == count_calls(code.text)
        (; size, frames, calls) = read_function_table(program, slot)
        @test issorted(first.(frames)) && issorted(first.(calls)) && first(frames) == (0, 1)
        # A row without a call is the start of a helper with code of its own.
        for (place, (call, copies)) in calls
            call == 0 && isempty(copies) && continue
            # The stack pointer is a multiple of 16 at a call, and the return address lies at the end of the frame. A function that ends with a call
            # can jump to the other function, and then it has no frame left.
            distance = last(frames[searchsortedlast(frames, place; by = first)]) - 1
            @test place < size && (isodd(distance) || distance == 0) && (isempty(nodes) || call <= length(nodes))
        end
    end
end

const WAITING_PROGRAM = """
    struct Oops <: Exception
        code::Int
    end

    abstract type Shape end

    struct Circle <: Shape
        size::Int
    end

    struct Square <: Shape
        size::Int
    end

    function check(x::Int)
        if x > 3
            throw(Oops(x))
        end
        return x + 1
    end

    function measure(shape::Circle, values::Vector{Int})
        return values[shape.size]
    end

    function measure(shape::Square, values::Vector{Int})
        return div(length(values), shape.size)
    end

    function measure_all(shapes::Vector{Shape}, values::Vector{Int})
        sum = 0
        for shape in shapes
            sum = sum + measure(shape, values)
        end
        return sum
    end

    function outer(x::Int, y::Int = check(x))
        return x + y
    end

    function wide(x::Int; y::Int = 1)
        return check(x) + y
    end

    function count_down(x::Int)::Int
        if x == 0
            error("the end")
        end
        return 0 - count_down(x - 1)
    end

    function sum_values(values::Vector{Int}, first::Int)::Int
        product = values[first] * values[first + 1]
        return product - sum_values(values, first + 2)
    end

    function name_number(x::Int)
        if x == 0
            return "zero"
        end
        return "another one"
    end

    function call_throw(text::String)
        return name_number(1 + check(ncodeunits(text)))
    end

    function call_select(text::String)
        shapes = Shape[]
        push!(shapes, Circle(2))
        push!(shapes, Square(1))
        push!(shapes, Circle(ncodeunits(text)))
        return name_number(measure_all(shapes, [1, 2, 3]))
    end

    function call_divide(text::String)
        shapes = Shape[]
        push!(shapes, Square(0))
        return name_number(measure_all(shapes, [1, 2, 3]))
    end

    function call_default(text::String)
        return name_number(outer(ncodeunits(text)))
    end

    function call_keyword(text::String)
        return name_number(wide(ncodeunits(text); y = 2) + wide(ncodeunits(text)))
    end

    function call_invoke(text::String)
        return name_number(invoke(wide, Tuple{Int}, ncodeunits(text); y = 2))
    end

    function call_deep(text::String)
        return name_number(count_down(ncodeunits(text)))
    end

    function call_forever(text::String)
        return name_number(count_down(0 - 1))
    end

    function call_values(text::String)
        return name_number(sum_values([1, 2, 3, 4, 5], 1))
    end

    function call_empty(text::String)
        values = Int[]
        try
            check(4)
        catch
            push!(values, pop!(values))
        end
        return text
    end

    function step_0(x::Int)
        return check(x)
    end

    $(join("function step_$step(x::Int)\n    return step_$(step - 1)(x) + $step\nend\n" for step in 1:11))
    function call_steps(text::String)
        return name_number(step_11(ncodeunits(text)))
    end

    function add_one(x::Int)
        return 1 + check(x)
    end

    function run_again(x::Int)
        try
            return add_one(x)
        catch
            rethrow()
        end
    end

    function run_to_end(x::Int, ends::Vector{Int})
        try
            return 2 + run_again(x)
        finally
            push!(ends, check(0))
        end
    end

    function call_again(text::String)
        return name_number(run_to_end(ncodeunits(text), Int[]))
    end

    function run_twice(x::Int)
        try
            try
                return add_one(x)
            finally
                check(1)
            end
        catch
            try
                check(2 * x)
            catch
                check(2)
            end
            rethrow()
        end
    end

    function call_twice(text::String)
        return name_number(run_twice(ncodeunits(text)))
    end

    function throw_other(x::Int)
        try
            return add_one(x)
        catch exception
            throw(exception)
        end
    end

    function call_other(text::String)
        return name_number(throw_other(ncodeunits(text)))
    end

    function count_with_end(x::Int)::Int
        try
            if x == 0
                error("the end")
            end
            return 0 - count_with_end(x - 1)
        finally
            check(3)
        end
    end

    function call_ends(text::String)
        return name_number(count_with_end(ncodeunits(text)))
    end

    function call_no_end(text::String)
        return name_number(count_with_end(0 - 1))
    end

    struct Point
        x::Int
    end

    function Base.:+(point::Point, other::Point)
        return Point(1 + check(point.x + other.x))
    end

    function Base.getindex(point::Point, place::Int)
        return 1 + check(place + point.x)
    end

    function call_operator(text::String)
        return name_number((Point(1) + Point(ncodeunits(text))).x)
    end

    function call_brackets(text::String)
        return name_number(Point(1)[ncodeunits(text)])
    end

    function apply(f::Function, x::Int)::Int
        return f(x)::Int
    end

    function call_closure(text::String)
        limit = 5
        return name_number(apply((x::Int) -> 1 + check(x + limit), ncodeunits(text)))
    end

    function call_name(text::String)
        return name_number(apply(add_one, ncodeunits(text)))
    end

    function call_local(text::String)
        sum = 0
        function add(x::Int)::Int
            try
                sum = sum + add_one(x)
            catch
                rethrow()
            end
            return sum
        end
        add(1)
        return name_number(add(ncodeunits(text)))
    end

    function leave_shared(x::Int)
        try
            return x
        finally
            last = x
            next = () -> begin
                last = last + 1
                return last
            end
            next()
            add_one(last)
        end
    end

    function call_leave(text::String)
        return name_number(leave_shared(ncodeunits(text)))
    end

    function call_tuple(text::String)
        first, second = (1, add_one(ncodeunits(text)))
        return name_number(first + second)
    end

    function pick_part(parts::NTuple{2,Any}, place::Int)
        return parts[place]
    end

    function read_size(item)
        return item.size + 1
    end

    function call_field(text::String)
        return name_number(read_size(Oops(ncodeunits(text))))
    end

    function call_part(text::String)
        return name_number(pick_part((1, text), ncodeunits(text))::Int)
    end
    """

@testset "a run that ended has the calls that waited" begin
    # Each function is a block of its own, or has a copy of each small one. The list is the same. LLVM makes a loop from a recursion with a sum, so the functions
    # that call themselves have a difference.
    for copy_limit in (0, 20, 200), safety_level in (0, 2)
        program = compile_program(WAITING_PROGRAM; copy_limit, safety_level)
        reading = Compiler.read_definitions(WAITING_PROGRAM, program.questions.names)
        trees = Dict(program.questions.names.texts[definition.slot] => definition.tree for definition in reading.definitions)
        function show_call((slot, call))
            node = get(get_call_nodes(program.questions, slot), call, 0)
            node == 0 && return slot
            # The code of a closure is a part of the text of its method, and that of a method with keywords has a slot of its own.
            number = Compiler.get_number!(program.questions.names, slot)
            Compiler.is_closure_slot(program.questions.names, number) && (node = Compiler.find_method_node(program.questions, number, node))
            method = program.questions.names.texts[Compiler.find_code_definition(program.questions, number)]
            found = Compiler.find_node(trees[method], node)
            return "$slot: $(WAITING_PROGRAM[found.first:found.last])"
        end
        names = ["call_throw", "call_select", "call_divide", "call_default", "call_keyword", "call_invoke", "call_deep", "call_forever", "call_values", "call_empty", "call_steps", "call_again",
                 "call_twice", "call_other", "call_ends", "call_no_end", "call_operator", "call_brackets", "call_closure", "call_name", "call_local", "call_leave",
                 "call_tuple", "call_part", "call_field"]
        results = Dict(zip(names, run_calls(program, [name => "x" ^ 30 for name in names]; time_limit = 1.0)))
        show_calls(name) = show_call.(results[name].waiting.calls)
        @test results["call_throw"].exception == "Oops"
        @test show_calls("call_throw") == ["check(Int): throw(Oops(x))", "call_throw(String): check(ncodeunits(text))"]
        @test show_calls("call_select") == ["measure(Circle, Vector{Int}): values[shape.size]", "measure_all(Vector{Shape}, Vector{Int}): measure(shape, values)",
                                            "call_select(String): measure_all(shapes, [1, 2, 3])"]
        @test show_calls("call_divide") == ["measure(Square, Vector{Int}): div(length(values), shape.size)", "measure_all(Vector{Shape}, Vector{Int}): measure(shape, values)",
                                            "call_divide(String): measure_all(shapes, [1, 2, 3])"]
        @test show_calls("call_default") == ["check(Int): throw(Oops(x))", "default outer(Int)", "call_default(String): outer(ncodeunits(text))"]
        @test show_calls("call_keyword") == ["check(Int): throw(Oops(x))", "wide(Int; y::Int): check(x)", "call_keyword(String): wide(ncodeunits(text); y = 2)"]
        @test show_calls("call_invoke") == ["check(Int): throw(Oops(x))", "wide(Int; y::Int): check(x)", "call_invoke(String): invoke(wide, Tuple{Int}, ncodeunits(text); y = 2)"]
        # A long list has its first 15 calls and its last 5.
        @test results["call_deep"].waiting.count == 32
        @test show_calls("call_deep") == ["count_down(Int): error(\"the end\")"; fill("count_down(Int): count_down(x - 1)", 18); "call_deep(String): count_down(ncodeunits(text))"]
        @test results["call_forever"].outcome == Giulia.stack_full && results["call_forever"].waiting.count > 10_000
        @test show_calls("call_forever")[[1, 15, 16, 19, 20]] == [fill("count_down(Int): count_down(x - 1)", 4); "call_forever(String): count_down(0 - 1)"]
        @test show_calls("call_values") == ["sum_values(Vector{Int}, Int): values[first + 1]"; fill("sum_values(Vector{Int}, Int): sum_values(values, first + 2)", 2);
                                            "call_values(String): sum_values([1, 2, 3, 4, 5], 1)"]
        @test show_calls("call_empty")[1] == "call_empty(String): pop!(values)"
        # The copies lie in one another. The call of `check` is the end of `step_0`, so it is a jump, and `step_0` waits only as a copy.
        end_call = copy_limit == 0 ? [] : ["step_0(Int): check(x)"]
        @test show_calls("call_steps") == ["check(Int): throw(Oops(x))"; end_call; ["step_$step(Int): step_$(step - 1)(x)" for step in 1:11]; "call_steps(String): step_11(ncodeunits(text))"]
        # `rethrow()` and the end of a `finally` keep the calls of the throw, and the calls that wait for them follow.
        thrown = ["check(Int): throw(Oops(x))", "add_one(Int): check(x)"]
        @test show_calls("call_again") == [thrown; "run_again(Int): add_one(x)"; "run_to_end(Int, Vector{Int}): run_again(x)"; "call_again(String): run_to_end(ncodeunits(text), Int[])"]
        @test show_calls("call_twice") == [thrown; "run_twice(Int): add_one(x)"; "call_twice(String): run_twice(ncodeunits(text))"]
        @test show_calls("call_other") == ["throw_other(Int): throw(exception)", "call_other(String): throw_other(ncodeunits(text))"]
        @test results["call_ends"].waiting.count == 32
        @test show_calls("call_ends") == ["count_with_end(Int): error(\"the end\")"; fill("count_with_end(Int): count_with_end(x - 1)", 18); "call_ends(String): count_with_end(ncodeunits(text))"]
        @test results["call_no_end"].outcome == Giulia.stack_full && results["call_no_end"].waiting.count > 1_000
        @test show_calls("call_no_end")[16:20] == [fill("count_with_end(Int): count_with_end(x - 1)", 4); "call_no_end(String): count_with_end(0 - 1)"]
        # An operator and the brackets are calls of the methods that the program has for its struct.
        @test show_calls("call_operator") == ["check(Int): throw(Oops(x))", "+(Point, Point): check(point.x + other.x)", "call_operator(String): Point(1) + Point(ncodeunits(text))"]
        @test show_calls("call_brackets") == ["check(Int): throw(Oops(x))", "getindex(Point, Int): check(place + point.x)", "call_brackets(String): Point(1)[ncodeunits(text)]"]
        # A closure waits with its own slot. The code between the call of a function as a value and the function has no place in the list.
        @test show_calls("call_closure") == ["check(Int): throw(Oops(x))", "Closure {1, call_closure(String)}(Int): check(x + limit)", "apply(Function, Int): f(x)",
                                             "call_closure(String): apply((x::Int) -> 1 + check(x + limit), ncodeunits(text))"]
        @test show_calls("call_name") == [thrown; "apply(Function, Int): f(x)"; "call_name(String): apply(add_one, ncodeunits(text))"]
        @test show_calls("call_local") == [thrown; "Closure {1, call_local(String)}(Int): add_one(x)"; "call_local(String): add(ncodeunits(text))"]
        # A tuple of exact types is no value in memory, and one in the place of an open type is a value of the machine.
        @test show_calls("call_tuple") == [thrown; "call_tuple(String): add_one(ncodeunits(text))"]
        @test show_calls("call_part") == ["pick_part(Tuple{Any,Any}, Int): parts[place]", "call_part(String): pick_part((1, text), ncodeunits(text))"]
        # The run process looks for a field by its name.
        @test show_calls("call_field") == ["read_size(Any): item.size", "call_field(String): read_size(Oops(ncodeunits(text)))"]
        # A `return` runs the `finally` block, whose shared variables get their boxes there.
        @test show_calls("call_leave") == [thrown; "leave_shared(Int): add_one(last)"; "call_leave(String): leave_shared(ncodeunits(text))"]
    end
end

# Each function calls a function or a closure with `...` as a value, with another count of values. Most of the counts have no entry of their own. The index in the error has all the values.
const LISTED_PROGRAM = """
    function open_value(value)::Any
        return value
    end

    function read_listed(items...)
        place = 0
        for index in 1:length(items)
            place = 10 * place + items[index]::Int
        end
        return [1][place + 2]
    end

    function make_reader(first::Int)
        return (items...) -> read_listed(items...)::Int + first
    end

    $(join("""
    function call_$count(call)
        return Any[call($(join(1:count, ", ")))]
    end

    function run_$count(text::String)
        return string(length(call_$count(open_value(read_listed))))
    end

    function run_closure_$count(text::String)
        return string(length(call_$count(open_value(make_reader(1)))))
    end
    """ for count in 0:7))
    """

@testset "an error in a function with `...` that a value calls has all its callers" begin
    names = [(; count, name = "$start$count") for start in ("run_", "run_closure_") for count in 0:7]
    results = run_calls(compile_program(LISTED_PROGRAM), [name => "" for (; name) in names])
    for ((; count, name), result) in zip(names, results)
        place = count == 0 ? 2 : parse(Int, join(1:count)) + 2
        calls = first.(result.waiting.calls)
        @test occursin("the index $place is outside", result.text)
        @test first(calls) == "read_listed(Vararg{Any})"
        @test last(calls, 2) == ["call_$count(Any)", "$name(String)"]
    end
end

const REPORT_PROGRAM = """
    function get_value(values::Vector{Int}, place::Int)
        requires(place > 0)
        return values[place]
    end

    function sum_values(values::Vector{Int}, last::Int; first::Int = 1)
        sum = 0
        for place in first:last
            sum = sum + get_value(values, place)
        end
        return sum
    end

    function divide(x::Int, y::Int = div(100, x))
        return div(x, y)
    end

    function count_down(depth::Int)::Int
        if depth == 0
            error("the end")
        end
        return 0 - count_down(depth - 1)
    end

    function test_condition()
        return sum_values([1, 2], 2; first = 0) == 3
    end

    function test_default()
        return divide(0) == 0
    end

    function test_depth()
        return count_down(19) == 1
    end

    function test_forever()
        return count_down(0 - 1) == 1
    end

    function test_place()
        return sum_values([1, 2], 3) == 3
    end

    function get_calls(depth::Int)
        try
            count_down(depth)
        catch
            return catch_backtrace()
        end
        return nothing
    end

    function pass_calls(depth::Int)
        calls = Any[]
        push!(calls, get_calls(depth))
        return calls[1]
    end

    function test_calls()
        calls = pass_calls(1)
        return calls === nothing
    end

    function apply(f::Function, x::Int)
        return f(x)
    end

    function test_closure()
        values = [1, 2]
        value = apply(3) do place::Int
            get_value(values, place)
        end
        return value === 3
    end
    """

@testset "the answers have the method and the expression of each call that waited" begin
    show_list(calls...) = "\"calls\": [" * join(("{\"method\": \"$(first(call))\"" * (length(call) == 1 ? "}" : ", \"expression\": \"$(last(call))\"}") for call in calls), ", ") * "]"
    get_value, sum_values, count_down = "get_value(Vector{Int}, Int)", "sum_values(Vector{Int}, Int; first::Int)", ("count_down(Int)", "count_down(depth - 1)")
    of_condition = show_list((get_value, "requires(place > 0)"), (sum_values, "get_value(values, place)"), ("test_condition()", "sum_values([1, 2], 2; first = 0)"))
    of_default = show_list(("default divide(Int)",), ("test_default()", "divide(0)"))
    of_depth = show_list(("count_down(Int)", "error(\\\"the end\\\")"), fill(count_down, 18)..., ("test_depth()", "count_down(19)"))
    of_forever = show_list(fill(count_down, 19)..., ("test_forever()", "count_down(0 - 1)"))
    of_place = show_list((get_value, "values[place]"), (sum_values, "get_value(values, place)"), ("test_place()", "sum_values([1, 2], 3)"))
    of_closure = show_list((get_value, "values[place]"), ("closure 1 of test_closure()(Int)", "get_value(values, place)"), ("apply(Function, Int)", "f(x)"),
                           ("test_closure()", "apply(3) do place::Int …"))
    # The two servers give the same lists. After the 15 calls and the 5 calls of a long list comes the count of the others.
    function check_answers(send)
        answer = send("test", "main")
        @test contains(answer, "of `get_value(Vector{Int}, Int)`\", $of_condition, \"used\": ")
        @test contains(answer, "\"exception\": \"DivideError\", \"reason\": \"a division by zero, or the smallest number divided by -1\", $of_default, \"used\": ")
        @test contains(answer, "\"reason\": \"the end\", $of_depth, \"more_calls\": 1, \"used\": ")
        @test contains(answer, "\"outcome\": \"stack_full\", \"signal\": 0, $of_forever, \"more_calls\": ")
        @test contains(answer, "\"reason\": \"the index 3 is outside, the number of elements is 2\", $of_place, \"used\": ")
        @test contains(answer, "\"reason\": \"the index 3 is outside, the number of elements is 2\", $of_closure, \"used\": ")
        @test contains(send("explain", "main", "test_place()"), "\"reason\": \"the index 3 is outside, the number of elements is 2\", $of_place, \"passed_in\": null, ")
        @test contains(send("explain", "main", "test_calls()"), "{\"call\": \"pass_calls(1)\", \"result\": \"Base.Backtrace()\"}")
    end
    with_server() do server
        send(arguments...; input = "") = ask_server(server, arguments...; input).text
        @test startswith(send("set", "main"; input = REPORT_PROGRAM), "{\"program\": 2, ")
        check_answers(send)
    end
    mktempdir() do folder
        with_new_server(folder) do send_request
            send(arguments...; input = "") = last(send_request(arguments...; input))
            send("set", "main"; input = REPORT_PROGRAM)
            check_answers(send)
            # The code of a request has no place in the list.
            send("start", "main", "work")
            answer = send("evaluate", "work", "values = [1, 2]\nsum_values(values, 3)")
            @test contains(answer, "$(show_list((get_value, "values[place]"), (sum_values, "get_value(values, place)"))), \"changed\": ")
            @test contains(send("evaluate", "work", "count_down(30)"), "\"reason\": \"the end\", \"calls\": [{") && !contains(send("evaluate", "work", "[1][2]"), "\"calls\"")
            # A closure of a request has no expression, because its text is in no method.
            @test contains(send("evaluate", "work", "apply((place::Int) -> get_value([1], place), 2)"),
                           "$(show_list((get_value, "values[place]"), ("closure 1 of a request(Int)",), ("apply(Function, Int)", "f(x)"))), \"changed\": ")
            # The value of `catch_backtrace()` shows no part of itself. The answer has its calls.
            answer = send("evaluate", "work", "calls = pass_calls(1)\ncalls")
            of_value = show_list(("count_down(Int)", "error(\\\"the end\\\")"), count_down, ("get_calls(Int)", "count_down(depth)"), ("pass_calls(Int)", "get_calls(depth)"))
            @test contains(answer, "\"value\": \"Base.Backtrace()\", \"type\": \"Any\", $of_value, \"changed\": ")
            @test contains(send("evaluate", "work", "get_calls(40)"), ", \"more_calls\": 22, \"changed\": ")
            @test contains(send("evaluate", "work", "kept = Any[]\npush!(kept, calls)\nkept"), "\"value\": \"Any[Base.Backtrace()]\", \"type\": \"Vector{Any}\", \"changed\": ")
            # After an update, a call has the expression of the new program, also in a function that the update did not change.
            send("set", "main"; input = replace(REPORT_PROGRAM, "sum = sum + get_value(values, place)" => "sum = get_value(values, 0 + place) + sum"))
            @test contains(send("update", "work"), "\"changed\": [\"sum_values(Vector{Int}, Int)\"]")
            answer = send("evaluate", "work", "sum_values([1, 2], 3)")
            @test contains(answer, show_list((get_value, "values[place]"), (sum_values, "get_value(values, 0 + place)")))
        end
    end
end
