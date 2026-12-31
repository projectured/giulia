# `push!(list, values...)`: the values go to `push!(list, value)` one after the other, or whole to a method of the program that takes them. Each run is compared with stock Julia.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const LIST_PUSH_HEAD = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    @noinline function hide(value)::Any
        return value
    end
    # A list of the program with a method for one value.
    struct Chain
        items::Vector{Any}
    end
    function Base.push!(chain::Chain, value)
        push!(chain.items, (value, length(chain.items)))
        return chain
    end
    # One with a method for all values. It can call itself, because the type of the pages is open, so it has a written result type.
    struct Book
        pages::Any
    end
    get_pages(book::Book) = book.pages
    get_pages(value) = value
    function get_all_pages(values)
        pages = Any[]
        for value in values
            push!(pages, get_pages(value))
        end
        return pages
    end
    function Base.push!(book::Book, values...)::Book
        push!(get_pages(book), get_all_pages(values)...)
        return book
    end
    # One with a method for one value, one for two and one for all others, which need a type.
    mutable struct Stack
        text::String
    end
    function Base.push!(stack::Stack, value)
        stack.text = string(stack.text, "one ", value, ";")
        return stack
    end
    function Base.push!(stack::Stack, first::Int, second::Int)
        stack.text = string(stack.text, "two ", first, " ", second, ";")
        return stack
    end
    function Base.push!(stack::Stack, first::String, others::String...)
        stack.text = string(stack.text, "texts ", first, " ", length(others), ";")
        return stack
    end
    function show_error(exception)
        if exception isa MethodError
            return "MethodError"
        end
        return "another exception"
    end
    function add_all!(list, values)
        push!(list, values...)
        return repr(list)
    end
    function add_behind!(list, first, values)
        push!(list, first, values...)
        return repr(list)
    end
    function add_to_numbers!(list::Vector{Int}, values::Vector{Int})
        push!(list, 7, values..., 8)
        return repr(list)
    end
    function add_exact!(list::Vector{T}, values::S)::String where {T,S}
        push!(list, values...)
        return repr(list)
    end
    function try_all!(list, values)
        text = ""
        try
            push!(list, values...)
        catch exception
            text = show_error(exception)
        end
        return string(text, " ", repr(list))
    end
    # Each count of numbers.
    function add_counts!(make)
        texts = String[]
        for count in 0:5
            list = make()
            values = Any[]
            for value in 1:count
                push!(values, value)
            end
            push!(texts, try_all!(list, values))
        end
        return join_texts(texts, " ")
    end
    """

# The statements of a function `run_…(text::String)`, whose variable `size` is the length of the text.
const LIST_PUSHES = [
    "array" => "return string(add_all!([1, 2], (3, size)), add_all!(Any[], (3, text, nothing)), add_all!(String[], [text, \"b\"]), add_all!([1], ()), add_all!(Float64[], [1, 2.5, size]))",
    "behind" => "return string(add_behind!([1, 2], size, (3, 4)), add_behind!(Any[], text, Any[size, :a]), add_behind!([1], size, ()))",
    "numbers" => "return string(add_to_numbers!([1], [2, 3]), add_to_numbers!(Int[], Int[]))",
    "exact" => "return string(add_exact!([1], [size]), add_exact!(Any[1], (size, text)), add_exact!([1.5], (1, 2)), add_exact!(Union{Int,String}[], Any[size, text]))",
    "known_count" => "list = [1]\npair = (size, 5)\npush!(list, pair...)\npush!(list, pair..., 6)\npush!(list, ()...)\npush!(list, 9, ()...)\nother = hide(Any[])\npush!(other, pair..., text)\nreturn string(list, other)",
    "open" => "list = hide(Any[1])\npush!(list, hide((2, text))...)\npush!(list, [3, 4]..., hide([5])..., 6)\nreturn repr(list)",
    "itself" => "list = [1, 2]\npush!(list, list...)\npush!(list, list..., size)\nreturn repr(list)",
    "wrong_type" => "return string(try_all!([1, 2], (text, 3, 4)), try_all!([1], (2.5,)), try_all!(String[], (size, text)), try_all!([1], (2.0, 3)))",
    "known_wrong_type" => "numbers = [1, 2]\ntry\n    push!(numbers, hide((3, text, 4))...)\ncatch exception\nend\ntry\n    push!(numbers, 5, hide(Any[6, 2.5])...)\ncatch exception\nend\npush!(numbers, hide((7.0, 8))...)\nfloats = Float64[]\npush!(floats, (size, 2.5, 3)...)\nreturn string(numbers, floats)",
    "no_value" => "return string(try_all!([1], ()), try_all!(Any[], Any[]), try_all!(size, ()), try_all!(text, Int[]), try_all!(nothing, ()))",
    "no_list" => "return string(try_all!(size, (3, 4)), try_all!(text, (3,)), try_all!(nothing, (1, 2, 3)))",
    "own_one" => "chain = Chain(Any[])\npush!(chain, (size, 2, text)...)\npush!(chain, hide([4, 5])...)\npush!(hide(chain), 6, hide((7, 8))...)\nreturn repr(chain.items)",
    "own_one_counts" => "return add_counts!(() -> Chain(Any[]))",
    "own_all" => "pages = Any[]\nbook = Book(pages)\npush!(book, 1, Book(2), 3)\npush!(book, hide((size, Book(text)))...)\npush!(hide(book), hide((size, Book(text)))...)\npush!(book)\nreturn repr(pages)",
    "own_all_counts" => "return add_counts!(() -> Book(Any[]))",
    "own_value" => "book = Book(Any[])\nother = push!(book, hide((1, 2))...)\nreturn string(other === book, repr(book.pages))",
    "own_in_own" => "pages = Any[]\npush!(Book(Book(pages)), hide((1, Book(2)))...)\nreturn repr(pages)",
    "own_several" => "stack = Stack(\"\")\npush!(stack, hide((1, 2))...)\npush!(stack, hide((1,))...)\npush!(stack, hide((text, \"a\", \"b\"))...)\npush!(stack, hide((text,))...)\npush!(stack, hide((text, 1))...)\nreturn stack.text",
    "own_several_known" => "stack = Stack(\"\")\npush!(stack, (1, 2)...)\npush!(stack, (1,)...)\npush!(stack, (text, \"a\", \"b\")...)\npush!(hide(stack), (size, 2)...)\npush!(hide(stack), (text, 2)...)\nreturn stack.text",
    "order" => "log = Any[]\nlist = Any[]\npush!((push!(log, 1); list), (push!(log, 2); size), (push!(log, 3); (4, 5))...)\nreturn string(log, list)",
    "closure" => "list = Any[]\nadd = (values...) -> (push!(list, values...); length(list))\nreturn string(add(1, 2), add(), add(text), repr(list))",
    "fails" => "list = [1]\npush!(list, hide((1, text))...)\nreturn repr(list)"]

make_list_pushes() = LIST_PUSH_HEAD * join("""
    function run_$name(text::String)
        size = ncodeunits(text)
        $(replace(statements, "\n" => "\n    "))
    end
    """ for (name, statements) in LIST_PUSHES)

@testset "push! with a list of values" begin
    text = make_list_pushes()
    calls = ["run_$name" => argument for (name, _) in LIST_PUSHES for argument in ("", "ab")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(text, calls; settings...) == []
    end
    @test find_differences(compile_program(text; is_direct = true), text, calls) == []
end

@testset "push! with a list of values makes and keeps only what its summary says" begin
    text, calls = make_list_pushes(), ["run_$name" => "ab" for (name, _) in LIST_PUSHES if !startswith(name, "fails")]
    program = ask_about(text)
    check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
    declared_text, _, _ = declare_made_bytes(program, text)
    @test find_differences(declared_text, calls; safety_level = 2, change = add_kept_check) == []
    @test unique(check.faults) == []
    @test find_memory_differences(program) == []
end

# In stock Julia, the array gets none of the values.
@testset "an array of an open type gets the values before one of a wrong type" begin
    program = compile_program(LIST_PUSH_HEAD * "function use(text::String)\n    return try_all!([1, 2], (3, text, 4))\nend\n")
    @test only(run_calls(program, ["use" => "ab"])).text == "MethodError [1, 2, 3]"
end

@testset "a method of the program that can take a part of a list for push!" begin
    program = compile_program(LIST_PUSH_HEAD * "function use(text::String)\n    push!(Stack(text), hide((1, 2, 3))...)\n    return text\nend\n")
    result = only(run_calls(program, ["use" => "ab"]))
    @test result.outcome == Giulia.stopped && contains(result.text, "which can take a part of the list in Julia")
end

@testset "the messages about push! with a list of values" begin
    head = "struct Pile{T}\n    items::Vector{T}\nend\nfunction Base.push!(pile::Pile{T}, values::T...) where {T}\n    return pile\nend\n"
    find_messages(statement) = find_errors(ask_about("$(head)function use(items::Vector{Any}, pile::Pile{Int})\n    $statement\nend\n"))
    for (statement, message) in (
            ("push!(items...)", "write the list before the values and no keyword, as in `push!(list, values...)`"),
            ("push!(items, items...; at = 1)", "write the list before the values and no keyword, as in `push!(list, values...)`"),
            ("push!(pile, items...)", "the call of push!(Pile{#1}, Vararg{#1}) with a list is not in the language yet: the method has a type parameter or an argument for one type"))
        @test find_messages(statement) == [("use(Vector{Any}, Pile{Int})", 2, message)]
    end
    @test any(((_, _, message),) -> contains(message, "gives no value"), find_messages("return push!(items, items...)"))
end
