# The parts of the random comparison `orders` that need no server: an edit keeps a program valid, because an invalid text stops the round before a server gets it, and the block of a call in two
# orders of its methods is one text.

# The random comparison also finds a planted difference in the errors of a circle of calls. A server keeps the list of a circle in the answer of one of its functions only, and the
# comparison takes no notice of which one that is. So these tests show that it still sees each difference in what a person reads, and in the methods that a kept answer names.

load_helpers("OrderComparison")

@testset "a wrong text of a function needs a head on one line" begin
    get_wrong_texts(text) = unique(make_wrong_text(MersenneTwister(seed), text) for seed in 1:20)
    # A default value with a text over more than one line, one with a parenthesis in a text, and an argument on the next line.
    for head in ("function weigh(item::String = \"\"\"\n    one\n    \"\"\")", "function weigh(item::String = \")\" * \"\"\"\n    one\n    \"\"\")", "function weigh(item::String,\n        other::Int)")
        @test get_wrong_texts("$head\n    return 1\nend") == [nothing]
    end
    @test get_wrong_texts("struct Label\n    text::String\n    function Label(text)\n        return new(text)\n    end\nend") == [nothing]
    @test get_wrong_texts("function (item::Label)(text = \"(\")\n    return new(text)\nend") == [nothing]
    texts = get_wrong_texts("function weigh(item::String = \"(\")\n    return 1\nend")
    @test length(texts) > 2 && all(text -> startswith(text, "function weigh(item::String = \"(\")\n    return ") && Meta.parse(text) isa Expr, texts)
end

@testset "the block of a call with exact codes has one text for each order of its methods" begin
    # The first method wins against the other ones. `codes` has the method of each exact code, and each code has one type.
    function write_call_block(methods, codes)
        rows = [method == "weigh(Ant)" ? 7 & ~(1 << (place - 1)) : 0 for (place, method) in enumerate(methods)]
        code_words = [word for (number, method) in enumerate(codes) for word in (findfirst(==(method), methods) - 1, "\$$(number + 20)", "\$$(number + 30)")]
        behind = isempty(codes) ? [] : [code_words; length(code_words)]
        mark = isempty(codes) ? 0 : Compiler.EXACT_CODES_MARK
        words = [length(methods) + mark; 1; ["\$$(place + 10)" for place in eachindex(methods)]; rows; behind]
        names = join(["weigh(Any)"; methods], "\\0A")
        return "@f\$0 = constant { [$(length(words)) x i64], [9 x i8] } { [$(length(words)) x i64] [$(join(string.("i64 ", words), ", "))], [9 x i8] c\"$names\\00\" }"
    end
    animals = ["weigh(Ant)", "weigh(Bee)", "weigh(Cow)"]
    for codes in (String[], ["weigh(Bee)"], ["weigh(Bee)", "weigh(Bee)", "weigh(Ant)"])
        texts = unique(sort_order_lines(sort_method_blocks(write_call_block(order, codes))) for order in (animals, reverse(animals), animals[[2, 1, 3]]))
        @test length(texts) == 1 && contains(texts[1], "weigh(Ant) wins against weigh(Bee) and weigh(Cow)")
        @test count("has an exact code", texts[1]) == length(codes)
    end
    @test sort_method_blocks(write_call_block(animals, ["weigh(Bee)"])) != sort_method_blocks(write_call_block(animals, ["weigh(Cow)"]))
end

# Each method of `walk` reaches the other ones through a value of an open type, and none of them has a written result type. Each method of `weigh` has an error of its own, so the answer about
# the call in `weigh_inner` names all three.
const ANIMALS = ("Ant", "Bee", "Cow")
const CIRCLE_DEFINITIONS = [["struct $name\n    inner::Any\nend" for name in ANIMALS]; ["function walk(item::$name)\n    return walk(item.inner)\nend" for name in ANIMALS];
                            ["function weigh(item::$name)\n    return missing_name(1)\nend" for name in ANIMALS];
                            "function weigh_inner(item::Ant)\n    return weigh(item.inner)\nend"; "function test_walk()\n    return walk(Ant(1)) == 1\nend"]
const CIRCLE_METHODS = ["walk(Ant)", "walk(Bee)", "walk(Cow)"]

@testset "the comparison of orders finds a planted difference in the errors of a circle" begin
    mktempdir() do folder
        with_new_server(folder) do send
            program = OrderedProgram(read_ordered_definitions(join(CIRCLE_DEFINITIONS, "\n\n"))..., Dict{String,NTuple{3,String}}(), nothing)
            function read_branch(branch, definitions)
                send_edit(send, "branch", branch, "main")
                send_edit(send, "set", branch; input = join(definitions, "\n\n") * "\n")
                return read_order_state(send, folder, branch, CIRCLE_METHODS)
            end
            first_state, second_state = read_branch("first", program.definitions), read_branch("second", reverse(program.definitions))

            # The differences that the comparison finds when `show` says something else about one method of the second branch, and when its store keeps another answer.
            function count_differences(; changed_slot = "", change_shown = identity, change_kept = (key, answer) -> answer)
                function send_changed(arguments...; options...)
                    code, answer = send(arguments...; options...)
                    return code, arguments == ("show", "second", changed_slot) ? change_shown(answer) : answer
                end
                shown = Dict(slot => slot == changed_slot ? change_shown(text) : text for (slot, text) in second_state.shown)
                answers = Dict(key => change_kept(key, answer) for (key, answer) in second_state.answers)
                counts = make_order_counts()
                output = mktemp() do path, file
                    redirect_stdout(() -> compare_order_states(send_changed, counts, "a planted difference", merge(second_state, (; shown, answers)), first_state), file)
                    close(file)
                    read(path, String)
                end
                is_changed = shown != second_state.shown || answers != second_state.answers
                return is_changed, counts[:different], output
            end

            is_changed, difference_count, output = count_differences()
            @test (is_changed, difference_count, output) == (false, 0, "")
            for slot in CIRCLE_METHODS
                # The method names one function of the circle and not the other one.
                is_changed, difference_count, output = count_differences(; changed_slot = slot, change_shown = text -> replace(text, r"(calls itself through walk\(\w+\)).*?(?=, and none of them)" => s"\1"))
                @test is_changed && difference_count > 0 && contains(output, "the shown of $slot")
                # The method has no error of the circle.
                is_changed, difference_count, output = count_differences(; changed_slot = slot, change_shown = text -> replace(text, r"\{[^{}]*calls itself[^{}]*\}" => ""))
                @test is_changed && difference_count > 0 && contains(output, "the shown of $slot")
            end
            # The answer about the call with an open value names one blocking method less.
            remove_method((name, kind), answer) = kind == Compiler.ASK_BODY && startswith(name, "select weigh(") ? replace(answer, "weigh(Cow)" => "") : answer
            @test any((((name, _), answer),) -> startswith(name, "select weigh(") && all(animal -> contains(answer, "weigh($animal)"), ANIMALS), second_state.answers)
            is_changed, difference_count, output = count_differences(; change_kept = remove_method)
            @test is_changed && difference_count > 0 && contains(output, "the answer to the question (\"select weigh(")
        end
    end
end
