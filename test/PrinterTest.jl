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

# The printer gives these back as they are, or in the form after the `=>`.
const EXPRESSIONS = ["f(a; b = 1)", "f(a, b = 1)" => "f(a; b = 1)", "f(a; b)", "f(a; b = b)" => "f(a; b)", "f(; b = 1, c = d)",
    "(a + b) * c", "a + b * c", "a - (b - c)", "a - b - c", "a + b - c", "(a || b) || c", "a || b || c", "a || (b || c)" => "a || b || c", "a || (b || c) || d", "a || ((b || c) || d)" => "a || (b || c) || d",
    "a && b || c && d", "a && (b || c)", "(a == b) == c", "a == (b == c)", "a + 1 == b * 2", "a == b && !c", "!(a && b)", "!(a == b)", "!a.b", "(!a).b", "!!a", "!f(a)", "(a + b).c",
    "(a + b)[c]", "f(a).b[c].d", "A(1).b", "(-1).a", "(5).a", "(true).a", "(\"a\").b", "-1 + -2", "a - -1", "(a & 1) == 0", "a & b & c", "a & (b & c)", "(a | b) & c", "a | (b & c)", "(a << 1) + b",
    "a << (b + 1)", "(a >>> 1) * 2", "xor(a, b) & 1", "[a, b][1]", "Int[][1]", "a[b[1] + 1]", "ccall((:f, L), Int, ()).a", "ccall((:f, L), Int, (Int,), a)", "ccall((:f, L), Int, (Int, Ptr{UInt8}), a, b)",
    "a.b.c", "((a))" => "a", "(a * b) + c" => "a * b + c", "+(a, b, c)" => "a + b + c", "Vector{ Int }[]" => "Vector{Int}[]"]

# Functions whose line with the name `N` has a place for a new line. An `é` is one letter of two bytes.
const LINES = ["function f(first::Int, second::N)" => "    return 1"; "function f(first::Int, second::Int)::N" => "    return 1";
    "function f()" .=> "    " .* ["return f(1, N)", "return f(N, \"é\")", "return f(1, 2).N", "return f(1, 2)[N]", "return N[f(1, 2)]", "return [1, N]", "return 1 + N", "return N + 1",
        "return N == 1 || true || false", "return !(1 == N)", "return f((1 + N) * 2)", "x = 1 + N", "N = 1 + 2", "f(N, 1)", "ccall((:f, N), Int, (Int,), 1)",
        "ccall((:f, LIBRARY), Int, (Int, N), 1, 2)", "ccall((:f, LIBRARY), N, ())", "return f(ccall((:f, LIBRARY), Int, (Int,), N))", "if N == 1", "while N == 1", "for x in f(N, 1)", "for x in 1:f(1, N)"]]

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
    @test print_text("function g(a::Int, b = 2;c::Int=3, d)\n return a\nend") == "function g(a::Int, b = 2; c::Int = 3, d)\n    return a\nend\n"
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

    sources = [read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String) for file in CompilerInJulia.FILES]
    @test compare_printed([WRITTEN_TEXT; LONG_TEXT; LANGUAGE_PROGRAM; sources]) == (; accepted = length(sources) + 3, different = 0)
    result = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 1000
    result = compare_random_prints(MersenneTwister(21), 60)
    @test result.different == 0
    @test result.accepted > 300
end
