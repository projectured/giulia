# Fault 58, on main c15bc21c8 and on closure-in-open-type 520b027bd. One text in 16 new branches of one store gives two different answers. The numbers of the methods are
# random, the compiler asks for the result types of the methods in the order of these numbers, and the first answer decides who gets the error of a circle.
# The plan is plan/pending/the-compiler-names-all-and-never-picks-one.md. Its second case, methods that call each other, is the second program here. The first program is a
# case that the plan does not name: `get_part(Outer)` calls itself, and another method of the function has an error. Then `get_part(Outer)` has the error of the circle in some
# branches, and in the other ones it has no error and waits for `get_part(Inner)`. The test fails until the plan is done:
#
#   julia --project test/runtests.jl test/adversarial/SameAnswerForOneText.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const TWO_TYPES = """
    struct Inner
        value::Any
    end

    struct Outer
        value::Any
    end

    """

@testset "one text gives one answer: $name" for (name, methods) in (
        ("a circle beside a method with an error", """
            function get_part(x::Inner)
                missing_function(x)
                return 1
            end

            function get_part(x::Outer)
                return get_part(x.value)
            end
            """),
        ("a circle through two methods", """
            function get_part(x::Inner)
                return get_all(x.value)
            end

            function get_part(x::Outer)
                return get_all(x.value)
            end

            function get_all(x::Union{Inner,Outer})
                return get_part(x)
            end
            """))
    mktempdir() do folder
        with_new_server(folder) do send
            answers = Set{String}()
            for index in 1:16
                branch = "branch$index"
                code, made = send("branch", branch, "main")
                @test code == 0
                program = match(r"\"program\": (\d+)", made).captures[1]
                _, answer = send("set", branch, "--from", program, "--all"; input = TWO_TYPES * methods)
                push!(answers, match(r"\"errors\": .*?\"blocked_count\": \d+"s, answer).match)
            end
            @test length(answers) == 1
        end
    end
end
