# The call of a macro as a thing of a store: what it defines comes back from the store, from the files of git and from a merge, and each command knows it.

load_helpers("FormComparison", "NewServerUse", "NewStoreUse")

const MACRO_PROGRAM = """
macro wrap_at(limit, target)
    return :(\$limit + wrap)
end

@wrap_at 100 begin
    function wrap end

    struct Point
        size::Int
        place::Int = LIMIT
    end

    const LIMIT = 100
    abstract type Shape end
end

@wrap_at 3 4

@wrap_at 3 4

function fold(x::Int)
    return x + 1
end

function test_fold()
    return fold(1) == 2
end
"""

const METHOD_OF_WRAP = "function wrap(x::Int)\n    return x\nend"
const METHOD_OF_SHAPE = "function Shape(x::Int)\n    return Point(x, 1)\nend"

"Send a command that must take effect, and return its answer."
function accept(send, arguments...; options...)
    code, answer = send(arguments...; options...)
    code == 0 || error("$(join(arguments, ' ')): $answer")
    return answer
end

"Send a command that the server must refuse, and return its answer."
function refuse(send, arguments...; options...)
    code, answer = send(arguments...; options...)
    code == 1 || error("$(join(arguments, ' ')) has the exit status $code: $answer")
    return answer
end

"The text of a branch without the number of its program."
show_branch(send, branch, options...) = replace(accept(send, "show", branch, options...), r"^# program \d+[^\n]*\n*" => "")

"The call of the program of this file that defines things, with its number."
find_defining_call(text) = match(r"(@wrap_at[₀-₉]+) 100", text)[1]

"Whether a branch has the call that defines `wrap`, with the text that it had at the start."
has_first_call(send, branch) = contains(show_branch(send, branch), "@wrap_at 100 begin\n    function wrap end\n\n    struct Point\n        size::Int\n        place::Int = LIMIT\n    end\n")

"""
Call a function with a new store that has the program of this file in the branch `main`, and with the call that defines things. The store also has the empty
branches.
"""
with_macro_store(action; empty_branches = String[]) = mktempdir() do folder
    with_new_server(folder; seed = 1) do send
        foreach(branch -> accept(send, "branch", branch, "main"), empty_branches)
        accept(send, "set", "main", "--from", "1"; input = MACRO_PROGRAM)
        action(send, folder, find_defining_call(show_branch(send, "main", "--numbers")))
    end
end

"Send a command that changes a branch, with the number of its program."
change(send, command, branch, arguments...; options...) = accept(send, command, branch, "--from", find_program_number(send, branch), arguments...; options...)
find_program_number(send, branch) = match(r"^# program (\d+)", accept(send, "show", branch))[1]

@testset "a call of a macro in a store" begin
    @testset "a new process reads the calls and what they define" begin
        mktempdir() do folder
            call, text = with_new_server(folder; seed = 1) do send
                accept(send, "set", "main", "--from", "1"; input = MACRO_PROGRAM)
                text = show_branch(send, "main", "--numbers")
                change(send, "rename", "main", "wrap", "enfold"), change(send, "rename", "main", "Point.size", "width")
                return find_defining_call(text), replace(text, "function wrap" => "function enfold", "size" => "width")
            end
            with_new_server(folder; seed = 2) do send
                # The process finds what the call defines before it read the call.
                @test contains(accept(send, "show", "main", "Point"), "\"slot\": \"$call\"")
                @test contains(accept(send, "uses", "main", "LIMIT"), "\"definitions\": [{\"slot\": \"$call\", \"lines\": [\"place::Int = LIMIT\"]}]")
                @test show_branch(send, "main", "--numbers") == text
                @test contains(accept(send, "test", "main"), "\"passed\": 1")
            end
        end
    end

    @testset "the answers name a call and not each thing that it defines" begin
        with_macro_store() do send, folder, call
            @test refuse(send, "delete", "main", "--from", "2", "wrap") == "{\"error\": \"the call $call defines wrap; write the call without it\"}\n"
            @test refuse(send, "move", "main", "--from", "2", "LIMIT", "other.gl") == "{\"error\": \"the call $call defines LIMIT; move the call\"}\n"
            answer = accept(send, "delete", "main", "--from", "2", call)
            @test contains(answer, "\"changes\": [{\"slot\": \"$call\", \"change\": \"removed\"}]")
            # The macro has an error, and so has each of its two other calls.
            @test [match[1] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\"", answer)] == ["@wrap_at(Any, Any)"; [match.match for match in eachmatch(r"@wrap_at[₀-₉]+", show_branch(send, "main"))]]
            accept(send, "branch", "old", "main")
            @test contains(accept(send, "compare", "main", "old"), "\"changes\": []")
        end
    end

    # Without holders, each request opens the program from the store, so what the call defines comes into the memory while the call goes away.
    @testset "a call goes away with what it defines in a server without holders" begin
        withenv("GIULIA_HOLDERS" => "0") do
            with_macro_store() do send, folder, call
                accept(send, "branch", "edited", "main")
                @test contains(last(send("delete", "main", "--from", "2", call)), "\"changes\": [{\"slot\": \"$call\", \"change\": \"removed\"}]")
                @test !contains(show_branch(send, "main"), "function wrap end")
                @test contains(last(send("set", "edited", "--from", "2"; input = "$call 100 function wrap end")), "\"changes\": [{\"slot\": \"$call\", \"change\": \"changed\", \"version\": {\"old\": 1, \"new\": 2}}]")
                @test !contains(show_branch(send, "edited"), "LIMIT")
            end
        end
    end

    @testset "a macro takes the uses of another macro only" begin
        with_macro_store() do send, folder, call
            change(send, "set", "main"; input = "macro wrap_two(limit, target)\n    return target\nend")
            text, program = show_branch(send, "main"), find_program_number(send, "main")
            for (from, to) in (("@wrap_at", "fold"), ("fold", "@wrap_at"), ("@wrap_at", "LIMIT"), ("LIMIT", "@wrap_at"), ("@wrap_at", "Point"))
                @test refuse(send, "bind", "main", "--from", program, from, to) == "{\"error\": \"only a macro can take the uses of a macro, and a macro can take no other uses\"}\n"
            end
            for (from, to) in (("@wrap_at", "Point.size"), ("Point.size", "@wrap_at"))
                @test refuse(send, "bind", "main", "--from", program, from, to) == "{\"error\": \"a field can take only the uses of another field\"}\n"
            end
            @test show_branch(send, "main") == text
            change(send, "bind", "main", "@wrap_at", "@wrap_two")
            @test show_branch(send, "main") == replace(text, r"^@wrap_at"m => "@wrap_two")
            # A deleted macro is a macro too.
            old = match(r"macro (wrap_two[₀-₉]+)", show_branch(send, "main", "--numbers"))[1]
            change(send, "delete", "main", "@wrap_two")
            program = find_program_number(send, "main")
            @test contains(refuse(send, "bind", "main", "--from", program, "@$old", "fold"), "only a macro can take the uses of a macro")
            change(send, "bind", "main", "@$old", "@wrap_at")
            @test filter(!isempty, split(show_branch(send, "main"), '\n')) == filter(!isempty, split(replace(text, r"macro wrap_two(?s:.*?)\nend\n" => ""), '\n'))
        end
    end

    @testset "an edit of a call takes things away, and the store makes its tables again" begin
        mktempdir() do folder
            call, text = with_new_server(folder; seed = 1) do send
                accept(send, "set", "main", "--from", "1"; input = MACRO_PROGRAM)
                call = find_defining_call(show_branch(send, "main", "--numbers"))
                accept(send, "branch", "old", "main")
                point = match(r"struct (Point[₀-₉]+)\n +(size[₀-₉]+)", show_branch(send, "main", "--numbers"))
                change(send, "set", "main"; input = "$call 100 begin\n    function wrap end\n    abstract type Shape end\nend\n\nstruct Point\n    size::Int\nend\n\n$METHOD_OF_SHAPE")
                text = show_branch(send, "main", "--numbers")
                @test contains(text, "\nstruct $(point[1])\n    $(point[2])::Int\nend\n") && !contains(text, "LIMIT")
                accept(send, "collect")
                @test has_first_call(send, "old")
                return call, text
            end
            process, differences = start_with_spoiled_tables(() -> start_new_server(folder; seed = 1), folder)
            try
                send(arguments...; options...) = send_command(folder, arguments...; options...)
                @test isempty(differences)
                @test show_branch(send, "main", "--numbers") == text && has_first_call(send, "old")
                @test contains(accept(send, "show", "main", "Shape"), "\"slot\": \"$call\"")
                # The type goes away, and its method comes from the store and stays with its number.
                change(send, "set", "main"; input = "$call 100 function wrap end")
                shape = match(r"abstract type (Shape[₀-₉]+)", text)[1]
                @test contains(show_branch(send, "main", "--numbers"), "\nfunction $shape(x::Int)\n")
            finally
                kill(process, Base.SIGKILL), wait(process)
            end
        end
    end

    @testset "the files of git keep the numbers of the calls" begin
        with_new_stores(2) do repository, (send, send_other)
            program = joinpath(repository, "program")
            accept(send, "set", "main", "--from", "1"; input = "$MACRO_PROGRAM\n$METHOD_OF_SHAPE"), accept(send, "save", "main", program), commit_folder(repository)
            accept(send_other, "load", program, "copy")
            text = show_branch(send, "main", "--numbers")
            @test show_branch(send_other, "copy", "--numbers") == text
            # A person changes the file, and both calls with the same text keep their numbers.
            path = joinpath(program, "main.gl")
            write(path, replace(read(path, String), "= 100" => "= 200", "size" => "width")), write_hash(program), commit_folder(repository)
            accept(send_other, "load", program, "copy")
            @test show_branch(send_other, "copy", "--numbers") == replace(text, "= 100" => "= 200", "size" => "width")
        end
    end

    @testset "a merge brings a call back for a method of its function" begin
        with_macro_store() do send, folder, call
            accept(send, "branch", "method", "main"), accept(send, "branch", "deleted", "main")
            change(send, "set", "method"; input = METHOD_OF_WRAP), change(send, "delete", "deleted", call)
            for (from, into) in [("method", "deleted"), ("deleted", "method")]
                accept(send, "branch", "$from-$into", into), accept(send, "merge", from, "$from-$into")
                @test has_first_call(send, "$from-$into") && contains(show_branch(send, "$from-$into"), METHOD_OF_WRAP)
            end
            # Without the method, the call goes away.
            accept(send, "branch", "other", "main"), accept(send, "merge", "deleted", "other")
            @test show_branch(send, "other") == show_branch(send, "deleted")
        end
    end

    @testset "a merge of one definition brings the call that has it" begin
        # Two branches never had the call.
        with_macro_store(; empty_branches = ["point", "user"]) do send, folder, call
            accept(send, "merge", "main", "point", "--only", "Point", "--with-used")
            @test has_first_call(send, "point") && contains(show_branch(send, "point"), "macro wrap_at(limit, target)") && !contains(show_branch(send, "point"), "fold")
            change(send, "set", "main"; input = "function use(point::Point)\n    return LIMIT\nend")
            accept(send, "merge", "main", "user", "--only", "use", "--with-used")
            @test has_first_call(send, "user") && contains(show_branch(send, "user"), "function use(point::Point)\n    return LIMIT\nend")
            # A branch that deleted the call decided already.
            accept(send, "branch", "deleted", "main"), change(send, "delete", "deleted", call)
            @test contains(accept(send, "merge", "main", "deleted", "--only", "Point"), "\"result\": \"deleted deleted it\"")
        end
    end

    @testset "two branches can not define one thing in two calls" begin
        with_macro_store() do send, folder, call
            define(name) = "@wrap_at 5 begin\n    function fold end\n    const $name = 1\nend"
            for name in ("FIRST", "SECOND")
                accept(send, "branch", lowercase(name), "main"), change(send, "set", lowercase(name); input = define(name))
            end
            calls = [match(r"\"slot\": \"(@wrap_at[₀-₉]+)\"", accept(send, "show", lowercase(name), name))[1] for name in ("FIRST", "SECOND")]
            @test contains(refuse(send, "merge", "first", "second"), "two calls define ")
            accept(send, "merge", "first", "second", calls[1])
            @test contains(show_branch(send, "second"), define("SECOND")) && !contains(show_branch(send, "second"), "FIRST")
        end
    end
end
