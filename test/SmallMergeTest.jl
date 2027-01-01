load_helpers("NewServerUse", "SmallMergeUse")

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

function guard(x::Int)
    keeps(!writes)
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

struct Row{T}
    items::Vector{T}
    size::Int
end

function Row{T}(size::Int) where {T}
    return Row{T}(T[], size)
end

function get_first(items::Vector{T}) where {T}
    return items[1]
end

maintains(Color, color -> color.red > 0)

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
    ("guard", value -> make_function("guard", "x"; first_line = "    keeps($(value == 2 ? "ends" : "!throws"))\n"), "guard(Int)"),
    ("==(Color, Color)", value -> "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red + $value\nend", "==(Color, Color)"),
    ("length", value -> "function Base.length(a::Color)\n    return a.red + $value\nend", "length(Color)"),
    ("Row{#1}(Int)", value -> "function Row{T}(size::Int) where {T}\n    return Row{T}(T[], size + $value)\nend", "Row{#1}(Int)"),
    ("get_first", value -> "function get_first(items::Vector{T}) where {T}\n    return items[$value]\nend", "get_first(Vector)"),
    ("maintains", value -> "maintains(Color, color -> color.red > $value)", "maintains(Color)"),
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

        # `--known` brings each edit of what both have: all but two new functions and one that went away, which the answer names.
        ask("branch", "known", "main"), ask("branch", "moved", "alice"), ask("move", "moved", "edge", "main.gl"), ask("rename", "moved", "State.position", "place")
        answer = ask("merge", "moved", "known", "--known")
        @test is_good(answer) && read_report(answer) == make_report(; deleted = ["old(Int)"], still_open = 3)
        list_definitions(branch, removed...) = filter(text -> !any(name -> startswith(text, "function $name("), removed), split(strip(show(branch)), "\n\n"))
        @test list_definitions("known", "old") == list_definitions("moved", "corner2", "alone") != list_definitions("alice", "corner2", "alone")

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
                @test contains(ask("merge", "alice", "library", "--only", "own"), "\"changes\": []") && find_program("library") == number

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

                # Kim and Lea take a version of Fay, and Kim goes back to the old text. This is an edit that Lea does not have.
                foreach(name -> ask("branch", name, "main"), ("kim", "lea")), foreach(name -> ask("merge", "fay", name, "--only", "wrap"), ("kim", "lea"))
                ask("set", "kim"; input = make_wrap(1)), ask("merge", "kim", "lea", "--known")
                @test contains(show("lea"), "x + 1")

                # Otto gets an edit of a method of Nora, and Pia gets the method from Otto. She has all that Nora has, also the function of the method. So a merge has
                # nothing to say, and another name of the function is no question.
                ask("branch", "nora", "main"), ask("branch", "pia", "main"), ask("set", "nora"; input = make_function("slim", "x")), ask("branch", "otto", "nora")
                ask("set", "pia"; input = make_function("other", "x")), ask("merge", "pia", "nora")
                ask("set", "nora"; input = make_function("slim", "x + 1"))
                @test is_good(ask("merge", "nora", "otto", "--known")) && is_good(ask("merge", "otto", "pia", "--only", "slim"))
                number = find_program("pia")
                ask("branch", "pia-2", "pia")
                @test contains(ask("merge", "nora", "pia", "--known"), "\"changes\": []") && find_program("pia") == number
                ask("rename", "nora", "slim", "lean")
                @test is_good(ask("merge", "nora", "pia-2", "--known")) && contains(show("pia-2"), "function lean(")
                # The same when a method went away.
                foreach(name -> ask("branch", name, "main"), ("nora-2", "pia-3"))
                ask("set", "nora-2"; input = make_function("thin", "x") * "\nfunction thin(x::Bool)\n    return x\nend"), ask("branch", "otto-2", "nora-2")
                ask("set", "pia-3"; input = make_function("other", "x")), ask("merge", "pia-3", "nora-2"), ask("delete", "nora-2", "thin(Bool)")
                @test is_good(ask("merge", "nora-2", "otto-2", "--only", "thin(Bool)")) && is_good(ask("merge", "otto-2", "pia-3", "--only", "thin"))
                ask("rename", "nora-2", "thin", "narrow")
                @test is_good(ask("merge", "nora-2", "pia-3", "--known")) && contains(show("pia-3"), "function narrow(")

                # Quin gives a function another name and edits its method. Rose takes only the method, so the name comes with the next merge.
                ask("branch", "quin", "main"), ask("branch", "rose", "main"), ask("rename", "quin", "wrap", "fold"), ask("set", "quin"; input = make_function("fold", "x + 9"))
                @test is_good(ask("merge", "quin", "rose", "--only", "fold(Int)")) && contains(show("rose"), "function wrap(x::Int)\n    return x + 9")
                @test is_good(ask("merge", "quin", "rose")) && contains(show("rose"), "function fold(x::Int)\n    return x + 9")

                # Each of more than 64 definitions has a start of its own.
                make_sizes(value) = join(("const SIZE_$index = $(value + index)" for index in 1:70), "\n")
                ask("set", "main", "size.gl"; input = make_sizes(0)), ask("branch", "ivy", "main"), ask("branch", "jon", "main")
                ask("set", "ivy"; input = make_sizes(100))
                @test is_good(ask("merge", "ivy", "jon", "--only", "size.gl", "--all"))
                ask("set", "ivy"; input = make_sizes(200))
                @test is_good(ask("merge", "ivy", "jon")) && show("jon") == show("ivy")
            end
        end
    end

    @testset "the set of a function comes with the function, and the answer names it also when it goes away" begin
        with_commands() do ask, show, _
            method, other_method = make_function("area", "x"), "function area(x::Bool)\n    return 1\nend"
            ask("set", "main"; input = "keeps(area, ends)\n\n$method"), foreach(branch -> ask("branch", branch, "main"), ("alice", "bob", "carol", "dan"))
            ask("set", "alice"; input = "keeps(area, ends, !writes)\n\n$other_method")
            # A method alone brings no set.
            @test is_good(ask("merge", "alice", "bob", "--only", "area(Bool)")) && contains(show("bob"), "keeps(area, ends)\n") && contains(show("bob"), "x::Bool")
            answer = ask("merge", "alice", "bob", "--only", "area")
            @test is_good(answer) && contains(answer, "{\"definition\": \"area\", \"result\": \"from alice\"}") && contains(show("bob"), "keeps(area, ends, !writes)\n")
            ask("set", "carol"; input = "function area end")
            answer = ask("merge", "carol", "dan", "--only", "area")
            @test is_good(answer) && contains(answer, "{\"definition\": \"area\", \"result\": \"from carol\"}") && !contains(show("dan"), "keeps")
            # Both sides changed the set, and the text decides.
            @test find_conflicts(ask("merge", "alice", "carol", "--only", "area")) == ["area"]
            @test is_good(ask("merge", "alice", "carol", "--only", "area", "-"; input = "keeps(area, !writes)")) && contains(show("carol"), "keeps(area, !writes)\n")
        end
    end

    @testset "a method that one side deleted and wrote again" begin
        with_commands() do ask, show, _
            write_again(branch, value) = (ask("delete", branch, "f(Int)"); ask("set", branch; input = make_function("f", value)))
            merge_method(source, target, words...; input = "") = ask("merge", source, target, "--only", "f(Int)", words...; input)
            find_result(answer) = match(r"^\{\"program\": \d+, \"only\": \[\{\"definition\": \"f\(Int\)\", \"result\": \"([^\"]*)\"\}\], ", answer)[1]
            ask("set", "main"; input = make_function("f", "x") * "\n" * make_function("use", "f(x)"))
            foreach(name -> ask("branch", name, "main"), ("alice", "bob", "carol", "dan", "eve", "fred"))
            # The method of the source comes, and the old one with the same types goes away. A later full merge has nothing more to say.
            write_again("alice", "x"), write_again("bob", "x + 1")
            for source in ("alice", "bob")
                ask("branch", "to-$source", "main")
                @test find_result(merge_method(source, "to-$source")) == "from $source"
                @test is_good(ask("merge", source, "to-$source")) && show("to-$source") == show(source)
            end
            # The target changed the old method. This is a question, and the later merge does not ask it again. With `--replace`, there is no question.
            ask("set", "carol"; input = make_function("f", "x + 2")), ask("branch", "carol-2", "carol")
            @test find_conflicts(merge_method("bob", "carol")) == ["f(Int)"]
            @test find_result(merge_method("bob", "carol", "-"; input = make_function("f", "x + 2"))) == "from the text"
            @test is_good(ask("merge", "bob", "carol")) && contains(show("carol"), "x + 2") && count("function f(", show("carol")) == 1
            @test find_result(merge_method("bob", "carol-2", "--replace")) == "from bob" && show("carol-2") == show("bob")
            # Both sides wrote the method again with one text.
            write_again("dan", "x + 1")
            @test find_result(merge_method("bob", "dan")) == "the same in both"
            @test is_good(ask("merge", "bob", "dan")) && show("dan") == show("bob")
            # The target has the method that the source uses, with another text and under another number. So it is not missing.
            ask("set", "bob"; input = make_function("use", "f(x) + 1"))
            @test read_report(ask("merge", "bob", "eve", "--only", "use")) == make_report(; only = ["use(Int)" => "from bob"], differ = ["f(Int)" => ["use(Int)"]], still_open = 2)
            # Only after the struct came, the two methods have the same types. The later merge compares both.
            ask("set", "fred"; input = "function h(x::Box)\n    return 1\nend"), ask("branch", "gwen-2", "fred"), ask("delete", "fred", "h(Box)")
            ask("set", "fred"; input = "struct Box\n    size::Int\nend\nfunction h(x::Box)\n    return 1\nend")
            @test is_good(ask("merge", "fred", "gwen-2", "--only", "h(Box)", "Box")) && is_good(ask("merge", "fred", "gwen-2")) && show("gwen-2") == show("fred")
            # The same with another text in the target. The agent decides, and the later merge does not ask again.
            write_size(value) = "function f(x::Box)\n    return $value\nend"
            ask("set", "fred"; input = write_size(1)), ask("set", "eve"; input = write_size(2))
            @test find_conflicts(ask("merge", "fred", "eve", "--only", "f(Box)", "Box")) == ["f(Box)"]
            @test is_good(ask("merge", "fred", "eve", "--only", "f(Box)", "Box", "-"; input = write_size(3)))
            @test is_good(ask("merge", "fred", "eve")) && contains(show("eve"), write_size(3))
            # A `bind` gives the method of the source other types, and the decision writes a new method with them.
            ask("set", "fred"; input = "struct Tray\nend"), ask("branch", "hal", "fred"), ask("bind", "fred", "Box", "Tray"), ask("set", "hal"; input = write_size(2))
            write_tray = replace(write_size(3), "Box" => "Tray")
            @test find_conflicts(ask("merge", "fred", "hal", "--only", "f")) == ["f(Box)"]
            @test is_good(ask("merge", "fred", "hal", "f(Box)", "--only", "f", "-"; input = write_tray))
            @test is_good(ask("merge", "fred", "hal")) && contains(show("hal"), write_tray)
            # Two conflicts have one slot: the source changed both methods, the target deleted both, and a new name there gives both the same types.
            ask("branch", "nora", "main")
            ask("set", "nora"; input = "struct Lid\nend\nfunction close(x::Lid)\n    return 1\nend\nfunction close(h::Cap)\n    return 2\nend"), ask("branch", "gina", "nora")
            ask("set", "nora"; input = "function close(x::Lid)\n    return 5\nend\nfunction close(h::Cap)\n    return 6\nend")
            ask("delete", "gina", "close(Lid)"), ask("delete", "gina", "close(Cap)"), ask("rename", "gina", "Lid", "Cap")
            answer = ask("merge", "nora", "gina")
            @test find_conflicts(answer) == ["close(Cap)", "close(Cap)"]
            @test contains(answer, "\"note\": \"2 conflicts have the slot close(Cap); write close(Cap) in the command once for each one that must go away\"")
            @test find_conflicts(ask("merge", "nora", "gina", "close(Cap)")) == ["close(Cap)"]
            @test is_good(ask("merge", "nora", "gina", "close(Cap)", "close(Cap)")) && !contains(show("gina"), "function close(")
            # The source also deleted the struct, so its new method has an open name. It gets the struct of the target, and only then the two methods have the same types. The
            # merge compares both: it asks only when both sides changed the method, and a later full merge keeps the method and does not ask again.
            write_case(value) = "function g(x::Case)\n    return $value\nend"
            has_only(branch, value) = contains(replace(show(branch), r"Case\S*\)" => "Case)"), write_case(value)) && count("function g(", show(branch)) == 1
            ask("set", "main"; input = "struct Case\nend\n" * write_case(1)), foreach(name -> ask("branch", name, "main"), ("ivy", "jon", "kim", "leo"))
            foreach(name -> ask("delete", "ivy", name), ("g(Case)", "Case"))
            for (value, target) in ((1, "jon"), (2, "kim"))
                ask("set", "ivy"; input = write_case(value))
                @test is_good(ask("merge", "ivy", target, "--only", "g(Case)")) && has_only(target, value)
                @test isempty(find_conflicts(ask("merge", "ivy", target))) && has_only(target, value)
            end
            ask("set", "leo"; input = write_case(3)), ask("branch", "leo-2", "leo")
            @test find_conflicts(ask("merge", "ivy", "leo", "--only", "g(Case)")) == ["g(Case)"]
            @test contains(ask("merge", "ivy", "leo", "--only", "g(Case)", "-"; input = write_case(4)), "\"result\": \"from the text\"")
            @test isempty(find_conflicts(ask("merge", "ivy", "leo"))) && has_only("leo", 4)
            @test is_good(ask("merge", "ivy", "leo-2", "--only", "g(Case)", "--replace")) && isempty(find_conflicts(ask("merge", "ivy", "leo-2"))) && has_only("leo-2", 2)
        end
    end

    @testset "a group that holds a definition only in one program" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = "struct Box\n    size::Int\nend\n" * make_function("f", "x"))
            ask("set", "main", "other.gl"; input = "function f(x::Bool)\n    return x\nend"), foreach(name -> ask("branch", name, "main"), ("alice", "bob", "carol", "dan"))
            # The struct stands in another group of the source, and it has a new field there. The field comes too, with its name.
            ask("move", "alice", "Box", "other.gl"), ask("set", "alice"; input = "struct Box\n    size::Int\n    depth::Int\nend")
            for (target, options) in (("main", ()), ("bob", ("--replace",)))
                @test is_good(ask("merge", "alice", target, "--only", "main.gl", options...)) && show(target) == show("alice")
            end
            # The source deleted a function, and one of its methods stands in another group. The function goes away with its last method.
            ask("delete", "carol", "f")
            @test is_good(ask("merge", "carol", "dan", "--only", "main.gl")) && contains(show("dan"), "function f(x::Bool)")
            @test is_good(ask("merge", "carol", "dan")) && show("dan") == show("carol")
        end
    end

    @testset "an open name in the body and in the conditions of a method" begin
        with_commands() do ask, _, _
            # The source has the function that the open name means. Each method comes with this function in its use, so the answer names what is missing.
            texts = ["b(Int)" => make_function("b", "size_of(x)"), "c(Int)" => make_function("c", "x"; first_line = "    requires(size_of(x) > 0)\n")]
            ask("set", "main"; input = join(last.(texts), "\n")), ask("branch", "alice", "main"), ask("set", "alice"; input = make_function("size_of", "x"))
            for (place, (slot, _)) in enumerate(texts)
                @test read_report(ask("merge", "alice", "main", "--only", slot)) ==
                      make_report(; only = [slot => "from alice"], missing_things = ["size_of(Int)" => [slot]], with_used = 1, still_open = 3 - place)
            end
        end
    end

    @testset "a struct with a field that another struct of the target has" begin
        with_commands() do ask, show, _
            make_struct(name) = "struct $name\n    size::Int\nend"
            make_reader(name, field = "size") = "function read(value::$name)\n    return value.$field\nend"
            ask("set", "main"; input = make_struct("Box") * "\n" * make_reader("Box")), ask("branch", "alice", "main"), ask("delete", "alice", "Box")
            field = match(r"size[₀-₉]+", show("alice")).match
            ask("set", "alice"; input = replace(make_struct("Bag"), "size" => field) * "\n" * make_reader("Bag", field))
            foreach(name -> ask("branch", name, "main"), ("bob", "carol"))
            answer = ask("merge", "alice", "bob", "--only", "Bag", "read")
            @test contains(answer, "\"conflicts\": [{\"slot\": \"Bag.size\", \"part\": \"struct\", \"from\": \"struct Bag\\n    size::Int\\nend\", \"into\": \"struct Box\\n    size::Int\\nend\"}]")
            @test is_good(ask("merge", "alice", "bob", "--only", "Bag", "read", "-"; input = make_struct("Bag") * "\n" * make_reader("Bag")))
            @test all(name -> contains(show("bob"), make_struct(name)) && contains(show("bob"), make_reader(name)), ("Bag", "Box"))
            # The merge of the method alone brings no struct, so it has no question.
            @test contains(ask("merge", "alice", "carol", "--only", "read"), r"\"message\": \"Bag[₀-₉]+ was deleted\"")
        end
    end

    @testset "a name that means two things" begin
        with_commands() do ask, show, _
            make_call(name) = make_function("f", "$name()")
            make_value(name) = "function $name()\n    return 1\nend"
            ask("set", "main"; input = join((make_call("g"), make_value("u"), make_value("v")), "\n")), foreach(name -> ask("branch", name, "main"), ("alice", "bob", "carol", "dan"))
            # The open name `g` gets another function in each branch, because one agent renames a function and the other one writes a new one. The small merge does not
            # bring the new name of the source, and it asks as a full merge does.
            ask("rename", "alice", "u", "g"), ask("set", "bob"; input = make_value("g"))
            @test find_conflicts(ask("merge", "alice", "bob", "--only", "f")) == find_conflicts(ask("merge", "alice", "bob")) == ["f(Int)"]
            # Each agent gives the call a function, and one function then gets the open name in the target.
            ask("set", "carol"; input = make_call("u")), ask("set", "dan"; input = make_call("v")), ask("rename", "dan", "u", "g")
            @test find_conflicts(ask("merge", "carol", "dan", "--only", "f")) == find_conflicts(ask("merge", "carol", "dan")) == ["f(Int)"]
            # A condition asks as a body does. When each side has the function of another one of two open names, there is no question.
            ask("set", "main"; input = make_function("c", "x"; first_line = "    requires(low() < high())\n")), foreach(name -> ask("branch", name, "main"), ("erin", "finn", "gina"))
            foreach((branch, name) -> ask("set", branch; input = make_value(name)), ("erin", "finn", "gina"), ("low", "low", "high"))
            @test find_conflicts(ask("merge", "erin", "finn", "--only", "c")) == find_conflicts(ask("merge", "erin", "finn")) == ["c(Int)"]
            answer = ask("merge", "erin", "gina")
            @test isempty(find_conflicts(answer)) && !contains(answer, "{\"slot\": \"c(Int)\", \"line\"")
        end
    end

    @testset "an error in a condition of the merged definition" begin
        with_commands() do ask, show, _
            ask("branch", "alice", "main"), ask("set", "main"; input = "struct A\nend")
            ask("set", "alice"; input = "function i(x::Int)\n    declares(throws(A{Vector{Int}}))\n    return isless(x, 1)\nend")
            # The open name gets its struct in the merge, so the definition is not the one of the source.
            @test read_report(ask("merge", "alice", "main", "--only", "i")) == make_report(; only = ["i(Int)" => "from both"])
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
            @test ask("merge", "alice", "bob", "--only") == ask("merge", "alice", "bob", "--only", "-") == chomp(Giulia.write_usage("merge"))
        end
    end
end

make_test(name, value) = "function test_$name()\n    return $value\nend"

@testset "the answer of a small merge" begin
    @testset "what comes and what is missing" begin
        with_commands() do ask, show, _
            # The library has `wrap` and `size`. Alice's program uses them, and Bob takes two functions of her program without the rest of it.
            ask("set", "main", "library.gl"; input = make_function("wrap", "x + 1") * "\n" * make_function("size", "x"))
            foreach(name -> ask("branch", name, "main"), ("library", "alice", "bob"))
            ask("set", "alice", "row.gl"; input = "struct Row\n    width::Int\nend\nconst LIMIT = 7\n" * make_function("clamp_low", "x + LIMIT") * "\n" *
                                                  "function clamp_low(x::Bool)\n    return 0\nend\n" * make_function("draw", "clamp_low(x) + size(x) + wrap(x)") * "\n" *
                                                  "function make_row(x::Int)\n    return Row(draw(x))\nend\n" * make_function("rest", "x") * "\n" *
                                                  make_test("draw", "make_row(1).width > 0") * "\n" * make_test("rest", "rest(1) == 1"))
            ask("set", "alice"; input = make_function("size", "x + 0")), ask("set", "alice"; input = make_function("wrap", "x + 2"))
            answer = ask("merge", "alice", "bob", "--only", "make_row", "draw")
            @test read_report(answer) == make_report(; only = ["draw(Int)" => "from alice", "make_row(Int)" => "from alice"],
                                                     missing_things = ["Row" => ["make_row(Int)"], "clamp_low(Int)" => ["draw(Int)"]], with_used = 3,
                                                     differ = ["size(Int)" => ["draw(Int)"], "wrap(Int)" => ["draw(Int)"]], source_tests = ["test_draw()"], still_open = 9)
            # A definition that uses only a field needs its struct too.
            ask("branch", "gwen", "main")
            @test read_report(ask("merge", "alice", "gwen", "--only", "test_draw")) ==
                  make_report(; only = ["test_draw()" => "from alice"], missing_things = ["Row" => ["test_draw()"], "make_row(Int)" => ["test_draw()"]], with_used = 5, still_open = 10)
            # The option brings what is missing, as many definitions as the answer said, and nothing else.
            answer = ask("merge", "alice", "bob", "--only", "make_row", "draw", "--with-used")
            @test is_good(answer) && read_report(answer) ==
                  make_report(; only = ["draw(Int)" => "the same in both", "make_row(Int)" => "the same in both"],
                              differ = ["size(Int)" => ["draw(Int)"], "wrap(Int)" => ["draw(Int)"]], source_tests = ["test_draw()"], still_open = 6)
            @test [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\", \"change\": \"added\"", answer)] == ["LIMIT", "Row", "clamp_low(Int)"]
            # The fix of the function of the library goes from the program into the library without another thing, and comes back without a question.
            answer = ask("merge", "alice", "library", "--only", "wrap")
            @test is_good(answer) && read_report(answer) == make_report(; only = ["wrap(Int)" => "from alice"], source_tests = ["test_draw()"], still_open = 10)
            @test show("library") == replace(show("main"), "x + 1" => "x + 2")
            @test is_good(ask("merge", "library", "alice"))
            # With `--known`, no new definition comes, and the answer names the new methods of the known functions.
            answer = ask("merge", "alice", "bob", "--known")
            @test is_good(answer) && read_report(answer) == make_report(; source_tests = ["test_draw()"], new_methods = ["clamp_low(Bool)"], still_open = 4)
            @test contains(show("bob"), "x + 2") && contains(show("bob"), "x + 0") && !contains(show("bob"), "rest")
            # A new name, another place and another condition of what did not come are open edits, and a used function differs by its condition alone.
            ask("branch", "carol", "main"), ask("branch", "dan", "main"), ask("set", "carol"; input = make_function("wrap", "size(x)")), ask("rename", "carol", "library.gl", "shelf.gl")
            ask("set", "carol"; input = make_function("size", "x"; first_line = "    requires(x > 0)\n"))
            ask("branch", "eve", "main"), ask("branch", "finn", "main"), ask("set", "eve", "row.gl"; input = make_function("other", "x")), ask("move", "eve", "size", "row.gl")
            @test read_report(ask("merge", "eve", "finn", "--only", "other")) == make_report(; only = ["other(Int)" => "from eve"], still_open = 1)
            @test read_report(ask("merge", "carol", "dan", "--only", "wrap")) == make_report(; only = ["wrap(Int)" => "from carol"], differ = ["size(Int)" => ["wrap(Int)"]], still_open = 2)
            ask("delete", "alice", "size"), ask("set", "alice"; input = make_function("draw", "rest(x)"))
            @test read_report(ask("merge", "alice", "bob", "--known")) ==
                  make_report(; missing_things = ["rest(Int)" => ["draw(Int)"]], source_tests = ["test_draw()"], new_methods = ["clamp_low(Bool)"], deleted = ["size(Int)"], still_open = 5)
            ask("set", "alice"; input = make_function("draw", "rest(x) + 1"))
            answer = ask("merge", "alice", "bob", "--known", "--with-used")
            @test is_good(answer) && read_report(answer) ==
                  make_report(; source_tests = ["test_draw()", "test_rest()"], new_methods = ["clamp_low(Bool)"], deleted = ["size(Int)"], still_open = 4)
            # The tests come as each other definition. Then the full merge has only the rest.
            @test is_good(ask("merge", "alice", "bob", "--only", "test_draw", "test_rest")) && contains(show("bob"), "function size(")
            @test is_good(ask("merge", "alice", "bob")) && show("bob") == show("alice")
        end
    end

    @testset "the methods and the fields that a definition uses" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = "struct State\n    position::Int\nend\n" * make_function("size", "x")), ask("branch", "alice", "main")
            # Each definition with what is missing without it, and how many definitions `--with-used` brings.
            cases = [("pick", "function pick(x::Any)\n    return size(x)\nend", ["size(Bool)", "size(String)"], 2),
                     ("choose", "function choose(x::Bool)\n    return size(x)\nend", ["size(Bool)"], 1),
                     ("wrap", make_function("wrap", "add(x)"), ["add(Int, Int)"], 2),
                     ("add", "function add(x::Int, y::Int = double(x))\n    return x + y\nend", ["double(Int)"], 1),
                     ("frame", make_function("frame", "label(x) + label(x; width = 2)"), ["label(Int)"], 3),
                     ("label", "function label(x::Int; width::Int = double(3))\n    return size(true) + width\nend", ["double(Int)", "size(Bool)"], 2),
                     ("scale", "function scale(x::Int; by::Int, more::Int = size(true))\n    return double(x) * by + more\nend", ["double(Int)", "size(Bool)"], 2),
                     ("paint", "function paint(x::Any)\n    return tint(x; by = 2)\nend", ["tint(Bool)", "tint(Int)"], 2),
                     ("force", "function force(x::Any)\n    return invoke(size, Tuple{Bool}, x)\nend", ["size(Bool)"], 1),
                     ("use", make_function("use", "double(true)"), ["double"], 1),
                     ("move", "function move(state::State)\n    return state.position + state.speed\nend", ["State.speed"], 0)]
            others = "function size(x::Bool)\n    return 1\nend\nfunction size(x::String)\n    return 2\nend\n" * make_function("double", "x + x") *
                     "\nfunction tint(x::Int; by::Int)\n    return by\nend\nfunction tint(x::Bool; by::Int = 1)\n    return 2\nend\n" *
                     "struct State\n    position::Int\n    speed::Int\nend\n"
            ask("set", "alice"; input = others * join((text for (_, text, _, _) in cases), "\n"))
            for (name, _, names, with_used) in cases
                ask("branch", name, "main")
                slot = match(r"\"definition\": \"([^\"]*)", ask("merge", "alice", name, "--only", name))[1]
                answer = ask("merge", "alice", name, "--only", name)
                differ = name == "move" ? ["State" => [slot]] : []
                @test read_report(answer) == make_report(; only = [slot => "the same in both"], missing_things = [thing => [slot] for thing in names], with_used, differ, still_open = 16)
                answer = ask("merge", "alice", name, "--only", name, "--with-used")
                @test name == "move" ? contains(answer, "\"missing\": [{") : contains(answer, "\"missing\": [], ")
                @test length(findall("\"change\": \"added\"", answer)) == with_used
            end
            # The struct comes only by its name.
            @test is_good(ask("merge", "alice", "move", "--only", "State")) && contains(ask("merge", "alice", "move", "--only", "move"), "\"missing\": [], ")
        end
    end

    @testset "the methods of the language that a definition uses" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = "struct Color\n    red::Int\nend\nabstract type Shape end\nstruct Disk <: Shape\n    size::Int\nend")
            foreach(name -> ask("branch", name, "main"), ("alice", "bob", "carol"))
            ask("set", "alice"; input = "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend\nfunction Base.length(a::Color)\n    return a.red\nend\n" *
                                        "function Base.length(a::Shape)\n    return 5\nend\nfunction is_other(a::Color, b::Color)\n    return a != b\nend\n" *
                                        "function measure(x::Disk)\n    return length(x)\nend\n" * make_function("total", "length(Color(x))") * "\n" *
                                        make_test("other", "is_other(Color(1), Color(2))") * "\n" * make_test("total", "total(3) == 3") * "\n" *
                                        make_test("measure", "measure(Disk(2)) == 5"))
            # A definition that calls such a method needs it, also through `!=`, and the tests of such a method are found although no text names it.
            @test read_report(ask("merge", "alice", "bob", "--only", "is_other", "measure")) ==
                  make_report(; only = ["is_other(Color, Color)" => "from alice", "measure(Disk)" => "from alice"],
                              missing_things = ["==(Color, Color)" => ["is_other(Color, Color)"], "length(Shape)" => ["measure(Disk)"]],
                              source_tests = ["test_measure()", "test_other()"], still_open = 7)
            @test read_report(ask("merge", "alice", "carol", "--only", "length(Shape)", "==(Color, Color)")) ==
                  make_report(; only = ["==(Color, Color)" => "from alice", "length(Shape)" => "from alice"], source_tests = ["test_measure()", "test_other()"], still_open = 7)
            @test contains(ask("merge", "alice", "carol", "--only", "length(Color)"), "\"source_tests\": [\"test_total()\"], ")
            answer = ask("merge", "alice", "bob", "--only", "is_other", "measure", "--with-used")
            @test is_good(answer) && contains(answer, "\"missing\": [], ") && contains(show("bob"), "function Base.length(a::Shape)")
            # A closure is a part of its method, and a function as a value can need each of its methods.
            ask("set", "alice"; input = "function apply(action::Function, x::Any)\n    return action(x)::Int\nend\n" *
                                        "function hide(x::Int)\n    add = y::Int -> length(Color(y)) + total(y)\n    return add(x)\nend\n" *
                                        "function pass(x::Disk)\n    return apply(length, x) + apply(total, 1)\nend\n" * make_test("hide", "hide(1) == 2") * "\n" *
                                        make_test("pass", "pass(Disk(1)) == 6")), foreach(name -> ask("branch", name, "main"), ("dan", "eve", "finn"))
            @test read_report(ask("merge", "alice", "dan", "--only", "hide", "pass")) ==
                  make_report(; only = ["hide(Int)" => "from alice", "pass(Disk)" => "from alice"],
                              missing_things = ["apply(Function, Any)" => ["pass(Disk)"], "length(Color)" => ["hide(Int)", "pass(Disk)"], "length(Shape)" => ["pass(Disk)"],
                                                "total" => ["pass(Disk)"], "total(Int)" => ["hide(Int)", "pass(Disk)"]],
                              source_tests = ["test_hide()", "test_pass()"], with_used = 4, still_open = 12)
            @test contains(ask("merge", "alice", "eve", "--only", "length(Shape)"), "\"source_tests\": [\"test_measure()\", \"test_pass()\"], ")
            @test contains(ask("merge", "alice", "finn", "--only", "length(Color)"), "\"source_tests\": [\"test_hide()\", \"test_pass()\", \"test_total()\"], ")
            answer = ask("merge", "alice", "dan", "--only", "hide", "pass", "test_hide", "test_pass", "--with-used")
            @test is_good(answer) && contains(answer, "\"missing\": [], ") && contains(answer, "\"passed\": 2, \"problems\": []")
            # The code of a definition with a keyword without a default value never reaches the body.
            ask("set", "alice"; input = "function stretch(x::Disk; by::Int)\n    return length(x) * by\nend\n" * make_test("stretch", "stretch(Disk(1); by = 2) == 10"))
            ask("branch", "gwen", "main")
            @test contains(ask("merge", "alice", "gwen", "--only", "length(Shape)"), "\"source_tests\": [\"test_measure()\", \"test_pass()\", \"test_stretch()\"], ")
            # A method with a type parameter and a keyword needs what its body and its default value call.
            ask("set", "alice"; input = "function widen(x::T; by = total(1)) where {T}\n    return length(Color(by))\nend\nfunction use_widen(x::Int)\n    return widen(x; by = 2)\nend")
            ask("branch", "hana", "main")
            answer = ask("merge", "alice", "hana", "--only", "use_widen", "--with-used")
            @test is_good(answer) && contains(answer, "\"missing\": [], ") && all(text -> contains(show("hana"), text), ("function widen(", "function total(", "function Base.length(a::Color)"))
        end
    end

    @testset "what occurred to each named definition" begin
        with_commands() do ask, show, _
            names = ["both", "mine", "kept", "parts", "text", "gone", "ended", "lost", "away", "title"]
            ask("set", "main"; input = join((name == "parts" ? make_function("parts", "x"; first_line = "    requires(x > 0)\n") : make_function(name, "x") for name in names), "\n"))
            foreach(name -> ask("branch", name, "main"), ("alice", "bob"))
            edit(branch, edits...) = ask("set", branch; input = join((make_function(name, value) for (name, value) in edits), "\n"))
            edit("alice", "both" => "x + 1", "mine" => "x + 1", "text" => "x + 1", "lost" => "x + 1", "away" => "x + 1", "fresh" => "x")
            edit("bob", "both" => "x + 1", "kept" => "x + 2", "text" => "x + 2", "gone" => "x + 2", "away" => "x + 2", "own" => "x")
            ask("set", "alice"; input = make_function("parts", "x"; first_line = "    requires(x > 1)\n"))
            ask("set", "bob"; input = make_function("parts", "x + 2"; first_line = "    requires(x > 0)\n"))
            ask("rename", "alice", "title", "caption"), ask("delete", "alice", "ended"), ask("delete", "alice", "gone"), ask("delete", "bob", "lost")
            ask("branch", "carol", "bob")
            words = ["--only", "both", "mine", "kept", "parts", "text", "ended", "gone", "lost", "away", "caption", "fresh"]
            @test find_conflicts(ask("merge", "alice", "bob", words...)) == ["away(Int)", "gone(Int)", "lost(Int)", "text(Int)"]
            answer = ask("merge", "alice", "bob", "away", "gone", words..., "-"; input = make_function("text", "x + 3") * "\n" * make_function("lost", "x + 3"))
            @test is_good(answer) && read_report(answer) == make_report(; only = [
                "away(Int)" => "removed", "both(Int)" => "the same in both", "caption(Int)" => "from alice", "ended(Int)" => "alice deleted it", "fresh(Int)" => "from alice",
                "gone(Int)" => "alice deleted it", "kept(Int)" => "bob has a newer version", "lost(Int)" => "from the text", "mine(Int)" => "from alice",
                "parts(Int)" => "from both", "text(Int)" => "from the text"])

            # With `--replace`, the version of the source holds in each case, and only a definition that the source never had stays.
            answer = ask("merge", "alice", "carol", words..., "--replace")
            @test is_good(answer) && read_report(answer) == make_report(; only = [
                "away(Int)" => "from alice", "both(Int)" => "the same in both", "caption(Int)" => "from alice", "ended(Int)" => "alice deleted it", "fresh(Int)" => "from alice",
                "gone(Int)" => "alice deleted it", "kept(Int)" => "from alice", "lost(Int)" => "from alice", "mine(Int)" => "from alice",
                "parts(Int)" => "from alice", "text(Int)" => "from alice"])
            @test sort(split(show("carol"), "\n\n")) == sort([split(show("alice"), "\n\n"); make_function("own", "x")])
            # The programs are the same in these definitions, so `--replace` has nothing to do until the target has a newer version.
            @test is_good(ask("merge", "alice", "carol")) && contains(ask("merge", "alice", "carol", "--only", "kept", "--replace"), "\"changes\": []")
            edit("carol", "kept" => "x + 9")
            @test contains(ask("merge", "alice", "carol", "--only", "kept"), "\"result\": \"carol has a newer version\"") && contains(show("carol"), "x + 9")
            @test contains(ask("merge", "alice", "carol", "--only", "kept", "--replace"), "\"result\": \"from alice\"") && !contains(show("carol"), "x + 9")
        end
    end

    @testset "the `keeps` of a method is a part of its text" begin
        with_commands() do ask, show, _
            set_kept(branch, words) = ask("set", branch; input = make_function("size", "x"; first_line = "    keeps($words)\n"))
            ask("set", "main"; input = make_function("size", "x") * "\n" * make_function("wrap", "size(x)")), foreach(name -> ask("branch", name, "main"), ("alice", "bob", "carol"))
            ask("set", "alice"; input = "const Strict = restrictions(ends, !writes)"), ask("set", "alice"; input = make_function("wrap", "size(x) + 1")), set_kept("alice", "Strict")
            # A used method differs by its set alone, and this is an open edit beside the new constant.
            @test read_report(ask("merge", "alice", "bob", "--only", "wrap")) ==
                  make_report(; only = ["wrap(Int)" => "from alice"], differ = ["size(Int)" => ["wrap(Int)"]], still_open = 2)
            # The set that the method names is missing, and `--with-used` brings it.
            @test read_report(ask("merge", "alice", "carol", "--only", "size")) ==
                  make_report(; only = ["size(Int)" => "from alice"], missing_things = ["Strict" => ["size(Int)"]], still_open = 2)
            @test is_good(ask("merge", "alice", "carol", "--only", "size", "--with-used")) && contains(show("carol"), "const Strict = restrictions(ends, !writes)")
            # The target has a newer set, and `--replace` takes the one of the source.
            set_kept("carol", "ends")
            @test contains(ask("merge", "alice", "carol", "--only", "size"), "\"result\": \"carol has a newer version\"") && contains(show("carol"), "keeps(ends)")
            @test contains(ask("merge", "alice", "carol", "--only", "size", "--replace"), "\"result\": \"from alice\"") && contains(show("carol"), "keeps(Strict)")
        end
    end

    @testset "a merge without a conflict refuses a decision" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = make_function("wrap", "x")), ask("branch", "alice", "main")
            ask("set", "alice"; input = make_function("wrap", "x + 1")), ask("set", "main"; input = make_function("wrap", "x + 2"))
            @test find_conflicts(ask("merge", "alice", "main")) == ["wrap(Int)"]
            # Another agent decides the conflict in the other branch, before the decision of the first one comes.
            @test is_good(ask("merge", "main", "alice", "-"; input = make_function("wrap", "x + 3")))
            function check_refusal(reason, remedy, words...)
                before = show("main")
                expected = "{\"error\": \"$reason already, so there is no conflict to decide; $remedy\"}"
                @test ask("merge", "alice", "main", words..., "-"; input = make_function("wrap", "x + 4")) == expected
                @test ask("merge", "alice", "main", "wrap", words...) == expected && show("main") == before
            end
            check_refusal("alice has all edits of main", "send the merge without a text and without things that go away")
            @test is_good(ask("merge", "alice", "main")) && contains(show("main"), "x + 3")
            change = "`giulia set` and `giulia delete` change a definition"
            check_refusal("main has all edits of alice", change)
            foreach(words -> check_refusal("main has all edits of these definitions", change, words...), (["--only", "wrap"], ["--known"]))
            # An empty text is no decision.
            @test is_good(ask("merge", "alice", "main", "-")) && is_good(ask("merge", "alice", "main", "--known", "-"))
        end
    end

    @testset "the options" begin
        with_commands() do ask, show, _
            ask("set", "main"; input = make_function("wrap", "x")), foreach(name -> ask("branch", name, "main"), ("alice", "bob"))
            ask("set", "alice"; input = make_function("wrap", "x + 1")), ask("set", "bob"; input = make_function("wrap", "x + 2"))
            # Without `--replace`, an edit of both asks, also with `--known`.
            @test find_conflicts(ask("merge", "alice", "bob", "--known")) == find_conflicts(ask("merge", "alice", "bob", "--only", "wrap")) == ["wrap(Int)"]
            # The text can also have a new definition, which the source does not know.
            answer = ask("merge", "alice", "bob", "--known", "-"; input = make_function("wrap", "own(x) + 3") * "\n" * make_function("own", "x"))
            @test is_good(answer) && read_report(answer) == make_report() && contains(show("bob"), "own(x) + 3")
            # When the version of the target holds, `--with-used` brings what this version uses. Bob deleted both functions, and his `total` uses only one.
            ask("set", "alice"; input = join((make_function("low", "x"), make_function("high", "x"), make_function("total", "low(x)")), "\n")), ask("branch", "carol", "alice")
            ask("set", "carol"; input = make_function("total", "high(x)")), ask("delete", "carol", "low"), ask("delete", "carol", "high")
            answer = ask("merge", "alice", "carol", "--only", "total", "--with-used")
            @test is_good(answer) && read_report(answer) == make_report(; only = ["total(Int)" => "carol has a newer version"], still_open = 0)
            @test contains(show("carol"), "function high(") && !contains(show("carol"), "function low(")
            # A call with a list uses only the methods that it can select, as a call with values.
            ask("set", "alice"; input = "function pair(x::Int)\n    return 1\nend\nfunction pair(x::Int, y::Int)\n    return 2\nend\nfunction use_list(x::Int)\n    return pair((x, 1)...)\nend")
            answer = ask("merge", "alice", "carol", "--only", "use_list", "--with-used")
            @test is_good(answer) && contains(show("carol"), "function pair(x::Int, y::Int)") && !contains(show("carol"), "function pair(x::Int)")
            # A method that comes over a deletion brings its struct with the fields.
            ask("set", "alice"; input = "struct Row\n    width::Int\nend\nfunction Row(x::Bool)\n    return Row(1)\nend"), ask("branch", "dan", "alice"), ask("delete", "dan", "Row")
            @test !contains(show("dan"), "Row") && is_good(ask("merge", "alice", "dan", "--only", "Row(Bool)", "--replace")) && show("dan") == show("alice")
            # Eve and Fred have the edits of two branches, of which one deleted the function `low`. So their merge starts from two programs, and the name `low` is
            # there in one of them. It comes with its method, and has no conflict of its own.
            foreach(name -> ask("branch", name, "alice"), ("low-1", "low-2", "eve", "fred"))
            ask("set", "low-1"; input = make_function("low", "x + 1")), ask("delete", "low-2", "total"), ask("delete", "low-2", "low")
            ask("merge", "low-1", "eve"), ask("merge", "low-2", "eve", "total", "-"; input = make_function("low", "x + 2"))
            ask("merge", "low-1", "fred"), ask("merge", "low-2", "fred", "low", "total", "-"), ask("set", "eve"; input = make_function("high", "low(x)"))
            answer = ask("merge", "eve", "fred", "--only", "high", "--with-used")
            @test is_good(answer) && read_report(answer) == make_report(; only = ["high(Int)" => "from eve"], still_open = 0) && show("fred") == show("eve")
            # The small merge notes the method `far(Int)` and the function `far`, which was equal in both. So both start from a program that has them, and a merge from
            # there says that the source deleted the function. The function and its method are two conflicts, and one text or one deletion answers both.
            ask("set", "main"; input = make_function("far", "x")), foreach(name -> ask("branch", name, "main"), ("far-1", "far-2", "far-3"))
            ask("set", "far-1"; input = make_function("far", "x + 1")), ask("merge", "far-1", "far-2", "--known"), ask("delete", "far-3", "far")
            ask("merge", "far-3", "far-2", "far", "-"), ask("merge", "far-1", "far-3", "-"; input = make_function("far", "x + 2"))
            @test !contains(show("far-2"), "function far(") && find_conflicts(ask("merge", "far-2", "far-3", "--only", "far")) == ["far", "far(Int)"]
            answer = ask("merge", "far-2", "far-3", "far", "--only", "far", "-")
            @test is_good(answer) && read_report(answer) == make_report(; only = ["far(Int)" => "far-2 deleted it"]) && !contains(show("far-3"), "function far(")
            for words in (["--with-used"], ["--replace"], ["--known", "--replace"], ["--known", "--only", "wrap"], ["--only", "--replace"])
                @test ask("merge", "alice", "bob", words...) == chomp(Giulia.write_usage("merge"))
            end
            # A long answer says how many entries it left out.
            names = ["name_" * "x"^150 * "_$index" for index in 1:60]
            ask("set", "alice"; input = join((make_function(name, "x") for name in names), "\n") * "\n" * make_function("wrap", join(("$name(x)" for name in names), " + ")))
            answer = ask("merge", "alice", "bob", "--only", "wrap", "--replace")
            found = match(r"\"with_used\": 60, \"still_open\": \d+, \"changes\".*\"left_out\": \{\"missing\": (\d+)", answer)
            @test found !== nothing && 0 < parse(Int, found[1]) < 60 && length(findall("\"used_by\"", answer)) + parse(Int, found[1]) == 60
            answer = ask("merge", "alice", "bob", "--only", "wrap", "--all")
            @test length(findall("\"used_by\"", answer)) == 60 && !contains(answer, "left_out")
        end
    end
end
