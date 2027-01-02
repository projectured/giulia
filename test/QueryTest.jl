# The queries of an agent: where a thing is used, what a program holds, where a text stands, and how two programs differ.

using Giulia: ANSWER_LIMIT, write_json

load_helpers("Example", "NamedProgram", "QueryComparison", "ServerUse")

# Two functions have two methods, a field is in two structs, and one call takes more than one line.
const SHOP = """
    # The price of one thing in cents.
    const PRICE = 250

    struct Order
        count::Int
        is_paid::Bool
    end

    struct Shop
        orders::Vector{Order}
        count::Int
    end

    # The money for an order.
    #
    # An order without a thing costs nothing.
    function compute_price(order::Order)
        return compute_price(order.count)
    end

    function compute_price(count::Int)
        return count * PRICE
    end

    function add_order!(shop::Shop, count::Int)
        push!(shop.orders, Order(count, count == 0))
    end

    function compute_income(shop::Shop)
        sum = 0
        for order in shop.orders
            if order.is_paid     # the others pay later
                sum = sum + compute_price(order)
            end
        end
        return sum
    end
    """

const TESTS = """
    function compute_number_of_the_day(day::Int)
        return rem(day, 7)
    end

    function make_test_shop()
        return Shop([Order(compute_number_of_the_day(1000000), true), Order(compute_number_of_the_day(2000000), false)], 2)
    end

    function test_income()
        shop = make_test_shop()
        add_order!(shop, 1)
        return compute_income(shop) == compute_price(1) + shop.count
    end
    """

"Call a function with a function that sends a command to a server, and that gives the answer without the number of its program."
function with_shop(action)
    with_server() do server
        ask(arguments...; input = "") = replace(chomp(ask_server(server, arguments...; input).text), r"^\{\"program\": \d+, " => "{")
        ask("set", "main", "shop.gl"; input = "# A shop.\n\n" * SHOP), ask("set", "main", "test.gl"; input = TESTS)
        action(ask)
    end
end

@testset "queries" begin
    @testset "where a thing is used" begin
        with_shop() do ask
            @test ask("uses", "main", "PRICE") == """{"uses": [{"thing": "PRICE", "definitions": [{"slot": "compute_price(Int)", "lines": ["return count * PRICE"]}]}]}"""
            # A struct as a type, in an array, and as a call. A call comes with all its lines, and these come one time.
            @test ask("uses", "main", "Order") == string(
                """{"uses": [{"thing": "Order", "definitions": [{"slot": "Shop", "lines": ["orders::Vector{Order}"]}, """,
                """{"slot": "compute_price(Order)", "lines": ["function compute_price(order::Order)"]}, """,
                """{"slot": "add_order!(Shop, Int)", "lines": ["push!(shop.orders, Order(count, count == 0))"]}, """,
                """{"slot": "make_test_shop()", "lines": ["return Shop([Order(compute_number_of_the_day(1000000), true),", """,
                """"Order(compute_number_of_the_day(2000000), false)], 2)"]}]}]}""")
            @test contains(ask("uses", "main", "Shop", "--in", "test.gl"), """"lines": ["return Shop([Order(compute_number_of_the_day(1000000), true),\\n             Order(compute_number_of_the_day(2000000), false)], 2)"]""")
            # The fields of two structs have one name.
            @test ask("uses", "main", "Order.count") == """{"uses": [{"thing": "Order.count", "definitions": [{"slot": "compute_price(Order)", "lines": ["return compute_price(order.count)"]}]}]}"""
            @test ask("uses", "main", "Shop.count", "Order.is_paid") == string(
                """{"uses": [{"thing": "Shop.count", "definitions": [{"slot": "test_income()", "lines": ["return compute_income(shop) == compute_price(1) + shop.count"]}]}, """,
                """{"thing": "Order.is_paid", "definitions": [{"slot": "compute_income(Shop)", "lines": ["if order.is_paid                     # the others pay later"]}]}]}""")
            # A function has the uses of its methods, and a method only those that call it.
            find_users(reference) = [match[1] for match in eachmatch(r"\"slot\": \"([^\"]*)\"", ask("uses", "main", reference))]
            @test find_users("compute_price") == ["compute_price(Order)", "compute_income(Shop)", "test_income()"]
            @test find_users("compute_price(Order)") == ["compute_income(Shop)"]
            @test find_users("compute_price(Int)") == ["compute_price(Order)", "test_income()"]
            # A call in code that never runs calls no method, so only the name of the function finds it.
            ask("set", "main", "dead.gl"; input = "function guess_price(count::Int)\n if count isa Order\n  return compute_price(count)\n end\n return count\nend")
            @test "guess_price(Int)" in find_users("compute_price") && !("guess_price(Int)" in find_users("compute_price(Int)"))
            ask("delete", "main", "guess_price"), ask("delete", "main", "dead.gl")
            # Only some groups.
            @test ask("uses", "main", "compute_price", "add_order!", "--in", "test.gl") == string(
                """{"uses": [{"thing": "compute_price", "definitions": [{"slot": "test_income()", "lines": ["return compute_income(shop) == compute_price(1) + shop.count"]}]}, """,
                """{"thing": "add_order!", "definitions": [{"slot": "test_income()", "lines": ["add_order!(shop, 1)"]}]}]}""")
            @test ask("uses", "main", "test_income") == """{"uses": [{"thing": "test_income", "definitions": []}]}"""
            # A name that has no thing yet, and a field of an object that has no type because of it.
            ask("set", "main", "test.gl"; input = "function test_guess()\n return guess(1).count == guess(2).count\nend")
            @test ask("uses", "main", "guess") == string(
                """{"uses": [], "unbound": [{"name": "guess", "definitions": [{"slot": "test_guess()", "lines": ["return guess(1).count == guess(2).count"]}]}]}""")
            @test contains(ask("uses", "main", "Order.count"), """}]}], "unbound": [{"name": "Order.count", "definitions": [{"slot": "test_guess()",""")
            @test !contains(ask("uses", "main", "Order.count", "--in", "shop.gl"), "unbound")
            # One name can be that of a function and of a field.
            ask("set", "main", "test.gl"; input = "function test_guess()\n first = guess(1)\n return first.guess\nend")
            @test ask("uses", "main", "guess") == """{"uses": [], "unbound": [{"name": "guess", "definitions": [{"slot": "test_guess()", "lines": ["first = guess(1)"]}]}]}"""
            @test ask("uses", "main", "Order.guess") == """{"uses": [], "unbound": [{"name": "Order.guess", "definitions": [{"slot": "test_guess()", "lines": ["return first.guess"]}]}]}"""
            ask("delete", "main", "test_guess")
            # The checker does not know the method of a call with an error, so the call counts for each one.
            ask("set", "main"; input = "function guess()\n return compute_price(unknown())\nend")
            @test find_users("compute_price(Int)") == ["guess()", "compute_price(Order)", "test_income()"]
            @test find_users("compute_price(Order)") == ["guess()", "compute_income(Shop)"]
            # A method of a struct is used only by a call that selects it: not by the name of the struct as a type, and not by a call of the default constructor.
            ask("set", "main"; input = "function Order(text::String)\n return Order(ncodeunits(text), false)\nend\nfunction make_order()\n return Order(\"ab\")\nend")
            @test find_users("Order(String)") == ["make_order()"]
            ask("delete", "main", "Order(String)"), ask("delete", "main", "make_order")
            # An `invoke` uses the method that its types select, and a new name of the function changes it.
            ask("set", "main"; input = "function guess()\n return invoke(compute_price, Tuple{Int}, 3)\nend")
            @test find_users("compute_price(Int)") == ["guess()", "compute_price(Order)", "test_income()"]
            @test find_users("compute_price(Order)") == ["compute_income(Shop)"]
            ask("rename", "main", "compute_price", "find_price")
            @test contains(ask("uses", "main", "find_price(Int)"), "return invoke(find_price, Tuple{Int}, 3)")
            ask("rename", "main", "find_price", "compute_price")
            # A line `precompile` calls the method for its types, as `show` says. This holds for a function of the language too.
            ask("set", "main"; input = "precompile(compute_price, (Int,))\nfunction Base.length(order::Order)\n return order.count\nend\nprecompile(length, (Order,))")
            @test find_users("compute_price(Int)") == ["guess()", "precompile(compute_price, Int)", "compute_price(Order)", "test_income()"]
            @test find_users("compute_price(Order)") == ["compute_income(Shop)"]
            @test contains(ask("show", "main", "compute_price(Int)"), "\"precompile(compute_price, Int)\"")
            @test ask("uses", "main", "length(Order)") == """{"uses": [{"thing": "length(Order)", "definitions": [{"slot": "precompile(length, Order)", "lines": ["precompile(length, (Order,))"]}]}]}"""
            foreach(slot -> ask("delete", "main", slot), ("precompile(compute_price, Int)", "precompile(length, Order)", "length(Order)"))
            # A deleted thing has uses, and more than one thing can have a name.
            number = match(r"PRICE[₀-₉]+", ask("delete", "main", "PRICE")).match
            @test hide_numbers(ask("uses", "main", number)) == """{"uses": [{"thing": "PRICEₙ", "definitions": [{"slot": "compute_price(Int)", "lines": ["return count * PRICEₙ"]}]}]}"""
            @test ask("uses", "main", "PRICE") == """{"error": "the program has no PRICE"}"""
            ask("rename", "main", "Shop", "Order")
            @test hide_numbers(ask("uses", "main", "Order", "--in", "test.gl")) == string(
                """{"uses": [{"thing": "Orderₙ", "definitions": [{"slot": "make_test_shop()", "lines": ["return Orderₙ([Orderₙ(compute_number_of_the_day(1000000), true),", """,
                """"Orderₙ(compute_number_of_the_day(2000000), false)], 2)"]}]}, {"thing": "Orderₙ", "definitions": [{"slot": "make_test_shop()", """,
                """"lines": ["return Orderₙ([Orderₙ(compute_number_of_the_day(1000000), true),\\n               Orderₙ(compute_number_of_the_day(2000000), false)], 2)"]}]}]}""")
        end
    end

    @testset "a definition with an error does not hide the line behind it" begin
        # The structs with errors stop the first check of `count_first(Int)`, so nobody asked for the result type of `find_nothing` before the query does. The line stands behind it.
        program = """
            struct Box
                size::Union{Unknown,Int}
            end
            struct Loop <: Loop
            end
            function wrap(value::P) where {P}
                return value
            end
            function wrap(value::Int)
                return value
            end
            function count_first(count::Int) where {C<:Loop}
                find_nothing()
                return wrap(count, missing_name)
            end
            precompile(wrap, (Int,))
            function count_first(box::Box)
                return count_first(1)
            end
            """
        with_server() do server
            ask_server(server, "set", "main"; input = program)
            answers = [ask_server(server, "uses", "main", "wrap(Int)").text for _ in 1:2]
            @test contains(answers[1], "{\"slot\": \"precompile(wrap, Int)\", \"lines\": [\"precompile(wrap, (Int,))\"]}") && allequal(answers)
        end
    end

    @testset "where a method of a function of the language is used" begin
        with_shop() do ask
            @test !contains(ask("set", "main", "shop.gl"; input = """
                function Base.:(==)(a::Order, b::Order)
                    return a.count == b.count
                end

                function Base.length(shop::Shop)
                    return length(shop.orders)
                end

                function Base.getindex(shop::Shop, place::Int)
                    return shop.orders[place]
                end

                function has_two_equal_orders(shop::Shop)
                    # No name of the method stands in the text.
                    for place in 2:length(shop)
                        if shop[place] == shop[place - 1]
                            return true
                        end
                    end
                    return false
                end

                function is_other(a::Order, b::Order)
                    return a != b
                end

                function is_paid_order(order::Order)
                    # The check takes the branch that never runs out of the tree. The nodes after it keep their numbers.
                    if order isa Shop
                        return false
                    end
                    return order == Order(1, true)
                end
                """), "message")
            @test ask("uses", "main", "==(Order, Order)") == string(
                """{"uses": [{"thing": "==(Order, Order)", "definitions": [{"slot": "has_two_equal_orders(Shop)", "lines": ["if shop[place] == shop[place - 1]"]}, """,
                """{"slot": "is_other(Order, Order)", "lines": ["return a != b"]}, """,
                """{"slot": "is_paid_order(Order)", "lines": ["return order == Order(1, true)"]}]}]}""")
            @test ask("uses", "main", "length", "getindex(Shop, Int)") == string(
                """{"uses": [{"thing": "length(Shop)", "definitions": [{"slot": "has_two_equal_orders(Shop)", "lines": ["for place in 2:length(shop)"]}]}, """,
                """{"thing": "getindex(Shop, Int)", "definitions": [{"slot": "has_two_equal_orders(Shop)", "lines": ["if shop[place] == shop[place - 1]"]}]}]}""")
            @test ask("uses", "main", "length(Shop)", "--in", "test.gl") == """{"uses": [{"thing": "length(Shop)", "definitions": []}]}"""
        end
    end

    @testset "a struct that a condition or a measure makes is a use of its condition" begin
        with_shop() do ask
            @test !contains(ask("set", "main", "shop.gl"; input = """
                maintains(Order, order -> order.count >= 0)

                function make_in_requires(count::Int)
                    requires(Order(count, true).is_paid)
                    return count
                end

                function make_in_provides(count::Int)
                    provides(result -> Order(result, true).is_paid)
                    return count
                end

                function make_in_measure(count::Int)
                    while count > 0
                        declares(ends(measure = Order(count, true).count))
                        count = count - 1
                    end
                    return count
                end
                """), "message")
            @test [found[1] for found in eachmatch(r"\"slot\": \"(make_in_[^\"]*)\"", ask("uses", "main", "maintains(Order)"))] ==
                  ["make_in_requires(Int)", "make_in_provides(Int)", "make_in_measure(Int)"]
        end
    end

    @testset "a call in a closure is a use in the method that has the closure" begin
        with_shop() do ask
            @test !contains(ask("set", "main", "shop.gl"; input = """
                function Base.:(==)(a::Order, b::Order)
                    return a.count == b.count
                end

                function compute_total(shop::Shop, action::Function)
                    sum = 0
                    for order in shop.orders
                        sum = sum + action(order)::Int
                    end
                    return sum
                end

                function compute_all(shop::Shop)
                    # The methods that the closures call have other places than those that the method itself calls.
                    first = Order(1, true)
                    sum = compute_price(first.count)
                    return sum + compute_total(shop, order::Order -> compute_price(order))
                end

                function count_other(shop::Shop, wanted::Order)
                    is_other(order::Order) = order != wanted
                    return compute_total(shop, function (order::Order)
                        add = count::Int -> compute_price(count)
                        if is_other(order)
                            return add(order.count)
                        end
                        return 0
                    end)
                end
                """), "message")
            find_lines(reference) = [match[1] => match[2] for match in eachmatch(r"""\{"slot": "([^"]*)", "lines": \[(.*?)\]\}""", ask("uses", "main", reference, "--in", "shop.gl"))]
            @test find_lines("compute_price(Int)") == ["compute_price(Order)" => "\"return compute_price(order.count)\"", "compute_all(Shop)" => "\"sum = compute_price(first.count)\"",
                                                       "count_other(Shop, Order)" => "\"add = (count::Int) -> compute_price(count)\""]
            @test find_lines("compute_price(Order)") == ["compute_income(Shop)" => "\"sum = sum + compute_price(order)\"",
                                                         "compute_all(Shop)" => "\"return sum + compute_total(shop, (order::Order) -> compute_price(order))\""]
            @test find_lines("==(Order, Order)") == ["count_other(Shop, Order)" => "\"is_other(order::Order) = order != wanted\""]
        end
    end

    @testset "what a program holds" begin
        with_shop() do ask
            @test ask("list", "main") == """{"groups": [{"group": "shop.gl", "definitions": 7, "comment": "A shop."}, {"group": "test.gl", "definitions": 3}]}"""
            @test ask("list", "main", "--in", "shop.gl") == string(
                """{"definitions": [{"slot": "PRICE", "kind": "constant", "comment": "The price of one thing in cents."}, {"slot": "Order", "kind": "struct"}, """,
                """{"slot": "Shop", "kind": "struct"}, {"slot": "compute_price(Order)", "result": "Int", "comment": "The money for an order."}, """,
                """{"slot": "compute_price(Int)", "result": "Int"}, {"slot": "add_order!(Shop, Int)", "result": "nothing"}, {"slot": "compute_income(Shop)", "result": "Int"}]}""")
            @test ask("list", "main", "--in", "test.gl", "shop.gl") |> answer -> startswith(answer, """{"definitions": [{"slot": "compute_number_of_the_day(Int)", "result": "Int"}, {"slot": "make_test_shop()", "result": "Shop"}, {"slot": "test_income()", "result": "Bool"}, {"slot": "PRICE",""")
            # A text can be a part of a word, of a comment, or of the comment of a group.
            @test ask("list", "main", "An order") == """{"definitions": [{"slot": "compute_price(Order)", "lines": ["# An order without a thing costs nothing."]}]}"""
            @test ask("list", "main", "shop", "--in", "shop.gl") == string(
                """{"definitions": [{"slot": "shop.gl", "lines": ["# A shop."]}, {"slot": "add_order!(Shop, Int)", "lines": ["function add_order!(shop::Shop, count::Int)", "push!(shop.orders, Order(count, count == 0))"]}, """,
                """{"slot": "compute_income(Shop)", "lines": ["function compute_income(shop::Shop)", "for order in shop.orders"]}]}""")
            @test ask("list", "main", "A shop") == """{"definitions": [{"slot": "shop.gl", "lines": ["# A shop."]}]}"""
            @test ask("list", "main", "a shop") == """{"definitions": []}"""
            @test ask("list", "main", "a\nb") == ask("list", "main", "") == """{"error": "the text to search is a part of one line"}"""
            @test ask("list", "main", "--in", "nothing.gl") == ask("uses", "main", "PRICE", "--in", "nothing.gl") == """{"error": "the program has no group nothing.gl"}"""
            # More than one thing in one answer.
            show_one(reference) = chop(ask("show", "main", reference); head = 1)
            @test ask("show", "main", "Order", "compute_price(Int)") == """{"things": [{$(show_one("Order"))}, {$(show_one("compute_price(Int)"))}]}"""
            @test startswith(ask("show", "main", "test.gl", "PRICE"), """{"things": [{"group": "test.gl", "text": "function compute_number_of_the_day(day::Int)\\n""")
            @test ask("show", "main", "Order", "nothing") == """{"error": "the program has no nothing"}"""
            # A struct with an error can name a function as a type, and it calls nothing.
            ask("set", "main"; input = "function turn(count::Int)\n return count\nend\nstruct Odd\n part::turn\nend\nfunction start()\n return turn(1)\nend")
            @test contains(ask("show", "main", "turn"), """"callers": ["start()"]""")
            @test contains(ask("uses", "main", "turn"), """[{"slot": "Odd", "lines": ["part::turn"]}, {"slot": "start()", "lines": ["return turn(1)"]}]""")
        end
    end

    @testset "how two programs differ" begin
        with_shop() do ask
            compare(branches...) = replace(ask("compare", branches...), r"\"(old_)?program\": \d+, " => "")
            ask("branch", "agent-a", "main")
            @test compare("main", "agent-a") == """{"changes": []}"""
            ask("set", "agent-a"; input = "function compute_price(count::Int)\n    # ten are cheaper\n    if count >= 10\n        return count * PRICE - 100\n    end\n    return count * PRICE\nend")
            @test compare("main", "agent-a") == string(
                """{"changes": [{"slot": "compute_price(Int)", "change": "changed", "lines": [{"line": 2, "old": [], "new": ["    # ten are cheaper", "    if count >= 10", """,
                """"        return count * PRICE - 100", "    end"]}]}]}""")
            @test contains(compare("agent-a", "main"), """"lines": [{"line": 2, "old": ["    # ten are cheaper", "    if count >= 10", "        return count * PRICE - 100", "    end"], "new": []}]""")
            # A new name is one change, and the definitions with the name are equal.
            ask("rename", "agent-a", "Order", "Purchase"), ask("move", "agent-a", "PRICE", "price.gl"), ask("set", "agent-a"; input = "function other()\n return 1\nend")
            ask("delete", "agent-a", "test_income")
            @test replace(compare("main", "agent-a"), r", \"lines\".*?\]\}\]" => "") == string(
                """{"changes": [{"slot": "PRICE", "change": "moved", "group": "price.gl"}, {"slot": "Purchase", "change": "renamed", "old_name": "Order"}, """,
                """{"slot": "compute_price(Int)", "change": "changed"}, {"slot": "main.gl", "change": "added"}, {"slot": "other()", "change": "added", "text": "function other()\\n    return 1\\nend"}, {"slot": "price.gl", "change": "added"}, """,
                """{"slot": "test_income()", "change": "removed", "text": "function test_income()\\n    shop = make_test_shop()\\n    add_order!(shop, 1)\\n""",
                """    return compute_income(shop) == compute_price(1) + shop.count\\nend"}]}""")
            # The line of a function is in the answer when its comment is another one, because no method says this.
            ask("branch", "agent-c", "main"), ask("set", "agent-c"; input = "# The money.\nfunction compute_price end\nfunction compute_price(count::Int)\n return count\nend")
            @test compare("main", "agent-c") == string(
                """{"changes": [{"slot": "compute_price", "change": "changed", "lines": [{"line": 1, "old": [], "new": ["# The money."]}]}, """,
                """{"slot": "compute_price(Int)", "change": "changed", "lines": [{"line": 2, "old": ["    return count * PRICE"], "new": ["    return count"]}]}]}""")
            ask("set", "agent-c"; input = "# Says nothing.\nfunction pause end\nfunction pause(count::Int)\n return count\nend")
            @test contains(compare("main", "agent-c"), """{"slot": "pause", "change": "added", "text": "# Says nothing.\\nfunction pause end"}, {"slot": "pause(Int)", "change": "added",""")
            # A thing that went away has its name in the first program, where another thing can have the same one.
            ask("set", "main", "other.gl"; input = "const OTHER = 1"), ask("rename", "main", "OTHER", "PRICE"), ask("branch", "agent-d", "main"), ask("delete", "agent-d", match(r"PRICE[₀-₉]+", ask("list", "agent-d", "--in", "other.gl")).match)
            @test hide_numbers(compare("main", "agent-d")) == """{"changes": [{"slot": "PRICEₙ", "change": "removed", "text": "const PRICEₙ = 1"}]}"""
            ask("delete", "main", match(r"PRICE[₀-₉]+", ask("list", "main", "--in", "other.gl")).match)
            # With the same text, a name can mean another thing.
            ask("branch", "agent-b", "main"), ask("delete", "agent-b", "PRICE"), ask("set", "agent-b", "shop.gl"; input = "const PRICE = 250")
            answer = ask("uses", "agent-b", "PRICE")
            ask("bind", "agent-b", match(r"PRICE[₀-₉]+", ask("show", "agent-b", "compute_price(Int)")).match, "PRICE")
            @test contains(compare("main", "agent-b"), """{"slot": "compute_price(Int)", "change": "bound"}""")
            # A struct has a text of its own, so its method does not say its change.
            ask("branch", "agent-e", "main"), ask("set", "agent-e", "shop.gl"; input = "struct Box\n size::Int\nend\nfunction Box(text::String)\n return Box(ncodeunits(text))\nend")
            ask("branch", "agent-f", "agent-e"), ask("delete", "agent-f", "Box")
            @test [found[1] => found[2] for found in eachmatch(r"\"slot\": \"([^\"]*)\", \"change\": \"([a-z]*)\"", compare("agent-e", "agent-f"))] ==
                  ["Box" => "removed", "Box(String)" => "removed"]
        end
    end

    @testset "an answer has a limit" begin
        with_server() do server
            ask(arguments...; input = "") = ask_server(server, arguments...; input).text
            ask("set", "main"; input = "const LIMIT = 1\nstruct Box\nend\nfunction wrap(box::Box)\n return 1\nend\nfunction wrap(count::Int)\n return count\nend\n" *
                                       join("# The comment of ÿ.\nfunction work_$index()\n return wrap(LIMIT)\nend\n" for index in 1:500) *
                                       join("function measure_$index()\n return wrap(Box()) + guess().$(isodd(index) ? "size" : "width")\nend\n" for index in 1:100))
            ask("branch", "agent-a", "main"), ask("set", "agent-a"; input = join("function work_$index()\n return LIMIT + 1\nend\n" for index in 1:500))
            count_entries(answer) = count(r"\{\"slot\"", answer)
            for (query, total) in ((("uses", "main", "LIMIT"), 500), (("uses", "main", "wrap(Int)"), 500), (("list", "main", "ÿ"), 500), (("list", "main", "--in", "main.gl"), 604), (("compare", "main", "agent-a"), 500))
                answer = ask(query...)
                left_out = parse(Int, match(r", \"left_out\": (\d+)\}\n$", answer)[1])
                @test 0.95ANSWER_LIMIT < length(answer) < ANSWER_LIMIT + 100
                @test count_entries(answer) + left_out == total
                answer = ask(query..., "--all")
                @test count_entries(answer) == total && !contains(answer, "left_out")
            end
            # The compiler makes no more lines than fit: a definition counts for 28 letters, and its lines for their letters.
            Giulia.use_things(Giulia.get_branch_state!(server, "main").checked) do bound
                wrap = only(thing for thing in Compiler.find_things(bound, "wrap(Int)"))
                all_groups = Giulia.make_group_part(bound, Int[])
                box_size = only(Compiler.find_field_references(bound, "Box.size"))
                for (find, total, letter_count) in ((limit -> Compiler.find_definitions(bound, "ÿ", all_groups, limit), 500, length("# The comment of ÿ.")),
                                                    (limit -> Compiler.find_uses(bound, wrap, Compiler.make_use_search(bound, all_groups, limit)), 500, length("return wrap(LIMIT)")),
                                                    (limit -> Compiler.find_open_field_uses(bound, box_size, all_groups, limit).unbound, 50, length("return wrap(Box()) + guess().size")))
                    count_texts(limit) = (texts = collect(find(limit)); @test length(texts) == total; count(text -> !isempty(text.lines), texts))
                    @test count_texts(20 * (28 + letter_count) - 1) == 20
                    @test count_texts(20 * (28 + letter_count)) == 21
                end
            end
        end
    end

    @testset "a wrong query gets the help" begin
        with_shop() do ask
            for query in (("uses", "main"), ("uses",), ("uses", "main", "--in", "shop.gl"), ("uses", "main", "PRICE", "--in"), ("list",), ("list", "main", "a", "b"), ("compare", "main"), ("show",))
                @test ask(query...) == chomp(Giulia.write_usage(first(query)))
            end
            @test ask("compare", "main", "nobody") == """{"error": "there is no branch nobody"}"""
            # `CompareTest.jl` has the server in the language, which selects changes and has short forms.
            for (query, option) in (("compare", "main", "main", "--in", "shop.gl") => "--in", ("compare", "main", "main", "--names") => "--names", ("list", "main", "--reached-by", "PRICE") => "--reached-by")
                @test ask(query...) == """{"error": "only the server in the language takes $option in `$(query[1])`"}"""
            end
            @test ask("compare", "main", "main", "PRICE") == """{"error": "only the server in the language compares the named things alone"}"""
        end
    end

    @testset "the lines between two texts" begin
        random = MersenneTwister(4)
        "How many lines two texts share at most."
        function count_shared(old, new)
            counts = zeros(Int, length(old) + 1, length(new) + 1)
            for place in CartesianIndices((length(old), length(new)))
                (first, second) = Tuple(place)
                counts[first+1, second+1] = old[first] == new[second] ? counts[first, second] + 1 : max(counts[first, second+1], counts[first+1, second])
            end
            return counts[end]
        end
        for _ in 1:300
            make_text() = join(rand(random, ["a", "b", "", "é"], rand(random, 1:8)), '\n') * "\nend"
            old, new = make_text(), make_text()
            changes = Compiler.compare_texts(old, new)
            @test apply_lines(old, [(; change.line, old = collect(change.old), new = collect(change.new)) for change in changes]) == new
            old_lines, new_lines = split(old, '\n'), split(new, '\n')
            @test sum(change -> length(change.old), changes; init = 0) == length(old_lines) - count_shared(old_lines, new_lines)
        end
        # The fewest lines.
        count_lines(old, new) = [(change.line, length(change.old), length(change.new)) for change in Compiler.compare_texts(join(old, '\n'), join(new, '\n'))]
        @test count_lines("abcdef", "abxdef") == [(3, 1, 1)]
        @test sum(change -> change[2] + change[3], count_lines("abcabba", "cbabac")) == 5
        # A text that is too long for the table of all pairs.
        old, new = join(1:3000, '\n'), join([0; 2:2:3000; 1], '\n')
        @test apply_lines(old, collect(Compiler.compare_texts(old, new))) == new
    end

    @testset "random programs" begin
        counts = compare_queries(MersenneTwister(7), 60)
        @test counts[:uses] > 100 && counts[:lines_found] > 50 && counts[:compared] > 20
        # The check of a method with a type parameter counts the other struct with the field, and it has none here for `b`.
        structs = "struct A\n    a::Int\nend\nstruct B\n    a::Int\nend\nstruct C\n    b::Int\nend\n"
        program = make_checked_program(edit_program(Giulia.make_edit("set", String[], structs), make_checked_program(Giulia.EMPTY_PROGRAM.program), UInt64(7)).program)
        @test Set(compare_general_uses(MersenneTwister(seed), program) for seed in 1:12) == Set([0, 1])
        # The exact code of `stop_at` for `find_first` stops at `run()`, so `use_after` runs no `find_last`. The text has the use.
        texts = ["function find_$name(count::Int)\n    return count\nend\n" for name in ("first", "last")]
        push!(texts, "function stop_at(run::F) where {F}\n    first = run()\n    return 4\nend\n", "function use_after(count::Int)\n    first = stop_at(find_first)\n    return find_last(count)\nend\n")
        stopped = make_checked_program(edit_program(Giulia.make_edit("set", String[], join(texts)), make_checked_program(Giulia.EMPTY_PROGRAM.program), UInt64(7)).program)
        @test compare_uses(stopped) == 3
        # An exact code that stops at an error does not know the methods behind it.
        @test sum(compare_error_uses(MersenneTwister(seed), program) for seed in 1:20) > 10
    end
end
