# The literal of a command, such as `git log $name`: its words with those of `@cmd` of stock Julia, the text that the store keeps, the forms that the language
# refuses, and the call of `cmd_gen`, whose method the library has.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

"A function whose variable `x` holds the command."
in_function(command) = "function f(a, b)\n x = $command\n return x\nend"

"The text of the store for a command."
print_command(command) = match(r"    x = (.*)\n    return x"s, Compiler.print_definitions(read_text(in_function(command)))).captures[1]

const COMMANDS = [
    "`git`", "`git log`", "`git log \$a`", "`git log \$a/\$b`", "`git log \$(a)b`", "`git log \$(a + 1)`", "`git log 'a b'`", "`git log \"a b\"`", "`git log a\\ b`",
    "`git log 'a'\"b\"c`", "`git log \"\$a b\"`", "`git log '\$a'`", "`git log \\\$a`", "`git log ''`", "`git log \"\"`", "`git log '' a`", "`git '*' '|' \"?\"`", "`git a~ '~' \"~\" \\~`",
    "`git \\``", "`git '\\`' \"\\`\"`", "`git \"a\\b\"`", "`git \"a\\\"b\"`", "`git \"a\\\\b\"`", "`git 'a\\b'`", "`git a\\\\b`", "`git --name=\$a,\$b`", "`\$a`", "`\$a \$b`", "`\$a\$b`", "``",
    "`git é 😀 'é é'`", "`git \$(f(\"a b\", ')'))`", "`git \$(\"x \$a\")`", "`git \$([a, b])`", "`git end while`", "`'git log'`", "`git a'b c'd`", "`git \"'\" '\"'`"]

@testset "the words of a command are those of stock Julia" begin
    @test compare_readers(map(in_function, COMMANDS)) == (; accepted = length(COMMANDS), rejected = 0, stricter = 0, different = 0)
    # A command is a value as each other one.
    places = ["f(`a`, 1)", "[`a`, `b`]", "(`a \$b`, 1)", "`a`.exec", "a == `a`", "y -> `a \$y`", "f(; b = `a`)", "(`a`)", "f(`a`) do y\n  return y\n end", "`a` === `b`", "`a`[1]"]
    @test compare_readers(map(in_function, places)) == (; accepted = length(places), rejected = 0, stricter = 0, different = 0)
    # Julia ends a command at its first backtick, also in the code of a value.
    @test compare_readers([in_function("f(`a \$(`b`.exec)`)")]).different == 0
    result = compare_readers(in_function(make_random_command(random)) for random in (MersenneTwister(64),) for _ in 1:3000)
    @test result.different == 0
    @test result.accepted > 1000
    @test result.rejected > 200
    @test result.stricter > 20
end

@testset "the store keeps a command as it is written, with one space between two words" begin
    @test [command => print_command(command) for command in COMMANDS if print_command(command) != command] == []
    @test print_command("`  git   log\n   \$a  `") == "`git log \$a`"
    @test print_command("`git \$(a) \$(  a+1 )`") == "`git \$a \$(a + 1)`"
    random = MersenneTwister(65)
    wrong = String[]
    count = 0
    for _ in 1:1000
        text = in_function(make_random_command(random))
        described = describe_definitions(text)
        described === nothing && continue
        count += 1
        printed = Compiler.print_definitions(read_text(text))
        (describe_definitions(printed) == described && Compiler.print_definitions(read_text(printed)) == printed) || push!(wrong, text)
    end
    @test wrong == []
    @test count > 300
end

@testset "the language refuses what a shell would read" begin
    find_message(command) = only(find_messages(in_function(command)))
    for command in ("`a | b`", "`a > b`", "`a *`", "`a (b)`", "`a; b`", "`a # b`", "`a & b`", "`a {b}`", "`a [b]`", "`a ?`")
        @test endswith(find_message(command), Compiler.COMMAND_SIGN_FORM)
    end
    for (command, form) in ("`~`" => Compiler.COMMAND_HOME_FORM, "`ls ~/a`" => Compiler.COMMAND_HOME_FORM, "`a 'b\nc'`" => Compiler.COMMAND_LINE_FORM, "`a \\\n b`" => Compiler.COMMAND_LINE_FORM,
                            "`a\u00a0b`" => Compiler.COMMAND_BYTE_FORM, "`a\x01b`" => Compiler.COMMAND_BYTE_FORM, "`a\xffb`" => Compiler.COMMAND_BYTE_FORM, "`a 'b`" => Compiler.COMMAND_OPEN_FORM, "`a \"b`" => Compiler.COMMAND_OPEN_FORM,
                            "```a```" => Compiler.COMMAND_QUOTES_FORM, "`a \\\\\\` b`" => Compiler.COMMAND_TICK_FORM, "`a \\\\`" => Compiler.COMMAND_END_FORM)
        @test endswith(find_message(command), form)
    end
    @test endswith(first(find_messages(in_function("`a \$(`b`)`"))), Compiler.COMMAND_VALUE_FORM)
    @test !isempty(find_messages(in_function("`a \$`")))
    @test !isempty(find_messages(in_function("`a \$ b`")))
    @test !isempty(find_messages(in_function("`a \$(b`")))
    @test !isempty(find_messages(in_function("`a")))
end

const COMMAND_TEXT = TEXT_FUNCTIONS * """
    function Base.cmd_gen(words::Tuple)
        text = ""
        for word in words
            text = string(text, "<")
            for part in word::Tuple
                text = string(text, part, "|")
            end
            text = string(text, ">")
        end
        return text
    end
    function run_words(text::String)
        number = ncodeunits(text)
        return `git log \$text/\$number 'a b' \$(number + 1) ''`
    end
    function run_empty(text::String)
        return ``
    end
    function run_nested(text::String)
        action = part -> `a \$part \$text`
        return action(1)
    end
    """

@testset "a command calls the method of `cmd_gen` with a tuple for each word" begin
    results = run_calls(compile_program(COMMAND_TEXT), ["run_words" => "x y", "run_empty" => "", "run_nested" => "b"])
    @test [result.text for result in results] == ["<git|><log|><x y|/|3|><a b|><4|><|>", "", "<a|><1|><b|>"]
    errors(text) = [message for (_, _, message) in find_errors(ask_about(text))]
    @test errors("function run(text::String)\n    return `git \$text`\nend") ==
          ["a command needs the method `Base.cmd_gen(words::Tuple)`, which the library has in the group `library/command.gl`"]
    @test errors("function run(text::String)\n    return `git \$missing_name`\nend") != []
    @test find_messages("function run(text::String)\n    return cmd_gen(((text,),))\nend") == ["`cmd_gen(((text,),))`: write a command in backticks, as `git log \$name`, for `cmd_gen`"]
end
