# The texts that compare `parse_code` and `parse_written_code` with the parser of Julia.

load_helpers("RandomMacro")

# The files are no part of the compiler, but they use its functions.
foreach(name -> Base.include(CompilerInJulia, joinpath(dirname(@__DIR__), "parser", name)), ("Code.gl", "WrittenCode.gl"))

"Texts with the forms of the language."
const CODE_TEXTS = ["limit", "12", "1.5f0", "'a'", "'é'", "\"a \$b c\"", "\"\"\"\n  a\n  b\"\"\"", "nothing", ":size", "point.x", "a.b.c", "list[1]", "list[end]", "Int[1, 2]", "[1, 2]", "a:b", "-a", "!a",
    "a + b + c", "a * b * c", "a + b - c", "a && b || c", "a < b", "a === nothing", "f(<:)", "f(===, <:, isa)", "(<:)(A, B)", "(<:)(A, B...)", "(A) <: B", "x -> x <: Int", "x isa Int", "f()", "f(a, b...)", "(+)(a..., 1, 2)", "+(a..., 1, 2)", "-(a...)", "-(a...)^2 * b", "!(a...).c", "f(a; b = 1, c)", "(; a.b)", "f(; a...)", "(a, b)", "(a,)", "(; a, b = 1)", "(a = 1, b = 2)",
    "x -> x + 1", "(x,) -> x", "(x, y::Int) -> x", "() -> 1", "function (x)\n return x\nend", "map(list) do x\n g(x)\nend", "f(a; b = 1) do\n 1\nend", "a = 1", "a::Int = 1", "a.b = 1", "a[1] = 2", "(a, b) = c", "f(x) = x + 1",
    "if a\n b\nend", "if a\n b\nelse\n c\nend", "if a\n b\nelseif c\n d\nelse\n e\nend", "if a\n b\nelse\nend", "while a\n break\nend", "for a in b\n continue\nend", "for (a, b) in c\n d()\nend",
    "try\n a()\ncatch b\n rethrow()\nfinally\n c()\nend", "return", "return a", "begin\n a\n\n b\nend", "@async f(x)", "Threads.@spawn f(x)", "Threads.@spawn :default f(x)", "Threads.@spawn begin\n a\n b\nend", "Threads.@spawn begin\n a\nend", "Threads.@spawn :default begin\n a\n b\nend", "Threads.@spawn (a; b)", "Threads.@spawn a ? b : c", "Threads.@spawn if a\n b\nend", "a = Threads.@spawn :interactive -b", "f((Threads.@spawn :samepool a), b)", "Threads.@spawn :default", "Threads.@spawn :default for a in b\n c\nend", "@atomic a.b", "@atomic a.b = c", "@atomic a.b += 1", "@atomic f(a).b.c -= d", "a = @atomic :acquire b.c", "@atomic :monotonic a.b += 1", "@atomic :release a.b = c", "a = @atomic(:monotonic, b.c) + 1", "a = @atomic :sequentially_consistent b.c", "a = @atomicswap b.c = d", "@atomicswap :acquire_release a.b = c", "@atomic a[g(b)].c *= 0x01", "@atomic a.b = @atomic(a.b) + 1", "@atomic (a.b = c)", "@atomic f(a).b", "mutable struct A{T}\n @atomic a::T\n @atomic b\n c\n @atomic d::Any\nend", "@spawn f(x)", "@spawn(:default, f(x))", "x = @atomic(a.b) + 1", "a || @atomic b.c = d", "@m a b", "@m(a, b)", "@m begin\n struct A end\nend", ":(a + \$b)", "quote\n \$a\n \$(f(b)...)\nend",
    "const LIMIT = 100", "const DEPTH = ScopedValue{Int}(0)", "const DEPTH = ScopedValue(f(x))", "const NAMES = list_names(1)", "const LIMIT::Int = 100", "const LIMIT::Union{Nothing,Int} = f(x)", "struct Point end", "primitive type Kind 16 end", "primitive type Kind{T} <: Item 8 end", "struct Point{T} <: Shape\n x::T\n y\nend", "mutable struct Point{T<:Any}\n x::Int\nend", "abstract type Shape{T} <: Any end", "function wrap end",
    "function wrap(x::T, y = 1; z::Int = 2)::Int where {T<:Shape,S}\n return x\nend", "function Base.length(x::A)\n return 1\nend", "function (x::A)(y)\n return y\nend", "@noinline function f(x)\n return x\nend",
    "macro m(a, b...)\n return :(\$a)\nend", "Vector{Int}(undef, 3)", "ccall((:f, LIBC), Int, (Int,), 1)",
    "(x; size) -> x", "(x; size::Int = 2) -> x", "(x, y = 1; size = 2, options...) -> x", "(; size = 2) -> size", "function (x; size = 2)\n return x\nend", "f(1)(2; b = 3, c...)", "point.draw(x; size = 2)", "x::typeof(f)", "function g(x::Vector{typeof(+)})\n return x\nend",
    "[f(x) for x in items]", "Int[x for x in items if x > 1]", "[a + b for (a, b) in items]", "[x + y + z for x in a for y in b if y > 1 for z in c]",
    "[x + y for x in a, y in b]", "Int[x for x in a, (y, _) in b if x > y]", "[x + z for x in a, y in b, w in c for z in x:y if z > w]", "[1 for _ in a, _ in 1:3]", "@m [f(x) for x in items if x > 1] b",
    ":([\$f(x) for x in \$items])", "[begin\n y = x\n y\nend for x in items if f(begin\n z = x\n z\nend)]", "@m(for x in items\n [y for y in x]\nend, 1)",
    "a ? b : c", "a ? b ? 1 : 2 : 3", "a ? (c = 1) : 2", "a ? c = 1 : 2", "a ? 1 : c = 2", "a ? (a; b) : (c = 2;)", "a ? (a; b) : c", "a ? b : (c; d)", "a ? begin\n 1\nend : begin\n f(a)\n 2\nend", "x += a ? 1 : 2", "const LIMIT = a ? 1 : 2",
    "(c = 1)", "(c = 1;)", "(c = a; b)", "(f(a);)", "(f(a); g(b); a && f(b))", "((a; b); (c; d))", "1 + (a.b = 1)", "f((a += 1))", "a && (c = 1; b)", "a = b = 1", "return x = 1", "while (x = f()) !== nothing\n g(x)\nend",
    "x = if a\n 1\nelseif b\n c = 2\n c\nelse\n 3\nend", "x = try\n f(a)\ncatch\n 0\nend", "f(begin\n c = 1\n c + 1\nend)", "if (a; b)\n c\nelseif (c; d)\n e\nend", "for x in (a; b)\n c\nend", "f(; a = (b; c))", "a[(b; c)]", "\"\$(a ? 1 : 2) \$((a; b)) \$(c = 1)\"",
    "x -> (z = x)", "x -> (x;)", "x -> x ? 1 : 2", "x -> (y = x; y)", "x -> x && (y = 1; y)", "h(x) = x ? 1 : 2", "h(x) = (y = x; y)", "h(x, y = x ? 1 : 2) = y", ":(a ? b : c)", "quote\n a ? \$b : c\nend", "@m a ? b : c", "@m (a; b)",
    "let\n a\nend", "let a = 1\n a\nend", "let a, b::Int, c = 1, d::Int = 2\n a\nend", "let (a, b) = c, f(x) = x\n f(a)\nend", "let a = 1; b; c end", "x = let a = 1\n a\nend", "f(let a = 1\n a\nend, 2)", "h(x) = let y = x\n y\nend",
    "x -> let y = x\n y\nend", "local a", "local a, b", "local a::Int", "local a::Int = 1", "local a, b = c", "local (a, b) = c", "local f(x) = x", "quote\n let a = \$b\n  local c = a\n end\nend", "@m let a = 1\n a\nend b",
    "sum(f(x) for x in items)", "(x for x in items if x > 1)", "g(a, (x for x in items); b = 1)", "f(a + b for (a, b) in items)", "(x + y + z for x in a for y in b if y > 1 for z in c)", "[a, x for x in items]",
    ":(sum(\$f(x) for x in \$items))", "@m (x for x in items) b", "f(begin\n y = x\n y\nend for x in items)",
    "[a; b]", "[a;]", "Int[a; b; c]", "[a...; b]", "[[a; b]; [a, b]]", "[a\n b]", "[f(a) do x\n x\nend; b]", ":([\$a; b])", "[a b]", "[a b; c d]", "[a b\n c d]", "Int[a b; c d]", "Vector{Int}[a b]", "[a; b c]", "[a b; c; d a b]",
    "[a... b 1]", "[a -1]", "[a - 1 b]", "[(a - 1) -b; (a, b) [a, b]]", "[f(a) do x\n x\nend b; b a]", "[[a b] [a; b]]", "[a.b c[1] :d \"e\" 'f' !a]", "[(a ? b : c) (x -> x); (a && b) (a:b)]", ":([\$a b; \$(f(b)) c])", "@m [a b; c d] a",
    "[a b][1, 2]", "f([a b]; c = [a b; b a])", "x = [a b; c d]",
    "for _ in a\n b\nend", "for _ = a, (x, _) in b\n c\nend", "try\n a()\ncatch _\n b()\nend", "(_, x) -> x", "map(a) do _\n 1\nend", "_ = f(x)", "a, _ = f(x)", "[1 for _ in a]", "sum(1 for _ in a)", "f(x, _, _::Int) = x", "function f(x, _, _...)\n return x\nend",
    "f.(a)", "f.(a, 1; size = 2)", "f.()", "a.f.(b)", "(x -> x + 1).(a)", "Box{Int}.(a)", "a .+ b", "a .+ b .+ c", "(a .+ b) .* c + d", ".-a", ".!(a .== b)", "a .<= b", "a .=== b", "a .÷ 2", "2f.(a) .^ 2", "f(g.(a))[1]",
    "x = f.(a) .+ 1", ":(\$f.(\$a) .+ 1)", "@m f.(a) (a .+ b)", "[a .+ 1; b]", "a .= f.(b)", "a[1:end] .= b .+ 1", "a .+= b", "a.b .*= f.(a) .+ 1", "a[f(1)] .-= 2", "f(a).b .-= 2 .* b", "f(a) .^= 2", "a[f(1), b] .+= f(c) .+ 1", "a .= b .= 1", ":(\$a .= f.(\$b))"]

make_random_code_text(random) = rand(random, [place -> make_macro_value(place, 3), place -> make_macro_statement(place, 3), place -> make_macro_definition(place, 3)])(MacroPlace(random, true, false, true))

"A text with up to five statements, with comments between some of them."
make_random_statements(random) = join(string(make_random_code_text(random), rand(random, ("\n", "\n\n", "; ", " ;\n", " # c1\n", "\n# c2\n", "\n#= c3\n c4 =#\n"))) for _ in 1:rand(random, 1:5))

const STATEMENT_TEXTS = ["x = @async for a in b\n f(a)\nend", "x = Threads.@spawn for a in b\n f(a)\nend", "function f(b)\n return Threads.@spawn :interactive for a in b\n  g(a)\n end\nend", "begin\n x = @async for a in b\n  f(a)\n end\n wait(x)\nend", "function f(b)\n return @async for a in b\n  g(a)\n end\nend",
    "a\nb", "a; b", "a; b\nc; d", ";a", "# c1\na # c2\n\n# c3\nb\n# c4", "f(x) = x\nf(1)", "const LIMIT = 1\nmacro m(a)\n return a\nend\nf(x) = @m x\nmacro n end", "a = 1\nb = () -> a\na = 2",
    "let a = 1\n b\nend\nc", "local a = 1; b", "(local a\n; b)", "(local a,\n b = c; a)", "(local a = 1 # b\n; a)", "(a; local b = c +\n 1; b)", "function f(x)\n local y = x\n let z = y\n  z\n end\nend",
    "a < f(x) < b\nmacro m(a)\n return 1 < g(a) < 2\nend\nc < h(x) < d", "begin\n a\nend\nbegin\n b\nend", "struct Point\n x::Int\nend; Point(1)", "f(x) =\n x\n\ng(y) = f(\n y)\n"]

"Texts with a written form that the tree of the parser does not have."
const WRITTEN_TEXTS = ["f(x) = x", "f(x)::Int = x", "function f(x) x end", "begin\n f(x) = x\n function g(y) y end\nend", "x -> x", "(x) -> x", "(x,) -> x", "((x, y)) -> x", "((x, y),) -> x",
    "(x::Int) -> x", "(x = 1) -> x", "(x = 1,) -> x", "(x; size) -> x", "(x; size::Int = 2) -> x", "(x, ; size) -> x", "(x = 1, ; size...) -> x", "(x, ; a, b) -> x", "(x; a...) -> x",
    "(x; a = 1, b) -> x", "(; a = 1) -> x", "function (x = 1; size = 2) x end", "map(v) do x\n x\nend", "f() do\n 1\nend", "f(a; b = 1) do (x, y), z\n 1\nend", "f(1)(2) do x::Int\n x\nend",
    "if a\n b\nelseif c\n d\nelseif e\nelse\n f\nend", "if a\n b\nelse\nend", "if a b else end", "if a\nend", "a + b + c", "a + (b + c)", "(a + b) + c", "a + #= c =# b #= d =# + c", "-a + b",
    "+(a, b) + c", "(+)(a, b) + c", "+(a...) + c", "2x * y * z", "a * 2x", "@inline(a + b + c)", "@inbounds (a + b) + c", "@inbounds(a + b) + c", "@inline(f(a)) + b + c", "x += 1", "x[f(1)] -= 2", "x[end] *= 2",
    "f(x).size ÷= 2", "a < b < c", "a ≤ f(x) != c ≠ d", "a <= b", "a ≥ b", "<=(a, b)", "a isa B == c", "for i in a, j = b\n break\nend", "for (a, b) in c, d in e\n f\nend",
    "let; a; end", "let a = 1,\n b = 2\n a\nend", "let f(x) = x, g(y)::Int = y\n f\nend", "let function f(x) x end\n f\nend", "f(:(let \$x; a end))", "f(:(let \$x, a = 1; a end))", "x = let a = 1; a end", "local a, b::Int", "local f(x) = x",
    "for i = 1:3\n for j in 1:2\n  c\n end\nend", "a; b\nc", ";a", "a;;b;", "a; # c\n;\nb", "(a\n); b", "", "# c", "f(; size)", "f(; size, b = 1)", "f(a, b = 1; c = 2)", "(size = 1,)",
    "(; size = 1)", "(; size, a.b)", "(; a..., b = 1)", ":(1)", ":( (1 ) )", ":(1 #= a =#)", ":(#= a =# ( # b \n 1) # c\n)", "a = # b\n 1", ":(#= a =# b, 1)", ":((1), 2)", "1:(2)", "1:(:(2)):3",
    ":(0x1f)", "0x1f", "0xffff", "0xffffffff", "0xffffffffffffffff", "0b101", "0o17", "\"\$(\"a\")b\$c\"", ":(\"a\$b\")", "`ls \$(name) \$a`", "`a\\`b  c`", "r\"a+\"", "r\"a\\\"b\\\\\\\\\"im", "f(r\"\\\\d\".pattern, s\"\\\\1 \\\\g<b>\")", "a -> r\"\"", "\"a\"\nf(x) = 1",
    "\"\"\"\n a\n\"\"\"\n@inline function f(x) x end", "\"a\"\nconst A = 1", "\"a\"\n\nf(x) = 1", "\"a\"; f(x)", "\"a\"\nfunction f end",
    "\"a\"\nstruct A{T<:Any,S} <: B\n \"b\"\n x::Int\n\n \"c\"\n A(x) = new(x)\nend",
    "struct A\n x::Int\n global b, c\n b(x) = new(x)\n global d(x) = new(x)\n global function e(x)\n  return new(x)\n end\n global function f end\n \"g\"\n global h(x) = new(x)\n global @noinline i(x) = new(x)\n global Base.@propagate_inbounds j(x) = new(x)\n global k\n @inline k(x) = new(x)\nend", "\"a\"\nmacro m(a) return a end", "@inline f(x) = 1", "Base.@propagate_inbounds f(x) = 1", "@noinline f(x) = 1",
    "@inbounds a[1]", "f(@nospecialize(x), @nospecialize(y::Int)) = 1", "f(@nospecialize x) = 1", "@inbounds @simd ivdep for i in 1:2\n a\nend", "@inbounds return a[1]", "f(x::T) where {T<:Any} = 1",
    "f(x::T) where T where {S<:A, R} = 1", "function Base.:(÷)(a::A, b) end", "function Base.div(a::A, b) end", "Base.:%(a::A, b) = 1", "@async begin\n a\nend", "@async f(x)", "@async(f(x))",
    "function f(x)\n requires(x > 0, 1)\n provides(r -> r > x, 2)\nend", "function f(x)\n requires(x > 0)\n provides((r,) -> r > x)\nend", "precompile(f, (Int,))", "precompile(f, ())",
    "precompile(A{Int}, (Vector{A{Int}}, Int))\nf(x) = x", "maintains(A, a -> a.x > 0)", "maintains(A{Int}, (a) -> a.x > 0 && a.y)", "maintains(A, (a,) -> a.x > 0); b",
    "maintains( A #= b =#, # c\n ((a)) -> a.x > 0)", "keeps(f, Algorithm)", "keeps(f, !outside_effect, Algorithm)", "const Algorithm = restrictions(!outside_effect, exact_types)",
    "function f(x)\n declares(ends)\n keeps(Algorithm)\n x\nend", "function f(x)\n declares(!writes, throws(A, B), ends(measure = x))\n declares(outside_effect)\n keeps(Algorithm, !writes)\n x\nend",
    "vcat(a, b)", "typed_vcat(Int, a, b)", "[a; b;\n c]", "Vector{Int}[a; b]", "[a...; b]", "[a b;\n c d]", "[a b\n\n c d\n]", "Int[\n a b\n c d]", "[a + b c * d; e < f g => h]", "[a b] # c\n", "f.(a, size = 2)", "in.(a, Ref(b))", "isa.(a, Int) .+ 1", "(+).(a, b)", "a .≤ b", "a .+ b .+ c + d + e", "@inbounds f.(a)", "@inline(a .+ b)", "f.(a) # b\n", "a .+ (b + c + d)"]

"Texts with comments, and with statements that are not in the language."
const COMMENT_TEXTS = ["# a", "a # b", "# a\nb # c\n# d", "function f(x) # a\n  # b\n  x # c\n  # d\nend # e", "function f(x)\n# a\nend", "function f(x) # a\nend", "if a # b\n c # d\n # e\nelseif d # f\n # g\nelse # h\n i\n # j\nend",
    "struct A # a\n # b\n x::Int # c\n # d\n \"e\"\n y # f\n # g\nend", "struct A # a\nend", "struct A # a\n # b\nend # c", "struct A\n x::Int\n # a\n global b # c\n # d\n b(x) = new(x) # e\n # f\n global c(x) = new(x) # g\nend", "f(a, # b\n  c) # d", "f(x) = # a\n  x # b", "x -> begin # a\n x\n # b\nend", "map(v) do x # a\n # b\n x\nend",
    "a; b # c", "a; # b\nc", "a #= b =#; c", "a; #= b =# c", "#= a =# b", "#= a\n   b\n     c =#\nd", "  #= a\n   b\n c =#\nd", "a #= b\n   c =# # d", "a #= b =# # c\n#= d =# # e\nf", "\"a\"\n# b\nf(x) = 1", "try # a\n b\ncatch c # d\n e\nfinally # f\n g # h\nend",
    "for i in a, # b\n j in c # d\n e\nend", "while a # b\n # c\n d\nend", "begin # a\n (b # c\n ) # d\n (# e\n f)\nend", "f(begin # a\n b # c\n end, # d\n e)", "x = [a, # b\n c, # d\n]", "a +\n # b\n c", "quote # a\n b # c\nend", ":(a # b\n)",
    "a\r\n# b\r\nc # d\r\n", "using A # b\nc", "using A, # b\n B # c\nd # e\nf ? g : h # i", "# a\nusing A\n# b\n\nx = 1", "\"a\"\nusing B\nc", "a = \nend\nb", "a)\nb", "function f(\nb", "a; using B; c # d", "x ∈ y\nz", "module A\n # b\n x = 1\nend\nc",
    "[x for x in y if z # a\n]\nf(x for x in y)\nb", "x = :end\nx ? :if : :for\nb", "import Base: +\nb", "x = y ?\n z :\n w\nb", "f(x) =\n\n x ? 1 : 2\nb", "(<:)(A; B)", "\"abc", "#= a", "a b # c\nd", "end", "a end", "; # a\n;", "@m begin # a\n b # c\nend # d", "@async begin # a\n b\nend",
    "let a = 1 # b\n c # d\n # e\nend # f", "let # a\n b\nend", "let a = 1, # b\n c = 2 # d\n e\nend", "local a = 1 # b\nc", "local a, # b\n c = 2 # d", "x = begin # a\nend", "x = begin\n # a\nend # b", "# a\nquote\nend # b", "f(quote # a\n end) # b", "\"a\" # b", "\"a\"\n\n# b", "a; f(b, # c\n d) #= e =#; g #= h =#", "(a # b\n); c", "(# a\n b)", "((# a\n b) # c\n) # d", "begin\n a\n (# b\n c)\nend", "f(x) = (x # a\n)", "#= a =# b; c", ";#= a =#;", "a;\n# b\n;", "struct A\n \"a\" # b\n # c\n x::Int\n \"d\"\n y:: # e\n  Int\nend",
    ";#= a =#b = (c # d\n)", "@m struct A\n \"a\"\n x:: # b\n  Int\n \"c \$d\" # e\n y\nend",
    "f() do # a\nend", "if a\n b\nelseif c\n d #= e =# elseif f\n g\nelse\n h\n #= i =# end", "if a\n b\nelseif c\n d\n #= e =# end", "begin\n @inline(f(a)) # b\nend", "begin\n @inline(f(a) # b\n )\n c\nend",
    "@async f(a, # b\n c)", "x = @async f(a, # b\n c) # d", "@async for x in # a\n b\nend", "@async (f(a) # b\n )", "begin\n @async f(a) # b\nend", "begin\n @async f( # a\n )\n # b\nend",
    "f(@async(g(a, # b\n c)), # d\n e)", "@async while a # b\n c # d\nend", "a && return f(b, # c\n d)", "a || return f(b, # c\n d) # e", "a && f(b, # c\n d)", "a || (b = f(c, # d\n e))", "@sync f(a, # b\n c)",
    "@inline f(a) = g(a, # b\n c)", "@m f(a, # b\n c)", "@m(f(a, # b\n c), d)", "x -> f(a, # b\n c)", "function f(x)\n a || return g(b, # c\n  d) # e\n h\nend", "f(x) = g(b, # c\n d) # e", "map(x -> g(b, # c\n x), y)",
    "try\n a || throw(f(b, # c\n d))\ncatch\nend", "global a = f(b, # c\n d)", "const a = f(b, # c\n d) # e", "return f(a, # b\n c)", "begin\n local a::Int = f(b, # c\n d)\nend", "@assert f(a, # b\n c)", "lock(a) do\n f(b, # c\n d)\nend"]
