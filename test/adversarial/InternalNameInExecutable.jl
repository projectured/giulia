# A run comes to a wrong part of a general code, such as `x + 1` with a `Point`. The test and the server name the types and the functions: "`+` needs two numbers, it gets Point and
# Int". The executable of the same program writes the internal names of the store: "`+` needs two numbers, it gets ~hjklq4avaq and Int". The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/InternalNameInExecutable.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the reason of an executable that stops in a general code has the names of the program" begin
    point = "struct Point\n    x::Int\nend\n\n"
    uses = ["an operation" => "function use(value::T) where {T}\n    return value + 1\nend\n",
            "a call" => "function take(value::Int)\n    return value\nend\n\nfunction use(value::T) where {T}\n    return take(value)\nend\n",
            "a result" => "function use(value::T)::Int where {T}\n    return value\nend\n",
            "a field" => "function use(value::T) where {T}\n    return Point(value)\nend\n",
            # Fault 140: here only the name of the field is an internal one.
            "a field for a type" => "struct Choice\n    type::DataType\nend\n\nstruct Tag{T}\n    point::Point\nend\n\nfunction choose(tag::Tag{T}) where {T}\n    return Choice(T)\nend\n\nfunction use(value::T) where {T}\n    choose(Tag{Vector}(value))\n    return 0\nend\n",
            "a loop" => "function use(value::T) where {T}\n    for part in value\n        return part\n    end\n    return 0\nend\n"]
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (name, text)) in enumerate(uses)
                @testset "$name" begin
                    branch = "edit-$place"
                    file = joinpath(folder, branch)
                    send("branch", branch, "main")
                    code, _ = send("set", branch, "--all"; input = point * text * "\nfunction main_run()\n    println(use(Point(1)))\nend\n")
                    @test code == 0
                    code, _ = send("build", branch, "main_run()", file)
                    @test code == 0
                    errors = IOBuffer()
                    run(pipeline(ignorestatus(`$file`); stdout = devnull, stderr = errors))
                    reason = String(take!(errors))
                    @test contains(reason, "Point") || contains(reason, "Int") || contains(reason, "DataType")
                    @test !contains(reason, "~")
                end
            end
        end
    end
end
