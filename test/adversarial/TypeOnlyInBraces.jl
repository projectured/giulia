# An executable has a method of an open call only when the program can make a value for it. The builder does not count a struct that stands only in the braces of another type,
# such as `Point` in `Kind{Point}()`. A method with type parameters can make a value of it without its constructor: `Vector{T}(undef, 1)` has elements, and `new{T}(size)`
# leaves a field without a write. The code names only `T`. So the open call `describe(value)` finds no code, and the file ends with "internal error: this file has no code for
# a method that the program selected". `giulia test` gives the right result, and the builder of main 4dcc9c27e makes a file that runs. The value of a struct without fields, as
# `Mark`, is also defined in Julia. A method that is so small that the code of the call copies it hides the fault, so `describe` has a loop.
#
#   julia --project test/runtests.jl test/adversarial/TypeOnlyInBraces.jl

load_helpers("NewServerUse")

const FORMS = [
    ("an element of an array without a write", "describe(make_list(kinds[1])[1])"),
    ("a loop over an array without a write", "describe_all(make_list(kinds[1]))"),
    ("a field without a write", "describe(getfield(make_cell(kinds[1]), :item))")]

@testset "$name with the type $type from the braces of another type" for (name, value) in FORMS, type in ("Point", "Mark")
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                struct Point
                    x::Int
                end

                struct Mark
                end

                struct Kind{T}
                end

                mutable struct Cell{T}
                    size::Int
                    item::T

                    function Cell{T}(size::Int) where {T}
                        return new{T}(size)
                    end
                end

                function make_list(kind::Kind{T}) where {T}
                    return Vector{T}(undef, 1)
                end

                function make_cell(kind::Kind{T}) where {T}
                    return Cell{T}(1)
                end

                function describe(value)::String
                    return "another"
                end

                function describe(value::$type)::String
                    text = "$type"
                    for index in 1:3
                        text = string(text, " ", index)
                    end
                    return text
                end

                function describe_all(values)::String
                    text = ""
                    for value in values
                        text = string(text, describe(value))
                    end
                    return text
                end

                function make_text()::String
                    kinds = Any[Kind{$type}()]
                    return $value
                end

                function test_text()
                    return make_text() == "$type 1 2 3"
                end

                function main()
                    println(make_text())
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 1")
            path = joinpath(folder, "file")
            @test first(send("build", "main", "main()", path)) == 0
            output, errors = IOBuffer(), IOBuffer()
            process = run(pipeline(ignorestatus(`$path`); stdout = output, stderr = errors))
            @test (process.exitcode, String(take!(output)), first(split(String(take!(errors)), "\n"))) == (0, "$type 1 2 3\n", "")
        end
    end
end
