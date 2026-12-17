# The printer writes a definition as a text. The reader makes the same tree and the same notes of this text, and the printer then
# writes the same bytes.

load_helpers("JuliaReader", "LanguageText", "RandomEdit", "RandomLanguageProgram")

"A reading as values that Julia compares: the comment of the text, and each definition with its notes."
function describe_reading(reading)
    describe(note) = (note.node, note.kind, note.text)
    return reading.comment, [(describe_node(reading.names, definition.tree), map(describe, definition.notes)) for definition in reading.definitions]
end

read_text(text) = Compiler.read_definitions(text, Compiler.make_names())
print_text(text) = Compiler.print_definitions(read_text(text))

# A new line is possible after these tokens.
const BREAK_TOKENS = [",", "+", "-", "*", "<", ">", "<=", ">=", "==", "!=", "&&", "||", "&", "|", "<<", ">>>"]

"The tokens of a text, and whether each one is a comment."
split_comments(text) = [(String(codeunits(text)[token.range]), JuliaSyntax.kind(token) == JuliaSyntax.K"Comment") for token in JuliaSyntax.tokenize(text)]

"The lines of code that are too long and have a place for a new line."
function find_wrong_lines(text)
    wrong_lines, line, has_place, previous = String[], "", false, ""
    for (token, is_comment) in [split_comments(text); ("\n", false)]
        is_comment && continue
        has_place |= previous in BREAK_TOKENS && token == " "
        previous = token
        parts = split(token, '\n')
        line *= parts[1]
        for part in parts[2:end]
            has_place && length(rstrip(line)) > Compiler.LINE_LIMIT && push!(wrong_lines, line)
            line, has_place = part, false
        end
    end
    return wrong_lines
end

find_comment_words(text) = sort!([String(word.match) for (token, is_comment) in split_comments(text) if is_comment for word in eachmatch(r"\bc\d+\b", token)])

"What is wrong with the printed form of a text, or `nothing`. The reader accepts the text."
function find_printer_fault(text)
    reading = read_text(text)
    printed = Compiler.print_definitions(reading)
    result = read_text(printed)
    isempty(result.error_lines) || return "the reader rejects the printed text: $(first(result.error_messages))"
    describe_reading(reading) == describe_reading(result) || return "the tree or the notes are others"
    Compiler.print_definitions(result) == printed || return "the bytes are others"
    JuliaReader.describe_definitions(text) == JuliaReader.describe_definitions(printed) || return "Julia reads another program"
    find_comment_words(text) == find_comment_words(printed) || return "a comment is lost, or there two times"
    isempty(find_wrong_lines(printed)) || return "a line is too long: $(first(find_wrong_lines(printed)))"
    return nothing
end

"The texts with a fault, and how many texts the reader accepts."
function compare_printed(texts)
    count, faults = 0, Pair{String,String}[]
    for text in texts
        isempty(read_text(text).error_lines) || continue
        count += 1
        fault = find_printer_fault(text)
        fault === nothing || push!(faults, fault => text)
    end
    return faults, count
end

# Each piece comes between two tokens. `cN` is a word of its own.
const LAYOUT_PIECES = [" ", "  ", "\n", "\n\n", "\n\n\n", " # cN\n", "# cN\n", "#cN\n", "\n# cN\n", "\n\n# cN\n\n", "\n  # cN\n  #   cN\n", "\n# cN\n\n# cN\n",
    " #= cN =# ", "#=cN=#", "\n#= cN\n     cN\n=#\n", " #= cN\n\n cN =#", ";", " ; # cN\n", "\n#\n", " #\n", "# cN  \n", "\n# cN\n#\n# cN\n", " #= cN #= cN =# =# # cN\n"]

"The same program with another layout: some new comments, lines and spaces, and other digits of some numbers."
function change_layout(random, text)
    tokens = split_tokens(text)
    count = 0
    make_piece() = replace(rand(random, LAYOUT_PIECES), "cN" => _ -> "c$(count += 1)")
    for _ in 1:rand(random, 1:8)
        insert!(tokens, rand(random, 1:length(tokens)+1), make_piece())
        place = rand(random, eachindex(tokens))
        tokens[place] == "\n" && (tokens[place] = make_piece() * "\n")
        occursin(r"^\d\d+$", tokens[place]) && (tokens[place] = rand(random, (tokens[place][1:1] * "_" * tokens[place][2:end], "0" * tokens[place])))
    end
    return join(tokens)
end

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
const EXPRESSIONS = ["(a + b) * c", "a + b * c", "a - (b - c)", "a - b - c", "a + b - c", "(a || b) || c", "a || b || c", "a || (b || c)" => "a || b || c", "a || (b || c) || d", "a || ((b || c) || d)" => "a || (b || c) || d",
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
    @test print_text("# only\nconst A = 1\n# two\nconst B = 2") == "# only\nconst A = 1\n\n# two\nconst B = 2\n"

    sources = [read(joinpath(CompilerInJulia.FOLDER, file * ".jl"), String) for file in CompilerInJulia.FILES]
    @test compare_printed([WRITTEN_TEXT; LONG_TEXT; LANGUAGE_PROGRAM; sources]) == ([], length(sources) + 3)
    faults, count = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test faults == []
    @test count > 1000

    # The number of the programs of a long run comes from outside.
    random = MersenneTwister(parse(Int, get(ENV, "GIULIA_SEED", "21")))
    program_count = parse(Int, get(ENV, "GIULIA_PRINTED_PROGRAMS", "60"))
    programs = [first(make_language_program(random)) for _ in 1:program_count]
    @test compare_printed(programs) == ([], program_count)
    definitions = read_compiler_definitions()
    faults, count = compare_printed([[change_layout(random, program) for program in programs]; [change_layout(random, rand(random, definitions)) for _ in 1:20*program_count]])
    @test faults == []
    @test count > 5 * program_count
end
