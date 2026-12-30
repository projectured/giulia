# A general code makes a place without a value whose type is the one of a closure with a variable from outside: an element of `Vector{T}(undef, 1)`, or a field that
# `new` leaves out (fault 78). A read of the place throws an `UndefRefError`, and `isdefined` gives `false`, as in stock Julia. A call of an empty value must never
# end the process.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the type of $name in an empty place: $question" for (name, argument) in (("a closure with an open call", "open_it(make_joiner(\"a\"))"), ("a closure with an exact call", "make_joiner(\"a\")")),
        (question, call) in (("an element", "read_element"), ("a field", "read_field"), ("`isdefined`", "is_empty"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main", "--all"; input = """
                mutable struct Keeper{T}
                    action::T

                    function Keeper{T}() where {T}
                        return new{T}()
                    end
                end

                function open_it(x)::Any
                    return x
                end

                function make_joiner(text)
                    return x -> string(x, text)
                end

                function read_element(action::T) where {T}
                    actions = Vector{T}(undef, 1)
                    try
                        return actions[1](1) == ""
                    catch exception
                        return exception isa UndefRefError
                    end
                end

                function read_field(action::T) where {T}
                    keeper = Keeper{T}()
                    try
                        return keeper.action(1) == ""
                    catch exception
                        return exception isa UndefRefError
                    end
                end

                function is_empty(action::T) where {T}
                    return !isdefined(Keeper{T}(), :action)
                end

                function test_call()
                    return $call($argument)
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
