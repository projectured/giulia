# The printer writes a definition as a text. The reader makes the same tree and the same notes of this text, and the printer then
# writes the same bytes.

load_helpers("LanguageComparison", "LanguageText")

const WRITTEN_TEXT = """
    #= The motion
       of one body. =#

    #Its place.

    # Its two parts.
    mutable   struct State   # one body
       position::Int;speed::Int # in one step
       # more to come
    end # State
    const LIMIT=1_000 #= the last
     place =#
    const START = 007

    const NAMES = "a\\t\\rb\\\$
    c" # a comment
    # Back to the start.
    function wrap( position :: Int )::Int # the next place
      # First the small ones.

      #   Then the others.
      if position<LIMIT#a
         size = get_state(position).position # the first
         #=b=#
         return size\t# unchanged
         # nothing else
      elseif (position == LIMIT) # b
         #
      else # the rest
         if position > 2
            position = position*(2+ # two
               START); position = -1
         end # inner
      end
      if position > 5
         position = 5
      else
         # why not
         if (position > 4) && true; position = 3 # three
         end
      end

      if position > 6
      else
         # nothing to do
      end
      for index in (1:(position + 1)) # each one
         # up to the first
         break # out
      end
      # The last loop.
      while ((position < 5) == true) || (IS_ON || false) || (IS_OFF && true) # not long
         position = position+1
         # one more
      end
      return (position+(1 - 2))-(2-3) & 1
    end
    """
const PRINTED_TEXT = """
    # The motion
    # of one body.

    # Its place.
    #
    # Its two parts.
    mutable struct State                         # one body
        position::Int
        speed::Int                               # in one step
        # more to come
        # State
    end

    const LIMIT = 1_000                          # the last place
    const START = 007
    const NAMES = "a\\t\\rb\\\$\\nc"                  # a comment

    # Back to the start.
    function wrap(position::Int)::Int            # the next place
        # First the small ones.
        #
        #   Then the others.
        if position < LIMIT                      # a
            size = get_state(position).position  # the first
            # b
            return size                          # unchanged
            # nothing else
        elseif position == LIMIT                 # b
        else                                     # the rest
            if position > 2
                # two
                position = position * (2 + START)
                position = -1
                # inner
            end
        end
        if position > 5
            position = 5
        else
            # why not
            if position > 4 && true
                position = 3                     # three
            end
        end
        if position > 6
        else
            # nothing to do
        end
        for index in 1:(position + 1)            # each one
            # up to the first
            break                                # out
        end
        # The last loop.
        while (position < 5) == true || (IS_ON || false) || IS_OFF && true # not long
            position = position + 1
            # one more
        end
        return position + (1 - 2) - ((2 - 3) & 1)
    end
    """

# One definition for each way to break a line.
const LONG_TEXT = """
    function f(first_argument::Vector{Int}, second_argument::Vector{Int}, third_argument::Vector{Vector{String}})::Vector{Int}
        if first_argument[1] == 1 && second_argument[1] == 2 || first_argument[1] == 3 || second_argument[1] == 4 || length(third_argument) == 5
            return f(first_argument, [1, 2, 3], [["one", "two", "three"], ["four", "five"], [third_argument[1][length(first_argument)]]])
        end
        first_argument[second_argument[length(second_argument) - 1] * 1000 + 7] = second_argument[length(second_argument) - 1] + length(third_argument)
        value = ccall((:a_name_of_a_function, LIBRARY), Int, (Int, Ptr{UInt8}, Int), first_argument[1], third_argument[1][1], second_argument[length(second_argument)])
        return make_numbers("The first line of a long text is here.\\nThe second line of this long text is here.\\nAnd the last one.")
    end
    """
const BROKEN_TEXT = """
    function f(first_argument::Vector{Int}, second_argument::Vector{Int},
               third_argument::Vector{Vector{String}})::Vector{Int}
        if first_argument[1] == 1 && second_argument[1] == 2 || first_argument[1] == 3 ||
           second_argument[1] == 4 || length(third_argument) == 5
            return f(first_argument, [1, 2, 3],
                     [["one", "two", "three"], ["four", "five"],
                      [third_argument[1][length(first_argument)]]])
        end
        first_argument[second_argument[length(second_argument) - 1] * 1000 + 7] =
                second_argument[length(second_argument) - 1] + length(third_argument)
        value = ccall((:a_name_of_a_function, LIBRARY), Int, (Int, Ptr{UInt8}, Int), first_argument[1],
                      third_argument[1][1], second_argument[length(second_argument)])
        return make_numbers("The first line of a long text is here.
    The second line of this long text is here.
    And the last one.")
    end
    """

const WRITTEN_CLOSURES = """
    function f(a, b)
        # above
        x = map(function (y) # first head
              # in the first
              return y end, #= between =# a, function (z) # second head
              # in the second
              return z end) # behind
        g(x) = x # short
        h(x) = begin f(x) # head of h
            return x end # last of h
        map(a) do y; return y; end # one value
        long_name_of_a_function(a, b, function (first_argument::Vector{Int}, second_argument::Vector{Int}, third::Int) f(a) end)
        a[1].size > 100 && long_name_of_a_function(a, b, "a long text that needs much room") do first, second; f(a) end
        return nothing
    end
    """
const PRINTED_CLOSURES = """
    function f(a, b)
        # above
        # between
        x = map(a, function (z)                  # second head
            # in the second
            return z
        end) do y                                # first head
            # in the first
            return y
        end                                      # behind
        g(x) = x                                 # short
        function h(x)
            f(x)                                 # head of h
            return x                             # last of h
        end
        map(y -> y, a)                           # one value
        long_name_of_a_function(a, b, function (first_argument::Vector{Int},
                                                second_argument::Vector{Int}, third::Int)
            f(a)
        end)
        a[1].size > 100 && long_name_of_a_function(a, b, "a long text that needs much room") do first,
                second
            f(a)
        end
        return nothing
    end
    """

# A `@@@` stands for three quotes, because these texts stand in three quotes.
const WRITTEN_FORMS = replace(raw"""
    const HELP = @@@
          Use it so:

              open FILE
          @@@
    const ESCAPE = "\x1b[0m\u00e9" # reset
    const LETTER = '\x41'
    function f(a::Vector{Int})
      for i in 10:-1:1 g(a[ end ], a[end-i]) end
      for i in (1):(2+3):length( a )
        g(Int[ 1,2 ], Vector{Int}( undef,i+1 )) end
      write_text(@@@one "line" here@@@, @@@
      first
        second
      @@@, 1)
      a[1] == 1 && return @@@
         a

         b@@@
      return "plain\ttab"
    end
    """, "@@@" => "\"\"\"")
const PRINTED_FORMS = replace(raw"""
    const HELP = @@@
        Use it so:

            open FILE
        @@@
    const ESCAPE = "\x1b[0m\u00e9"               # reset
    const LETTER = '\x41'

    function f(a::Vector{Int})
        for i in 10:-1:1
            g(a[end], a[end - i])
        end
        for i in 1:(2 + 3):length(a)
            g(Int[1, 2], Vector{Int}(undef, i + 1))
        end
        write_text(@@@one "line" here@@@, @@@
            first
              second
            @@@, 1)
        a[1] == 1 && return @@@
            a

            b@@@
        return "plain\ttab"
    end
    """, "@@@" => "\"\"\"")

# The printer gives these back as they are, or in the form after the `=>`.
const EXPRESSIONS = ["f(+, a)", "f((-), (*))" => "f(-, *)", "(+)" => "+", "(+).a", "(+)[1]", "(+) === f", "a == (==)", "!(+)", "-(!)", "[+, -]", "[(-)]" => "[-]", "(+, 1)", "x -> +",
    "f(a; b = >>>)", "(+)::Function", "(+)(a, b)" => "a + b", "(-)(a)" => "-a", "(!)(a)" => "!a", "f(<)(a)", "f(a; b = 1)", "f(a, b = 1)" => "f(a; b = 1)", "f(a; b)", "f(a; b = b)" => "f(a; b)", "f(; b = 1, c = d)",
    "(a + b) * c", "a + b * c", "a - (b - c)", "a - b - c", "a + b - c", "(a || b) || c", "a || b || c", "a || (b || c)" => "a || b || c", "a || (b || c) || d", "a || ((b || c) || d)" => "a || (b || c) || d",
    "a && b || c && d", "a && (b || c)", "(a == b) == c", "a == (b == c)", "a + 1 == b * 2", "a == b && !c", "!(a && b)", "!(a == b)", "!a.b", "(!a).b", "!!a", "!f(a)", "(a + b).c",
    "(a + b)[c]", "f(a).b[c].d", "A(1).b", "(-1).a", "(5).a", "(true).a", "(\"a\").b", "-1 + -2", "a - -1", "(a & 1) == 0", "a & b & c", "a & (b & c)", "(a | b) & c", "a | (b & c)", "(a << 1) + b",
    "(!a) ^ 2", "!a ^ 2" => "!(a ^ 2)", "(!!a) ^ 2", "a ^ (!b) ^ c", "a ^ !b", "-(!a) ^ 2" => "-((!a) ^ 2)", "(-a) ^ 2", "(!a) * b" => "!a * b",
    "[a, b -c]" => "[a, b - c]", "[a, b\n -c, -a]" => "[a, b - c, -a]", "a << (b + 1)", "(a >>> 1) * 2", "xor(a, b) & 1", "[a, b][1]", "Int[][1]", "a[b[1] + 1]", "ccall((:f, L), Int, ()).a", "ccall((:f, L), Int, (Int,), a)", "ccall((:f, L), Int, (Int, Ptr{UInt8}), a, b)",
    "==(a)", "f(==(a), b)", "==(a)(b)", "!=(a).b", "<(a)[b]", "<=(a)::Function", "!(==(a))", "!(>(a)(b))", "!(>=(a).b)", "!(!(==(a)))" => "!!(==(a))", "-(==(a))", "-(==(a)(b))", "==(a) == b", "a == ==(b)", "a == (==(b))" => "a == ==(b)", "a & ==(b)", "a:(==(b))", "(<(a)):b", "a:(<(b)(1)):c",
    "==(==)", "==(-a)", "==(a + b)", "==((a, b))", "[==(a), <(b)]", "(==(a), 1)", "x -> ==(x)", "==(x -> x)", "==(a) || b", "\"\$(==(a))\"",
    "a.b.c", "((a))" => "a", "(a * b) + c" => "a * b + c", "+(a, b, c)" => "a + b + c", "Vector{ Int }[]" => "Vector{Int}[]",
    "x -> x", "(x)->x" => "x -> x", "(x::Int) -> x", "x::Int -> x" => "(x::Int) -> x", "() -> 1", "(::Int, y) -> y", "x -> y -> x + y", "f(x -> x, 1)", "[x -> x, y -> y]", "(x -> x)(1)", "(x -> x).a", "a + (x -> x)", "!(x -> x)", "-(x -> x)", "f(1; a = x -> x)",
    "function (x) return x end" => "x -> x", "x -> begin return x end" => "x -> x", "f(() -> push!(a, 1))", "f(() -> a.b = 1)" => "f(() -> (a.b = 1))", "f(x -> x || error(\"a\"), 1)", "f(x -> x && (a.b = 1), 1)",
    "a[end]", "a[end - 1]", "a[f(b[end], end)]", "a[f(\"\$(end)\")]", "a[end][end]", "Int[1, 2]", "Vector{Int}[a, b]", "Vector{Int}(undef, a + 1)", "\"\\x41\"", "\"\\u00E9\"", "\"\\x41\$a\\u00E9\$(a)\"" => "\"\\x41\$(a)\\u00E9\$a\"", "\"\$a\\x41\"" => "\"\$(a)\\x41\"", "'\\u00e9'", "\"\"\"a \"b\" c\"\"\"",
    # The new line after the last quotes is no part of the text.
    "f(\"\"\"a\"\"\"\n, b)" => "f(\"\"\"a\"\"\", b)", "f(\"\\x41\"\n, '\\x41'\n)" => "f(\"\\x41\", '\\x41')",
    "a.b(1)", "f(1)(2)", "a[1](2)", "(a + b)(1)", "f(a)::Int", "a::Int", "(a::Int)::Int", "(-1)::Int", "-1::Int" => "(-1)::Int", "-a::Int", "!f(a)::Bool", "(a + b)::Int", "(a::Int).b", "a::Int ^ 2", "f(a)::Vector{Int} == b", "(x -> x)::Function",
    # A name in a text has parentheses when the next byte can belong to a name, and each other value always has them. A value stays in its line.
    "\"\$a\"", "\"\$(a)\"" => "\"\$a\"", "\"\$(a)b\"", "\"\$(a)_\$(a)1\$(a)!\$(a)é\"", "\"\$(a) \$(a).b\$(a)[1]\$(a)(1)\"" => "\"\$a \$a.b\$a[1]\$a(1)\"", "\"\$a!=1\"" => "\"\$(a)!=1\"",
    "\"\$(a.b)\$(a[1])\$( a+1 )\"" => "\"\$(a.b)\$(a[1])\$(a + 1)\"", "\"\$(\"a\")\"", "\"\$(\"\$(\"\$a\")\")\"", "\"\\\$\$a\\n\\\"\"", "\"\$(-1)\$(1_000)\$(1.50)\$(:a)\$('b')\$(true)\$nothing\"",
    "\"\$(f(a,\n b))\n\"" => "\"\$(f(a, b))\\n\"", "string(a,b)" => "string(a, b)", "(\"\$a\").b", "\"\$(x->x)\"" => "\"\$(x -> x)\"",
    # A call without a value stays a statement, so its closure is no `x -> f(x)`.
    "f(x -> begin f(x) end, 1)" => "f(1) do x\n        f(x)\n    end", "f(1, function (x) f(x) end)" => "f(1, function (x)\n        f(x)\n    end)"]

# Functions whose line with the name `N` has a place for a new line. An `é` is one letter of two bytes.
const LINES = ["function f(first::Int, second::N)" => "    return 1"; "function f(first::Int, second::Int)::N" => "    return 1";
    "function f()" .=> "    " .* ["return f(1, N)", "return f(N, \"é\")", "return f(1, 2).N", "return f(1, 2)[N]", "return f(1, 2)[N[]]", "return f(1, 2)[\"\$N\"]", "return f(1, 2)[\"\$(1 + N)\", 1]", "return f(1, 2)[a.N]", "return f(1, 2)[-N]", "return f(1, 2)[N::Int]", "return f(1, 2)[N, 1]", "return f(1, 2)(N)", "return f(1, 2)(a.N, 1)", "return N[f(1, 2)]", "return [1, N]", "return Vector{Int}(undef, N)", "return Vector{Int}(undef, 1).N", "return 1 + N", "return N + 1",
        "return N == 1 || true || false", "return !(1 == N)", "return f((1 + N) * 2)", "x = 1 + N", "N = 1 + 2", "f(N, 1)", "ccall((:f, N), Int, (Int,), 1)",
        "ccall((:f, LIBRARY), Int, (Int, N), 1, 2)", "ccall((:f, LIBRARY), N, ())", "return f(ccall((:f, LIBRARY), Int, (Int,), N))", "if N == 1", "while N == 1", "return f(1, x -> N)", "return f(1, x -> 1 + N)", "return f(1, (x::Int, y::N) -> 1)", "return f(1, x -> x || error(N))", "g(x::Int, y::N) = 1", "g(x) = f(1, N)", "return a.b(1, N)", "return N.b(1, 2)", "return f(1, 2)::N", "return f(1, N)::Int",
        "for x in f(N, 1)", "for x in 1:f(1, N)",
        # What stands directly after a bracket has no place before it, and a type after a value has none.
        "return f(1, 2)[g(N)]", "return f(1, 2)[g(h(N))]::Int", "return f(1, 2)[g(N), 1]", "return f(1, 2)(g(N))::Int", "return f(1, 2)[Int[N]]", "return f(1, 2)[(N, 1)]", "return f(1, 2)[g(\"\$(h(1, N))\")]",
        "for x in f(1, 2):g(N)::Int", "for x in 1:(1 * 2):g(h(N))::Int", "for x in f(1, 2):g(1)[N]", "for x in f(1, 2):g(1).N:h(3, 4)",
        # A `)` follows the last value of a guard in parentheses.
        "a && (b || N)", "a && (b || f(1, N))", "a && (b || c || return N)", "a && (b = f(1, N))", "return f(1, x -> x && (x || N))"]]

"The functions of `LINES` in which the line with the name `N` has some length, and which are broken too early or too late."
function find_wrong_limits(length)
    return filter(LINES) do (head, line)
        is_head = occursin('N', head)
        fill_name(text) = replace(text, r"\bN\b" => "n"^(length - textwidth(text) + 1))
        head, line = is_head ? (fill_name(head), line) : (head, fill_name(line))
        is_block = occursin(r"^    (if|while|for)", line)
        text = "$head\n$line\n$(is_block ? "        f()\n    end\n" : "")end\n"
        printed = print_text(text)
        return length <= Compiler.LINE_LIMIT ? printed != text : printed == text || !isempty(find_wrong_lines(printed))
    end
end

@testset "the printer" begin
    @test print_text(WRITTEN_TEXT) == PRINTED_TEXT
    print_value(text) = chopsuffix(chopprefix(print_text("function f()\n    return $text\nend\n"), "function f()\n    return "), "\nend\n")
    @test [text => print_value(text) for (text, printed) in (entry isa Pair ? entry : entry => entry for entry in EXPRESSIONS) if print_value(text) != printed] == []
    reading = read_text(WRITTEN_TEXT)
    @test "# The motion\n# of one body.\n\n" * join([Compiler.print_definition(reading.names, definition.tree, definition.notes) for definition in reading.definitions], '\n') ==
          replace(PRINTED_TEXT, "\nconst START" => "\n\nconst START", "\nconst NAMES" => "\n\nconst NAMES")
    @test [length => find_wrong_limits(length) for length in 99:103 if !isempty(find_wrong_limits(length))] == []
    @test print_text(LONG_TEXT) == BROKEN_TEXT
    @test print_text("function f(a::Int)\n if a == 1 # one\n else return 2 # two\n end # three\n return 0\nend") ==
          "function f(a::Int)\n    if a == 1                                # one\n    else\n        return 2                             # two\n        # three\n    end\n    return 0\nend\n"
    @test print_text("# only\nconst A = 1\n# two\nconst B = 2") == "# only\nconst A = 1\n\n# two\nconst B = 2\n"
    # A comment stands behind the last statement before it in its line. One that starts in the last line of another comment belongs to the same statement.
    @test print_text("function f(a)\n a = 1 #= one =# #= and\n more =# ; a = 2; a = 3 # three\n # four\n a = 4 #= 4 =#; return a #= last =# end") ==
          "function f(a)\n    a = 1                                    # one and more\n    a = 2\n    a = 3                                    # three\n    # four\n    a = 4                                    # 4\n    return a                                 # last\nend\n"
    @test print_text("function g(a::Int, b = 2;c::Int=3, d)\n return a\nend") == "function g(a::Int, b = 2; c::Int = 3, d)\n    return a\nend\n"
    # The names of C mean the types of the language, and `Cvoid` behind an address is `Nothing`, so the printed text has these types.
    @test print_text("function f(x::Cint, y::Ptr{Cvoid})\n return Cdouble(x) + g(Ptr{Csize_t}(y), Clong[], typeof(x) === Cint)\nend") ==
          "function f(x::Int32, y::Ptr{Nothing})\n    return Float64(x) + g(Ptr{UInt64}(y), Int[], typeof(x) === Int32)\nend\n"
    # `@noinline` stands in the line of its `function`.
    marked = "# why no caller copies it\n@noinline function f(a::Int)::Int\n    return a\nend\n"
    @test print_text(marked) == marked
    @test print_text("@noinline function f(a::T) where T # one\n return a end") == "@noinline function f(a::T) where {T}         # one\n    return a\nend\n"
    @test print_text("@noinline   function f(a::Int) # one\n return a end") == "@noinline function f(a::Int)                 # one\n    return a\nend\n"
    # A condition is a statement at the start of the body, with its comments.
    conditions = "function f(a::Int)::Int\n    # what the caller gives\n    requires(a > 0)\n    provides(r -> r > a)\n    return a + 1\nend\n"
    @test print_text(conditions) == conditions
    @test print_text("function f(a::Int) requires(a>0); provides( r->r>a ) ; return a+1 end") ==
          "function f(a::Int)\n    requires(a > 0)\n    provides(r -> r > a)\n    return a + 1\nend\n"
    # A level that is not the default is a second argument, and the printer writes no default.
    @test print_text("function f(a::Int) requires(a>0,2); requires(a>1,1); provides(r->r>a,1); provides(a>0,2); return a+1 end") ==
          "function f(a::Int)\n    requires(a > 0, 2)\n    requires(a > 1)\n    provides(r -> r > a, 1)\n    provides(a > 0)\n    return a + 1\nend\n"
    # A `declares` is a statement after the conditions, with its comments. A value without a name stands before each value with a name.
    declarations = "function f(a::Int)::Int\n    requires(a > 0)\n    # why it ends\n    declares(terminates, decreases = a + 1, bound = 2)\n    declares(pure)\n    return a + 1\nend\n"
    @test print_text(declarations) == declarations
    @test print_text("function f(a::Int) declares( terminates,decreases=a+1 ) ; declares(pure); return a+1 end") ==
          "function f(a::Int)\n    declares(terminates, decreases = a + 1)\n    declares(pure)\n    return a + 1\nend\n"
    written = "function f(counter::Counter, a::Int)\n    declares(writes, counter, Counter.total)\n    declares(terminates, a + 1, decreases = a)\n    return a\nend\n"
    @test print_text(written) == written
    @test print_text("function f(c::Counter) declares( writes,c ,Counter.total ) ; return 1 end") ==
          "function f(c::Counter)\n    declares(writes, c, Counter.total)\n    return 1\nend\n"
    # A `keeps` is a statement after the declarations, with its comments, and a set of restrictions is the value of a constant.
    kept = "# the smaller language\nconst Algorithm = restrictions(no_outside_effect, ends) # of a sort\nconst Query = restrictions(Algorithm, reads_only)\n\n" *
           "function f(a::Int)\n    declares(pure)\n    # why\n    keeps(Query, ends)                       # both\n    return a\nend\n"
    @test print_text(kept) == kept
    line = "# The size of a shape.\nkeeps(area, Algorithm, ends)                 # both\n\nfunction area(a::Int)\n    return a\nend\n"
    @test print_text(line) == line && print_text("keeps( area,A,\n ends ) # both") == "keeps(area, A, ends)                         # both\n"
    @test print_text("const A=restrictions( ends,reads_only ); function f(a::Int) keeps( A,ends ) ; return a end") ==
          "const A = restrictions(ends, reads_only)\n\nfunction f(a::Int)\n    keeps(A, ends)\n    return a\nend\n"
    long = join(("SetOfRestrictions$index" for index in 1:9), ", ")
    @test all(line -> length(line) <= 160, split(print_text("const A = restrictions($long)\nfunction f()\n keeps($long)\n return 1\nend"), '\n'))

    # The condition of a struct is a definition of its own, with its comments.
    @test print_text(MAINTAINED_PROGRAM) == MAINTAINED_PROGRAM
    @test print_text("maintains( List,(list,)->list.count<=length( list.items ) );struct List;count::Int;end") ==
          "maintains(List, list -> list.count <= length(list.items))\n\nstruct List\n    count::Int\nend\n"
    long = join(("list.count > $index" for index in 1:7), " && ")
    @test print_text("maintains(List, list -> $long)") == "maintains(List, list -> $(replace(long, "&& list.count > 5 " => "&&\n                        list.count > 5 ")))\n"

    # A text keeps its form, and the lines of a long one get the spaces of their place. A letter that can not stand in quotes gets its number.
    @test print_text(WRITTEN_FORMS) == PRINTED_FORMS
    @test print_text(PRINTED_FORMS) == PRINTED_FORMS

    @test print_text(CLOSURE_PROGRAM) == CLOSURE_PROGRAM
    @test print_text(TUPLE_PROGRAM) == TUPLE_PROGRAM
    @test print_text(TASK_PROGRAM) == TASK_PROGRAM
    @test print_text(NAMED_TUPLE_PROGRAM) == NAMED_TUPLE_PROGRAM
    # A part whose value is the variable with its name makes the form with a `;`, and a part without a type has the type `Any`.
    @test print_text("function f(a, b)\n(;a=1, b=2); (;a); (a=a,); (a=a, b=1); (;a=1,); (a=b, b=b); (;); return (a=1, ).x\nend") ==
          "function f(a, b)\n    (a = 1, b = 2)\n    (; a)\n    (; a)\n    (; a, b = 1)\n    (a = 1,)\n    (; a = b, b)\n    (;)\n    return (a = 1,).x\nend\n"
    @test print_text("function f(x::@NamedTuple{a ::Int , b::Any, c, })\nreturn @NamedTuple{ }[]\nend") ==
          "function f(x::@NamedTuple{a::Int,b,c})\n    return @NamedTuple{}[]\nend\n"
    # Two values or more stand without parentheses beside a tuple of places, and with them in each other place and where the line is too short.
    @test print_text("function f(p)\n(a, b) = (1, 2); (a,) = p; c = 1, 2; return a, b\nend") ==
          "function f(p)\n    a, b = 1, 2\n    (a,) = p\n    c = (1, 2)\n    return (a, b)\nend\n"
    # The comments in the block of a closure stay there. The closure that a call gets first goes behind its other values.
    @test print_text(WRITTEN_CLOSURES) == PRINTED_CLOSURES

    # Type parameters stand behind the result type, and in the braces behind the name of a type.
    generic = "function find(x::T, ::Type{S}; y::Val{:a})::Union{Nothing,T} where {T, S<:Vector{<:T}} # why\n    return new{T,S}(x, Box{S}[], Val{-1}())\nend\n"
    @test print_text(generic) == generic
    @test print_text("function Base.:(==)(x::Box{ T },y::Box{S}) where T where S<:Item\n return x.value==y.value;end") ==
          "function Base.:(==)(x::Box{T}, y::Box{S}) where {S<:Item, T}\n    return x.value == y.value\nend\n"
    @test print_text("function(limit::AtLeast)( value::Int,more::Int=2;k::Int )::Bool\n return value>=limit.bound;end; @noinline function (::Box{ Int })( )\n return 1;end") ==
          "function (limit::AtLeast)(value::Int, more::Int = 2; k::Int)::Bool\n    return value >= limit.bound\nend\n\n@noinline function (::Box{Int})()\n    return 1\nend\n"
    @test print_text("mutable struct Pair{K,V <: Item}<:Base{K , V}; first::K ; end; abstract type Base{K,V<:Any}end;const Cell=Box{ Any }") ==
          "mutable struct Pair{K, V<:Item} <: Base{K,V}\n    first::K\nend\n\nabstract type Base{K, V} end\n\nconst Cell = Box{Any}\n"
    # A long signature with type parameters has a place for a new line, and no line is too long.
    for count in 1:12, size in 1:12
        arguments = join(["argument_$index::Vector{Type$index}" for index in 1:count], ", ")
        parameters = join(["Type$index<:Item" for index in 1:size], ", ")
        @test find_printer_fault("function f($arguments)::Vector{Type1} where {$parameters}\n return 1\nend") === nothing
    end

    # The first line of a value beside two names is too long, so the value starts a new line.
    long_type = "Tuple{S2,Union{Nothing,S2},Vector{Tuple{Int,Ptr{Nothing}}},S3}"
    @test print_text("function f()\n first_name, second_name = (length($long_type[]), 1)\n return first_name\nend") ==
          "function f()\n    first_name, second_name =\n            (length($long_type[]), 1)\n    return first_name\nend\n"
    # Each argument that does not fit starts a new line, also when the one before it ends in the column of the first argument.
    for name in ("f", "f1", "f10", "f100", "f1000"), last in ("C", "C1", "C10", "C100", "C1000")
        text = "function $name(a::Tuple{Int,Ptr{Ptr{Float64}},Int} = (C1000, Ptr{Ptr{Float64}}(C_NULL), length(values), $last), b::Vector{Tuple{Vector{Int},$long_type}} = [S1(), S2()])\n return a\nend"
        @test find_printer_fault(text) === nothing
    end
    # The first place for a new line can be far behind the `:` of a range.
    for size in 1:60, range in ("find(name, VALUE):3", "find(name, VALUE):find_last(name)", "-3:find(name, VALUE):3", "find(name, VALUE):size:find_last(name, 1)", "1:find(name, VALUE)",
                               "find(name, VALUE):(size + 1)")
        @test find_printer_fault("function f()\n while true\n for index in $(replace(range, "VALUE" => "v"^size))\n g(index)\n end\n end\nend") === nothing
    end

    sources = [read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String) for file in CompilerInJulia.FILES]
    @test compare_printed([WRITTEN_TEXT; LONG_TEXT; WRITTEN_CLOSURES; CLOSURE_PROGRAM; TUPLE_PROGRAM; NAMED_TUPLE_PROGRAM; TYPE_PARAMETER_PROGRAM; TASK_PROGRAM; MAINTAINED_PROGRAM; LANGUAGE_PROGRAM; sources]) == (; accepted = length(sources) + 10, different = 0)
    result = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 1000
    # A small round. The comparison `printer` of `run-comparisons.jl` does the large rounds, with new seeds. The texts come from the source of the
    # compiler, so each change of it gives other ones: ten seeds gave 79 to 116 accepted texts.
    result = compare_random_prints(MersenneTwister(21), 16)
    @test result.different == 0
    @test result.accepted > 50
end
