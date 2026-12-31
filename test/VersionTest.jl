# The versions of the definitions: the numbers in the answers of the edits, of `compare` and of `merge`, the commands `giulia versions` and `giulia show --version`, and
# the numbers after a `collect` and after a load of git. The random comparison `program-merges` checks the same with a second description of the rules.

load_helpers("GitUse", "InstanceUse", "NewServerUse")

const VERSIONED_PROGRAM = """
    # group main.gl

    const LIMIT = 7

    function wrap(x::Int)
        return x + LIMIT
    end

    struct Row
        size::Int
    end

    function get_size(row::Row)
        return row.size
    end
    """

make_wrap(type, value) = "function wrap(x::$type)\n    return $value\nend\n"

"Call a function with a command of a server that must succeed, with one that must fail, and with the versions of the changes of an edit, each as a text."
function with_versions(action, folder = mktempdir())
    with_new_server(folder; seed = 1) do send
        function ask(arguments...; input = "")
            code, answer = send(arguments...; input)
            code == 0 || error("$(join(arguments, ' ')) gives $answer")
            return String(chomp(answer))
        end
        refuse(arguments...; input = "") = ((code, answer) = send(arguments...; input); @test code == 1; String(chomp(answer)))
        action(ask, refuse, (arguments...; input = "") -> find_versions(ask(arguments...; input)))
    end
end

"The versions in the changes of an answer, such as `f(Int) changed 1-2 function 1-2`."
function find_versions(answer)
    found = String[]
    for change in read_json_value(answer)[1]["changes"]
        words = [change["slot"], change["change"]]
        for (key, name) in (("version", ""), ("function_version", "function"), ("type_version", "type"))
            haskey(change, key) || continue
            isempty(name) || push!(words, name)
            push!(words, change[key] isa Number ? string(Int(change[key])) : "$(Int(change[key]["old"]))-$(Int(change[key]["new"]))")
        end
        push!(found, join(words, ' '))
    end
    return found
end

"The entries of an answer of `giulia versions`: each version with those from which it was made."
list_versions(answer) = [Int(entry["version"]) => Vector{Int}(entry["made_from"]) for entry in read_json_value(answer)[1]["versions"]]

show_old(ask, branch, thing, version) = read_json_value(ask("show", branch, thing, "--version", string(version)))[1]["text"]

@testset "versions" begin
    @testset "each edit gives a changed definition the next number" begin
        with_versions() do ask, refuse, edit
            @test edit("set", "main", "--whole"; input = VERSIONED_PROGRAM) == ["LIMIT added 1", "Row added 1", "get_size(Row) added 1", "main.gl added", "wrap(Int) added 1"]
            # The version of a function says which methods it has, in which versions.
            @test edit("set", "main"; input = make_wrap("Int", "x + 2")) == ["wrap(Int) changed 1-2 function 1-2"]
            @test edit("set", "main"; input = make_wrap("Bool", "1")) == ["wrap(Bool) added 1 function 2-3"]
            @test edit("set", "main"; input = make_wrap("Int", "x + 3") * make_wrap("Bool", "2")) == ["wrap(Bool) changed 1-2 function 3-4", "wrap(Int) changed 2-3 function 3-4"]
            @test edit("delete", "main", "wrap(Bool)") == ["wrap(Bool) removed function 4-5"]
            # The same text again is a new definition, and no version comes back.
            @test edit("set", "main"; input = make_wrap("Bool", "2")) == ["wrap(Bool) added 1 function 5-6"]
            @test edit("set", "main"; input = make_wrap("Int", "x + 2")) == ["wrap(Int) changed 3-4 function 6-7"]
            @test edit("set", "main"; input = "const LIMIT = 8") == ["LIMIT changed 1-2"]
            # A name, a place and a group say nothing about what a definition means. The names of its fields belong to a struct.
            @test edit("rename", "main", "LIMIT", "BOUND") == ["BOUND renamed"] && edit("rename", "main", "wrap", "turn") == ["turn renamed"]
            @test edit("move", "main", "BOUND", "limits.gl") == ["BOUND moved", "limits.gl added"]
            @test edit("rename", "main", "Row.size", "width") == ["Row.width renamed type 1-2"]
            @test edit("set", "main"; input = "struct Row\n    width::Int\n    height::Int\nend") == ["Row changed 2-3"]
            @test edit("set", "main"; input = "# The turns.\nfunction turn end\n") == ["turn changed 7-8"]
            @test list_versions(ask("versions", "main", "turn")) == [version => (version > 1 ? [version - 1] : Int[]) for version in 8:-1:1]
        end
    end

    @testset "a merge takes the versions of the source, and makes one for a function with methods of both" begin
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("set", "main"; input = make_wrap("Bool", "1")), ask("branch", "one", "main")
            # Two branches never give one number to two definitions.
            @test edit("set", "main"; input = make_wrap("Bool", "2")) == ["wrap(Bool) changed 1-2 function 2-3"]
            @test edit("set", "one"; input = make_wrap("Bool", "3")) == ["wrap(Bool) changed 1-3 function 2-4"]
            @test edit("set", "one"; input = "const LIMIT = 9") == ["LIMIT changed 1-2"]
            @test edit("compare", "main", "one") == ["LIMIT changed 1-2", "wrap(Bool) changed 2-3 function 3-4"]
            @test edit("merge", "one", "main", "--only", "LIMIT") == ["LIMIT changed 1-2"]
            # The agent gives the text that holds. When it is that of one branch, it has its version.
            @test contains(refuse("merge", "one", "main"), "\"conflicts\"")
            ask("branch", "two", "main")
            @test edit("merge", "one", "two", "-"; input = make_wrap("Bool", "3")) == ["wrap(Bool) changed 2-3 function 3-4"]
            @test edit("merge", "one", "main", "-"; input = make_wrap("Bool", "4")) == ["wrap(Bool) changed 2-4 function 3-5"]
            @test list_versions(ask("versions", "main", "wrap(Bool)")) == [4 => [3, 2], 3 => [1], 2 => [1], 1 => []]
            @test list_versions(ask("versions", "two", "wrap(Bool)")) == [3 => [1], 1 => []]
            # One branch changes one method, and the other one another method.
            ask("branch", "left", "main"), ask("branch", "right", "main")
            @test edit("set", "left"; input = make_wrap("Int", "x + 4")) == ["wrap(Int) changed 1-2 function 5-6"]
            @test edit("set", "right"; input = make_wrap("Bool", "5")) == ["wrap(Bool) changed 4-5 function 5-7"]
            @test edit("merge", "left", "main") == ["wrap(Int) changed 1-2 function 5-6"]
            @test edit("merge", "right", "main") == ["wrap(Bool) changed 4-5 function 6-8"]
            @test first(list_versions(ask("versions", "main", "wrap"))) == (8 => [7, 6])
        end
    end

    @testset "the program of an agent and the merged program give one number to one edit" begin
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM)
            @test edit("set", "main", "--from", "2"; input = make_wrap("Bool", "1")) == ["wrap(Bool) added 1 function 1-2"]
            # The edit of another agent, who did not read the method for `Bool`. The program 4 has only this edit, and the program 5 has both methods.
            answer = ask("set", "main", "--from", "2"; input = make_wrap("Int", "x + 2") * "const LIMIT = 8")
            @test startswith(answer, "{\"program\": 4, \"merged\": {\"program\": 5, \"with\": 3}")
            @test find_versions(answer) == ["LIMIT changed 1-2", "wrap(Int) changed 1-2 function 2-4"]
            @test list_versions(ask("versions", "main", "LIMIT")) == [2 => [1], 1 => []]
            @test list_versions(ask("versions", "main", "wrap(Int)")) == [2 => [1], 1 => []]
            @test list_versions(ask("versions", "main", "wrap")) == [4 => [3, 2], 3 => [1], 2 => [1], 1 => []]
        end
    end

    @testset "what a call of a macro defines has the versions of the call" begin
        with_versions() do ask, refuse, edit
            ask("set", "main"; input = "macro define(target)\n    return target\nend\n")
            make_call(value) = "begin\n    const FIRST = $value\n    struct Point\n        size::Int\n    end\n    function fold end\nend\n"
            call = first(split(only(edit("set", "main"; input = "@define $(make_call(1))")), ' '))
            @test edit("set", "main"; input = "$call $(make_call(2))") == ["$call changed 1-2"]
            # One list for the call and for each thing that it defines.
            @test all(thing -> list_versions(ask("versions", "main", thing)) == [2 => [1], 1 => []], (call, "FIRST", "Point", "Point.size", "fold"))
        end
    end

    @testset "the command `versions`" begin
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("set", "main"; input = "# Its size.\nfunction get_size end\n")
            @test ask("versions", "main", "Row") == """{"program": 3, "thing": "Row", "versions": [{"version": 1, "made_from": [], "program": 2}]}"""
            # A field means its struct.
            @test contains(ask("versions", "main", "Row.size"), "\"thing\": \"Row\"")
            @test refuse("versions", "main", "main.gl") == """{"error": "main.gl has no versions"}"""
            for words in (("main", "missing"), ("other", "Row"), ("main",), ("main", "Row", "LIMIT"))
                answer = refuse("versions", words...)
                @test (words, startswith(answer, "{\"error\": \"") || startswith(answer, "usage: ")) == (words, true)
            end
            # A long answer says how many versions it leaves out.
            foreach(value -> ask("set", "main"; input = "const LIMIT = $value"), 100:400)
            answer = ask("versions", "main", "LIMIT")
            left_out = parse(Int, match(r"\"left_out\": (\d+)", answer)[1])
            @test ncodeunits(answer) < 20_000 && left_out > 0 && first(first(list_versions(answer))) == 302 && length(list_versions(answer)) + left_out == 302
            @test first.(list_versions(ask("versions", "main", "LIMIT", "--all"))) == 302:-1:1
        end
    end

    @testset "`show --version` gives the text of a version with the names of now" begin
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("set", "main"; input = make_wrap("Int", "x * LIMIT")), ask("set", "main"; input = make_wrap("Bool", "LIMIT"))
            ask("rename", "main", "LIMIT", "BOUND"), ask("rename", "main", "wrap", "turn"), ask("rename", "main", "Row.size", "width")
            old = "function turn(x::Int)\n    return x + BOUND\nend"
            @test show_old(ask, "main", "turn(Int)", 1) == old == show_old(ask, "main", "turn", 1)
            @test show_old(ask, "main", "turn", 3) == "function turn(x::Bool)\n    return BOUND\nend\n\nfunction turn(x::Int)\n    return x * BOUND\nend"
            # The version of a struct has the names of its fields.
            @test show_old(ask, "main", "Row", 1) == "struct Row\n    size::Int\nend" && show_old(ask, "main", "Row", 2) == "struct Row\n    width::Int\nend"
            # The text goes back with `set`. An old text is no old version, because the list says what came after what.
            @test edit("set", "main"; input = show_old(ask, "main", "turn(Int)", 1)) == ["turn(Int) changed 2-3 function 3-4"]
            # Another branch made the version. Its new constant has no name in this branch.
            ask("branch", "one", "main"), ask("set", "one"; input = "const EXTRA = 3"), ask("set", "one"; input = "function turn(x::Bool)\n    return EXTRA\nend")
            @test startswith(show_old(ask, "main", "turn(Bool)", 2), "function turn(x::Bool)\n    return EXTRA")
            @test refuse("show", "main", "turn(Int)", "--version", "9") ==
                  """{"error": "the store has no version 9 of turn(Int); `giulia versions main turn(Int)` lists the versions of the branch"}"""
            for words in (("--version",), ("--version", "one"), ("turn", "--version"), ("turn", "BOUND", "--version", "1"), ("main.gl", "--version", "1"))
                @test contains(refuse("show", "main", words...), "\"error\": \"")
            end
            # Nothing of this is in the store.
            @test ask("show", "main", "turn(Bool)") |> contains("return BOUND")
            @test edit("compare", "main", "main") == String[]
        end
    end

    @testset "a `collect` gives no number again" begin
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("branch", "one", "main")
            foreach(value -> ask("set", "one"; input = make_wrap("Int", "x + $value")), 1:5)
            ask("set", "main"; input = make_wrap("Int", "x"))
            @test first(first(list_versions(ask("versions", "main", "wrap(Int)")))) == 7
            ask("delete-branch", "one"), ask("collect")
            @test list_versions(ask("versions", "main", "wrap(Int)")) == [7 => []]
            @test contains(refuse("show", "main", "wrap(Int)", "--version", "4"), "the store has no version 4 of wrap(Int)")
            # The largest number went away with its program.
            ask("branch", "two", "main"), ask("set", "two"; input = make_wrap("Int", "x + 8")), ask("delete-branch", "two"), ask("collect")
            @test edit("set", "main"; input = make_wrap("Int", "x + 9")) == ["wrap(Int) changed 7-9 function 7-9"]
            ask("collect")
            @test list_versions(ask("versions", "main", "wrap(Int)")) == [9 => []]
        end
        # One branch has the first version, and the other one a later version with the same text. After the `collect`, the program with the first one comes from the program with the later one.
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("branch", "one", "main"), ask("set", "one"; input = "const EXTRA = 1")
            ask("set", "main"; input = make_wrap("Int", "x + 2")), ask("set", "main"; input = make_wrap("Int", "x + LIMIT"))
            ask("merge", "main", "one"), ask("collect")
            for thing in ("wrap(Int)", "wrap", "Row")
                answer = ask("versions", "one", thing)
                @test (thing, list_versions(answer)) == (thing, [1 => []])
                @test (thing, contains(answer, "\"program\": 0")) == (thing, false)
                @test (thing, contains(ask("show", "one", thing, "--version", "1"), "\"text\"")) == (thing, true)
            end
            @test list_versions(ask("versions", "main", "wrap")) == [3 => []] && contains(ask("show", "main", "wrap(Int)", "--version", "1"), "\"text\"")
            @test edit("set", "one"; input = make_wrap("Int", "x + 5")) == ["wrap(Int) changed 1-4 function 1-4"]
        end
        # The program that deleted a definition is older than the one that got it back. After the `collect`, it is the first program with a row of the version, and it does not have the definition.
        with_versions() do ask, refuse, edit
            ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("set", "main"; input = make_wrap("Int", "x + 2")), ask("branch", "one", "main")
            ask("delete", "main", "wrap(Int)"), ask("branch", "two", "main"), ask("merge", "one", "main", "--only", "wrap(Int)", "--replace")
            ask("delete-branch", "one"), ask("collect")
            for thing in ("wrap(Int)", "wrap")
                answer = read_json_value(ask("versions", "main", thing))[1]
                @test (thing, [(entry["version"], entry["program"]) for entry in answer["versions"]]) == (thing, [(2, answer["program"])])
            end
        end
    end

    @testset "a load numbers what the files changed, and a merge commit takes the versions of its parents" begin
        mktempdir() do files
            git(files, "init", "-q", "-b", "main")
            with_versions() do ask, refuse, edit
                with_versions() do ask_other, _, edit_other
                    ask("set", "main", "--whole"; input = VERSIONED_PROGRAM), ask("save", "main", files), commit_folder(files), ask_other("load", files, "main")
                    git(files, "checkout", "-q", "-b", "side")
                    ask("branch", "side", "main"), ask("set", "side"; input = make_wrap("Int", "x + 1")), ask("set", "side"; input = make_wrap("Int", "x + 2")), ask("save", "side", files), commit_folder(files)
                    git(files, "checkout", "-q", "main")
                    ask("set", "main"; input = "const LIMIT = 9"), ask("save", "main", files), commit_folder(files)
                    ask("merge", "side", "main"), git(files, "merge", "-q", "--no-commit", "-s", "ours", "side"), ask("save", "main", files), commit_folder(files)
                    ask_other("load", files, "main")
                    # The other store never saw the first edit of the side branch, so its numbers are its own.
                    @test list_versions(ask("versions", "main", "wrap(Int)")) == [3 => [2], 2 => [1], 1 => []]
                    @test list_versions(ask_other("versions", "main", "wrap(Int)")) == [2 => [1], 1 => []]
                    @test list_versions(ask_other("versions", "main", "LIMIT")) == [2 => [1], 1 => []]
                    @test show_old(ask_other, "main", "wrap(Int)", 1) == "function wrap(x::Int)\n    return x + LIMIT\nend"
                    # A load of the same files changes nothing.
                    ask_other("load", files, "main")
                    @test list_versions(ask_other("versions", "main", "wrap(Int)")) == [2 => [1], 1 => []]
                end
            end
        end
    end
end
