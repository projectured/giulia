# The files of a program in git: what `giulia save` writes, and what it refuses.

using Giulia: HASH_FILE, UNFINISHED_HASH, get_files, read_folder

load_helpers("Example", "NamedProgram", "ServerUse")

"Call a function with a folder, and with a function that sends a command to a new server and returns its answer. `save` there saves `main` into the folder."
function with_folder(action)
    with_server(; draw_seed = make_seed_source(1)) do server
        mktempdir() do folder
            ask(arguments...; input = "") = (answer = ask_server(server, arguments...; input); answer.is_good || error(answer.text); answer.text)
            save() = replace(ask_server(server, "save", "main", folder).text, folder => "<folder>")
            action(folder, ask, save, server)
        end
    end
end

"The text of a file without the long numbers, which come from chance."
hide_long_numbers(text) = replace(text, r" [a-z][a-z0-9]{9}\b" => " …")

@testset "save" begin
    @testset "the files of a program" begin
        with_folder() do folder, ask, save, server
            ask("set", "main", "motion.gl"; input = "# How a body moves.\n\nconst LIMIT = 100\nconst STEP = 1\n\n# Keep a position below the limit.\n" *
                "function wrap(position::Int)\n    return rem(position, LIMIT)   # or 0\nend\n\nfunction wrap(state::State)\n    return State(wrap(state.position), state.speed)\nend")
            ask("set", "main", "model/state.gl"; input = "struct State\n    position::Int\n    speed::Int\nend\nfunction wrap(states::Vector{State})\n    return wrap(states[1])\nend")
            @test save() == """{"program": 3, "written": ["hash", "model/state.gl", "motion.gl", "numbers"], "deleted": []}\n"""
            files = read_folder(folder)
            @test files["model/state.gl"] == """
                struct State₆
                    position₇::Int
                    speed₈::Int
                end

                function wrap₄(states::Vector{State})
                    return wrap(states[1])
                end
                """
            # The line of the function `wrap` is there, because its first method is in the other file.
            @test files["motion.gl"] == """
                # How a body moves.

                const LIMIT₂ = 100
                const STEP₃ = 1

                function wrap₄ end

                # Keep a position below the limit.
                function wrap₄(position::Int)
                    return position % LIMIT                  # or 0
                end

                function wrap₄(state::State)
                    return State(wrap(state.position), state.speed)
                end
                """
            @test hide_long_numbers(files["numbers"]) == "1 … motion.gl\n2 …\n3 …\n4 …\n4(6) …\n4(Int) …\n4(Vector{6}) …\n5 … model/state.gl\n6 …\n7 …\n8 …\n"
            (; names, short_numbers) = get_program(server.store, "main")
            numbers = Dict("~$(match[2])" => match[1] for match in eachmatch(r"^(\d+) (\w{10})"m, files["numbers"]))
            @test numbers == short_numbers && keys(numbers) == keys(names)
            # A person can check the hash with the commands of the system.
            @test read(setenv(`sh -c "sha256sum model/*.gl *.gl numbers | sort -k 2 | sha256sum"`, "LC_ALL" => "C", "PATH" => ENV["PATH"]; dir = folder), String)[1:64] == chomp(files[HASH_FILE])
        end
    end

    # A function of the language is no thing of the program, so it has no number. Its methods come first in the file `numbers`, each with its name.
    @testset "the methods of a function of the language" begin
        with_folder() do folder, ask, save, server
            ask("set", "main"; input = "struct Color\n    red::Int\nend\nfunction Base.length(color::Color)\n    return 1\nend\nfunction Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend\n" *
                "function Base.:(==)(a::Color, red::Int)\n    return a.red == red\nend")
            save()
            files = read_folder(folder)
            @test hide_long_numbers(files["numbers"]) == "==(1, 1) …\n==(1, Int) …\nlength(1) …\n1 …\n2 … main.gl\n3 …\n"
            @test contains(files["main.gl"], "function Base.:(==)(a::Color, b::Color)\n    return a.red == b.red\nend\n")
            # A new name of the struct changes no line.
            ask("rename", "main", "Color", "Paint"), save()
            @test read_folder(folder)["numbers"] == files["numbers"]
        end
    end

    @testset "the line of a function" begin
        with_folder() do folder, ask, save, server
            show_file(name = "main.gl") = (save(); replace(read(joinpath(folder, name), String), r"[₀-₉]+" => ""))
            first_method, second_method = "function f(x::Int)\n    return 1\nend\n", "function f(x::Bool)\n    return 2\nend\n"
            ask("set", "main"; input = "const A = 1\n\n" * first_method * "\n" * second_method)
            @test show_file() == "const A = 1\n\n$first_method\n$second_method"
            ask("move", "main", "f(Int)", "main.gl", "f(Bool)")
            @test show_file() == "const A = 1\n\n$second_method\n$first_method"
            ask("move", "main", "A", "main.gl", "f")                                                # behind a function is behind its methods
            @test show_file() == "$second_method\n$first_method\nconst A = 1\n"
            ask("move", "main", "f(Bool)", "main.gl")
            @test show_file() == "$first_method\nconst A = 1\n\n$second_method"
            ask("move", "main", "f(Int)", "main.gl")
            @test show_file() == "function f end\n\nconst A = 1\n\n$second_method\n$first_method"
            ask("set", "main"; input = "# What f does.\nfunction f end")
            @test show_file() == "# What f does.\nfunction f end\n\nconst A = 1\n\n$second_method\n$first_method"
            ask("set", "main"; input = "keeps(f, ends)")
            @test show_file() == "keeps(f, ends)\n\nconst A = 1\n\n$second_method\n$first_method"
            ask("delete", "main", "A")
            @test show_file() == "keeps(f, ends)\n\n$second_method\n$first_method"
            ask("set", "main"; input = "function f end")
            @test show_file() == "$second_method\n$first_method"
            ask("delete", "main", "f(Int)"), ask("delete", "main", "f(Bool)")
            @test show_file() == "function f end\n"
        end
    end

    @testset "a name that is not enough" begin
        with_folder() do folder, ask, save, server
            ask("set", "main"; input = "struct P\n x::Int\n y::Int\nend\nfunction sum(p::P)\n return p.x + p.y\nend\nfunction gone()\n return 1\nend\nfunction use()\n return gone()\nend")
            ask("rename", "main", "P.y", "x"), ask("delete", "main", "gone")
            # Two groups with one name have their numbers in the names of their files.
            ask("set", "main", "a.gl"; input = "const A = 1"), ask("set", "main", "b.gl"; input = "const B = 1"), ask("rename", "main", "b.gl", "a.gl")
            save()
            files = read_folder(folder)
            @test files["main.gl"] == "struct P₁\n    x₆::Int\n    x₇::Int\nend\n\nfunction sum₃(p::P)\n    return p.x₆ + p.x₇\nend\n\nfunction use₅()\n    return gone₄()\nend\n"
            @test keys(files) == Set(["main.gl", "a₈.gl", "a₁₀.gl", "numbers", HASH_FILE]) && files["a₈.gl"] == "const A₉ = 1\n"
            @test contains(hide_long_numbers(files["numbers"]), "\n4 …\n") && contains(hide_long_numbers(files["numbers"]), "\n8 … a₈.gl\n")
        end
    end

    @testset "only what changed is written" begin
        with_folder() do folder, ask, save, server
            ask("set", "main"; input = EXAMPLE), ask("set", "main", "model/other.gl"; input = "const OTHER = 1")
            @test contains(save(), """"written": ["hash", "main.gl", "model/other.gl", "numbers"]""")
            @test save() == """{"program": 3, "written": [], "deleted": []}\n"""
            ask("set", "main"; input = "const OTHER = 2")
            @test save() == """{"program": 4, "written": ["hash", "model/other.gl"], "deleted": []}\n"""
            ask("rename", "main", "State", "Body")
            @test save() == """{"program": 5, "written": ["hash", "main.gl"], "deleted": []}\n"""
            ask("move", "main", "OTHER", "main.gl"), ask("delete", "main", "model/other.gl")
            @test save() == """{"program": 7, "written": ["hash", "main.gl", "numbers"], "deleted": ["model/other.gl"]}\n""" && !isdir(joinpath(folder, "model"))
            # `collect` keeps the programs that are in git.
            ask("collect")
            @test length(Giulia.run_query!(server.store.database, "SELECT DISTINCT program FROM saves JOIN programs ON programs.number = saves.program")) == 4
        end
    end

    @testset "the work of a person stays" begin
        with_folder() do folder, ask, save, server
            path = joinpath(folder, "main.gl")
            ask("set", "main"; input = "const A = 1")
            write(path, "const B = 1\n"), mkdir(joinpath(folder, ".git")), write(joinpath(folder, ".git", "c.gl"), "const C = 1\n"), write(joinpath(folder, "README.md"), "#\n")
            @test save() == """{"error": "no `giulia save` wrote the files in <folder>: main.gl; use a folder without such files"}\n""" && read(path, String) == "const B = 1\n"
            rm(path)
            @test contains(save(), "\"written\": [\"hash\", \"main.gl\", \"numbers\"]") && isfile(joinpath(folder, ".git", "c.gl"))
            text = read(path, String)
            write(path, "# mine\n" * text), write(joinpath(folder, "new.gl"), "")
            ask("set", "main"; input = "const A = 2")
            refusal = "{\"error\": \"the files in <folder> changed after the last `giulia save`: main.gl, new.gl; take the change back with git, or bring it into a branch with `giulia set`\"}\n"
            @test save() == refusal && read(path, String) == "# mine\n" * text
            # Another store does not know what the files had.
            with_folder() do _, other_ask, _, _
                @test_throws "changed after the last `giulia save`; take the change back" other_ask("save", "main", folder)
            end
            # A merge of git that stopped, or a save.
            hash = joinpath(folder, HASH_FILE)
            for text in ("<<<<<<< HEAD\n$('a' ^ 64)\n=======\n$('b' ^ 64)\n>>>>>>> other\n", UNFINISHED_HASH)
                write(hash, text), write(path, "<<<<<<< HEAD\n")
                @test first(split(save(), ", \"deleted\"")) |> endswith("\"main.gl\"]") && read(path, String) == "const A₁ = 2\n"
            end
            write(hash, "no hash\n")
            @test contains(save(), "changed after the last")
            rm(hash)
            @test contains(save(), "no `giulia save` wrote")
            # A folder that can not be written.
            @test contains(ask_server(server, "save", "main", joinpath(folder, "README.md", "sub")).text, "can not have the files")
        end
    end

    @testset "a save stays in its folder" begin
        with_folder() do folder, ask, save, server
            mktempdir() do other
                refuse(name) = "{\"error\": \"the folder <folder> can not have the files: $name is a link, and a save writes only into its own folder\"}\n"
                ask("set", "main", "model/state.gl"; input = "const A = 1")
                write(joinpath(other, "state.gl"), "mine\n"), symlink(other, joinpath(folder, "model"))
                @test save() == refuse("model") && readdir(folder) == ["model"] && read(joinpath(other, "state.gl"), String) == "mine\n"
                rm(joinpath(folder, "model")), write(joinpath(other, "hash"), Giulia.UNFINISHED_HASH), symlink(joinpath(other, "hash"), joinpath(folder, "hash"))
                @test save() == refuse("hash") && readdir(folder) == ["hash"] && read(joinpath(other, "hash"), String) == Giulia.UNFINISHED_HASH
                rm(joinpath(folder, "hash"))
                # Nobody writes into the pipe, so a save that reads it waits without an end.
                run(`mkfifo $(joinpath(folder, "main.gl"))`)
                @test save() == "{\"error\": \"the folder <folder> can not have the files: main.gl is no plain file\"}\n" && readdir(folder) == ["main.gl"]
                rm(joinpath(folder, "main.gl")), symlink(joinpath(other, "state.gl"), joinpath(folder, "main.gl"))
                @test save() == refuse("main.gl") && readdir(folder) == ["main.gl"]
                rm(joinpath(folder, "main.gl"))
                # The folder of the save can be a link.
                rm(folder), rm(joinpath(other, "hash")), rm(joinpath(other, "state.gl")), symlink(other, folder)
                @test contains(save(), "\"written\": [\"hash\", \"model/state.gl\", \"numbers\"]") && isfile(joinpath(other, "model", "state.gl"))
                rm(folder), mkdir(folder)
            end
        end
    end

    @testset "the command finds the folder of the agent" begin
        with_open_server() do server, send
            send("set", "main"; input = EXAMPLE)
            mktempdir() do folder
                cd(() -> (@test first(send("save", "main", "program")) == 0), folder)
                @test sort!(readdir(joinpath(folder, "program"))) == [HASH_FILE, "main.gl", "numbers"]
                @test read_folder(joinpath(folder, "program")) == merge(get_files(get_checked_program(server.store, "main")), Dict(HASH_FILE => read(joinpath(folder, "program", HASH_FILE), String)))
            end
        end
    end
end
