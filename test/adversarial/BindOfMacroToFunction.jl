# Fault 248, of the branch `macro-forms`, found on 5d49af335 before its land. `bind` connects the calls of a macro to an ordinary function, and `show` then writes the name of the function without its first letter behind the `@`:
#
#   giulia bind main --from 2 @document double
#   giulia show main                              @ouble₅ 1                 in place of `double`
#
# `save` writes `@ouble` into the files of git too, and another store reads there a macro `@ouble`, which nobody has. So the program is another one after `save` and `load`.
# `bind double LIMIT`, with a constant in place of the function, has a right text and the error "LIMIT is no function". So the test takes both: the command refuses, or the text is right.
#
#   julia --project test/runtests.jl test/adversarial/BindOfMacroToFunction.jl

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "NewStoreUse")

const CALLED_MACRO = """
    # group main.gl

    macro document(target)
        return target
    end

    @document 1

    function use(x::Int)
        @document println(x)
        return x
    end

    function double(x::Int)
        return 2 * x
    end
    """

"The slots and the messages of the errors in an answer, without the small numbers."
read_errors(answer) = sort!([replace(string(item["slot"], ": ", item["message"]), r"[₀-₉]+" => "") for item in first(read_json_value(answer))["errors"]])

@testset "a macro and a function are two kinds of things for bind" begin
    with_new_stores(2) do repository, (send, send_other)
        @test first(send("set", "main", "--from", "1", "--whole"; input = CALLED_MACRO)) == 0
        before = last(send("show", "main"))
        code, answer = send("bind", "main", "--from", "2", "@document", "double")
        text = last(send("show", "main"))
        if code != 0
            @test text == before
        else
            @test !contains(text, "@ouble")
            folder = joinpath(repository, "program")
            @test first(send("save", "main", folder)) == 0
            commit_folder(repository)
            code, loaded = send_other("load", folder, "copy")
            @test code == 0
            # The same program has the same errors in each store.
            @test read_errors(loaded) == read_errors(answer)
        end
    end
end
