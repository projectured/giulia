# The programs that `giulia load` reads from a git repository, and the merges of two stores through git.

using Giulia: HASH_FILE, read_folder, run_query!

load_helpers("Example", "ExchangeComparison", "GitUse", "NamedProgram", "ServerUse")

@testset "load" begin
    @testset "another store gets the same program" begin
        with_stores(2) do folder, ask, (one, other)
            save(message = "edit") = (ask(one, "save", "main", folder); commit_folder(folder, message))
            ask(one, "set", "main"; input = EXAMPLE), ask(one, "set", "main", "model/other.gl"; input = "# Others.\n\n# One.\nconst OTHER = 1")
            # A function without a method, a group without a thing, a group with only a comment, and a thing that was deleted.
            ask(one, "set", "main", "empty.gl"; input = "const A = 1"), ask(one, "delete", "main", "A")
            ask(one, "set", "main", "note.gl"; input = "# Only a comment.\n\n# To do.\nfunction later end\nconst B = 1"), ask(one, "delete", "main", "B"), ask(one, "move", "main", "later", "main.gl")
            ask(one, "set", "main"; input = "function gone()\n return 1\nend\nfunction use()\n return gone()\nend"), ask(one, "delete", "main", "gone")
            first = save()
            @test replace(ask(other, "load", folder, "main"), r"\"errors\": \[.*\]" => "…") == """{"branch": "main", "program": 2, "commits": 1, …, "blocked_count": 0}\n"""
            @test is_same_program(one, other)
            # Each later commit is one edit. A branch that does not exist is made, and a commit can have a name.
            ask(one, "set", "main"; input = "const OTHER = 2"), save()
            ask(one, "rename", "main", "State", "Body"), save("rename")
            @test contains(ask(other, "load", folder, "main"), "\"program\": 4, \"commits\": 2")
            @test is_same_program(one, other)
            @test contains(ask(other, "load", folder, "old", first), "\"branch\": \"old\", \"program\": 2, \"commits\": 0") && contains(ask(other, "show", "old"), "State")
            @test contains(ask(other, "load", folder, "old", "HEAD~1"), "\"program\": 3, \"commits\": 0")
            # A commit that the program has already changes nothing.
            @test contains(ask(other, "load", folder, "main", "HEAD~2"), "\"program\": 4, \"commits\": 0")
            # Git takes an edit back. Its program has the files of an old one, and it was made from the new one.
            git(folder, "revert", "--no-edit", "HEAD")
            @test contains(ask(other, "load", folder, "main"), "\"program\": 5, \"commits\": 1") && contains(ask(other, "show", "main"), "State")
            # `collect` keeps the programs that git has.
            ask(other, "collect")
            ask(one, "load", folder, "main"), ask(one, "set", "main"; input = "const OTHER = 3"), save()
            @test contains(ask(other, "load", folder, "main"), "\"program\": 6, \"commits\": 1") && is_same_program(one, other)
        end
    end

    @testset "a method of a struct" begin
        with_stores(2) do folder, ask, (one, other)
            save(message = "edit") = (ask(one, "save", "main", folder); commit_folder(folder, message))
            ask(one, "set", "main"; input = EXAMPLE * "\nfunction State(position::Int)\n    return State(position, 0)\nend")
            # A method that stands before its struct in its file.
            ask(one, "set", "main", "model/ship.gl"; input = "function Ship(fast::Bool)\n    return Ship(1)\nend\n\nstruct Ship\n    speed::Int\nend")
            save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1")
            @test is_same_program(one, other)
            ask(one, "set", "main"; input = "function State(position::Int)\n    return State(position, 1)\nend"), save()
            ask(one, "rename", "main", "State", "Body"), save("rename")
            # `@noinline` is a part of the content of a method, so the files and the other store have it.
            ask(one, "set", "main"; input = "@noinline function Body(position::Int)\n    return Body(position, 1)\nend"), save()
            ask(one, "set", "main"; input = "function Body(position::Bool)\n    return Body(1, 1)\nend"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 4")
            @test is_same_program(one, other) && contains(ask(other, "show", "main"), "function Body(position::Bool)")
            @test contains(ask(other, "show", "main"), "@noinline function Body(position::Int)")
            ask(one, "delete", "main", "Ship"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other)
            # A method that makes the value with `new` stands inside its struct. In another group, it stands alone there.
            ask(one, "set", "main", "model/ship.gl"; input = "struct Ship\n    speed::Int\nend\n\nfunction Ship(fast::Bool)\n    return new(1)\nend"), save()
            @test contains(read(joinpath(folder, "model", "ship.gl"), String), "::Int\n\n    function Ship")
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other)
            ask(one, "move", "main", "Ship(Bool)", "model/fast.gl"), save()
            @test startswith(read(joinpath(folder, "model", "fast.gl"), String), "function Ship")
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other)
            # A whole text leaves a struct out, and a method of it stays in another group.
            ask(one, "set", "main", "model/row.gl"; input = "struct Row\n    a::Int\nend\n\nconst ROWS = 1"), ask(one, "set", "main", "model/more.gl"; input = "function Row(a::Bool)\n    return 1\nend"), save()
            ask(one, "set", "main", "model/row.gl", "--whole"; input = "const ROWS = 1"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 2") && is_same_program(one, other) && contains(ask(other, "show", "main"), "function Row(a::Bool)")
            # Files can make a function the struct of its methods, and then a function again: the struct goes away, and its method stays.
            ask(one, "set", "main", "model/probe.gl"; input = "function Probe(x::Int)\n    return x\nend"), save()
            file = joinpath(folder, "model", "probe.gl")
            function_text = read(file, String)
            write(file, replace(function_text, r"\A(function (Probe[₀-₉]*))" => s"struct \2\nend\n\n\1")), write_hash(folder), commit_folder(folder, "struct")
            @test !contains(ask(other, "load", folder, "main"), "\"error\"") && contains(ask(other, "show", "main"), "struct Probe")
            write(file, function_text), write_hash(folder), commit_folder(folder, "function")
            @test !contains(ask(other, "load", folder, "main"), "\"error\"") && is_same_program(one, other)
        end
    end

    @testset "a method of an abstract type" begin
        with_stores(2) do folder, ask, (one, other)
            save(message = "edit") = (ask(one, "save", "main", folder); commit_folder(folder, message))
            # One method stands before the type, one stands in another file, and one is of a type in braces.
            ask(one, "set", "main", "shape.gl"; input = "function Shape(size::Int)\n    return Round{Int}(size)\nend\n\nabstract type Shape{T} end\n\nstruct Round{T} <: Shape{T}\n    size::T\nend")
            ask(one, "set", "main", "more.gl"; input = "function Shape(good::Bool)\n    return Shape(1)\nend\n\nfunction Shape{T}(size::T, more::T) where {T}\n    return Round{T}(size + more)\nend"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other)
            ask(one, "set", "main"; input = "function Shape(size::Int)\n    return Round{Int}(size + 1)\nend"), save()
            ask(one, "rename", "main", "Shape", "Form"), save("rename")
            ask(one, "move", "main", "Form(Bool)", "shape.gl"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 3") && is_same_program(one, other) && contains(ask(other, "show", "main"), "function Form(good::Bool)")
            # Files can make a function the type of its methods, and then a function again: the type goes away, and its method stays.
            ask(one, "set", "main", "probe.gl"; input = "function Probe(x::Int)\n    return x\nend"), save()
            file = joinpath(folder, "probe.gl")
            function_text = read(file, String)
            for type_text in ("abstract type \\2 end", "struct \\2\nend")
                write(file, replace(function_text, r"\A(function (Probe[₀-₉]*))" => SubstitutionString("$type_text\n\n\\1"))), write_hash(folder), commit_folder(folder, "type")
                @test !contains(ask(other, "load", folder, "main"), "\"error\"") && contains(ask(other, "show", "main"), replace(type_text, "\\2" => "Probe"))
            end
            write(file, function_text), write_hash(folder), commit_folder(folder, "function")
            @test !contains(ask(other, "load", folder, "main"), "\"error\"") && is_same_program(one, other)
            ask(one, "delete", "main", "Form"), save()
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other) && !contains(ask(other, "show", "main"), "function Form")
        end
    end

    # The methods inside the struct stand before its type parameters in the tree, and each one keeps its comments.
    @testset "a struct with type parameters has its methods inside" begin
        with_stores(2) do folder, ask, (one, other)
            make_struct(methods...) = "struct Box{T, S<:Real}\n    value::T\n    size::S\n\n$(join(methods, "\n\n"))\nend"
            methods = ["    # From one value.\n    function Box(value::T) where {T}\n        return new{T,Int}(value, 1)          # one part\n    end",
                       "    function Box{Int,Int}(value::Int, more::Int, size::Int)\n        return new{Int,Int}(value + more, size)\n    end",
                       "    # From each part.\n    function Box{T,S}(value, size) where {T, S<:Real}\n        return new{T,S}(value, size)         # two parts\n    end"]
            # Each form of a method alone, and the three together.
            for text in (make_struct.(methods)..., make_struct(methods...))
                ask(one, "set", "main", "main.gl", "--whole"; input = text)
                @test contains(replace(ask(one, "show", "main", "Box"), "\\n" => "\n"), "\"text\": \"$text\", \"errors\": []")
                ask(one, "save", "main", folder)
                files = read_folder(folder)
                @test replace(files["main.gl"], r"[₀-₉]+" => "") == "$text\n"
                commit_folder(folder)
                # The other store reads the files and writes the same bytes.
                @test contains(ask(other, "load", folder, "main"), "\"commits\": 1, \"errors\": []") && is_same_program(one, other)
                @test contains(ask(other, "save", "main", folder), "\"written\": []") && read_folder(folder) == files
            end
        end
    end

    # Two stores can draw the same long number for different things, and a merge of git then gives a file `numbers` where a thing has the number of another one.
    @testset "a long number goes to another thing" begin
        with_stores(2) do folder, ask, (one, other)
            text = """
                struct Box
                    size::Int
                end

                function Box(size::Bool)
                    return Box(1)
                end

                const LIMIT = 3

                struct Room
                    count::Int

                    function Room(count::Int)
                        return new(count)
                    end

                    function Room(is_open::Bool)
                        return new(1)
                    end
                end

                function f(x::Int)
                    return x + LIMIT
                end

                function f(x::Bool)
                    return Box(x).size
                end

                function g(x::Int)
                    return f(x)
                end
                """
            ask(one, "set", "main", "main.gl", "--whole"; input = text), ask(one, "set", "main", "model/more.gl", "--whole"; input = "# More.\n\nconst MORE = LIMIT\n")
            ask(one, "save", "main", folder), commit_folder(folder), ask(other, "load", folder, "main")
            path = joinpath(folder, "numbers")
            # The line of a thing by its name, as `f(Int)` or `Box.size`, and the long number at its end or before the name of a file.
            short_number(name) = something(match(Regex("\\b$name([₀-₉]+)"), read(joinpath(folder, "main.gl"), String)))[1]
            digits(name) = join(Char(character - '₀' + '0') for character in short_number(name))
            line_starts = Dict("f(Int)" => digits("f") * "(Int)", "f(Bool)" => digits("f") * "(Bool)", "g(Int)" => digits("g") * "(Int)", "g" => digits("g"), "Box" => digits("Box"),
                               "Box(Bool)" => digits("Box") * "(Bool)", "Room(Int)" => digits("Room") * "(Int)",
                               "Room(Bool)" => digits("Room") * "(Bool)", "size" => digits("size"), "LIMIT" => digits("LIMIT"), "main.gl" => match(r"^(\d+) \S+ main\.gl$"m, read(path, String))[1])
            find_long_number(name) = match(Regex("^\\Q$(line_starts[name])\\E (\\S+)", "m"), read(path, String))[1]
            pairs = [("f(Int)", "f(Bool)"), ("f(Int)", "g(Int)"), ("f(Int)", "size"), ("g", "size"), ("LIMIT", "size"), ("Box", "size"), ("Box", "g"), ("Box(Bool)", "size"),
                     ("Box(Bool)", "f(Bool)"), ("Box", "Box(Bool)"), ("main.gl", "f(Int)"), ("main.gl", "Box"), ("main.gl", "size"), ("LIMIT", "g"),
                     ("Room(Int)", "Room(Bool)"), ("Room(Int)", "f(Int)"), ("Room(Bool)", "size")]
            for (first_name, second_name) in pairs
                first_number, second_number = find_long_number(first_name), find_long_number(second_name)
                write(path, replace(read(path, String), first_number => second_number, second_number => first_number)), write_hash(folder), commit_folder(folder, "$first_name and $second_name")
                @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && read_program_files(other) == read_program_files(folder)
            end
            # A method gets the long number of a method that went away.
            files = read_program_files(folder)
            removed = find_long_number("f(Bool)")
            write(joinpath(folder, "main.gl"), replace(files["main.gl"], r"function f[₀-₉]+\(x::Bool\)\n.*\nend\n\n" => ""))
            write(path, replace(files["numbers"], Regex("^\\Q$(line_starts["f(Bool)"])\\E .*\n", "m") => "", find_long_number("g(Int)") => removed)), write_hash(folder), commit_folder(folder, "removed")
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && read_program_files(other) == read_program_files(folder)
            # A new store reads the same history.
            with_server() do new
                @test contains(ask(new, "load", folder, "main"), "\"commits\": $(length(pairs) + 2)") && is_same_program(other, new)
            end
        end
    end

    # The file shows the method inside its struct, so nothing stands between the line of `f` and its method there.
    @testset "a method of a struct stands before the first method of a function" begin
        with_stores(2) do folder, ask, (one, other)
            ask(one, "set", "main"; input = "struct Box\n value::Int\nend\n\nfunction f end")
            ask(one, "set", "main"; input = "function Box(value::Int, more::Int)\n return new(value + more)\nend\n\nfunction f(x::Int)\n return x\nend")
            ask(one, "save", "main", folder)
            files = read_folder(folder)
            @test !contains(files["main.gl"], r"function f\S* end")
            commit_folder(folder)
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1, \"errors\": []") && is_same_program(one, other)
            @test contains(ask(other, "save", "main", folder), "\"written\": []") && read_folder(folder) == files
        end
    end

    @testset "the store that saved a program knows it" begin
        with_stores(1) do folder, ask, (server,)
            ask(server, "set", "main"; input = "const A = 1"), ask(server, "save", "main", folder), commit_folder(folder)
            @test ask(server, "load", folder, "main") == make_load_answer(2, 1)
            # A commit that changes no program file has the program of its parent.
            write(joinpath(folder, "README.md"), "#"), commit_folder(folder)
            @test ask(server, "load", folder, "other") == make_load_answer(2, 1; branch = "other")
            # An edit that was taken back is no reason to refuse the next program.
            ask(server, "set", "main"; input = "const A = 2"), ask(server, "save", "main", folder), commit_folder(folder)
            ask(server, "set", "other"; input = "const A = 5"), ask(server, "set", "other"; input = "const A = 1")
            @test ask(server, "load", folder, "other") == make_load_answer(3, 1; branch = "other")
        end
    end

    @testset "only what changed gets another version" begin
        with_stores(2) do folder, ask, (one, other)
            count_changes() = only(only(run_query!(other.store.database, "SELECT COUNT(*) FROM changes WHERE program = (SELECT MAX(number) FROM programs)")))
            function count_loaded_changes(arguments...; input = "")
                ask(one, arguments...; input), ask(one, "save", "main", folder), commit_folder(folder), ask(other, "load", folder, "main")
                is_same_program(one, other) || error("the two stores do not have the same program")
                return count_changes()
            end
            # Each constant has a name, a place, a content and a number, and the group has no place.
            @test count_loaded_changes("set", "main"; input = join(("const A$number = $number" for number in 1:30), "\n")) == 30 * 4 + 3
            @test count_loaded_changes("set", "main"; input = "const A7 = 0") == 1
            @test count_loaded_changes("move", "main", "A1", "main.gl", "A20") == 1
            @test count_loaded_changes("move", "main", "A30", "main.gl", "A2") == 1
            @test count_loaded_changes("set", "main"; input = "const B1 = 1\nconst B2 = 1") == 8
            @test count_loaded_changes("move", "main", "A9", "other.gl") == 4
            @test count_loaded_changes("rename", "main", "main.gl", "first.gl") == 1
            @test count_loaded_changes("rename", "main", "other.gl", "first.gl") == 1                # both files have another name now
            @test sort!(filter(endswith(".gl"), readdir(folder))) |> length == 2
        end
    end

    # The texts of the other definitions are only compared, so a load is fast in a large file.
    @testset "only what changed is read" begin
        with_stores(1) do folder, ask, (server,)
            text = "# The group.\n\nconst A = 1\nconst B = 2\n\n# With a comment.\nconst C = 3\nconst D = 4\n\nfunction f(x::Int)\n return 1\nend\n\nfunction f(x::Bool)\n return 2\nend\n\n" *
                   "# To do.\nfunction g end\n\nstruct P\n x::Int\nend\nfunction last(p::P)\n return f(p.x)\nend"
            ask(server, "set", "main", "main.gl"; input = text)
            checked = get_checked_program(server.store, "main")
            file = Giulia.get_files(checked)["main.gl"]
            function count_read_parts(changes...)
                (; bound) = Giulia.use_questions!(checked)
                (; parts) = Compiler.split_file!(bound, "main.gl", replace(file, changes...), false)
                return count(part -> part.thing == 0, parts), length(parts)
            end
            @test count_read_parts() == (0, 9)
            @test [count_read_parts(change) for change in ("= 2" => "= 5", "return 2" => "return 5", "= 4\n" => "= 4\nconst E = 5\n", "# To do." => "# Done.", "# The group." => "# A group.")] ==
                  [(1, 9), (1, 9), (1, 10), (1, 9), (0, 9)]
        end
    end

    @testset "the set of a function" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            method = "function area(size::Int)\n    return size * size\nend"
            ask(one, "set", "main", "sets.gl"; input = "const Algorithm = restrictions(no_outside_effect)"), ask(one, "set", "main", "a.gl"; input = "keeps(area, Algorithm)\n\n$method")
            @test share() && contains(ask(other, "show", "main", "a.gl"), "keeps(area, Algorithm)\n\n$method")
            ask(one, "rename", "main", "Algorithm", "Computation")
            @test share() && contains(ask(other, "show", "main", "a.gl"), "keeps(area, Computation)")
            # The load reads another set, a comment above the line, and a file without the line.
            for line in ("keeps(area, ends)\n\n", "# The size.\nkeeps(area, Computation, ends)\n\n", "", "keeps(area, ends)\n\n")
                ask(one, "set", "main", "a.gl", "--whole"; input = string(line, method))
                @test share() && contains(ask(other, "show", "main", "a.gl"), string("\n\n", line, method))
            end
        end
    end

    @testset "a name in a file that did not change" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            ask(one, "set", "main", "a.gl"; input = "function use()\n return f()\nend"), ask(one, "set", "main", "b.gl"; input = "function f()\n return 1\nend")
            @test share()
            text = read(joinpath(folder, "a.gl"), String)
            ask(one, "rename", "main", "f", "g"), ask(one, "set", "main", "b.gl"; input = "function f()\n return 2\nend"), ask(one, "bind", "main", "g", "f")
            @test share() && read(joinpath(folder, "a.gl"), String) == text
            # A method keeps its text but not its types, and a new method gets the old ones.
            ask(one, "set", "main", "a.gl"; input = "struct B\n x::Int\nend\nstruct C\n x::Int\nend"), ask(one, "set", "main", "b.gl"; input = "function h(b::B)\n return 1\nend")
            @test share()
            text = read(joinpath(folder, "b.gl"), String)
            ask(one, "rename", "main", "B", "A"), ask(one, "rename", "main", "C", "B"), ask(one, "bind", "main", "A", "B")
            ask(one, "set", "main", "c.gl"; input = "function h(a::A)\n return 2\nend")
            @test share() && read(joinpath(folder, "b.gl"), String) == text
            # The new program has another thing under the number of an old one.
            file = joinpath(folder, "numbers")
            write(file, replace(read(file, String), r"(?<=\n5 )\w+" => "a000000000")), write_hash(folder), commit_folder(folder)
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && read_program_files(other) == read_program_files(folder)
        end
    end

    @testset "methods of a type in braces with the same arguments" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            method(name, body) = "function $name\n return $body\nend\n"
            ask(one, "set", "main"; input = "struct Point\n x::Int\nend\nstruct Box{T}\n value::T\nend\n" * method("Box(value::Int)", 1) * method("Box{Int}(value::Int)", 2) *
                                            method("Box{Point}(value::Int)", 3) * method("Box{T}(value::Int) where {T}", 4))
            @test share()
            # The line of each method has the types in the braces, so no two lines of the file are the same up to the long number.
            numbers = read(joinpath(folder, "numbers"), String)
            box, point = (match(Regex("struct $name\\{?T?\\}?([₀-₉]+)|struct $name([₀-₉]+)"), read(joinpath(folder, "main.gl"), String)) for name in ("Box", "Point"))
            get_digits(found) = join(Int(character) - Int('₀') for character in something(found.captures...))
            heads = [match(r"^\d+(\S.*) \w+$", line)[1] for line in split(numbers, '\n') if startswith(line, Regex(get_digits(box) * "[({]"))]
            @test sort(heads) == ["(Int)", "{#1}(Int)", "{$(get_digits(point))}(Int)", "{Int}(Int)"]
            # An edit of one of them, and another name of a type in the braces.
            ask(one, "set", "main"; input = method("Box{Point}(value::Int)", 5)), ask(one, "rename", "main", "Point", "Place")
            @test share() && contains(ask(other, "show", "main"), "function Box{Place}(value::Int)\n    return 5\nend")
            ask(one, "delete", "main", "Box{Int}(Int)")
            @test share() && !contains(ask(other, "show", "main"), "return 2") && contains(ask(other, "show", "main"), "return 1")
            # The load finds the struct of a field in such a method by the type of its object.
            ask(one, "set", "main"; input = "struct Spot\n x::Int\nend\n" * method("Box{Int}(place::Place)", "place.x") * method("Box{T}(spot::Spot) where {T}", "spot.x"))
            @test share()
            ask(other, "rename", "main", "Place.x", "column")
            @test contains(ask(other, "show", "main"), "function Box{Int}(place::Place)\n    return place.column\nend")
        end
    end

    @testset "own methods of the functions of the language" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            equal(body) = "# Two colors.\nfunction Base.:(==)(a::Color, b::Color)\n return $body\nend\n"
            ask(one, "set", "main"; input = "struct Color\n red::Int\nend\n" * equal("a.red == b.red") * "function Base.length(color::Color)\n return 1\nend\nfunction use(a::Color)\n return a == a\nend")
            @test share()
            ask(one, "set", "main"; input = equal("a === b") * "function Base.:-(a::Color)\n return a\nend"), ask(one, "move", "main", "length(Color)", "other.gl")
            @test share()
            ask(one, "rename", "main", "Color", "Paint"), ask(one, "delete", "main", "==")
            @test share() && contains(ask(other, "show", "main"), "function Base.length(color::Paint)")
            # The last method of the language goes away, and comes back.
            ask(one, "delete", "main", "length"), ask(one, "delete", "main", "-")
            @test share() && !contains(ask(other, "show", "main"), "Base.")
            ask(one, "set", "main"; input = "function Base.:<(a::Paint, b::Paint)\n return a.red < b.red\nend")
            @test share()
            # A method of the call of a struct stands beside the struct, and its line in the file of the numbers has the number of the struct.
            ask(one, "set", "main"; input = "function (paint::Paint)(factor::Int)\n return paint.red * factor\nend\nfunction (::Paint)()\n return 1\nend\nfunction call(paint::Paint)\n return paint(2)\nend")
            @test share() && contains(ask(other, "show", "main"), "function (paint::Paint)(factor::Int)") && contains(read(joinpath(folder, "numbers"), String), r"^::\(\d+, Int\) "m)
            ask(one, "rename", "main", "Paint", "Color"), ask(one, "move", "main", "(::Color)(Int)", "other.gl")
            @test share() && contains(ask(other, "show", "main"), "function (paint::Color)(factor::Int)")
            ask(one, "delete", "main", "(::Color)(Int)")
            @test share() && !contains(ask(other, "show", "main"), "factor")
        end
    end

    @testset "methods that take a symbol whose text is no name" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); answer = ask(other, "load", folder, "main"); is_same_program(one, other) || answer)
            texts = ["test-book", "git+file", "==", "a (b)", "a) b", "(", ") abcdefghij", ""]
            method(text, value) = "function open_item(::Val{Symbol(\"$text\")}, place::Int)\n return $value\nend\n"
            ask(one, "set", "main"; input = join(method(text, index) for (index, text) in enumerate(texts)))
            @test share()
            # The methods of a function of the language and of a type in braces have other starts of their lines.
            ask(one, "set", "main"; input = "struct Box{T}\n value::T\nend\nfunction Base.length(::Val{Symbol(\"a) b\")})\n return 1\nend\nfunction Box{Val{Symbol(\"a) b\")}}(value::Int)\n return value\nend")
            @test share()
            # An edit of each one finds its line again.
            for (index, text) in enumerate(texts)
                ask(one, "set", "main"; input = method(text, 10 * index))
            end
            @test share() && contains(ask(other, "show", "main"), "function open_item(::Val{Symbol(\") abcdefghij\")}, place::Int)\n    return 70\nend")
            ask(one, "delete", "main", "open_item(Val{Symbol(\"a) b\")}, Int)")
            @test share() && !contains(ask(other, "show", "main"), "return 50")
        end
    end

    @testset "a `do` block in a line of each length" begin
        with_stores(2) do folder, ask, (one, other)
            # The store prints a definition with its long names, so its lines and those of the files get too long for texts of different sizes.
            head = "function keep(callback::Function)\n return callback\nend\nfunction make(text::String, callback::Function)\n return callback\nend\nfunction note(value)\n return nothing\nend\n"
            tests = ["function test_$size()\n callback = make(\"$("t"^size)\", keep() do item\n note(item)\n return item\n end)\n return callback(7) == 7\nend\n" for size in 1:90]
            @test contains(ask(one, "set", "main"; input = head * join(tests)), "\"passed\": 90, \"problems\": []")
            ask(one, "save", "main", folder), commit_folder(folder)
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 1") && is_same_program(one, other)
            # The text of a person can be the shown one.
            shown = ask(one, "show", "main")
            @test !contains(shown, r" do *\n") && contains(ask(other, "set", "main"; input = shown), "\"changes\": []")
        end
    end

    @testset "the condition of a struct" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            keep(condition) = "# The items in use.\nmaintains(List, list -> $condition)\n"
            ask(one, "set", "main"; input = "mutable struct List\n items::Vector{Int}\n count::Int\nend\n" * keep("list.count <= length(list.items)"))
            @test share() && contains(read(joinpath(folder, "main.gl"), String), "\nend\n\n" * keep("list.count <= length(list.items)"))
            ask(one, "set", "main"; input = keep("0 <= list.count")), ask(one, "move", "main", "maintains(List)", "other.gl")
            @test share()
            ask(one, "rename", "main", "List", "Stack"), ask(one, "rename", "main", "Stack.count", "size")
            @test share() && contains(ask(other, "show", "main"), "maintains(Stack, list -> 0 <= list.size)")
            ask(one, "delete", "main", "maintains(Stack)")
            @test share() && !contains(ask(other, "show", "main"), "maintains")
            ask(one, "set", "main"; input = "maintains(Stack, stack -> stack.size > 0)")
            @test share()
            # A condition that names no struct keeps the field that it reads, so the text has the number of the field.
            ask(one, "set", "main"; input = "abstract type Held end"), ask(one, "bind", "main", "Stack", "Held")
            @test share() && contains(ask(other, "show", "main"), r"maintains\(Held, stack -> stack\.size[₀-₉]+ > 0\)")
        end
    end

    @testset "the types for which a method has a code of its own" begin
        with_stores(2) do folder, ask, (one, other)
            share() = (ask(one, "save", "main", folder); commit_folder(folder); ask(other, "load", folder, "main"); is_same_program(one, other))
            lines = "# The cells of the window.\nprecompile(peek, (Cell{Any},))\n\nprecompile(peek, (Cell{Int},))               # the counts\n"
            ask(one, "set", "main"; input = "mutable struct Cell{T}\n value::T\nend\nfunction peek(cell::Cell{T}) where {T}\n return cell.value\nend\n" * lines)
            @test share() && endswith(read(joinpath(folder, "main.gl"), String), "\nend\n\n" * lines)
            ask(one, "move", "main", "precompile(peek, Cell{Any})", "other.gl"), ask(one, "rename", "main", "peek", "read"), ask(one, "rename", "main", "Cell", "Box")
            @test share() && contains(ask(other, "show", "main"), "\nprecompile(read, (Box{Any},))\n") && contains(ask(other, "show", "main"), "\nprecompile(read, (Box{Int},))                # the counts\n")
            ask(one, "delete", "main", "precompile(read, Box{Int})")
            @test share() && !contains(ask(other, "show", "main"), "Box{Int}")
            # A line can name a function of the language whose method is that of the program.
            ask(one, "set", "main"; input = "function Base.getindex(box::Box{T}) where {T}\n return box.value\nend\nprecompile(getindex, (Box{Any},))\nprecompile(Box{Any}, (Int,))")
            @test share() && contains(ask(other, "show", "main"), "precompile(getindex, (Box{Any},))") && contains(ask(other, "show", "main"), "precompile(Box{Any}, (Int,))")
        end
    end

    @testset "both sides changed the program" begin
        with_stores(2) do folder, ask, (one, other)
            ask(one, "set", "main", "a.gl"; input = "function wrap(x::Int)\n return rem(x, 100)\nend"), ask(one, "set", "main", "b.gl"; input = "function use()\n return wrap(5)\nend")
            ask(one, "save", "main", folder), commit_folder(folder), ask(other, "load", folder, "main")
            # One side gives `wrap` another name, and the other side writes a new call of it. The texts are in two files.
            git(folder, "checkout", "-q", "-b", "other")
            ask(one, "rename", "main", "wrap", "turn"), ask(other, "set", "main", "c.gl"; input = "function use_again()\n return wrap(7)\nend")
            ask(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask(one, "save", "main", folder), commit_folder(folder)
            message = git(folder, "merge", "other"; is_refused = true)
            @test contains(message, "conflict in $HASH_FILE") && !contains(message, ".gl")
            @test ask(one, "load", folder, "theirs", "MERGE_HEAD") == make_load_answer(5, 2; branch = "theirs")
            @test contains(ask_server(one, "load", folder, "main", "MERGE_HEAD").text, "the branch main has edits that the commit does not have; load the commit into another branch")
            ask(one, "merge", "theirs", "main")
            @test contains(ask(one, "show", "main", "use_again"), "turn(7)")
            ask(one, "save", "main", folder), commit_folder(folder, "merge")
            @test contains(ask(other, "load", folder, "main"), "\"commits\": 3") && is_same_program(one, other)
            number = get_program_number(one.store, "main")
            @test ask(one, "load", folder, "main") == make_load_answer(number, 2)
        end
    end

    @testset "two stores give one number to two things" begin
        with_stores(2) do folder, ask, (one, other)
            ask(one, "set", "main"; input = "const A = 1\nconst E = 1"), ask(one, "save", "main", folder), commit_folder(folder), ask(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other"), ask(other, "set", "main", "other.gl"; input = "struct P\n x::Int\nend"), ask(other, "move", "main", "A", "other.gl")
            ask(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask(one, "set", "main"; input = "const B = 1\nconst C = 1\nconst D = 1"), ask(one, "save", "main", folder), commit_folder(folder)
            ask(one, "load", folder, "theirs", "other"), ask(one, "merge", "theirs", "main")
            git(folder, "merge", "other"; is_refused = true), ask(one, "save", "main", folder), commit_folder(folder, "merge")
            # The struct and its field have other numbers now, and nothing else of them changed. The answer does not name the group, which has another one too.
            ask(other, "load", folder, "merged")
            answer = ask(other, "merge", "merged", "main")
            matches = collect(eachmatch(r"\{\"slot\": \"([^\"]*)\", \"change\": \"renumbered\", \"old_number\": (\d), \"number\": (\d)\}", answer))
            @test [(match[1], match[2]) for match in matches] == [("P", "5"), ("P.x", "6")] && all(match -> match[3] in ("7", "8", "9"), matches) && !contains(answer, "other.gl")
            # The struct and the constant that moved have the places that they had in the second parent of the merge.
            @test !contains(answer, "moved") && is_same_program(one, other)
        end
    end

    @testset "a definition that one parent of a merge deleted" begin
        with_stores(2) do folder, ask, (one, other)
            save(server, message = "edit") = (ask(server, "save", "main", folder); commit_folder(folder, message))
            ask(one, "set", "main"; input = "const A = 1\nconst B = 1\nconst C = 1"), save(one), ask(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other"), ask(other, "set", "main"; input = "const B = 2"), save(other), git(folder, "checkout", "-q", "main")
            ask(one, "move", "main", "B", "other.gl"), save(one), ask(one, "delete", "main", "B"), save(one), ask(one, "load", folder, "theirs", "other")
            ask(one, "merge", "theirs", "main", "-"; input = "const B = 2")
            git(folder, "merge", "other"; is_refused = true), save(one, "merge"), ask(other, "load", folder, "merged")
            # The constant has the place of the other parent, and not a newer one that the first parent gave it before. So nothing moved.
            @test is_same_program(one, other, "main", "merged") && !contains(ask(other, "merge", "merged", "main"), "moved")
        end
    end

    @testset "files that are no program" begin
        with_stores(2) do folder, ask, (one, other)
            refuse(arguments...) = (answer = ask_server(other, "load", arguments...); answer.is_good ? "good: $(answer.text)" : replace(answer.text, folder => "<folder>", r"\b[0-9a-f]{40}\b" => "<commit>"))
            mktempdir(path -> (@test contains(refuse(path, "main"), "not a git repository")))
            @test contains(refuse(joinpath(folder, "none"), "main"), "No such file or directory")
            @test contains(refuse(folder, "main"), "git says about <folder>: ") && contains(refuse(folder, "main", "-x"), "-x is no name of a commit")
            write(joinpath(folder, "README.md"), "#"), commit_folder(folder)
            @test refuse(folder, "main") == """{"error": "the commit HEAD has no program in <folder>: the file `hash` is missing"}\n"""
            ask(one, "set", "main"; input = "const A = 1"), ask(one, "save", "main", folder), commit_folder(folder)
            # A person changed a file. The next save takes this back, so the commits behind it are good.
            path = joinpath(folder, "main.gl")
            text = read(path, String)
            write(path, replace(text, "1" => "2"))
            bad = commit_folder(folder)
            @test refuse(folder, "main") == """{"error": "the files of the commit <commit> do not fit to its file `hash`; only `giulia save` writes files that a program can come from"}\n"""
            write(path, text), ask(one, "set", "main"; input = "const B = 1"), ask(one, "save", "main", folder), commit_folder(folder)
            @test ask(other, "load", folder, "main") == string("""{"branch": "main", "program": 3, "commits": 4, "errors": [], "blocked_count": 0, "skipped": [{"commit": "$bad", """,
                "\"error\": \"the files of the commit $bad do not fit to its file `hash`; only `giulia save` writes files that a program can come from\"}]}\n")
            @test is_same_program(one, other)
            # Files with the right hash that fit to no program.
            numbers = read(joinpath(folder, "numbers"), String)
            for (name, old, new, fault) in (("main.gl", "B", "B₁", "main.gl has a definition of"), ("main.gl", "const B", "const B + ", "main.gl, line 2: "), ("numbers", "\n", "x\n", "numbers has a wrong line: "),
                                            ("numbers", r"^\d+"m => "7", "", "numbers has a wrong line: "), ("main.gl", " = 1", "  =  1", "another program would come from main.gl"))
                path = joinpath(folder, name)
                text = read(path, String)
                write(path, old isa Pair ? replace(text, old) : replace(text, old => new)), write_hash(folder), commit_folder(folder)
                @test contains(refuse(folder, "main"), fault)
                git(folder, "reset", "-q", "--hard", "HEAD~1")
            end
            @test ask(other, "load", folder, "main") == make_load_answer(3, 0)
        end
    end

    # `run-comparisons.jl` has the long forms.
    @testset "random programs" begin
        @test compare_loads(MersenneTwister(2), 120)[:loads] > 100
        @test compare_exchanges(MersenneTwister(1), 40)[:exchanges] > 4
    end

    @testset "a folder in a repository" begin
        with_stores(1) do folder, ask, (server,)
            ask(server, "branch", "other", "main"), ask(server, "set", "main"; input = "const A = 1"), ask(server, "set", "other"; input = "const B = 1")
            ask(server, "save", "main", joinpath(folder, "one")), ask(server, "save", "other", joinpath(folder, "two words")), commit_folder(folder)
            @test ask(server, "load", joinpath(folder, "one"), "one") == make_load_answer(2, 1; branch = "one")
            @test ask(server, "load", joinpath(folder, "two words"), "two") == make_load_answer(3, 1; branch = "two")
        end
    end

    @testset "programs from two repositories" begin
        with_stores(3) do folder, ask, (one, other, third)
            # The two programs were made from no common one.
            ask(one, "set", "main"; input = "const A = 1"), ask(one, "save", "main", folder), commit_folder(folder), ask(third, "load", folder, "one")
            git(folder, "checkout", "-q", "--orphan", "other"), foreach(name -> rm(joinpath(folder, name)), ("main.gl", "numbers", HASH_FILE))
            ask(other, "set", "main"; input = "const B = 1"), ask(other, "save", "main", folder), commit_folder(folder), ask(third, "load", folder, "two")
            ask(third, "merge", "one", "two")
            @test issubset(["const A = 1", "const B = 1"], split(ask(third, "show", "two"), '\n'))
        end
    end

    @testset "the command finds the folder of the agent" begin
        with_open_server() do server, send
            mktempdir() do folder
                git(folder, "init", "-q", "-b", "main")
                send("set", "main"; input = EXAMPLE), send("save", "main", folder), commit_folder(folder)
                cd(() -> (@test send("load", ".", "other") == (0, make_load_answer(2, 1; branch = "other"))), folder)
            end
        end
    end
end
