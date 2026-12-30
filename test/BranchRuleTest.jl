# The setting `tests` of a branch: which moves it refuses, what the answers say, and what a request that ends before its work leaves.

load_helpers("GitBranchUse")

"What the commands show of the branch `main`. A refused edit changes nothing of it."
show_state(send) = [send(arguments...) for arguments in (("show", "main"), ("branches",), ("list", "main"), ("test", "main"), ("branch-settings", "main"))]

"Send a command that the setting refuses, check that nothing changed, and return the answer."
function refuse(send, arguments...; options...)
    state = show_state(send)
    code, answer = send(arguments...; options...)
    code == 1 && contains(answer, "\"refused\"") || error("$(join(arguments, ' ')): $answer")
    @test show_state(send) == state
    return answer
end

"Send a command that must take effect, and return its answer."
function accept(send, arguments...; options...)
    code, answer = send(arguments...; options...)
    code == 0 && !contains(answer, "\"refused\"") || error("$(join(arguments, ' ')): $answer")
    return answer
end

count_candidates(folder) = only(only(run_store_query(folder, "SELECT COUNT(*) FROM kept WHERE reason LIKE 'candidate %'")))

const RULE_PROGRAM = """
const LIMIT = 10
const OTHER_LIMIT = 20
const SAME_LIMIT = 10

function wrap(x::Int)
    return rem(x, LIMIT)
end

function check_wrap()
    return wrap(12) == 5
end

function test_wrap()
    return wrap(12) == 2
end
"""

@testset "the setting `tests`" begin
    @testset "each command that moves a branch, with $rule" for rule in ("no-worse", "all-pass")
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                accept(send, "set", "main", "main.gl"; input = RULE_PROGRAM)
                @test accept(send, "branch-settings", "main", "tests=$rule") == """{"branch": "main", "program": 2, "settings": {"tests": "$rule"}}\n"""
                refused(tests...) = "\"refused\": {\"setting\": \"tests=$rule\", \"tests\": $(repr(collect(String, tests))), \"errors_in\": []}"
                bad, good = "function wrap(x::Int)\n    return 1\nend", "function wrap(x::Int)\n    return rem(x + 0, LIMIT)\nend"
                # An edit, also one from an older program.
                answer = refuse(send, "set", "main"; input = bad)
                @test startswith(answer, "{\"program\": 2, $(refused("test_wrap()")), \"changes\": [") && contains(answer, "\"problems\": [{\"test\": \"test_wrap()\", \"outcome\": \"failed\"")
                @test contains(accept(send, "set", "main"; input = good), "\"tests\": {\"passed\": 1, \"problems\": []")
                answer = refuse(send, "set", "main", "--from", "2"; input = "function test_new()\n    return false\nend")
                @test startswith(answer, "{\"program\": 2, \"merged\": {\"program\": 4, \"with\": 4}, $(refused("test_new()")), \"changes\": [")
                @test contains(refuse(send, "bind", "main", "LIMIT", "OTHER_LIMIT"), refused("test_wrap()"))
                accept(send, "bind", "main", "LIMIT", "SAME_LIMIT")
                @test contains(refuse(send, "delete", "main", "wrap"), "\"tests\": [\"test_wrap()\"], \"errors_in\": [\"check_wrap()\", \"test_wrap()\"]}")
                accept(send, "delete", "main", "OTHER_LIMIT")
                # A `move` of a definition changes no result, so the setting refuses it only for an old fault with all-pass.
                accept(send, "move", "main", "wrap", "other.gl")
                # A rename can make a function a test. Its answer has the results of the tests, because they ran.
                @test contains(refuse(send, "rename", "main", "check_wrap", "test_it"), refused("test_it()"))
                @test contains(accept(send, "rename", "main", "check_wrap", "check_it"), "\"tests\": {\"passed\": 1")
                # The code of an instance gets the edit of its request only when the tests hold, and otherwise the variables stay too.
                accept(send, "start", "main", "work")
                edit_in_code(text) = send("evaluate", "work", "count = 1\nset_text!(program, \"$(escape_string(text))\")\n0")
                code, answer = edit_in_code(bad)
                @test code == 1 && contains(answer, "\"outcome\": \"stopped\", \"reason\": \"the edit of the request did not take effect\", \"changed\": []")
                @test contains(answer, "\"edit\": {\"program\": ") && contains(answer, refused("test_wrap()"))
                code, answer = edit_in_code("const IN_CODE = 1")
                @test code == 0 && contains(answer, "\"edit\": {\"program\": ") && contains(answer, "\"tests\": {\"passed\": 1,") && contains(last(send("show", "main")), "IN_CODE")
                accept(send, "stop", "work")
                # A merge that takes the program of the other branch, one of two edits, and one of a single definition.
                accept(send, "branch", "agent", "main"), accept(send, "set", "agent"; input = bad)
                @test contains(refuse(send, "merge", "agent", "main"), refused("test_wrap()")) && contains(refuse(send, "merge", "agent", "main", "--only", "wrap"), refused("test_wrap()"))
                accept(send, "set", "main"; input = "const A = 1")
                @test contains(refuse(send, "merge", "agent", "main"), refused("test_wrap()"))
                accept(send, "set", "agent"; input = good * "\n\nconst B = 1"), accept(send, "merge", "agent", "main", "--only", "B"), accept(send, "merge", "agent", "main")
                accept(send, "merge", "main", "agent"), accept(send, "set", "agent"; input = "const C = 1"), accept(send, "merge", "agent", "main")
                # A commit of git.
                clone = joinpath(followed.folder, "clone")
                git(followed.folder, "init", "-q", clone)
                accept(send, "save", "agent", joinpath(clone, "program")), commit_folder(clone)
                accept(send, "set", "agent"; input = bad), accept(send, "save", "agent", joinpath(clone, "program")), commit_folder(clone)
                accept(send, "load", joinpath(clone, "program"), "main", "HEAD~1")
                answer = refuse(send, "load", joinpath(clone, "program"), "main")
                @test contains(answer, refused("test_wrap()")) && contains(answer, "\"tests\": {\"passed\": 0, \"problems\": [")
                @test count_candidates(followed.folder) == 0
            end
        end
    end

    # Each row of the table in `BranchRule.gl`, for a test and for a definition with an error.
    @testset "what the program before has decides with no-worse" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                accept(send, "set", "main", "main.gl"; input = RULE_PROGRAM)
                accept(send, "set", "main"; input = """
                    function find_nothing()
                        return missing_name()
                    end

                    function test_blocked()
                        return find_nothing() == 1
                    end

                    function test_broken()
                        return wrap(12) == 3
                    end
                    """)
                accept(send, "branch-settings", "main", "tests=no-worse"), accept(send, "branch-settings", "main", "git=$(followed.repository):main:program")
                old = "\"failed_before\": [\"test_blocked()\", \"test_broken()\"], \"errors_before\": [\"find_nothing()\"]"
                # What did not pass before stops no edit, and the answer and the commit name it. Another error of the same definition is no new one.
                answer = accept(send, "set", "main"; input = "const A = 1\n\nfunction find_nothing()\n    return other_name()\nend")
                @test contains(answer, old) && contains(answer, "\"tests\": {\"passed\": 1,")
                @test git(followed.repository, "log", "-1", "--format=%B", "main") == "set: A, find_nothing()\n\nchanged: A, find_nothing()\nfailed before: test_blocked(), test_broken()\n"
                # The same test and the same definition with other names.
                @test contains(accept(send, "rename", "main", "test_broken", "test_later"), "[\"test_blocked()\", \"test_later()\"]")
                @test contains(accept(send, "rename", "main", "find_nothing", "find_none"), "\"errors_before\": [\"find_none()\"]")
                # A definition with an error where the program before has none, one where it has no such definition, and a test that reaches it.
                answer = refuse(send, "set", "main"; input = "function wrap(x::Int)\n    return missing_name(x)\nend")
                @test contains(answer, "\"refused\": {\"setting\": \"tests=no-worse\", \"tests\": [\"test_wrap()\"], \"errors_in\": [\"wrap(Int)\"]}")
                @test contains(answer, "\"failed_before\": [\"test_blocked()\", \"test_later()\"], \"errors_before\": [\"find_none()\"]")
                @test contains(refuse(send, "set", "main"; input = "struct Box\n    size::Missing\nend"), "\"tests\": [], \"errors_in\": [\"Box\"]")
                # A test that goes away stops nothing: one that is deleted, one with another name, and one that gets an argument.
                @test contains(accept(send, "delete", "main", "test_blocked"), "\"removed_tests\": [\"test_blocked()\"]")
                @test contains(accept(send, "rename", "main", "test_later", "check_later"), "\"removed_tests\": [\"test_later()\"]")
                answer = accept(send, "set", "main", "main.gl", "--whole"; input = replace(RULE_PROGRAM, "test_wrap()" => "test_wrap(count::Int)"))
                @test contains(answer, "\"removed_tests\": [\"test_wrap()\"]") && !contains(answer, "failed_before")
                @test endswith(git(followed.repository, "log", "-1", "--format=%B", "main"), "removed tests: test_wrap()\n")
                # Each test and each error counts with all-pass, also an old one. An edit that repairs all of it passes.
                accept(send, "branch-settings", "main", "tests="), accept(send, "set", "main"; input = "function test_two()\n    return missing_name()\nend\n\nfunction test_one()\n    return false\nend")
                @test accept(send, "branch-settings", "main", "tests=all-pass") |> contains("\"tests\": \"all-pass\"}")
                @test contains(refuse(send, "move", "main", "LIMIT", "other.gl"), "\"refused\": {\"setting\": \"tests=all-pass\", \"tests\": [\"test_one()\", \"test_two()\"], \"errors_in\": [\"test_two()\"]}")
                @test contains(accept(send, "set", "main"; input = "function test_two()\n    return true\nend\n\nfunction test_one()\n    return true\nend"), "\"tests\": {\"passed\": 2,")
                @test contains(last(send("branch-settings", "main", "tests=red")), "is no-worse or all-pass, and not red")
                # A `bind` gives the same function another type of an argument.
                accept(send, "branch-settings", "main", "tests=")
                accept(send, "set", "main"; input = """
                    struct Box
                        size::Int
                    end

                    struct Crate
                        size::Int
                    end

                    function find_box(box::Box)
                        return missing_name(box)
                    end
                    """)
                accept(send, "branch-settings", "main", "tests=no-worse")
                @test contains(accept(send, "bind", "main", "Box", "Crate"), "\"errors_before\": [\"find_box(Crate)\"]")
            end
        end
    end

    # The program has a test that waits for a file. So a request stays between the write of its program and the move of the branch until the test makes this file. The
    # stack of this test was full, so its result holds for one run, and each edit runs the test.
    @testset "a request that runs its tests" begin
        with_followed_store() do followed
            folder, go, flag = followed.folder, joinpath(followed.folder, "go"), joinpath(followed.folder, "flag")
            wait_program = """
                const LIBC = "libc.so.6"

                function has_file(path::String)
                    return ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0)) == Int32(0)
                end

                function dig(depth::Int)::Int
                    return depth - dig(depth + 1)
                end

                function test_wait()
                    declares(outside_effect)
                    try
                        dig(1)
                    catch exception
                        depth = 0
                    end
                    while !has_file("$go")
                        ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(1000))
                    end
                    return true
                end

                const LIBC_euidaccess_is_pure = true

                function has_flag(path::String)
                    return ccall((:euidaccess, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0)) == Int32(0)
                end

                function test_flag()
                    if has_flag("$flag")
                        return true
                    end
                    return count_flags(3) == 1
                end

                function count_flags(limit::Int)
                    total = 0
                    for index in 1:limit
                        total = total + rem(index * 7, 5)
                    end
                    return total
                end

                function get_one()
                    return 1
                end

                function use_one()
                    return get_one() + 1
                end

                function test_one()
                    return use_one() == 2
                end
                """
            # Send some edits at the same time, and call a function when the first one waits for its tests.
            function edit_and_wait(action, texts, branch = "main")
                rm(go)
                program = string(only(only(run_store_query(folder, "SELECT program FROM branches WHERE name = '$branch'"))))
                edits = [(@async send_request(folder, ["set", branch, "--from", program], text)) for text in texts]
                @test timedwait(() -> count_candidates(folder) == 1, 5; pollint = 0.005) == :ok
                action()
                touch(go)
                return fetch.(edits)
            end
            touch(go), touch(flag)
            text, lost = "", Task(() -> nothing)
            with_new_server(folder) do send
                accept(send, "set", "main"; input = wait_program), accept(send, "branch-settings", "main", "tests=no-worse")
                state = show_state(send)
                # The others see the program before, the second edit waits for the first one, and `collect` keeps the candidate.
                answers = edit_and_wait(["const A = 1", "const B = 1"]) do
                    @test send("show", "main") == state[1] && send("branches") == state[2]
                    accept(send, "collect")
                    @test count_candidates(folder) == 1 && send("show", "main") == state[1]
                end
                @test first.(answers) == [0, 0] && contains(last(send("show", "main")), "const A = 1") && contains(last(send("show", "main")), "const B = 1")
                # After the `collect`, the store can not take the second edit alone. So its answer gives the number that the agent sent, and not the one of the merged program.
                number = match(r"^# program (\d+)", last(state[1]))[1]
                @test count(startswith("{\"program\": $number, \"merged\": {"), last.(answers)) == 1
                # A test has a kept result that says it passed, and it does not pass now, also not in the program before. So the edit is not the reason, and it is good.
                # The new result takes the place of the kept one, although other functions ran.
                accept(send, "branch", "before", "main"), rm(flag)
                @test contains(accept(send, "set", "main"; input = "const LIBC = \"libc.so.6\"\n\nfunction has_flag(path::String)\n    return Int32(0) == ccall((:euidaccess, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0))\nend"),
                               "\"failed_before\": [\"test_flag()\"]")
                @test run_store_query(folder, "SELECT test FROM runs JOIN results ON run = number GROUP BY test HAVING COUNT(DISTINCT outcome) > 1") == []
                accept(send, "delete-branch", "before")
                accept(send, "delete", "main", "test_flag")
                # An edit brings an old text back. It read its program, and then waits for an edit that is refused. A `collect` between the two deletes what the store had of the old text.
                accept(send, "set", "main"; input = "function get_one()\n    return 1.0\nend")
                late = Task(() -> nothing)
                answers = edit_and_wait(["function test_bad()\n    return false\nend"]) do
                    late = @async send("set", "main"; input = "function get_one()\n    return 1\nend")
                    sleep(0.1)
                    accept(send, "collect")
                end
                fetch(late)
                @test run_store_query(folder, "SELECT question, record FROM states WHERE record != 0 AND ABS(record) NOT IN (SELECT number FROM records)") == []
                @test first(only(answers)) == 1 && first(fetch(late)) == 0 && contains(last(fetch(late)), "\"callers\": [\"use_one()\"]") && contains(last(fetch(late)), "\"tests\": {\"passed\": 2,")
                # The same for a merge, whose program no holder has. Git gets the whole program. The `collect` deletes the first program of the line.
                foreach(index -> accept(send, "set", "main"; input = "const B$index = $index"), 1:3)
                accept(send, "branch", "agent", "main"), accept(send, "branch-settings", "main", "git=$(followed.repository):main:program")
                foreach(index -> accept(send, "set", "agent"; input = "const C$index = $index"), 1:3)
                rm(go)
                merge = @async send("merge", "agent", "main")
                @test timedwait(() -> count_candidates(folder) == 1, 5; pollint = 0.005) == :ok
                accept(send, "collect"), touch(go)
                @test first(fetch(merge)) == 0 && contains(last(fetch(merge)), "\"tests\": {\"passed\": 2,") && read_commit_files(followed, "main") == read_saved_files(send, "main")
                accept(send, "branch-settings", "main", "git="), accept(send, "delete-branch", "agent")
                # The branch goes away.
                accept(send, "branch", "agent", "main"), accept(send, "branch-settings", "agent", "tests=all-pass")
                answers = edit_and_wait(() -> accept(send, "delete-branch", "agent"), ["const C = 1"], "agent")
                @test answers == [(1, "{\"error\": \"the branch agent went away while the tests of its new program ran\"}\n")]
                @test run_store_query(folder, "SELECT * FROM kept") == [] && run_store_query(folder, "SELECT name, value FROM branch_settings") == [["tests", "no-worse"]]
                # The setting comes while a request is on its way: this test writes it in a transaction for which the request waits.
                accept(send, "branch-settings", "main", "tests=")
                database = Giulia.open_database(joinpath(folder, "store.sqlite"))
                foreach(command -> Giulia.run_query!(database, command), ("PRAGMA busy_timeout = 60000", "BEGIN IMMEDIATE", "INSERT INTO branch_settings SELECT number, 'tests', 'all-pass' FROM branches"))
                late = @async send("set", "main"; input = "function test_late()\n    return false\nend")
                sleep(0.2)
                Giulia.run_query!(database, "COMMIT"), Giulia.close_database!(database)
                @test contains(last(fetch(late)), "\"refused\": {\"setting\": \"tests=all-pass\", \"tests\": [\"test_late()\"]")
                # The server stops while the tests run. The branch has the program before, and the next request that moves it deletes the candidate.
                rm(go)
                text = last(send("show", "main"))
                lost = @async send("set", "main"; input = "const LOST = 1")
                @test timedwait(() -> count_candidates(folder) == 1, 5; pollint = 0.005) == :ok
            end
            @test first(fetch(lost)) != 0 && count_candidates(folder) == 1
            touch(go)
            with_new_server(folder) do send
                @test last(send("show", "main")) == text
                accept(send, "set", "main"; input = "const NEXT = 1")
                @test count_candidates(folder) == 0 && contains(last(send("show", "main")), "const NEXT = 1") && !contains(last(send("show", "main")), "LOST")
            end
        end
    end

    # A new answer is in the state of its question and in the records of its readers. The write stores its text one time and keeps the number, and the number must end
    # with the write. Each value gives the functions another struct, so the new answer about `make_box` is in the records of 200 functions.
    @testset "the answers in the store after a write that the branch refused, and after writes that broke in their middle" begin
        make_program(value, size = 2) = """
            struct Box$value
                size::Int
            end

            function make_box(size::Int)
                return Box$value(size)
            end

            """ * join("function work_$index(size::Int)\n    return make_box(size + $index)\nend\n\n" for index in 1:200) * """
            function test_works()
                return work_1(1).size == $size
            end
            """
        # How many rows of the answers name a text that the store does not have.
        count_lost_texts(folder) = sum(("states" => "answer", "records" => "answer", "records" => "first_answer")) do (table, column)
            only(only(run_store_query(folder, "SELECT COUNT(*) FROM $table WHERE $column != 0 AND $column NOT IN (SELECT number FROM texts)")))
        end
        read_answers(folder) = read_check_answers(folder, only(only(run_store_query(folder, "SELECT program FROM branches WHERE name = 'main'"))))
        "Compare the answers of the store with those of a new store that gets the program from git."
        function check_answers(send, folder)
            @test count_lost_texts(folder) == 0
            mktempdir() do files
                git(files, "init", "-q", "-b", "main")
                accept(send, "test", "main"), accept(send, "save", "main", files), commit_folder(files)
                answers = read_answers(folder)
                mktempdir() do new_folder
                    with_new_server(new_folder) do send_new
                        accept(send_new, "load", files, "main"), accept(send_new, "test", "main")
                        new_answers = read_answers(new_folder)
                        # A check asks only the questions that it needs, so each store can have answers that the other one does not have.
                        questions = intersect(keys(answers), keys(new_answers))
                        @test length(questions) > 1000 && filter(question -> answers[question] != new_answers[question], questions) == Set()
                    end
                end
            end
        end
        mktempdir() do folder
            with_new_server(folder) do send
                edit(value, options...) = send("set", "main", "main.gl", "--whole"; input = make_program(value, options...))
                @test first(edit(1)) == 0
                accept(send, "branch-settings", "main", "tests=all-pass")
                # The second time, `collect` deletes the texts of the refused program before the next write.
                for (value, has_collect) in ((2, false), (3, true))
                    code, answer = edit(value, 3)
                    @test code == 1 && contains(answer, "\"refused\": {\"setting\": \"tests=all-pass\", \"tests\": [\"test_works()\"]")
                    has_collect && accept(send, "collect")
                    @test first(edit(value)) == 0
                    check_answers(send, folder)
                end
            end
            server = start_new_server(folder)
            try
                send(arguments...; options...) = send_command(folder, arguments...; options...)
                accept(send, "branch-settings", "main", "tests=")
                edit(value) = send("set", "main", "main.gl", "--whole"; input = make_program(value))
                value, hits = 3, 0
                while hits < 3 && value < 40
                    value += 1
                    request = @async edit(value)
                    is_hit = kill_first_writer(folder, 1, getpid(server), request) !== nothing
                    hits += is_hit
                    @test first(fetch(request)) == Int(is_hit) && count_lost_texts(folder) == 0
                    # This write has the same new answers as the one that broke.
                    @test first(edit(value)) == 0
                end
                @test hits == 3
                check_answers(send, folder)
            finally
                kill(server, Base.SIGKILL)
                wait(server)
            end
        end
    end
end
