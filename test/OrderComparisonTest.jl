# The parts of the random comparison `orders` that need no server: an edit keeps a program valid, because an invalid text stops the round before a server gets it, and the block of a call in two
# orders of its methods is one text.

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
