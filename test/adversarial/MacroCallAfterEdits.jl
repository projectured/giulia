# A look at the branch `macro-forms`: a chain of edits of a program with macros, as a person makes them. After each step, the text that `show` gives must make the same program in a new server: the same text,
# the same errors and the same count of the blocked functions. At the end, the files of git and a merge give the same program again.
#
#   julia --project test/runtests.jl test/adversarial/MacroCallAfterEdits.jl

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "NewStoreUse")

const EDITED_PROGRAM = """
    # group main.gl

    macro document(target)
        return :(\$target)
    end

    macro gestures(name, block)
        parts = block.args
        return quote
            function make_gestures()
                items = Any[]
                push!(items, \$(parts...))
                return items
            end
        end
    end

    # A point of the document.
    @document mutable struct Point
        x::Int
        y::Int = 0
    end

    @gestures Point begin
        KeyPress('n') => "Replace with null" => LIMIT
        function make_gestures end
    end

    const LIMIT = 10

    function area(point::Point)
        return point.x * point.y
    end

    function double(x::Int)
        return 2 * x
    end

    function test_double()
        return double(LIMIT) == 20
    end

    # group second.gl

    function name_it(point::Point, suffix::String)
        @document println(suffix)
        return suffix
    end

    function test_second()
        return double(2) == 4
    end
    """

remove_head(text) = replace(text, r"^# program \d+[^\n]*\n*" => "")
remove_numbers(text) = replace(text, r"[₀-₉]+" => "")
show_program(send, branch = "main") = replace(last(send("show", branch)), r"^# program \d+[^\n]*\n*" => "")
find_number(send, branch = "main") = match(r"^# program (\d+)", last(send("show", branch)))[1]

"The text, the errors and the count of the blocked functions of a branch."
function read_program_state(send, branch = "main")
    text = show_program(send, branch)
    answer = first(read_json_value(last(send("set", branch, "--from", find_number(send, branch), "--all"; input = "function probe_state()\n    return 1\nend"))))
    haskey(answer, "error") && return (remove_numbers(text), [answer["error"]], 0)
    # A name that was deleted has another message than a name that never was there. The error is the same one.
    errors = sort!([replace(remove_numbers(string(item["slot"], ": ", item["message"])), r"(@\w+) was deleted" => s"`\1` is a macro, and Giulia can not run a macro call yet") for item in answer["errors"]])
    send("delete", branch, "--from", find_number(send, branch), "probe_state")
    return (remove_numbers(text), errors, answer["blocked_count"])
end

"The state of a new server with a text. `show` writes the number of each call that defines nothing, and another server does not know this number."
function find_state_of_text(text)
    return with_new_server(mktempdir(); seed = 5) do send
        code, answer = send("set", "main", "--from", "1", "--whole"; input = remove_numbers(text))
        code == 0 || return ("refused: $answer", String[], 0)
        return read_program_state(send)
    end
end

change(send, command, arguments...; input = "") = send(command, "main", "--from", find_number(send), arguments...; input)
"The name of the call that has some text, with its number."
find_call(send, name, part) = only(filter(found -> contains(last(send("show", "main", found)), part), unique!([found.match for found in eachmatch(Regex("@$name[₀-₉]+"), last(send("show", "main", "--numbers")))])))

const STEPS = [
    "a new name for the struct" => send -> change(send, "rename", "Point", "Place"),
    "a new name for a field" => send -> change(send, "rename", "Place.x", "left"),
    "a new name for the function of a call" => send -> change(send, "rename", "make_gestures", "list_gestures"),
    "a new name for the constant" => send -> change(send, "rename", "LIMIT", "SIZE"),
    "a new name for the macro" => send -> change(send, "rename", "@document", "@described"),
    "a method for the struct" => send -> change(send, "set"; input = "function Place(name::String)\n    return Place(ncodeunits(name), 1)\nend"),
    "a method for the function of the call" => send -> change(send, "set"; input = "function list_gestures(place::Place)\n    return Any[place.left]\nend"),
    "a new field in the call" => send -> change(send, "set"; input = "@described mutable struct Place\n    left::Int\n    name::String = \"a\"\n    y::Int = SIZE\nend"),
    "the call goes to the other group" => send -> change(send, "move", find_call(send, "described", "mutable struct"), "second.gl"),
    "the struct leaves the call" => send -> change(send, "set"; input = "mutable struct Place\n    left::Int\n    name::String\n    y::Int\nend\n\n$(find_call(send, "described", "mutable struct")) 1"),
    "the struct goes into a call again" => send -> change(send, "set"; input = "@described mutable struct Place\n    left::Int\n    y::Int = 2\nend"),
    "a second call with the same text" => send -> change(send, "set"; input = "@described 1\n\n@described 1"),
    "the macro goes away" => send -> change(send, "delete", "@described"),
    "the macro comes back" => send -> change(send, "set"; input = "macro described(target)\n    return target\nend"),
    "a macro with two methods" => send -> change(send, "set"; input = "macro described(target, name)\n    return :(\$target + \$name)\nend"),
    "the function of the call goes away" => send -> change(send, "set"; input = "$(find_call(send, "gestures", "KeyPress")) Place begin\n    KeyPress('n') => \"Replace with null\" => SIZE\nend"),
    "a new name for a group" => send -> change(send, "rename", "second.gl", "third.gl"),
    "the call that defines the struct goes away" => send -> change(send, "delete", find_call(send, "described", "mutable struct"))]

@testset "a program with macros after each edit" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            code, answer = send("set", "main", "--from", "1", "--whole"; input = EDITED_PROGRAM)
            @test code == 0
            code == 0 || println(answer)
            for (name, step) in STEPS
                @testset "$name" begin
                    code, answer = step(send)
                    @test (name, code) == (name, 0)
                    code == 0 || println("$name: $answer")
                    @test !contains(answer, "a fault in the server")
                    state, expected = read_program_state(send), find_state_of_text(show_program(send))
                    @test state == expected
                    @test contains(last(send("test", "main")), "\"passed\": 2")
                    # What `show` prints is the program itself: the edit with it changes nothing.
                    answer = last(change(send, "set", "--whole"; input = last(send("show", "main", "--numbers"))))
                    @test contains(answer, "\"changes\": []")
                    contains(answer, "\"changes\": []") || println("$name, the same text again: $(first(answer, 600))")
                end
            end
        end
    end
end

@testset "the older programs, a merge and the files of git" begin
    with_new_stores(2) do repository, (send, send_other)
        send("set", "main", "--from", "1", "--whole"; input = EDITED_PROGRAM)
        folder = joinpath(repository, "program")
        for (index, (name, step)) in enumerate(STEPS)
            @test first(send("branch", "before$index", "main")) == 0
            step(send)
            @testset "$name" begin
                # Both ways between the two programs, and the files.
                @test first(send("merge", "main", "before$index")) == 0
                @test remove_numbers(show_program(send, "before$index")) == remove_numbers(show_program(send))
                code, answer = send("save", "main", folder)
                code == 0 || println("$name, save: $answer")
                commit_folder(repository)
                code, answer = send_other("load", folder, "copy")
                @test (name, code) == (name, 0)
                code == 0 || println("$name, load: $answer")
                @test last(send_other("show", "copy", "--numbers")) |> remove_head == last(send("show", "main", "--numbers")) |> remove_head
            end
        end
    end
end

const GESTURES_CALL = match(r"@gestures Point begin.*?\nend\n\n"s, EDITED_PROGRAM).match

# Edits that two people make beside each other, each from the same program.
const EDITS_BESIDE = [
    "the struct leaves the call" => send_edit -> send_edit("set", "--whole"; input = replace(EDITED_PROGRAM, "@document mutable struct" => "mutable struct", "y::Int = 0" => "y::Int")),
    "a new field in the call" => send_edit -> send_edit("set"; input = "@document mutable struct Point\n    x::Int\n    y::Int = 0\n    z::Int = 0\nend"),
    "a method for the struct" => send_edit -> send_edit("set"; input = "function Point(name::String)\n    return Point(ncodeunits(name), 1)\nend"),
    "the call goes away" => send_edit -> send_edit("set", "--whole"; input = replace(EDITED_PROGRAM, GESTURES_CALL => "")),
    "the call goes to the other group" => send_edit -> send_edit("set", "--whole"; input = replace(EDITED_PROGRAM, GESTURES_CALL => "") * "\n" * GESTURES_CALL),
    "another use of the struct" => send_edit -> send_edit("set"; input = "function area(point::Point)\n    return point.x * point.y + 1\nend"),
    "a new name for the struct" => send_edit -> send_edit("rename", "Point", "Place"),
    "a new name for a field" => send_edit -> send_edit("rename", "Point.x", "left"),
    "a new name for the macro" => send_edit -> send_edit("rename", "@document", "@described"),
    "the function leaves the call" => send_edit -> send_edit("set", "--whole"; input = replace(EDITED_PROGRAM, "    function make_gestures end\nend" => "end\n\nfunction make_gestures()\n    return Any[]\nend")),
    "another key in the call" => send_edit -> send_edit("set"; input = "@gestures Point begin\n    KeyPress('m') => \"Replace with null\" => LIMIT\n    function make_gestures end\nend"),
    "a method for the function of the call" => send_edit -> send_edit("set"; input = "function make_gestures(point::Point)\n    return Any[point.x]\nend"),
    "the macro goes away" => send_edit -> send_edit("delete", "@document"),
    "the constant goes into a call" => send_edit -> send_edit("set"; input = "@document const LIMIT = 11")]

"The definitions of a text in the order of their texts, because two merges can put a new definition at different places."
sort_definitions(text) = sort!(split(remove_numbers(text), "\n\n"; keepempty = false))

@testset "two edits beside each other" begin
    with_new_server(mktempdir(); seed = 3) do send
        @test first(send("set", "main", "--from", "1", "--whole"; input = EDITED_PROGRAM)) == 0
        start = show_program(send)
        for (index, (name, edit)) in enumerate(EDITS_BESIDE)
            send("branch", "edit$index", "main")
            code, answer = edit((command, arguments...; input = "") -> send(command, "edit$index", "--from", find_number(send, "edit$index"), arguments...; input))
            @test (name, code) == (name, 0)
            code == 0 || println("$name: $answer")
        end
        @test show_program(send) == start
        for first_index in eachindex(EDITS_BESIDE), second_index in (first_index + 1):length(EDITS_BESIDE)
            name = "$(first(EDITS_BESIDE[first_index])), and $(first(EDITS_BESIDE[second_index]))"
            results = map([(first_index, second_index), (second_index, first_index)]) do (from, into)
                branch = "merge$from-$into"
                send("branch", branch, "edit$into")
                code, answer = send("merge", "edit$from", branch)
                @test !contains(answer, "a fault in the server")
                code == 0 ? sort_definitions(show_program(send, branch)) : (contains(answer, "a fault in the server") && println("$name: $answer"); "refused")
            end
            @testset "$name" begin
                # Both ways give one program, or both ask the person.
                @test results[1] == results[2]
                results[1] == results[2] || println("$name:\n  ", setdiff(results[1], results[2]), "\n  ", setdiff(results[2], results[1]))
                if results[1] != "refused"
                    branch = "merge$first_index-$second_index"
                    state, expected = read_program_state(send, branch), find_state_of_text(show_program(send, branch))
                    @test state == expected
                end
            end
        end
    end
end
