# The forms `@label again` and `@goto again`. Stock Julia runs the same programs.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")
using Random: Xoshiro

const JUMP_PROGRAM = """
    struct Leaf
        value::Int
    end
    mutable struct Counter
        count::Int
    end
    function note!(notes::Vector{String}, text::String)::String
        push!(notes, text)
        return text
    end
    function stop_with(text::String)
        error(text)
    end

    # A jump into another branch of the same `if`, as in the parser of Julia.
    function read_kind(kind::Int, leads::Bool)
        text = ""
        if kind == 1
            leads && @goto is_operator
            text = "name"
        elseif kind == 2
            @label is_operator
            text = string("operator ", kind)
        else
            text = "other"
        end
        return text
    end
    function run_branches(text::String)
        parts = String[]
        for kind in 1:3
            push!(parts, read_kind(kind, true))
            push!(parts, read_kind(kind, false))
        end
        return join_texts(parts, ", ")
    end

    # A jump back is a loop.
    function count_steps(first::Int)
        number = first
        steps = 0
        @label again
        if number != 1
            number = number % 2 == 0 ? div(number, 2) : 3 * number + 1
            steps += 1
            @goto again
        end
        return steps
    end
    function sum_up(count::Int)
        sum = 0
        @goto check
        @label next
        sum += count
        count -= 1
        @label check
        count > 0 && @goto next
        return sum
    end
    function run_loops(text::String)
        return string(count_steps(27), " ", sum_up(ncodeunits(text)), " ", sum_up(10))
    end

    # A jump out of loops, and one to the end of a pass.
    function find_pair(items::Vector{Int}, sum::Int)
        first = 0
        second = 0
        for item in items
            for other in items
                if item + other == sum
                    first = item
                    second = other
                    @goto found
                end
            end
        end
        return "no pair"
        @label found
        return string(first, " and ", second)
    end
    function skip_rows(rows::Vector{Vector{Int}})
        sum = 0
        for row in rows
            for item in row
                item < 0 && @goto next_row
                sum += item
            end
            sum *= 10
            @label next_row
            sum += 1
        end
        return sum
    end
    function run_nested(text::String)
        return string(find_pair([1, 5, 7, 9], 12), " ", find_pair([1, 5], 100), " ", skip_rows([[1, 2], [3, -1, 5], Int[], [4]]))
    end

    # A jump out of the parts of a `try`.
    function open_door(tries::Int)
        notes = String[]
        count = 0
        @label again
        count += 1
        try
            note!(notes, string("try ", count))
            count < tries && stop_with("closed")
            note!(notes, "open")
        catch exception
            note!(notes, exception.msg)
            count < 5 && @goto again
            note!(notes, "never")
        end
        return join_texts(notes, ", ")
    end
    function leave_both(count::Int)
        notes = String[]
        for index in 1:3
            try
                try
                    index == count && @goto done
                    note!(notes, string(index))
                    index == 2 && stop_with("two")
                catch
                    note!(notes, "catch")
                    count == 7 && @goto done
                    stop_with("again")
                end
            catch exception
                count == 8 && @goto next_pass
                note!(notes, exception.msg)
            end
            note!(notes, "pass")
            @label next_pass
        end
        note!(notes, "end")
        @label done
        try
            stop_with("after")
        catch exception
            note!(notes, exception.msg)
        end
        return join_texts(notes, ", ")
    end
    # A jump inside of a `try` with a `finally`, which runs one time behind all the passes.
    function count_down_with_end(count::Int, stops::Bool)
        notes = String[]
        rest = count
        try
            try
                @label next
                note!(notes, string(rest))
                rest -= 1
                rest == 1 && stops && stop_with("stop")
                rest == 5 && return string("early ", join_texts(notes, ","))
                rest > 0 && @goto next
            finally
                note!(notes, "finally")
            end
        catch exception
            note!(notes, exception.msg)
        end
        return join_texts(notes, ", ")
    end
    function run_tries(text::String)
        return join_texts([open_door(1), open_door(3), open_door(9), leave_both(1), leave_both(2), leave_both(7), leave_both(8), leave_both(9), count_down_with_end(3, false), count_down_with_end(3, true), count_down_with_end(7, false)], "; ")
    end

    # The type of a variable at a label is that of all the paths to it.
    function describe_item(item::Union{Nothing,Int,String})
        size = 0
        if item === nothing
            item = 7
            @goto number
        elseif item isa String
            size = ncodeunits(item)
            size > 3 && @goto text
            item = size
            @label number
            return string("number ", item + 1)
        end
        return "a number"
        @label text
        return string("text ", item, size)
    end
    function find_last(first::Union{Nothing,Int})
        value = first
        steps = 0
        value === nothing && return "nothing"
        @label again
        steps += 1
        if value === nothing
            return string("end after ", steps)
        elseif value > 3
            value = value - 2
            @goto again
        end
        value = nothing
        @goto again
    end
    function change_type(count::Int)
        value::Union{Nothing,Int,String} = nothing
        @label again
        if value === nothing
            value = count
            @goto again
        elseif value isa Int
            value > 2 && return string("int ", value)
            value = "text"
            @goto again
        end
        return string(value, "!")
    end
    # In the code for one type, a label can stand in a branch that this type never takes.
    function name_value(value::T, jumps::Bool) where {T}
        if value isa Int
            jumps && @goto shared
            return "int"
        elseif value isa String
            return "string"
        else
            @label shared
            return string("shared ", value isa Int)
        end
    end
    function name_only_behind(value::T) where {T}
        text = "start"
        if value isa Int
            text = "int"
            @goto done
        else
            text = "other"
        end
        @label done
        return text
    end
    function run_types(text::String)
        parts = [describe_item(nothing), describe_item(4), describe_item(text), describe_item("longer"), find_last(nothing), find_last(8), change_type(1), change_type(5),
                 name_value(1, true), name_value(1, false), name_value(text, true), name_value(1.5, true), name_only_behind(1), name_only_behind(text)]
        return join_texts(parts, "; ")
    end

    # A jump out of a value, and labels in a `let` and in a closure.
    function find_price(count::Int)
        price = if count == 0
            @goto free
        elseif count > 5
            count * 2
        else
            count > 3 && @goto free
            count
        end
        return string("price ", price)
        @label free
        return "free"
    end
    function run_scopes(text::String)
        parts = String[]
        for index in 0:6
            push!(parts, find_price(index))
        end
        let count = 3
            @label again
            push!(parts, string(count))
            count -= 1
            count > 0 && @goto again
        end
        halve = function (number::Int)
            steps = 0
            @label again
            number <= 1 && return steps
            number = div(number, 2)
            steps += 1
            @goto again
        end
        push!(parts, string(halve(100), halve(1)))
        return join_texts(parts, " ")
    end

    # A closure behind a label, and a variable that gets another value behind a jump back.
    function keep_closures(count::Int)
        makers = Any[]
        number = 0
        @label again
        number += 1
        push!(makers, () -> number)
        own = number * 10
        push!(makers, () -> own)
        number < count && @goto again
        values = Any[]
        for maker in makers
            push!(values, maker())
        end
        return string(values)
    end
    function keep_later_value(count::Int)
        makers = Any[]
        round = 0
        @label outer
        round += 1
        own = round * 100
        @label inner
        push!(makers, () -> own)
        length(makers) % 2 == 1 && @goto inner
        round < count && @goto outer
        values = Any[]
        for maker in makers
            push!(values, maker())
        end
        return string(values)
    end
    function count_by_closure(count::Int)
        counter = Counter(0)
        total = 0
        add = value -> (total += value; counter.count += 1; total)
        @label again
        add(count)
        count -= 1
        count > 0 && @goto again
        return string(total, " ", counter.count)
    end
    function run_closures(text::String)
        return string(keep_closures(3), keep_later_value(3), count_by_closure(4))
    end

    # A label without a jump, two jumps to one label, a label with the name of a variable, and a jump in a function without a value.
    function sort_three(first::Int, second::Int, third::Int)
        @label start
        @label first
        if first > second
            first, second = second, first
            @goto first
        end
        if second > third
            second, third = third, second
            @goto first
        end
        return string(first, second, third)
    end
    function fill_list!(list::Vector{Int}, count::Int)
        count == 0 && @goto done
        count == 9 && @goto done
        push!(list, count)
        count > 1 ? (@goto more) : push!(list, 0)
        return
        @label more
        push!(list, -count)
        @label done
        push!(list, 100)
        return
    end
    function run_small(text::String)
        list = Int[]
        for count in (0, 1, 2, 9)
            fill_list!(list, count)
        end
        return string(sort_three(3, 2, 1), sort_three(2, 3, 1), sort_three(1, 2, 3), list)
    end

    # A jump over the first value of a variable. A read without a value throws an `UndefVarError`.
    function describe_fault(action, count::Int)
        try
            return string(action(count))
        catch exception
            exception isa UndefVarError || rethrow()
            return string("no ", exception.var, " ", exception.scope)
        end
    end
    function skip_value(count::Int)
        count > 1 && @goto done
        size = 3 * count
        @label done
        return size
    end
    function skip_written_type(count::Int)
        count > 1 && @goto done
        size::Union{Int,String} = "small"
        count == 1 && (size = count)
        @label done
        return size
    end
    function skip_two(count::Int)
        count > 1 && @goto done
        first = second = count + 5
        @label done
        return @isdefined(second) ? first + second : -1
    end
    function skip_function(count::Int)
        count > 1 && @goto done
        add(number) = number + count
        @label done
        return add(10)
    end
    function skip_shared(count::Int)
        read_size = () -> size
        count > 1 && @goto done
        size = count
        count == 1 && (size = 20)
        @label done
        return read_size()
    end
    # The jump from behind the label comes without the value that the paths before the label give.
    function come_back_without(count::Int)
        text = "start"
        count > 2 && @goto behind
        size = count * 10
        @label show
        text = string(text, @isdefined(size) ? " size" : " none")
        count < 3 && return string(text, size)
        size = 7
        count = 1
        @label behind
        count > 3 && return string(text, size)
        count -= 1
        @goto show
    end
    # The read stands in the text before the value.
    function read_before(count::Int)
        text = ""
        @label again
        count > 2 && return string(text, late)
        text = string(text, @isdefined(late) ? string(late) : "none", ",")
        count += 1
        count == 2 && (late = count)
        @goto again
    end
    function come_back_in_closure(count::Int)
        action = function (number::Int)
            number > 1 && @goto behind
            size = number
            @label show
            number > 5 && return size
            @label behind
            number += 5
            @goto show
        end
        return action(count)
    end
    function skip_in_pass(count::Int)
        text = ""
        for index in 1:4
            index % count == 0 && @goto show
            size = index
            @label show
            text = string(text, @isdefined(size) ? string(size) : "none", ",")
            index == 3 && @goto done
            size = 100
        end
        text = "all"
        @label done
        return string(text, @isdefined(text))
    end
    function skip_in_try(count::Int)
        text = ""
        try
            count > 1 && @goto show
            size = count
            @label show
            text = string("size ", size)
        catch exception
            exception isa UndefVarError || rethrow()
            text = string("no ", exception.var)
            count == 2 && @goto done
            other = "other"
        end
        text = string(text, "!")
        @label done
        return @isdefined(other) ? text : string(text, "?")
    end
    # The `finally` reads a variable that a jump in its `try` left without a value.
    function skip_before_finally(count::Int)
        local size
        text = ""
        try
            count > 1 && @goto show
            size = count
            @label show
            count > 2 && return string("size ", size)
        finally
            text = @isdefined(size) ? "set" : "unset"
            count == 3 && print(text)
        end
        return text
    end
    function skip_in_let(count::Int)
        let size
            count > 1 && @goto show
            size = count
            @label show
            return size
        end
    end
    const LATE_ACTIONS = Any[skip_value, skip_written_type, skip_two, skip_function, skip_shared, come_back_without, read_before, come_back_in_closure, skip_in_pass, skip_in_try, skip_before_finally, skip_in_let]
    function run_late(text::String)
        parts = String[]
        for action in LATE_ACTIONS
            for count in 1:4
                push!(parts, describe_fault(action, count))
            end
        end
        return join_texts(parts, ", ")
    end
"""

const JUMP_CALLS = ["run_branches", "run_loops", "run_nested", "run_tries", "run_types", "run_scopes", "run_closures", "run_small", "run_late"]

@testset "a label and a jump work as in stock Julia" begin
    for is_direct in (false, true)
        program = compile_program(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, JUMP_PROGRAM); is_direct)
        differences = find_differences(program, TEXT_FUNCTIONS * JUMP_PROGRAM, [name => text for name in JUMP_CALLS for text in ("", "abc")])
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
    end
end

# ---------------------------------------------------------------------------------------------------------------------- the reader and the printer

const LABEL_BODIES = ["@goto a\n@label a", "@label a\nb && @goto a", "b || @goto a\nc()\n@label a", "b ? (@goto a) : c()\n@label a", "b ? @goto(a) : c()", "if b\n@goto a\nelse\n@label a\nend", "@label a; c(); @goto a",
                      "while b\nb && c() && @goto a\n@label a\nend", "x -> begin\n@label a\n@goto a\nend", "@goto a # a comment\n@label a # another one", "(@goto a)\n@label a", "@label a b", "@label", "@goto", "@goto 1", "@label(a)",
                      "@label\na", "@goto a, b", "if b @goto a end\n@label a", "if b; @label a end\n@goto a", "@label a\n\n@label c\nb && @goto c"]

@testset "a label and a jump have the tree of Julia" begin
    texts = ["function f(b)\n$body\nend" for body in LABEL_BODIES]
    @test compare_readers(texts).different == 0
    @test compare_readers(texts).accepted > 10
end

@testset "the print of a label and of a jump reads back" begin
    text = "function f(count::Int)\n    @label again\n    count > 9 && @goto done\n    count > 5 || @goto done\n    count > 6 ? (@goto done) : print(count)\n    if count > 7\n        @goto again\n    end\n    @label done\nend\n"
    printed = Compiler.print_definitions(read_text(text))
    @test printed == text
end

read_refusal(body) = find_messages("function run(text::String, count::Int)\n$body\nend\n")

@testset "a label and a jump at a wrong place are errors" begin
    label_place = "a `@label` is a statement of a function, and stands in no block that gives a value"
    goto_place = "no loop, no `let` and no part of a `try` starts with a jump into it; put the label before it, or the `@goto` into the same one"
    before_finally = "no jump leaves a `try` or a `catch` with a `finally`; put the label into the same part"
    finally_place = "a `finally` block runs to its end, so that it does not hide an exception"
    refusals = [
        "@goto a" => ["`@goto a`: the function has no label a"],
        "@label a\n@label a" => ["`@label a`: the function has another label a"],
        "size = begin\n@label a\n1\nend\nreturn size" => ["`@label a`: $label_place"],
        "@goto a\nfor index in 1:3\n@label a\nend" => ["`@goto a`: $goto_place", "`for index in 1:3`: this can never run, because no path before it continues"],
        "while count > 3\ncount -= 1\n@label a\nend\n@goto a" => ["`@goto a`: $goto_place"],
        "@goto a\nlet size = 3\n@label a\nend" => ["`@goto a`: $goto_place", "`let size = 3`: this can never run, because no path before it continues"],
        "try\n@goto a\ncatch\n@label a\nend" => ["`@goto a`: $goto_place"],
        "try\nprint(text)\nfinally\n@goto a\nend\n@label a" => ["`@goto a`: $finally_place"],
        "try\nprint(text)\nfinally\n@label a\ncount > 1 && @goto a\nend" => ["`@label a`: a `finally` block has no `@label`, as in Julia; write a loop"],
        "try\ncount > 1 && @goto a\nfinally\nprint(text)\nend\n@label a" => ["`@goto a`: $before_finally"],
        "@label a\ntry\nprint(text)\ncatch\ncount > 1 && @goto a\nfinally\nprint(text)\nend" => ["`@goto a`: $before_finally"],
        "sizes = Int[(count > 1 && @goto a; index) for index in 1:3]\n@label a" => ["`@goto a`: a list from a rule holds no `return`, and no `break` and no `continue` of a loop around it; write a loop with `push!`"],
        "size = () -> begin\n@goto a\nend\n@label a" => ["`@goto a`: the function has no label a"],
        "return 1\n@label a\nreturn 2" => ["`@label a`: this can never run, because no path before it continues"],
        "@goto a\ncount = 3\n@label a" => ["`count = 3`: this can never run, because no path before it continues"],
        "@label a b" => ["`@label a b`: write `@label name` as a statement of its own, with one name in the same line"],
        "@goto(a)" => ["`@goto(a)`: write `@goto name` with the name of one label in the same line"]]
    found = [body => read_refusal(body) for (body, _) in refusals]
    @test filter(pair -> !(pair in refusals), found) == []
end

"Whether stock Julia takes a function with these statements."
function is_julia_function(body)
    try
        Core.eval(Module(), Meta.parse("function run(text, count)\n$body\nend"))
        return true
    catch exception
        exception isa ErrorException && startswith(exception.msg, "syntax: ") || rethrow()
        return false
    end
end

@testset "stock Julia refuses these jumps too" begin
    bodies = ["@goto a\ntry\n@label a\nprint(text)\ncatch\nend", "@goto a\ntry\nprint(text)\ncatch\n@label a\nend", "try\n@goto a\ncatch\n@label a\nend", "try\n@label a\nprint(text)\ncatch\n@goto a\nend",
              "try\ncount > 1 && @goto a\nfinally\nprint(text)\nend\n@label a", "@label a\ntry\nprint(text)\ncatch\ncount > 1 && @goto a\nfinally\nprint(text)\nend",
              "for index in 1:3\ntry\nindex == 2 && @goto next\nfinally\nprint(text)\nend\n@label next\nend", "try\nprint(text)\nfinally\n@label a\ncount > 1 && @goto a\nend", "@goto a", "@label a\n@label a",
              "size = () -> begin\n@goto a\nend\n@label a"]
    @test filter(is_julia_function, bodies) == []
    @test filter(isempty ∘ read_refusal, bodies) == []
end

@testset "a jump back is a loop: a stop ends it, and the method has no certain end" begin
    program = compile_program("function run_for_ever(text::String)::String\ncount = 0\n@label again\ncount += 1\ncount >= 0 && @goto again\nreturn text\nend\n")
    @test only(run_calls(program, ["run_for_ever" => ""]; time_limit = 0.5)).outcome == Giulia.time_over
    function get_end(body)
        program = ask_about("function count_down(count::Int)::Int\n$body\nend\n")
        return Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "count_down(Int)")).values[Compiler.FACT_ENDS]
    end
    @test get_end("count > 3 && @goto done\ncount += 1\n@label done\nreturn count") == Compiler.FACT_YES
    @test get_end("@label again\ncount -= 1\ncount > 3 && @goto again\nreturn count") == Compiler.FACT_UNKNOWN
end

# ------------------------------------------------------------------------------------------------------------------------------- random functions

"A random function with labels and jumps. Each jump that a test guards costs one of `budget`, so each run ends."
mutable struct JumpWriter
    random::Xoshiro
    lines::Vector{String}
    scopes::Vector{Int}                      # the numbers of the scopes around the place
    scope_count::Int
    label_count::Int
    can_have_labels::Bool                    # not in a `finally` block
    labels::Vector{Pair{Int, Vector{Int}}}   # each label with its scopes
    jumps::Vector{Tuple{Int, Vector{Int}, Int}}  # for each jump: its line, its scopes, and how many of the first scopes its label must have
    kept_scopes::Int                         # how many scopes are around the innermost part of a `try` with a `finally`, with its own one: no jump leaves it
    late_scopes::Vector{Vector{Int}}         # the scopes of each variable that can be without a value
end

add_line!(writer::JumpWriter, line) = push!(writer.lines, line)

function write_in_scope!(write, writer::JumpWriter; keeps_jumps = false)
    writer.scope_count += 1
    push!(writer.scopes, writer.scope_count)
    kept = writer.kept_scopes
    keeps_jumps && (writer.kept_scopes = length(writer.scopes))
    write()
    writer.kept_scopes = kept
    pop!(writer.scopes)
end

function add_label!(writer::JumpWriter)
    writer.can_have_labels || return
    writer.label_count += 1
    push!(writer.labels, writer.label_count => copy(writer.scopes))
    add_line!(writer, "@label place_$(writer.label_count)")
end

function add_jump!(writer::JumpWriter)
    add_line!(writer, "")
    push!(writer.jumps, (length(writer.lines), copy(writer.scopes), writer.kept_scopes))
end

const JUMP_TESTS = ["x > y", "x % 3 == 0", "y < 4", "value === nothing", "value isa Int", "value isa String", "!(value isa Int)", "value !== nothing && x > 2", "take!(budget)", "(x += 1) > 3"]
const JUMP_STEPS = ["x += 1", "y = x + 2", "x = y - 3", "x, y = y, x", "value = nothing", "value = x", "value = string(\"t\", y)", "value isa Int && (x = value + 1)", "value isa String && (y = ncodeunits(value))",
                    "push!(makers, () -> x)", "push!(makers, () -> string(value))", "push!(notes, describe(value))", "z = x * 2\npush!(makers, () -> z)", "if value isa Int\nvalue = value > 3 ? nothing : \"small\"\nend"]

"A read of a variable that can be without a value."
function add_late_read!(writer::JumpWriter, name)
    add_line!(writer, rand(writer.random, ["push!(notes, @isdefined($name) ? describe($name) : \"none\")", "try\npush!(notes, describe($name))\ncatch\npush!(notes, \"no $name\")\nend",
                                           "push!(makers, () -> @isdefined($name) ? describe($name) : \"none\")", "if @isdefined($name)\nvalue = $name\nend"]))
end

function write_statements!(writer::JumpWriter, depth::Int)
    late_count = length(writer.late_scopes)
    for _ in 1:rand(writer.random, 1:4)
        if rand(writer.random) < 0.3
            push!(writer.late_scopes, copy(writer.scopes))
            name = "late_$(length(writer.late_scopes))"
            rand(writer.random) < 0.3 && add_late_read!(writer, name)
            rand(writer.random) < 0.6 && add_jump!(writer)
            add_line!(writer, "$name = $(rand(writer.random, ["x", "y", "value", "string(x)", "value isa Int ? value : x"]))")
        end
        kind = rand(writer.random, depth > 0 ? (1:16) : (1:7))
        add_line!(writer, "push!(notes, string($(length(writer.lines)), \":\", x, \",\", y, describe(value)))")
        if kind <= 3
            add_line!(writer, rand(writer.random, JUMP_STEPS))
        elseif kind <= 5
            add_jump!(writer)
        elseif kind <= 7
            add_label!(writer)
        elseif kind <= 11
            add_line!(writer, "if $(rand(writer.random, JUMP_TESTS))")
            write_statements!(writer, depth - 1)
            if rand(writer.random) < 0.7
                add_line!(writer, "else")
                write_statements!(writer, depth - 1)
            end
            add_line!(writer, "end")
        elseif kind == 12
            add_line!(writer, "for index in 1:$(rand(writer.random, 1:3))")
            write_in_scope!(() -> write_statements!(writer, depth - 1), writer)
            add_line!(writer, "end")
        elseif kind == 13
            add_line!(writer, "while take!(budget)")
            write_in_scope!(() -> write_statements!(writer, depth - 1), writer)
            add_line!(writer, "end")
        elseif kind == 14
            add_line!(writer, "let own = x")
            write_in_scope!(writer) do
                write_statements!(writer, depth - 1)
                add_line!(writer, "own += 1\npush!(makers, () -> own)")
            end
            add_line!(writer, "end")
        else
            add_line!(writer, "try")
            write_in_scope!(writer; keeps_jumps = kind == 16) do
                write_statements!(writer, depth - 1)
                add_line!(writer, "x > 5 && error(\"large\")")
            end
            if kind == 15 || rand(writer.random, Bool)
                add_line!(writer, "catch")
                write_in_scope!(() -> write_statements!(writer, depth - 1), writer; keeps_jumps = kind == 16)
            end
            if kind == 16
                add_line!(writer, "finally")
                can_have_labels = writer.can_have_labels
                writer.can_have_labels = false
                write_in_scope!(() -> write_statements!(writer, depth - 1), writer; keeps_jumps = true)
                writer.can_have_labels = can_have_labels
            end
            add_line!(writer, "end")
        end
    end
    for number in (late_count + 1):length(writer.late_scopes)
        writer.late_scopes[number] == writer.scopes && add_late_read!(writer, "late_$number")
    end
end

"A random function `name`. Return its text, and how many jumps it has."
function write_random_jumps(random, name)
    writer = JumpWriter(random, String[], Int[], 0, 0, true, Pair{Int, Vector{Int}}[], Tuple{Int, Vector{Int}, Int}[], 0, Vector{Int}[])
    write_statements!(writer, 3)
    count = 0
    for (line, scopes, kept_scopes) in writer.jumps
        fitting = [label for (label, around) in writer.labels if kept_scopes <= length(around) <= length(scopes) && scopes[1:length(around)] == around]
        isempty(fitting) && continue
        count += 1
        test = rand(random, ["take!(budget)", "x > 2 && take!(budget)", "value isa String && take!(budget)"])
        writer.lines[line] = rand(random, ["$test && @goto place_$(rand(random, fitting))", "if $test\nx += 1\n@goto place_$(rand(random, fitting))\nend"])
    end
    start = "budget = [$(rand(random, 3:9))]\nnotes = String[]\nmakers = Any[]\nx = ncodeunits(text)\ny = $(rand(random, 0:4))\nvalue::Union{Nothing,Int,String} = $(rand(random, ["nothing", "3", "\"abc\""]))"
    rest = "for maker in makers\npush!(notes, string(maker()))\nend\nreturn join_texts(notes, \" \")"
    return string("function $name(text::String)::String\n", start, "\n", join(writer.lines, "\n"), "\n", rest, "\nend\n"), count
end

const RANDOM_JUMP_START = """
    function take!(budget::Vector{Int})::Bool
        budget[1] = budget[1] - 1
        return budget[1] >= 0
    end
    function describe(value::Union{Nothing,Int,String})::String
        value === nothing && return "-"
        return string("<", value, ">")
    end
"""

"Compare `count` random functions with stock Julia. Return the functions that differ, those that the compiler refuses, and the count of the jumps."
function compare_random_jumps(random, count; is_direct = false)
    functions = [write_random_jumps(random, "run_$number") for number in 1:count]
    refused = Pair{Int, String}[]
    program = RANDOM_JUMP_START * join(first.(functions))
    for (_, slot, message) in find_errors(ask_about(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, program)))
        found = match(r"run_(\d+)", string(slot))
        push!(refused, (found === nothing ? 0 : parse(Int, found[1])) => message)
    end
    kept = setdiff(eachindex(functions), first.(refused))
    text = RANDOM_JUMP_START * join(functions[number][1] for number in kept)
    compiled = compile_program(string(CALL_LIBRARY, "\n", TEXT_FUNCTIONS, text); is_direct)
    differences = find_differences(compiled, TEXT_FUNCTIONS * text, ["run_$number" => text for number in kept for text in ("", "abcd")])
    return (; different = [(functions[parse(Int, chopprefix(first(call), "run_"))][1], call, expected, result.text) for (call, expected, result) in differences], refused, jumps = sum(last, functions), count = length(functions))
end

@testset "random functions with labels and jumps give what they give in stock Julia" begin
    found = compare_random_jumps(Xoshiro(1), 30)
    @test found.different == []
    @test found.refused == []
    @test found.jumps > 30
end
