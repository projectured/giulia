# `hash` and `isequal`, which decide whether two values are one key. Each program runs in Giulia and in stock Julia, and both give the same text. The two languages have other
# numbers for a hash, so a program says only whether two hashes are equal.

load_helpers("LanguageRun", "LanguageText")

const KEY_TYPES = """
    struct Point
        x::Int
        y::Float64
    end
    mutable struct Counter
        count::Int
    end
    # Two names are equal when their sizes are, so the language has no hash for them.
    struct Name
        text::String
        size::Int
    end
    function Base.:(==)(a::Name, b::Name)
        return a.size == b.size
    end
    function Base.hash(name::Name, seed::UInt64)
        return hash(name.size, seed)
    end
    # Only `isequal` compares two tags in its own way.
    struct Tag
        number::Int
        label::Any
    end
    function Base.isequal(a::Tag, b::Tag)
        return isequal(a.label, b.label)
    end
    function Base.hash(tag::Tag, seed::UInt64)
        return hash(tag.label, hash(7, seed))
    end
    """

"Values of each kind, as the text of the language that makes each one. Some of them are equal to another one."
const KEY_VALUES = ["0", "1", "-1", "true", "false", "UInt8(1)", "Int8(-1)", "Int16(1)", "Int32(1)", "UInt16(1)", "UInt32(1)", "UInt64(1)", "reinterpret(UInt64, -1)", "1.0", "1.0f0",
    "-1.0", "0.0", "-0.0", "-0.0f0", "0.5", "0.5f0", "0.1", "0.1f0", "NaN", "NaN32", "-NaN", "Inf", "-Inf", "Inf32", "9.0e18", "9000000000000000000", "9.223372036854775807e18",
    "-9.223372036854775808e18", "1.8e19", "reinterpret(UInt64, -446744073709551616)", "1.8446744073709551616e19", "1.0e300", "'a'", "'b'", "\"a\"", "\"b\"", "\"\"", ":a", ":b", "nothing", "Int",
    "String", "Vector{Int}", "[1, 2]", "[1.0, 2.0]", "[1, 3]", "Any[1, 2.0]", "Int[]", "String[]", "[NaN]", "[0.0]", "[-0.0]", "[\"a\"]", "[[1], [2]]", "()", "(1, 2)", "(1.0, 2.0)", "(2, 1)", "(1,)",
    "(NaN, 1)", "(1, (2, 3))", "(1, [2, 3])", "(;)", "(a = 1,)", "(a = 1.0,)", "(b = 1,)", "(a = 1, b = 2)", "(b = 1, a = 2)", "(a = \"x\", b = NaN)", "Point(1, 2.0)", "Point(1, NaN)", "Point(2, 2.0)",
    "Name(\"a\", 1)", "Name(\"b\", 1)", "Name(\"b\", 2)", "Tag(1, 5)", "Tag(2, 5.0)", "Tag(2, [NaN])", "Tag(3, Any[NaN])", "[Name(\"a\", 1)]", "[Name(\"b\", 1)]", "(Name(\"a\", 1), 3)", "(Name(\"c\", 1), 3)", "length", "sqrt"]

"The values that a program makes one time, so that each pair of them has two values of open types."
const LIST_VALUES = """
    function list_values()::Vector{Any}
        shared = Counter(1)
        return Any[$(join(KEY_VALUES, ", ")), shared, shared, Counter(1)]
    end
    """

# Two values that are not equal can have one hash, such as `-1` and `reinterpret(UInt64, -1)`, and they are the same ones as in Julia. The mutable values at the end are no
# part of this comparison: the language gives them the numbers 1, 2, 3 for `objectid`, and Julia numbers that come from their addresses.
@testset "each pair of values of open types" begin
    text = TEXT_FUNCTIONS * KEY_TYPES * LIST_VALUES * """
        function compare_values(argument::String)
            values = list_values()
            digits = String[]
            for a in 1:length(values)
                for b in 1:length(values)
                    if isequal(values[a], values[b])
                        push!(digits, "=")
                    else
                        push!(digits, "-")
                    end
                    has_one_hash = hash(values[a]) == hash(values[b])
                    if has_one_hash != (hash(values[a], UInt64(7)) == hash(values[b], UInt64(7)))
                        push!(digits, "?")
                    elseif a == b || has_one_hash && a <= $(length(KEY_VALUES)) && b <= $(length(KEY_VALUES))
                        push!(digits, "h")
                    end
                end
            end
            return join_texts(digits, "")
        end
        function compare_objects(argument::String)
            a, b = Counter(1), Counter(1)
            return string(isequal(a, a), hash(a) == hash(a), isequal(a, b), hash(a) == hash(b), hash([a, b]) == hash(Any[a, b]))
        end
        """
    program = compile_program(text)
    @test find_errors(program.questions) == []
    @test find_differences(program, text, ["compare_values" => "", "compare_objects" => ""]) == []
end

# The compiler makes the code for each exact type, and the run process computes the same for a value of an open type. Each value meets each value of an open type, the
# exact values that are equal to it, and some others.
@testset "each value of an exact type" begin
    julia = define_in_julia(TEXT_FUNCTIONS * KEY_TYPES * LIST_VALUES)
    values = Base.invokelatest(julia.list_values)[eachindex(KEY_VALUES)]
    random = MersenneTwister(1)
    others = [union(findall(value -> Base.invokelatest(isequal, value, values[place]), values), rand(random, eachindex(KEY_VALUES), 5)) for place in eachindex(KEY_VALUES)]
    checks = join(("""
        function check_$place(values::Vector{Any})::String
            value = $(KEY_VALUES[place])
            wrong = ""
            if hash(value) != hash(values[$place]) || hash(value, UInt64(5)) != hash(values[$place], UInt64(5))
                wrong = "hash"
            end
            for other in values
                if isequal(value, other) != isequal(values[$place], other) || isequal(other, value) != isequal(other, values[$place])
                    wrong = "\$wrong open"
                end
            end
        $(join("    if isequal(value, $(KEY_VALUES[other])) != isequal(values[$place], values[$other])\n        wrong = \"\$wrong $other\"\n    end\n" for other in others[place]))    return wrong
        end
        """ for place in eachindex(KEY_VALUES)))
    text = TEXT_FUNCTIONS * KEY_TYPES * LIST_VALUES * checks * """
        function check_all(argument::String)
            values = list_values()
            wrong = String[]
        $(join("    push!(wrong, check_$place(values))\n" for place in eachindex(KEY_VALUES)))    return join_texts(wrong, ";")
        end
        """
    program = compile_program(text)
    @test find_errors(program.questions) == []
    @test find_differences(program, text, ["check_all" => ""]) == []
    @test only(run_calls(program, ["check_all" => ""])).text == ";" ^ (length(KEY_VALUES) - 1)
end

# The program makes the pairs itself, from a sequence of numbers that is the same in both languages. The two values of a pair have one form, and each number in it has two
# types, so many pairs are equal. A part of one value can be another one than that of the other value. Stock Julia compiles a method for each new type of a tuple, so it
# takes only the first 1,000 pairs.
@testset "10,000 random pairs of values" begin
    text = TEXT_FUNCTIONS * KEY_TYPES * """
        struct Box
            item::Any
        end
        function Base.:(==)(a::Box, b::Box)::Bool
            return a.item == b.item
        end
        function Base.isequal(a::Box, b::Box)
            return isequal(a.item, b.item)
        end
        function Base.hash(box::Box, seed::UInt64)
            return hash(box.item, hash(3, seed))
        end
        mutable struct Choice
            state::Int
        end
        function choose!(choice::Choice, count::Int)
            choice.state = rem(choice.state * 1103515245 + 12345, 2147483648)
            return rem(div(choice.state, 65536), count)
        end
        function make_number!(choice::Choice, number::Int)::Any
            kind = choose!(choice, 9)
            if kind == 0
                return Float64(number)
            elseif kind == 1
                return Float32(number)
            elseif kind == 2
                return Int32(number)
            elseif kind == 3
                return Int8(number)
            elseif kind == 4 && number >= 0
                return UInt8(number)
            elseif kind == 5 && number >= 0
                return UInt64(number)
            elseif kind == 6 && number >= 0 && number < 2
                return number == 1
            elseif kind == 7 && number >= 0
                return UInt32(number)
            end
            return number
        end
        function make_leaves!(choice::Choice)::Tuple{Any,Any}
            kind = choose!(choice, 8)
            number = choose!(choice, 4) - 1
            other = number
            if choose!(choice, 10) == 0
                other = choose!(choice, 4) - 1
            end
            if kind < 5
                return (make_number!(choice, number), make_number!(choice, other))
            elseif kind == 5
                floats = Any[NaN, -0.0, 0.0, 0.5]
                small_floats = Any[NaN32, -0.0f0, 0.0f0, 0.5f0]
                return (floats[number + 2], small_floats[other + 2])
            elseif kind == 6
                texts = Any["a", "b", :a, 'a']
                return (texts[number + 2], texts[other + 2])
            end
            values = Any[nothing, Int, Name("a", 1), Point(1, 0.5)]
            others = Any[nothing, Int, Name("b", 1), Point(1, 0.5)]
            return (values[number + 2], others[other + 2])
        end
        function make_pair!(choice::Choice, depth::Int)::Tuple{Any,Any}
            kind = choose!(choice, 9)
            if depth == 0 || kind < 3
                return make_leaves!(choice)
            elseif kind == 3
                number = choose!(choice, 3)
                return ([number, 1], [Float64(number), 1.0])
            end
            first, second = make_pair!(choice, depth - 1), make_pair!(choice, depth - 1)
            if kind == 4
                return ((first[1], second[1]), (first[2], second[2]))
            elseif kind == 5
                return ((size = first[1], name = second[1]), (size = first[2], name = second[2]))
            elseif kind == 6
                return (Box(first[1]), Box(first[2]))
            end
            left, right = Any[first[1]], Any[first[2]]
            if choose!(choice, 3) > 0
                push!(left, second[1])
                push!(right, second[2])
            end
            return (left, right)
        end
        function compare_pairs(argument::String)
            choice = Choice(1)
            digits = String[]
            for index in 1:parse(Int, argument)
                a, b = make_pair!(choice, 3)
                if !isequal(a, a) || isequal(a, b) != isequal(b, a)
                    push!(digits, "?")
                elseif !isequal(a, b)
                    push!(digits, "-")
                elseif hash(a) == hash(b) && hash(a, UInt64(index)) == hash(b, UInt64(index))
                    push!(digits, "=")
                else
                    push!(digits, "!")
                end
            end
            return join_texts(digits, "")
        end
        """
    program = compile_program(text)
    @test find_errors(program.questions) == []
    @test find_differences(program, text, ["compare_pairs" => "1000"]) == []
    digits = only(run_calls(program, ["compare_pairs" => "10000"])).text
    @test length(digits) == 10_000
    @test !contains(digits, r"[?!]")
    @test count("=", digits) > 5_000
end

# In Julia, such a struct has the hash of its identity, which breaks the rule for two equal values. So the language has none.
@testset "a struct with its own equality and without its own `hash` has no hash in the run" begin
    text = """
        struct Name
            text::String
        end
        function Base.:(==)(a::Name, b::Name)
            return a.text == b.text
        end
        abstract type Shape end
        struct Square <: Shape
            side::Int
        end
        function Base.isequal(a::Shape, b::Shape)
            return true
        end
        struct Holder
            name::Name
        end
        struct Mark
            size::Int
        end
        function Base.:(==)(a::Mark, b::Any)
            return b isa Mark
        end
        # Its `==` takes another type only, so two boxes are equal when they are the same.
        struct Box
            size::Int
        end
        function Base.:(==)(a::Box, b::Int)
            return a.size == b
        end
        function try_hash(value)::String
            try
                seen = hash(value)
                return "hash"
            catch exception
                return string(exception isa MethodError)
            end
        end
        function run(argument::String)
            name = Name("a")
            return string(try_hash(name), try_hash(Any[1, name]), try_hash([name]), try_hash((name, 1)), try_hash((a = 1, b = name)), try_hash(Square(1)), try_hash(Holder(name)),
                          try_hash(Mark(1)), try_hash(Box(1)), try_hash(Name[]), try_hash(Any[]), try_hash(name.text))
        end
        function stop(argument::String)
            value = Any[Name(argument)][1]
            return string(hash(value))
        end
        function stop_nested(argument::String)
            value = Any[Any[Name(argument)]][1]
            return string(hash(value))
        end
        """
    for is_direct in (false, true)
        program = compile_program(text; is_direct)
        @test find_errors(program.questions) == []
        results = run_calls(program, ["run" => "", "stop" => "a", "stop_nested" => "a"])
        @test results[1].text == "true"^6 * "hash" * "true" * "hash"^4
        @test all(result -> (result.exception, result.text) == ("MethodError", "no method fits the call hash(Name, UInt64)"), results[2:3])
    end
end

@testset "own methods of `hash` and `isequal`" begin
    text = TEXT_FUNCTIONS * """
        abstract type Node end
        struct Leaf <: Node
            value::Any
        end
        struct Branch <: Node
            children::Vector{Node}
            label::Any
        end
        # The call of `hash` for a child is a call of these methods again, whose result is known without their bodies.
        function Base.hash(leaf::Leaf, seed::UInt64)
            return hash(leaf.value, hash(1, seed))
        end
        function Base.hash(branch::Branch, seed::UInt64)
            return hash(branch.label, hash(branch.children, seed))
        end
        function Base.:(==)(a::Leaf, b::Leaf)::Bool
            return a.value == b.value
        end
        function Base.:(==)(a::Branch, b::Branch)::Bool
            return a.children == b.children && a.label == b.label
        end
        function Base.isequal(a::Leaf, b::Leaf)
            return isequal(a.value, b.value)
        end
        function make_tree(depth::Int, value)::Node
            if depth == 0
                return Leaf(value)
            end
            return Branch(Node[make_tree(depth - 1, value), Leaf(depth)], "level")
        end
        struct Wide{T}
            value::T
            note::String
        end
        function Base.hash(wide::Wide, seed::UInt64)
            return hash(wide.value, seed)
        end
        function Base.:(==)(a::Wide, b::Wide)::Bool
            return a.value == b.value
        end
        function compare(a, b)::String
            return string(isequal(a, b), hash(a) == hash(b), hash(a, UInt64(5)) == hash(b, UInt64(5)), a == b, ";")
        end
        function run(argument::String)
            return string(compare(make_tree(3, 1), make_tree(3, 1.0)), compare(make_tree(3, 1), make_tree(3, 2)), compare(make_tree(2, NaN), make_tree(2, NaN)), compare(make_tree(0, NaN), make_tree(0, NaN)),
                          compare(Wide(1, "a"), Wide(1.0, "b")), compare(Wide(1, "a"), Wide(2, "a")), compare([Wide(1, "a")], Any[Wide(true, "")]),
                          compare(Any[Any[1, 2], "a"], Any[[1, 2], "a"]), compare(((1, 2), "a"), ((1.0, UInt8(2)), "a")), compare((a = [1], b = "x"), (a = [1.0], b = "x")))
        end
        function run_exact(argument::String)
            a, b = Wide(1, argument), Wide(1.0, "b")
            c, d = (a, [1, 2], "a"), (b, [1.0, 2.0], argument)
            return string(isequal(a, b), hash(a) == hash(b), isequal(c, d), hash(c) == hash(d), hash(c, UInt64(1)) == hash(d, UInt64(1)))
        end
        function call_values(argument::String)
            actions = Any[isequal, ==]
            texts = String[]
            for action in actions
                push!(texts, string(action(NaN, NaN)::Bool, action(0.0, -0.0)::Bool, action([1], [1.0])::Bool))
            end
            code = hash
            push!(texts, string(code(1) == hash(1.0), code("a", UInt64(2)) == hash("a", UInt64(2)), code(Wide(1, "a")) == hash(1)))
            return join_texts(texts, ";")
        end
        function wrong_seed(argument::String)
            return string(hash(argument, Any[1][1]))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a", "run_exact" => "a", "call_values" => "a", "wrong_seed" => "a"]; is_direct) == []
    end
end

@testset "an own method of `hash`, `isequal` and `string` can give a value of an open type" begin
    text = TEXT_FUNCTIONS * """
        struct Own
            code::Any
            is_equal::Any
            text::Any
        end
        function Base.hash(own::Own, seed::UInt)
            return own.code
        end
        function Base.isequal(a::Own, b::Own)
            return a.is_equal
        end
        function Base.string(own::Own)
            return own.text
        end
        function run(argument::String)
            own = Own(hash(argument), argument == "a", argument)
            text = string(own)
            return string(hash(own) == hash(argument), hash(own, UInt64(5)) == hash(argument), isequal(own, own), text, length(text))
        end
        function hash_number(argument::String)
            return string(hash(Own(7, true, argument)))
        end
        function compare_number(argument::String)
            return string(isequal(Own(7, 1, argument), 2))
        end
        function compare_own(argument::String)
            own = Own(7, 1, argument)
            return string(isequal(own, own))
        end
        function write_symbol(argument::String)
            text = string(Own(7, 1, :a))
            return text
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a", "run" => "bc", "compare_number" => "a"]; is_direct) == []
        # Julia has no such test, and gives the value of the other type.
        program = compile_program(text; is_direct)
        @test find_errors(program.questions) == []
        @test [(result.exception, result.text) for result in run_calls(program, ["hash_number" => "a", "compare_own" => "a", "write_symbol" => "a"])] ==
              [("TypeError", "the value has the type $given, and its place needs a value of the type $expected") for (expected, given) in ("UInt64" => "Int64", "Bool" => "Int64", "String" => "Symbol")]
    end
end

@testset "the hash of a special value" begin
    bodies = [
        "a, b = WeakRef(argument), WeakRef(\"a\")\nreturn string(a == b, isequal(a, b), hash(a) == hash(b), a == argument, argument == a, isequal(a, argument), hash([a]) == hash([argument]))",
        "a = current_task()\nreturn string(isequal(a, a), hash(a) == hash(Any[a][1]))",
        "a, b = Base.Condition(), Base.Condition()\nreturn string(isequal(a, a), isequal(a, b), hash(a) == hash(Any[a][1]))",
        "items = Union{Nothing,Int}[nothing, 1]\nreturn string(hash(items[1]) == hash(nothing), hash(items[2]) == hash(1), isequal(items[1], nothing), hash(items) == hash(Any[nothing, 1.0]))",
        "a, b = DivideError(), ErrorException(argument)\nreturn string(hash(a) == hash(DivideError()), isequal(b, ErrorException(\"a\")), hash(b) == hash(Any[b][1]))",
        "a, b = C_NULL, Ptr{UInt8}(C_NULL)\nreturn string(a == b, isequal(a, b), isequal(Any[a][1], b), isequal(a, a), hash(a) == hash(C_NULL))",
        "types = Any[Int, Vector{Int}, Tuple{Int,String}]\nreturn string(hash(Int) == hash(types[1]), hash(Vector{Int}) == hash(types[2]), hash(Tuple{Int,String}) == hash(types[3]), hash(Int) == hash(String))",
        # A tuple whose count of parts only the run knows has the key of the tuple that it is.
        "rows = Tuple[(1, argument), (1.0, \"a\"), (1,), (), (NaN, 2), (NaN, 2.0), (-0.0,), (0.0,)]\nall = \"\"\nfor a in rows\nfor b in rows\n" *
        "all = string(all, isequal(a, b), hash(a) == hash(b), a == b, \",\")\nend\nend\nreturn all",
        "a = (1, 2.0, argument)\nb = Tuple{Int,Vararg{Any}}[(1, 2, \"a\")][1]\nc = Tuple{Vararg{Real}}[(NaN, 1)][1]\n" *
        "return string(isequal(a, b), hash(a) == hash(b), hash(b, UInt64(3)) == hash(a, UInt64(3)), isequal(c, c), c == c, hash(c) == hash((NaN, true)), isequal(b, c))",
        # An array is equal to itself, also when it holds itself.
        "items = Any[NaN]\npush!(items, items)\nreturn string(isequal(items, items))"]
    text = join("function run_$place(argument::String)\n$body\nend\n" for (place, body) in enumerate(bodies))
    for is_direct in (false, true)
        @test find_differences(text, ["run_$place" => "a" for place in eachindex(bodies)]; is_direct) == []
    end
    # The run process does not read the value of a weak reference for a comparison yet.
    @test only(run_calls(compile_program("function run(argument::String)\nreturn string(hash(Any[WeakRef(argument)][1]))\nend\n"), ["run" => "a"])).text ==
          "Giulia has no `hash` of `WeakRef` yet, and Julia has one"
end

@testset "the errors about `hash` and `isequal`" begin
    structs = """
        abstract type Shape end
        struct Square <: Shape
            side::Int
        end
        function Base.:(==)(a::Shape, b::Shape)
            return true
        end
        struct Name
            text::String
        end
        function Base.:(==)(a::Name, b::Name)
            return a.text == b.text
        end
        struct Tag
            text::String
        end
        function Base.isequal(a::Tag, b::Tag)
            return a.text == b.text
        end
        struct Money <: Real
            cents::Int
        end
        struct Word <: AbstractString
            text::String
        end
        struct Holder
            name::Name
        end
        """
    find_messages(text) = last.(find_errors(ask_about(structs * text)))
    find_run_messages(arguments, value) = find_messages("function run($arguments)\n    return $value\nend\n")
    without_hash(type, method) = ["there is no method hash($type, UInt64), and two equal values need one hash: the program has the method $method; write `Base.hash`, which uses only what " *
                                  "this method compares"]
    below(name, types, values) = ["there is no method $name($types), and Julia needs one for $values; write `Base.$name`"]
    for (arguments, value) in ("a::Name" => "hash(a)", "a::Name" => "hash(a, UInt64(1))", "a::Vector{Name}" => "hash(a)", "a::Tuple{Int,Name}" => "hash(a)", "a::Name" => "hash((size = 1, name = a))")
        @test find_run_messages(arguments, value) == without_hash("Name", "==(Name, Name)")
    end
    @test find_run_messages("a::Square", "hash(a)") == without_hash("Square", "==(Shape, Shape)")
    @test find_run_messages("a::Tag", "hash(a)") == without_hash("Tag", "isequal(Tag, Tag)")
    @test find_run_messages("a::Money", "hash(a)") == below("hash", "Money, UInt64", "a value below Real")
    @test find_run_messages("a::Word", "hash(a)") == below("hash", "Word, UInt64", "a value below AbstractString")
    @test find_run_messages("a::Money", "isequal(a, 1.0)") == below("isequal", "Money, Float64", "two values below Real")
    # The identity of a holder has a hash, and only the run knows the type of a value of an open type.
    for arguments in ("a::Holder", "a", "a::Shape", "a::Union{Name,Int}")
        @test find_run_messages(arguments, "hash(a)") == []
    end
    @test find_run_messages("a::Int", "hash(a, 1)") == find_run_messages("a", "hash(a, 1)") == ["the seed of `hash` is a UInt64, the value gives Int"]
    @test find_run_messages("a", "hash(a, UInt64(1), 2)") == ["`hash` needs 1 or 2 values, as in `hash(x)` and `hash(x, seed)`"]
    @test find_run_messages("a", "isequal(a, 1, 2)") == ["`isequal` needs 2 values"]
    # As for `==(a)`, the language has no function for a comparison with one value.
    for (arguments, type) in ("a" => "Any", "a::Int" => "Int", "a::Name" => "Name")
        @test find_run_messages(arguments, "isequal(a)") == ["there is no method isequal($type); the language compares two values, and `isequal(value)` needs a method of the program, " *
                                                            "such as `function Base.isequal(value)`, or a closure `x -> isequal(x, value)`"]
    end

    # The types of the results are known before the bodies, so a method of each function has the type of the language.
    @test find_messages("function Base.hash(a::Name, seed::UInt64)\n    return 1\nend\n") == ["a method of `Base.hash` gives a UInt64, the value gives Int"]
    @test find_messages("function Base.hash(a::Name, seed::UInt64)::Int\n    return 1\nend\n") ==
          ["a method of `Base.hash` gives a UInt64; write `::UInt64` behind its arguments, and give such a value"]
    # The run tests a value of an open type that can fit.
    @test find_messages("function Base.isequal(a::Name, b::Name)\n    return Any[1][1]\nend\nfunction Base.hash(a::Name, seed::UInt64)\n    return Integer[1][1]\nend\n") == []
    @test find_messages("function Base.isequal(a::Name, b::Name)\n    return AbstractString[\"a\"][1]\nend\n") == ["a method of `Base.isequal` gives a Bool, the value gives AbstractString"]
    @test find_messages("function Base.isequal(value)\n    return 1\nend\nfunction find_one(value)::Int\n    return isequal(value)\nend\n") == []
    # `UInt` is another name of `UInt64`, and so are the names of C for it.
    for type in ("UInt", "Csize_t", "Culong")
        @test find_messages("function Base.hash(a::Name, seed::$type)::$type\n    return hash(1, seed)\nend\n") == []
    end
    for arguments in ("a::Name", "a::Name, seed", "a::Name, seed::Int", "a::Name, seed::UInt64 = UInt64(1)", "a::Name, seed::UInt64, b::Int")
        @test_throws "a method of `Base.hash` has the value and then the seed with the type UInt64, as in `Base.hash(name::Name, seed::UInt64)`; `hash(name)` calls it" ask_about(
            structs * "function Base.hash($arguments)\n    return UInt64(1)\nend\n")
    end
    @test_throws "needs an argument that takes only structs and abstract types of the program" ask_about("function Base.hash(a::Int, seed::UInt64)\n    return seed\nend\n")
end

# A program that needs the function which Julia gives for `isequal(x)` writes it, as for `==(x)`.
@testset "a method of `isequal` with one value" begin
    text = KEY_TYPES * """
        struct EqualTo <: Function
            x::Any
        end
        function (test::EqualTo)(value)
            return isequal(value, test.x)
        end
        function Base.isequal(value)
            return EqualTo(value)
        end
        function find_first(test::Function, values::Vector{Any})
            for index in 1:length(values)
                if test(values[index])::Bool
                    return index
                end
            end
            return 0
        end
        function make_test(action, value)
            return action(value)
        end
        function run(argument::String)
            values = Any[1, "a", NaN, Name("b", 2), [1.0]]
            return string(find_first(isequal(argument), values), find_first(isequal(NaN32), values), find_first(isequal(Name("c", 2)), values), find_first(make_test(isequal, [1])::Function, values),
                          find_first(isequal(-0.0), values))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, ["run" => "a"]; is_direct) == []
    end
end

# The number of a value that can change comes from the run at the first ask, so its hash can be another one in the next run.
@testset "the facts of a method that hashes a value" begin
    text = """
        mutable struct Pen
            width::Int
        end
        function get_hash(value)
            declares(same_result)
            return hash(value)
        end
        function run(argument::String)
            return string(get_hash(argument) == get_hash("a"))
        end
        function run_pen(argument::String)
            return string(get_hash(Pen(1)) == get_hash(argument))
        end
        """
    results = run_calls(compile_program(text), ["run" => "a", "run_pen" => "a"])
    @test results[1].text == "true"
    @test (results[2].exception, results[2].text) == ("DeclarationError", "`get_hash(Any)` declares `same_result`, and its run called the function `objectid`")
    keep(arguments, value) = last.(find_errors(ask_about(text * "function check($arguments)\n    keeps(same_result, !makes, exact_types)\n    return $value\nend\n")))
    for arguments in ("value::Int", "value::Vector{Float64}", "value::Tuple{String,Symbol}"), value in ("hash(value)", "hash(value, UInt64(1))", "isequal(value, value)")
        @test keep(arguments, value) == []
    end
    @test startswith(first(keep("value::Pen", "hash(value)")), "`check(Pen)` keeps `same_result`, and this call can give another result each time")
    @test keep("value::Pen", "isequal(value, value)") == []
end

# The machine code has the hash of a text, and the run process has it for a value of an open type. It reads 16, 8, 4 or 1 bytes at a time, so each length has a test.
@testset "each byte of a text changes its hash, which is one number for an exact and for an open type" begin
    text = """
        function run_text_hash(text::String)
            open = Any[text]
            return string(objectid(text), " ", objectid(text) == objectid(open[1]), " ", hash(text) == hash(open[1]))
        end
        """
    texts = [repeat('a', count) for count in 0:50]
    append!(texts, [string(repeat('a', place - 1), 'b', repeat('a', count - place)) for count in 1:50 for place in 1:count])
    results = [split(result.text) for result in run_calls(compile_program(text), ["run_text_hash" => text for text in texts])]
    @test allunique(first.(results)) && all(result -> result[2:3] == ["true", "true"], results)
    # An index uses the low bits. 1,275 texts in 65,536 places give about 12 pairs with one place.
    @test length(unique(parse(UInt64, result[1]) % UInt16 for result in results)) > length(texts) - 40
end
