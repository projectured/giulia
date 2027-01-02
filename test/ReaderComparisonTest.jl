# Compares the new reader with the parser of Julia. `RandomReaderTest.jl` has the random texts.

load_helpers("LanguageComparison", "LanguageText", "RuleTexts")

using Random: MersenneTwister

@testset "the reader agrees with the parser of Julia" begin
    definitions = read_compiler_definitions()
    @test length(definitions) > 400
    @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    @testset "each form of $name" for (name, program) in ("a closure" => CLOSURE_PROGRAM, "a tuple" => TUPLE_PROGRAM, "a tuple with names" => NAMED_TUPLE_PROGRAM, "a call with a list" => LIST_CALL_PROGRAM, "a type parameter" => TYPE_PARAMETER_PROGRAM, "a task" => TASK_PROGRAM,
                                                          "the condition of a struct" => MAINTAINED_PROGRAM, "a macro" => MACRO_PROGRAM, "a command" => COMMAND_PROGRAM)
        definitions = split_definitions(program)
        @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    end
    @testset "a guard as the last part of a macro call" begin
        calls = ["push!(list, x)", "error(x)", "throw(x)", "print(x)", "println(io, x)", "show(io, x)", "showerror(io, x)", "unsafe_store!(p, x)", "GC.gc()", "f(x)", "return x", "(a.b = x)"]
        texts = ["macro m(x)\n return quote\n @log y a $sign $call\n end\nend" for call in calls for sign in ("&&", "||")]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    end
    @testset "a block that ends in the line where it starts" begin
        make_text(block) = "function f(a)\n $block\n return 1\nend"
        refused = ["let end", "f() do end", "try end", "g = function end", "@m let end", "@m f() do end", "@m try end", "@m 1 let  end", "f(a, g() do end)", "f(a, (let end))"]
        taken = ["begin end", "x = begin end", "while a end", "for i in a end", "for i in a, j in a end", "if a end", "if a else end", "if a elseif a end", "try catch end", "try catch e end", "try finally end",
                 "let; end", "let x = 1 end", "let x end", "f() do x end", "f() do; end", "x = quote end", "g = function () end", "g = function (x) end", "@m begin end", "@m quote end", "@m let x = 1 end", "@m if a end",
                 "@m function () end", "@m for i in a end", "f(a, g() do\nend)", "f(a, g() do; end)", "@m (let\nend)"]
        outside = ["function f() end", "function f(x) end", "function f end", "struct A end", "mutable struct A end", "struct A x end", "macro m() end", "macro m end", "abstract type A end", "primitive type A 8 end"]
        @test compare_readers(make_text.(refused)) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
        @test compare_readers(make_text.(taken)) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(outside) == (; accepted = length(outside), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(["abstract type end", "struct end", "module end"]) == (; accepted = 0, rejected = 3, stricter = 0, different = 0)
    end
    @testset "a list with `...` as the value of a task" begin
        make_texts(values) = [text for value in values for text in ("function f(a)\n x = $value\n return x\nend", "macro m(a)\n return quote\n f($value)\n end\nend")]
        refused = make_texts(["@async(a...)", "@async a...", "Threads.@spawn(a...)", "Threads.@spawn a...", "Threads.@spawn(:default, a...)", "Threads.@spawn :default a..."])
        taken = make_texts(["@async[a...]", "@async f(a...)", "@async(f(a...))", "@async((a...,))", "@async (a...,)", "Threads.@spawn([a...])", "Threads.@spawn(:default, f(a...))"])
        @test compare_readers(refused) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
        @test compare_readers(taken) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        values = ["@async f(\$a, 1)", "@async \$a", "@async \$a.b", "@async \$a[1] + \$(a + 1)", "@async \$f(a)", "@async \$(f)(a)", "@async -\$a^2", "@async 1 < \$a < 3", "@async map(b -> b + \$a, \$a...)", "@async(f(\$(g(a))))", "Threads.@spawn :default f(\$a)",
                  "@async begin\n f(\$a)\n g(@async h(\$a))\n end", "@async [\$a, b]", "@async \$a => 1", "@async f(\$(@async g(\$a)))"]
        @test compare_readers(["function f(a)\n x = $value\n return x\nend" for value in values]) == (; accepted = length(values), rejected = 0, stricter = 0, different = 0)
    end
    @testset "a guard at the end of a block that is the value of a `\$`" begin
        blocks = ["(a && g(b);)", "(a || g(b);)", "((a && g(b);))", "begin a && g(b) end", "begin\n x = a\n x && g(b)\n end", "(a && push!(b, 1);)", "if a\n a && g(b)\n else\n a || g(b)\n end"]
        texts = [text for block in blocks for text in ("macro m(a, b)\n return :(\$($block))\nend", "macro m(a, b)\n return quote\n h(\$($block), \$a)\n end\nend", "function f(a, b)\n return h($block)\nend")]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    end
    @testset "a scoped value from a list with `...`" begin
        texts = ["const A = ScopedValue{Int}(1...)", "const A = ScopedValue{Int}(B...)", "const A = ScopedValue(B...)", "function f(a)\n return ScopedValue{Int}(a...)\nend"]
        @test compare_readers(texts) == (; accepted = 0, rejected = length(texts), stricter = 0, different = 0)
        @test compare_readers(["function f(a)\n return ScopedValue(a...)\nend", "const A = ScopedValue{Int}(1)"]) == (; accepted = 2, rejected = 0, stricter = 0, different = 0)
    end
    @testset "an `end` in a row of values" begin
        make_texts(values) = ["function f(a, b)\n x = $value\n return x\nend" for value in values]
        taken = make_texts(["a[b[end] 1]", "a[1 b[end]]", "a[b[end - 1] 1; 1 2]", "a[b[end]; 1]", "Int[b[end] 1]", "[b[end] 1]", "a[b[a[end] + end] 1]", "b[a[end 1]]", "b[a[end; 1]]", "b[[end 1]]", "a[b[end][1] 1]", "a[g(b[end]) 1]"])
        refused = make_texts(["a[end 1]", "a[1 end - 1]", "a[end; 1]", "a[end 1; 1 2]", "a[g(end) 1]", "a[b[end] end - 1]", "a[end][end 1]", "a[b[end 1] 1]", "a[b[a[end] end] 1]"])
        @test compare_readers(taken) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(refused) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
    end
    @testset "`.->` is `.-` and the function `>`" begin
        taken = ["function f(a)\n return g($value)\nend" for value in ("a.->", "a .->", "a .- >", "a.->, a", "a.b.->")]
        refused = ["function f(a, b)\n return $value\nend" for value in ("a.->b", "a .-> b", "a .- > b")]
        @test compare_readers(taken) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(refused) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
    end
    @testset "a dotted sign directly behind the name of a task" begin
        refused = ["function f(a)\n x = $value\n return x\nend" for value in ("@async.- a", "@async.-a", "Threads.@spawn.+ a", "g(Threads.@spawn.->)", "@async.== a")]
        taken = ["function f(a)\n x = $value\n return x\nend" for value in ("@async .- a", "@async -a", "Threads.@spawn .- a", "Threads.@spawn(a) .- a")]
        result = compare_readers(refused)
        @test result.accepted == 0 && result.different == 0
        @test compare_readers(taken) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
    end
    @testset "the type of a name of C, a name of Julia and a literal in a `:( … )`" begin
        texts = ["function f()::typeof(Cint)\n return 1\nend", "function f(a::typeof(Cint), b::Vector{typeof(Csize_t)})\n return 1\nend", "const A = ScopedValue{Int}(:(1))", "const A = ScopedValue{Bool}(:(true))",
                 "macro precompile(a)\n return a\nend"]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(["function f(where)\n return \"\$where\"\nend", "function f(where)\n return \"b \$where c\"\nend", "function f(where)\n return where\nend"]) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    end
    @testset "the call of a tuple type takes one value, also in the code for a macro" begin
        make_texts(values) = [text for value in values for text in ("f(a) = $value", "macro m(a)\n return quote\n  f($value)\n end\nend", "f(a) = :($value)", "@m $value")]
        taken, refused = make_texts(["NTuple{4,Int}(a)", "NTuple{2,UInt8}((a, 1))"]), make_texts(["NTuple{4,Int}(b = a)", "NTuple{4,Int}(; b = a)", "NTuple{4,Int}(; a)", "NTuple{4,Int}(a; b = a)", "NTuple{4,Int}(a, a)", "NTuple{4,Int}(a...)"])
        @test compare_readers(taken) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(refused) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
    end
    @testset "a form where the language is stricter than the parser of Julia" begin
        texts = ["@m struct A\n \"text\"\rvalue::Bool\nend", "@m struct A\n \"text\" value::Bool\nend", "const A = 26 === : # text", "@count(a, begin\n 1\nend ::T )", "f(a) = [\"b\",var\"lock\"]"]
        @test compare_readers(texts) == (; accepted = 0, rejected = 0, stricter = length(texts), different = 0)
    end
    @testset "a computed type before the brackets of an empty list" begin
        texts = ["function f(a, b)\n return Vector{$part}[]\nend" for part in ("g(a)", "a <: b", "K <: Item", "Base.length", "a.b", "a && b", "Int", "<:Item", "@async a")]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    end
    @testset "the call of a union or of a tuple type is refused only when the text shows the type" begin
        texts(parts) = ["function f(a, b)\n return $type{$part}(b)\nend" for type in ("Union", "Tuple") for part in parts]
        @test compare_readers(texts(("a", "g(a)", "a,Nothing", "Nothing,Vector{g(a, 1)}"))) == (; accepted = 8, rejected = 0, stricter = 0, different = 0)
        @test compare_readers(texts(("Int", "Nothing,Vector{Int}"))) == (; accepted = 0, rejected = 4, stricter = 0, different = 0)
    end
    @testset "a number with a base as the last part of a guard is a call" begin
        texts = ["macro m(x)\n return quote\n a $sign $number\n b\n end\nend" for number in ("0x1f", "(0x0102)", "0xffffffffffffffff", "0b1", "c && 0x1f") for sign in ("&&", "||")]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(["function f(a)\n a && 0x1f\n return a\nend"]) == (; accepted = 0, rejected = 1, stricter = 0, different = 0)
    end
    @testset "a `+` before a number with a base is a part of the number only directly before it" begin
        places = ["f(a) = NUMBER", "f(a) = :(NUMBER)", "f(a) = :(a * NUMBER)", "f(a) = :(a^NUMBER)", "f(a) = [a (NUMBER)]", "f(a) = NUMBER + 1", "@m NUMBER", "@m NUMBER [b]", "@m(NUMBER, a)", "macro m(a)\n x = NUMBER\n return x\nend", "macro m(a)\n NUMBER\n return a\nend"]
        texts = [replace(place, "NUMBER" => sign * number) for place in places for sign in ("+", "+ ", "-", "- ") for number in ("0x1f", "0b11", "0o17", "0x1f_ff", "1_000", "1.5")]
        @test compare_readers(texts).different == 0
        @test compare_printed(texts).different == 0
    end
    @testset "a number does not end with the sign of its exponent" begin
        make_text(value) = "function f(a)\n return $value\nend"
        taken = ["2e - a", "2f", "2e-1", "2f+1", "1.5E + a", "2e", "a - 2f"]
        refused = ["2e-a", "2e- a", "102f- (a)", "2E+", "1.5f+ 1", "a * 2f- (a - 1)", "2._5e-a"]
        @test compare_readers(make_text.(taken)) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(make_text.(refused)) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
    end
    @testset "a change with a dot of a joined list" begin
        make_text(value) = "function f(a, b)\n $value\n return g(a, $value)\nend"
        taken = ["[a; b] .= 1", "[a\n b].= b", "Int[a; b] .= b", "[a b] .= 1", "[a b; b a] .= 1", "Int[a b] .= b", "Int[a b; b a] .= a", "Int[a, b] .= 1"]
        refused = ["[a, b] .= 1"]
        @test compare_readers(make_text.(taken)) == (; accepted = length(taken), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(make_text.(refused)) == (; accepted = 0, rejected = length(refused), stricter = 0, different = 0)
    end
    @testset "a macro call in a value of a loop with two variables is no statement of the loop" begin
        make_text(statement) = "macro m(b, d)\n y = b\n for a in b, c in d\n $statement\n end\n return y\nend"
        values = ["y = b && @log(c)", "y += (b || c && @log c)", "f(a && @log(c))"]
        statements = ["b && @log(c)", "a || b && @log c", "@log(c)", "if a\n b || @log(c)\n end"]
        @test compare_readers(make_text.(values)) == (; accepted = length(values), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(make_text.(statements)) == (; accepted = 0, rejected = length(statements), stricter = 0, different = 0)
    end
    @testset "a struct in the call of a macro has no statement of the loop around it" begin
        make_text(statement) = "macro m(b)\n return quote\n for x in a, y in c\n $statement\n end\n end\nend"
        values = ["z = @log(struct Entry\n \$(b...)\n end, 2)", "z += @log(mutable struct Entry\n x::Int = \$b\n \$b\n end)"]
        statements = ["\$(b...)", "if z\n \$b\n end", "z = @log(begin\n \$b\n end)"]
        @test compare_readers(make_text.(values)) == (; accepted = length(values), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(make_text.(statements)) == (; accepted = 0, rejected = length(statements), stricter = 0, different = 0)
    end
    @testset "Julia reads the wrong form of a condition, a declaration or a restriction as a call" begin
        make_text(statement) = "function f(x)\n $statement\n return x\nend"
        parts = ["keeps(f(x))", "keeps(1)", "keeps()", "declares(f())", "declares(f(x) + 1)", "declares(writes(x; y = 1))", "declares(writes(f(x); y = 1))", "requires(x, )"]
        @test compare_readers(make_text.(parts)) == (; accepted = 0, rejected = 0, stricter = length(parts), different = 0)
        # The reader of the tests refuses these forms too, so the comparison needs no rule for them.
        others = [make_text.(["requires()", "requires(x, 1, 2)", "declares(writes(x y))"]); "keeps(area, f(x))"; "const A = restrictions(f(x))"; "precompile(f)"; "maintains(List)"]
        @test compare_readers(others) == (; accepted = 0, rejected = length(others), stricter = 0, different = 0)
    end
    @testset "`...` has no gap in it, and a letter in quotes ends in its line" begin
        gaps = [" ", "\n", " # c\n ", " #= c =# ", "\n# c\n#= c\n =# "]
        points = [start * gap * rest for (start, rest) in ("." => "..", ".." => ".") for gap in gaps]
        texts = ["$place$sign)$rest" for (place, rest) in ("function f(a::Int" => "\n return 1\nend", "macro m(a" => "\n return 1\nend", "function g(a)\n return f(a" => "\nend") for sign in points]
        @test compare_readers(texts) == (; accepted = 0, rejected = 0, stricter = length(texts), different = 0)
        @test compare_readers(["function f(a)\n return a == '$letter'\nend" for letter in ("\n", "\\n")]) == (; accepted = 1, rejected = 0, stricter = 1, different = 0)
    end
    @testset "behind the `for` of a list, `begin` starts a block and `end` is no place" begin
        block, place = "begin\n a\n end", "end"
        make_text(value) = "macro m(x)\n return quote\n y = $value\n end\nend"
        blocks = ["Int[x for x in f($block)]", "Int[x for x in b if f($block)]", "Int[x for x in b for y in f($block)]", "a[Int[x for x in f($block)]]", "a[[x for x in f($block)]]", "a[b[end], [x for x in b[end]], end]"]
        places = ["a[[x for x in 1:$place]]", "a[Int[x for x in b if x > $place]]", "a[[x for x in b for y in 1:$place]]"]
        @test compare_readers(make_text.(blocks)) == (; accepted = length(blocks), rejected = 0, stricter = 0, different = 0)
        @test compare_readers(make_text.(places)) == (; accepted = 0, rejected = length(places), stricter = 0, different = 0)
    end
    @testset "a union in a quote with values has one order, whatever stands before it" begin
        make_text(count, members) = "macro m(name, a)\n return quote\n  f($(join(fill("\$name", count), ", ")))\n  struct Item\n   x::Union{$members}\n  end\n end\nend"
        texts = [make_text(count, members) for count in (0, 1, 8, 12) for members in ("\$a,\$name", "\$name,\$a", "Nothing,Vector{\$name},\$a", "Int,\$(f(a, name)),Dict{\$a,Int}")]
        @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
        @test JuliaReader.describe_definitions(make_text(1, "\$a,\$name")) != JuliaReader.describe_definitions(make_text(1, "\$a,\$b"))
    end
    @testset "the type of a type in braces is a value, and no type of a function" begin
        texts = ["function f(x)\n return $value\nend" for value in ("Box{typeof(NTuple{4,Int})}(x)", "Box{typeof(NTuple{4,Int})}(!) isa Box{<:typeof(f)}", "hasmethod(f, Tuple{typeof(NTuple{4,Int})})", "Box{typeof(x)}(x)", "Box{typeof(f)}(f)")]
        @test compare_readers(texts).different == 0
        @test compare_readers(texts[[1, 2, 4, 5]]) == (; accepted = 4, rejected = 0, stricter = 0, different = 0)
    end
    @testset "a return, a break and a continue end with their line, also in parentheses" begin
        places = ["a || (@)", "(@)", "g = y -> (@)", "x = [@]", "x = f(@)", "x = b ? (@) : a", "x = :(@)", "x = :(a || (@))"]
        jumps = ["return b", "return", "return b, a", "return f(b)", "return b + a", "break", "continue"]
        rests = ["", "\n", " +\n c", "\n + c", "\n | c", "\n || c", "\n - c", "\n : c", "\n ? 1 : 2", "\n isa Int", "\n = c", "\n for b in c", "\n .c", "\n [1]", "\n (c)", "\n ; c", "\n # a comment\n + c"]
        statements = [replace(place, "@" => jump * rest) for place in places for jump in jumps for rest in rests]
        programs = ["function f(x, a, b, c)\n for i in x\n  $statement\n end\n return x\nend" for statement in statements]
        quotes = ["macro m(x, c)\n return quote\n for i in x\n  $statement\n end\n end\nend" for statement in statements]
        for texts in (programs, quotes)
            result = compare_readers(texts)
            @test result.different == 0 && result.accepted > 50
        end
    end
    @testset "each start of a block in the line of its head, in the code for a macro" begin
        heads = ["function f(x)", "function f(x)::Vector{Int}", "function f(x::T) where {T}", "function f(x::T) where T<:Vector{Int}", "function (x::A)(y)", "function \$f(x)", "function f()", "g(function (x)",
                 "g(function h(x)", "map(b) do x", "map(b) do", "if x", "while f(x)", "for a in b", "struct A", "struct A{T}", "begin", "try", "try\n 1\ncatch e", "try\n 1\ncatch", "try\n 1\nfinally"]
        starts = [" [1]", "[1]", " (1)", " \"a\"", " g()", " 1", "; [1]", "\n [1]", " -1", " \$x", " Int[1]", " @m [1]"]
        texts = ["macro m(x, f)\n return quote\n $head$start\n 2\n $(head == "try" ? "catch\n" : "")end$(startswith(head, "g(") ? ")" : "")\n end\nend" for head in heads for start in starts]
        result = compare_readers(texts)
        @test result.different == 0 && result.accepted > 80
    end
    @test compare_readers(["function wrap end", "function wrap # a comment\nend", "function wrap\n\nend"]) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["function wrap; end", "function end", "function wrap return 1 end"]).different == 0
    # The name of a keyword is no variable, also without a `;` before it.
    keywords = ["function f(items)\n return $value\nend" for value in ("draw(width = width)", "draw(width = 4) + width", "draw(length = 4) + length(items)", "draw(items..., width = width)", "Item(width = width).width")]
    @test compare_readers(keywords) == (; accepted = length(keywords), rejected = 0, stricter = 0, different = 0)
    # A pointer has one value, which the reader also takes with a name. The check of the types refuses the name.
    pointers = ["function f(items)\n return $value\nend" for value in ("Ptr{Cvoid}(command = 1)", "Ptr{Cvoid}(; command = 1)", "items > 5 &&Ptr{Cvoid}(command = 1)", "Ptr{Cvoid}(items; command = 1)", "Ptr{Cvoid}(a = 1, b = 2)", "Ptr{Cvoid}(; a = 1, b = 2)")]
    @test compare_readers(pointers) == (; accepted = 3, rejected = 3, stricter = 0, different = 0)
    # Julia reads each value here as a product of a quoted operator with `!` or `-` before it and of the name, and the language writes a product with its `*`.
    products = ["function f(items)\n $statement\nend" for statement in ("return !:.size", "return -:+size(items)", "return g(!:<size, 1)", "x = (!:*size)", "while :(x = 1) !:.size\n  g(items)\n end")]
    @test compare_readers(products) == (; accepted = 0, rejected = 0, stricter = length(products), different = 0)
    # Behind `if`, `elseif` or `while`, Julia takes the quoted operator as the condition, and the name after it starts the block.
    conditions = ["function f(x)\n $word:!is_empty(x)\n  return 1\n end\n return 2\nend" for word in ("if", "while ", "if x\n  return 3\n elseif")]
    @test compare_readers(conditions) == (; accepted = 0, rejected = 0, stricter = length(conditions), different = 0)
    # Before the `[` of a list from a rule stands a type, and Julia also takes a call there.
    lists = ["function f(x, z)\n return typeof(x)[y for y in z]\nend", "macro m(b)\n return quote\n  typeof(\$b)[2.5 for x in c]\n end\nend"]
    @test compare_readers(lists) == (; accepted = 0, rejected = 0, stricter = length(lists), different = 0)
    # Behind the head of a struct, `in` is an operator in the same line, and the name of a field after a new line or a `;`.
    heads = ("struct Size", "struct Size{T}", "struct Size <: Item", "mutable struct Size{T, S<:Item} <: Item{T}")
    @test compare_readers(["$head$(gap)in::IO\nend" for head in heads for gap in ("\n", ";", " ; ", " # c\n")]) == (; accepted = 16, rejected = 0, stricter = 0, different = 0)
    operators_in = compare_readers(["$head$(gap)in::IO$rest\nend" for head in heads for gap in ("", " ") for rest in ("", "\n    a::Int")] ∪ ["struct Size\n    a::Int in::IO\nend"])
    @test operators_in.accepted == 0 && operators_in.different == 0
    # Julia takes `return 1 else` in one line, and no `break else`.
    jumps = ["function f(a::Bool)\n while a\n  if a\n   $jump else a = a\n  end\n end\nend" for jump in ("break", "continue", "break;", "return", "a = a", "break\n")]
    @test [compare_readers([text]).accepted for text in jumps] == [0, 0, 1, 1, 1, 1]
    # A number directly before `true` is a product, and not a condition with a statement after it.
    @test compare_readers(["function f(a::Int)\n if a == $value || f(a)\n end\nend" for value in ("0true", "0 true", "0;true")]) == (; accepted = 2, rejected = 0, stricter = 1, different = 0)
    # An assignment such as `*=` has no `=` after it, so `a *==(b)` is `a * ==(b)`, with the call of `==` with one value.
    signs = ("+", "-", "*", "/", "\\", "÷", "⊻", "⊼", "≈", "∈", "∉", "∘", "^", "%", "&", "|", "|>", "<|", "//", "<<", ">>", ">>>", "||", "&&", ":", "\$", "<", ">")
    @test compare_readers(["function f(a::Int, b::Int)\n return a $sign==(b)\nend" for sign in signs]).different == 0
    # The sign of a comparison before a `(` with one value starts a call, and each suffix belongs to the call. Behind another sign, both are one operator.
    calls = ["$sign$gap($value)$suffix" for sign in ("==", "!=", "<", "<=", ">", ">=") for gap in ("", " ") for value in ("b", "b,", "b, a", "", "b; a", "(b, a)") for suffix in ("", "(a)", ".a", "[a]", "::Function", "::Function == a", " ^ a", " + a", "(a) && b")]
    @test compare_readers(["function f(a, b)\n return $(before)$call\nend" for call in calls for before in ("", "!", "-", "a + ", "f(a, ")]).different == 0
    # Behind the `:` of a range, Julia refuses `:<`, `:>` and `:==`.
    ranges = ["function f(a, b)\n for index in $before$sign($value)\n  f(index, a)\n end\nend" for sign in ("==", "!=", "<", "<=", ">", ">=") for value in ("b", "b, a", "b).a + (a") for before in ("a:", "a :", "a: ", "a : ", "a:b: ", "a:(b):\n ")]
    @test compare_readers(ranges) == (; accepted = 72, rejected = 36, stricter = 0, different = 0)
    # In brackets, a space or a new line ends a value before the first comma only: `[a -b]` has two values, and `[a, b -c]` is `[a, b - c]`.
    operators = [" -", " +", "\n -", " - ", " -\n", " # c\n -", " *", " ==", " &", "\n == ", " :"]
    make_lists(places) = ["function f(a, b, c)\n x = $(replace(place, "|" => operator))\n return x\nend" for place in places for operator in operators]
    later_values = make_lists(["[a, b|c]", "[a, b, c|a]", "[a,\n b|c]", "[a, b|c, a]", "a[b, b|c]", "Int[a, b|c]", "[\"a\", b|c]", "[[a, b], b|c]", "[a, [b, b|c]]", "[a, -b|c]", "[a, b|c|a]"])
    @test compare_readers(later_values).different == 0
    minus = filter(contains(r"[ \n]-c"), later_values)
    @test compare_readers(minus) == (; accepted = length(minus), rejected = 0, stricter = 0, different = 0)
    @test compare_readers(make_lists(["[a|b]", "[a|b, c]", "[a, [b|c]]", "a[b|c]", "[[a, b]|c]", "[f(a, b)|c, a]"])).different == 0
    # `[a; b]` joins its parts, and a new line divides two of them as a `;` does. A space divides two values of a row. Two `;` side by side make an array that the language does not write so.
    starts, gaps = ("", "Vector{Int}", "a", "f(a)"), (";", "; ", " ;\n", "\n", "\n\n # c\n", "; # c\n", "\n;", ";;", "; ;", " ", ",", ";,", ",;")
    parts = ("b", "f(c)", "c...", "-c", " -c", "[b; c]", "(b, c)", "x -> x", "b => c", "a ? b : c", "b = c", "(b = c)", "b += c", "b[1] = c", "@m(b)", "\"a\"", "x for x in b")
    lists = ["function f(a, b, c)\n x = $start[$first$gap$second$rest]\n return x\nend" for start in starts for first in ("a", "a...", "a = 1") for gap in gaps for second in parts for rest in ("", ";", "; a", "\n a", " a", " -a")]
    lists = [lists; ["function f(a, b, c)\n x = $start[$value]\n return x\nend" for start in starts for value in ("a;", "a...;", "a;\n", "a\n;", ";", "a;;", "; a", "\n a; b", "a; b; c; a", "a b; c a; b b", "a b\n c a", "a [b] (c)", "a b # c\n c a", "a -b; c 1", "a :b", "a : b c", "a 'b' \"c\"", "a\tb", "a b;\n\n c a\n", "\n a b", "a b \n", "a b \n;", "b[a[end b]]", "b[a[end end; 1 end]]", "a[1 end]", "a[1; end]")]]
    result = compare_readers(lists)
    @test result.different == 0 && result.accepted > 3500
    # A dot makes one call for each element. An operator with a dot has the rank of the one without it.
    signs = ("+", "-", "*", "/", "÷", "%", "^", "==", "!=", "<", "<=", "≤", "≥", "≠", "===", "!==", "<:", ">:", "&", "|", "⊻", "⊼", "≈", "∈", "∉", "=>", "<<", ">>", ">>>", "//", "\\", "|>", "∘", "&&", "||", "=", "+=", "⊻=", "in", "isa", ":", "...")
    first_parts = ["a $(first_sign) b.$(second_sign)$(gap)c" for first_sign in ("+", ".+", "^", ".^", "==", ".==", "&&", ":", "=>", ".=>") for second_sign in signs for gap in ("", " ")]
    second_parts = ["$before.$sign$after" for before in ("a ", "a", "2", "2 ", "1.5", "", "(a)", "-a ", "!a ", ".-a ") for sign in signs for after in ("b", " b", "-b", " -b", ".-b", "(b, c)", "(b)", " (b) .^ 2", "(b)^2", "\nb", "2", "")]
    third_parts = ["$called.($values)$rest" for called in ("f", "a.f", "f(a)", "(x -> x)", "Int", "ccall", "f ", "[a, b]", "\"a\"", "f.(a)", "@m") for values in ("", "a", "a, b", "a, b = c", "a; b = c", "a; b", "a...", "a..., b", "x for x in a", "a = 1", "a; b...", "a,", "(a, b)", "f.(a)", ":a", "Int")
                   for rest in ("", ".b", "[1]", "(c)", ".(c)", " .+ 1", " do x\n x\nend", "...", "^2", ".^2", "::Int")]
    dotted = ["function f(a, b, c)\n x = $part\n return x\nend" for part in [first_parts; second_parts; third_parts]]
    dotted = [dotted; ["function f(a, b, c)\n x = $part\n return x\nend" for sign in ("+", "-", "*", "<", "&", "^") for part in ("[a .$(sign)b]", "[a .$sign b]", "[a, .$(sign)b]", "[a.$(sign)b, c]", "(.$sign)(a, b)", "f(.$sign, a)", "f(a .$sign b, c)", "f(a .$sign b; c)", ":(a .$sign b)", "a[b .$sign c]", "b ? a .$sign b : c", "\"\$(a .$sign b)\"")]]
    # `.+(a, b, c)` is one call with three elements, also in the text `(+).(a, b, c)`.
    calls = (".+(a, b, c)", "(+).(a, b, c)", ".*(a, b, c, 4)", "(*).(a, b, c, 4)", "a .+ b .+ c", ".+(a .+ b, c, a)", "a .+ .*(a, b, c)", ".+(+(a, b, c), b, c)")
    @test compare_readers("function f(a, b, c)\n return $call\nend" for call in calls) == (; accepted = length(calls), rejected = 0, stricter = 0, different = 0)
    # A list behind an operator has the values of a call, so no space stands before it. One value in parentheses can stand behind a space.
    signs_of_one = ("-", "+", "!", "~", ".-", ".+", ".!", ".~")
    lists = ["function f(a, b)\n return $sign $list\nend" for sign in signs_of_one for list in ("(a, b)", "(a,)", "()", "(a...)", "(; a)", "(a, b) -> a")]
    @test compare_readers(lists) == (; accepted = 0, rejected = length(lists), stricter = 0, different = 0)
    values = ["function f(a, b)\n return $sign $value\nend" for sign in signs_of_one for value in ("(a)", "(a + b)", "((a, b))")]
    @test compare_readers(values) == (; accepted = length(values), rejected = 0, stricter = 0, different = 0)
    result = compare_readers(dotted)
    @test result.different == 0 && result.accepted > 1000
    # The same for a task without parentheses, whose value ends at a space before the first comma and behind it.
    tasks = make_lists(["[@async b|c]", "[@async b|c, a]", "[a, @async b|c]", "[a, @async b|c, a]", "[a, @async(b)|c]", "[a, (@async b)|c]", "[a, @async f(b|c)]", "[a, @async [b|c]]", "[a, @async [b, b|c]]", "f(a, @async b|c)",
                        "[@async[b]|c]", "[a, @async[b]|c]", "[a, @async[b]|c, a]", "f(a, @async[b, b]|c)", "[@async[b|c], a]"])
    @test compare_readers(tasks).different == 0
    # The last comma makes a tuple with one part, or one argument that is taken apart, also when a new line or a comment follows it.
    lists = ["x = (a|)", "x = (a,|)", "x = (a, b,|)", "x = ((a, b),|)", "(a,|) = x", "x = f((a, b),|)", "x = -(a,|) ^ 2", "x = -(a|) ^ 2", "x = ((a, b)|) -> a", "x = ((a, b),|) -> a",
             "x = ((a, b), c|) -> a", "x = (a,|) -> a", "x = function ((a, b),|)\n return a\nend", "x = function ((a, b)|)\n return a\nend", "for (a, b,|) in x\n f(a)\nend", "for (a,|) in x\n f(a)\nend"]
    texts = ["function f(x, a, b)\n $(replace(list, "|" => gap))\n return x\nend" for list in lists for gap in ("", " ", "\n", "\n\n", " # c\n", "\n # c\n # d\n ", " #= c =# ")]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    # Without parentheses, the `=` after the last comma is in the same line, and a value after a comma can be in a later line.
    same_line = ["x, = f(a)", "x, #= c =# = f(a)", "x, a, = f(a)", "x,\na = f(a)", "x, # c\n\na = f(a)", "x = a,\nb"]
    later_line = ["x,\n= f(a)", "x, # c\n = f(a)", "x, a,\n\n= f(a)", "x,\na,\n = f(a)", "x = a,\n= b"]
    compare_statements(statements) = compare_readers("function f(x, a, b)\n $statement\n return x\nend" for statement in statements)
    @test compare_statements(same_line) == (; accepted = length(same_line), rejected = 0, stricter = 0, different = 0)
    @test compare_statements(later_line) == (; accepted = 0, rejected = length(later_line), stricter = 0, different = 0)
    # A `...` stands behind a value of a call, of an array and of a tuple, and behind the last argument of a definition.
    lists = ["f(@)", "f(a, @)", "f(@, a)", "f(@, b...)", "f(@,)", "f(\n@\n)", "f(@; b)", "f(@; b = 1)", "f(@, b = 1)", "f(b = 1, @)", "f(; @)", "f(b; @)", "x.f(@)", "f(a)(@)", "Box{Int}(@)", "(@)", "(@,)",
             "[@]", "x = @", "f(@) do y\n y\nend", "f(x -> @)", "f(b = @)", "f(@ + 1)", "f((@))", "f(@) + 1", "f(a[@])", "f(g(@)...)", "+(@)", "-(@)", "!(@)", "==(@)", "f(@ ...)", "f(@...)"]
    values = ["a...", "a.b...", "a[1]...", "g(a)...", "[a, b]...", "(a, b)...", "a ...", "a\n...", "(a + b)...", "a + b...", "a ? b : x...", "a == b...", "a && b...", "a::Int...", "-a...", "1:2...", "\"a\"...", "1...", "a => b..."]
    @test compare_statements([replace(list, "@" => value) for list in lists for value in values]).different == 0
    @test compare_statements([replace(list, "@" => value) for list in lists[1:7] for value in values[1:12]]).accepted == 70
    # Julia gives an operator such as `&&` the list before it. The language has no such value.
    list_values = ["$place$value$sign c" for place in ("", "return ", "x = ", "x = f(a, ", "x = [", "x = (a, ") for value in ("a...", "a + b ...", "a == b...", "a && b...", "a ? b : b...")
                   for sign in (" &&", "||", " ==", "\n &&", " |>", " =>", " ? a :", " ->", " +", " -", " ~", "+", "-", "\n -", ":", " in", " isa", " .==")]
    @test compare_statements([contains(text, "f(a, ") || contains(text, "(a, ") ? "$text)" : contains(text, "[") ? "$text]" : text for text in list_values]).different == 0
    @test compare_statements(["x = a ? b... : a", "f(a == b + 1 ... && f(a))", "return a == b + 1 ...  && f(a)", "x = [a... b...]", "if a...\nend", "while a... && b\nend"]).different == 0
    heads = ["(@)", "(a, @)", "(@, a)", "(a = 1, @)", "(@; a = 1)", "(; @)", "(a; @)", "(@,)", "(a, @, b...)", "(@, a::Int = 1)"]
    names = ["b...", "b::Int...", "::Int...", "b::Vector{Int}...", "b... = 1", "b...::Int", "(b, c)...", "b::T... where T", "1...", "b.c...", "b ...", "b::Vararg{Int}"]
    definitions = ["function f$(replace(head, "@" => name))\n return 1\nend" for head in heads for name in names]
    @test compare_readers(definitions).different == 0
    @test compare_readers(definitions).accepted > 20
    # Behind a `;`, it stands behind a list with keywords, and behind the last keyword of a definition.
    lists = ["f(; @)", "f(a; @)", "f(; @, b...)", "f(; b = 1, @)", "f(; @, b = 1)", "f(a...; @)", "x = (; @)", "x = (; @,)", "x = (; b = 1, @)", "x = (; @, x.b)", "f(b = 1; @)", "f(; @) do y\n return y\nend", "x = [(; @)]", "f(; (; @)...)",
             "f(; b = 2, @, b = 1)", "(; b, @, b = 1)", "x.f(; @)", "(@; b)", "(b = 1, @)", "+(; @)", "Box{Int}(; @)", "f(; @; b)", "(; @; b)"]
    @test compare_statements([replace(list, "@" => value) for list in lists for value in values]).different == 0
    @test compare_statements([replace(list, "@" => value) for list in lists[1:14] for value in values[1:9]]).accepted == 14 * 9
    heads = ["(; @)", "(a; @)", "(a; c = 1, @)", "(a, c...; @)", "(a; @, c = 1)", "(a; @, c...)"]
    definitions = ["function f$(replace(head, "@" => name))\n return 1\nend" for head in heads for name in names]
    @test compare_readers(definitions).different == 0
    @test compare_readers(definitions).accepted == 8
    # A list from a rule: the text before it, its element, its loops, and the text behind it. In brackets, a new line can stand before each `for` and each `if`.
    loops, elements = RULE_LOOPS, RULE_ELEMENTS
    rules = ["function f(a, b)\n return $start[$element$loop]$rest\nend" for start in ("", "Int", "Vector{Int}", "a", "f(a)", "Int ") for element in elements for loop in loops for rest in ("", "[1]", ".x", "(a)", " + a")]
    @test compare_readers(rules).different == 0
    @test compare_readers(rules).accepted > 1500
    kept = ["function f(a, b)\n return $start[$element$loop]\nend" for start in ("", "Int") for element in elements[1:8] for loop in loops[1:10]]
    @test compare_readers(kept) == (; accepted = length(kept), rejected = 0, stricter = 0, different = 0)
    # The parser reads a value in parentheses behind an operator two times. A value that a chain keeps then has the same number as after one read.
    places = ["x = !(@)", "x = ! (@)", "x = !(!(@))", "x = !(@) && !(@)", "x = -(f(@))", "x = !(y -> !(@))(a)", "x = f(y -> !(@), a)", "x = \"\$(!(@))\"", "while !(@) && !(@)\n end", "if !(@) || !(@)\n end"]
    statements = [replace(place, "@" => chain) for place in places for chain in ("a < f(b) < 3", "0 < f(a) < f(b) <= f(3)", "(a < f(b) < 3) == !(1 < f(x) < 2)")]
    @test compare_statements(statements) == (; accepted = length(statements), rejected = 0, stricter = 0, different = 0)
    # A name such as `_` takes a value that nobody reads. In Julia, a read of it is an error behind the parser.
    places = ["@ = f(a)", "@, x = a", "for @ in a\n f(x)\n end", "try\n f(a)\n catch @\n f(x)\n end", "x = y -> begin\n @ = y\n return y\n end", "x = f(@)", "@ = @", "x = [@]", "f(@ -> x)", "f((@, @) -> x)", "f((@, y) -> @)",
              "f(a) do @\n return x\n end", "f(a; @ = 1)", "return @", "x = @.a", "@()", "@.a = 1", "@[1] = 2", "x = \"\$@\"", "f(@...)", "@ => x", "for @ = a, @ in b\n f(x)\n end", "@ += 1"]
    statements = [replace(place, "@" => name) for place in places for name in ("_", "__")]
    @test compare_statements(statements).different == 0
    @test compare_statements(statements[1:10]) == (; accepted = 10, rejected = 0, stricter = 0, different = 0)
    # An operator alone is a value.
    places = ["x = @", "x = @ # c", "x = f(@, a)", "x = f(a, @)", "x = f(a; b = @)", "x = [@, a]", "x = (@, a)", "x = (@)", "x = (@)(a, b)", "x = y -> @", "return @", "@", "a < b && return @"]
    statements = [replace(place, "@" => operator) for place in places for operator in JuliaReader.VALUE_OPERATORS]
    @test compare_statements(statements).different == 0
    @test compare_statements(filter(!contains("(a, b)"), statements)).accepted > 150
    statements = [replace(place, "@" => operator) for operator in ("+", "<", "!", "~", "&", "===", "&&", ":") for place in ("x = @\n a", "x = f(@\n)", "x = f(; @)", "@ = a", "(@, x) = a",
                  "x = @ -> a", "x = (@) -> a", "x = (@).a", "x = (@)[1]", "x = @ + @", "x = (@) + (@)", "x = a ? @ : b", "x = \"\$(@)\"", "x = \"\$@\"", "for @ in a\n end", "x = [@ a]", "f(() -> (@ = a), b)", "f(() -> ((@, x) = a), b)")]
    @test compare_statements(statements).different == 0
    # The `-` before a number is an operator when a `[` or a `{` is behind the number, also with a space between them.
    places = ["x = [a -1 [b]]", "x = [a -9223372036854775808 [b]]", "x = a[b -9223372036854775808 [x]]", "x = [a -1.5 [b]]", "x = [a +1 [b]]", "x = [a -1 {b}]", "x = -1[1]", "x = [-1[1]]", "x = [a -1\n [b]]", "x = [a -1; [b]]",
              "x = [a -1, [b]]", "x = [a -1 b]", "x = [a -2^2 [b]]", "x = [a -9223372036854775808 b]", "x = [a -1 (b)]", "x = f(-1, [b])", "x = f(-1\n[b])", "x = [f(-1) [b]]", "@m -1 [b]"]
    @test compare_statements(places).different == 0
    @test compare_statements(places).accepted > 8
    # A pattern stands between two `"` or between three of them, with flags or without them, and it can have more than one line.
    patterns = [replace("x = @", "@" => replace(place, "#" => text)) for place in ("#", "(#)", "f(#, a)", "[# a]") for text in ("r\"\"\"a\"\"\"", "r\"\"\"a\"\"\"m", "s\"\"\"a\"\"\"", "r\"\"\"a\nb\"\"\"i", "r\"a\nb\"i", "r\"\"\"\n    a \"b\"\n      \\\"\n   \t c\n\n    \"\"\"x", "s\"\"\"\n\n\ta\\\\\n\t b\\\\\"\"\"")]
    @test compare_statements(patterns) == (; accepted = 28, rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $pattern\n return x\nend" for pattern in patterns) == (; accepted = 28, different = 0)
    # A carriage return in a pattern is a new line, also together with the one behind it. Behind a `\`, Julia keeps it.
    returns = [replace(pattern, '\n' => ending) for pattern in patterns if contains(pattern, '\n') for ending in ("\r\n", "\r")]
    @test compare_statements(returns) == (; accepted = 24, rejected = 8, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $pattern\n return x\nend" for pattern in returns) == (; accepted = 24, different = 0)
    @test compare_statements(["x = r\"a\0\"", "x = s\"\"\"\n\0\"\"\""]).accepted == 0
    # An assignment in the parentheses of a mark is the same statement as without them.
    assignments = [replace(place, "#" => "$mark($assignment)") for mark in ("@inbounds", "@inline") for assignment in ("a[1] = 2", "a.b = 2", "x = a[1]", "a[1] += 2", "a[1] = b = 2") for place in ("#", "a && #", "x = #", "(#; 1)", "x = f(#, 1)", "x = [# 1]", "@m # 1", "x = a ? # : 1")]
    @test compare_statements(assignments).different == 0
    @test compare_statements(assignments) == (; accepted = 54, rejected = 26, stricter = 0, different = 0)
    updates = ["x = [(a[1] += 2) 1]", "x = [(b += 2) 1; 3 4]", "x = Int[(b += 2) 1]", "x = [(b += 2); 1]", "x = [(b += 2), 1]"]
    @test compare_statements(updates) == (; accepted = 5, rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $assignment\n return x\nend" for assignment in assignments).different == 0
    @test compare_statements(["@inbounds(a[1] = 2, b)", "@inbounds(; a = 2)", "@inbounds(a[1] = 2) = 3", "@inbounds(a = 1, b = 2)"]).accepted == 0
    # A float with the base 16 has an exponent of two. Its bits are those of stock Julia, also right between two floats.
    floats = ["0x1p63", "0x1.8p3", "0x.8p0", "0x1.p3", "0x1P3", "0x1p-2", "0x1p+3", "0xAbC.dEfp-3", "0x1_0p3", "0x_1p3", "0x1p1_0", "0x0p0", "0x0p99999", "0xfp3", "0x1ep-1", "0x1fffffffffffff8p0", "0x1fffffffffffff7p0",
              "0x1.00000000000008p0", "0x1.0000000000000801p0", "0x1.00000000000018p0", "0x1p-1074", "0x1p-1075", "0x1.8p-1075", "0x1.8p-1074", "0x1p-1076", "0x1p-99999", "0x1.fffffffffffffp1023", "0x0.fffffffffffff8p-1022"]
    places = ["x = @", "x = -@", "x = a + +@", "x = f(@, [1 @])", "x = @ * a - @", "x = a[1]:@", "x = (@)^2", "x = \"\$(@)\"", "@m a @", "x = a ? @ : -@"]
    statements = [replace(place, "@m" => "@m", r"@(?!m)" => float) for place in places for float in floats]
    @test compare_statements(statements) == (; accepted = length(statements), rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $statement\n return x\nend" for statement in statements).different == 0
    generator = MersenneTwister(713)
    digits(count) = String(rand(generator, collect("0123456789abcdefABCDEF"), count))
    random_floats = ["x = 0x$(digits(rand(generator, 1:20))).$(digits(rand(generator, 0:20)))p$(rand(generator, (rand(generator, -1160:1010), rand(generator, -60:60))))" for _ in 1:400]
    @test compare_statements(random_floats).different == compare_statements(random_floats).stricter == 0
    wrong = ["0x1.8", "0x1p", "0xp3", "0x.p3", "0x1p3x", "0x1p3f0", "0x1p3.5", "0x1p2000", "0x1_p3", "0x1__0p3", "0x1p3_", "0x1p+", "0b1p3", "0o1p3", "0x1.8.8p3", "0x1p3p3"]
    @test compare_statements("x = $float" for float in wrong) == (; accepted = 0, rejected = length(wrong), stricter = 0, different = 0)
    # `:true` is `:(true)`, which is the value `true`.
    places = ["x = @", "x = f(@, a)", "x = [@, 1]", "x = a ? @ : 1", "x = a == @", "x = !@", "x = a[@]", "x = (@, a)", "x = (; b = @)", "x = \"\$(@)\"", "a && return @", "x = a:(@)", "x = @:a", "x = @.a"]
    statements = [replace(place, "@" => value) for place in places for value in (":true", ":false")]
    @test compare_statements(statements) == (; accepted = length(statements), rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $statement\n return x\nend" for statement in statements) == (; accepted = length(statements), different = 0)
    @test compare_statements(["x = :true(1)", "x = : true", "x = quote\n f(:true)\nend"]).accepted == 0
    # A `\`` is a letter in a text and in a character. The text of the program keeps the `\`.
    places = ["x = \"a\\`b\\`\"", "x = \"\"\"\n    \\`a\\`\n    \"\"\"", "x = \"\\`\$(a)\\`\"", "x = '\\`'", "x = ['\\`', \"\\`\"]", "@m \"\\`\""]
    @test compare_statements(places) == (; accepted = length(places), rejected = 0, stricter = 0, different = 0)
    described = ["\"\"\"Gives the \\`value\\`\"\"\"\nstruct A\n value::Int\nend", "\"Gives the \\`value\\`\"\nf(x) = x", "struct A\n \"the \\`value\\`\"\n value::Int\nend"]
    @test compare_readers(described) == (; accepted = length(described), rejected = 0, stricter = 0, different = 0)
    @test compare_printed([described; ["function f(a)\n $place\n return x\nend" for place in places]]) == (; accepted = length(described) + length(places), different = 0)
    # A local function with a name can have a `@noinline`.
    locals = ["@noinline function g(b)\n  error(b)\n end", "@noinline g(b) = error(b)", "@noinline g(b::Int)::Int = 1", "if a\n  @noinline g(b) = b\n end", "@noinline function g()\n  @noinline h() = 1\n  return h()\n end"]
    @test compare_statements(locals) == (; accepted = length(locals), rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $statement\n return x\nend" for statement in locals) == (; accepted = length(locals), different = 0)
    wrong = ["@noinline function (b)\n  return b\n end", "@noinline\ng(b) = b", "x = @noinline g(b) = b", "@noinline b -> b", "@noinline g(1)"]
    @test compare_statements(wrong).accepted == compare_statements(wrong).different == 0
    # In code, the mark before a short method is a part of the code, as before a long one. A macro call with a definition stands only between the definitions.
    quotes = ["x = quote\n @noinline g(b) = b\nend", "x = :(@noinline g(b) = b)", "x = quote\n @noinline g(b::Int)::Int = b\n 1\nend"]
    calls = ["@m @noinline g(b) = b", "@m(@noinline g(b) = b)", "@m a @noinline g(b) = b"]
    codes = [["function f(a)\n $statement\n return x\nend" for statement in quotes]; calls]
    @test compare_readers(codes) == (; accepted = length(codes), rejected = 0, stricter = 0, different = 0)
    @test compare_printed(codes) == (; accepted = length(codes), different = 0)
    # Behind a name in a text, a sign such as `→` ends the name. Julia refuses other signs there, such as `—`, and each letter that a name can have.
    texts = [replace(place, "#" => letter) for letter in ("→", "…", "·", "«", "±", "≤", "∈", "\u300c") for place in ("x = \"\$a#\"", "x = \"#\$a# \$(a)#\$b\"", "x = \"\"\"\n    \$a#\n    \"\"\"", "x = `ls \$a#`")]
    @test compare_statements(texts).different == 0
    @test compare_statements(filter(!contains('`'), texts)) == (; accepted = 24, rejected = 0, stricter = 0, different = 0)
    @test compare_printed("function f(a)\n $text\n return x\nend" for text in texts).different == 0
    @test compare_statements("x = \"\$a$letter\"" for letter in ("é", "π", "′", "°", "😀", "—", "\u3002")).accepted == 0
    # The other keywords of a call are a value.
    uses = ["options", "options[:a]", "options.a", "(options, 1)", "(; options)", "(; options, b = options)", "g(; options, options...)", "g(options...)", "[name for (name, value) in options]", "options::Any",
            "map(options -> options + 1, a)", "() -> options", "length(options) + length(options, 1)", "-options", "a + options * 2", "\"a\$options \$(options)\"", "@isdefined(options)", "options ? options : 1"]
    methods = ["function f(a; options...)\n return $use\nend" for use in uses]
    @test compare_readers(methods) == (; accepted = length(uses), rejected = 0, stricter = 0, different = 0)
    @test compare_printed(methods) == (; accepted = length(uses), different = 0)
    # A `~` stands before one value.
    places = ["x = ~a", "x = a == ~b", "x = a * ~b + c", "x = -~a", "x = ~~a", "x = !~a", "x = ~a^2", "x = ~f(a)[1]", "x = [a, ~b]", "x = [a ~b]", "x = f(a, ~b)", "x = a ~ b", "x = a ~b", "x = a~b", "x = ~(a)", "x = ~(a, b)", "x = (~)(a)",
              "x = ~a ? b : c", "x = ~a:b", "x = ~[a]", "~a", "x = .~a", "x = a .~ b", "x = ~a.b", "x = a && ~b", "x ~= a", "x = ~", "x = ~ a", "x = [~a ~b]", "x = [\"a\",~\"b\"]", "x = ~a::Int", "x = ~-1", "x = ~1", "return ~a", "x = ~(a...)", "x = (~)(a...)", "x = f(~a...)", "x = f(a, b... ~ c)", "x = ~(a, b...)", "x = ~(a;)", "x = ~()", "x = .~(a)", "x = (~).(a)", "x = (~).(a, b)", "x = [a ~ b]", "x = [a~b]", "x = [a .~b]", "x = [a ~b c]", "x = [(a ~b)]", "x = [f(a ~b)]", "x = [a ~b; c -~a]", "x = [a + b ~b]", "x = [a == b ~c]", "x = [a\n~b]", "x = Int[a ~b]", "x = a[b ~c]", "x = a ~ b...", "x = ~(a..., b)", "@m a ~b", "@m a ~ b", "x = @async a ~b"]
    @test compare_statements(places).different == 0
    @test compare_statements(places).accepted > 15
    # A `do` block stands after an operator that is called as a function, and not after one that can also stand before one value, such as `-`.
    calls = ["x = @(a) do\n g(a)\nend", "x = @(a) do y\n g(y)\nend", "x = a + @(a) do y\n g(y)\nend + b", "x = @(a) do y, z\n g(y)\nend(b)", "x = @(a) do y\n g(y)\nend.first", "x = f(@(a) do y\n g(y)\nend, b)"]
    compare_calls(operators) = compare_statements(replace(call, "@" => operator) for call in calls for operator in operators)
    @test compare_calls(("!=", "==", "<", "*", "%", "===", "=>")) == (; accepted = 7 * length(calls), rejected = 0, stricter = 0, different = 0)
    @test compare_calls(("+", "-", "!", "~", "<:", "::")) == (; accepted = 0, rejected = 6 * length(calls), stricter = 0, different = 0)
    @test compare_statements(["x = !=(A => a, B => [a, b]) do\n g(a)\nend", "x = ==(a, b) do y\n g(y)\nend"]) == (; accepted = 0, rejected = 0, stricter = 2, different = 0)
    # The parser of Julia knows no rule of a scoped value with a type, and of a keyword as a type.
    forms = ["const DEPTH = ScopedValue(0::T)", "const DEPTH = ScopedValue(x::T)", "@m const DEPTH = ScopedValue((x::T))", "function f(x, y = 1, ::String)\n return x\nend"]
    @test compare_readers(forms) == (; accepted = 0, rejected = 4, stricter = 0, different = 0)
    @test compare_readers(["function f(x)\n if x == $value$text\n  return 1\n end\n return 2\nend" for value in ("true", "false", "1") for text in ("\"\"", "\"a\"", "\"\"\"a\"\"\"")]) ==
          (; accepted = 0, rejected = 9, stricter = 0, different = 0)
    # A scoped value has any expression as its first value, and one with a literal has another tree.
    @test compare_readers("const A = ScopedValue$type($value)" for value in ["-1", "f(x)", "b", "b.c", "(1, 2)", "x -> x + 1", "\"a\$(1)\"", "Int[]", "nothing", "Inf", ":a", "Vector{Int}", "Color(1, nothing)"] for type in ("", "{Any}", "{Union{Int,Nothing}}")) ==
          (; accepted = 39, rejected = 0, stricter = 0, different = 0)
    # A constant has any expression as its value, but a set of restrictions and a value on more lines have forms of their own.
    values = ["-1", "- 1", "f(x)", "b", "b.c", "(1, 2)", "x -> x + 1", "\"a\$(1)\"", "[1, 2][1]", "Int[]", "nothing", "Inf", "C_NULL", ":a", "Vector{Int}", "Box{Int}(1)", "NTuple{2,Int}(x)", "Color(1, nothing)"]
    @test compare_readers("const A$type = $value" for value in values for type in ("", "::Any")) == (; accepted = 2 * length(values), rejected = 0, stricter = 0, different = 0)
    forms = ["const A = ScopedValue(f(1), 2)", "const A = ScopedValue(x = 1)", "const A::Int = ScopedValue(1)", "const A = restrictions(f(1))", "const (A = 1)", "const A, B = 1, 2"]
    @test compare_readers(forms) == (; accepted = 0, rejected = length(forms), stricter = 0, different = 0)
    @test compare_readers(["const A = begin\n 1\nend", "const A = b ? 1 : 2", "const A = B = 1"]) == (; accepted = 2, rejected = 0, stricter = 1, different = 0)
    rules = ["function f(x)\n return !where(x)\nend", "struct Box\n value:: # the value\n return end", "function f(x)\n declares(g())\n return x\nend", "@document struct\n Box\n make(x) = 1\n value::Int = 1\nend"]
    @test compare_readers(rules) == (; accepted = 1, rejected = 0, stricter = 3, different = 0)
    # The type behind an `isa` can have a part that only the run knows.
    @test compare_statements("c = a isa $type" for type in ("Box{f(x)}", "Box{Int<:Real}", "Point{Int,push!(x, 1)}")) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    # A variable with a type, which stands only behind a name.
    types = ["Int", "Any", "Vector{Int}", "Union{Nothing,Box{T}}", "Tuple{Int,Vararg{Int}}", "typeof(a)", "Core.Int", "1", "(Int)", "Int = 2"]
    @test compare_statements("$place::$type = $value" for place in ("c", "a", "_", "a.b", "a[1]", "f(a)", "(c)", "(c, a)", "1", "Int") for type in types for value in ("1", "a -> a", "b = 1", "1, 2")).different == 0
    @test compare_statements("c::$type = $value" for type in types[1:5] for value in ("1", "(1, 2)", "f(a)", "[a]")) == (; accepted = 20, rejected = 0, stricter = 0, different = 0)
    typed_places = ["c::$type, a = 1, 2" for type in types[1:5]]
    append!(typed_places, ["a, c::Int = f(b)", "(c::Any, d::Int) = b", "local c, d::Int = b", "let (c::Int, d) = b, e = 1\n f(c)\nend", "(c::Int,) = b", "c::Int, _ = b", "if a\n return c, d::Int = b\nend",
                            "x = (c, d::Int) = b", "x = c, d::Int = e::Int = b", "x = c::Int = 1", "x = (c::Int = 1)", "x = begin\n c, d::Int = b\nend"])
    @test compare_statements(typed_places) == (; accepted = length(typed_places), rejected = 0, stricter = 0, different = 0)
    @test compare_statements(["c::Int, d.e = b", "c[1], d::Int = b", "c::Int, (d, e) = b", "c, (d::Int, e) = b", "c, _::Int = b", "c::Int, d... = b", "c, 1::Int = b", "c, f(a)::Int = b", "for (c::Int, d) in b\nend",
                              "f(c, d::Int = b)", "x = (c, d::Int = b)", "f((c, d::Int) = b)", "f(; x = c::Int = 1)", "f(x = (c, d::Int) = b)", "x += c::Int = 1", "x, c::Int += b", "x = a::Int", "x = (a::Int, b)"]).different == 0
    @test compare_statements(["c::Int, a = 1, 2", "a, c::Int = 1, 2", "g(() -> (c::Int = 1))", "if a\n c::Int = 1\nend", "a && (c::Int = 1)", "x = (c::Int = 1)", "return c::Int = 1", "c::Int += 1", "c :: Int = 1", "c::Int\n= 1"]).different == 0
    # The type of a function, and of `Base.Condition`, whose name has the `Base.`. Each other name with a module has no type here.
    @test compare_statements("c::$type = 1" for type in ("typeof(f)", "typeof(Base.Condition)", "Vector{typeof(Base.Condition)}", "Union{Int,typeof(Base.Condition)}")) == (; accepted = 4, rejected = 0, stricter = 0, different = 0)
    @test compare_statements("c::typeof($name) = 1" for name in ("Base.isempty", "Base._wait2", "Random.seed!", "Base.length", "Core.Int", "a.b", "Base.Condition()", "1")).different == 0
    # `Union` alone is a type and a value, and no name of a variable or of a function.
    @test compare_statements(["x = Union", "x = a[Union].b", "x = f(Union, a)", "x = a isa Union", "x = b::Union", "x = Union[]", "x = Union[a, b]", "x = Vector{Union}(undef, 1)", "x = (Union,)"]) ==
          (; accepted = 9, rejected = 0, stricter = 0, different = 0)
    @test compare_statements(["Union = a", "x = Union(a)", "x = Union -> a", "for Union in a\n end", "(Union, x) = a", "x = f(; Union = a)", "x = Union.a"]).different == 0
    # The type of a new array can have a part that only the run knows.
    new_arrays = ["return $type(undef, 1)" for type in ("Vector{typeof(x)}", "Vector{Vector{typeof(x)}}", "Vector{x}", "Vector{f(x)}")]
    @test compare_readers("function f(x)\n $statement\nend" for statement in new_arrays) == (; accepted = 4, rejected = 0, stricter = 0, different = 0)
    # The compiler knows this type, because `g` is a function and no variable.
    @test compare_readers(["function f(x)\n return Vector{typeof(g)}(undef, 1)\nend"]) == (; accepted = 1, rejected = 0, stricter = 0, different = 0)
    # A whole number in the braces of a type has 60 bits, so the reader refuses a larger one.
    @test compare_readers(["const Cell = Box{-9223372036854775808}", "const Cell = Box{288230376151711743}"]) == (; accepted = 1, rejected = 0, stricter = 1, different = 0)
    # `Union{}` is a type and a value, and it adds nothing to another union. No argument, no field and no result of a function can have it as its type.
    empty_unions = ["x = Union{}", "x = f(Union{}, a)", "x = a isa Union{}", "x = b::Union{}", "x = 1::Union{}", "x = Union{}[]", "x = Vector{Union{}}(undef, 0)", "x = Union{Union{},Int}", "x = Union{Union{},Missing,Nothing,Int}"]
    @test compare_statements(empty_unions) == (; accepted = length(empty_unions), rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["function f(a::Union{})\n return 1\nend", "function f(a)::Union{}\n return a\nend", "struct Empty\n a::Union{}\nend"]) == (; accepted = 0, rejected = 0, stricter = 3, different = 0)
    # A pair is a part of the call of `with` and of `IOContext`, and a value in the call of a variable with one of these names.
    @test compare_statements("$name(() -> f(1), $pair)" for name in ("with", "IOContext") for pair in ("a => 2", "a => 2, b => 3", ":a => 2", "a => b => 3")).different == 0
    # Here the reader of Julia code takes only a name before the `=>` in each `with`, because it knows no variables.
    pairs = ["with" => "DEPTH => 2", "with" => "DEPTH => 2, WIDTH => 3 => 4", "IOContext" => "DEPTH => 2", "IOContext" => "1 => 2, 3 => 4", "IOContext" => "1 => 2 => 3", "IOContext" => "[1 => 2]"]
    variables = ["function walk($name)\n return $name(() -> walk(1), $pair)\nend" for (name, pair) in pairs]
    @test compare_readers(variables) == (; accepted = length(variables), rejected = 0, stricter = 0, different = 0)
    result = compare_readers(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 400
    @test result.rejected > 3000
    # A wrong part of a tuple type can be each value, and it gets an error as other wrong types do. Only the last part repeats.
    parts = ["Vararg", "Vararg{Int}", "Vararg{Int,2}", "Vararg{Int,x}", "Vararg{}", "Vararg{false}", "false", "x.f(1)", "\"a\$b\"", "Vector{Int}[]", "continue", " x -> Int", "return Int", "x.y = Int", "(a, b)", ":a"]
    texts = ["struct Line\n first::$(replace(place, "|" => part))\nend" for part in parts for place in ("Tuple{|}", "Tuple{|,Int}", "Tuple{Int,|}", "Vector{Tuple{String,|}}", "NTuple{|,Int}", "NTuple{1,|}")]
    @test compare_readers(texts) == (; accepted = 9, rejected = 84, stricter = 3, different = 0)
    # A type parameter as the count of the parts. The method keeps it when another place names it. Only the reader of the compiler sees a name that is no type parameter.
    counts = ["function f(x::$type) where {N,T}\n return $value\nend" for type in ("NTuple{N,T}", "Tuple{Vararg{T,N}}", "Tuple{String,Vararg{T,N}}", "Point{N,T}", "Vector{NTuple{N,T}}") for value in ("1", "N", "Point{N,T}(x)", "NTuple{N,T}[]")]
    @test compare_readers(counts) == (; accepted = length(counts), rejected = 0, stricter = 0, different = 0)
    values = ["function f(x::$type)\n return Tag{$value}(1)\nend" for type in ("Tag{3}", "Tag{-3}", "Tag{true}", "Point{2,Int}", "Point{2,<:Real}") for value in ("3", "false", "-1")]
    @test compare_readers(values) == (; accepted = length(values), rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["struct Point{N,T}\n parts::NTuple{N,T}\nend", "struct Line{N}\n first::Tuple{Int,Vararg{Int,N}}\nend", "function f(x::NTuple{N,Int}, y::Tag{N}) where {N<:Any}\n return 1\nend"]).accepted == 3
    @test compare_readers(["struct Point\n parts::NTuple{N,Int}\nend", "function f(x::Vector{3})\n return 1\nend", "function f(x::Tag{:a})\n return 1\nend"]) == (; accepted = 0, rejected = 0, stricter = 3, different = 0)
    # No type parameter is the count of the parts and also their type. Julia finds this only when it makes the type of a value.
    @test compare_readers(["struct Point{N,T}\n parts::NTuple{T,T}\n others::Vector{N}\nend"]) == (; accepted = 0, rejected = 0, stricter = 1, different = 0)
    # A function, a list from a rule and a rule without brackets hold no statement of the loop around them, so the call of a macro in them can hold a call of a macro as a statement.
    made = "@m(b, begin\n@n 1\nend)"
    rules = ["g(z -> $made)", "g([$made for z in a])", "g([1 for z in a if $made])", "g($made for z in a)", "g(1 for z in a if $made)", "g(1 for z in a for w in $made)"]
    @test compare_statements("for x in a, y in b\n $rule\n end" for rule in rules) == (; accepted = length(rules), rejected = 0, stricter = 0, different = 0)
    @test compare_statements("for x in a, y in b\n $rule\n end" for rule in ("g($made)", "g(z for z in $made)", "g(1 for w in a for z in $made if w)", "g(z for z in $made if z)")).different == 0
    # A symbol can have the name of a keyword or of an operator.
    texts = ["function f(x)\n return g(x, $symbol($value))\nend" for symbol in (":for", ":struct", ":+", ":÷", ":&&", ":...") for value in ("", "x, 1")]
    @test compare_readers(texts) == (; accepted = 12, rejected = 0, stricter = 0, different = 0)
    # Julia reads a sign in parentheses behind a `:` as a symbol. The language takes the operators, with no space in the parentheses. The rest of the text must be right.
    write_symbols(signs, places...) = [replace(place, "@" => sign) for sign in signs for place in places]
    operators = write_symbols(["&&", "||", ":", "=>", "<:", "===", "+", "<", "!", "=", "+=", "//=", "::", "->", "...", "~"], "x = :(@)", "x = [:(@)]")
    @test compare_statements(operators) == (; accepted = length(operators), rejected = 0, stricter = 0, different = 0)
    others = [write_symbols([".="], "x = :(@)", "x = [:(@)]"); write_symbols(["=", "&&", ":", "+", "<"], "return f(x, :( @ ), 1)")]
    @test compare_statements(others) == (; accepted = 0, rejected = 0, stricter = length(others), different = 0)
    @test compare_statements(["x = (=)", "x = :(=) +", "x = :(=", "x = f(:(=), = a)"]) == (; accepted = 0, rejected = 4, stricter = 0, different = 0)
    # An inner method can have the type of its result.
    inner = ["struct Box{T}\n value::T\n function Box(value::T)::Box{T} where {T}\n  return new{T}(value)\n end\nend", "struct Box\n value::Int\n function Box()::Box\n  return new(1)\n end\nend"]
    @test compare_readers(inner) == (; accepted = 2, rejected = 0, stricter = 0, different = 0)
    # A value directly after a bracket is a product in Julia, and the assignment of a constant stands in no parentheses there.
    statements = ["if $sign(x, a)$(gap)g(x)\n end" for sign in ("+", "==", "<", "f") for gap in ("", " ")]
    @test compare_statements(statements).different == 0
    @test compare_readers(["const(LIMIT = 1)", "const (LIMIT = 1)\nconst A = 2", "const (LIMIT) = 1", "const LIMIT = (1)"]).different == 0
    # A constant with a type also needs a name.
    typed = ["const ::Int = 1", "const (::Int) = 1", "const ::Int = add(1, 2)", "const (LIMIT::Int) = 1"]
    @test compare_readers(typed) == (; accepted = 1, rejected = 3, stricter = 0, different = 0)
    # The `-` before a number with an index stands before the whole value, as in `-(1[1, 2])`. Only Julia reads an operator as the name of a field.
    @test compare_readers(["function f(x)\n return x == -1[1, 2]\nend", "struct  Box ~\n value::Int\nend"]) == (; accepted = 1, rejected = 0, stricter = 1, different = 0)
    # Julia reads a text directly after `in` and after the name of a macro without its values, and the reader refuses each such text.
    write_task(gap) = "function f(x)\n return @async$gap\"a\$x\"\nend"
    @test compare_readers(map(write_task, ("", " "))) == (; accepted = 1, rejected = 0, stricter = 1, different = 0)
    write_loop(value) = "function f(x)\n for letter in$value\n  g(letter)\n end\nend"
    values = ["\"a\$x\"", "\"a\\nb\"", "\"\"\"a\\nb\"\"\"", "\"ab\""]
    @test compare_readers(map(write_loop, values)) == (; accepted = 0, rejected = 0, stricter = 4, different = 0)
    @test compare_readers([[write_loop(" $value") for value in values]; write_loop("'a'")]) == (; accepted = 5, rejected = 0, stricter = 0, different = 0)
    # The parser of Julia reads a function without a name after three new lines. When the last test fails, Julia has a repair, and `has_misread_method` can go.
    write_method(gap) = "function (limit::AtLeast$gap)(value::Int)\n return value\nend"
    @test compare_readers(write_method(gap) for gap in ("", "\n", "\n\n", "\n # c\n", " # c\n", " #= c\n\n\n =#")) == (; accepted = 6, rejected = 0, stricter = 0, different = 0)
    misread = [write_method(gap) for gap in ("\n\n\n", "\n # c\n # d\n", " # c\n\n\n", "\n\n\n\n ")]
    @test all(has_misread_method, misread) && all(text -> find_printer_fault(text) === nothing, misread)
    @test compare_readers(misread) == (; accepted = 0, rejected = 0, stricter = 0, different = 0)
    @test all(text -> JuliaReader.describe_definitions(text) != JuliaReader.describe_definitions(write_method("")), misread)
    # So do two new lines behind one argument without a name of a function, when the next line starts with a `(`. Julia then refuses the text.
    write_closure(arguments; rest = "\n(a, b) = x") = "function f(a)\n return g(function ($arguments)$rest\n return a\n end)\nend"
    refused = [write_closure("x$gap") for gap in ("\n\n", "\n#= c =#\n", "\n # c\n", "::Int\n\n")]
    @test all(has_misread_method, refused) && all(text -> JuliaReader.describe_definitions(text) === nothing && find_printer_fault(text) === nothing, refused)
    @test compare_readers(refused) == (; accepted = 0, rejected = 0, stricter = 0, different = 0)
    closures = [[write_closure("x$gap") for gap in ("", "\n", "\n\n\n", "#= c =#\n")]; write_closure("x, y\n\n"); write_closure("x\n\n"; rest = "\na = x")]
    @test !any(has_misread_method, closures) && compare_readers(closures) == (; accepted = length(closures), rejected = 0, stricter = 0, different = 0)
    # The printer writes a `return` in a closure as `x -> value`, and the tree of Julia has no block for `x -> (value;)`.
    closures = ["f(a) = x -> begin\n return $value\nend" for value in ("(a = 2x;)", "(a = :(b);)", "(2x;)", "(a = 2x; a)")]
    @test all(text -> find_printer_fault(text) === nothing, closures)
    # An operator takes a list when it is a function of the language, also in code for a macro.
    call_with_list(sign) = ["function f(a)\n return $sign(a...)\nend", "f(a) = :($sign(a...))"]
    @test compare_readers(mapreduce(call_with_list, vcat, ["+", "-", "!", "==", "<", "÷", "in", "=>", "⊻", "⊼", "≈", "∈", "∉"])) == (; accepted = 26, rejected = 0, stricter = 0, different = 0)
    @test compare_readers(mapreduce(call_with_list, vcat, ["===", "!==", "isa", "<:", ">:", "::", "≤"])) == (; accepted = 0, rejected = 14, stricter = 0, different = 0)
    # Julia gives a macro another tree for each form of a function, so the printed function has the form of the text.
    long = "g(x) = begin\n y = x\n y\nend"
    functions = ["@m $long b", "@m if a\n $long\nend", "@m (function g(x)\n return x\nend) b", "@m (function g(x)\n y = x\n y\nend) b", "f(a) = :($long)", "f(a) = quote\n for x in a\n $long\n end\nend", "f(a) = quote\n \$(g(x -> begin\n y = x\n return y\nend))\nend", "@m (function (x)\n y = x\n y\nend) b",
                 "struct A\n x::Int\n \"a\"\n function A(x::Int)\n  return new(x)\n end\nend", "@noinline function f(x)\n return x\nend", "f(a) = g(@inline(begin\n h(x) = begin\n  y = x\n  return y\n end\n h(a)\nend))"]
    @test all(text -> find_printer_fault(text) === nothing, functions)
    @test map(list_function_forms, functions) == [["="], ["="], ["function"], ["function"], ["="], ["="], [], ["function"], [], [], []]
    closures = ["@m (x -> begin\n y = x\n y\nend) b", "f(a) = :(map(x -> x, a))", "f(a) = quote\n map(a) do x\n  y = x\n  y\n end\nend", "@m @n(function (x)\n x\nend)", "f(a) = map(x -> begin\n y = x\n return y\nend, a)"]
    @test all(text -> find_printer_fault(text) === nothing, closures)
    @test map(list_function_forms, closures) == [["->"], ["->"], ["->", "do"], ["function"], []]
    # A `function` with a name directly in the code for a macro is a definition, and one in parentheses is a function in another one. One text can have both. A
    # function with a mark is the last part of a call.
    is_local = ["|" => false, "(|)" => true, "(@inline |)" => true, "@inline (|)" => true, "@inline(|)" => true, "@inline |" => false, "begin\n |\n a\nend" => false, "(begin\n |\n a\nend)" => true, "(a; |; b)" => true, "begin\n (|)\n a\nend" => true]
    write_place(place, name) = replace(place, "|" => "function $name(x)\n h(x)\n return x\nend")
    texts = ["$start$(write_place(first, "g")) $(write_place(second, "k"))$stop" for (first, _) in is_local if !contains(first, "@inline") for (second, _) in is_local for (start, stop) in ("@m " => "", "f(a) = quote\n @m " => "\nend", "f(a) = :(@m " => ")")]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0) && all(text -> find_printer_fault(text) === nothing, texts)
    @test all(contains(only(JuliaReader.describe_definitions("@m 1 $(write_place(place, "g"))")), "(closure g ") == is_closure for (place, is_closure) in is_local)
    # The printer gives a tuple that nobody uses to `_`, also in the last line of a method and of a closure.
    tuples = ["function f(x::Vector{Int})\n Tuple(x)\nend", "function f(x::Vector{Int})\n g = function (y)\n  h(y)\n  Tuple(x)\n end\n return g\nend", "function f(x::Vector{Int})\n if h(x)\n  Tuple(x)\n end\nend"]
    @test map(find_printer_fault, tuples) == [nothing, nothing, nothing]
    write_text(value) = "function f(x)\n return \"a$value b\"\nend"
    @test compare_readers(map(write_text, ("\$in", "\$(+)", "\$(in)", "\$( (in))", "\$isa", "\$(isa)", "\$( (isa))"))) == (; accepted = 1, rejected = 2, stricter = 0, different = 0)
    stricter = ["function f(x. ..)\n return x\nend", "function f(x)\n return g(x..  .)\nend", "@m struct A\n \"a\" \"b\"\n x::Int\nend", "@m struct A\n \"a\" x::Int\nend"]
    @test compare_readers(stricter) == (; accepted = 0, rejected = 0, stricter = 4, different = 0)
    # Julia ends a condition behind a quoted operator, and the call after it is the first statement of the block. The rule holds for no other place and hides no other error.
    conditions = ["function f(a)\n $start a &&$operator$rest\n  g(a)\n end\nend" for (start, rest) in ("if" => "g(a)", "while" => "can_take(a.b, a)", "if a\n elseif" => "g!(a)") for operator in (":!", ":+")]
    @test compare_readers(conditions) == (; accepted = 0, rejected = 0, stricter = 6, different = 0)
    message = "`:!g(a)`: this is not in the language"
    @test ends_with_quoted_operator(conditions[1], [message])
    @test !ends_with_quoted_operator(conditions[1], [message, "a value is missing before `)`"]) && !ends_with_quoted_operator(conditions[1], ["`:+g(a)`: this is not in the language"])
    @test !ends_with_quoted_operator("function f(a)\n if a\n  h(a, :!g(a))\n end\nend", [message])
    # The language has no definition in parentheses, and no message says it for these three.
    enclosed = ["(const A = Int, 1)", "(# c\n const A = 1)", "(mutable struct A\n x::Int\nend)", "(abstract type A end)", "(primitive type A 8 end)"]
    @test compare_readers(enclosed) == (; accepted = 0, rejected = 0, stricter = 5, different = 0)
    # The statement ends with its `end`, also before a return sign in the line. An operator is no count of the parts of a tuple.
    behind_end = ["f(a) = begin\n if a\n 1\n end$gap+ 2\nend" for gap in (" ", "\r", " \r  ")]
    @test compare_readers(behind_end) == (; accepted = 0, rejected = 0, stricter = 3, different = 0)
    @test compare_readers("f(x::$type) = 1" for type in ("NTuple{//,Int}", "NTuple{+,Int}", "Tuple{Vararg{Int,//}}")) == (; accepted = 0, rejected = 3, stricter = 0, different = 0)
    # No program has a macro with the name of one of Julia, and `Threads` exports two of them.
    threads = ["function f(x)\n return @threads g(x)\nend", "macro spawn(x)\n return x\nend"]
    @test compare_readers(threads) == (; accepted = 0, rejected = 2, stricter = 0, different = 0)
    # The pool of a `@spawn` is one of three symbols, with one more value behind it. Else, the symbol is the value of the task.
    spawns = ["f(x)", "(f(x))", "x + 1", "[x]", "begin\n f(x)\n return x\n end", ":a", "-x", "+(x, 1)", "x -> x", "\"a\"", "x ? 1 : 2"]
    texts = ["function f(x)\n return $name $before$value\nend" for name in ("@spawn", "Threads.@spawn"), before in ("", ":default ", ":interactive ", ":samepool "), value in spawns]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    @test compare_readers("function f(x)\n return Threads.@spawn$value\nend" for value in ("(f(x))", "(:default, f(x))", " :default", "(:default)", " :other", "[x]", " :default == x", " :default - x", " :default.a", " (:default, x)", "(:default, x = 1)")) ==
          (; accepted = 11, rejected = 0, stricter = 0, different = 0)
    @test compare_readers("function f(x)\n return $value\nend" for value in ("@spawn", "@spawn()", "@spawn x f(x)", "@spawn :other f(x)", "@spawn(x, f(x))", "@spawn(:default, x, x)", "Base.@spawn f(x)")) ==
          (; accepted = 0, rejected = 7, stricter = 0, different = 0)
    set_thread(types, values; result = "Cint") = "function f(x)\n return ccall(:jl_set_task_tid, $result, $types, $values)\nend"
    @test compare_readers([set_thread("(Any, Cint)", "x, 0"), set_thread("(Any, Int32)", "x, y - 1"; result = "Int32")]) == (; accepted = 2, rejected = 0, stricter = 0, different = 0)
    @test compare_readers([set_thread("(Any, Int)", "x, 0"), set_thread("(Any, Cint)", "x"), set_thread("(Any, Cint)", "x, 0"; result = "Cvoid"), "function f(x)\n return ccall(:jl_threadid, Cint, ())\nend"]) ==
          (; accepted = 0, rejected = 4, stricter = 0, different = 0)
    # A field with an `@atomic`, its read, its write and its update.
    fields = ["@atomic x::Int", "@atomic x", "\"a\"\n @atomic x::Vector{T}", "@atomic x::Int\n y::Int\n @atomic z::T"]
    @test compare_readers("mutable struct A{T}\n $field\nend" for field in fields) == (; accepted = 4, rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["struct A\n @atomic x::Int\nend", "mutable struct A\n @atomic\nend", "mutable struct A\n @atomic f(x)\nend", "mutable struct A\n @atomic x::Int = 1\nend"]) ==
          (; accepted = 0, rejected = 4, stricter = 0, different = 0)
    uses = ["@atomic x.a = y", "@atomic x.a += y", "@atomic x.a = @atomic(x.a) + y", "@atomic f(x).a.b *= 2", "@atomic x[f(y)].a -= 0x01", "y && @atomic x.a = 1", "y || (@atomic x.a = 1)", "z = @atomic x.a", "z = (@atomic x.a).b", "z = @atomic(x.a) + 1",
            "z = [@atomic x.a]", "f(y -> @atomic y.a)", "f(@atomic(x.a), 1)", "z = @atomic x.a = y", "(@atomic x.a) === nothing || return 1", "@atomic (x.a = 1)", "z = y ? @atomic(x.a) : 1",
            "@atomic :monotonic x.a = y", "@atomic :acquire_release x.a += y", "z = @atomic :acquire x.a", "z = @atomic(:unordered, x.a) + 1", "@atomic :release x.a = y ? 1 : 2", "z = @atomic :sequentially_consistent x.a",
            "(@atomic :monotonic x.a) == 0x00 || return 1", "@atomicswap x.a = 1", "z = @atomicswap x.a = f(y)", "z = @atomicswap :acquire x.a = y", "(@atomicswap x.a = f(y)) !== 0.0 || return 1", "f((@atomicswap f(x).a.b = 1;), y)", "z = (@atomic x.a = 1) + 1"]
    @test compare_readers("function f(x, y)\n $use\n return x\nend" for use in uses) == (; accepted = length(uses), rejected = 0, stricter = 0, different = 0)
    wrong = ["@atomic x", "@atomic x.a", "@atomic", "@atomic x.a + 1", "@atomic max(x.a, 1)", "@atomic :acquire x.a", "@atomic x[1]", "@atomic x.a += f(y)", "@atomic x = 1", "@atomic x.a, y", "(@atomic x.a) = 1", "(@atomic x.a) += 1",
             "(@atomic x.a), y = 1, 2", "@inbounds @atomic x.a", "@atomic @inbounds x.a", "f(@atomic x.a = 1)", "@atomic x.a::Int", "z = @atomic :release x.a", "@atomic :acquire x.a = 1", "@atomic :unordered x.a += 1", "z = @atomic :not_atomic x.a", "z = @atomic :other x.a",
             "@atomicswap x.a", "@atomicswap x.a += 1", "@atomicswap x = 1", "@atomicswap", "z = @atomicswap :unordered x.a = 1", "z = @atomic :acquire", "z = @atomic(:acquire, x.a, 1)"]
    @test compare_readers("function f(x, y)\n $use\n return x\nend" for use in wrong) == (; accepted = 0, rejected = length(wrong), stricter = 0, different = 0)
end

@testset "a long line is wrong only when it has a place for a new line" begin
    write_line(start, rest) = "macro m(a)\n    return quote\n        $start\$(join_names($("n"^50), \"$("t"^50)\"))$rest\n    end\nend\n"
    # The printer gives the value of a name no new line.
    names = [write_line(start, " <: State\n            x::Int\n        end") for start in ("struct ", "mutable struct ")]
    @test all(text -> isempty(find_wrong_lines(text)) && find_printer_fault(text) === nothing, names)
    @test all(text -> length(find_wrong_lines(text)) == 1, [write_line("x = ", ""), write_line("struct A <: State{a} end; x = ", ""), write_line("f(a, ", ")")])
end

@testset "the letters that can stand behind a name in a text are those of Julia" begin
    ends_name(letter) = Base.JuliaSyntax.Tokenize.is_operator_start_char(letter) || Base.JuliaSyntax.Tokenize.is_never_id_char(letter)
    letters = [Char(code) for code in [0x80:0xff; 0x2000:0x2bff; 0x3000:0x303f]]
    @test filter(letter -> Compiler.is_sign_letter(string(letter), 1) != ends_name(letter), letters) == []
    @test filter(letter -> Compiler.is_sign_letter(string(letter), 1) && !ends_name(letter), [Char(code) for code in [0x100:0xd7ff; 0xe000:0x10ffff]]) == []
    @test !any(text -> Compiler.is_sign_letter(text, 1), ["\xe2\x86", "\xe2", "\xc2", "\x86", "a", ""])
end
