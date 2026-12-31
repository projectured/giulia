# The edits by text: the form of a whole program, `set --whole`, the numbers in a text, and the tests that run after an edit.

using Giulia: EditException, set_text, set_whole_text

load_helpers("Example", "NamedProgram", "ServerUse", "StoreUse", "WholeTextComparison")

const TWO_GROUPS = """
    # group motion.gl
    # How a body moves.

    const LIMIT = 100
    const STEP = 1

    # Keep a position below the limit.
    function wrap(position::Int)
        return position % LIMIT
    end

    function advance(state::State)
        return State(wrap(state.position + state.speed), state.speed)
    end

    # group state.gl

    struct State
        position::Int
        speed::Int
    end

    function wrap(state::State)
        return wrap(state.position)
    end
    """

"The number of a thing of the program of a branch, as it stands behind its name."
find_number(server, name) = write_low(get_checked_program(server.store, "main").program.short_numbers[only(Giulia.find_things(get_checked_program(server.store, "main"), name))])

"Call a function with a server whose program has two groups, and with functions that send a command, and that give the whole program without its first line."
function with_two_groups(action)
    with_server() do server
        ask(arguments...; input = "") = replace(chomp(ask_server(server, arguments...; input).text), r"^\{\"program\": \d+, " => "{", r", \"tests\": .*" => "}")
        show(arguments...) = replace(ask_server(server, "show", "main", arguments...).text, r"\A# program .*\n\n" => "")
        ask("set", "main"; input = TWO_GROUPS)
        action(server, ask, show)
    end
end

"What an edit changed: the kind and the slot of each change, without the numbers of things. An answer without changes is returned as it is."
find_changes(answer) = contains(answer, "\"changes\"") ? sort!(["$(match[2]) $(hide_numbers(match[1]))" for match in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"change\": \"(\w+)\"", answer)]) :
                       hide_numbers(answer)

@testset "the edits by text" begin
    @testset "the form of a whole program" begin
        with_two_groups() do server, ask, show
            @test show() == TWO_GROUPS
            @test contains(ask_server(server, "show", "main").text, "# program 2, groups: motion.gl, state.gl\n\n# group motion.gl\n# How a body moves.\n\nconst LIMIT")
            # The text of one group has no line for the group.
            @test show("state.gl") == split(TWO_GROUPS, "# group state.gl\n\n")[2]
            # An empty group, one with only a comment, and a comment with a line that is like the one of a group.
            ask("set", "main"; input = "# group a.gl\n# group b.gl\n# group c.gl\n# Only a note.\n# group d.gl\n\n# group e.gl\nconst E = 1")
            @test startswith(show(), "# group a.gl\n# group b.gl\n# group c.gl\n# Only a note.\n# group d.gl\n\n# group e.gl\n\nconst E = 1\n\n# group motion.gl\n")
            @test find_changes(ask("set", "main", "--whole"; input = show())) == []
            # Two groups with one name have their numbers.
            ask("rename", "main", "e.gl", "motion.gl")
            @test length(collect(eachmatch(r"^# group motion[₀-₉]+\.gl$"m, show()))) == 2 && find_changes(ask("set", "main", "--whole"; input = show())) == []
            number = match(r"# group motion([₀-₉]+)\.gl\n# How", show())[1]
            @test find_changes(ask("set", "main", "motion$number.gl"; input = "const F = 1")) == ["added F"] && find_changes(ask("move", "main", "E", "motion$number.gl")) == ["moved E"]
            @test startswith(find_changes(ask("set", "main", "motion.gl"; input = "const G = 1")), """{"error": "more than one thing has the name motion.gl: motionₙ.gl, motionₙ.gl; """)
        end
    end

    @testset "the line of a group in a text of another editor" begin
        with_two_groups() do server, ask, show
            # Windows ends a line with two bytes, and an editor can leave a tab at the end of a line.
            for (line_end, comment_end) in (("\r\n", "\r\n"), ("\t\n", "\n"), (" \r\n", "\n"))
                text = replace(TWO_GROUPS, r"^(# group .*)\n"m => SubstitutionString("\\1$line_end"), "\n" => comment_end)
                @test find_changes(ask("set", "main"; input = text)) == [] && find_changes(ask("set", "main", "--whole"; input = text)) == []
            end
            @test show() == TWO_GROUPS
            # A group with only a comment, and one with nothing.
            ask("set", "main"; input = "# group a.gl\r\n# Only a note.\r\n\r\n# group b.gl\r\n\r\n")
            @test startswith(show(), "# group a.gl\n# Only a note.\n\n# group b.gl\n\n# group motion.gl\n")
            # A name that is no name of a group.
            for text in ("# group motion\n\nconst A = 1", "# group motion\n", "# group motion\n# How a body moves.\n\nconst A = 1"), form in ((), ("--whole",))
                @test ask("set", "main", form...; input = text) == """{"error": "`motion` is no name of a group, such as `motion.gl` or `model/motion.gl`"}"""
            end
            # A right line with a space in front of it.
            text = "# group c.gl\n\nfunction get_count()\n    return 3\nend\n"
            for spaced in (" " * text, "\t" * text, "\n " * text, "\r\n  " * text, replace(text, r"^(?=.)"m => "    ")), form in ((), ("--whole",))
                @test ask("set", "main", form...; input = spaced) == """{"error": "the line `# group c.gl` has a space in front of it; write it at the start of the line"}"""
            end
            # Directly above a definition, the line is a comment.
            ask("set", "main", "b.gl"; input = "# group theory\nconst ORDER = 2")
            ask("set", "main"; input = "# group theory needs it.\nconst ORDER = 3")
            @test show("b.gl") == "# group theory needs it.\nconst ORDER = 3\n"
        end
    end

    @testset "the numbers of the things" begin
        with_two_groups() do server, ask, show
            text = show("--numbers")
            @test text == ask_server(server, "show", "main", "--numbers").text |> Giulia.remove_head |> lstrip
            @test drop_numbers(text) == TWO_GROUPS
            limit, state, speed, wrap = (find_number(server, name) for name in ("LIMIT", "State", "State.speed", "wrap"))
            @test contains(text, "const LIMIT$limit = 100") && contains(text, "struct State$state\n") && contains(text, "    speed$speed::Int\n")
            @test contains(text, "function wrap$wrap(position::Int)\n    return position % LIMIT\n")               # a use needs no number
            @test contains(show("wrap(Int)", "--numbers"), "function wrap$wrap(position::Int)") && contains(show("--numbers", "state.gl"), "struct State$state\n")
            @test contains(show("State", "LIMIT", "--numbers"), "struct State$state\\n    position")
            @test find_changes(ask("set", "main", "--whole"; input = text)) == []
            # With its number, a thing with another name in the text is the same thing. Its uses in the text can have the new name only.
            renamed = replace(text, "LIMIT$limit" => "BOUND$limit", "% LIMIT" => "% BOUND", "speed$speed" => "velocity$speed", ".speed" => ".velocity")
            @test find_changes(ask("set", "main", "--whole"; input = renamed)) == ["renamed BOUND", "renamed State.velocity"]
            # Without the number, it is another thing.
            changes = find_changes(ask("set", "main", "--whole"; input = replace(show(), "BOUND" => "LIMIT")))
            @test changes == ["added LIMIT", "changed wrap(Int)", "removed BOUND"]
        end
    end

    @testset "the text is the whole program" begin
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            change(changes...) = replace(show(), changes...)
            advance = match(r"function advance.*?\nend\n\n"s, TWO_GROUPS).match
            wrap_state = match(r"function wrap\(state.*?\nend\n"s, TWO_GROUPS).match
            # What is not in the text goes away, and what has another place moves.
            @test set_whole(change(advance => "")) == ["removed advance(State)"]
            @test show() == replace(TWO_GROUPS, advance => "")
            @test set_whole(TWO_GROUPS) == ["added advance(State)"] && show() == TWO_GROUPS
            @test set_whole(change("const LIMIT = 100\nconst STEP = 1\n" => "const STEP = 1\nconst LIMIT = 100\n")) == ["moved LIMIT"] ||
                  contains(show(), "const STEP = 1\nconst LIMIT = 100\n")
            @test set_whole(TWO_GROUPS) in (["moved LIMIT"], ["moved STEP"]) && show() == TWO_GROUPS
            @test set_whole(change(advance => "") * "\n" * advance) == ["moved advance(State)"]
            @test endswith(show(), wrap_state * "\n" * chomp(advance)) && set_whole(TWO_GROUPS) == ["moved advance(State)"]
            # A new body keeps the thing, with its number.
            number = find_number(server, "wrap")
            @test set_whole(change("position % LIMIT" => "position % LIMIT + STEP")) == ["changed wrap(Int)"] && find_number(server, "wrap") == number
            # The comment of a group, and a group that is not in the text.
            @test set_whole(change("# How a body moves.\n" => "# Motion.\n")) == ["changed motion.gl"]
            @test set_whole(change("# Motion.\n" => "")) == ["changed motion.gl"]
            @test set_whole("# group one.gl\n\n" * replace(change(), r"# group .*\n\n" => "")) == ["added one.gl"; sort!(["moved $name" for name in ("LIMIT", "STEP", "advance(State)", "wrap(Int)", "State", "wrap(State)")]); "removed motion.gl"; "removed state.gl"]
            # A name can get another kind, because the old thing is not in the text.
            @test set_whole(replace(change(), r"struct State\n.*?\nend"s => "const State = 1")) == ["added State", "bound advance(Stateₙ)", "bound wrap(Stateₙ)", "removed Stateₙ"] ||
                  contains(show(), "const State = 1")
        end
    end

    @testset "a method of a struct" begin
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            # The method stands in another group than its struct.
            method = "function State(position::Int)\n    return State(position, 1)\nend\n"
            text = replace(TWO_GROUPS, "\n# group state.gl" => "\n" * method * "\n# group state.gl")
            @test set_whole(text) == ["added State(Int)"] && show() == text
            @test set_whole(text) == [] && set_whole(show("motion.gl"), "motion.gl") == [] && show() == text
            # Without the struct, the method belongs to a function: the thing of the struct, with its number. The text with the numbers gives the same.
            number = find_number(server, "State")
            numbered = replace(show("--numbers"), r"struct State[₀-₉]*\n.*?\nend\n\n"s => "")
            without = replace(text, r"struct State\n.*?\nend\n\n"s => "")
            @test "changed State" in set_whole(without)
            @test show() == without && length(Giulia.find_things(get_checked_program(server.store, "main"), "State")) == 1
            @test find_number(server, "State") == number && set_whole(numbered) == []
        end
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            set_whole(replace(TWO_GROUPS, "\n# group state.gl" => "\nfunction State(position::Int)\n    return State(position, 1)\nend\n\n# group state.gl"))
            number = find_number(server, "State")
            set_whole(replace(show("--numbers"), r"struct State[₀-₉]*\n.*?\nend\n\n"s => ""))
            @test !contains(show(), "struct State") && contains(show(), "function State(position::Int)") && find_number(server, "State") == number
        end
        # The number of a method says which struct it belongs to when two structs have one name.
        with_two_groups() do server, ask, show
            read_numbers(kind) = [match[1] for match in eachmatch(Regex("^$kind Row([₀-₉]+)", "m"), show("--numbers"))]
            ask("set", "main", "--whole"; input = "# group main.gl\n\nstruct Row\n    a::Int\nend\n\nfunction Row(a::Int, b::Int)\n    return 1\nend\n\nstruct Other\n    b::Int\nend\n")
            # A struct without its number, beside its method with a number, is the same struct.
            @test find_changes(ask("set", "main", "--whole"; input = replace(show("--numbers"), r"struct Row[₀-₉]+" => "struct Row"))) == []
            ask("rename", "main", "Other", "Row")
            first_struct, second_struct = read_numbers("struct")
            @test read_numbers("function") == [first_struct]
            ask("set", "main", "--whole"; input = replace(show("--numbers"), Regex("struct Row$first_struct\\n.*?\\nend\\n\\n", "s") => ""))
            @test read_numbers("struct") == [second_struct] && read_numbers("function") == [first_struct]
        end
        # The text of one group leaves the struct out, and methods of it stay in other groups. Nothing uses the struct, so only its methods have its name.
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            row, others = "function Row(a::Bool)\n    return 1\nend\n", "# group others.gl\n\nfunction Row(a::String)\n    return 2\nend\n"
            rest = "# group more.gl\n\nconst B = 1\n\n$row\n$others"
            text = "# group first.gl\n\nstruct Row\n    a::Int\nend\n\nconst A = 1\n\n$rest"
            set_whole(text)
            number = find_number(server, "Row")
            @test set_whole("const A = 1", "first.gl") == ["changed Row"]
            @test show() == "# group first.gl\n\nconst A = 1\n\n$rest" && drop_numbers(show("--numbers")) == show()
            @test find_number(server, "Row") == number && set_whole(show()) == [] && set_whole(show("--numbers")) == []
            # A name keeps its kind in an edit, so the struct comes back only in a text that has its methods too. Without the last method, the function goes away.
            @test contains(set_whole("struct Row$number\n    a::Int\nend", "first.gl"), "is a function, and the text has a struct with this name")
            @test "added Row" in set_whole(text) && show() == text
            set_whole("const A = 1", "first.gl"), set_whole("const B = 1", "more.gl"), set_whole("const C = 1", "others.gl")
            @test isempty(Giulia.find_things(get_checked_program(server.store, "main"), "Row"))
        end
        # A method that makes the value with `new` stands inside its struct, and a whole text without it deletes it.
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            state = show("state.gl")
            inner = replace(state, "    speed::Int\nend" => "    speed::Int\n\n    function State(position::Int, speed::Int, fast::Bool)\n        return new(position, speed)\n    end\nend")
            @test set_whole(inner, "state.gl") == ["added State(Int, Int, Bool)"] && show("state.gl") == inner
            @test set_whole(inner, "state.gl") == [] && set_whole(show()) == []
            @test set_whole(state, "state.gl") == ["removed State(Int, Int, Bool)"] && show("state.gl") == state
        end
    end

    @testset "the text is a whole group" begin
        with_two_groups() do server, ask, show
            set_whole(text, group) = find_changes(ask("set", "main", group, "--whole"; input = text))
            rest = split(TWO_GROUPS, "# group state.gl\n")[1]
            @test set_whole(show("state.gl"), "state.gl") == [] && set_whole("# group state.gl\n\n" * show("state.gl"), "state.gl") == []
            # Only the method of this group goes away. The function stays, because another group has a method of it.
            @test set_whole("struct State\n    position::Int\n    speed::Int\nend", "state.gl") == ["removed wrap(State)"]
            @test startswith(show(), rest)
            # A definition of another group moves here.
            @test set_whole(show("state.gl") * "\nconst STEP = 1\n", "state.gl") == ["moved STEP"] && !contains(show("motion.gl"), "STEP")
            # An empty text is a mistake, and a text with only the line of the group is none.
            @test set_whole("", "state.gl") == """{"errors": [{"line": 1, "message": "the text holds no definition"}]}"""
            @test set_whole("# group state.gl\n", "state.gl") == ["removed STEP", "removed Stateₙ"] && endswith(show(), "end\n\n# group state.gl\n")
            # A group that is new.
            @test set_whole("const NEW = 1", "new.gl") == ["added NEW", "added new.gl"]
        end
    end

    @testset "the line of a function" begin
        with_two_groups() do server, ask, show
            set_whole(text, group...) = find_changes(ask("set", "main", group..., "--whole"; input = text))
            files() = drop_numbers(show("--numbers"))
            method = "function solve(x::Int)\n    return x\nend\n"
            # A function without a method is only a line.
            @test set_whole("# group one.gl\n\nfunction solve end\n") |> length == 10 && show() == "# group one.gl\n\nfunction solve end\n"
            @test set_whole("# group one.gl\n\nconst A = 1\n") == ["added A", "removed solve"] && show() == "# group one.gl\n\nconst A = 1\n"
            # The line goes before the first method that the text gives, also when it was in another group.
            set_whole("# group one.gl\nconst A = 1\n# group two.gl\nfunction solve end\nconst B = 1")
            @test set_whole("const A = 1\n\n$method", "one.gl") == ["added solve(Int)", "moved solve"]
            @test files() == "# group one.gl\n\nconst A = 1\n\n$method\n# group two.gl\n\nconst B = 1\n"
            set_whole("# group one.gl\nfunction solve end\nconst A = 1")
            @test set_whole("# group one.gl\n\nconst A = 1\n\n$method") == ["added solve(Int)", "moved A"] && files() == "# group one.gl\n\nconst A = 1\n\n$method"
            # The function goes with its last method, when no text shows its line. A comment shows it.
            for (comment, rest, changes) in (("", "\n", ["removed solve(Int)"]), ("# For each number.\n", "\n\n# For each number.\nfunction solve end\n", ["removed solve(Int)"]))
                set_whole("# group one.gl\nconst A = 1\n# group two.gl\n$(comment)function solve end")
                ask("set", "main", "one.gl"; input = method)
                @test set_whole("const A = 1", "one.gl") == changes && show() == "# group one.gl\n\nconst A = 1\n\n# group two.gl$rest"
            end
            # A set of restrictions shows the line too. A whole text without the line takes the set away, and a new method does not.
            set_whole("# group one.gl\nconst A = 1\n# group two.gl\nkeeps(solve, ends)")
            ask("set", "main", "one.gl"; input = method)
            @test show() == "# group one.gl\n\nconst A = 1\n\n$method\n# group two.gl\n\nkeeps(solve, ends)\n"
            @test set_whole("const A = 1", "one.gl") == ["removed solve(Int)"] && show() == "# group one.gl\n\nconst A = 1\n\n# group two.gl\n\nkeeps(solve, ends)\n"
            with_set = "# group one.gl\n\nkeeps(solve, ends)\n\n$method"
            @test "moved solve" in set_whole(with_set) && show() == with_set && set_whole(with_set) == []
            @test set_whole(replace(with_set, "ends" => "reads_only")) == ["changed solve"]
            @test set_whole("# group one.gl\n\n$method") == ["changed solve"]
            @test show() == "# group one.gl\n\n$method"
            # The line with a set in a text of one group is about its own function, and not about each function with this set.
            set_whole("# group one.gl\nconst A = 1\n# group two.gl\nkeeps(walk, ends)")
            @test set_whole("const A = 1\nkeeps(solve, ends)", "one.gl") == ["added solve"]
            @test show() == "# group one.gl\n\nconst A = 1\n\nkeeps(solve, ends)\n\n# group two.gl\n\nkeeps(walk, ends)\n"
            # The number in the line says which function it is, as in the line without a set. The old name is then a new function.
            number = find_number(server, "solve")
            for line in ("function run$number end", "keeps(run$number, reads_only)")
                set_whole("# group one.gl\n\n$line\n\nfunction solve end\n")
                @test find_number(server, "run") == number != find_number(server, "solve")
                set_whole("# group one.gl\n\nfunction solve$number end\n")
                @test find_number(server, "solve") == number
            end
        end
    end

    @testset "a new thing has another place than a line that stays" begin
        # The line of `g` stays in its group, because its method is in another group, and the text does not name it.
        start = make_checked_program(set_whole_text(make_checked_program(Giulia.EMPTY_PROGRAM.program), "# group a.gl\n\nconst A = 1\n\nfunction g end\n\nconst B = 2\n\n# group b.gl\n\nfunction g()\n    return 1\nend\n").program)
        find(checked, name) = only(Giulia.find_things(checked, name))
        add_constant(checked) = first(try_edit(set_whole("const A = 1\nconst NEW = 3\nconst B = 2", "a.gl"), checked, UInt64(1)))
        # A new compiler draws the same digits by chance, so the new thing gets the place that the line has now.
        place = (after = add_constant(start); after.program.places[find(after, "NEW")])
        same_place = make_checked_program(Giulia.apply_changes(identity, start.program, [Giulia.PartChange(find(start, "g"), Giulia.PART_PLACE, place)]))
        after = add_constant(same_place)
        @test after.program.places[find(after, "g")] == place && allunique(values(after.program.places))
        @test drop_numbers(Giulia.show_text(after, find(after, "a.gl"), true)) == "const A = 1\n\nfunction g end\n\nconst NEW = 3\nconst B = 2\n"
    end

    @testset "spaces and empty lines" begin
        with_two_groups() do server, ask, show
            set_whole(text) = find_changes(ask("set", "main", "--whole"; input = text))
            @test set_whole("\n  \n" * replace(show(), ".gl\n" => ".gl  \n")) == []
            @test set_whole(show() * "\n# group a.gl\n   \n\n# group b.gl\n \n") == ["added a.gl", "added b.gl"]
            @test set_whole(show() * "\n# gr") == """{"errors": [{"line": 31, "message": "no definition is below this comment; write a comment above its definition"}]}"""
        end
    end

    @testset "the lines of the groups without `--whole`" begin
        with_two_groups() do server, ask, show
            set(text, group...) = find_changes(ask("set", "main", group...; input = text))
            # New things go into the group above them, and the others stay where they are.
            @test set("const A = 1\n# group state.gl\nconst B = 2\nconst LIMIT = 50\n\n# group new.gl\n# New things.\n\nconst C = 3") ==
                  ["added A", "added B", "added C", "added main.gl", "added new.gl", "changed LIMIT"]
            @test contains(show("state.gl"), "const B = 2\n") && contains(show("motion.gl"), "const LIMIT = 50\n") && show("new.gl") == "# New things.\n\nconst C = 3\n" && show("main.gl") == "const A = 1\n"
            # The whole text of one program makes the same program in an empty branch.
            checked = set_text(make_checked_program(Giulia.EMPTY_PROGRAM.program), show())
            @test write_program(make_checked_program(checked.program)) == show()
            # The line of an error counts from the start of the text.
            @test set("const A = 1\n\n# group state.gl\nconst B = 2\n\nx = 1\n# group new.gl\n\ny = 2\n") ==
                  """{"errors": [{"line": 6, "message": "`x = 1`: the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro"}, """ *
                  """{"line": 9, "message": "`y = 2`: the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro"}]}"""
        end
    end

    @testset "what is refused" begin
        with_two_groups() do server, ask, show
            text = show()
            refuse(input, arguments...) = (answer = find_changes(ask("set", "main", arguments...; input)); answer isa String ? match(r"\"(?:error|message)\": \"(.*)\"", answer)[1] : answer)
            wrap = "function wrap(position::Int)\n    return position\nend\n"
            @test refuse(wrap, "--whole") == "the text of a whole program starts each group with a line such as `# group main.gl`"
            @test refuse("", "--whole") == "the text holds no definition"
            @test refuse("$wrap\n# group state.gl\nconst A = 1", "--whole") == "the text of a whole program starts each group with a line such as `# group main.gl`"
            @test refuse("# group state.gl\nconst A = 1", "motion.gl") == refuse("# group state.gl\nconst A = 1", "motion.gl", "--whole") ==
                  "the request is about the group motion.gl, and the text has a line for the group state.gl"
            @test refuse("# group a.gl\nconst A = 1\n# group b.gl\nconst B = 1\n# group a.gl\nconst C = 1") == "the text has two parts for the group a.gl"
            @test contains(ask("set", "main", "--whole"; input = "# group a.gl\n# One.\n\n# Two.\n"), """{"line": 4, "message": "no definition is below this comment; write a comment above its definition"}""")
            number, other = find_number(server, "wrap"), find_number(server, "advance")
            @test refuse("# group a.gl\n" * replace(wrap, "wrap" => "turn$number") * replace(wrap, "wrap" => "wrap$number", "Int" => "Bool"), "--whole") == "the text gives wrapₙ the name turn too"
            # A new thing can not have the name of one that stays.
            @test startswith(refuse("# group a.gl\nconst wrap = 1\nfunction wrap$number(position::Int)\n    return 1\nend", "--whole"), "more than one thing has the name wrap: wrapₙ, wrapₙ; ")
            @test startswith(refuse("const State = 1", "motion.gl", "--whole"), "more than one thing has the name State: Stateₙ, Stateₙ; ")
            @test refuse("# group state₉₉₉.gl\nconst A = 1") == "the program has no stateₙ.gl"
            @test ask_server(server, "set", "main", "a.gl", "b.gl", "--whole"; input = text).text == Giulia.write_usage("set")
            @test show() == text && get_program_number(server.store, "main") == 2
        end
        # A thing with its number can get a new name while another thing takes the old one, in each order.
        checked = make_checked_program(set_text(make_checked_program(Giulia.EMPTY_PROGRAM.program), "function f()\n return 1\nend").program)
        number = write_low(only(number for (thing, number) in checked.program.short_numbers if checked.program.names[thing] == "f"))
        definitions = ["function g$number()\n    return 1\nend", "function f()\n    return 2\nend"]
        for text in (join(definitions, "\n\n"), join(reverse(definitions), "\n\n"))
            edited = make_checked_program(set_text(checked, text).program, checked)
            @test write_program(edited) == "# group main.gl\n\n$(drop_numbers(join(definitions, "\n\n")))\n"
            @test write_program(make_checked_program(set_whole_text(checked, "# group main.gl\n" * text).program, checked)) == "# group main.gl\n\n$(drop_numbers(text))\n"
        end
    end

    @testset "an edit from an older program" begin
        with_two_groups() do server, ask, show
            ask("set", "main"; input = "const NEW = 1")
            # The text does not have the new constant, because the agent read the program before it. So it stays.
            answer = ask("set", "main", "--from", "2", "--whole"; input = replace(TWO_GROUPS, "const STEP = 1\n" => "", "= 100" => "= 50"))
            @test find_changes(answer) == ["changed LIMIT", "removed STEP"] && contains(show(), "const NEW = 1")
        end
    end

    @testset "the tests after an edit" begin
        with_server() do server
            set(text, arguments...) = match(r", \"tests\": (.*)\}\n", ask_server(server, "set", "main", arguments...; input = text).text)[1]
            @test set(EXAMPLE) == """{"passed": 4, "problems": [], "blocked": [], "compiled_count": 7, "ran_count": 4}"""
            @test set("# A note.\n" * match(r"function wrap.*?\nend"s, EXAMPLE).match) == """{"passed": 4, "problems": [], "blocked": [], "compiled_count": 0, "ran_count": 0}"""
            failed = set(replace(EXAMPLE, "< 100" => "< 5"))
            @test startswith(failed, """{"passed": 3, "problems": [{"test": "test_advance()", "outcome": "failed", "signal": 0, "used": [""")
            @test endswith(failed, """]}], "blocked": [], "compiled_count": 3, "ran_count": 3}""")                                  # `wrap`, and two functions with a copy of it
            # The exit code says only whether the edit is in the store.
            @test ask_server(server, "set", "main"; input = replace(EXAMPLE, "< 100" => "< 4")).is_good
            @test !contains(ask_server(server, "rename", "main", "wrap", "turn").text, "\"tests\"")
        end
        # The other edits that can change a result have the results too.
        with_server() do server
            ask(arguments...; input = "") = (answer = ask_server(server, arguments...; input).text; (match(r", \"tests\": (.*)\}\n", answer)[1], answer))
            count_results(answer) = [parse(Int, match(Regex("\"$name\": (\\d+)"), first(answer))[1]) for name in ("passed", "compiled_count", "ran_count")]
            ask("set", "main"; input = EXAMPLE)
            ask_server(server, "branch", "other", "main")
            @test count_results(ask("delete", "main", "test_wrap")) == [3, 0, 0]
            deleted = ask("delete", "main", "wrap")
            @test count_results(deleted) == [1, 0, 0] && contains(first(deleted), "\"blocked\": [{\"test\": \"test_advance()\", \"error_in\": \"advance(State)\"}, ")
            number = match(r"wrap([₀-₉]+) was deleted", last(deleted))[1]
            ask("set", "main"; input = "function keep(x::Int)\n    return 0 * x\nend")
            bound = ask("bind", "main", "wrap$number", "keep")
            @test count_results(bound) == [2, 4, 2] && contains(first(bound), "{\"test\": \"test_advance()\", \"outcome\": \"failed\"")
            ask("set", "other"; input = "function make_state()\n    return State(1, 2)\nend")
            # `test_second_step` uses the new `make_state` of one branch and the new `advance` of the other one. The other tests have their results from the branches.
            @test count_results(ask("merge", "other", "main")) == [2, 1, 1]
            @test count_results(ask("merge", "other", "main")) == [2, 0, 0]                                                          # nothing is left to merge
            # The exit code says only whether the edit is in the store.
            @test ask_server(server, "merge", "main", "other").is_good && !ask_server(server, "test", "other").is_good
        end
    end
end

# After the edit, the types in the method are no types of the program: `Box{Int,Bool}` has more types in its braces than `Box` has type parameters.
@testset "a struct has less type parameters than a union of the old program names" begin
    old_struct = "struct Box{T,S}\n    value::Int\nend\n"
    empty = make_checked_program(Giulia.EMPTY_PROGRAM.program)
    count_errors(checked) = sum(slot -> length(Giulia.describe_errors(checked, slot)), keys(checked.checks); init = 0)
    set(checked, text) = make_checked_program(set_whole_text(checked, "# group main.gl\n\n" * text).program, checked)
    for type in ("Union{Box{Int,Bool},Box{Bool,Int}}", "Union{Nothing,Box{Int,Bool},Box{Bool,Int}}"), new_struct in ("mutable struct Box{T}\n    value::T\nend\n", "struct Box\n    value::Int\nend\n")
        method = "function get_value(box::$type)\n    return box.value\nend\n"
        old = set(empty, old_struct * method)
        @test count_errors(old) == 0
        @test strip(write_program(set(old, new_struct))) == "# group main.gl\n\n" * strip(new_struct)
        # The method stays, and it has an error now.
        @test count_errors(set(old, new_struct * method)) > 0
    end
end

# The compiler keeps its answers from the first edit, and one of them is the print of a value of `Box`. After the second edit, no value has the type `Box` itself.
@testset "a struct whose print the compiler made gets a type parameter" begin
    for type in ("Box", "Union{Nothing,Box}", "Vector{Box}"), body in ("string(box)", "repr(box)", "println(box)"),
        new_struct in ("struct Box{T}\n    value::T\nend\n", "mutable struct Box{T,S}\n    value::Int\nend\n", "abstract type Box{T} end\n")
        method = "function print_box(box::$type)\n    return $body\nend\n"
        bound = Compiler.make_bound_program(Compiler.make_program())
        for (number, definition) in enumerate(("struct Box\n    value::Int\nend\n", new_struct))
            Compiler.start_edit!(bound, UInt64(number), 10 * number)
            Compiler.set_whole_text!(bound, "# group main.gl\n\n" * definition * method, "")
            Compiler.finish_edit!(bound)
            @test (type, body, bound.fault, bound.error_messages) == (type, body, "", String[])
        end
    end
end

"The program of the compiler after some whole texts, one after the other, and how many questions about functions the last one asked."
function set_whole_texts(texts...)
    bound = Compiler.make_bound_program(Compiler.make_program())
    first = 0
    for (number, text) in enumerate(texts)
        first = length(bound.program.answered) + 1
        Compiler.start_edit!(bound, UInt64(number), 100 * number)
        Compiler.set_whole_text!(bound, "# group main.gl\n\n" * text, "")
        Compiler.finish_edit!(bound)
    end
    questions = [bound.program.questions[number] for number in bound.program.answered[first:end]]
    return bound, count(question -> question.kind == Compiler.ASK_FUNCTION, questions)
end

"Why an edit is refused, and for each method its content, its result type and its errors. Each number of a thing is its name, and a field has the name of its struct in front."
function describe_methods(bound)
    names = bound.program.names
    get_name(thing) = thing.name == 0 ? "?" : Compiler.get_text(names, thing.name)
    get_long_name(thing) = Compiler.is_field(thing) ? "$(thing.owner == 0 ? "" : get_name(bound.things[thing.owner]))!$(get_name(thing))" : get_name(thing)
    long_names = Dict(Compiler.get_text(names, thing.number) => get_long_name(thing) for thing in bound.things if thing.number != 0)
    show(text) = replace(replace(text, r"var\"(~[0-9a-z]{10})\"" => s"\1"), r"~[0-9a-z]{10}" => number -> get(long_names, number, number))
    methods = Tuple[]
    for thing in bound.things
        thing.kind == Compiler.NODE_FUNCTION || continue
        answer = Compiler.read_function_answer(bound.program, Compiler.ask(bound.program, Compiler.ASK_FUNCTION, thing.slot))
        push!(methods, (show(thing.content), answer.result_type == 0 ? "" : show(Compiler.get_text(names, answer.result_type)), show.(String[message for message in answer.error_messages])))
    end
    return show(bound.fault), sort!(methods)
end

# In a whole text, `shape.size` has no number. A method that did not change keeps the number of its field, and the edit does not check it.
@testset "a method keeps the numbers of its fields in a whole text" begin
    circle, label = "struct Circle\n    size::Int\nend\n", "struct Label\n    size::Int\nend\n"
    make(body, result = "") = "function make_shape(flag::Bool)$result\n    $body\nend\n"
    either(other) = "if flag\n        return Circle(1)\n    end\n    return $other"
    get_size = "# The size.\nfunction get_size(flag::Bool)\n    requires(make_shape(flag).size > 0)\n    return make_shape(flag).size\nend\n"
    others = "function test_size()\n    return get_size(true)\nend\n\nfunction has_size()\n    return hasfield(Circle, :size)\nend\n"
    join_text(first, second, method, last = "") = join((first, second, method, get_size, others, last), "\n")
    start = join_text(circle, label, make("return Circle(1)"))
    bound, count = set_whole_texts(start, start)
    @test count == 0 && describe_methods(bound) == describe_methods(set_whole_texts(start)[1])
    @test any(method -> contains(method[1], "make_shape(flag).Circle!size"), describe_methods(bound)[2])
    # One other method. The edit reads a method with another comment as a new one, so its fields get their numbers after a first check.
    @test set_whole_texts(start, replace(start, "return get_size(true)" => "return get_size(false)"))[2] == 1
    @test set_whole_texts(start, replace(start, "# The size." => "# Its size."))[2] == 2
    cases = ["another struct" => join_text(circle, label, make("return Label(1)")),
             "a union of two structs" => join_text(circle, label, make(either("Label(2)"))),
             "a written union of two structs" => join_text(circle, label, make("return Circle(1)", "::Union{Circle,Label}")),
             "a value of Any" => join_text(circle, label, make("return Circle(1)", "::Any")),
             "a union with nothing" => join_text(circle, label, make(either("nothing"))),
             "a written union with nothing" => join_text(circle, label, make("return Circle(1)", "::Union{Circle,Nothing}")),
             "the field gets another name, and a new one has the old name" => join_text("struct Circle\n    width::Int\n    size::String\nend\n", label, make("return Circle(1, \"a\")")),
             "the field gets another type" => join_text("struct Circle\n    size::String\nend\n", label, make("return Circle(\"a\")")),
             "the field goes away" => join_text("struct Circle\n    width::Int\nend\n", label, make("return Circle(1)")),
             "the struct goes away" => join_text("", label, make("return Label(1)")),
             "a function of its own for the fields" => join_text(circle, label, make("return Circle(1)"), "function Base.getproperty(circle::Circle, name::Symbol)\n    return \"own\"\nend\n"),
             "the struct gets a type parameter" => join_text("struct Circle{T}\n    size::T\nend\n", label, make("return Circle(1)")),
             "a tuple with names" => join_text(circle, label, make("return (size = 1, other = 2)")),
             "a value with an error" => join_text(circle, label, make("return Circle(1, 2)")),
             "a value of another type" => join_text(circle, label, make("return 1"))]
    for (name, text) in cases
        @test (name, describe_methods(set_whole_texts(start, text)[1])) == (name, describe_methods(set_whole_texts(text)[1]))
        # The way back gives the start again.
        @test (name, describe_methods(set_whole_texts(start, text, start)[1])) == (name, describe_methods(set_whole_texts(start)[1]))
    end
end

@testset "a whole text gives the program of this text" begin
    # The comparison reads the line of a function with a set as its line without a set.
    for (with_set, line) in ("keeps(walk, ends)" => "function walk end", "# A note.\nkeeps(walk₅, Algorithm, ends)" => "# A note.\nfunction walk₅ end")
        @test find_head(with_set) == find_head(line) && match(DEFINED_NAME, with_set).captures == match(DEFINED_NAME, line).captures
    end
    counts = compare_whole_texts(MersenneTwister(65), 120)
    @test counts[:same] > 150 && counts[:changed] > 50 && counts[:from_empty] > 5 && counts[:groups] > 25 && counts[:refused] > 10
end
