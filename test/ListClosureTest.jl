# The closures and the local functions that take any number of values, `(first, rest...) -> rest`, compared with stock Julia, and the messages about them.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const LIST_CLOSURE_HEAD = TEXT_FUNCTIONS * """
    struct Holder{F}
        action::F
    end
    @noinline function hide(value)
        return value
    end
    function show_error(exception)
        if exception isa MethodError
            return string("MethodError ", repr(exception.args))
        elseif exception isa BoundsError
            return "BoundsError"
        end
        return "another exception"
    end
    # The calls of a value with some values, whose count the compiler knows, and with lists of them.
    function call_counts(action)
        texts = String[]
        for count in 0:4
            try
                if count == 0
                    push!(texts, repr(action()))
                elseif count == 1
                    push!(texts, repr(action(7)))
                elseif count == 2
                    push!(texts, repr(action(7, "b")))
                elseif count == 3
                    push!(texts, repr(action(7, 8, 9)))
                else
                    push!(texts, repr(action("a", 8.5, 9, nothing)))
                end
            catch exception
                push!(texts, show_error(exception))
            end
        end
        return join_texts(texts, "; ")
    end
    function call_lists(action)
        texts = String[]
        for list in Any[(), (1,), Any[1, "b"], (1, 2, 3), collect_items(9)]
            try
                push!(texts, repr(action(list...)))
            catch exception
                push!(texts, show_error(exception))
            end
        end
        return join_texts(texts, "; ")
    end
    function collect_items(count::Int)
        items = Any[]
        for item in 1:count
            push!(items, item)
        end
        return items
    end
    function pass(action, items, options)
        return action(items...; options...)
    end
    function count_kind(value::T, others)::String where {T}
        same = (first::T, rest::T...) -> (first, rest)
        return string(repr(same(value)), repr(same(value, value)), call_lists(same), repr(same(others...)))
    end
    function call_exact(action::F, first, second)::String where {F}
        return string(repr(action(first)), repr(action(first, second)), repr(action(first, second, first)))
    end
    """

# The statements of a function `run_…(text::String)`, whose variable `size` is the length of the text.
const LIST_CLOSURES = [
    "known" => "list = (items...) -> (size, items)\nreturn string(repr(list()), repr(list(1)), repr(list(1, \"b\")), repr(list(nothing, 2.5, size)))",
    "first" => "list = (first, rest...) -> (first, rest, length(rest))\nreturn string(repr(list(1)), repr(list(1, 2)), repr(list(size, \"b\", 'c')))",
    "typed" => "list = (first::String, rest::Int...) -> string(first, sum_up(rest))\nreturn string(list(text), list(text, 1), list(text, 1, 2))",
    "union" => "list = (rest::Union{Int,Nothing}...) -> rest\nreturn string(repr(list(1, nothing)), call_counts(list))",
    "open" => "return call_counts(hide((items...) -> (size, items)))",
    "open_first" => "return call_counts(hide((first, rest...) -> (first, rest)))",
    "open_two" => "return call_counts(hide((first, second, rest...) -> (first, rest)))",
    "open_typed" => "return call_counts(hide((first::Int, rest::Int...) -> (first, rest)))",
    "open_text" => "return call_counts(hide((first::Int, rest::String...) -> (first, rest)))",
    "lists" => "return call_lists((items...) -> (length(items), items))",
    "lists_typed" => "return call_lists((first::Int, rest::Int...) -> (first, rest))",
    "own_list" => "list = (first, rest...) -> (first, rest)\nvalues = Any[size, 2, \"c\"]\nreturn string(repr(list(values...)), repr(list(0, values...)), repr(list(values..., values...)))",
    "default" => "list = (first, second = size, rest...) -> (first, second, rest)\nreturn string(repr(list(1)), repr(list(1, 2)), repr(list(1, 2, 3)), repr(list(1, 2, 3, 4)), call_counts(list), call_lists(list))",
    "all_default" => "list = (first = size, rest...) -> (first, rest)\nreturn string(repr(list()), repr(list(1)), repr(list(1, 2)), call_counts(hide(list)))",
    "typed_default" => "list = (first::Int = 4, rest::Int...) -> first + length(rest)\nreturn string(list(), list(1), list(1, 2), call_counts(hide(list)))",
    "keywords" => """
        list = (first, rest...; scale = size, options...) -> (first, rest, scale, (; options...))
        known = string(repr(list(1)), repr(list(1, 2; scale = 5)), repr(list(1, 2, 3; other = "x")))
        return string(known, repr(pass(list, (1,), (scale = 2,))), repr(pass(list, Any[1, 2, 3], (other = 2, scale = 3))), repr(pass(list, (1, 2), NamedTuple())))""",
    "keyword_default" => """
        list = (first, second = 2, rest...; scale = first) -> (first, second, rest, scale)
        return string(repr(list(1)), repr(list(1; scale = 7)), repr(list(1, 5, 6; scale = 7)), repr(pass(list, (1,), (scale = 2,))), repr(pass(list, (1, 2, 3, 4), (scale = 2,))))""",
    "keyword_refused" => """
        list = (first::Int, rest::Int...; scale = 1) -> (first, rest, scale)
        texts = String[]
        for items in Any[(), (1,), (1, "b"), ("a",), (1, 2)]
            try
                push!(texts, repr(pass(list, items, (scale = 2,))))
            catch exception
                push!(texts, string(exception isa MethodError))
            end
        end
        return join_texts(texts, " ")""",
    "changed" => """
        count = size
        note = (items...) -> begin
            count = count + length(items)
            return count
        end
        first = note(1, 2)
        note()
        note(collect_items(3)...)
        return string(first, " ", count, " ", call_counts(note))""",
    "new_value" => """
        grow = (first, rest...) -> begin
            rest = (first, rest...)
            first = length(rest)
            return (first, rest)
        end
        return string(repr(grow(1)), repr(grow(1, "b")), call_lists(grow))""",
    "passed_on" => "inner = (first, rest...) -> (rest..., first)\nouter = (items...) -> inner(size, items...)\nreturn string(repr(outer(1, 2)), repr(outer()), call_counts(outer))",
    "nested" => """
        make = (outer...) -> (inner...) -> (outer, inner, size)
        return string(repr(make(1)(2, 3)), repr(make()()), call_counts(make(1, "b")))""",
    "local" => """
        function add(first::Int, rest...)
            return size + first + length(rest)
        end
        short(first, rest...) = (rest, first)
        return string(add(1), " ", add(1, 2, 3), " ", repr(short(9)), repr(short(9, 1)), " ", call_counts(add), " ", call_counts(short))""",
    "itself" => """
        function add_up(first::Int, rest...)::Int
            if length(rest) == 0
                return first
            end
            return first + add_up(rest...)
        end
        return string(add_up(5), " ", add_up(1, 2, 3), " ", add_up(collect_items(8)...))""",
    "block" => """
        function apply(action, count)
            return action(count, "x", count)
        end
        found = apply(size) do items...
            return (length(items), items)
        end
        return repr(found)""",
    "without_name" => "list = (first, _...) -> first\nreturn string(list(1), list(2, 3), call_counts(list))",
    "parts" => "list = ((a, b), rest...) -> (b, a, rest)\nreturn string(repr(list((1, 2))), repr(list((1, 2), 3, 4)))",
    "held" => "held = Holder((items...) -> (size, items))\nreturn string(repr(held.action(1)), repr(held.action(1, 2)), call_counts(held.action))",
    "array" => """
        actions = [(items...) -> items, (first, rest...) -> rest, first -> first]
        texts = String[]
        for action in actions
            push!(texts, call_counts(action))
        end
        return join_texts(texts, ", ")""",
    "loop" => """
        total = 0
        add = (items::Int...) -> begin
            sum = 0
            for item in items
                sum = sum + item
            end
            return sum
        end
        for value in 1:20
            total = total + add(value, size) + add() + add(value, value, value)
        end
        return string(total)""",
    "nothing" => """
        lines = String[]
        note = (items::String...) -> begin
            for item in items
                push!(lines, item)
            end
        end
        note("a", "b")
        note()
        push_all = (rest...) -> push!(lines, rest[1])
        push_all(text, 2)
        return join_texts(lines, " ")""",
    "task" => "give = (items...) -> length(items) + size\nreturn string(fetch(schedule(Task(() -> give(1, 2)))))",
    "type_parameter" => "return string(count_kind(size, (1, 2)), count_kind(text, (\"a\",)))",
    "exact" => "return string(call_exact((items...) -> (size, items), 1, \"b\"), call_exact((first, rest...) -> rest, text, 2))",
    "same" => "make = first -> (rest...) -> (first, rest)\nreturn string(make(1) === make(1), make(1) === make(2), repr(make(size)(3)))",
    "fails_known" => "give = (first, rest...) -> div(first, length(rest))\nreturn string(give(size))",
    "fails_count" => "give = hide((first, rest...) -> first)\nreturn string(give())",
    "fails_type" => "give = hide((first, rest::Int...) -> first)\nreturn string(give(1, 2, text))"]

const LIST_CLOSURE_LIBRARY = """
    function sum_up(items::Tuple)
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    """

make_list_closures() = LIST_CLOSURE_HEAD * LIST_CLOSURE_LIBRARY * join("""
    function run_$name(text::String)
        size = ncodeunits(text)
        $(replace(statements, "\n" => "\n    "))
    end
    """ for (name, statements) in LIST_CLOSURES)

@testset "closures and local functions that take any number of values" begin
    text = make_list_closures()
    calls = ["run_$name" => argument for (name, _) in LIST_CLOSURES for argument in ("", "ab")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(text, calls; settings...) == []
    end
    @test find_differences(compile_program(text; is_direct = true), text, calls) == []
end

@testset "a closure that takes any number of values makes and keeps only what its summary says" begin
    text, calls = make_list_closures(), ["run_$name" => "ab" for (name, _) in LIST_CLOSURES if !startswith(name, "fails")]
    program = ask_about(text)
    check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
    declared_text, _, _ = declare_made_bytes(program, text)
    @test find_differences(declared_text, calls; safety_level = 2, change = add_kept_check) == []
    @test unique(check.faults) == []
    @test find_memory_differences(program) == []
end

@testset "the messages about a closure that takes any number of values" begin
    find_messages(statements) = find_errors(ask_about("function use(count::Int)\n    $(replace(statements, "\n" => "\n    "))\nend\n"))
    for (statements, line, message) in (
            ("list = (first, rest...) -> first\nreturn list()", 3, "Closure {1, use(Int)} takes 1 or more values, the call gives 0"),
            ("list = (first, second, third = 3, rest...) -> first\nreturn list(1)", 3, "Closure {1, use(Int)} takes 2 or more values, the call gives 1"),
            ("list = (first, rest::Int...) -> first\nreturn list(1, 2, \"b\")", 3, "the value 3 of Closure {1, use(Int)} is Int, the value gives String"),
            ("list = (rest::Int...; scale::Int = 1) -> scale\nreturn list(1, 2; scale = \"b\")", 3, "the keyword scale of Closure {1, use(Int)} needs Int, the call gives String"),
            ("list = (rest::Missing...) -> 1\nreturn 1", 2, "there is no type Missing"))
        @test find_messages(statements) == [("use(Int)", line, message)]
    end
    find_reasons(line) = try ask_about("function use(count::Int)\n    $line\nend\n"); "" catch exception; sprint(showerror, exception) end
    @test contains(find_reasons("return (rest..., last) -> last"), "line 2: ")
    @test contains(find_reasons("return (rest... = 1) -> rest"), "line 2: ")
end
