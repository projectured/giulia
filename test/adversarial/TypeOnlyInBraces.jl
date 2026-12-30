# An executable has a method of an open call only when the program can make a value for it. A struct that stands only in the braces of another type, such as `Point`
# in `Kind{Point}()`, counts here: `Vector{T}(undef, 1)` has elements of it, and `new{T}(size)` leaves a field without a write. The output of the file is the one of
# `giulia test`. A method that is so small that the code of the call copies it would hide a missing one, so `describe` has a loop.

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
