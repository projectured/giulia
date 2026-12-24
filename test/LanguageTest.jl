# Compares each part of the language with stock Julia, also where a run ends with an error.

load_helpers("CallDepths", "KeptObjects", "LanguageComparison", "LanguageRun", "LanguageText", "NumberComparison")

# The functions of the exceptions, which get each text that `throw_for_text` knows.
const EXCEPTION_FUNCTIONS = ["run_catch", "run_changed_in_try", "run_finally", "run_finally_return", "run_finally_loop", "run_rethrow",
                             "run_throw_in_finally", "run_without_catch", "run_rethrow_after_throw", "run_throw_again", "run_made_error", "run_deep_catch",
                             "run_catch_argument", "run_catch_scopes", "run_without_dead_code"]

# The faults that `cause_fault` knows. The print of the exceptions of the second list differs from Julia, because a field of them is not in the
# language yet.
const FAULTS = ["text", "chär", "character", "divide", "rem", "smallest", "sqrt", "root", "power", "empty", "queue", "zero", "point", "bytes",
                "field", "open field", "other field", "new field", "union field", "new union field", "missing", "library", "null", "count", "error", "none", "requires", "provides", "arguments", "name", "wheel", "bolt", "nothing", "small", "last"]
const FAULTS_WITH_MISSING_FIELD = ["index", "write", "Int8", "UInt8", "UInt64", "UInt32", "Int32", "wide", "half", "single", "round", "minus", "method", "two"]
const MADE_EXCEPTIONS = ["string index", "divide", "stack", "domain", "argument", "keyword", "field", "error"]

# The functions that get an argument, with the arguments. Each other one gets an empty text.
const LANGUAGE_ARGUMENTS = Dict(
    "fail_index" => ["1", "3", "4", "0", "-1", "9223372036854775807"],
    "fail_new_element" => ["1", "2", "3", "0"],
    "fail_byte" => ["1", "3", "4", "0", "-1"],
    "fail_empty_array" => ["0", "1", "2"],
    "fail_empty_queue" => ["0", "1", "2"],
    "fail_error" => ["", "a reason", "héllo\n"],
    "run_text_of_values" => ["", "héllo", "\xff \$"],
    "fail_in_order" => string.(1:9),
    "fail_open_call" => ["0", "1", "2"],
    "fail_type_method" => ["0", "1"],
    "fail_inner_method" => ["0", "1"],
    "fail_hasmethod" => ["0", "1"],
    (name => string.(1:6) for name in ["fail_open_keyword", "fail_selected_keyword", "fail_missing_keyword", "fail_unknown_keyword", "fail_union_keyword",
                                       "fail_invoke", "fail_selecting_invoke"])...,
    "fail_own_index" => ["1", "2", "3"],
    "run_open_argument" => ["", "héllo"],
    (name => ["", "error", "custom", "number"] for name in EXCEPTION_FUNCTIONS)...,
    (name => [FAULTS; FAULTS_WITH_MISSING_FIELD] for name in ["run_fault", "run_kept_calls", "fail_fault", "fail_fault_again"])...,
    "fail_caught" => FAULTS,
    (name => MADE_EXCEPTIONS for name in ["run_made_exception", "fail_made_exception"])...)

"The calls of the functions of the language program that get a text."
function make_language_calls()
    names = [String(m.captures[1]) for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, LANGUAGE_PROGRAM)]
    return [name => argument for name in names for argument in get(LANGUAGE_ARGUMENTS, name, [""])]
end

"The compiled language program, for the checks that only run it."
const get_language_program = OncePerProcess(() -> compile_program(LANGUAGE_PROGRAM))

@testset "the language" begin
    calls = make_language_calls()
    for program in (get_language_program(), compile_program(LANGUAGE_PROGRAM; copy_limit = 0), compile_program(LANGUAGE_PROGRAM; is_direct = true))
        @test find_differences(program, LANGUAGE_PROGRAM, calls) == []
    end
end

# Three fields of the exceptions of Julia hold a tuple or a function. The print shows what they hold here: the index, the number and the reason.
@testset "two kinds of numbers give the bits, the type and the exception of stock Julia" begin
    @test compare_random_numbers(MersenneTwister(1), 40, 300).different == 0
end

@testset "the print of an exception with a field that is not in the language" begin
    prints = Dict(
        "index" => "BoundsError([5, 2, 3], 6)", "write" => "BoundsError([5, 2, 3], 0)", "Int8" => "InexactError(:trunc, 304)",
        "UInt64" => "InexactError(:convert, -1)", "Int32" => "InexactError(:convert, 4294967045)", "half" => "InexactError(:Int64, 4.5)",
        "single" => "InexactError(:UInt8, 6.5f0)", "method" => "MethodError(\"no method fits the call join_parts(Part, Part) with the types of its values\")")
    calls = ["fail_caught" => fault for fault in keys(prints)]
    results = run_calls(get_language_program(), calls)
    @test [fault => result.text for ((_, fault), result) in zip(calls, results) if result.text != "Caught($(prints[fault]))"] == []
end

@testset "a search for free memory at each new value keeps the exception that a `catch` takes" begin
    program = get_language_program()
    calls = [name => fault for name in ("run_fault", "run_kept_calls", "fail_caught") for fault in [FAULTS; FAULTS_WITH_MISSING_FIELD]]
    get_ends(results) = [(result.outcome, result.text) for result in results]
    each_value = withenv(() -> run_calls(program, calls), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")
    @test get_ends(each_value) == get_ends(run_calls(program, calls))
end

# For each type whose values have a text, how 64 random bits give a value. The bits of a smaller number come after a shift, so its text has each size. A character is the first one
# of a text with random bytes, so it can be no UTF-8.
const VALUES_OF_BITS = Dict(
    "Int" => "reinterpret(Int, bits >>> shift)", "UInt64" => "bits >>> shift", "Int32" => "reinterpret(Int32, UInt32(bits >>> 32) >>> (shift & 31))", "UInt32" => "UInt32(bits >>> 32) >>> (shift & 31)",
    "Int16" => "reinterpret(Int16, UInt16(bits >>> 48))", "UInt16" => "UInt16(bits >>> 48)", "Int8" => "reinterpret(Int8, UInt8(bits >>> 56))", "UInt8" => "UInt8(bits >>> 56)",
    "Float64" => "reinterpret(Float64, bits)", "Float64 with few digits" => "Float64(reinterpret(Int, bits >>> 1) >>> shift) / 10.0 ^ (shift & 7)",
    "Float32" => "reinterpret(Float32, UInt32(bits >>> 32))", "Float32 with few digits" => "Float32(shift) / 8.0f0", "Bool" => "bits >>> 63 == UInt64(1)",
    "Char" => "make_bytes(bits, shift, UInt8(0))[1]", "Symbol" => "Symbol(make_bytes(bits, shift, UInt8(1)))", "String" => "make_bytes(bits, shift, UInt8(0))", "Nothing" => "nothing")

@testset "the text of 10,000 random values of each type is that of stock Julia" begin
    types = sort!(collect(keys(VALUES_OF_BITS)))
    program = TEXT_FUNCTIONS * """
        # One to eight bytes, with `added` for a type that takes no byte 0.
        function make_bytes(bits::UInt64, shift::Int, added::UInt8)
            bytes = UInt8[]
            for index in 0:(shift & 7)
                push!(bytes, UInt8((bits >>> (8 * index)) & UInt64(255)) | added)
            end
            return String(copy(bytes))
        end
        """ * join("""
        function run_$index(text::String)
            bits = UInt64(88172645463325252)
            bytes = UInt8[]
            for index in 1:10000
                bits = xor(bits, bits << 13)
                bits = xor(bits, bits >>> 7)
                bits = xor(bits, bits << 17)
                shift = Int((bits >>> 20) & UInt64(63))
                value = $(VALUES_OF_BITS[type])
                append_text!(bytes, "\$value\n")
            end
            return make_text(bytes)
        end
        """ for (index, type) in enumerate(types))
    program_module = define_in_julia(program)
    for (type, result) in zip(types, run_calls(compile_program(program), ["run_$index" => "" for index in eachindex(types)]))
        _, expected, _ = run_in_julia(program_module, "run_$(findfirst(==(type), types))", "")
        @test (type, result.outcome, count(==(UInt8('\n')), codeunits(result.text)) >= 10000) == (type, Giulia.passed, true)
        # Only the first lines with a difference, because each text has up to 250 KB.
        @test (type, first([pair for pair in zip(split(result.text, '\n'), split(expected, '\n')) if !isequal(pair...)], 3)) == (type, [])
        @test result.text == expected
    end
end

# The comparison above has these results of stock Julia. With a search at each new value or at each check of the code, each reference becomes empty at
# another place, and each value moves many times.
@testset "a search at each place gives the weak references of stock Julia" begin
    program = get_language_program()
    calls = [name => "" for (name, _) in make_language_calls() if startswith(name, "run_weak_")]
    @test length(calls) == 6
    expected = [result.text for result in run_calls(program, calls)]
    each_value = withenv(() -> run_calls(program, calls), "GIULIA_SEARCH_EACH" => "1")
    each_check = withenv(() -> run_calls(program, calls), "GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")
    few_moves = withenv(() -> run_calls(program, calls), "GIULIA_SEARCH_EACH" => "7", "GIULIA_MOVE_ALL" => nothing)
    @test all(results -> [result.text for result in results] == expected, (each_value, each_check, few_moves))
end

# The declaration keeps `references`. In the tests, a search starts after each 100 values, so the references become empty while `sum_values` runs.
@testset "a search makes a weak reference empty in a method that declares `reads_only`" begin
    text = TEXT_FUNCTIONS * """
        mutable struct Knot
            number::Int
        end
        @noinline function make_reference(number::Int)
            return WeakRef(Knot(number))
        end
        @noinline function count_empty(references::Vector{WeakRef})
            count = 0
            for reference in references
                if reference.value === nothing
                    count = count + 1
                end
            end
            return count
        end
        @noinline function sum_values(references::Vector{WeakRef})
            declares(reads_only)
            sum = 0
            for index in 1:1000
                sum = sum + Knot(index).number
            end
            return sum
        end
        function run_reads(text::String)
            references = [make_reference(1), make_reference(2)]
            sum = sum_values(references)
            GC.gc()
            return make_number_text(sum + count_empty(references))
        end
        function run_empty(text::String)
            references = [make_reference(1), make_reference(2)]
            sum_values(references)
            return make_number_text(count_empty(references))
        end
        # A declared argument also reaches the values behind its weak references, so this method can change `kept`.
        function change!(references::Vector{WeakRef}, kept::Knot)
            declares(writes, references, WeakRef.value)
            knot = references[1].value
            if knot isa Knot
                knot.number = 5
            end
            references[1].value = nothing
            return kept.number
        end
        function run_writes(text::String)
            knot = Knot(1)
            return make_number_text(change!([WeakRef(knot)], knot))
        end
        """
    @test find_differences(text, ["run_reads" => "", "run_writes" => ""]) == []
    # The method ends without a fault although its search made both references empty.
    (result,) = run_calls(compile_program(text), ["run_empty" => ""])
    @test (result.outcome, result.text) == (Giulia.passed, "2")
end

# Stock Julia warns that a full stack can damage its own state, so these programs run only here. Each way calls another function of the run process
# in each call, near the end of the stack too.
const WAYS_TO_FULL_STACK = Dict(
    "code" => "depth",
    "array" => "length([depth])",
    "text" => "ncodeunits(String(copy(way.bytes)))",
    "join" => "ncodeunits(\"\$depth \$(way.size) \$(way.name)\")",
    "push" => "push_number(way.numbers, depth)",
    "power" => "way.count^rem(depth, 60)",
    "float" => "round(Int, way.size^rem(depth, 60))",
    "select" => "measure(way.value)",
    "field" => "ncodeunits(way.value.text)",
    "open_field" => "count_true(is_same(way.value.text, way.page.text))",
    "new_field" => "write_page!(way.page, depth)",
    "question" => "count_true(can_measure(way.value))",
    "symbol" => "count_true(Symbol(way.name) === :name)",
    "number" => "count_true(objectid(way.numbers) != UInt64(0))",
    "same" => "count_true(way.value === way.other)",
    "exception" => "count_true(is_caught(way))",
    "search" => "search_at_times(depth)",
    "library" => "ccall((:strlen, LIBC), Int, (Ptr{UInt8},), way.name)")

const FULL_STACK_PROGRAM = """
    const LIBC = "libc.so.6"
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Disk <: Shape
        name::String
        text::String
    end
    mutable struct Page
        depth::Int
        text::String
    end
    struct Link
        value::Any
    end
    struct Way
        bytes::Vector{UInt8}
        numbers::Vector{Int}
        count::Int
        size::Float64
        name::String
        value::Any
        other::Any
        page::Any
    end

    function make_way()
        return Way([UInt8(65), UInt8(66)], Int[], 1, 1.0, "name", Disk("a disk", "a text"), Disk("a disk", "a text"), Page(1, "a text"))
    end

    function write_page!(page::Any, depth::Int)
        page.depth = depth
        return 1
    end

    function measure(box::Box)
        return box.size
    end

    function measure(disk::Disk)
        return ncodeunits(disk.name)
    end

    function can_measure(value::Any)
        return hasmethod(measure, Tuple{typeof(value)})
    end

    function is_caught(way::Way)
        try
            return way.bytes[3] == UInt8(1)
        catch exception
            return exception isa BoundsError
        end
    end

    function is_full_stack(exception::Any)
        return exception isa StackOverflowError
    end

    function is_same(value::Any, other::Any)
        return value === other
    end

    function judge(is_good::Bool)
        if is_good
            return "good"
        end
        return "wrong"
    end

    function count_true(is_true::Bool)
        if is_true
            return 1
        end
        return 0
    end

    function push_number(numbers::Vector{Int}, number::Int)
        push!(numbers, number)
        return 1
    end

    function search_at_times(depth::Int)
        rem(depth, 10000) == 0 && GC.gc()
        return 1
    end

    function make_chain(count::Int)
        chain = Link(nothing)
        for index in 1:count
            chain = Link(chain)
        end
        return chain
    end

    # `===` and `objectid` of a value go through the values in it, one call for each.
    function run_deep_same(text::String)
        chain = make_chain(200000)
        other = make_chain(200000)
        try
            return judge(is_same(chain, other) && false)
        catch exception
            return judge(is_full_stack(exception))
        end
    end

    function run_deep_number(text::String)
        chain = make_chain(200000)
        try
            return judge(objectid(chain) == UInt64(0))
        catch exception
            return judge(is_full_stack(exception))
        end
    end

    # The `catch` of the last call gets the exception first. The first `push!` asks the run for a block, and the run has no stack for that at the
    # last call, so a call before it gets the next exception. The second `push!` has room in the block, so the last call can do it.
    function find_depth(numbers::Vector{Int}, depth::Int)::Int
        try
            return find_depth(numbers, depth + 1)
        catch exception
            push!(numbers, depth)
            return depth
        end
    end

    function run_last_catch(text::String)
        numbers = Int[]
        first = find_depth(numbers, 1)
        second = find_depth(numbers, 1)
        return judge(first > 10000 && second >= first && length(numbers) == 2)
    end

    # The last calls can have too little stack for their `finally`, as in Julia.
    function count_calls(counts::Vector{Int})::Int
        counts[1] = counts[1] + 1
        try
            return 1 - count_calls(counts)
        finally
            counts[2] = counts[2] + 1
        end
    end

    function run_each_finally(text::String)
        counts = [0, 0]
        try
            count_calls(counts)
        catch exception
            missed = counts[1] - counts[2]
            return judge(is_full_stack(exception) && counts[1] > 10000 && missed >= 0 && missed < 10)
        end
        return "no fault"
    end

    function run_finally(text::String)
        steps = 0
        try
            try
                dig_code(make_way(), 1)
            finally
                steps = steps + 1
            end
        catch exception
            return judge(is_full_stack(exception) && steps == 1)
        end
        return "no fault"
    end

    function fail_code(text::String)
        return judge(dig_code(make_way(), 1) == 0)
    end

    function fail_code_again(text::String)
        try
            dig_code(make_way(), 1)
        catch
            rethrow()
        end
        return "no fault"
    end

    # A full stack in a function of another library: the parser of regular expressions calls itself for each parenthesis.
    function fail_library(text::String)
        pattern = UInt8[]
        for index in 1:100000
            push!(pattern, UInt8(40))
        end
        memory = fill_zeros(64)
        try
            return judge(ccall((:regcomp, LIBC), Int32, (Ptr{UInt8}, Ptr{UInt8}, Int32), memory, String(copy(pattern)), Int32(1)) == Int32(0))
        catch exception
            return judge(is_full_stack(exception))
        end
    end

    function fill_zeros(count::Int)
        bytes = UInt8[]
        for index in 1:count
            push!(bytes, UInt8(0))
        end
        return bytes
    end
    """ * join("""

    function dig_$name(way::Way, depth::Int)::Int
        return $step - dig_$name(way, depth + 1)
    end

    function run_$name(text::String)
        way = make_way()
        count = 0
        for index in 1:3
            try
                dig_$name(way, 1)
            catch exception
                count = count + count_true(is_full_stack(exception))
            end
        end
        return judge(count == 3 && is_caught(way))
    end
    """ for (name, step) in sort!(collect(WAYS_TO_FULL_STACK)))

@testset "a full stack is an exception on each way to it, and the program goes on" begin
    names = [["run_$name" for name in sort!(collect(keys(WAYS_TO_FULL_STACK)))]; "run_deep_same"; "run_deep_number"; "run_last_catch"; "run_each_finally"; "run_finally"]
    program = compile_program(FULL_STACK_PROGRAM)
    # A search reads the whole stack, so a deep stack with a search after each 100 values reaches the time limit. `run_search` starts some searches itself.
    results = withenv(() -> run_calls(program, [name => "" for name in names]), "GIULIA_SEARCH_EACH" => "1000000")
    @test [(name, result.outcome, result.text) for (name, result) in zip(names, results) if result.text != "good"] == []
    # The code of another library can hold what a jump would lose, so its full stack ends the run.
    for name in ("fail_code", "fail_code_again", "fail_library")
        result = only(run_calls(program, [name => ""]))
        @test (name, result.outcome, result.text, result.exception) == (name, Giulia.stack_full, "the stack is full", "StackOverflowError")
    end
end

# Each dig fills the stack with calls whose measures are smaller than the first one of the next dig. The word of a declaration also has its old value again.
const MEASURES_IN_FULL_STACK = """
    mutable struct Part
        size::Int
    end
    function dig(limit::Int, depth::Int)::Int
        declares(ends, measure = limit - depth)
        return 1 - dig(limit, depth + 1)
    end
    function dig_same(depth::Int)::Int
        declares(same_result)
        return 1 - dig_same(depth + 1)
    end
    function run_digs(text::String)
        count = 0
        for index in 1:3
            try
                dig(index * 1000000000, 1)
            catch exception
                exception isa StackOverflowError && (count = count + 1)
            end
            try
                dig_same(1)
            catch exception
                exception isa StackOverflowError && (count = count + 1)
            end
        end
        if count == 6 && objectid(Part(1)) != UInt64(0)
            return "good"
        end
        return "wrong"
    end
    """

@testset "a full stack ends the calls that it leaves, also for the measures and the declarations of their methods" begin
    result = only(run_calls(compile_program(MEASURES_IN_FULL_STACK; safety_level = 2), ["run_digs" => ""]))
    @test (result.outcome, result.text) == (Giulia.passed, "good")
end

# The code after the `setjmp` of a `try` runs two times: before the body, and after a throw. LLVM must know this. Else the code for the body can use the place
# of a value that the code after the throw reads, such as the array that the exception of `is_caught` gets.
const VALUE_AFTER_THROWS = """
    struct Way
        bytes::Vector{UInt8}
        numbers::Vector{Int}
        count::Int
    end
    function is_caught(way::Way)
        try
            return way.bytes[3] == UInt8(1)
        catch exception
            return exception isa BoundsError
        end
    end
    function dig(way::Way, depth::Int)::Int
        depth == 5 && error("the end")
        return depth - dig(way, depth + 1)
    end
    function run_throws(text::String)
        way = Way([UInt8(65), UInt8(66)], Int[], 1)
        count = 0
        for index in 1:3
            try
                dig(way, 1)
            catch exception
                count = count + 1
            end
        end
        if count == 3 && is_caught(way)
            return "good"
        end
        return "wrong"
    end
    """

@testset "the values of a function are the same after each throw" begin
    result = only(run_calls(compile_program(VALUE_AFTER_THROWS), ["run_throws" => ""]))
    @test (result.outcome, result.text) == (Giulia.passed, "good")
end

# Stock Julia gives `false` for two methods without a winner. The rule of the language finds no winner for some pairs where Julia finds one, so
# the run stops with the message of a call.
@testset "a hasmethod that the run process answers stops for two methods without a winner" begin
    program = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        function combine(first::Shape, second::Box)
            return 1
        end
        function combine(first::Box, second::Shape)
            return 2
        end
        function run_question(text::String)
            shapes = Shape[]
            push!(shapes, Box(1))
            for shape in shapes
                if hasmethod(combine, Tuple{typeof(shape), typeof(shape)})
                    return "yes"
                end
            end
            return "no"
        end
        """
    result = only(run_calls(compile_program(program), ["run_question" => ""]))
    @test result.outcome == Giulia.stopped
    @test result.text == "the call combine(Shape, Shape) fits combine(Box, Shape) and combine(Shape, Box) with the types of its values, " *
                         "and none of them accepts fewer types"
end

# A value of the type `Ball` fits all three methods. `measure(Any)` loses to both unions, and the two unions have no winner, so the text names them,
# whatever the order of the methods in the block.
@testset "a selection that stops names two methods without a winner, and no method that one of them beats" begin
    program = """
        struct Box
            size::Int
        end
        struct Ball
            size::Int
        end
        struct Cube
            size::Int
        end
        function measure(shape)
            return 0
        end
        function measure(shape::Union{Box, Ball})
            return 1
        end
        function measure(shape::Union{Ball, Cube})
            return 2
        end
        function run_measure(text::String)
            shapes = Any[]
            push!(shapes, Ball(1))
            if measure(shapes[1]) == 1
                return "one"
            end
            return "other"
        end
        """
    result = only(run_calls(compile_program(program), ["run_measure" => ""]))
    @test result.outcome == Giulia.stopped
    @test result.text == "the call measure(Any) fits measure(Union{Ball,Box}) and measure(Union{Ball,Cube}) with the types of its values, " *
                         "and none of them accepts fewer types"
end

# Each function has another form of the call with a value of an open type: one method for all values, a type without a method, two places, a union, a default
# method, an abstract type at a place, two methods without a winner, results of more than one type, methods that never come back, no result, a keyword,
# and an `invoke` with a written type.
const DIRECT_PROGRAM = """
    abstract type Shape end
    abstract type Round <: Shape end
    struct Circle <: Round
        radius::Int
    end
    struct Oval <: Round
        width::Int
        height::Int
    end
    struct Square <: Shape
        side::Float64
    end
    struct Dot <: Shape
    end
    mutable struct Counter <: Shape
        count::Int
    end

    function count_all(shape::Shape)
        return 1
    end

    function measure(shape::Circle)
        return shape.radius
    end
    function measure(shape::Oval)
        return shape.width * shape.height
    end
    function measure(shape::Counter)
        return shape.count
    end

    function meet(first::Shape, second::Shape)
        return 1
    end
    function meet(first::Circle, second::Circle)
        return first.radius * second.radius
    end
    function meet(first::Square, second::Shape)
        return 2
    end
    function meet(first::Square, second::Dot)
        return 3
    end

    function group(shape::Union{Circle,Dot})
        return 1
    end
    function group(shape::Union{Square,Oval})
        return 2
    end
    function group(shape)
        return 3
    end

    function bend(shape::Round)
        return 1
    end
    function bend(shape::Circle)
        return 2
    end
    function bend(shape::Shape)
        return 3
    end

    function join(first::Circle, second::Shape)
        return 1
    end
    function join(first::Shape, second::Circle)
        return 2
    end
    function join(first::Dot, second::Dot)
        return 3
    end

    function change(shape::Circle)
        return shape.radius
    end
    function change(shape::Square)
        return shape
    end
    function change(shape::Dot)
        return nothing
    end
    function change(shape::Oval)
        return shape.width < shape.height
    end

    function check(shape::Circle)
        return shape.radius
    end
    function check(shape::Dot)
        error("a dot")
    end
    function check(shape::Shape)
        error("no circle")
    end

    function raise!(shape::Counter)
        shape.count = shape.count + 1
        return
    end
    function raise!(shape::Shape)
        return
    end

    function scale(shape::Circle; times::Int = 2)
        return shape.radius * times
    end
    function scale(shape::Shape; times::Int = 4)
        return times
    end
    function scale(shape::Dot)
        return 0
    end

    function get_shape(text::String, place::Int)::Shape
        shapes = Shape[]
        push!(shapes, Circle(3))
        push!(shapes, Oval(4, 5))
        push!(shapes, Square(2.5))
        push!(shapes, Dot())
        push!(shapes, Counter(7))
        return shapes[Int(codeunit(text, place)) - 48]
    end

    function run_count_all(text::String)
        return make_number_text(count_all(get_shape(text, 1)))
    end

    function run_measure(text::String)
        return make_number_text(measure(get_shape(text, 1)))
    end

    function run_group(text::String)
        return make_number_text(group(get_shape(text, 1)))
    end

    function run_bend(text::String)
        return make_number_text(bend(get_shape(text, 1)))
    end

    function run_check(text::String)
        return make_number_text(check(get_shape(text, 1)))
    end

    function run_meet(text::String)
        return make_number_text(meet(get_shape(text, 1), get_shape(text, 2)))
    end

    function run_join(text::String)
        return make_number_text(join(get_shape(text, 1), get_shape(text, 2)))
    end

    function run_change(text::String)
        value = change(get_shape(text, 1))
        if value isa Int
            return make_number_text(value)
        elseif value isa Bool
            return "a Bool"
        elseif value === nothing
            return "nothing"
        end
        return "a square"
    end

    function run_raise(text::String)
        shape = get_shape(text, 1)
        raise!(shape)
        if shape isa Counter
            return make_number_text(shape.count)
        end
        return "no counter"
    end

    function run_scale(text::String)
        shape = get_shape(text, 1)
        return combine_texts([make_number_text(scale(shape)), " ", make_number_text(scale(shape; times = 5))])
    end

    function run_written(text::String)
        first = get_shape(text, 1)
        return make_number_text(invoke(meet, Tuple{typeof(first), Shape}, first, get_shape(text, 2)))
    end
    """

@testset "direct code gives the results of stock Julia for each form of a call with a value of an open type" begin
    calls = ["run_$name" => "$place" for name in ("count_all", "measure", "group", "bend", "check", "change", "raise", "scale") for place in 1:5]
    append!(calls, ["run_$name" => "$first$second" for name in ("meet", "join", "written") for first in 1:5 for second in 1:5])
    for (copy_limit, is_direct) in ((Compiler.COPY_LIMIT, false), (0, true), (Compiler.COPY_LIMIT, true))
        @test find_differences(TEXT_FUNCTIONS * DIRECT_PROGRAM, calls; copy_limit, is_direct) == []
    end
end

# The lists of types that direct code tests, and the method for the values that they leave. With "", the run process selects the method for them.
@testset "direct code tests a list of types only when one method surely wins for it" begin
    program = ask_about(TEXT_FUNCTIONS * DIRECT_PROGRAM)
    function describe_calls(slot)
        direct = Compiler.find_direct_calls(program, Compiler.get_number!(program.names, slot))
        get_text(number) = number == 0 ? "" : program.names.texts[number]
        return Dict(get_text(tested) => get_text(method) for (tested, method) in zip(direct.slots, direct.methods)), get_text(direct.last_method)
    end
    take_alone(slots...) = Dict(slot => slot for slot in slots)
    @test describe_calls("count_all(Shape)") == (Dict(), "count_all(Shape)")
    @test describe_calls("measure(Shape)") == (take_alone("measure(Circle)", "measure(Oval)", "measure(Counter)"), "")
    @test describe_calls("meet(Shape, Shape)") == (Dict("meet(Circle, Circle)" => "meet(Circle, Circle)", "meet(Square, Dot)" => "meet(Square, Dot)"), "")
    @test describe_calls("bend(Shape)") == (take_alone("bend(Circle)"), "")
    @test describe_calls("join(Shape, Shape)") == (take_alone("join(Dot, Dot)"), "")
    @test describe_calls("raise!(Shape)") == (take_alone("raise!(Counter)"), "raise!(Shape)")
    @test describe_calls("scale(Shape; times::Int)") == (take_alone("scale(Circle; times::Int)"), "scale(Shape; times::Int)")
    @test describe_calls("meet(Shape, ::Shape)") == (Dict("meet(Square, ::Shape)" => "meet(Square, Shape)"), "meet(Shape, Shape)")
    tested, last_method = describe_calls("group(Shape)")
    @test sort!(collect(keys(tested))) == ["group(Circle)", "group(Dot)", "group(Oval)", "group(Square)"]
    @test last_method == "group(Any)"
    @test all(tested["group($type)"] == tested["group($other)"] for (type, other) in (("Circle", "Dot"), ("Oval", "Square")))
end

@testset "a broken condition ends the run, as in stock Julia" begin
    text = """
    function get_share(part::Int, whole::Int)
        requires(0 <= part && part <= whole)
        provides(share -> 0 <= share && share <= 100)
        return div(part * 100, whole)
    end

    function get_wrong_share(part::Int, whole::Int)
        requires(whole > 0)
        provides(share -> 0 <= share && share <= 100)
        if part > 40
            return 500
        end
        return div(part * 100, whole)
    end

    function show_share(share::Int)
        if share == 50
            return "half"
        end
        return "not half"
    end

    function share_of(part::Int, whole::Int)
        return show_share(get_share(part, whole))
    end

    function wrong_share_of(part::Int, whole::Int)
        return show_share(get_wrong_share(part, whole))
    end

    function run_good(text::String)
        return share_of(30, 60)
    end

    function run_broken_requires(text::String)
        return share_of(500, 100)
    end

    function run_division(text::String)
        return share_of(5, 0)
    end

    function run_broken_provides(text::String)
        return wrong_share_of(50, 100)
    end

    function run_good_provides(text::String)
        return wrong_share_of(20, 100)
    end

    # The second `requires` runs only after the first one holds.
    function get_second(values::Vector{Int}, place::Int)
        requires(place >= 1)
        requires(values[place] > 0)
        return values[place]
    end

    function run_first_requires(text::String)
        return show_share(get_second([50], 0))
    end

    function run_second_requires(text::String)
        return show_share(get_second([-1], 1))
    end

    # A fault in a condition ends the run.
    function run_fault_in_requires(text::String)
        return show_share(get_second([50], 2))
    end

    # A `provides` reads each argument as it is at the `return`.
    function count_up(count::Int)
        provides(result -> result == count)
        count = count + 1
        return count
    end

    function run_changed_argument(text::String)
        if count_up(49) == 50
            return "half"
        end
        return "not half"
    end

    # A function that gives no value checks its `provides` at its end.
    function add_half!(values::Vector{Int}, count::Int)
        provides(length(values) <= 2)
        for index in 1:count
            push!(values, 50)
        end
    end

    function run_end_of_function(text::String)
        values = Int[]
        add_half!(values, ncodeunits(text))
        return show_share(values[1])
    end

    # A `provides` with a text as its result.
    function get_name(count::Int)
        provides(name -> ncodeunits(name) < 3)
        if count > 2
            return "abc"
        end
        return "ab"
    end

    function run_text_result(text::String)
        return get_name(ncodeunits(text))
    end
    """
    calls = [["run_good", "run_broken_requires", "run_division", "run_broken_provides", "run_good_provides", "run_first_requires",
              "run_second_requires", "run_fault_in_requires", "run_changed_argument"] .=> "";
             ["run_end_of_function" => "ab", "run_end_of_function" => "abc", "run_text_result" => "ab", "run_text_result" => "abc"]]
    # A copy of a small function brings its checks.
    for copy_limit in (100, 0)
        @test find_differences(text, calls; copy_limit) == []
    end
end

@testset "stock Julia runs a program without the conditions of its structs" begin
    text = "mutable struct List\n    items::Vector{Int}\n    count::Int\nend\n\nmaintains(List, list -> 0 <= list.count && list.count <= length(list.items))\n\n" *
           "function run_count(text::String)\n    list = List([1, 2, 3], ncodeunits(text))\n    if list.count == 2\n        return \"two\"\n    end\n    return text\nend\n"
    @test find_differences(text, ["run_count" => "ab", "run_count" => ""]) == []
end

@testset "stock Julia runs a program without its restrictions" begin
    text = "const Algorithm = restrictions(no_outside_effect, ends)\n\nconst LIMIT = 8\n\nkeeps(run_half, Algorithm)\n\nfunction run_half(text::String)\n    requires(LIMIT > 0)\n" *
           "    keeps(Algorithm, reads_only)\n    if div(LIMIT, ncodeunits(text)) == 4\n        return \"half\"\n    end\n    return text\nend\n"
    @test find_differences(text, ["run_half" => "ab", "run_half" => ""]) == []
end

@testset "stock Julia runs a method without its `declares`" begin
    text = "function get_half(whole::Int)\n    requires(whole >= 0)\n    declares(terminates, decreases = whole)\n    return div(whole, 2)\nend\n" *
           "function get_third(whole::Int)\n    declares(terminates)\n    return div(whole, 3)\nend"
    program_module = Module(:Program)
    foreach(expression -> Core.eval(program_module, add_condition_checks(expression)), Meta.parseall(text).args)
    @test invokelatest(program_module.get_half, 8) == 4 && invokelatest(program_module.get_third, 9) == 3
    @test_throws "the caller broke `whole >= 0` of `get_half(Int)`" invokelatest(program_module.get_half, -2)
end

@testset "a broken `provides` prints a struct value as stock Julia prints it" begin
    text = """
    struct Part
        size::Int
    end

    struct Share
        part::Part
        notes::Vector{String}
        other::Any
    end

    function make_share(size::Int)
        provides(share -> share.part.size < 3)
        return Share(Part(size), ["a", "b"], Part(1))
    end

    function run_share(text::String)
        share = make_share(ncodeunits(text))
        return "made"
    end
    """
    calls = ["run_share" => "ab", "run_share" => "abc"]
    results = run_calls(compile_program(text), calls)
    program_module = define_in_julia(text)
    # The language has no modules, so its print names no module.
    expected = [(outcome, replace(reason, "Main.Program." => ""), exception) for (outcome, reason, exception) in (run_in_julia(program_module, call...) for call in calls)]
    @test all(is_same.(expected, results))
    @test endswith(results[2].text, "with share = Share(Part(3), [\"a\", \"b\"], Part(1))")
end

@testset "a broken `provides` prints `nothing`, a struct without fields and a weak reference as stock Julia prints them" begin
    text = """
    struct Mark
    end

    function make_mark(count::Int)
        provides(mark -> count < 2)
        return Mark()
    end

    function make_nothing(count::Int)
        provides(result -> count < 2)
        return nothing
    end

    function make_reference(mark::Mark, count::Int)
        provides(reference -> count < 2)
        return [WeakRef(mark), WeakRef(nothing)]
    end

    function run_mark(text::String)
        mark = make_mark(ncodeunits(text))
        return "made"
    end

    function run_nothing(text::String)
        make_nothing(ncodeunits(text))
        return "made"
    end

    function run_reference(text::String)
        make_reference(Mark(), ncodeunits(text))
        return "made"
    end
    """
    calls = ["run_mark" => "abc", "run_nothing" => "abc", "run_reference" => "abc"]
    results = run_calls(compile_program(text), calls)
    program_module = define_in_julia(text)
    @test all(is_same.([run_in_julia(program_module, call...) for call in calls], results))
    @test endswith(results[1].text, "with mark = Mark()")
    @test endswith(results[2].text, "with result = nothing")
    @test endswith(results[3].text, "with reference = WeakRef[WeakRef(Mark()), WeakRef(nothing)]")
end

# The limits of each type of a number, as texts in the language.
const LIMIT_VALUES = Dict(
    "Int" => ["0", "1", "-1", "2", "-3", "7", "100", "9223372036854775807", "(-9223372036854775807 - 1)", "2147483648", "-2147483649", "255", "256"],
    "Int32" => "Int32(" .* ["0", "1", "-1", "2", "-3", "7", "100", "2147483647", "-2147483648", "255", "256"] .* ")",
    "UInt8" => "UInt8(" .* ["0", "1", "2", "3", "7", "100", "127", "128", "255"] .* ")",
    "UInt32" => "UInt32(" .* ["0", "1", "2", "3", "7", "100", "255", "256", "2147483648", "4294967295"] .* ")",
    "UInt64" => [("UInt64(" .* ["0", "1", "2", "3", "7", "100", "255", "256", "4294967296", "9223372036854775807"] .* ")"); "(UInt64(0) - UInt64(1))"; "(UInt64(1) << 63)"],
    "Int8" => "Int8(" .* ["0", "1", "-1", "2", "-3", "7", "100", "127", "-128"] .* ")",
    "Int16" => "Int16(" .* ["0", "1", "-1", "2", "-3", "7", "255", "256", "32767", "-32768"] .* ")",
    "UInt16" => "UInt16(" .* ["0", "1", "2", "3", "7", "255", "256", "32768", "65535"] .* ")")
const SHIFT_DISTANCES = [-9223372036854775807, -65, -64, -63, -33, -32, -31, -9, -8, -7, -1, 0, 1, 7, 8, 9, 31, 32, 33, 63, 64, 65, 9223372036854775807]
const OPERATORS_OF_NUMBERS = ["+", "-", "*", "<", "<=", ">", ">=", "==", "!=", "&", "|"]

"A program that gives the result of each operator for each two values of a type, and its calls. An operation that can fail is one call."
function make_number_program()
    parts, calls = String[], Pair{String,String}[]
    for (type, values) in LIMIT_VALUES
        push!(parts, "function get_$type()\nreturn [$(join(values, ", "))]\nend\n")
        operations = [[operator => "left $operator right" for operator in OPERATORS_OF_NUMBERS]; "xor" => "xor(left, right)"; "-" => "-left"]
        lines = ["append_text!(bytes, describe($text))\nappend_byte!(bytes, 32)\n" for (_, text) in operations]
        push!(parts, "function run_$type(text::String)\nbytes = UInt8[]\nfor left in get_$type()\nfor right in get_$type()\n$(join(lines))end\nend\nreturn make_text(bytes)\nend\n")
        push!(calls, "run_$type" => "")
        shifts = ["append_text!(bytes, describe(left $operator distance))\nappend_byte!(bytes, 32)\n" for operator in ("<<", ">>>")]
        push!(parts, "function shift_$type(text::String)\nbytes = UInt8[]\nfor left in get_$type()\nfor distance in [$(join(SHIFT_DISTANCES, ", "))]\n$(join(shifts))end\nend\nreturn make_text(bytes)\nend\n")
        push!(calls, "shift_$type" => "")
        for operation in ("div", "rem")
            push!(parts, "function $(operation)_$type(text::String)\nreturn describe($operation(get_$type()[Int(codeunit(text, 1))], get_$type()[Int(codeunit(text, 2))]))\nend\n")
            append!(calls, ["$(operation)_$type" => String(UInt8[left, right]) for left in eachindex(values) for right in eachindex(values)])
        end
        for other in keys(LIMIT_VALUES)
            push!(parts, "function convert_$(type)_$other(text::String)\nreturn describe($other(get_$type()[Int(codeunit(text, 1))]))\nend\n")
            append!(calls, ["convert_$(type)_$other" => String(UInt8[index]) for index in eachindex(values)])
        end
    end
    return DESCRIPTION_FUNCTIONS * join(parts), calls
end

@testset "numbers" begin
    program, calls = make_number_program()
    @test find_differences(program, calls) == []
end

# The floats of each type, as texts in the language: both zeros, whole numbers, the middles between two of them, the limits of the types of whole
# numbers, the largest and the smallest floats, and `Inf` and `NaN`.
const FLOAT_VALUES = Dict(
    "Float64" => ["0.0", "-0.0", "1.0", "-1.0", "0.5", "1.5", "2.5", "-2.5", "0.1", "3.0", "-7.0", "255.0", "256.0", "-128.0", "127.5", "65535.0",
                  "4.294967295e9", "9.223372036854775e18", "-9.223372036854775808e18", "1.8446744073709552e19", "4503599627370497.0", "1.0e300",
                  "1.0e-300", "5.0e-324", "2.2250738585072014e-308", "1.7976931348623157e308", "Inf", "-Inf", "NaN", "(0.0 / 0.0)"],
    "Float32" => ["0.0f0", "-0.0f0", "1.0f0", "-1.0f0", "0.5f0", "1.5f0", "2.5f0", "-2.5f0", "0.1f0", "3.0f0", "255.0f0", "-128.0f0", "16777216.0f0",
                  "8388609.0f0", "3.4028235f38", "1.0f-45", "1.1754944f-38", "Inf32", "-Inf32", "NaN32"])
const OPERATORS_OF_FLOATS = ["+", "-", "*", "/", "<", "<=", ">", ">=", "==", "!="]
# The exponents that Julia computes by the squaring, also near its limits.
const FLOAT_EXPONENTS = [0, 1, 2, 3, 4, 5, 7, 10, 31, 64, 1023, 4096, 24576, -1, -2, -3, -4, -64, -1074, -4096]
const WRITTEN_EXPONENTS = ["0", "1", "2", "3", "4", "5", "-1", "-2", "-3", "-5"]

"""
A program that gives the result of each operation on floats for each two values of a type, and its calls. An operation that can fail is one call.
`/` and `^` of whole numbers are here too.
"""
function make_float_program()
    parts, calls = String[], Pair{String,String}[]
    lines(texts) = join("append_text!(bytes, describe($text))\nappend_byte!(bytes, 32)\n" for text in texts)
    function add_calls!(name, values, body)
        push!(parts, "function $name(text::String)\n$(body)end\n")
        append!(calls, [name => String(UInt8[index]) for index in eachindex(values)])
    end
    for (type, values) in FLOAT_VALUES
        push!(parts, "function get_$type()\nreturn [$(join(values, ", "))]\nend\n")
        # The bits of a `NaN` that an operation makes are not the same in each compiler, so two `NaN`s are the same here (decision 9).
        operations = [["left $operator right" for operator in OPERATORS_OF_FLOATS]; "left === right || left != left && right != right"]
        singles = [["-left", "round(left)"]; ["left ^ $exponent" for exponent in WRITTEN_EXPONENTS]; ["$other(left)" for other in keys(FLOAT_VALUES)]]
        push!(parts, "function floats_$type(text::String)\nbytes = UInt8[]\nfor left in get_$type()\nfor right in get_$type()\n$(lines(operations))end\n" *
                     "$(lines(singles))for exponent in [$(join(FLOAT_EXPONENTS, ", "))]\n$(lines(["left ^ exponent"]))end\nend\nreturn make_text(bytes)\nend\n")
        push!(calls, "floats_$type" => "")
        value = "get_$type()[Int(codeunit(text, 1))]"
        add_calls!("sqrt_$type", values, "return describe(sqrt($value))\n")
        add_calls!("round_$type", values, "return describe(round(Int, $value))\n")
        add_calls!("bits_$type", values, "return describe(reinterpret($type, reinterpret($(type == "Float64" ? "Int" : "UInt32"), $value)))\n")
        for other in keys(LIMIT_VALUES)
            add_calls!("convert_$(type)_$other", values, "return describe($other($value))\n")
        end
    end
    for (type, values) in LIMIT_VALUES
        singles = [["Float64(left)", "Float32(left)"]; ["left ^ $exponent" for exponent in WRITTEN_EXPONENTS]]
        push!(parts, "function whole_$type(text::String)\nbytes = UInt8[]\nfor left in get_$type()\nfor right in get_$type()\n$(lines(["left / right"]))end\n" *
                     "$(lines(singles))for exponent in [0, 1, 2, 3, 5, 63, 64]\n$(lines(["left ^ exponent"]))end\nend\nreturn make_text(bytes)\nend\n")
        push!(calls, "whole_$type" => "")
        # A negative exponent that is not written as a number ends the run, but for 1 and -1.
        push!(parts, "function power_$type(text::String)\nreturn describe(get_$type()[Int(codeunit(text, 1))] ^ [-3, -2, -1, -64][Int(codeunit(text, 2))])\nend\n")
        append!(calls, ["power_$type" => String(UInt8[index, exponent]) for index in eachindex(values) for exponent in 1:4])
    end
    return first(make_number_program()) * join(parts), calls
end

@testset "floats" begin
    program, calls = make_float_program()
    @test find_differences(program, calls) == []
end

@testset "a call of C takes and gives floats" begin
    program = compile_program(TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        const LIBC_ldexp_is_pure = true
        const LIBC_ldexpf_is_pure = true
        function scale(text::String)
            x = ccall((:ldexp, LIBC), Float64, (Float64, Int32), 1.5, Int32(codeunit(text, 1)))
            y = ccall((:ldexpf, LIBC), Float32, (Float32, Int32), -2.5f0, Int32(codeunit(text, 1)))
            return make_number_text(round(Int, x) + round(Int, y))
        end
        """)
    @test [(result.outcome, result.text) for result in run_calls(program, ["scale" => "\x03", "scale" => "\x04"])] ==
          [(Giulia.passed, "-8"), (Giulia.passed, "-16")]
end

@testset "a function that writes to the standard output" begin
    program = compile_program("""
        const LIBC = "libc.so.6"
        function write_and_get(text::String)
            ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
            return text
        end
        """)
    @test [(result.outcome, result.text) for result in run_calls(program, ["write_and_get" => "one\n", "write_and_get" => "two"])] ==
          [(Giulia.passed, "one\n"), (Giulia.passed, "two")]
end

@testset "the messages of the faults of floats" begin
    program = compile_program(TEXT_FUNCTIONS * """
        function get_number(text::String)
            return Int(codeunit(text, 1))
        end
        function raise(text::String)
            return make_number_text(round(Int, 1.5 ^ (1000 * get_number(text))))
        end
        function raise_single(text::String)
            return make_number_text(round(Int, 1.5f0 ^ (-1000 * get_number(text))))
        end
        function raise_whole(text::String)
            return make_number_text(get_number(text) ^ (get_number(text) - 5))
        end
        function find_root(text::String)
            return make_number_text(round(Int, sqrt(Float64(-get_number(text)))))
        end
        function convert(text::String)
            return make_number_text(Int(Int8(Float64(get_number(text)) * 100.5)))
        end
        function convert_single(text::String)
            return make_number_text(Int(Int32(Float32(get_number(text)) * 1.0f10)))
        end
        """)
    calls = ["raise" => "\x19", "raise_single" => "\x05", "raise_whole" => "\x02", "find_root" => "\x02", "convert" => "\x03",
             "convert_single" => "\x7f"]
    results = run_calls(program, calls)
    @test [(result.outcome, result.text) for result in results] ==
          [(Giulia.stopped, "the exponent 25000 of a float is outside of -4096 to 24576, where Julia computes the power with `log` and `exp`, " *
                            "which the language does not have"),
           (Giulia.stopped, "the exponent -5000 of a float is outside of -4096 to 24576, where Julia computes the power with `log` and `exp`, " *
                            "which the language does not have"),
           (Giulia.stopped, "the negative exponent -3 of a whole number that is not 1 or -1"),
           (Giulia.stopped, "`sqrt` of the negative number -2.0"),
           (Giulia.stopped, "the number 301.5 does not fit into the type"),
           (Giulia.stopped, "the number 1.27f12 does not fit into the type")]
end

# Texts with characters of one to four bytes, and with bytes that are no UTF-8: a byte that continues no character, a character without its
# end, overlong forms, a surrogate, and bytes from 0xf8 on.
const CHARACTER_PROGRAM = raw"""
    const LETTER = 'é'
    struct Lettered
        letter::Char
        number::Int
    end
    function get_texts()
        return ["", "a", "héllo", "aé€😀\n\t", String(copy([UInt8(128), UInt8(65), UInt8(195)])), String(copy([UInt8(226), UInt8(130)])),
                String(copy([UInt8(240), UInt8(159), UInt8(152), UInt8(128), UInt8(192), UInt8(128), UInt8(237), UInt8(160), UInt8(128)])),
                String(copy([UInt8(248), UInt8(255), UInt8(193), UInt8(191), UInt8(65), UInt8(244), UInt8(144), UInt8(128), UInt8(128), UInt8(226), UInt8(130),
                             UInt8(65)]))]
    end
    function get_letters()
        return ['a', 'b', 'A', '\n', '\t', '\r', '\\', '\'', ''', '"', '$', '\$', 'é', '€', '😀', LETTER, Char(0), Char(127), Char(128), Char(2047),
                Char(2048), Char(55296), Char(65535), Char(65536), Char(1114111), Char(1114112), Char(2097151)]
    end
    function get_numbers()
        return [0, 65, 127, 128, 2047, 2048, 55296, 65535, 65536, 1114111, 1114112, 2097151, 2097152, -1, 4294967296]
    end
    function get_characters(text::String)
        characters = Char[]
        for character in text
            push!(characters, character)
        end
        return characters
    end
    function append_order!(bytes::Vector{UInt8}, left::Char, right::Char)
        for flag in [left < right, left <= right, left > right, left >= right, left == right, left != right, left === right]
            append_text!(bytes, describe(flag))
        end
        append_byte!(bytes, 32)
    end
    function compare_characters(text::String)
        bytes = UInt8[]
        letters = get_letters()
        for values in get_texts()
            characters = get_characters(values)
            append_text!(bytes, describe(length(characters)))
            append_byte!(bytes, 32)
            for left in characters
                for right in characters
                    append_order!(bytes, left, right)
                end
                for right in letters
                    append_order!(bytes, left, right)
                end
            end
        end
        for left in letters
            for right in letters
                append_order!(bytes, left, right)
            end
            append_text!(bytes, describe(Int(left)))
            append_byte!(bytes, 32)
        end
        lettered = Lettered('x', 1)
        append_text!(bytes, describe(lettered === Lettered('x', 1)))
        append_text!(bytes, describe(lettered === Lettered('y', 1)))
        append_text!(bytes, describe(lettered.letter == 'x'))
        append_text!(bytes, describe(typeof(LETTER) === Char))
        append_text!(bytes, describe(LETTER isa Char))
        values = Any[]
        push!(values, 'a')
        push!(values, 97)
        push!(values, LETTER)
        for value in values
            append_text!(bytes, describe(value === 'a'))
            append_text!(bytes, describe(value isa Char))
        end
        return make_text(bytes)
    end
    function get_character(text::String)
        return get_characters(get_texts()[Int(codeunit(text, 1))])[Int(codeunit(text, 2))]
    end
    function code_of(text::String)
        character = get_character(text)
        return join_texts([describe(Int(character)), describe(UInt32(character)), describe(Int32(character)), describe(Float64(character)),
                           describe(Float32(character)), describe(Char(UInt32(character)) == character)], " ")
    end
    function small_code_of(text::String)
        character = get_character(text)
        if codeunit(text, 3) == UInt8(1)
            return describe(UInt8(character))
        elseif codeunit(text, 3) == UInt8(2)
            return describe(Int8(character))
        elseif codeunit(text, 3) == UInt8(3)
            return describe(Int16(character))
        end
        return describe(UInt16(character))
    end
    function index_of(text::String)
        return describe(Int(get_texts()[Int(codeunit(text, 1))][Int(codeunit(text, 2)) - 1]))
    end
    function make_character(text::String)
        number = get_numbers()[Int(codeunit(text, 1))]
        if codeunit(text, 2) == UInt8(1)
            return describe(Int(Char(number)))
        elseif codeunit(text, 2) == UInt8(2)
            return describe(Int(Char(UInt8(number & 255))))
        elseif codeunit(text, 2) == UInt8(3)
            return describe(Int(Char(Float64(number) + 0.5)))
        end
        return describe(Int(Char(Float64(number))))
    end
    """

"A program that gives the results of characters, and its calls."
function make_character_program()
    character_counts = [0, 1, 5, 6, 3, 1, 3, 7]
    calls = ["compare_characters" => ""]
    append!(calls, ["code_of" => String(UInt8[text, index]) for text in eachindex(character_counts) for index in 1:character_counts[text]])
    append!(calls, ["small_code_of" => String(UInt8[text, index, kind]) for text in (3, 4, 5, 8) for index in 1:2 for kind in 1:4])
    append!(calls, ["index_of" => String(UInt8[text, index]) for text in eachindex(character_counts) for index in 0:14])
    append!(calls, ["make_character" => String(UInt8[number, kind]) for number in 1:15 for kind in 1:4])
    return DESCRIPTION_FUNCTIONS * CHARACTER_PROGRAM, calls
end

@testset "characters" begin
    program, calls = make_character_program()
    @test find_differences(program, calls) == []
end

@testset "the messages of the faults of characters" begin
    program = compile_program(TEXT_FUNCTIONS * """
        function get_text()
            return String(copy([UInt8(104), UInt8(195), UInt8(169), UInt8(128)]))
        end
        function read_letter(text::String)
            return make_number_text(Int(get_text()[Int(codeunit(text, 1))]))
        end
        function make_letter(text::String)
            return make_number_text(Int(Char(Int(codeunit(text, 1)) << 16)))
        end
        """)
    calls = ["read_letter" => "\x05", "read_letter" => "\x03", "read_letter" => "\x04", "make_letter" => "\x20"]
    @test [(result.outcome, result.text) for result in run_calls(program, calls)] ==
          [(Giulia.stopped, "the index 5 is outside, the number of elements is 4"),
           (Giulia.stopped, "the byte 3 of the text is in the middle of a character"),
           (Giulia.stopped, "the character '\\x80' has no code point, because its bytes are no UTF-8"),
           (Giulia.stopped, "the code point 2097152 is too large for a character")]
end

const SYMBOL_PROGRAM = raw"""
    const KIND = :size
    struct Named
        name::Symbol
        number::Int
    end
    function get_symbol_texts()
        return ["size", "", "a b", "+", "==", "é", "end", "true", String(copy([UInt8(255)])), "width"]
    end
    function get_symbols()
        symbols = [:size, :width, KIND, :push!, :nothing, :Int, :x]
        for text in get_symbol_texts()
            push!(symbols, Symbol(text))
        end
        return symbols
    end
    function compare_symbols(text::String)
        bytes = UInt8[]
        symbols = get_symbols()
        for left in symbols
            for right in symbols
                for flag in [left == right, left != right, left === right, left !== right, objectid(left) == objectid(right)]
                    append_text!(bytes, describe(flag))
                end
            end
            append_byte!(bytes, 32)
        end
        named = Named(:size, 1)
        append_text!(bytes, describe(named === Named(:size, 1)))
        append_text!(bytes, describe(named === Named(Symbol("size"), 1)))
        append_text!(bytes, describe(named === Named(:width, 1)))
        append_text!(bytes, describe(named.name == KIND))
        append_text!(bytes, describe(typeof(KIND) === Symbol))
        append_text!(bytes, describe(KIND isa Symbol))
        values = Any[]
        push!(values, :size)
        push!(values, "size")
        push!(values, Symbol(get_symbol_texts()[1]))
        push!(values, named)
        for value in values
            append_text!(bytes, describe(value === :size))
            append_text!(bytes, describe(value isa Symbol))
        end
        return make_text(bytes)
    end
    function make_symbol(text::String)
        return describe(Symbol(text) === :a)
    end
    """

@testset "symbols" begin
    calls = ["compare_symbols" => "", "make_symbol" => "a", "make_symbol" => "b", "make_symbol" => "", "make_symbol" => "a\0", "make_symbol" => "\0"]
    @test find_differences(DESCRIPTION_FUNCTIONS * SYMBOL_PROGRAM, calls) == []
end

@testset "the message of the fault of a symbol" begin
    program = compile_program("""
        function make_symbol(text::String)
            if Symbol(text) === :a
                return "a"
            end
            return "another symbol"
        end
        """)
    @test [(result.outcome, result.text) for result in run_calls(program, ["make_symbol" => "ab\0c"])] ==
          [(Giulia.stopped, "the text of a symbol has a byte 0")]
end

@testset "the limits of a run" begin
    program = compile_program(TEXT_FUNCTIONS * """
        struct Large
            x1::Int
            x2::Int
            x3::Int
            x4::Int
        end
        function run_without_end(text::String)
            while true
            end
        end
        function use_memory(text::String)
            values = Large[]
            while true
                push!(values, Large(1, 2, 3, 4))
            end
        end
        function use_memory_once(text::String)
            values = Large[]
            for index in 1:1000
                push!(values, Large(index, 2, 3, 4))
            end
            return make_number_text(values[1000].x1)
        end
        mutable struct Box
            value::Int
        end
        # About 20 MB of values that live only for one step.
        function use_short_values(text::String)
            sum = 0
            for index in 1:200000
                boxes = [Box(index), Box(2 * index)]
                sum = sum + boxes[2].value - boxes[1].value
            end
            return make_number_text(sum)
        end
        # The same, but each 100th box lives until the end, so each page holds some live boxes.
        function keep_some_values(text::String)
            kept = Box[]
            for index in 1:200000
                boxes = [Box(index), Box(2 * index)]
                if rem(index, 100) == 0
                    push!(kept, boxes[1])
                end
            end
            sum = 0
            for box in kept
                sum = sum + box.value
            end
            return make_number_text(sum)
        end
        struct Load
            numbers::Vector{Int}
            place::Int
        end
        # A queue gets 512 arrays of 1.5 KB. After 256 drops, one more array moves the others to the start of the block. After 256 more drops,
        # only this array lives. The arrays that come then need 11 of the 16 pages, and the values of 256 drops 6 pages. The number of the dropped
        # elements does not stand at the place of the address of a dropped array.
        function drop_values(text::String)
            large = Int[]
            for index in 1:192
                push!(large, index)
            end
            queue = Load[]
            for index in 1:512
                push!(queue, Load(copy(large), index))
            end
            for index in 1:512
                if index == 257
                    push!(queue, Load(copy(large), index))
                end
                popfirst!(queue)
            end
            others = Vector{Int}[]
            for index in 1:450
                push!(others, copy(large))
            end
            return make_number_text(length(others) + length(queue))
        end
        """)
    # Only the call without an end has a short time, because a slow machine needs more than this time for the good calls.
    (endless,) = run_calls(program, ["run_without_end" => ""]; time_limit = 0.1, memory_limit = 2^20)
    calls = ["use_memory" => "", "use_memory_once" => "", "use_short_values" => "", "keep_some_values" => "", "drop_values" => ""]
    (large, small, short, kept, dropped) = run_calls(program, calls; memory_limit = 2^20)
    @test endless.outcome == Giulia.time_over && endless.used_slots == Set(["run_without_end(String)"])
    @test (large.outcome, large.text) == (Giulia.stopped, "the run used 1048576 bytes of memory")
    @test (small.outcome, small.text) == (Giulia.passed, "1000")
    # The run has 1 MB, so it ends only when the search gives the memory of the dead values back.
    @test (short.outcome, short.text) == (Giulia.passed, string(sum(1:200000)))
    # It ends only when the search moves the live boxes out of the pages that are nearly empty.
    @test (kept.outcome, kept.text) == (Giulia.passed, string(sum(100:100:200000)))
    # The place of a dropped element, and a place that its element left, keep no value alive.
    @test (dropped.outcome, dropped.text) == (Giulia.passed, "451")
    # The copy of an empty array is an array and a block of 16 bytes without an element, so the address of its elements is the end of
    # the block. Here the block ends the last of three pages, so this address is the end of the used pages. The next value finds no free
    # page, and the search moves the array out of the third page. It must move the block too.
    write_zeros(count) = "[" * join(fill("0", count), ", ") * "]"
    program = compile_program(TEXT_FUNCTIONS * """
        mutable struct Holder
            items::Vector{Int}
        end
        mutable struct Box
            value::Int
        end
        # Each copy of `large` is an array of 32 bytes and a block of 16352 bytes, so four copies fill a page. The last copy is 16 bytes
        # smaller, so that the copy of the empty array of the holder ends the third page.
        function fill_pages!(large::Vector{Int}, smaller::Vector{Int})
            for index in 1:8
                copy(large)
            end
            copy(smaller)
        end
        function copy_items!(holder::Holder)
            holder.items = copy(holder.items)
        end
        function move_empty_block(text::String)
            holder = Holder(Int[])
            fill_pages!($(write_zeros(2042)), $(write_zeros(2040)))
            copy_items!(holder)
            box = Box(1)
            return make_number_text(length(holder.items) + box.value)
        end
        """)
    (moved,) = run_calls(program, ["move_empty_block" => ""]; memory_limit = 3 * 2^16)
    @test (moved.outcome, moved.text) == (Giulia.passed, "1")
end

"The lines of each function in a text for LLVM, by the name of the function."
function split_functions(text)
    functions = Dict{String,Vector{String}}()
    lines = String[]
    for line in eachsplit(text, '\n')
        found = match(r"^define .*?(@[\w\$]+)\(", line)
        if found === nothing
            push!(lines, line)
        else
            lines = functions[found.captures[1]] = String[]
        end
    end
    return functions
end

@testset "the checks" begin
    text = TEXT_FUNCTIONS * """
        function add_small(first::Int, second::Int)
            return first + second
        end
        function add_twice(first::Int, second::Int)
            return add_small(add_small(first, second), second)
        end
        function count_in_loops(text::String)
            total = 0
            for number in 1:3
                total = add_twice(total, number)
            end
            for item in [4, 5]
                total = add_small(total, item)
            end
            bytes = UInt8[]
            for index in 1:3000
                push!(bytes, UInt8(97))
            end
            for character in String(copy(bytes))
                if character == 'a'
                    total = total + 1
                end
            end
            while total > 0
                total = total - 1
            end
            return make_number_text(total)
        end
        """
    count_checks(lines) = count(==("  call void @count_down(ptr %table)"), lines)
    get_place(code, slot) = findfirst(==(slot), [program.names.texts[name] for name in code.slots]) - 1
    # The function checks at its start and after each block of 1,024 passes of each of its five loops. The copy of `add_twice` keeps its check,
    # and `add_small` calls no function, so it has none. The code for a traced run copies no function, and it checks at the same places.
    program = ask_about(text)
    for kind in (Compiler.ASK_CODE, Compiler.ASK_TRACED_CODE)
        code = Compiler.read_code(program, get_answer(program, kind, "count_in_loops(String)"))
        functions = split_functions(code.text)
        @test count_checks(functions["@f\$0"]) == 6
        @test count_checks(functions["@f\$$(get_place(code, "add_twice(Int, Int)"))"]) == (kind == Compiler.ASK_CODE ? 1 : 0)
        @test count_checks(functions["@f\$$(get_place(code, "add_small(Int, Int)"))"]) == 0
    end
    # Without copies, each small function has its own code, with the same checks.
    program = ask_about(text; copy_limit = 0)
    for (slot, checks) in ("add_twice(Int, Int)" => 1, "add_small(Int, Int)" => 0)
        code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
        @test count_checks(split_functions(code.text)["@f\$0"]) == checks
    end
    # A search at each check finds each value that lives, also in a loop without calls. The searches start only at the checks.
    # `fail_deep_calls` fills the stack, and a search at each of its calls needs more than the time limit, so its result would not be compared.
    calls = filter(call -> first(call) != "fail_deep_calls", make_language_calls())
    withenv("GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1") do
        @test find_differences(text, ["count_in_loops" => ""]) == []
        @test find_differences(get_language_program(), LANGUAGE_PROGRAM, calls) == []
    end
end

@testset "the code of a function says that C gets or gives a float" begin
    text = """
        const LIBC = "libc.so.6"
        struct Point
            x::Float64
            y::Float64
        end
        struct Shape
            number::Int
            corner::Point
        end
        struct Row
            number::Int
            next::Ptr{Row}
        end
        function use_value(value::TYPE)
            return ccall((:use, LIBC), RESULT, (TYPE,), value)
        end
        function use_later(value::TYPE)
            return use_value(value)
        end
        """
    function has_line(type; result = "Int", slot = "use_value", settings...)
        program = ask_about(replace(text, "TYPE" => type, "RESULT" => result); settings...)
        return contains(get_answer(program, Compiler.ASK_CODE, "$slot($type)"), "\n  $(Compiler.C_FLOAT_LINE)\n")
    end
    @test filter(has_line, ["Int", "UInt8", "Float32", "Float64", "Ptr{UInt8}", "Ptr{Nothing}", "Ptr{Float64}", "Ptr{Ptr{Float32}}", "Ptr{Point}", "Ptr{Shape}", "Ptr{Row}"]) ==
          ["Float32", "Float64", "Ptr{Float64}", "Ptr{Ptr{Float32}}", "Ptr{Point}", "Ptr{Shape}"]
    @test has_line("Int"; result = "Float64") && has_line("Int"; result = "Ptr{Shape}") && !has_line("Int"; result = "Ptr{Row}")
    # An array goes to C also as an address without a type, and then its elements count.
    function has_array_line(type)
        program = ask_about(replace(text, "(TYPE,)" => "(Ptr{Cvoid},)", "TYPE" => type, "RESULT" => "Int"))
        return contains(get_answer(program, Compiler.ASK_CODE, "use_value($type)"), "\n  $(Compiler.C_FLOAT_LINE)\n")
    end
    @test filter(has_array_line, ["Vector{Int}", "Vector{Point}", "Vector{Row}", "Vector{Ptr{Shape}}"]) == ["Vector{Point}", "Vector{Ptr{Shape}}"]
    # A function with a copy of the small one has the line too. A function that only calls it has none.
    @test has_line("Float64"; slot = "use_later") && !has_line("Float64"; slot = "use_later", copy_limit = 0)
end

@testset "a search on request" begin
    program = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        mutable struct Box
            value::Int
        end
        mutable struct Link
            value::Int
            next::Union{Link,Nothing}
        end
        # The program uses each value after each search. In the tests, each search moves each page that can move.
        function search_often(text::String)
            boxes = Box[]
            texts = String[]
            for index in 1:300
                push!(boxes, Box(index))
                push!(texts, make_number_text(index))
                if index == 100
                    GC.gc()
                elseif index == 200
                    GC.gc(false)
                elseif index == 300
                    GC.gc(true)
                end
            end
            sum = 0
            for box in boxes
                sum = sum + box.value
            end
            return join_texts([make_number_text(sum), texts[1], texts[300], text], ",")
        end
        # The bytes of a small file of the system, and zeros after them.
        function read_small_file(path::String)
            name = UInt8[]
            for index in 1:ncodeunits(path)
                push!(name, codeunit(path, index))
            end
            push!(name, UInt8(0))
            bytes = UInt8[]
            for index in 1:4096
                push!(bytes, UInt8(0))
            end
            file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), name, Int32(0))
            ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 4095)
            ccall((:close, LIBC), Int32, (Int32,), file)
            return bytes
        end
        # The number that starts at `index`, after spaces.
        function read_number(bytes::Vector{UInt8}, index::Int)
            place = index
            while bytes[place] == UInt8(32)
                place = place + 1
            end
            number = 0
            while bytes[place] >= UInt8(48) && bytes[place] <= UInt8(57)
                number = 10 * number + Int(bytes[place] - UInt8(48))
                place = place + 1
            end
            return number
        end
        # The pages of the process in memory: the second number of `/proc/self/statm`, in pages of 4 kB.
        function read_resident_pages()
            bytes = read_small_file("/proc/self/statm")
            index = 1
            while bytes[index] != UInt8(32)
                index = index + 1
            end
            return read_number(bytes, index)
        end
        function has_text_at(bytes::Vector{UInt8}, index::Int, text::String)
            for offset in 1:ncodeunits(text)
                if bytes[index + offset - 1] != codeunit(text, offset)
                    return false
                end
            end
            return true
        end
        # The memory that only this process has, in kB: the line `Private_Dirty:` of `/proc/self/smaps_rollup`.
        function read_private_memory()
            bytes = read_small_file("/proc/self/smaps_rollup")
            name = "Private_Dirty:"
            index = 1
            while !has_text_at(bytes, index, name)
                index = index + 1
            end
            return read_number(bytes, index + ncodeunits(name))
        end
        # A copy of the process shares each page with it. While the copy lives, a search moves no value out of a page that both have, so the
        # pages stay shared. In the tests, each search moves each page that can move.
        function search_beside_copy(text::String)
            boxes = Box[]
            for index in 1:100000
                push!(boxes, Box(index))
            end
            ends = [Int32(0), Int32(0)]
            ccall((:pipe, LIBC), Int32, (Ptr{UInt8},), ends)
            process = ccall((:fork, LIBC), Int32, ())
            if process == Int32(0)
                ccall((:close, LIBC), Int32, (Int32,), ends[2])
                byte = [UInt8(0)]
                ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), ends[1], byte, 1)
                ccall((:_exit, LIBC), Cvoid, (Int32,), Int32(0))
            end
            before = read_private_memory()
            GC.gc()
            grown = read_private_memory() - before
            ccall((:close, LIBC), Int32, (Int32,), ends[2])
            status = [Int32(0)]
            ccall((:waitpid, LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
            sum = 0
            for box in boxes
                sum = sum + box.value
            end
            return join_texts([make_number_text(grown), make_number_text(sum)], ",")
        end
        # Makes a chain of links, then a reference to each link, and gives the chain without its first 1,000 links.
        @noinline function make_chain!(references::Vector{WeakRef}, count::Int)
            chain = nothing
            for index in 1:count
                chain = Link(index, chain)
            end
            link = chain
            while link !== nothing
                push!(references, WeakRef(link))
                link = link.next
                if length(references) == 1000
                    chain = link
                end
            end
            return chain
        end
        # The references have pages of their own, because the program makes them after the links. A copy of the process shares these pages, and not
        # those of the links, because this process writes each link. A link does not move, because the correction of its reference would write into
        # a shared page.
        function search_references_beside_copy(text::String)
            references = WeakRef[]
            chain = make_chain!(references, 100000)
            GC.gc()
            ends = [Int32(0), Int32(0)]
            ccall((:pipe, LIBC), Int32, (Ptr{UInt8},), ends)
            process = ccall((:fork, LIBC), Int32, ())
            if process == Int32(0)
                ccall((:close, LIBC), Int32, (Int32,), ends[2])
                byte = [UInt8(0)]
                ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), ends[1], byte, 1)
                ccall((:_exit, LIBC), Cvoid, (Int32,), Int32(0))
            end
            link = chain
            while link !== nothing
                link.value = link.value + 1
                link = link.next
            end
            before = read_private_memory()
            GC.gc()
            grown = read_private_memory() - before
            ccall((:close, LIBC), Int32, (Int32,), ends[2])
            status = [Int32(0)]
            ccall((:waitpid, LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
            count = 0
            link = chain
            for reference in references
                value = reference.value
                if value isa Link && link !== nothing && value === link
                    count = count + value.value
                    link = link.next
                end
            end
            return join_texts([make_number_text(grown), make_number_text(count)], ",")
        end
        # Makes 48 MB of short-lived boxes, and then one box that C keeps, so free pages lie below a page in use. A copy of the process shares
        # each page with it, and the search writes little memory of its own: it clears only the marks of the pages in use.
        function search_beside_copy_with_free_pages(text::String)
            sum = 0
            for index in 1:3000000
                sum = sum + Box(index).value
            end
            kept = Box(7)
            fix_address!(kept)
            GC.gc()
            ends = [Int32(0), Int32(0)]
            ccall((:pipe, LIBC), Int32, (Ptr{UInt8},), ends)
            process = ccall((:fork, LIBC), Int32, ())
            if process == Int32(0)
                ccall((:close, LIBC), Int32, (Int32,), ends[2])
                byte = [UInt8(0)]
                ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), ends[1], byte, 1)
                ccall((:_exit, LIBC), Cvoid, (Int32,), Int32(0))
            end
            before = read_private_memory()
            GC.gc()
            grown = read_private_memory() - before
            ccall((:close, LIBC), Int32, (Int32,), ends[2])
            status = [Int32(0)]
            ccall((:waitpid, LIBC), Int32, (Int32, Ptr{UInt8}, Int32), process, status, Int32(0))
            free_address!(kept)
            return join_texts([make_number_text(grown), make_number_text(sum + kept.value)], ",")
        end
        # Keeps each 100th of 4 million boxes. A search reads the room of the block of the array that holds no element yet, and the system then
        # maps its page of zeros there. No copy of the process shares this page, so in the tests the kept boxes move out of their pages.
        function keep_few_boxes(text::String)
            start = read_resident_pages()
            kept = Box[]
            for index in 1:4000000
                box = Box(index)
                if rem(index, 100) == 0
                    push!(kept, box)
                end
            end
            GC.gc()
            grown = read_resident_pages() - start
            sum = 0
            for box in kept
                sum = sum + box.value
            end
            return join_texts([make_number_text(div(4096 * grown, 1048576)), make_number_text(sum)], ",")
        end
        # Holds 160 arrays of 1 MB, and then drops them. The search gives their pages to the system, beyond the room for the next search.
        function give_back_pages(text::String)
            block = UInt8[]
            for index in 1:1048576
                push!(block, UInt8(1))
            end
            arrays = Vector{UInt8}[]
            for index in 1:160
                push!(arrays, copy(block))
            end
            held = read_resident_pages()
            for index in 1:160
                arrays[index] = UInt8[]
            end
            GC.gc()
            given = held - read_resident_pages()
            return make_number_text(div(4096 * given, 1048576))
        end
        """
    @test find_differences(program, ["search_often" => "a"]) == []
    # The run has 256 MB, so the room for the next search is 64 MB, and about 96 MB of the 160 MB go back.
    (given,) = run_calls(compile_program(program), ["give_back_pages" => ""]; memory_limit = 2^28)
    @test given.outcome == Giulia.passed
    @test 80 <= parse(Int, given.text) <= 112
    # The boxes take 2.4 MB. A move of each page gives the process 4,860 kB of its own. Without moves, it gets 944 kB, most of it for the list
    # of the work of the search: 8 bytes for each box.
    (beside_copy,) = run_calls(compile_program(program), ["search_beside_copy" => ""])
    @test beside_copy.outcome == Giulia.passed
    grown, sum_of_boxes = parse.(Int, split(beside_copy.text, ","))
    @test grown < 2048
    @test sum_of_boxes == sum(1:100000)
    # The process gets 976 kB of its own. When the links move, the correction of their references writes into the shared pages, and it gets 4,268 kB.
    (references,) = run_calls(compile_program(program), ["search_references_beside_copy" => ""])
    @test references.outcome == Giulia.passed
    grown, sum_of_links = parse.(Int, split(references.text, ","))
    @test grown < 2048
    @test sum_of_links == sum(2:99001)
    # The free pages take 47 MB. The process gets 116 kB of its own. A clear of the marks of each page up to the last one in use gives it 840 kB.
    (with_free_pages,) = withenv("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing) do
        run_calls(compile_program(program), ["search_beside_copy_with_free_pages" => ""]; memory_limit = 2^28)
    end
    @test with_free_pages.outcome == Giulia.passed
    grown, sum_of_boxes = parse.(Int, split(with_free_pages.text, ","))
    @test grown < 384
    @test sum_of_boxes == sum(1:3000000) + 7
    # The run grows by 2 MB. When the page of zeros counts as shared, the kept boxes do not move, and it grows by 29 MB.
    (few_boxes,) = run_calls(compile_program(program), ["keep_few_boxes" => ""]; memory_limit = 2^28)
    @test few_boxes.outcome == Giulia.passed
    grown, sum_of_boxes = parse.(Int, split(few_boxes.text, ","))
    @test grown < 16
    @test sum_of_boxes == sum(100:100:4000000)
end

# C leaves the bits above a small value undefined, so each side must set those that it needs.
const C_SOURCE = """
    #include <stdbool.h>
    #include <stdint.h>
    uint8_t add_small(uint8_t first, uint8_t second) { return first + second; }
    bool is_larger(uint8_t first, uint8_t second) { return first > second; }
    int32_t choose(bool flag, int32_t first, uint32_t second) { return flag ? first : (int32_t)second; }
    uint64_t shift(uint64_t number, uint8_t distance) { return number << distance; }
    int64_t sum(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, uint8_t h) { return a - b + c - d + e - f + g - h; }
    static const uint8_t *kept_bytes;
    void keep_bytes(const uint8_t *bytes) { kept_bytes = bytes; }
    int64_t sum_kept_bytes(int64_t count) {
        int64_t sum = 0;
        for (int64_t index = 0; index < count; index++) sum += kept_bytes[index];
        return sum;
    }
    """

@testset "C functions" begin
    folder = mktempdir()
    write(joinpath(folder, "small.c"), C_SOURCE)
    library = joinpath(folder, "small.so")
    run(`cc -O2 -shared -fPIC -o $library $(joinpath(folder, "small.c"))`)
    program = TEXT_FUNCTIONS * """
        const SMALL = "$library"
        const NO_LIBRARY = "libnothing.so"
        const SMALL_shift_is_pure = true
        const SMALL_sum_is_pure = false
        function run_types(text::String)
            byte = codeunit(text, 1)
            sum = ccall((:add_small, SMALL), UInt8, (UInt8, UInt8), byte * UInt8(2), byte)
            is_larger = ccall((:is_larger, SMALL), Bool, (UInt8, UInt8), sum + UInt8(200), UInt8(100))
            number = ccall((:choose, SMALL), Int32, (Bool, Int32, UInt32), is_larger, Int32(-5), UInt32(4294967290))
            other = ccall((:choose, SMALL), Int32, (Bool, Int32, UInt32), !is_larger, Int32(-5), UInt32(4294967290))
            shifted = ccall((:shift, SMALL), UInt64, (UInt64, UInt8), UInt64(3), UInt8(40))
            many = ccall((:sum, SMALL), Int, (Int, Int, Int, Int, Int, Int, Int, UInt8), 1, 20, 300, 4000, 50000, 600000, 7000000, byte)
            if is_larger
                many = many + 1
            end
            return join_texts([make_number_text(Int(sum)), make_number_text(Int(number)), make_number_text(Int(other)), make_number_text(Int(shifted)),
                               make_number_text(many)], ",")
        end
        mutable struct Box
            value::Int
        end
        # C keeps the address of the bytes while the program makes 2 MB of short-lived values. In the tests, each search moves each page that can move.
        function keep_address(text::String)
            bytes = UInt8[]
            for index in 1:1000
                push!(bytes, UInt8(rem(index, 200)))
            end
            fix_address!(bytes)
            ccall((:keep_bytes, SMALL), Cvoid, (Ptr{UInt8},), bytes)
            sum = 0
            for index in 1:20000
                boxes = [Box(index), Box(2 * index)]
                sum = sum + boxes[2].value - boxes[1].value
            end
            kept = ccall((:sum_kept_bytes, SMALL), Int, (Int,), 1000)
            free_address!(bytes)
            return join_texts([make_number_text(kept), make_number_text(sum)], ",")
        end
        # The same as a Julia program writes it, without `fix_address!`. Julia needs the use of `bytes` at the end, so that the bytes live while C
        # holds their address. The short-lived boxes put the elements into another page than the array, which the program holds. The elements do
        # not move, because C saw their address.
        function keep_address_as_in_julia(text::String)
            bytes = UInt8[]
            for index in 1:5000
                boxes = [Box(index)]
            end
            for index in 1:1000
                push!(bytes, UInt8(rem(index, 200)))
            end
            ccall((:keep_bytes, SMALL), Cvoid, (Ptr{UInt8},), bytes)
            sum = 0
            for index in 1:20000
                boxes = [Box(index), Box(2 * index)]
                sum = sum + boxes[2].value - boxes[1].value
            end
            kept = ccall((:sum_kept_bytes, SMALL), Int, (Int,), 1000)
            return join_texts([make_number_text(kept), make_number_text(sum + length(bytes))], ",")
        end
        # A free ends the mark of `ccall` too, so the second free ends the run. The constant text lies in the code, which the mark must not change.
        function free_after_c(text::String)
            ccall((:keep_bytes, SMALL), Cvoid, (Ptr{UInt8},), "constant")
            bytes = [UInt8(1)]
            ccall((:keep_bytes, SMALL), Cvoid, (Ptr{UInt8},), bytes)
            free_address!(bytes)
            free_address!(bytes)
            return text
        end
        function free_twice(text::String)
            fix_address!(text)
            fix_address!(text)
            free_address!(text)
            free_address!(text)
            free_address!(text)
            return text
        end
        function fail_library(text::String)
            if text == "library"
                ccall((:strlen, NO_LIBRARY), Int, (Ptr{UInt8},), text)
            elseif text == "function"
                ccall((:nothing, SMALL), Int, (Ptr{UInt8},), text)
            end
            return text
        end
        """
    calls = ["run_types" => "d", "run_types" => "e", "run_types" => "\x01", "fail_library" => "", "keep_address" => "", "keep_address_as_in_julia" => "",
             "free_twice" => ""]
    @test find_differences(program, calls) == []
    kept, as_in_julia, twice, after_c = run_calls(compile_program(program),
                                                  ["keep_address" => "", "keep_address_as_in_julia" => "", "free_twice" => "", "free_after_c" => ""])
    @test (kept.outcome, kept.text) == (Giulia.passed, "$(sum(rem.(1:1000, 200))),200010000")
    @test (as_in_julia.outcome, as_in_julia.text) == (Giulia.passed, "$(sum(rem.(1:1000, 200))),200011000")
    @test (twice.outcome, twice.text) == (Giulia.stopped, "`free_address!` of a value that is not fixed")
    @test (after_c.outcome, after_c.text) == (Giulia.stopped, "`free_address!` of a value that is not fixed")
    results = run_calls(compile_program(program), ["run_types" => "d", "fail_library" => "library", "fail_library" => "function"])
    @test issubset(["ccall((:add_small, SMALL))", "ccall((:sum, SMALL))"], results[1].used_slots)
    @test results[2].outcome == results[3].outcome == Giulia.stopped
    @test startswith(results[2].text, "could not load library \"libnothing.so\"\nlibnothing.so: cannot open")
    @test startswith(results[3].text, "could not load symbol \"nothing\":\n") && endswith(results[3].text, "undefined symbol: nothing")

    questions = ask_about(program)
    is_pure(slot) = Compiler.is_c_function_pure(questions, Compiler.get_number!(questions.names, slot))
    @test [is_pure("ccall((:$name, SMALL))") for name in ("shift", "sum", "choose")] == [true, false, false]
    # A new version of a library changes the code in the slots of its functions, and no function of the program.
    slots = ["ccall((:sum, SMALL))", "ccall((:strlen, NO_LIBRARY))", "run_types(String)"]
    get_codes() = [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots]
    codes = get_codes()
    Compiler.set_input!(questions, Compiler.ASK_LIBRARY, Compiler.get_number!(questions.names, library), "another version")
    Compiler.update_program!(questions)
    @test (get_codes() .== codes) == [false, true, true]
end

"""
Random structs of C with the text of their C functions and of the functions of the language. For each one, C writes `count` values, C and the
program compute the same number of all fields, and the program writes the values in the other order to another place, where C compares them.
"""
function write_random_structs(random, struct_count, count)
    numbers = ["Int8" => "int8_t", "Int16" => "int16_t", "Int32" => "int32_t", "Int" => "int64_t", "UInt8" => "uint8_t", "UInt16" => "uint16_t",
               "UInt32" => "uint32_t", "UInt64" => "uint64_t", "Float32" => "float", "Float64" => "double", "Ptr{Cvoid}" => "void *"]
    c_text, text = IOBuffer(), IOBuffer()
    print(c_text, "#include <stdint.h>\n#include <stdlib.h>\nstatic uint64_t next(uint64_t *state) { *state = *state * 6364136223846793005u + 1442695040888963407u; return *state >> 7; }\n")
    for (type, c_type) in numbers
        name = replace(c_type, " *" => "_address")
        value = startswith(type, "Float") ? "(int16_t)next(state) / 4.0" : "next(state)"
        bits = startswith(type, "Float") ? "(int64_t)(value * 4)" : "(int64_t)value"
        print(c_text, "static void fill_$name($c_type *place, uint64_t *state) { *place = ($c_type)($value); }\n",
              "static uint64_t mix_$name(uint64_t sum, $c_type value) { return sum * 31 + (uint64_t)$bits; }\n")
        julia_bits = startswith(type, "Float") ? "Int(value * $type(4))" : type == "UInt64" ? "reinterpret(Int, value)" : type == "Ptr{Cvoid}" ? "Int(value)" : "Int(value)"
        print(text, "function mix(sum::Int, value::$type)\n    return sum * 31 + $julia_bits\nend\n")
    end
    for index in 1:struct_count
        fields = map(1:rand(random, 1:7)) do _
            index > 1 && rand(random) < 0.2 && return (other = rand(random, 1:(index - 1)); "S$other" => "S$other")
            return rand(random, numbers)
        end
        c_name(c_type) = replace(c_type, " *" => "_address")
        print(c_text, "typedef struct { ", join("$c_type f$place; " for (place, (_, c_type)) in enumerate(fields)), "} S$index;\n",
              "static void fill_S$index(S$index *place, uint64_t *state) { ", join("fill_$(c_name(c_type))(&place->f$place, state); " for (place, (_, c_type)) in enumerate(fields)), "}\n",
              "static uint64_t mix_S$index(uint64_t sum, S$index value) { ", join("sum = mix_$(c_name(c_type))(sum, value.f$place); " for (place, (_, c_type)) in enumerate(fields)), "return sum; }\n",
              "S$index *make_$index(int64_t count) { S$index *values = calloc(2 * count, sizeof(S$index)); uint64_t state = $index; ",
              "for (int64_t i = 0; i < count; i++) fill_S$index(values + i, &state); return values; }\n",
              "uint64_t sum_$index(const S$index *values, int64_t count) { uint64_t sum = 0; for (int64_t i = 0; i < count; i++) sum = mix_S$index(sum, values[i]); return sum; }\n",
              "int64_t compare_$index(const S$index *values, int64_t count) { int64_t same = 0; for (int64_t i = 0; i < count; i++) ",
              "same += mix_S$index(0, values[i]) == mix_S$index(0, values[2 * count - 1 - i]); return same; }\n",
              "int64_t size_$index(void) { return sizeof(S$index); }\n")
        print(text, "struct S$index\n", join("    f$place::$type\n" for (place, (type, _)) in enumerate(fields)), "end\n",
              "function mix(sum::Int, value::S$index)\n", join("    sum = mix(sum, value.f$place)\n" for place in eachindex(fields)), "    return sum\nend\n", """
              function run_struct_$index(text::String)
                  values = ccall((:make_$index, STRUCTS), Ptr{S$index}, (Int,), $count)
                  sum = 0
                  for index in 1:$count
                      value = unsafe_load(values, index)
                      sum = mix(sum, value)
                      unsafe_store!(values, value, 2 * $count + 1 - index)
                  end
                  size = ccall((:size_$index, STRUCTS), Int, ())
                  last = Ptr{S$index}(Ptr{Cvoid}(values) + size * ($count - 1))
                  numbers = [sum, reinterpret(Int, ccall((:sum_$index, STRUCTS), UInt64, (Ptr{S$index}, Int), values, $count)),
                             ccall((:compare_$index, STRUCTS), Int, (Ptr{S$index}, Int), values, $count), size, mix(0, unsafe_load(last)) - mix(0, unsafe_load(values, $count))]
                  ccall((:free, LIBC), Cvoid, (Ptr{Cvoid},), values)
                  parts = String[]
                  for number in numbers
                      push!(parts, make_number_text(number))
                  end
                  return join_texts(parts, ",")
              end
              """)
    end
    return String(take!(c_text)), String(take!(text))
end

# 25 types with 40 values each: C, the language and stock Julia have the same layout and the same values of 1,000 structs.
@testset "a program and C exchange random plain structs" begin
    folder = mktempdir()
    c_text, text = write_random_structs(MersenneTwister(1), 25, 40)
    write(joinpath(folder, "structs.c"), c_text)
    library = joinpath(folder, "structs.so")
    run(`cc -shared -fPIC -o $library $(joinpath(folder, "structs.c"))`)
    program = TEXT_FUNCTIONS * "const LIBC = \"libc.so.6\"\nconst STRUCTS = \"$library\"\n" * text
    calls = ["run_struct_$index" => "" for index in 1:25]
    @test find_differences(program, calls; is_interpreted = true) == []
    results = run_calls(compile_program(program), calls)
    parts = [parse.(Int, split(result.text, ',')) for result in results]
    @test all(((sum, sum_of_c, same, size, difference),) -> sum == sum_of_c && same == 40 && difference == 0, parts)
    @test length(unique(size for (_, _, _, size, _) in parts)) > 8
end

@testset "a run that reads or writes the memory of C marks it, and a wrong address ends it" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        struct Mark
        end
        function run_wrong_read(text::String)
            return make_number_text(unsafe_load(Ptr{Int}(C_NULL + 8)))
        end
        function run_wrong_write(text::String)
            unsafe_store!(Ptr{Int}(C_NULL), 1)
            return text
        end
        function run_wrong_text(text::String)
            return unsafe_string(Ptr{UInt8}(C_NULL + 1))
        end
        # The write to the null address is a write, so the test before it stays, also in a caller that holds a copy of the function.
        function write_when(is_wrong::Bool)
            if is_wrong
                unsafe_store!(Ptr{Int}(C_NULL), 1)
            end
            return 1
        end
        function run_rare_write(text::String)
            return make_number_text(write_when(text == "write"))
        end
        function run_rare_read(text::String)
            if text == "read"
                return make_number_text(unsafe_load(Ptr{Int}(C_NULL)))
            end
            return "1"
        end
        # A value without data needs no memory. The run reaches the read and the write, so it marks them.
        function run_empty(text::String)
            unsafe_store!(Ptr{Mark}(C_NULL + 8), Mark(), 2)
            if unsafe_load(Ptr{Mark}(C_NULL + 8)) === Mark()
                return "same"
            end
            return "other"
        end
        function run_long_text(text::String)
            count = 0 - 1
            if text == "long"
                count = 9223372036854775807
            end
            return unsafe_string(Ptr{UInt8}(ccall((:calloc, LIBC), Ptr{Cvoid}, (Csize_t, Csize_t), Csize_t(1), Csize_t(8))), count)
        end
        function run_none(text::String)
            return text
        end
        """
    rare_calls = ["run_rare_write" => "write", "run_rare_read" => "read", "run_rare_write" => "", "run_rare_read" => ""]
    calls = ["run_wrong_read" => "", "run_wrong_write" => "", "run_wrong_text" => "", "run_empty" => "", "run_long_text" => "", "run_long_text" => "long", "run_none" => ""]
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        program = compile_program(text; copy_limit)
        @test [(result.outcome, result.text) for result in run_calls(program, rare_calls)] == [fill((Giulia.crashed, "signal 11"), 2); fill((Giulia.passed, "1"), 2)]
        results = run_calls(program, calls)
        @test [(result.outcome, result.text) for result in results] ==
              [fill((Giulia.crashed, "signal 11"), 3); (Giulia.passed, "same"); fill((Giulia.stopped, "the run used 1073741824 bytes of memory"), 2); (Giulia.passed, "")]
        @test [sort!(filter(startswith("unsafe_"), collect(result.used_slots))) for result in results[4:7]] ==
              [["unsafe_load", "unsafe_store!"], ["unsafe_string"], ["unsafe_string"], String[]]
    end
    questions = ask_about(text)
    @test ["unsafe_load", "unsafe_store!", "unsafe_string"] == Giulia.MEMORY_SLOTS
    @test !any(slot -> Compiler.is_c_function_pure(questions, Compiler.get_number!(questions.names, slot)), Giulia.MEMORY_SLOTS)
end

@testset "a run at level 2 ends when a method that declares reaches a write of the memory of C" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        abstract type Place end
        struct Full <: Place
            address::Ptr{Int}
        end
        struct Empty <: Place
        end
        function clear(place::Full)
            unsafe_store!(place.address, 0)
            return unsafe_load(place.address)
        end
        function clear(place::Empty)
            return 7
        end
        # Each call selects its method when the program runs, so the compiler can not say, and the declaration counts.
        function clear_purely(place::Place)
            declares(no_outside_effect)
            return clear(place)
        end
        function clear_quietly(place::Place)
            declares(reads_only)
            return clear(place)
        end
        function make_place(text::String)::Place
            if text == ""
                return Empty()
            end
            return Full(ccall((:calloc, LIBC), Ptr{Int}, (Csize_t, Csize_t), Csize_t(1), Csize_t(8)))
        end
        function run_purely(text::String)
            return make_number_text(clear_purely(make_place(text)))
        end
        function run_quietly(text::String)
            return make_number_text(clear_quietly(make_place(text)))
        end
        function run_freely(text::String)
            return make_number_text(clear_purely(Empty()) + clear(make_place(text)))
        end
        """
    calls = [name => argument for name in ("run_purely", "run_quietly", "run_freely") for argument in ("", "full")]
    ends = [(Giulia.passed, "7"), (Giulia.stopped, "`clear_purely(Place)` declares `no_outside_effect`, and its run called the function `unsafe_store!`"),
            (Giulia.passed, "7"), (Giulia.stopped, "`clear_quietly(Place)` declares `reads_only`, and its run changed the memory of the run with `unsafe_store!`"),
            (Giulia.passed, "14"), (Giulia.passed, "7")]
    for copy_limit in (100, 0)
        @test [(result.outcome, result.text) for result in run_calls(compile_program(text; copy_limit), calls)] == ends
        @test find_differences(text, calls; copy_limit) == []
    end
    # The levels 1 and 0 have no check.
    @test [result.text for result in run_calls(compile_program(text; safety_level = 1), calls)] == ["7", "0", "7", "0", "14", "7"]
end

@testset "a run at level 2 ends when a method that declares `same_result` reads the memory of C" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        abstract type Place end
        struct Full <: Place
            address::Ptr{UInt8}
        end
        struct Empty <: Place
        end
        function read_number(place::Full)
            return unsafe_load(Ptr{Int}(place.address))
        end
        function read_number(place::Empty)
            return 7
        end
        function read_size(place::Full)
            return ncodeunits(unsafe_string(place.address))
        end
        function read_size(place::Empty)
            return 7
        end
        # Each call selects its method when the program runs, so the compiler can not say, and the declaration counts.
        function read_same_number(place::Place)
            declares(same_result)
            return read_number(place)
        end
        function read_same_size(place::Place)
            declares(same_result)
            return read_size(place)
        end
        # A read is no effect outside of the program.
        function read_purely(place::Place)
            declares(no_outside_effect)
            return read_number(place) + read_size(place)
        end
        function make_place(text::String)::Place
            if text == ""
                return Empty()
            end
            return Full(ccall((:calloc, LIBC), Ptr{UInt8}, (Csize_t, Csize_t), Csize_t(1), Csize_t(8)))
        end
        function run_number(text::String)
            return make_number_text(read_same_number(make_place(text)))
        end
        function run_size(text::String)
            return make_number_text(read_same_size(make_place(text)))
        end
        function run_purely(text::String)
            return make_number_text(read_same_number(Empty()) + read_purely(make_place(text)))
        end
        """
    calls = [name => argument for name in ("run_number", "run_size", "run_purely") for argument in ("", "full")]
    broken(method, name) = (Giulia.stopped, "`$method(Place)` declares `same_result`, and its run called the function `$name`")
    ends = [(Giulia.passed, "7"), broken("read_same_number", "unsafe_load"), (Giulia.passed, "7"), broken("read_same_size", "unsafe_string"),
            (Giulia.passed, "21"), (Giulia.passed, "7")]
    for copy_limit in (100, 0)
        @test [(result.outcome, result.text) for result in run_calls(compile_program(text; copy_limit), calls)] == ends
        @test find_differences(text, calls; copy_limit) == []
    end
end

@testset "a run at level 2 counts the text of `unsafe_string` as a new value, and no struct that it reads from the memory of C" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        struct Row
            count::Cint
            next::Ptr{Row}
        end
        # A call that selects its method gives an address a box, and a struct that can change goes there as it is.
        mutable struct Memory
            rows::Ptr{Row}
        end
        abstract type Action end
        struct Load <: Action
        end
        struct Store <: Action
        end
        struct ReadText <: Action
        end
        function act!(action::Load, memory::Memory)
            return Int(unsafe_load(memory.rows, 2).count)
        end
        function act!(action::Store, memory::Memory)
            row = unsafe_load(memory.rows)
            unsafe_store!(memory.rows, Row(row.count + Cint(5), memory.rows), 2)
            return Int(unsafe_load(unsafe_load(memory.rows, 2).next, 2).count)
        end
        function act!(action::ReadText, memory::Memory)
            unsafe_store!(Ptr{UInt8}(memory.rows), UInt8(65))
            return ncodeunits(unsafe_string(Ptr{UInt8}(memory.rows)))
        end
        # The compiler does not know the method that runs, so the declaration counts.
        function act_only!(action::Action, memory::Memory)
            declares(makes_nothing)
            return act!(action, memory)
        end
        function find_action(text::String)::Action
            if text == "load"
                return Load()
            elseif text == "store"
                return Store()
            end
            return ReadText()
        end
        function run_action(text::String)
            memory = Memory(ccall((:calloc, LIBC), Ptr{Row}, (Csize_t, Csize_t), Csize_t(2), Csize_t(16)))
            return make_number_text(act_only!(find_action(text), memory))
        end
        """
    calls = ["run_action" => action for action in ("load", "store", "text")]
    ends = [(Giulia.passed, "0"), (Giulia.passed, "5"), (Giulia.stopped, "`act_only!(Action, Memory)` declares `makes_nothing`, and its run made a value")]
    for copy_limit in (100, 0)
        @test [(result.outcome, result.text) for result in run_calls(compile_program(text; copy_limit), calls)] == ends
        # Stock Julia has no check, so only the calls that keep the declaration are the same there.
        @test find_differences(text, calls[1:2]; copy_limit) == []
    end
end

@testset "a run at level 2 ends when a method that declares `no_outside_effect` reaches a C function" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        const LIBC_abs_is_pure = true
        abstract type Source end
        struct Fixed <: Source
            number::Int
        end
        struct Parent <: Source
            scale::Int
        end
        function read_source(source::Fixed)
            return source.number
        end
        function read_source(source::Parent)
            return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.scale
        end
        # The call selects its method when the program runs, so the compiler can not say, and the declaration counts.
        function sum_sources(sources::Vector{Source})
            declares(no_outside_effect)
            sum = 0
            for source in sources
                sum = sum + read_source(source)
            end
            return sum
        end
        function sum_freely(sources::Vector{Source})
            sum = 0
            for source in sources
                sum = sum + read_source(source)
            end
            return sum
        end
        function sum_twice(sources::Vector{Source})
            declares(no_outside_effect)
            return sum_freely(sources) + sum_sources(sources)
        end
        function get_size(number::Int)
            declares(no_outside_effect)
            return Int(ccall((:abs, LIBC), Int32, (Int32,), Int32(number)))
        end
        function make_sources(count::Int, scale::Int)
            sources = Source[]
            for index in 1:count
                push!(sources, Fixed(index))
            end
            if scale > 0
                push!(sources, Parent(scale))
            end
            return sources
        end
        function run_sum(text::String)
            return make_number_text(sum_sources(make_sources(3, ncodeunits(text))))
        end
        function run_free(text::String)
            return make_number_text(sum_freely(make_sources(3, ncodeunits(text))))
        end
        function run_twice(text::String)
            return make_number_text(sum_twice(make_sources(3, ncodeunits(text))))
        end
        # The declaration is not active any more after its method ends, and a C function with the pure declaration breaks none.
        function run_after(text::String)
            first = sum_sources(make_sources(3, 0))
            return make_number_text(first + sum_freely(make_sources(3, ncodeunits(text))) + get_size(0 - 4))
        end
        """
    calls = ["run_sum" => "", "run_sum" => "ab", "run_free" => "ab", "run_twice" => "", "run_twice" => "ab", "run_after" => "ab"]
    broken(method) = (Giulia.stopped, "`$method(Vector{Source})` declares `no_outside_effect`, and its run called the function `getppid`")
    # A copy of a small function brings the code of its declaration. Stock Julia has the same check.
    for copy_limit in (100, 0)
        program = compile_program(text; copy_limit)
        results = run_calls(program, calls)
        # The declaration of the method that runs is the active one: `sum_twice` reaches the C function before it calls `sum_sources`.
        @test [(result.outcome, result.text) for result in results] ==
              [(Giulia.passed, "6"), broken("sum_sources"), (Giulia.passed, "8"), (Giulia.passed, "12"), broken("sum_twice"), (Giulia.passed, "18")]
        @test find_differences(program, text, calls) == []
    end
    # The levels 1 and 0 have no check, and their code is that of a program without the declaration.
    plain = replace(text, "    declares(no_outside_effect)\n" => "")
    slots = ["sum_sources(Vector{Source})", "sum_twice(Vector{Source})", "ccall((:getppid, LIBC))", "ccall((:abs, LIBC))"]
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    for safety_level in (1, 0)
        results = run_calls(compile_program(text; safety_level), calls)
        @test [(result.outcome, result.text) for result in results] == [(Giulia.passed, text) for text in ("6", "8", "8", "12", "16", "18")]
        @test get_codes(text, safety_level) == get_codes(plain, safety_level)
    end
    # At level 2, a method that declares writes the word of the machine, and only a C function without the pure declaration reads it.
    @test (get_codes(text, 2) .== get_codes(plain, 2)) == [false, false, true, true]
    @test [contains(code, "%declaration") for code in get_codes(text, 2)] == [false, false, true, false]
    @test !any(contains("%declaration"), get_codes(text, 1))
end

@testset "a run at level 2 ends when a method that declares `same_result` reaches a C function or the number of a value that can change" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        abstract type Source end
        struct Fixed <: Source
            number::Int
        end
        struct Parent <: Source
            number::Int
        end
        mutable struct Counted <: Source
            number::Int
        end
        mutable struct Opened <: Source
            number::Int
        end
        mutable struct Watched <: Source
            number::Int
        end
        mutable struct Found <: Source
            number::Int
        end
        function read_source(source::Fixed)
            return read_open(source) + source.number
        end
        function read_source(source::Parent)
            return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.number
        end
        function read_source(source::Counted)
            return Int(objectid(source) & UInt64(0)) + source.number
        end
        function read_source(source::Opened)
            return read_open(source) + source.number
        end
        function read_source(source::Watched)
            reference = WeakRef(source)
            reference.value = source
            if reference.value === source
                return source.number
            end
            return 0
        end
        # The run finds the field by its name, and only then it knows that it reads a weak reference.
        function read_source(source::Found)
            item = make_reference(source)
            if item.value === source
                return source.number
            end
            return 0
        end
        function make_reference(source::Found)::Any
            return WeakRef(source)
        end
        # The number of a value of an open type comes from the run process.
        function read_open(source::Source)
            return Int(objectid(source) & UInt64(0))
        end
        function read_same(source::Source)
            declares(same_result)
            return read_source(source)
        end
        function read_inside(source::Source)
            declares(no_outside_effect)
            return read_source(source)
        end
        # The declaration of the caller is the stronger one, so it stays active in `read_inside`.
        function read_nested(source::Source)
            declares(same_result)
            return read_inside(source)
        end
        function make_source(kind::String)::Source
            if kind == "parent"
                return Parent(2)
            elseif kind == "counted"
                return Counted(3)
            elseif kind == "opened"
                return Opened(4)
            elseif kind == "watched"
                return Watched(5)
            elseif kind == "found"
                return Found(6)
            end
            return Fixed(1)
        end
        function run_same(kind::String)
            return make_number_text(read_same(make_source(kind)))
        end
        function run_inside(kind::String)
            return make_number_text(read_inside(make_source(kind)))
        end
        function run_nested(kind::String)
            return make_number_text(read_nested(make_source(kind)))
        end
        # The declaration is not active any more after its method ends.
        function run_after(kind::String)
            return make_number_text(read_same(Fixed(1)) + read_source(make_source(kind)))
        end
        """
    kinds = ["fixed", "parent", "counted", "opened", "watched", "found"]
    functions = ("getppid", "objectid", "objectid", "getproperty(WeakRef, :value)", "getproperty(WeakRef, :value)")
    calls = [name => kind for name in ("run_same", "run_inside", "run_nested", "run_after") for kind in kinds]
    passed(numbers...) = [(Giulia.passed, string(number)) for number in numbers]
    broken(method, functions...) = [(Giulia.stopped, "`$method(Source)` declares `same_result`, and its run called the function `$name`") for name in functions]
    of_effect = (Giulia.stopped, "`read_inside(Source)` declares `no_outside_effect`, and its run called the function `getppid`")
    # A copy of a small function brings the code of its declaration. Stock Julia has the same check.
    for copy_limit in (100, 0)
        program = compile_program(text; copy_limit)
        results = run_calls(program, calls)
        @test [(result.outcome, result.text) for result in results] ==
              [passed(1); broken("read_same", functions...); passed(1); of_effect; passed(3, 4, 5, 6);
               passed(1); broken("read_nested", functions...); passed(2, 3, 4, 5, 6, 7)]
        @test find_differences(program, text, calls) == []
    end
    for safety_level in (1, 0)
        results = run_calls(compile_program(text; safety_level), calls)
        @test [(result.outcome, result.text) for result in results] == [passed(1:6...); passed(1:6...); passed(1:6...); passed(2:7...)]
    end
end

@testset "a run at level 2 ends when a method that declares `makes_nothing` made a value and comes back" begin
    text = TEXT_FUNCTIONS * """
        abstract type Action end
        struct Read <: Action
        end
        struct Write <: Action
        end
        struct Collect <: Action
        end
        struct MakeArray <: Action
        end
        struct MakeText <: Action
        end
        struct MakeLarge <: Action
        end
        struct MakeAndCollect <: Action
        end
        struct Add <: Action
        end
        struct AddInRoom <: Action
        end
        struct Box <: Action
        end
        struct Catch <: Action
        end
        struct Refuse <: Action
        end
        struct Refused <: Exception
            numbers::Vector{Int}
        end
        mutable struct Holder
            value::Any
        end
        # A struct that can change goes to a call that selects its method as an address, and each other value gets a box there.
        mutable struct State
            numbers::Vector{Int}
            holder::Holder
        end
        function act!(action::Read, state::State)
            return state.numbers[1]
        end
        function act!(action::Write, state::State)
            state.numbers[1] = 2
            state.holder.value = nothing
            return state.numbers[1]
        end
        function act!(action::Collect, state::State)
            GC.gc()
            return state.numbers[1]
        end
        function act!(action::MakeArray, state::State)
            return length([1, 2]) + state.numbers[1]
        end
        function act!(action::MakeText, state::State)
            return ncodeunits(make_number_text(state.numbers[1]))
        end
        # A value of this size has pages of its own, and it dies before the method ends.
        function act!(action::MakeLarge, state::State)
            return length(copy(make_numbers(3000)))
        end
        # The search for free memory gives the memory of the array back before the method ends.
        function act!(action::MakeAndCollect, state::State)
            count = length([1, 2])
            GC.gc()
            return count
        end
        function act!(action::Add, state::State)
            count = length(state.numbers)
            while length(state.numbers) < 4 * count + 16
                push!(state.numbers, 1)
            end
            return state.numbers[1]
        end
        # The array has room for the element, so the run takes no memory.
        function act!(action::AddInRoom, state::State)
            pop!(state.numbers)
            push!(state.numbers, 1)
            return state.numbers[1]
        end
        function act!(action::Box, state::State)
            state.holder.value = state.numbers[1]
            return state.numbers[1]
        end
        function act!(action::Catch, state::State)
            try
                return state.numbers[100]
            catch
                return 7
            end
        end
        # With another result type, the results of all methods would get a box, because the call selects its method when the program runs.
        function act!(action::Refuse, state::State)::Int
            throw(Refused([1, 2]))
        end
        function make_numbers(count::Int)
            numbers = Int[]
            for number in 1:count
                push!(numbers, number)
            end
            return numbers
        end
        # The call of `act!` selects its method when the program runs, so the compiler can not say, and the declaration counts.
        function act_only!(action::Action, state::State)
            declares(makes_nothing)
            return act!(action, state)
        end
        function act_with_condition!(action::Action, state::State)
            requires(state.numbers[1] == 1)
            provides(result -> result < 100)
            declares(reads_only)
            declares(makes_nothing)
            return act!(action, state)
        end
        function act_two!(action::Action, state::State)
            declares(makes_nothing)
            if state.numbers[1] == 1
                return act!(action, state)
            end
            return act_only!(action, state) + 1
        end
        function describe_action(action::Read, state::State)
            return 5
        end
        function describe_action(action::Action, state::State)
            return "an action"
        end
        function has_number(action::Action, state::State)
            declares(makes_nothing)
            return describe_action(action, state) isa Int
        end
        function find_action(text::String)::Action
            actions = Action[]
            push!(actions, Read())
            push!(actions, Write())
            push!(actions, Collect())
            push!(actions, MakeArray())
            push!(actions, MakeText())
            push!(actions, MakeLarge())
            push!(actions, MakeAndCollect())
            push!(actions, Add())
            push!(actions, AddInRoom())
            push!(actions, Box())
            push!(actions, Catch())
            push!(actions, Refuse())
            return actions[ncodeunits(text) + 1]
        end
        function make_state()
            return State([1, 2], Holder(nothing))
        end
        function run_only(text::String)
            return make_number_text(act_only!(find_action(text), make_state()))
        end
        function run_condition(text::String)
            return make_number_text(act_with_condition!(find_action(text), make_state()))
        end
        function run_two(text::String)
            return make_number_text(act_two!(find_action(text), make_state()))
        end
        # The methods give an `Int` and a `String`, so the number gets a box, and the text of the program is an address.
        function run_mixed(text::String)
            if has_number(find_action(text), make_state())
                return "a number"
            end
            return "no number"
        end
        # An exception leaves the method, so the declaration says nothing about the values that the method made.
        function run_caught(text::String)
            try
                return make_number_text(act_only!(find_action(text), make_state()))
            catch exception
                if exception isa Refused
                    return make_number_text(length(exception.numbers))
                end
                return "other"
            end
        end
        # The method that declares ended before the program makes a value.
        function run_after(text::String)
            state = make_state()
            first = act_only!(Read(), state)
            return make_number_text(first + act!(find_action(text), state))
        end
        """
    kinds = [repeat("a", count) for count in 0:11]
    values = ["1", "2", "1", "3", "1", "3000", "2", "1", "1", "1", "7"]
    call_all(name) = [name => kind for kind in kinds]
    outcomes(program, name) = [(result.outcome, result.text) for result in run_calls(program, call_all(name))]
    passed(text) = (Giulia.passed, text)
    broken(method) = (Giulia.stopped, "`$method(Action, State)` declares `makes_nothing`, and its run made a value")
    refused = (Giulia.stopped, "Refused([1, 2])")
    make_value = [false, false, false, true, true, true, true, true, false, true, true]
    find_expected(method, values) = [is_made ? broken(method) : passed(value) for (is_made, value) in zip(make_value, values)]
    searches = ("each value" => ("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"), "the tests" => (),
                "none" => ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing))
    # A search for free memory changes no outcome, and a copy of a small function brings the code of its declaration.
    for copy_limit in (100, 0)
        program = compile_program(text; copy_limit)
        for (_, settings) in searches
            withenv(settings...) do
                @test outcomes(program, "run_only") == [find_expected("act_only!", values); refused]
                @test outcomes(program, "run_two") == [find_expected("act_two!", values); refused]
                @test outcomes(program, "run_caught")[end] == passed("2")
                # The declaration `reads_only` ends the run first, but not before the values are counted.
                @test [first(outcome) for outcome in outcomes(program, "run_condition")] ==
                      [index in (1,) ? Giulia.passed : Giulia.stopped for index in 1:12]
            end
        end
        @test [first(outcome) for outcome in outcomes(program, "run_after")] == [fill(Giulia.passed, 11); Giulia.stopped]
        @test outcomes(program, "run_mixed")[1:2] == [broken("has_number"), passed("no number")]
    end
    # The levels 1 and 0 have no check, and their code is that of a program without the declarations.
    plain = replace(text, r"    declares\([a-z_]*\)\n" => "")
    slots = ["act_only!(Action, State)", "act_two!(Action, State)", "act!(MakeArray, State)"]
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    for safety_level in (1, 0)
        program = compile_program(text; safety_level)
        @test outcomes(program, "run_only") == outcomes(program, "run_two") == [map(passed, values); refused]
        @test get_codes(text, safety_level) == get_codes(plain, safety_level)
    end
    @test [contains(code, "@count_memory") for code in get_codes(text, 2)] == [true, true, false]
    # Stock Julia has no check, so the calls that keep the declaration are the same there.
    kept = [name => kind for name in ("run_only", "run_two", "run_caught") for (kind, is_made) in zip(kinds, make_value) if !is_made]
    @test find_differences(text, kept) == []
end

@testset "a run at level 2 ends when a call of a method makes more bytes than the method declares" begin
    # The program whose declarations have the exact bytes and `change`. An array has 32 bytes for its count and its room, and 16 before its elements.
    write_text(change) = TEXT_FUNCTIONS * """
        struct Refused <: Exception
            numbers::Vector{Int}
        end
        function copy_numbers(numbers::Vector{Int})::Vector{Int}
            declares(makes, bytes = 8 * length(numbers) + $(48 + change))
            return copy(numbers)
        end
        # The array gets room for 8, 16 and 32 elements. The run computes the bytes before the body changes the length.
        function add_numbers!(numbers::Vector{Int}, count::Int)::Int
            declares(makes, bytes = $(80 + 144 + 272) * length(numbers) + $change)
            for number in 1:count
                push!(numbers, number)
            end
            return length(numbers)
        end
        # The array gets room for 14 elements one time. After this, it uses the places of the elements that it dropped.
        function turn_numbers!(numbers::Vector{Int}, count::Int)::Int
            declares(makes, bytes = $(16 + 14 * 8 + change))
            for number in 1:count
                push!(numbers, popfirst!(numbers))
            end
            return numbers[1]
        end
        # The variable that a closure shares has a box, which the run makes before the first statement.
        function share_total(number::Int)::Int
            declares(makes, bytes = $(16 + change))
            total = 0
            add = () -> (total = total + number)
            add()
            add()
            return total
        end
        # A condition is a part of the run of its method.
        function read_first(numbers::Vector{Int})::Int
            requires(length(copy(numbers)) > 0)
            declares(makes, bytes = 8 * length(numbers) + $(48 + change))
            return numbers[1]
        end
        function copy_twice(numbers::Vector{Int})::Int
            declares(makes, bytes = 16 * length(numbers) + $(96 + change))
            return length(copy(numbers)) + length(copy(numbers))
        end
        # An exception leaves the method, so the declaration says nothing about what the method made.
        function refuse(numbers::Vector{Int})::Int
            declares(makes, bytes = 1)
            throw(Refused(copy(numbers)))
        end
        function make_numbers(count::Int)::Vector{Int}
            numbers = Int[]
            for number in 1:count
                push!(numbers, number)
            end
            return numbers
        end
        function run_copy(text::String)
            return make_number_text(length(copy_numbers(make_numbers(ncodeunits(text)))))
        end
        # The array is the last value, so it can grow in its place.
        function run_in_place(text::String)
            return make_number_text(add_numbers!([1], 19))
        end
        # Another value stands after the array, so the array moves. The run counts the same bytes.
        function run_moved(text::String)
            numbers = [1]
            other = [2]
            return make_number_text(add_numbers!(numbers, 19) + other[1])
        end
        function run_turned(text::String)
            return make_number_text(turn_numbers!([1, 2, 3, 4, 5, 6, 7, 8], 100))
        end
        function run_shared(text::String)
            return make_number_text(share_total(4))
        end
        function run_condition(text::String)
            return make_number_text(read_first([7, 8]))
        end
        function run_twice(text::String)
            return make_number_text(copy_twice([7, 8, 9]))
        end
        function run_caught(text::String)
            try
                return make_number_text(refuse([1, 2]))
            catch exception
                if exception isa Refused
                    return make_number_text(length(exception.numbers))
                end
                return "other"
            end
        end
        """
    calls = ["run_copy" => "", "run_copy" => "abc", "run_in_place" => "", "run_moved" => "", "run_turned" => "", "run_shared" => "", "run_condition" => "", "run_twice" => "", "run_caught" => ""]
    values = [(Giulia.passed, text) for text in ("0", "3", "20", "22", "5", "8", "7", "6", "2")]
    broken(method, bytes) = (Giulia.stopped, "`$method` declares `makes`, and its run made more bytes than `$bytes`")
    # With one byte less, each call that makes the bytes ends its run.
    refused = [broken("copy_numbers(Vector{Int})", "8 * length(numbers) + 47"), broken("copy_numbers(Vector{Int})", "8 * length(numbers) + 47"),
               broken("add_numbers!(Vector{Int}, Int)", "496 * length(numbers) + -1"), broken("add_numbers!(Vector{Int}, Int)", "496 * length(numbers) + -1"),
               broken("turn_numbers!(Vector{Int}, Int)", "127"), broken("share_total(Int)", "15"), broken("read_first(Vector{Int})", "8 * length(numbers) + 47"),
               broken("copy_twice(Vector{Int})", "16 * length(numbers) + 95"), (Giulia.passed, "2")]
    get_outcomes(program) = [(result.outcome, result.text) for result in run_calls(program, calls)]
    # An array grows in its place only in a run that does not count the values between two searches.
    normal_start = Tuple(name => nothing for name in ("GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL", "GIULIA_CHECK_MEMORY"))
    searches = (("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"), (), normal_start)
    for copy_limit in (100, 0), (change, outcomes) in (0 => values, -1 => refused)
        program = compile_program(write_text(change); copy_limit)
        for settings in searches
            withenv(() -> (@test get_outcomes(program) == outcomes), settings...)
        end
    end
    # The levels 1 and 0 have no check, and their code is that of a program without the declarations.
    text = write_text(-1)
    plain = replace(text, r"    declares\(makes, [^\n]*\n" => "")
    slots = ["copy_numbers(Vector{Int})", "add_numbers!(Vector{Int}, Int)", "share_total(Int)"]
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    for safety_level in (1, 0)
        @test get_outcomes(compile_program(text; safety_level)) == values
        @test get_codes(text, safety_level) == get_codes(plain, safety_level)
    end
    @test all(contains("@count_memory"), get_codes(text, 2))
    # Stock Julia has no check.
    @test find_differences(write_text(0), calls; safety_level = 2) == []
end

@testset "a run finds a method that makes more bytes than the compiler says" begin
    text = TEXT_FUNCTIONS * """
        mutable struct Counter
            total::Int
            is_open::Bool
        end
        function make_two(number::Int)::Int
            first = Counter(number, true)
            second = Counter(number + 1, false)
            return first.total + second.total
        end
        function run_two(text::String)
            return make_number_text(make_two(ncodeunits(text)))
        end
        """
    program = ask_about(text)
    for (change, is_same) in (identity => true, (bytes -> bytes - 1) => false)
        declared_text, nothing_made, with_bytes = declare_made_bytes(program, text; change)
        @test contains(declared_text, "declares(makes, bytes = $(change(48)))") && with_bytes == 1
        @test isempty(find_differences(declared_text, ["run_two" => "a"]; safety_level = 2)) == is_same
    end
end

# A small round. The comparison `language` of `run-comparisons.jl` does the large rounds, with new seeds.
@testset "the result and the arguments hold after a call only what the summary of the method says" begin
    counts = compare_kept_objects(MersenneTwister(1), 6)
    @test counts.different == 0
    @test counts.checked >= 200 && counts.results >= 100 && counts.kept >= 20 && counts.fresh >= 20
    # The check finds a summary that misses what the result is, what it holds, or what an argument keeps.
    @test compare_kept_objects(MersenneTwister(1), 2; change! = summary -> summary.given = 0).different > 0
    @test compare_kept_objects(MersenneTwister(1), 2; change! = summary -> summary.held = 0).different > 0
    @test compare_kept_objects(MersenneTwister(1), 2; change! = summary -> foreach(empty!, (summary.keepers, summary.kept_objects))).different > 0
    # It also finds a result that is not fresh.
    @test compare_kept_objects(MersenneTwister(1), 2; change! = summary -> summary.values[Compiler.FACT_FRESH_RESULT] = Compiler.FACT_YES).different > 0
end

# A small round of the same comparison.
@testset "the calls that wait inside a call are never more than its depth, also when the depth of a method ends the run" begin
    counts = compare_call_depths(MersenneTwister(1), 10)
    @test counts.different == 0
    @test counts.exact >= 20 && counts.refused >= 5
    # The check finds a depth that is too small.
    @test compare_call_depths(MersenneTwister(1), 2; change = depth -> max(depth - 1, 0)).different > 0
end

@testset "a run at level 2 ends when more calls of a method wait inside each other than its depth" begin
    text = TEXT_FUNCTIONS * """
        const MOST_CALLS = 3
        function climb(number::Int, divisor::Int)::Int
            declares(ends, depth = MOST_CALLS)
            if number > 1
                return climb(number - 1, divisor) + 1
            end
            return div(6, divisor)
        end
        # The calls one after the other start with the whole depth again.
        function run_fitting(text::String)
            return make_number_text(climb(3, 1) + climb(3, 1) + climb(2, 1))
        end
        function run_deeper(text::String)
            return make_number_text(climb(4, 1))
        end
        # An exception leaves the calls, so they do not count any more.
        function run_caught(text::String)
            sum = 0
            for pass in 1:3
                try
                    sum = sum + climb(3, 0)
                catch
                    sum = sum + pass
                end
            end
            return make_number_text(sum + climb(3, 1))
        end
        # A task has a stack of its own, so its first call starts with the whole depth.
        function climb_apart(number::Int)::Int
            declares(ends, depth = 2)
            if number == 0
                return 0
            end
            return fetch(@async climb_apart(number - 1))::Int + 1
        end
        function run_apart(text::String)
            return make_number_text(climb_apart(5))
        end
        # Only the calls of the method with the depth count, and not those of the other method of the cycle.
        function go_first(number::Int)::Int
            declares(ends, depth = 2)
            if number == 0
                return 0
            end
            return go_second(number)
        end
        function go_second(number::Int)::Int
            return go_first(number - 1) + 1
        end
        function run_pair(text::String)
            return make_number_text(go_second(2))
        end
        function run_pair_deeper(text::String)
            return make_number_text(go_first(2))
        end
        # With the depth 1, the method never runs inside itself.
        function call_once(number::Int)::Int
            declares(ends, depth = 1)
            if number == 0
                return 5
            end
            return call_once(number - 1)
        end
        function run_once(text::String)
            return make_number_text(call_once(0))
        end
        function run_twice(text::String)
            return make_number_text(call_once(1))
        end
        """
    describe(method, depth) = "`$method` declares `ends`, and more calls of it than its depth `$depth` wait inside each other"
    calls = [name => "" for name in ("run_fitting", "run_caught", "run_apart", "run_pair", "run_once", "run_deeper", "run_pair_deeper", "run_twice")]
    texts = ["23", "14", "5", "2", "5"]
    for safety_level in (2, 1, 0)
        results = run_calls(compile_program(text; safety_level), calls)
        # The levels 1 and 0 have no check, and each call ends there too.
        stopped = safety_level == 2 ? [(Giulia.stopped, describe("climb(Int, Int)", "MOST_CALLS")), (Giulia.stopped, describe("go_first(Int)", "2")),
                                       (Giulia.stopped, describe("call_once(Int)", "1"))] : [(Giulia.passed, "9"), (Giulia.passed, "2"), (Giulia.passed, "5")]
        @test [(result.outcome, result.text) for result in results] == [[(Giulia.passed, text) for text in texts]; stopped]
    end
    @test find_differences(text, calls; safety_level = 2) == []
end

@testset "a `catch` and a `finally` make the declarations active that were active at the start of their `try`" begin
    text = TEXT_FUNCTIONS * """
        const LIBC = "libc.so.6"
        abstract type Source end
        struct Fixed <: Source
            number::Int
        end
        struct Parent <: Source
            scale::Int
        end
        struct Broken <: Source
        end
        function read_source(source::Fixed)
            return source.number
        end
        function read_source(source::Parent)
            return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.scale
        end
        function read_source(source::Broken)::Int
            throw(source)
        end
        function sum_purely(source::Source)
            declares(no_outside_effect)
            return read_source(source)
        end
        function sum_quietly(source::Source)
            declares(reads_only)
            return read_source(source)
        end
        function find_source(text::String)::Source
            if text == ""
                return Fixed(1)
            end
            return Broken()
        end
        # The `catch` runs with no active declaration.
        function run_effect(text::String)
            sum = 0
            try
                sum = sum_purely(find_source(text))
            catch
                sum = 10
            end
            return make_number_text(sum + read_source(Parent(2)))
        end
        function run_search(text::String)
            sum = 0
            try
                sum = sum_quietly(find_source(text))
            catch exception
                sum = 10
                GC.gc()
            end
            GC.gc()
            return make_number_text(sum)
        end
        # The `finally` runs with no active declaration on each way, and so does the `catch` around it.
        function run_finally(text::String)
            sum = 0
            try
                try
                    sum = sum_purely(find_source(text)) + sum_quietly(find_source(text))
                finally
                    GC.gc()
                    sum = sum + read_source(Parent(3))
                end
            catch
                sum = sum + read_source(Parent(4))
            end
            return make_number_text(sum)
        end
        # The declaration of the method with the `try` is active again in its `catch`.
        function sum_caught(source::Source, other::Source)
            declares(no_outside_effect)
            sum = 0
            try
                sum = sum_purely(source)
            catch
                sum = read_source(other)
            end
            return sum
        end
        function run_caught(text::String)
            return make_number_text(sum_caught(find_source(text), Parent(5)))
        end
        function run_caught_fixed(text::String)
            return make_number_text(sum_caught(find_source(text), Fixed(6)) + read_source(Parent(7)))
        end
        """
    names = ["run_effect", "run_search", "run_finally", "run_caught", "run_caught_fixed"]
    calls = [name => argument for name in names for argument in ("", "a")]
    passed(text) = (Giulia.passed, text)
    broken = (Giulia.stopped, "`sum_caught(Source, Source)` declares `no_outside_effect`, and its run called the function `getppid`")
    for copy_limit in (100, 0), safety_level in (2, 1, 0)
        program = compile_program(text; copy_limit, safety_level)
        results = run_calls(program, calls)
        @test [(result.outcome, result.text) for result in results] ==
              [passed("3"), passed("12"), passed("1"), passed("10"), passed("5"), passed("7"), passed("1"),
               safety_level == 2 ? broken : passed("5"), passed("8"), passed("13")]
        safety_level == 2 && @test find_differences(program, text, calls) == []
    end
    # Only the code of the level 2 keeps the declarations of a `try`.
    get_code(safety_level) = get_answer(ask_about(text; safety_level), Compiler.ASK_CODE, "run_effect(String)")
    @test get_code(1) == get_code(0) != get_code(2)
end

@testset "a throw ends the calls that it leaves, also for the measures of their methods" begin
    text = TEXT_FUNCTIONS * """
        function count_down(number::Int, fails::Bool)::Int
            declares(ends, measure = number)
            if number > 0
                return count_down(number - 1, fails)
            end
            if fails
                error("zero")
            end
            return 5
        end
        # Each call starts with a larger measure than the last call of the pass before it, which a throw left.
        function run_passes(text::String)
            sum = 0
            for number in 1:3
                try
                    sum = sum + count_down(3 * number, true)
                catch
                    sum = sum + number
                end
            end
            return make_number_text(sum + count_down(20, false))
        end
        # The throw goes through a `finally`, which makes a call with a larger measure too.
        function run_finally(text::String)
            sum = 0
            try
                try
                    sum = count_down(3, true)
                finally
                    sum = sum + count_down(9, false)
                end
            catch
                sum = sum + count_down(12, false)
            end
            return make_number_text(sum)
        end
        # The measure of the method with the `try` stays: with the step 0, the call after the `catch` has the same measure again.
        function repeat_down(number::Int, step::Int)::Int
            declares(ends, measure = number)
            if number <= 0
                return 7
            end
            sum = 0
            try
                sum = count_down(number, true) + repeat_down(number - 1, step)
            catch
                sum = 1
            end
            return sum + repeat_down(number - step, step)
        end
        function run_repeat(text::String)
            return make_number_text(repeat_down(3, 1 - ncodeunits(text)))
        end
        function divide_down(number::Int, divisor::Int)::Int
            declares(ends, measure = number)
            if number > 0
                return divide_down(number - 1, divisor)
            end
            return div(12, divisor)
        end
        # A fault that a `catch` takes leaves the calls too: here a division by zero.
        function run_fault(text::String)
            sum = 0
            for number in 1:3
                try
                    sum = sum + divide_down(3 * number, ncodeunits(text))
                catch
                    sum = sum + number
                end
            end
            return make_number_text(sum + divide_down(20, 4))
        end
        # A small method, whose code a caller could hold: each call after a `catch` has the same measure again.
        function divide_one(number::Int)
            declares(ends, measure = number)
            return div(1, number)
        end
        function run_small(text::String)
            sum = 0
            for number in 1:3
                try
                    sum = sum + divide_one(0)
                catch
                    sum = sum + number
                end
            end
            return make_number_text(sum)
        end
        """
    calls = [name => "" for name in ("run_passes", "run_finally", "run_repeat", "run_fault", "run_small")]
    passed(text) = (Giulia.passed, text)
    for safety_level in (2, 1, 0)
        results = run_calls(compile_program(text; safety_level), calls)
        @test [(result.outcome, result.text) for result in results] == [passed("11"), passed("10"), passed("10"), passed("9"), passed("6")]
    end
    broken = "`repeat_down(Int, Int)` declares `ends`, and its measure is not smaller than the measure of the call of `repeat_down(Int, Int)` that it runs in"
    result = only(run_calls(compile_program(text; safety_level = 2), ["run_repeat" => "a"]))
    @test (result.outcome, result.text) == (Giulia.stopped, broken)
    @test find_differences(text, [calls; "run_repeat" => "a"]) == []
end

@testset "a run at level 2 ends when an exception leaves a method whose declaration does not name it" begin
    text = TEXT_FUNCTIONS * """
        abstract type Failure <: Exception end
        struct NotFound <: Failure
            place::Int
        end
        struct Refused <: Exception
        end
        # Each number gives another way out: a value, a fault of the language, and values of the types of the program.
        function leave_by(way::Int)
            values = [7]
            if way == 1
                return values[way + 1]
            elseif way == 2
                throw(NotFound(way))
            elseif way == 3
                throw(Refused())
            elseif way == 4
                return div(1, way - 4)
            elseif way == 5
                error("five")
            end
            return values[1]
        end
        function leave_never(way::Int)
            declares(throws_nothing)
            return leave_by(way)
        end
        function leave_known(way::Int)
            declares(throws, Failure, BoundsError)
            return leave_by(way)
        end
        function leave_each(way::Int)
            declares(throws, Exception)
            return leave_by(way)
        end
        # The declaration of the inner method names the exception, and that of the outer one does not.
        function leave_nested(way::Int)
            declares(throws, Refused)
            return leave_known(way) + 1
        end
        function run_never(text::String)
            return make_number_text(leave_never(ncodeunits(text)))
        end
        # A `catch` takes no broken declaration, and it takes each exception that the declaration names.
        function run_known(text::String)
            try
                return make_number_text(leave_known(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        function run_each(text::String)
            try
                return make_number_text(leave_each(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        function run_nested(text::String)
            try
                return make_number_text(leave_nested(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        # A method that takes the exception itself keeps its declaration, also when it goes through a `finally` first.
        function leave_caught(way::Int)
            declares(throws_nothing)
            try
                return leave_by(way)
            catch
                return 20
            end
        end
        function leave_finally(way::Int)
            declares(throws_nothing)
            try
                try
                    return leave_by(way) + 23
                finally
                    way = 30
                end
            catch
                return way
            end
        end
        function run_inside(text::String)
            return make_number_text(leave_caught(ncodeunits(text)) + leave_finally(ncodeunits(text)))
        end
        # `rethrow()`, a `throw` of the value of a `catch`, and a `finally` throw the exception again in the method that declares.
        function throw_again(way::Int)
            declares(throws, NotFound, DivideError)
            try
                return leave_by(way)
            catch exception
                if way < 3
                    rethrow()
                end
                throw(exception)
            finally
                way = 0
            end
        end
        function run_again(text::String)
            try
                return make_number_text(throw_again(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        # An exception of a `requires` is a fault of the caller, and one of a `provides` is a fault of the method.
        function get_checked(way::Int)
            requires(way != 1)
            requires(div(6, way - 3) != 0)
            provides(result -> result != 2)
            provides(result -> div(4, result - 4) != 0)
            declares(throws_nothing)
            return way
        end
        function run_checked(text::String)
            try
                return make_number_text(get_checked(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        # After a `catch`, the run has no record of the calls that the exception left, also of a small method. So the exceptions after it are no fault of them.
        function get_place(values::Vector{Int}, index::Int)
            declares(throws, BoundsError)
            return values[index]
        end
        function run_after(text::String)
            count = ncodeunits(text)
            sum = 0
            for pass in 1:3
                try
                    sum = sum + get_place([1], pass)
                catch
                    sum = sum + 10
                end
                try
                    sum = sum + div(1, count)
                catch
                    sum = sum + 100
                end
            end
            return make_number_text(sum)
        end
        # A plain value and a union of types.
        function throw_number(way::Int)
            declares(throws, Int, Union{DivideError,NotFound})
            if way == 1
                throw(5)
            elseif way == 5
                throw("five")
            end
            return leave_by(way)
        end
        function run_number(text::String)
            try
                return make_number_text(throw_number(ncodeunits(text)))
            catch
                return "caught"
            end
        end
        """
    names = ["never", "known", "each", "nested", "inside", "again", "checked", "after", "number"]
    calls = ["run_$name" => "a"^count for name in names for count in 0:5]
    passed(text) = (Giulia.passed, text)
    breaks(method, words, exception) = (Giulia.stopped, "`$method(Int)` declares `$words`, and its run threw `$exception`")
    kinds = ["", "BoundsError", "NotFound", "Refused", "DivideError", "ErrorException"]
    # What a call gives for each way out: `value` without an exception, "caught" for an exception that the declaration names, and else the reason.
    list_outcomes(method, words, named, value) = [passed(value); [name in named ? passed("caught") : breaks(method, words, name) for name in kinds[2:end]]]
    expected = [list_outcomes("leave_never", "throws_nothing", (), "7"); list_outcomes("leave_known", "throws, Failure, BoundsError", ("BoundsError", "NotFound"), "7");
                list_outcomes("leave_each", "throws, Exception", kinds, "7");
                # The exceptions that `leave_known` lets out end the run at `leave_nested`.
                [passed("8"); [breaks("leave_nested", "throws, Refused", name) for name in kinds[2:3]]; [breaks("leave_known", "throws, Failure, BoundsError", name) for name in kinds[4:end]]];
                passed("37"); fill(passed("50"), 5); list_outcomes("throw_again", "throws, NotFound, DivideError", ("NotFound", "DivideError"), "7");
                passed("0"); passed("caught"); breaks("get_checked", "throws_nothing", "ConditionError"); passed("caught"); breaks("get_checked", "throws_nothing", "DivideError"); passed("5");
                passed("321"); passed("24"); fill(passed("21"), 4);
                passed("7"); passed("caught"); passed("caught"); breaks("throw_number", "throws, Int, Union{DivideError,NotFound}", "Refused"); passed("caught");
                breaks("throw_number", "throws, Int, Union{DivideError,NotFound}", "String")]
    for copy_limit in (100, 0)
        results = run_calls(compile_program(text; copy_limit, safety_level = 2), calls)
        for (call, result, outcome) in zip(calls, results, expected)
            @test (call, (result.outcome, result.text)) == (call, outcome)
        end
    end
    @test find_differences(text, calls) == []
    # The code at the levels 1 and 0 is that of the program without the declarations, so an exception leaves each method.
    plain = replace(text, r"    declares\([^\n]*\)\n" => "")
    # The code of a `try` has the number of its node, which each statement before it changes.
    slots = filter(slot -> endswith(slot, ')') && !(first(split(slot, '(')) in ("leave_caught", "leave_finally", "throw_again")), get_slots(ask_about(text)))
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    for safety_level in (1, 0)
        @test get_codes(text, safety_level) == get_codes(plain, safety_level)
    end
    results = run_calls(compile_program(text; safety_level = 1), ["run_nested" => "a", "run_never" => "aaaaa"])
    @test [(result.outcome, result.text) for result in results] == [passed("caught"), (Giulia.stopped, "five")]
end

@testset "a full stack leaves each method, also one that declares that it throws nothing" begin
    text = TEXT_FUNCTIONS * """
        function dig(depth::Int)::Int
            return dig(depth + 1) + div(dig(depth + 2), depth)
        end
        function dig_quietly(depth::Int)
            declares(throws_nothing)
            return dig(depth)
        end
        function run_caught(text::String)
            sum = 0
            for pass in 1:2
                try
                    sum = sum + dig_quietly(1)
                catch
                    sum = sum + 1
                end
                # The run has no record of the calls that the full stack left.
                try
                    sum = sum + div(1, ncodeunits(text))
                catch
                    sum = sum + 10
                end
            end
            return make_number_text(sum)
        end
        # The `finally` throws the exception again.
        function dig_finally(depth::Int)
            declares(throws, BoundsError)
            try
                return dig(depth)
            finally
                depth = 0
            end
        end
        function run_finally(text::String)
            try
                return make_number_text(dig_finally(1))
            catch
                return "caught"
            end
        end
        function run_alone(text::String)
            return make_number_text(dig_quietly(1))
        end
        """
    results = run_calls(compile_program(text; safety_level = 2), ["run_caught" => "", "run_finally" => "", "run_alone" => ""])
    @test [(result.outcome, result.text) for result in results] ==
          [(Giulia.passed, "22"), (Giulia.passed, "caught"), (Giulia.stack_full, "the stack is full")]
end

@testset "the measures of more methods than the machine has groups stay apart" begin
    # 70 methods in one cycle of calls, one with a depth and each other one with a measure. The machine has 64 words for the records of the measures, so some of the methods share a word,
    # and the walk to the record of a method passes the records of the others.
    make_method(index) = """
        function m$index(number::Int, step::Int, factor::Int)::Int
            declares(ends, $(index == 20 ? "depth = 3" : index == 35 ? "measure = number * factor" : "measure = number"))
            if number <= 0
                return 0
            end
            return 1 + m$(index + 1)(number, step, factor)
        end
        """
    text = TEXT_FUNCTIONS * join(make_method.(1:69)) * """
        function m70(number::Int, step::Int, factor::Int)::Int
            declares(ends, measure = number)
            return m1(number - step, step, factor)
        end
        function run_right(text::String)
            return make_number_text(m1(3, 1, 1))
        end
        function run_same_number(text::String)
            return make_number_text(m1(3, 0, 1))
        end
        function run_same_measure(text::String)
            return make_number_text(m1(3, 1, 0))
        end
        function run_deeper(text::String)
            return make_number_text(m1(4, 1, 1))
        end
        """
    describe(name) = "`$name(Int, Int, Int)` declares `ends`, and its measure is not smaller than the measure of the call of `$name(Int, Int, Int)` that it runs in"
    results = run_calls(compile_program(text; safety_level = 2), [name => "" for name in ("run_right", "run_same_number", "run_same_measure", "run_deeper")])
    # The methods in the middle of the cycle find their records behind those of the 69 others.
    deeper = "`m20(Int, Int, Int)` declares `ends`, and more calls of it than its depth `3` wait inside each other"
    @test [(result.outcome, result.text) for result in results] ==
          [(Giulia.passed, "207"), (Giulia.stopped, describe("m1")), (Giulia.stopped, describe("m35")), (Giulia.stopped, deeper)]
end

@testset "a run at level 2 ends when a method that declares what it changes writes more" begin
    text = TEXT_FUNCTIONS * """
        abstract type Action end
        struct Keep <: Action
            step::Int
        end
        struct ChangeNumbers <: Action
            step::Int
        end
        struct ChangeTotal <: Action
            step::Int
        end
        struct ChangeCalls <: Action
            step::Int
        end
        struct Collect <: Action
            step::Int
        end
        struct Identify <: Action
            step::Int
        end
        struct PushPop <: Action
            step::Int
        end
        mutable struct Counter
            total::Int
            calls::Int
        end
        struct Holder
            numbers::Vector{Int}
        end
        function act!(action::Keep, numbers::Vector{Int}, counter::Counter)
            return numbers[1] + counter.total
        end
        function act!(action::ChangeNumbers, numbers::Vector{Int}, counter::Counter)
            numbers[1] = numbers[1] + action.step
            return numbers[1] + counter.total
        end
        function act!(action::ChangeTotal, numbers::Vector{Int}, counter::Counter)
            counter.total = counter.total + action.step
            return numbers[1] + counter.total
        end
        function act!(action::ChangeCalls, numbers::Vector{Int}, counter::Counter)
            counter.calls = counter.calls + action.step
            return numbers[1] + counter.total
        end
        function act!(action::Collect, numbers::Vector{Int}, counter::Counter)
            GC.gc()
            return numbers[1] + counter.total
        end
        function act!(action::Identify, numbers::Vector{Int}, counter::Counter)
            if objectid(counter) == objectid(numbers)
                return 0
            end
            return numbers[1] + counter.total
        end
        # The content at the end is that of the start.
        function act!(action::PushPop, numbers::Vector{Int}, counter::Counter)
            push!(numbers, action.step)
            return pop!(numbers) - action.step + numbers[1] + counter.total
        end
        # The call of `act!` selects its method when the program runs, so the compiler can not say, and each declaration counts.
        function read_all(action::Action, numbers::Vector{Int}, counter::Counter)
            declares(reads_only)
            return act!(action, numbers, counter)
        end
        function count_all!(action::Action, numbers::Vector{Int}, counter::Counter)
            declares(writes, counter)
            return act!(action, numbers, counter)
        end
        function total_all!(action::Action, numbers::Vector{Int}, counter::Counter)
            declares(writes, Counter.total)
            return act!(action, numbers, counter)
        end
        function read_holder(action::Action, holder::Holder, counter::Counter)
            declares(reads_only)
            return act!(action, holder.numbers, counter)
        end
        function read_open(action::Action, value::Any, counter::Union{Nothing, Counter})
            declares(reads_only)
            if value isa Vector{Int}
                if counter isa Counter
                    return act!(action, value, counter)
                end
            end
            return 0
        end
        function count_other!(action::Action, numbers::Vector{Int}, counter::Counter, other::Counter)
            declares(writes, counter)
            return act!(action, numbers, other) + counter.calls
        end
        # The variable of the argument gets a new array, and the method changes only this one.
        function read_new(action::Action, numbers::Vector{Int}, counter::Counter)
            declares(reads_only)
            numbers = [7, 8]
            return act!(action, numbers, counter)
        end
        function find_action(text::String)
            actions = Action[]
            push!(actions, Keep(1))
            push!(actions, ChangeNumbers(1))
            push!(actions, ChangeTotal(1))
            push!(actions, ChangeCalls(1))
            push!(actions, Collect(1))
            push!(actions, Identify(1))
            push!(actions, PushPop(1))
            return actions[ncodeunits(text) + 1]
        end
        function run_read(text::String)
            return make_number_text(read_all(find_action(text), [1, 2], Counter(0, 0)))
        end
        function run_count(text::String)
            return make_number_text(count_all!(find_action(text), [1, 2], Counter(0, 0)))
        end
        function run_total(text::String)
            return make_number_text(total_all!(find_action(text), [1, 2], Counter(0, 0)))
        end
        function run_holder(text::String)
            return make_number_text(read_holder(find_action(text), Holder([1, 2]), Counter(0, 0)))
        end
        function run_open(text::String)
            return make_number_text(read_open(find_action(text), [1, 2], Counter(0, 0)))
        end
        # The declared argument and the other argument are one object, so the declaration has each change of it.
        function run_shared(text::String)
            counter = Counter(0, 0)
            return make_number_text(count_other!(find_action(text), [1, 2], counter, counter))
        end
        function run_apart(text::String)
            return make_number_text(count_other!(find_action(text), [1, 2], Counter(0, 0), Counter(0, 0)))
        end
        function run_new(text::String)
            return make_number_text(read_new(find_action(text), [1, 2], Counter(0, 0)))
        end
        # The declaration is not active any more after its method ends.
        function run_after(text::String)
            first = read_all(find_action(text), [1, 2], Counter(0, 0))
            GC.gc()
            return make_number_text(first)
        end
        """
    calls = ["run_read" => "", "run_read" => "a", "run_read" => "ab", "run_read" => "abc", "run_read" => "abcd", "run_read" => "abcde",
             "run_read" => "abcdef", "run_count" => "", "run_count" => "a", "run_count" => "ab", "run_count" => "abc", "run_count" => "abcd",
             "run_total" => "a", "run_total" => "ab", "run_total" => "abc", "run_holder" => "", "run_holder" => "a", "run_open" => "",
             "run_open" => "a", "run_open" => "ab", "run_shared" => "ab", "run_apart" => "ab", "run_new" => "a", "run_after" => ""]
    passed(text) = (Giulia.passed, text)
    changed(method, word, argument) = (Giulia.stopped, "`$method` declares `$word`, and its run changed the argument `$argument`" *
                                                        (word == "writes" ? " at a place that the declaration does not name" : ""))
    called(method, word, name) = (Giulia.stopped, "`$method` declares `$word`, and its run changed the memory of the run with `$name`")
    read_all, count_all = "read_all(Action, Vector{Int}, Counter)", "count_all!(Action, Vector{Int}, Counter)"
    total_all, read_open = "total_all!(Action, Vector{Int}, Counter)", "read_open(Action, Any, Union{Nothing,Counter})"
    expected = [passed("1"), changed(read_all, "reads_only", "numbers"), changed(read_all, "reads_only", "counter"),
                changed(read_all, "reads_only", "counter"), called(read_all, "reads_only", "GC.gc"), called(read_all, "reads_only", "objectid"),
                passed("1"), passed("1"), changed(count_all, "writes", "numbers"), passed("2"), passed("1"), called(count_all, "writes", "GC.gc"),
                changed(total_all, "writes", "numbers"), passed("2"), changed(total_all, "writes", "counter"), passed("1"),
                changed("read_holder(Action, Holder, Counter)", "reads_only", "holder"), passed("1"), changed(read_open, "reads_only", "value"),
                changed(read_open, "reads_only", "counter"), passed("2"),
                changed("count_other!(Action, Vector{Int}, Counter, Counter)", "writes", "other"), passed("8"), passed("1")]
    # A copy of a small function brings the code of its declaration. Stock Julia has the same check.
    for copy_limit in (100, 0)
        program = compile_program(text; copy_limit)
        results = run_calls(program, calls)
        @test [(result.outcome, result.text) for result in results] == expected
        @test find_differences(program, text, calls) == []
    end
    # The levels 1 and 0 have no check, and their code is that of a program without the declarations.
    plain = replace(text, r"    declares\([a-zA-Z_., ]*\)\n" => "")
    slots = [read_all, count_all, total_all, "act!(ChangeNumbers, Vector{Int}, Counter)"]
    get_codes(text, safety_level) = (questions = ask_about(text; safety_level); [get_answer(questions, Compiler.ASK_CODE, slot) for slot in slots])
    values = ["1", "2", "2", "1", "1", "1", "1", "1", "2", "2", "1", "1", "2", "2", "1", "1", "2", "1", "2", "2", "2", "2", "8", "1"]
    for safety_level in (1, 0)
        results = run_calls(compile_program(text; safety_level), calls)
        @test [(result.outcome, result.text) for result in results] == map(passed, values)
        @test get_codes(text, safety_level) == get_codes(plain, safety_level)
    end
    # At level 2, only a method that declares asks the machine for the number of a content.
    @test (get_codes(text, 2) .== get_codes(plain, 2)) == [false, false, false, true]
    @test [contains(code, "@compute_content") for code in get_codes(text, 2)] == [true, true, true, false]
    @test !any(contains("@compute_content"), get_codes(text, 1))
end

@testset "the number of a content reads each kind of value, and it does not depend on an address" begin
    text = TEXT_FUNCTIONS * """
        abstract type Action end
        struct Point
            x::Int
            names::Vector{String}
        end
        mutable struct Node
            name::String
            next::Union{Nothing, Node}
            rows::Vector{Vector{Int}}
            value::Any
            kind::Symbol
            weight::Float64
            is_open::Bool
            letter::Char
            point::Point
        end
        struct Keep <: Action
            count::Int
        end
        struct SetName <: Action
            target::Node
        end
        struct PushRow <: Action
            row::Vector{Int}
        end
        struct SetText <: Action
            names::Vector{String}
        end
        struct SetValue <: Action
            target::Node
        end
        struct Rebox <: Action
            target::Node
        end
        struct SetKind <: Action
            target::Node
        end
        struct SetWeight <: Action
            target::Node
        end
        struct SetLetter <: Action
            target::Node
        end
        struct Cut <: Action
            target::Node
        end
        # This method makes many values, so a search of the memory moves the values of the node between the start and the end of its caller.
        function apply!(action::Keep)
            sum = 0
            for index in 1:action.count
                numbers = [index, index + 1]
                sum = sum + length(numbers)
            end
            return sum
        end
        function apply!(action::SetName)
            action.target.name = "other"
            return 1
        end
        function apply!(action::PushRow)
            push!(action.row, 9)
            return 1
        end
        function apply!(action::SetText)
            action.names[1] = "other"
            return 1
        end
        function apply!(action::SetValue)
            action.target.value = 5
            return 1
        end
        # The field gets the content of before in a new box.
        function apply!(action::Rebox)
            action.target.value = Point(action.target.point.x, action.target.point.names)
            return 1
        end
        function apply!(action::SetKind)
            action.target.kind = :other
            return 1
        end
        function apply!(action::SetWeight)
            action.target.weight = 0.0 - action.target.weight
            return 1
        end
        function apply!(action::SetLetter)
            action.target.letter = 'z'
            action.target.is_open = !action.target.is_open
            return 1
        end
        function apply!(action::Cut)
            action.target.next = nothing
            return 1
        end
        # The node comes before the action, so a fault that names the node shows that the walk from the node found the change.
        function read_node(node::Node, action::Action)
            declares(reads_only)
            return apply!(action)
        end
        # Two nodes that hold each other, with each kind of value.
        function make_node()
            names = ["a", "b"]
            inner = Node("inner", nothing, Vector{Int}[], 4, :leaf, 1.5, true, 'b', Point(2, names))
            push!(inner.rows, [1, 2])
            push!(inner.rows, [3])
            node = Node("outer", inner, Vector{Int}[], Point(1, names), :root, 0.0, false, 'a', Point(1, names))
            inner.next = node
            return node
        end
        function find_inner(node::Node)
            next = node.next
            if next isa Node
                return next
            end
            return node
        end
        function find_action(node::Node, text::String)
            inner = find_inner(node)
            actions = Action[]
            push!(actions, Keep(40))
            push!(actions, SetName(inner))
            push!(actions, PushRow(inner.rows[2]))
            push!(actions, SetText(inner.point.names))
            push!(actions, SetValue(inner))
            push!(actions, Rebox(node))
            push!(actions, SetKind(inner))
            push!(actions, SetWeight(inner))
            push!(actions, SetLetter(inner))
            push!(actions, Cut(inner))
            return actions[ncodeunits(text) + 1]
        end
        function run_node(text::String)
            node = make_node()
            return make_number_text(read_node(node, find_action(node, text)))
        end
        """
    calls = ["run_node" => "a"^count for count in 0:9]
    changed = (Giulia.stopped, "`read_node(Node, Action)` declares `reads_only`, and its run changed the argument `node`")
    expected = [(Giulia.passed, "80"), changed, changed, changed, changed, (Giulia.passed, "1"), changed, changed, changed, changed]
    program = compile_program(text)
    # Each setting of the memory gives the same: with no search, and with a search that moves each value at each new value.
    for (_, settings) in MEMORY_SETTINGS
        results = withenv(() -> run_calls(program, calls), settings...)
        @test [(result.outcome, result.text) for result in results] == expected
    end
    @test find_differences(text, calls) == []
end
