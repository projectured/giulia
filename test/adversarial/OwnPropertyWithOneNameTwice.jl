# Fault 112. The code of an own `getproperty` or `setproperty!` for one name reads the field of the wrong struct when an inner variable has the name of the object. In
# `for part in getfield(sheet, :parts); getfield(part, name)` the variable is `part`, and all is right. With `for sheet in getfield(sheet, :parts); getfield(sheet, name)`, the
# compiler puts the field of the outer struct beside the inner variable, and the run stops with "Part has no field size₁₂₃". Stock Julia gives the field of the part.
# `put_name!` in compiler/TypeMatch.gl compares only the name of the variable. `gives_name` looks for a second variable with the name of the symbol, but nothing
# looks for a second variable with the name of the object. The use `getproperty(sheet, Symbol("size"))` runs the ordinary code and is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/OwnPropertyWithOneNameTwice.jl

load_helpers("NewServerUse")

const BODIES = [
    ("a loop", "for sheet in getfield(sheet, :parts)\n        return getfield(sheet, name)\n    end\n    return 0", "5"),
    ("an argument of a closure", "read_it = sheet -> getfield(sheet, name)\n    return read_it(getfield(sheet, :parts)[1])", "5"),
    ("a local function", "read_it(sheet) = getfield(sheet, name)\n    return read_it(getfield(sheet, :parts)[1])", "5"),
    ("`isdefined` of an exception", "try\n        error(\"no\")\n    catch sheet\n        return isdefined(sheet, name)\n    end", "false"),
    ("`hasfield` of a type", "for sheet in getfield(sheet, :parts)\n        return hasfield(typeof(sheet), name)\n    end\n    return 0", "true"),
    ("another name for the inner variable", "for part in getfield(sheet, :parts)\n        return getfield(part, name)\n    end\n    return 0", "5")]

@testset "an own `getproperty` with a second variable that has the name of the object" begin
    mktempdir() do folder
        with_new_server(folder) do send
            parts = join("""
                struct Sheet$index
                    size::Int
                    parts::Vector{Part}
                end

                function Base.getproperty(sheet::Sheet$index, name::Symbol)::Any
                    $body
                end

                function test_text_$index()
                    return string(Sheet$index(1, [Part(5)]).size) == "$result"
                end

                function test_value_$index()
                    return string(getproperty(Sheet$index(1, [Part(5)]), Symbol("size"))) == "$result"
                end

                """ for (index, (_, body, result)) in enumerate(BODIES))
            code, answer = send("set", "main", "--all"; input = "struct Part\n    size::Int\nend\n\n" * parts)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for (index, (name, _, _)) in enumerate(BODIES), kind in ("text", "value")
                @test (name, kind, contains(answer, "\"test\": \"test_$(kind)_$index()\"")) == (name, kind, false)
            end
            @test contains(answer, "\"passed\": $(2 * length(BODIES))")
        end
    end
end

@testset "an own `setproperty!` with a second variable that has the name of the object" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = """
                mutable struct Part
                    size::Int
                end

                mutable struct Sheet
                    size::Int
                    parts::Vector{Part}
                end

                function Base.setproperty!(sheet::Sheet, name::Symbol, value::Int)
                    for sheet in getfield(sheet, :parts)
                        setfield!(sheet, name, value)
                    end
                    return value
                end

                function test_text()
                    sheet = Sheet(1, [Part(5)])
                    sheet.size = 7
                    return sheet.size == 1 && sheet.parts[1].size == 7
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 1")
        end
    end
end
