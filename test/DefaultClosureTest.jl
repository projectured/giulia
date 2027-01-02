# The closures and the local functions with default values, compared with stock Julia, and the messages about them.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const DEFAULT_CLOSURE_HEAD = TEXT_FUNCTIONS * """
    struct Holder{F}
        action::F
    end
    struct Label
        text::String
    end
    @noinline function hide(value)
        return value
    end
    function call_each(action::Function, values::Vector{Int})
        total = 0
        for value in values
            total = 100 * total + (action(value)::Int)
        end
        return total
    end
    function change_all(action::F, values::Vector{Int})::Vector{Any} where {F}
        changed = Any[]
        for value in values
            push!(changed, action(value))
        end
        return changed
    end
    # The calls of a value with no value, one, two and three, where the run stops at a count or a type that the function does not take.
    function call_counts(action)
        texts = String[]
        for count in 0:3
            try
                if count == 0
                    push!(texts, string(action()))
                elseif count == 1
                    push!(texts, string(action(7)))
                elseif count == 2
                    push!(texts, string(action(7, 8)))
                else
                    push!(texts, string(action(7, 8, 9)))
                end
            catch exception
                push!(texts, string(exception isa MethodError, exception isa DivideError))
            end
        end
        return join_texts(texts, " ")
    end
    function choose_with_closure(size::Int, count::Int = (size > 1 ? size : 5))::Int
        add = value -> value + count
        return add(1)
    end
    function show_call(action)
        try
            return string(action())
        catch exception
            return string(typeof(exception))
        end
    end
    # For some types of `value`, the default value has no result. Julia finds this only in a call that does not give the argument.
    function end_with(value::T, is_given::Bool) where {T}
        add = (text, ending = value.text) -> string(text, ending)
        return is_given ? add("a", "b") : add("a")
    end
    function add_field(value::T, is_given::Bool) where {T}
        function add(count::Int; text = value.text, step::Int = 2)
            return string(count + step, text)
        end
        return is_given ? add(1; text = "b") : add(1)
    end
    function add_typed(value::T, is_given::Bool) where {T}
        add = (count; step::Int = value) -> count + step
        return is_given ? add(1; step = 2) : add(1)
    end
    function add_item(values::Vector{T}, place::Int) where {T}
        add = (count, step::Int = values[place]) -> count + step
        return add(1)
    end
    function make_stopped(value::T) where {T}
        add = (count, text = value.text; size = value.size) -> count
        return "made"
    end
    function call_twice(action)
        action()
        return action()
    end
    function choose_with_block(limit; most = limit === nothing ? nothing : 100, quiet = false)
        found = call_twice() do
            return quiet
        end
        return string(most, " ", found)
    end
    function choose_beside_block(limit, most = limit === nothing ? 7 : limit > 1 && limit < 5 ? 3 : 4)
        found = call_twice(() -> 1)
        return string(most, " ", found)
    end
    function keep_in_type(value::T, others::Vector{T}) where {T}
        add = (other::T, count::Int = length(others), last::T = value) -> begin
            push!(others, other)
            push!(others, last)
            return count
        end
        first = add(value)
        second = add(value, 10)
        return string(first, " ", second, " ", add(others[1], 1, others[2]), " ", length(others))
    end
    function make_empty(value::T) where {T}
        return (count::Int, items::Vector{T} = T[]) -> begin
            push!(items, value)
            return length(items) + count
        end
    end
    """

# The statements of a function `run_…(text::String)`, whose variable `size` is the length of the text.
const DEFAULT_CLOSURES = [
    "known" => "add = (a, b = 5) -> a + b + size\nreturn string(add(1), \" \", add(1, 2))",
    "one" => "give = (a = size) -> a\nreturn string(give(), \" \", give(9))",
    "all" => "give = (a = size, b = 2, c = 3) -> 100 * a + 10 * b + c\nreturn string(give(), \" \", give(4), \" \", give(4, 5), \" \", give(4, 5, 6))",
    "before" => "give = (a, b = 2 * a, c = a + b) -> 10000 * a + 100 * b + c\nreturn string(give(1), \" \", give(1, 5), \" \", give(1, 5, 7))",
    "typed" => "give = (a::Int, b::Int = 3) -> a * b\nreturn string(give(size), \" \", give(size, 4))",
    "type" => "commit = (a, place::Type = Any) -> string(a, \" \", place)\nreturn string(commit(1), \" \", commit(2, String))",
    "union" => """
        find = (a::Int, other::Union{Nothing,Int} = nothing) -> begin
            if other === nothing
                return a
            end
            return a + other
        end
        return string(find(1), " ", find(1, 3), " ", find(1, nothing))""",
    "wider" => "tell = (a, b::Any = size) -> string(a, b)\nreturn string(tell(1), \" \", tell(1, \"x\"), \" \", tell(1, nothing))",
    "changed" => """
        count = size
        step = (more = count) -> begin
            count = count + more
            return count
        end
        first = step()
        second = step()
        count = 1
        return string(first, " ", second, " ", step(), " ", step(100), " ", count)""",
    "effect" => """
        made = Int[]
        give = (a, items = [length(made)]) -> begin
            push!(made, a)
            push!(items, a)
            return length(items) * 10 + items[1]
        end
        return string(give(1), " ", give(2), " ", give(3, [7, 7]), " ", length(made))""",
    "open" => "return call_counts(hide((a, b = 2) -> a * 10 + b))",
    "open_all" => "return call_counts(hide((a = 1, b = size, c = a) -> 100 * a + 10 * b + c))",
    "open_types" => "return call_counts(hide((a::Int, b::String = \"b\", c = 3) -> string(a, b, c)))",
    "open_fault" => "return call_counts(hide((a, b = div(10, a - 7)) -> a * 10 + b))",
    "function" => "return string(call_each((a, b = size) -> a + b, [1, 2, 3]))",
    "long" => "total = call_each(function (a, b = 4)\n    return a + b\nend, [1, 2, 3])\nreturn string(total)",
    "no_arguments" => "read = function ()\n    return size + 4\nend\nreturn string(read())",
    "given" => "return string(change_all((a, b = 2) -> a * b, [1, 2, 3])[3], \" \", change_all((a, b = size) -> a * b, [1, 2, 3])[3])",
    "held" => "held = Holder((a, b = size) -> a * 10 + b)\nreturn string(held.action(1), \" \", held.action(1, 9), \" \", call_counts(held.action))",
    "array" => """
        actions = [(a, b = 1) -> a + b, (a, b = 2, c = 3) -> a + b + c, a -> a]
        texts = String[]
        for action in actions
            push!(texts, call_counts(action))
        end
        return join_texts(texts, ", ")""",
    "parts" => "give = ((a, b), c = size) -> 100 * a + 10 * b + c\nreturn string(give((1, 2)), \" \", give((1, 2), 9))",
    "text" => "tell = (a, b = \"\$(size)-\$text\") -> string(a, b)\nreturn string(tell(1), \" \", tell(1, \"x\"))",
    "called" => "read = () -> 2 * size\ngive = (a, b = read(), c = ncodeunits(text)) -> 100 * a + 10 * b + c\nreturn string(give(1), \" \", give(1, 2))",
    "struct" => "tell = (a, label = Label(text)) -> string(a, label.text)\nreturn string(tell(1), \" \", tell(2, Label(\"other\")))",
    "nested" => """
        make = (a, b = 2) -> (c, d = b) -> 1000 * a + 100 * b + 10 * c + d
        return string(make(1)(3), " ", make(1, 5)(3), " ", make(1, 5)(3, 4), " ", call_counts(make(1)))""",
    "after" => """
        make = (a, b = size) -> begin
            total = a
            add = (c, d = b) -> begin
                total = total + c + d
                return total
            end
            add(1)
            add(1, 2)
            return total
        end
        return string(make(1), " ", make(1, 100))""",
    "local" => """
        function add(a::Int, b::Int = 5)
            return size + a * b
        end
        short(a, b = 3) = a - b
        return string(add(1), " ", add(1, 2), " ", short(9), " ", short(9, 1), " ", call_counts(add), " ", call_counts(short))""",
    "choice" => "give = (a, b = size > 1 ? size : 5) -> 10 * a + b\nreturn string(give(1), \" \", give(1, 2))",
    "choice_before" => "give = (a, b = a > 1 ? size : a, c = (b > 1 ? a : b)) -> 100 * a + 10 * b + c\nreturn string(give(1), \" \", give(2), \" \", give(2, 5))",
    "choice_test" => "give = (a = size > 1 && size < 5 ? 3 : 4) -> a\nreturn string(give(), \" \", give(1))",
    "choice_call" => "give = (a = div(size > 1 ? 9 : 6, 3)) -> (size > 1 ? a : 10 * a)\nreturn string(give(), \" \", give(1))",
    "choice_keyword" => """
        function add(a::Int; step::Int = size > 1 ? size : 5)
            return a + step
        end
        return string(add(1), " ", add(1; step = 3))""",
    "choice_method" => "return string(choose_with_closure(size), \" \", choose_with_closure(size, 9))",
    "choice_block" => "return string(choose_with_block(nothing), \" \", choose_with_block(size), \" \", choose_with_block(size; most = 2, quiet = true))",
    "choice_beside" => "return string(choose_beside_block(nothing), \" \", choose_beside_block(size), \" \", choose_beside_block(size, 9))",
    "itself" => """
        function find_sum(count::Int, total::Int = size)::Int
            if count == 0
                return total
            elseif count == 3
                return find_sum(count - 1)
            end
            return find_sum(count - 1, total + count)
        end
        return string(find_sum(5), " ", find_sum(2), " ", find_sum(2, 10))""",
    "own_default" => """
        function find_next(a::Int, b::Int = div(a, 2))::Int
            return a + b
        end
        return string(find_next(2), " ", find_next(5), " ", find_next(5, 7))""",
    "itself_default" => """
        function double(a::Int, b::Int = double(a, a))::Int
            return a + b
        end
        return string(double(2), " ", double(2, 1))""",
    "nothing" => """
        lines = String[]
        note = (line, times::Int = 2) -> begin
            for pass in 1:times
                push!(lines, line)
            end
        end
        note("a")
        note("b", 1)
        push_it = (line = text) -> push!(lines, line)
        push_it()
        push_it("d")
        return join_texts(lines, " ")""",
    "task" => """
        give = (a = size) -> a * 2
        task = Task(give)
        schedule(task)
        return string(fetch(task), " ", fetch(schedule(Task((a = 4, b = a) -> a * b))))""",
    "try" => """
        half = (a, b = div(100, a)) -> b
        texts = String[]
        for value in [0, 5]
            try
                push!(texts, string(half(value)))
            catch exception
                push!(texts, string(exception isa DivideError))
            end
        end
        push!(texts, string(half(0, 1)))
        return join_texts(texts, " ")""",
    "type_parameter" => "return string(keep_in_type(size, Int[]), \" \", keep_in_type(text, [\"a\", \"b\"]))",
    "empty_list" => "return string(make_empty(size)(1), \" \", make_empty(text)(1, [\"a\"]), \" \", call_counts(make_empty(text)))",
    "same" => "make = (a::Int) -> (b = a) -> b\nreturn string(make(1) === make(1), make(1) === make(2), make(size)())",
    "stops_argument" => "return string(end_with(Label(text), false), \" \", show_call(() -> end_with(size, false)), \" \", end_with(Label(text), true), \" \", end_with(size, true))",
    "stops_keyword" => "return string(add_field(Label(text), false), \" \", show_call(() -> add_field(size, false)), \" \", add_field(Label(text), true), \" \", add_field(size, true))",
    "stops_type" => "return string(add_typed(size, false), \" \", show_call(() -> add_typed(text, false)), \" \", add_typed(size, true), \" \", add_typed(text, true))",
    "stops_item" => "return string(add_item([size, 2], 1), \" \", add_item(Any[size, text], 1), \" \", show_call(() -> add_item(Any[size, text], 2)), \" \", show_call(() -> add_item([text], 1)))",
    "stops_without_call" => "return string(make_stopped(size), \" \", make_stopped(Label(text)))",
    "fails_known" => "give = (a, b = div(1, a)) -> a + b\nreturn string(give(size))",
    "fails_count" => "give = hide((a, b = 2) -> a + b)\nreturn string(give())",
    "fails_type" => "give = hide((a::Int, b = 2) -> a + b)\nreturn string(give(text))"]

function make_default_closures()
    return DEFAULT_CLOSURE_HEAD * join("""
        function run_$name(text::String)
            size = ncodeunits(text)
            $(replace(statements, "\n" => "\n    "))
        end
        """ for (name, statements) in DEFAULT_CLOSURES)
end

# A method with a default value and a written result type, and a method that gives a closure of its own to it and that the closure needs. The call leaves out the
# default value. In the last program, the default value selects the other method, and the result has the type of this one.
const DEFAULT_RESULTS = [
    "one_value" => """
        function read_brackets(finish::F, text::String, place::Int, closing = ')')::Any where {F}
            count = 0
            while text[place] != closing
                place = read_item(text, place)
                count += 1
            end
            return finish(count, place + 1)
        end
        function read_item(text::String, place::Int)
            text[place] == '(' || return place + 1
            found = (read_brackets((count, next) -> (count = count, next = next), text, place + 1)::@NamedTuple{count::Int,next::Int})
            return found.next
        end
        run(text::String) = string(read_item(string("(a(bc)d)", text), 1), " ", read_item(string("(", text, "())"), 1))
        """,
    "two_values" => """
        function read_brackets(finish::F, text::String, place::Int, closing = ')', step = 1)::Int where {F}
            count = 0
            while text[place] != closing
                place = read_item(text, place)
                count += step
            end
            return finish(count, place + 1)
        end
        function read_item(text::String, place::Int)
            text[place] == '(' && return read_brackets((count, next) -> next + 0 * count + 0 * place, text, place + 1)
            text[place] == '[' && return read_brackets((count, next) -> next + 0 * count + 0 * place, text, place + 1, ']')
            return place + 1
        end
        run(text::String) = string(read_item(string("(a[bc]d)", text), 1), " ", read_item(string("[", text, "()]"), 1))
        """,
    "type_parameter" => """
        function keep_items(rule::F, items::Vector{T}, least::Int, first::Int = 1)::Vector{T} where {F,T}
            kept = T[]
            for place in first:length(items)
                if rule(place) > least - count_kept(items, least - 1)
                    push!(kept, items[place])
                end
            end
            return kept
        end
        function count_kept(items::Vector{String}, least::Int)
            least <= 0 && return 0
            return length(keep_items(place -> place + 0 * least, items, least))
        end
        run(text::String) = string(count_kept([text, "b", "c", "d"], 1), " ", count_kept([text, "b", "c"], 2), " ", typeof(keep_items(place -> place, [text], 0)))
        """,
    "keyword" => """
        function read_brackets(finish::F, text::String, place::Int, closing = ')'; step::Int = 1)::Any where {F}
            count = 0
            while text[place] != closing
                place = read_item(text, place)
                count += step
            end
            return finish(count, place + 1)
        end
        function read_item(text::String, place::Int)
            text[place] == '(' && return (read_brackets((count, next) -> next + 0 * (count + place), text, place + 1)::Int)
            text[place] == '[' && return (read_brackets((count, next) -> next + 0 * (count + place), text, place + 1, ']'; step = place)::Int)
            text[place] == '{' && return (read_brackets((count, next) -> next + 0 * (count + place), text, place + 1; step = 2)::Int)
            return place + 1
        end
        run(text::String) = string(read_item(string("(a[bc]d)", text), 1), " ", read_item(string("{", text, "())"), 1))
        """,
    "converted" => """
        function add_steps(rule::F, count::Int, step::Int = 2)::Float64 where {F}
            add_all(count - 1) < 0.0 && return -1
            return rule(count) + step
        end
        function add_all(count::Int)
            count <= 0 && return 0.5
            return add_steps(value -> value * count, count)
        end
        run(text::String) = string(add_all(ncodeunits(text)), " ", add_all(3), " ", add_steps(value -> value, 4))
        """,
    "other_method" => """
        function choose(rule, value::Int, other = "b")::Int
            return rule(value)
        end
        function choose(rule, value::Int, other::String)
            return string(rule(value), other)
        end
        run(text::String) = string(choose(value -> value + ncodeunits(text), 4), " ", choose(value -> value + 1, 4, 'c'))
        """]

@testset "closures and local functions with default values" begin
    text = make_default_closures()
    calls = ["run_$name" => argument for (name, _) in DEFAULT_CLOSURES for argument in ("", "ab")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(text, calls; settings...) == []
        for (_, program) in DEFAULT_RESULTS
            @test find_differences(program, ["run" => argument for argument in ("", "ab")]; settings...) == []
        end
    end
    # Stock Julia runs this program. Giulia does not know here which of the two methods the default value selects, so the method with the closure is still an error.
    program = last(first(DEFAULT_RESULTS)) * "read_brackets(finish::F, text::String, place::Int, closing::String) where {F} = finish(0, place + ncodeunits(closing))\n"
    @test find_errors(ask_about(program)) ==
          [("read_item(String, Int)", 3, "read_item(String, Int) gives a closure of its own to read_brackets(Any, String, Int), which needs a written result type")]
end

@testset "a closure with default values makes and keeps only what its summary says" begin
    text, calls = make_default_closures(), ["run_$name" => "ab" for (name, _) in DEFAULT_CLOSURES if !startswith(name, "fails")]
    program = ask_about(text)
    check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
    declared_text, declared, _ = declare_made_bytes(program, text)
    @test find_differences(declared_text, calls; safety_level = 2, change = add_kept_check) == []
    @test unique(check.faults) == []
    @test find_memory_differences(program) == []
    @test declared >= 5
end

@testset "the messages about a default value of a closure" begin
    find_messages(statements) = find_errors(ask_about("function use(count::Int)\n    $(replace(statements, "\n" => "\n    "))\nend\n"))
    for (statements, line, message) in (
            ("give = (a::Int, b::Int = \"b\") -> a\nreturn give(1)", 2, "the argument b needs Int, the value gives String"),
            ("give = (a::Int, b::Int = 1) -> a\nreturn give(1, 2, 3)", 3, "Closure {1, use(Int)} takes 1 or 2 values, the call gives 3"),
            ("give = (a, b = 1, c = 2) -> a\nreturn give()", 3, "Closure {1, use(Int)} takes 1 to 3 values, the call gives 0"),
            ("give = (a, b::Int = 1) -> a\nreturn give(1, \"b\")", 3, "the value 2 of Closure {1, use(Int)} is Int, the value gives String"),
            ("give = (a, b = a + \"b\") -> a\nreturn give(1, 2)", 2, "`+` needs a value of an exact type, a gives Any; test it with `isa` first"),
            ("task = Task((a, b = 1) -> a)\nreturn 1", 2, "write `Task(f)`, where `f` is a function without arguments, as in `Task(() -> value)`; the value gives Closure {1, use(Int)}"))
        @test find_messages(statements) == [("use(Int)", line, message)]
    end
end

# The check of the code for exact types puts a stop at the error, and the argument must keep its name and its type.
@testset "a default value with an error in a method with a type parameter that a function calls" begin
    for (statement, message) in (
            ("inner(y; step = missing_name(1)) = 1", "there is no function or struct missing_name"),
            ("inner = (y; step = missing_name(1)) -> 1", "there is no function or struct missing_name"),
            ("inner = (y, step = missing_name(1)) -> 1", "there is no function or struct missing_name"),
            ("inner(y; step::Int = \"a\") = 1", "the keyword step needs Int, the value gives String"))
        text = "function use(x::P) where {P}\n    $statement\n    return inner(x)\nend\nfunction call_it()\n    return use(1)\nend\n"
        @test find_errors(ask_about(text)) == [("use(Any)", 2, message)]
    end
    # A method that calls itself asks for its own result type while the check of the default value has no answer yet.
    # This check asks the compiler, and no server: the server in Julia leaves out the warning that the server in the language gives for the stop of the default value, so one list of answers does
    # not fit both servers.
    for result in ("", "::Int")
        text = "function use(x::P, step = missing_name)$result where {P}\n    return 1 + use(1.5)\nend\n"
        @test find_errors(ask_about(text)) == [("use(Any, Any)", 1, "there is no variable or constant missing_name")]
    end
end
