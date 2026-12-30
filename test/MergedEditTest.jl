# An agent sends its edits with the number of the program in which it read its texts. When another agent changed the branch, the server merges the edit. The number in the answer must then be right for
# each other text of the agent. If it is not, the next edit of the agent makes the edit of the other one go away without a conflict (fault 387).

load_helpers("NewServerUse")

const WRAP_AND_ADVANCE = """
    # group shop.gl

    function wrap(position::Int)
        return position % 100
    end

    function advance(position::Int)
        return wrap(position + 1)
    end

    # group notes.gl

    const LIMIT = 1
    """

const WRAP_OF_BOB = "function wrap(position::Int)\n    return position % 50\nend"
const WRAP_OF_ALICE = "function wrap(position::Int)\n    return (position + 7) % 100\nend"
const ADVANCE_OF_ALICE = "function advance(position::Int)\n    return wrap(position + 2)\nend"

"Start a server with the program, and call a function with the number that Alice read and with a function that sends a command and returns its exit code and its answer."
function with_program_of_alice(action)
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            code, answer = send("set", "main", "--whole"; input = WRAP_AND_ADVANCE)
            code == 0 || error(answer)
            action(get_answer_number(answer), send)
        end
    end
end

get_answer_number(answer) = match(r"^\{\"program\": (\d+)", answer)[1]

@testset "an edit after a merged edit" begin
    @testset "the number of the own edit finds a conflict" begin
        # What Alice does first, and what Bob did before it. The last edit of Bob is the one that Alice makes too, so her edit changes nothing in the branch.
        same = "const LIMIT = 2"
        for (first_words, first_input, input_of_bob) in [
                (["set"], ADVANCE_OF_ALICE, WRAP_OF_BOB), (["rename", "advance", "move"], "", WRAP_OF_BOB), (["move", "advance", "notes.gl"], "", WRAP_OF_BOB),
                (["delete", "LIMIT"], "", WRAP_OF_BOB), (["set", "notes.gl"], same, "# group notes.gl\n$same\n# group shop.gl\n$WRAP_OF_BOB")]
            with_program_of_alice() do number, send
                @test first(send("set", "main", "--from", number; input = input_of_bob)) == 0
                code, answer = send(first_words[1], "main", "--from", number, first_words[2:end]...; input = first_input)
                @test code == 0
                code, answer = send("set", "main", "--from", get_answer_number(answer); input = WRAP_OF_ALICE)
                @test code == 1 && contains(answer, "\"conflicts\": [{\"slot\": \"wrap(Int)\", \"part\": \"content\"")
                @test contains(last(send("show", "main")), "return position % 50")
            end
        end
    end

    @testset "a whole group deletes nothing that the agent did not read" begin
        with_program_of_alice() do number, send
            text = last(send("show", "main", "shop.gl"))
            @test first(send("set", "main", "--from", number, "shop.gl"; input = "function turn(position::Int)\n    return 0 - position\nend")) == 0
            code, answer = send("set", "main", "--from", number, "notes.gl"; input = "const LIMIT = 2")
            @test code == 0
            code, answer = send("set", "main", "--from", get_answer_number(answer), "shop.gl", "--whole"; input = replace(text, "position + 1" => "position + 3"))
            @test code == 0 && !contains(answer, "removed")
            shown = last(send("show", "main"))
            @test contains(shown, "function turn") && contains(shown, "position + 3") && contains(shown, "LIMIT = 2")
        end
    end

    @testset "an own text again, and a text that the agent read again" begin
        with_program_of_alice() do number, send
            @test first(send("set", "main", "--from", number; input = WRAP_OF_BOB)) == 0
            _, answer = send("set", "main", "--from", number; input = ADVANCE_OF_ALICE)
            # Her own text is no conflict with herself.
            code, answer = send("set", "main", "--from", get_answer_number(answer); input = replace(ADVANCE_OF_ALICE, "+ 2" => "+ 3"))
            @test code == 0 && contains(answer, "advance(Int)")
            # After she read the text of Bob, she can change it.
            read_number = match(r"^# program (\d+)", last(send("show", "main")))[1]
            code, _ = send("set", "main", "--from", read_number; input = WRAP_OF_ALICE)
            shown = last(send("show", "main"))
            @test code == 0 && contains(shown, "(position + 7) % 100") && contains(shown, "position + 3")
        end
    end

    @testset "the answer names the program of the agent and the one of the branch" begin
        with_program_of_alice() do number, send
            @test number == "2" && first(send("set", "main", "--from", number; input = WRAP_OF_BOB)) == 0
            code, answer = send("set", "main", "--from", "2"; input = ADVANCE_OF_ALICE)
            @test code == 0 && startswith(answer, "{\"program\": 4, \"merged\": {\"program\": 5, \"with\": 3}, \"changes\": [{\"slot\": \"advance(Int)\"")
            # Another agent made the same edit, so the store gets no program.
            code, answer = send("set", "main", "--from", "2"; input = WRAP_OF_BOB)
            @test code == 0 && startswith(answer, "{\"program\": 2, \"merged\": {\"program\": 5, \"with\": 5}, \"changes\": []")
            @test startswith(last(send("show", "main")), "# program 5,")
            # An edit of the newest program is no merge.
            code, answer = send("set", "main", "--from", "5"; input = "const LIMIT = 2")
            @test code == 0 && startswith(answer, "{\"program\": 6, \"changes\": [")
        end
    end

    @testset "a collect deletes the program of the agent, and the edit is refused" begin
        with_program_of_alice() do number, send
            @test first(send("set", "main", "--from", number; input = WRAP_OF_BOB)) == 0
            _, answer = send("set", "main", "--from", number; input = ADVANCE_OF_ALICE)
            @test first(send("collect")) == 0
            own_number = get_answer_number(answer)
            @test send("set", "main", "--from", own_number; input = WRAP_OF_ALICE) ==
                  (1, "{\"error\": \"the history of the branch main has no program $own_number; read the program again\"}\n")
            @test contains(last(send("show", "main")), "return position % 50")
        end
    end

    @testset "a new definition has one short number, and code in an instance gets no program of its own" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                find_new_numbers(program) = filter(part -> part[2] == Giulia.PART_SHORT_NUMBER, read_new_parts(folder, program))
                @test first(send("set", "main"; input = WRAP_AND_ADVANCE)) == 0
                @test first(send("start", "main", "work")) == 0
                @test first(send("set", "main", "--from", "2", "notes.gl"; input = "const FIRST = 1\nconst SECOND = 2")) == 0
                _, answer = send("set", "main", "--from", "2", "notes.gl"; input = "const THIRD = 3")
                numbers = parse.(Int, match(r"\"program\": (\d+), \"merged\": \{\"program\": (\d+)", answer).captures)
                @test length(find_new_numbers(numbers[1])) == 1 && find_new_numbers(numbers[1]) == find_new_numbers(numbers[2])
                # The instance has the program 2, and the code of its request edits the program of the branch.
                code, answer = send("evaluate", "work", "set_text!(program, \"const LIMIT = 5\")")
                @test code == 0 && contains(answer, "\"edit\": {\"program\": $(numbers[2] + 1), \"changes\": [")
            end
        end
    end
end
