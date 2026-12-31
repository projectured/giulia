# The answers of `compare` in the server in the language: which changes an agent selects, the names and the counts in each group, and the form that fits.

using Giulia: ANSWER_LIMIT
using Random: MersenneTwister

load_helpers("ComparedPart", "InstanceUse", "NewServerUse", "ServerUse")

# `print_bill` reaches a constant, a field, both methods of `round_price`, and a method that only its own operator calls. `main.gl` has functions that it does not reach.
const BILL = """
    # group bill.gl

    # The prices of the shop.

    const PRICE = 250

    struct Line
        count::Int
        weight::Int
    end

    struct Money
        cents::Int
    end

    function Base.:(+)(a::Money, b::Money)
        return Money(a.cents + b.cents)
    end

    # A price without a part of a cent.
    function round_price end

    function round_price(cents::Int)
        return cents
    end

    function round_price(money::Money)
        return money
    end

    function compute_line(line::Line)
        return Money(round_price(line.count * PRICE))
    end

    function apply_rounding(round_value, money::Money)
        return round_value(money)
    end

    function print_bill(line::Line)
        return apply_rounding(round_price, compute_line(line) + Money(1)).cents
    end

    # group main.gl

    function compute_tax(cents::Int)
        return div(cents, 5)
    end

    function get_weight(line::Line)
        return line.weight
    end

    function test_tax()
        return compute_tax(10) == 2
    end
    """

read_json(text) = first(read_json_value(text))

"Call a function with a function that sends a command to a server with the program of the branch `main`, and that gives the answer as a text."
function with_program(action, program)
    mktempdir() do folder
        with_new_server(folder) do send
            ask(arguments...; input = "") = chomp(last(send(arguments...; input)))
            ask("set", "main", "--whole"; input = program)
            action(ask)
        end
    end
end

"The names in an answer with the lines, or in one with the groups."
list_names(answer) = haskey(answer, "changes") ? [change["slot"] for change in answer["changes"]] :
                     sort!([name for group in answer["groups"] for (key, names) in group if key != "group" for name in names])

@testset "the answers of compare" begin
    @testset "an agent selects changes and names a form" begin
        with_program(BILL) do ask
            ask("branch", "agent-a", "main")
            ask("set", "agent-a", "main.gl"; input = """
                # In cents.
                const PRICE = 300
                function Base.:(+)(a::Money, b::Money)
                    return Money(b.cents + a.cents)
                end
                function round_price(money::Money)
                    return Money(round_price(money.cents))
                end
                function compute_tax(cents::Int)
                    return div(cents, 4)
                end
                function get_count(line::Line)
                    return line.count
                end
                """)
            ask("delete", "agent-a", "test_tax"), ask("rename", "agent-a", "get_weight", "find_weight"), ask("move", "agent-a", "compute_line", "line.gl")
            compare(words...) = replace(ask("compare", "main", "agent-a", words...), r"^\{\"old_program\": \d+, \"program\": \d+, " => "{")
            names(words...) = list_names(read_json(compare(words...)))
            all_names = ["+(Money, Money)", "PRICE", "compute_line(Line)", "compute_tax(Int)", "find_weight", "get_count(Line)", "line.gl", "round_price(Money)", "test_tax()"]
            @test names() == all_names
            # The names in each group: a definition that went away is in its group of the first branch, and a moved one in its new group.
            @test compare("--names") == string("""{"groups": [{"group": "bill.gl", "changed": ["+(Money, Money)", "PRICE", "round_price(Money)"]}, """,
                                               """{"group": "line.gl", "added": ["line.gl"], "moved": ["compute_line(Line)"]}, """,
                                               """{"group": "main.gl", "added": ["get_count(Line)"], "removed": ["test_tax()"], "changed": ["compute_tax(Int)"], "renamed": ["find_weight"]}]}""")
            @test compare("--counts") == string("""{"groups": [{"group": "bill.gl", "changed": 3}, {"group": "line.gl", "added": 1, "moved": 1}, """,
                                                """{"group": "main.gl", "added": 1, "removed": 1, "changed": 1, "renamed": 1}]}""")
            # The names of things in one of the two branches. The name of a function means its methods, and a field means its struct.
            @test names("PRICE", "round_price") == ["PRICE", "round_price(Money)"] == names("round_price(Money)", "PRICE")
            @test contains(compare("PRICE"), """{"changes": [{"slot": "PRICE", "change": "changed", "version": {"old": 1, "new": 2}, "lines": [{"line": 1, "old": ["const PRICE = 250"], "new": ["# In cents.", "const PRICE = 300"]}]}]}""")
            @test names("get_weight") == names("find_weight(Line)") == ["find_weight"] && names("test_tax") == ["test_tax()"]
            @test names("round_price(Int)") == names("Line.count") == [] && compare("Line", "--names") == """{"groups": []}"""
            # The groups of one of the two branches.
            @test names("--in", "line.gl") == ["compute_line(Line)", "line.gl"] && "compute_line(Line)" in names("--in", "bill.gl") && names("--in", "main.gl", "line.gl") == setdiff(all_names, ["+(Money, Money)", "PRICE", "round_price(Money)"])
            # What a function reaches: a constant, the operator of a struct, and a method that only its value calls.
            reached = ["+(Money, Money)", "PRICE", "compute_line(Line)", "round_price(Money)"]
            @test names("--reached-by", "print_bill") == names("--reached-by", "print_bill(Line)", "--names") == reached
            @test names("--reached-by", "compute_line") == ["PRICE", "compute_line(Line)"] && names("--reached-by", "test_tax") == ["compute_tax(Int)", "test_tax()"]
            @test names("--reached-by", "compute_line", "test_tax") == ["PRICE", "compute_line(Line)", "compute_tax(Int)", "test_tax()"]
            # Each selection makes the part smaller.
            @test names("--reached-by", "print_bill", "--in", "line.gl") == ["compute_line(Line)"] && names("PRICE", "compute_tax", "--reached-by", "print_bill") == ["PRICE"]
            @test compare("PRICE", "get_count", "--in", "main.gl", "--counts") == """{"groups": [{"group": "main.gl", "added": 1}]}"""
            # The other direction has the names of `main`.
            @test list_names(read_json(ask("compare", "agent-a", "main", "--reached-by", "get_weight"))) == ["get_weight"]
            # The new name of a field belongs to its struct.
            ask("branch", "agent-b", "main"), ask("rename", "agent-b", "Line.count", "amount")
            for words in (("Line",), ("Line.count",), ("Line.amount",), ("--reached-by", "compute_line"), ("--reached-by", "Line"))
                @test list_names(read_json(ask("compare", "main", "agent-b", words...))) == ["Line.amount"]
            end
            # `compute_line` still uses the deleted constant, and its number means it in this branch. In the other branch, it is back with another name.
            ask("branch", "agent-c", "main"), ask("delete", "agent-c", "PRICE"), ask("branch", "agent-d", "agent-c")
            deleted = match(r"PRICE[₀-₉]+", ask("show", "agent-c", "compute_line")).match
            ask("set", "agent-d", "bill.gl"; input = "const $deleted = 250"), ask("rename", "agent-d", "PRICE", "COST")
            for words in ((deleted,), ("COST",), ("--reached-by", deleted), ("--reached-by", "compute_line")), (branches, change) in (("agent-c", "agent-d") => "added", ("agent-d", "agent-c") => "removed")
                @test [(change["slot"], change["change"]) for change in read_json(ask("compare", branches..., words...))["changes"]] == [("COST", change)]
            end
            @test list_names(read_json(ask("compare", "agent-c", "agent-d", deleted, "--in", "bill.gl"))) == []
            for (words, message) in (("nothing",) => "the two programs have no nothing", ("--in", "nothing.gl") => "the two programs have no group nothing.gl",
                                     ("--reached-by", "nothing") => "the two programs have no nothing", ("bill.gl",) => "bill.gl is a group, and --in takes the groups",
                                     ("--reached-by", "bill.gl") => "bill.gl is a group, and --in takes the groups")
                @test compare(words...) == """{"error": "$message"}"""
            end
            for words in (("--in",), ("--reached-by",), ("--in", "--reached-by", "PRICE"), ("--reached-by", "PRICE", "--in"), ("--names", "--counts"))
                @test ask("compare", "main", "agent-a", words...) == chomp(Giulia.write_usage("compare"))
            end
            @test ask("compare", "main", "--names") == chomp(Giulia.write_usage("compare"))
        end
    end

    # Both branches deleted the constant `PRICE`, which `compute_line` still uses, and one of them gave it another name before. The changed name is in no group.
    @testset "the model of a part of the changes knows a change in no group" begin
        mktempdir() do folder
            with_server(; draw_seed = () -> UInt64(7)) do server
                with_new_server(folder; seed = 7) do send
                    for (words, input) in (("set", "main", "--whole") => BILL, ("branch", "agent-a", "main") => "", ("branch", "agent-b", "main") => "", ("delete", "agent-a", "PRICE") => "",
                                           ("rename", "agent-b", "PRICE", "COST") => "", ("delete", "agent-b", "COST") => "")
                        @test ask_server(server, words...; input).is_good && first(send(words...; input)) == 0
                    end
                    groups = read_json(last(send("compare", "agent-a", "agent-b", "--names")))["groups"]
                    @test length(groups) == 1 && groups[1]["group"] == "" && length(groups[1]["renamed"]) == 1
                    parts = [compare_random_part(MersenneTwister(seed), server, folder, "agent-a", "agent-b", checked -> ["compute_line"]) for seed in 1:8]
                    @test sum(part.changes for part in parts) > 0 && all(part -> part.different == 0, parts)
                end
            end
        end
    end

    # The search for the lines ends when the rest can not fit, and it must not end when the rest just fits. A text in one of the definitions, the first, a middle or the last one of the
    # answer, gives the entries together exactly as many characters as the answer can have, and then one more.
    @testset "the answer has the lines of all changes when they just fit" begin
        make_works(numbers, sign) = join("function work_$number(x::Int)\n    return x $sign $number\nend\n" for number in numbers)
        with_program("# group main.gl\n\n" * make_works(100:149, "+") * "function call_work(x::Int)\n    return later_work(x)\nend\n") do ask
            for (index, name) in enumerate(("a_first", "work_120_more", "z_last"))
                branch = "agent-$index"
                fill(count) = ask("set", branch; input = "function $name()\n    return \"$('x'^count)\"\nend\n")
                ask("branch", branch, "main"), ask("set", branch; input = make_works(100:139, "-")), ask("delete", branch, "work_148")
                ask("rename", branch, "work_149", "last_work"), ask("set", branch; input = "function later_work(x::Int)\n    return x\nend\n"), fill(1)
                compare(words...) = ask("compare", "main", branch, words...)
                measure() = length(match(r"\"changes\": (\[.*\])\}$", compare("--all"))[1])
                @test Set(change["change"] for change in read_json(compare("--all"))["changes"]) == Set(["added", "removed", "changed", "bound", "renamed"])
                size = measure()
                for (count, key) in (ANSWER_LIMIT => "changes", ANSWER_LIMIT + 1 => "groups")
                    fill(1 + count - size)
                    @test measure() == count && haskey(read_json(compare()), key)
                end
                @test list_names(read_json(compare())) == list_names(read_json(compare("--names", "--all"))) == sort(list_names(read_json(compare("--all"))))
            end
        end
    end

    @testset "list and uses take what a definition reaches" begin
        with_program(BILL) do ask
            slots(words...) = [found[1] for found in eachmatch(r"\"slot\": \"([^\"]*)\"", ask(words...))]
            reached = ["PRICE", "Line", "Money", "+(Money, Money)", "round_price", "round_price(Int)", "round_price(Money)", "compute_line(Line)", "apply_rounding(Any, Money)", "print_bill(Line)"]
            @test slots("list", "main", "--reached-by", "print_bill") == reached == slots("list", "main", "--reached-by", "print_bill", "--in", "bill.gl")
            @test slots("list", "main", "--reached-by", "print_bill", "--in", "main.gl") == [] && slots("list", "main", "--reached-by", "test_tax") == ["compute_tax(Int)", "test_tax()"]
            @test slots("list", "main", "cents", "--reached-by", "compute_line") == ["Money", "round_price(Int)"]
            # The comment of a group belongs to no definition.
            @test slots("list", "main", "shop") == ["bill.gl"] && slots("list", "main", "shop", "--reached-by", "print_bill") == []
            @test slots("uses", "main", "Line", "--reached-by", "get_weight") == ["get_weight(Line)"] && slots("uses", "main", "Line.count", "--reached-by", "get_weight") == []
            @test ask("list", "main", "--reached-by", "nothing") == """{"error": "the program has no nothing"}"""
            @test ask("list", "main", "--reached-by") == chomp(Giulia.write_usage("list")) && ask("uses", "main", "--reached-by", "PRICE") == chomp(Giulia.write_usage("uses"))
        end
    end

    @testset "a definition reaches each method that it can call" begin
        with_program("""
            # group main.gl

            struct Box{T}
                value::T
            end

            function measure(x::Int)
                return x
            end

            function measure(x::Bool)
                return 1
            end

            function measure_box(box::Box{T}) where {T}
                return measure(box.value)
            end

            function apply(f, x)
                return f(x)
            end

            function start_general()
                return measure_box(Box(true))
            end

            function start_wrong()
                return measure(1) + measure(unknown())
            end

            function start_value()
                return measure(1) + apply(measure, true)
            end

            function start_single()
                return measure(1)
            end

            function start_closure()
                return apply(x -> measure(x), 2)
            end

            function start_typed_closure()
                return apply((x::Int) -> measure(x), 2)
            end

            function measure_two(box::Box{T}; second = measure(1)) where {T}
                return second
            end

            function start_keyword()
                return measure_two(Box("a"); second = 2)
            end

            abstract type Limit end

            struct AtLeast <: Limit
                least::Int
            end

            function (limit::Limit)(value::Bool)
                return measure(value)
            end

            function (limit::AtLeast)(value::Int)
                return measure(value)
            end

            function start_called_value()
                return apply(AtLeast(3), 5)
            end
            """) do ask
            list_slots(name) = [found[1] for found in eachmatch(r"\"slot\": \"([^\"]*)\"", ask("list", "main", "--reached-by", name))]
            list_measures(name) = filter(startswith("measure("), list_slots(name))
            # A call that selects its method in the run, one that the checker can not decide, a function as a value, and a closure whose argument has no type.
            @test all(name -> list_measures(name) == ["measure(Int)", "measure(Bool)"], ("start_general", "start_wrong", "start_value", "start_closure"))
            @test list_measures("start_single") == list_measures("start_typed_closure") == list_measures("start_keyword") == ["measure(Int)"]
            # Any code that gets a value can call it, so a type comes with these methods.
            called = ["Limit", "AtLeast", "(::Limit)(Bool)", "(::AtLeast)(Int)"]
            @test list_slots("start_called_value") == ["measure(Int)", "measure(Bool)", "apply(Any, Any)", called..., "start_called_value()"]
            @test list_slots("AtLeast") == ["measure(Int)", "measure(Bool)", called...]
            # The name of a struct, or of a field of it, selects the struct with the methods of the call of its values.
            ask("branch", "agent-a", "main"), ask("set", "agent-a"; input = "function (limit::AtLeast)(value::Int)\n    return value > limit.least\nend")
            @test all(name -> list_names(read_json(ask("compare", "main", "agent-a", name))) == ["(::AtLeast)(Int)"], ("AtLeast", "AtLeast.least"))
        end
    end

    @testset "a definition reaches the call of a macro and the value of a constant" begin
        with_program("""
            # group main.gl

            macro keep(target)
                return target
            end

            const FULL = 100

            @keep begin
                struct Crate
                    size::Int = FULL
                end

                const HALF = 50
            end

            function measure(x::Int)
                return x
            end

            function measure(x::Bool)
                return 1
            end

            function apply(f, x)
                return f(x)
            end

            const SIZE = apply(measure, 2)

            function start_crate(crate::Crate)
                return crate.size
            end

            function start_constant()
                return SIZE
            end
            """) do ask
            list_slots(command...) = [found[1] for found in eachmatch(r"\"slot\": \"([^\"]*)\"", ask(command...))]
            list_reached(name) = list_slots("list", "main", "--reached-by", name)
            # The call has one text and one line in the list, so each of its definitions brings the call, with the macro and with what the text names.
            crate = filter(slot -> contains(slot, "keep") || slot == "FULL", list_slots("list", "main", "--in", "main.gl"))
            @test length(crate) == 3 && list_reached("Crate") == list_reached("HALF") == crate && list_reached("start_crate") == [crate; "start_crate(Crate)"]
            # The code of the constant gives a function to `apply`, which can call each of its methods.
            @test list_reached("SIZE") == ["measure(Int)", "measure(Bool)", "apply(Any, Any)", "SIZE"] && list_reached("start_constant") == [list_reached("SIZE"); "start_constant()"]
            ask("branch", "agent-a", "main"), ask("set", "agent-a"; input = "function measure(x::Bool)\n    return 2\nend\nconst FULL = 200")
            @test all(name -> list_names(read_json(ask("compare", "main", "agent-a", "--reached-by", name))) == ["measure(Bool)"], ("SIZE", "start_constant"))
            @test all(name -> list_names(read_json(ask("compare", "main", "agent-a", "--reached-by", name))) == ["FULL"], ("HALF", "start_crate"))
        end
    end

    # A test, a new definition that gives it another result, and the name of this definition. The test does not call it, and no text that the test reaches names it.
    @testset "a test reaches $name" for (name, value, added, slot) in [
        ("a new method that a value of an open type selects", "open_it(Label(1))[2] == 2", "function Base.getindex(label::Label, place::Int)\n    return place\nend", "getindex(Label, Int)"),
        ("such a method with an error", "open_it(Label(1))[2] == 2", "function Base.getindex(label::Label, place::Int)\n    return find_nothing(place)\nend", "getindex(Label, Int)"),
        ("such a method for a type that it does not reach", "open_it([1, 2])[2] == 2", "function Base.getindex(other::Other, place::Int)\n    return find_nothing(place)\nend", "getindex(Other, Int)"),
        ("a method of `==` that takes the hash away", "hash(Label(1)) == hash(Label(1))", "function Base.:(==)(first::Label, second::Label)\n    return first.size === second.size\nend",
         "==(Label, Label)"),
        ("a struct whose field gives the read of an abstract type another type", "get_small_size(Label(1)) == 1", "struct Wide <: Mark\n    size::Bool\nend", "Wide"),
        ("an own property of a value with a known type", "Label(1).size == 1", "function Base.getproperty(label::Label, name::Symbol)\n    return 2 * getfield(label, name)\nend", "getproperty(Label, Symbol)"),
        ("an own property of a value of an open type", "open_it(Label(1)).size == 1", "function Base.getproperty(label::Label, name::Symbol)\n    return 2 * getfield(label, name)\nend", "getproperty(Label, Symbol)"),
        ("an own property with an error", "open_it(Label(1)).size == 1", "function Base.getproperty(label::Label, name::Symbol)\n    return find_nothing(label, name)\nend", "getproperty(Label, Symbol)"),
        ("a new type in the list of the types below a type", "length(subtypes(Mark)) == 1", "struct Dot <: Mark\nend", "Dot"),
        ("a new method in the list of the types of an argument", "length(list_argument_types(double, 1)) == 1", "function double(other::Other)\n    return 2\nend", "double(Other)"),
        ("a new method that a `hasmethod` asks for beside a call of another one", "double(1) == 2 && !hasmethod(double, Tuple{Other})", "function double(other::Other)\n    return 2\nend", "double(Other)"),
        ("a new method that an `applicable` asks for with a value that only the run knows", "!applicable(double, open_it(Other(1)))", "function double(other::Other)\n    return 2\nend", "double(Other)"),
        ("a new method that a `hasmethod` of a value asks for", "!hasmethod(open_it(double), Tuple{Other})", "function double(other::Other)\n    return 2\nend", "double(Other)"),
        # A method with type parameters stands between these definitions and the test, so only its code for the types of the call has them.
        ("a method of `==` for a type parameter", "is_same(Label(1), Label(1))", "function Base.:(==)(first::Label, second::Label)\n    return false\nend", "==(Label, Label)"),
        ("such a method for the elements of an array", "is_same([Label(1)], [Label(1)])", "function Base.:(==)(first::Label, second::Label)\n    return false\nend", "==(Label, Label)"),
        ("such a method behind a closure", "call_it(label -> is_same(label, Label(1)), Label(1)) === true", "function Base.:(==)(first::Label, second::Label)\n    return false\nend", "==(Label, Label)"),
        ("such a method behind a default value", "is_like(Label(1))", "function Base.:(==)(first::Label, second::Label)\n    return false\nend", "==(Label, Label)"),
        ("such a method behind a keyword", "is_like(Label(1), Label(1); limit = Label(1))", "function Base.:(==)(first::Label, second::Label)\n    return false\nend", "==(Label, Label)"),
        ("an own property of a type parameter", "get_size(Label(1)) == 1", "function Base.getproperty(label::Label, name::Symbol)\n    return 2 * getfield(label, name)\nend", "getproperty(Label, Symbol)"),
        ("an own text of a type parameter", "write_it(Label(1)) == \"Label(1)\"", "function Base.show(io::IO, label::Label)\n    print(io, \"label\")\nend", "show(IO, Label)"),
        ("an own `convert` to a type parameter", "make_list(Label, 3)[1].size == 3", "function Base.convert(::Type{Label}, size::Int)::Label\n    return Label(size)\nend", "convert(Type{Label}, Int)"),
        ("a new type below a type parameter", "count_types(Mark) == 1", "struct Dot <: Mark\nend", "Dot")]
        text = """
            # group main.gl

            abstract type Mark end

            struct Label <: Mark
                size::Int
            end

            struct Other
                count::Int
            end

            function open_it(value)::Any
                return value
            end

            function double(size::Int)
                return 2 * size
            end

            function is_small(label::Label)
                mark = open_it(label)::Mark
                return mark.size * 2 < 10
            end

            function get_small_size(label::Label)
                requires(is_small(label))
                return label.size
            end

            function call_it(work, value)
                return work(value)
            end

            function is_same(first::T, second::T) where {T}
                return first == second
            end

            function is_like(first::T, second::T = first; limit::T = second) where {T}
                return is_same(first, second) && is_same(second, limit)
            end

            function get_size(value::T) where {T}
                return value.size
            end

            function write_it(value::T) where {T}
                return "\$value"
            end

            function make_list(::Type{T}, size) where {T}
                return T[size]
            end

            function count_types(::Type{T}) where {T}
                return length(subtypes(T))
            end

            function test_label()
                return $value
            end
            """
        with_program(text) do ask
            ask("branch", "agent-a", "main")
            ask("set", "agent-a"; input = added)
            results = [read_json(ask("test", branch, "--all")) for branch in ("main", "agent-a")]
            @test !allequal(result -> (result["passed"], [problem["outcome"] for problem in result["problems"]], length(result["blocked"])), results)
            @test list_names(read_json(ask("compare", "main", "agent-a", "--reached-by", "test_label"))) == [slot]
            @test contains(ask("list", "agent-a", "--reached-by", "test_label"), "\"slot\": \"$slot\"")
        end
    end

    @testset "the types of a call say what a method with a type parameter reaches" begin
        with_program("""
            # group main.gl

            struct Label
                size::Int
            end

            function open_it(value)::Any
                return value
            end

            function is_same(first::T, second::T) where {T}
                return first == second
            end
            """) do ask
            ask("branch", "agent-a", "main")
            ask("set", "main"; input = "function Base.:(==)(first::Label, second::Label)\n    return first.size == second.size\nend\nfunction test_number()\n    return is_same(1, 1)\nend\n" *
                                       "function test_label()\n    return is_same(Label(1), Label(1))\nend\nfunction test_open()\n    return is_same(open_it(1), open_it(1))\nend")
            list_slots(name) = Set(found[1] for found in eachmatch(r"\"slot\": \"([^\"]*)\"", ask("list", "main", "--reached-by", name)))
            method = only(filter(startswith("is_same("), list_slots("test_number")))
            @test list_slots("test_number") == Set([method, "test_number()"])
            @test list_slots("test_label") == Set([method, "test_label()", "Label", "==(Label, Label)"])
            # A call that selects its method in the run, and the method itself, can have each type.
            @test list_slots("test_open") == Set([method, "test_open()", "open_it(Any)", "Label", "==(Label, Label)"]) && list_slots("is_same") == Set([method, "Label", "==(Label, Label)"])
            # A merge of the test brings what this call uses, also when the method with the type parameter is in both branches (fault 333).
            @test !contains(ask("merge", "main", "agent-a", "--only", "test_number", "--with-used"), "==(Label, Label)")
            @test contains(ask("merge", "main", "agent-a", "--only", "test_label", "--with-used"), "\"slot\": \"==(Label, Label)\"")
        end
    end

    @testset "each form gives a definition the same change" begin
        make(name, value) = "function $name(x::Int)\n    return $value\nend\n"
        with_program("# group main.gl\n\n" * make("wrap", "x") * make("turn", "x") * make("use_wrap", "wrap(x)") * make("use_later", "later(x)") * make("use_both", "wrap(x) + 1") * make("use_none", "x + 1") * make("use_other", "wrap(x)") * make("use_text", "ncodeunits(\"a \$LATER\")")) do ask
            ask("branch", "agent-a", "main")
            # `later` and `LATER` get a thing, and `wrap` gets another one. So the first difference of each caller is in the place of a name.
            ask("rename", "agent-a", "wrap", "old_wrap")
            ask("set", "agent-a"; input = "const LATER = 1\n" * make("later", "x") * make("wrap", "x + 2") * make("use_wrap", "wrap(x)") * make("use_both", "turn(x) + 1") * make("use_none", "x + 10") * make("use_other", "x"))
            changes = Dict("later(Int)" => "added", "wrap(Int)" => "added", "old_wrap" => "renamed", "use_wrap(Int)" => "bound", "use_later(Int)" => "bound", "use_text(Int)" => "bound", "LATER" => "added",
                           "use_both(Int)" => "changed", "use_none(Int)" => "changed", "use_other(Int)" => "changed")
            compare(form) = read_json(ask("compare", "main", "agent-a", form, "--all"))
            lines = read_json(ask("compare", "main", "agent-a"))["changes"]
            @test Dict(change["slot"] => change["change"] for change in lines) == changes
            @test Dict(name => key for (key, names) in only(compare("--names")["groups"]) if key != "group" for name in names) == changes
            @test only(compare("--counts")["groups"]) == Dict("group" => "main.gl", "added" => 3, "renamed" => 1, "bound" => 3, "changed" => 3)
        end
    end

    @testset "a union whose type gets its thing is bound in each form" begin
        take(name, type) = "function $name(x::$type)\n    return 1\nend\n\n"
        ask_type(name, test) = "function $name(x::Int)\n    return $test\nend\n\n"
        with_program("# group main.gl\n\n" * take("take_box", "Union{Box,Int}") * take("take_zoo", "Union{Int,Zoo}") * take("take_boxes", "Vector{Union{Box,Int}}") * ask_type("is_box", "x isa Union{Box,Int}") *
                     ask_type("is_other", "x isa Union{Box,Int}") * ask_type("is_large", "x isa Union{Int,Zoo} && x > 1")) do ask
            ask("branch", "agent-a", "main")
            # The content of a union has its types in the order of their texts, and a type with a thing has a long number as its text. So `Box` moves behind `Int` when it gets its thing.
            ask("set", "agent-a", "main.gl"; input = "struct Box\n    a::Int\nend\n\nstruct Zoo\n    a::Int\nend\n\n" * ask_type("is_other", "x isa Union{Bool,Box}") *
                                                     ask_type("is_large", "x isa Union{Int,Zoo} && x > 2"))
            changes = Dict("Box" => "added", "Zoo" => "added", "take_box" => "bound", "take_zoo" => "bound", "take_boxes" => "bound", "is_box" => "bound", "is_other" => "changed", "is_large" => "changed")
            get_name(slot) = first(split(slot, '('))
            compare(words...) = read_json(ask("compare", "main", "agent-a", words...))
            @test Dict(get_name(change["slot"]) => change["change"] for change in compare("--all")["changes"]) == changes
            @test Dict(get_name(slot) => key for (key, slots) in only(compare("--names")["groups"]) if key != "group" for slot in slots) == changes
            @test only(compare("--counts")["groups"]) == Dict("group" => "main.gl", "added" => 2, "bound" => 4, "changed" => 2)
        end
    end

    @testset "the answer has the most exact form that fits" begin
        work(name, count, value) = join("function $(name)_$index()\n    return $value\nend\n\n" for index in 1:count)
        long_name = "work_with_a_name_" * repeat("long_", 20)
        with_program("# group main.gl\n\n" * work("work", 500, 1) * "# group other.gl\n\n" * work(long_name, 150, 1)) do ask
            foreach(branch -> ask("branch", branch, "main"), ("agent-a", "agent-b", "agent-c"))
            ask("set", "agent-a"; input = work("work", 500, 2)), ask("set", "agent-b"; input = work("work", 500, 2) * work(long_name, 150, 2)), ask("set", "agent-c"; input = work("work", 50, 2))
            compare(words...) = read_json(ask("compare", "main", words...))
            is_short(words...) = length(ask("compare", "main", words...)) < ANSWER_LIMIT + 100
            # All lines fit, then only the names, and then only the counts.
            @test length(compare("agent-c")["changes"]) == 50 && !haskey(compare("agent-c"), "left_out")
            names = compare("agent-a")
            @test length(only(names["groups"])["changed"]) == 500 && !haskey(names, "left_out") && is_short("agent-a")
            counts = compare("agent-b")
            @test counts["groups"] == [Dict("group" => "main.gl", "changed" => 500), Dict("group" => "other.gl", "changed" => 150)] && !haskey(counts, "left_out")
            # A form that the agent named stays, and `left_out` counts the missing names.
            named = compare("agent-b", "--names")
            @test length(list_names(named)) + named["left_out"] == 650 && length(list_names(named)) > 500 && is_short("agent-b", "--names")
            @test length(ask("compare", "main", "agent-b", "--names")) > 0.9ANSWER_LIMIT
            @test length(list_names(compare("agent-b", "--names", "--all"))) == 650 && length(compare("agent-b", "--all")["changes"]) == 650
            @test compare("agent-b", "--counts", "--all") == counts == compare("agent-b", "--counts")
            # A part of the changes can fit with its lines.
            @test length(compare("agent-b", "work_7", "work_8")["changes"]) == 2
        end
    end
end
