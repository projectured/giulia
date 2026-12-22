load_helpers("NewServerUse")

# The definitions of the tests: one of each kind that a small merge can bring.
const KINDS = """
# group main.gl

const LIMIT = 100

struct State
    position::Int
end

function wrap(x::Int)
    return x + 1
end

function size(x::Int)
    return x
end

function size(x::Bool)
    return 1
end

function share(x::Int)
    requires(x > 0)
    return x
end

function area(x::Int)
    return x
end

function old(x::Int)
    return x
end

struct Color
    red::Int
end

function Base.:(==)(a::Color, b::Color)
    return a.red == b.red
end

function Base.length(a::Color)
    return a.red
end

# group shape.gl

function side(x::Int)
    return x
end

function edge(x::Int)
    return x
end
"""

make_function(name, value; first_line = "") = "function $name(x::Int)\n$first_line    return $value\nend"

"The name of each definition or group that a text can edit, its text with a value of an agent, and the slot of the conflict when two agents edit it."
const EDITS = [
    ("wrap", value -> make_function("wrap", "x + $value"), "wrap(Int)"),
    ("size(Int)", value -> make_function("size", "x + $value"), "size(Int)"),
    ("State", value -> "struct State\n    position::Int\n    speed$value::Int\nend", "State"),
    ("LIMIT", value -> "const LIMIT = $value", "LIMIT"),
    ("share", value -> make_function("share", "x"; first_line = "    requires(x > $value)\n"), "share(Int)"),
    ("==(Color, Color)", value -> "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red + $value\nend", "==(Color, Color)"),
    ("length", value -> "function Base.length(a::Color)\n    return a.red + $value\nend", "length(Color)"),
    ("shape.gl", value -> make_function("side", "x + $value") * "\n" * make_function("corner$value", "x"), "side(Int)"),
]

"""
Call a function with the commands of a server in the language. `ask` gives the answer of a command, `show` the text of a branch without the number of its
program, and `find_program` this number. With `collects`, a `collect` comes before each command.
"""
function with_commands(action; collects = false)
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            function ask(arguments...; input = "")
                collects && first(arguments) in ("merge", "branch", "set") && @test first(send("collect")) == 0
                return String(chomp(last(send(arguments...; input))))
            end
            read_text(branch) = last(send("show", branch))
            show(branch) = replace(read_text(branch), r"^# program \d+" => "")
            find_program(branch) = match(r"^# program (\d+)", read_text(branch))[1]
            action(ask, show, find_program)
        end
    end
end

find_conflicts(answer) = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"part\"", answer)]
is_good(answer) = !contains(answer, "\"conflicts\"") && !startswith(answer, "{\"error\"") && contains(answer, "\"errors\": []")

"Two agents edit each definition of `KINDS`, and then one takes those of the other one. A `collect` comes before each command that writes."
function merge_each_kind()
    with_commands(; collects = true) do ask, show, _
        ask("set", "main"; input = KINDS)
        foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol"))
        # A new function of an edit of a group goes into this group.
        set(branch, name, text) = ask("set", branch, (endswith(name, ".gl") ? (name,) : ())...; input = text)
        for (branch, value) in (("alice", 2), ("bob", 3)), (name, edit, _) in EDITS
            set(branch, name, edit(value))
        end
        ask("rename", "alice", "area", "surface"), ask("delete", "alice", "old")
        ask("rename", "bob", "area", "width"), ask("set", "bob"; input = make_function("old", "x + 3"))
        ask("set", "alice"; input = make_function("alone", "x")), ask("set", "carol"; input = make_function("alone_too", "x"))

        # Only Alice changed the definition. The program gets this edit, and nothing else.
        for (name, edit, _) in EDITS
            ask("branch", "one $name", "main"), ask("branch", "same $name", "main")
            set("same $name", name, edit(2))
            @test is_good(ask("merge", "alice", "one $name", "--only", name))
            @test show("one $name") == show("same $name") != show("main")
        end
        for (name, edit) in (("surface", branch -> ask("rename", branch, "area", "surface")), ("old", branch -> ask("delete", branch, "old")))
            ask("branch", "one $name", "main"), ask("branch", "same $name", "main"), edit("same $name")
            @test is_good(ask("merge", "alice", "one $name", "--only", name))
            @test show("one $name") == show("same $name") != show("main")
        end

        # Only Bob changed the definitions, or nobody did. The source has another program with an edit that does not come.
        names = [[name for (name, _, _) in EDITS]; "area"; "old"]
        for target in ("bob", "main")
            ask("branch", "to $target", target), ask("set", "to $target"; input = make_function("own", "x"))
            before = show("to $target")
            @test contains(ask("merge", "carol", "to $target", "--only", names...), "\"changes\": [], \"errors\": []")
            @test show("to $target") == before
        end

        # Both changed the definition. Alice's text decides about some of them, and Bob's about the others.
        ask("branch", "at once", "bob")
        numbers = ask("show", "bob", "--numbers")
        width = match(r"function (width[₀-₉]+)", numbers)[1]
        decisions = [(name, edit(isodd(index) ? 2 : 3), [slot]) for (index, (name, edit, slot)) in enumerate(EDITS)]
        push!(decisions, ("surface", make_function(replace(width, "width" => "surface"), "x"), ["width"]))
        for (name, text, slots) in decisions
            @test find_conflicts(ask("merge", "alice", "bob", "--only", name)) == slots
            @test is_good(ask("merge", "alice", "bob", "--only", name, "-"; input = text))
        end
        @test find_conflicts(ask("merge", "alice", "bob", "--only", "old")) == ["old(Int)"]
        @test is_good(ask("merge", "alice", "bob", "old", "--only", "old"))
        @test !contains(show("bob"), "function old(") && !contains(show("bob"), "alone")

        # The small merges and then the full one give the same program as one full merge with the same decisions.
        @test is_good(ask("merge", "alice", "bob"))
        @test is_good(ask("merge", "alice", "at once", "old", "-"; input = join((text for (_, text, _) in decisions), "\n")))
        @test show("bob") == show("at once") && contains(show("bob"), "function alone(")
    end
end

@testset "a merge of single definitions" begin
    @testset "each kind of definition" begin
        merge_each_kind()
    end

    @testset "a later merge starts from what came" begin
        for collects in (false, true)
            with_commands(; collects) do ask, show, find_program
                make_wrap(value) = make_function("wrap", "x + $value")
                # Bob takes a new function of Carol. The next merge of the two brings no second one.
                ask("set", "main"; input = make_wrap(1)), ask("branch", "carol", "main"), ask("branch", "bob", "main")
                ask("set", "carol"; input = make_function("clamp_low", "x")), ask("set", "bob"; input = make_function("own", "x"))
                @test is_good(ask("merge", "carol", "bob", "--only", "clamp_low")) && is_good(ask("merge", "carol", "bob"))
                @test count("function clamp_low", show("bob")) == 1
                # Alice gives her fix to the library, which can then go on. Her next merge asks nothing.
                ask("branch", "library", "main"), ask("branch", "alice", "main"), ask("set", "alice"; input = make_wrap(2))
                ask("set", "alice"; input = make_function("own", "x"))
                @test is_good(ask("merge", "alice", "library", "--only", "wrap")) && !contains(show("library"), "own")
                ask("branch", "alice-2", "alice")
                @test is_good(ask("merge", "library", "alice")) && contains(show("alice"), "x + 2")
                ask("set", "library"; input = make_wrap(3))
                @test is_good(ask("merge", "library", "alice-2")) && contains(show("alice-2"), "x + 3") && contains(show("alice-2"), "own")
                # A definition that came already does not come again, and the program stays.
                @test is_good(ask("merge", "alice", "library", "--only", "own"))
                number = find_program("library")
                @test contains(ask("merge", "alice", "library", "--only", "own"), "{\"program\": $number, \"changes\": []")

                # The library does not have the program from which Dan takes `wrap`, so the merge must search behind it.
                ask("branch", "dan", "main"), ask("branch", "base", "main"), ask("set", "base"; input = make_wrap(4)), ask("branch", "eve", "base")
                ask("set", "eve"; input = make_function("other", "x")), ask("branch", "eve-old", "eve"), ask("set", "base"; input = make_wrap(5))
                collects || ask("delete-branch", "eve-old")
                @test is_good(ask("merge", "eve", "dan", "--only", "wrap")) && contains(show("dan"), "x + 4")
                @test is_good(ask("merge", "base", "eve"))
                collects && ask("delete-branch", "eve-old")
                @test is_good(ask("merge", "base", "dan")) && contains(show("dan"), "x + 5") && !contains(show("dan"), "other")

                # Hal has the version of Fay from Gil, whose branch goes away. The next merge starts from the program of Fay.
                foreach(name -> ask("branch", name, "main"), ("fay", "gil", "hal"))
                ask("set", "fay"; input = make_wrap(6)), ask("merge", "fay", "gil", "--only", "wrap"), ask("merge", "gil", "hal", "--only", "wrap")
                ask("delete-branch", "gil"), ask("set", "fay"; input = make_wrap(7))
                @test is_good(ask("merge", "fay", "hal")) && contains(show("hal"), "x + 7")

                # Each of more than 64 definitions has a start of its own.
                make_sizes(value) = join(("const SIZE_$index = $(value + index)" for index in 1:70), "\n")
                ask("set", "main", "size.gl"; input = make_sizes(0)), ask("branch", "ivy", "main"), ask("branch", "jon", "main")
                ask("set", "ivy"; input = make_sizes(100))
                @test is_good(ask("merge", "ivy", "jon", "--only", "size.gl"))
                ask("set", "ivy"; input = make_sizes(200))
                @test is_good(ask("merge", "ivy", "jon")) && show("jon") == show("ivy")
            end
        end
    end

    @testset "what a definition uses, and its names" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = "const LIMIT = 9"), ask("branch", "alice", "main"), ask("branch", "bob", "main")
            ask("set", "alice", "shape.gl"; input = "struct Row\n    width::Int\nend\nfunction Row(x::Bool)\n    return Row(1)\nend\n" *
                                                    make_function("clamp_low", "x") * "\n" * make_function("wrap", "clamp_low(x) + LIMIT"))
            ask("set", "alice", "other.gl"; input = "function wrap(row::Row)\n    return row.width\nend")
            # A method brings its function and its group, and an error names what is missing. The group has only what came.
            @test contains(ask("merge", "alice", "bob", "--only", "wrap(Int)"), r"\"errors\": \[\{[^]]*clamp_low")
            @test replace(show("bob"), r"[₀-₉]+" => "") == replace(chomp(show("main")), "main.gl" => "main.gl, shape.gl"; count = 1) * "\n\n# group shape.gl\n\n" *
                                                          make_function("wrap", "clamp_low(x) + LIMIT") * "\n"
            # Alice gives another name to the function that did not come. This is no question for Bob.
            ask("rename", "alice", "clamp_low", "raise")
            @test is_good(ask("merge", "alice", "bob", "--only", "raise")) && contains(show("bob"), "return raise(x) + LIMIT")
            # A method of a struct brings the struct with its fields, and a struct brings its methods.
            foreach(name -> ask("branch", name, "main"), ("dan", "eve", "finn"))
            @test is_good(ask("merge", "alice", "dan", "--only", "Row(Bool)")) && is_good(ask("merge", "alice", "eve", "--only", "Row"))
            @test show("dan") == show("eve") && contains(show("eve"), "width::Int") && contains(show("eve"), "function Row(x::Bool)")
            # A method of a function of the language brings its group, and not the function, which each program has.
            ask("set", "alice", "color.gl"; input = "struct Color\n    red::Int\nend\nfunction Base.length(color::Color)\n    return color.red\nend\n" *
                                                    "function Base.length(row::Row)\n    return row.width\nend")
            ask("branch", "hugo", "main")
            @test ask("merge", "alice", "hugo", "--only", "length") ==
                  "{\"error\": \"more than one thing has the name length: length(Color), length(Row); write its types too\"}"
            @test contains(ask("merge", "alice", "hugo", "--only", "length(Color)"), "Color") && contains(show("hugo"), "# group color.gl\n\nfunction Base.length(")
            @test is_good(ask("merge", "alice", "hugo", "--only", "Color")) && contains(show("hugo"), "function Base.length(color::Color)")
            @test !contains(show("hugo"), "row::Row")
            # A group has only the methods that stand in it.
            @test is_good(ask("merge", "alice", "finn", "--only", "shape.gl"))
            @test contains(show("finn"), "function wrap(x::Int)") && !contains(show("finn"), "row::Row")

            @test ask("merge", "alice", "bob", "--only", "Row.width") == "{\"error\": \"Row.width is a field; it comes only with its struct\"}"
            ask("set", "bob"; input = make_function("own", "x"))
            @test all(name -> ask("merge", "alice", "bob", "--only", name) == "{\"error\": \"the branch alice has no $name\"}", ("own", "none", "wrap(Bool)", "none.gl"))
            ask("branch", "gwen", "main"), ask("set", "gwen"; input = make_function("wrap", "x")), ask("merge", "gwen", "alice")
            @test contains(ask("merge", "alice", "bob", "--only", "wrap"), r"^\{\"error\": \"more than one thing has the name wrap: wrap[₀-₉]+, wrap[₀-₉]+; write its number too\"\}$")
            # The name of a thing that both have, and that the source deleted, means the thing of the target.
            ask("delete", "alice", "LIMIT")
            @test contains(ask("merge", "alice", "bob", "--only", "LIMIT"), r"\"changes\": \[\{\"slot\": \"LIMIT[₀-₉]+\", \"change\": \"removed\"\}\]")
            @test ask("merge", "alice", "bob", "--only") == ask("merge", "alice", "bob", "--only", "-") == chomp(Giulia.USAGE)
        end
    end
end
