# Fault 175, found on cf8b0b2e8 and also there on a48176bf8. Two methods without a winner stop the run, and the edit gives no warning when a method has a type parameter at two places:
#
#   function tell(x::T, y::T)::Int where {T}      function tell(x::Int, y::Any)::Int
#
# For the values 1 and 1, stock Julia throws the MethodError "tell(::Int64, ::Int64) is ambiguous", and Giulia stops the run. Decision 112 says about the warnings: "Nothing is missed".
# The same loss is there for `Pack{S,S}` with a limit of `S`, and for `Mid{T}` with `Pack{Int,T}` beside `Mid` with `Pack{<:Any,Int}`. Without a limit, `Pack{S,S}` gives the warning.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/WarningForMethodsWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an edit warns about two methods with a type parameter that have no winner" begin
    program(first_head, second_head, value) = """
        abstract type Mid{T} end
        struct Box{T} <: Mid{T}
            item::T
        end
        struct Pack{A,B}
            a::A
            b::B
        end
        function open_it(x)::Any
            return x
        end
        function tell$first_head
            return 1
        end
        function tell$second_head
            return 2
        end
        function call_it(x, y)::Int
            return tell(x, y)
        end
        function test_tell()
            return call_it($value) > 0
        end
        """
    for (first_head, second_head, value) in (("(x::Pack{S,S}, y)::Int where {S}", "(x, y::Pack{S,S})::Int where {S}", "open_it(Pack(1, 1)), open_it(Pack(1, 1))"),
                                             ("(x::T, y::T)::Int where {T}", "(x::Int, y::Any)::Int", "open_it(1), open_it(1)"),
                                             ("(x::Pack{S,S}, y)::Int where {S<:Integer}", "(x, y::Pack{S,S})::Int where {S<:Integer}", "open_it(Pack(1, 1)), open_it(Pack(1, 1))"),
                                             ("(x::Mid{T}, y::Pack{Int,T})::Int where {T}", "(x::Mid, y::Pack{<:Any,Int})::Int", "open_it(Box(1)), open_it(Pack(1, 1))"))
        @testset "tell$first_head and tell$second_head" begin
            with_new_server(mktempdir()) do send
                answer = send("set", "main", "--all"; input = program(first_head, second_head, value))[2]
                @test contains(send("test", "main", "--all")[2], "none of them accepts fewer types")
                @test contains(answer, "\"warnings\"")
            end
        end
    end
end
