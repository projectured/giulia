# A variable that gets a value with its own older value inside, as in `n = (n, 1)`. In a loop its type is one step deeper in each pass of the check, so the check must stop at a wider type. Each
# value is compared with stock Julia.

load_helpers("LanguageRun", "LibraryCalls")

using Random: Xoshiro

"The types and the methods of the programs."
const GROWING_TYPES = """
    struct Link{T}
        next::T
    end
    wrap(x::T) where {T} = Link{T}(x)
    pair_up(x) = (x, 1)
    function deepen(x, k::Int)::String
        if k == 0
            return string(x, typeof(x))
        end
        return deepen((x, 1), k - 1)
    end
    function deepen_typed(x::T, k::Int)::String where {T}
        if k == 0
            return string(x, typeof(x))
        end
        return deepen_typed((x, 1), k - 1)
    end
    function grow_typed(x::T, count::Int)::String where {T}
        n = x
        for i in 1:count
            n = (n, i)
        end
        return string(n, typeof(n))
    end
    """

"A body with a loop of three passes and a statement in it. It gives the value and the type of `n`."
write_growing_loop(first, step) = "n = $first\nfor i in 1:3\n$step\nend\nreturn string(n, typeof(n))"

const GROWING_BODIES = [
    [write_growing_loop("nothing", "n = $value") for value in ("(n, 1)", "[n]", "Link(n)", "Some(n)", "n => i", "(a = n, b = i)", "Dict(1 => n)", "(n, n, n)", "[(n, i)]", "wrap(n)", "pair_up(n)")];
    write_growing_loop("(nothing, 1)", "n = (n, 1)"); write_growing_loop("(1, 1)", "n = (n, 1)"); write_growing_loop("(1,)", "n = (n..., i)");
    write_growing_loop("nothing", "n = (((((n,),),),),)"); write_growing_loop("nothing", "n = (n, 1)\nn = ([n], 2)\nn = (3, n)"); write_growing_loop("nothing", "i > 1 && (n = (n, 1))");
    write_growing_loop("nothing", "for j in 1:2\nn = (n, j)\nend");
    "n = nothing\nk = 0\nwhile k < 9\nn = (n, k)\nk += 1\nend\nsum = 0\nwhile n !== nothing\nsum += n[2]\nn = n[1]\nend\nreturn string(sum)";
    "a = nothing\nb = nothing\nfor i in 1:3\na = (b, 1)\nb = [a]\nend\nreturn string(a, b, typeof(a), typeof(b))";
    "n = nothing\ngrow = () -> (n = (n, 1); nothing)\nfor i in 1:3\ngrow()\nend\nreturn string(n)";
    "a = nothing\nb = nothing\nf = () -> (a = (b, 1); nothing)\ng = () -> (b = (a, 2); nothing)\nfor i in 1:3\nf()\ng()\nend\nreturn string(a, b)";
    # The text writes 6 or 7 types inside each other, and the loop adds one more in each pass. With `nothing` inside, the type grows in each pass.
    [write_growing_loop(string("("^depth, value, ",)"^depth), "n = (n,)") for depth in 5:7 for value in ("1", "nothing")];
    "return deepen(nothing, 9)"; "return deepen_typed(nothing, 4)"; "return grow_typed(nothing, 9)"; "return grow_typed((1, 1), 9)"]

@testset "a variable whose value holds its older value has the value of stock Julia" begin
    @test compare_bodies(CALL_LIBRARY, GROWING_TYPES, GROWING_BODIES) == []
end

"The type that the check gives the variable `n` of `f()`, which passes it on."
find_loop_type(first, step) =
    string(get_answer(ask_about("function f()\nn = $first\nfor i in 1:3\n$step\nend\nreturn n\nend\n"), Compiler.ASK_RESULT_TYPE, "f()"))

@testset "only a type that grows in each pass gets wider" begin
    @test find_loop_type("nothing", "n = (n, 1)") == "Union{Nothing,Tuple}"
    @test find_loop_type("nothing", "n = [n]") == "Union{Nothing,Vector}"
    # The text writes these types, or the type stops to grow by itself.
    deep = "(((((((1,),),),),),),)"
    @test find_loop_type(deep, "n = $deep") == "Tuple{"^7 * "Int" * "}"^7
    @test find_loop_type("nothing", "n = $deep") == "Union{Nothing," * "Tuple{"^7 * "Int" * "}"^8
    # A loop that adds to a written type of 6 or 7 types inside each other gets an end too.
    @test [find_loop_type(string("("^depth, "nothing", ",)"^depth), "n = (n,)") for depth in 5:7] == ["Tuple", "Tuple", "Tuple"]
    @test find_loop_type("nothing", "if n === nothing\nn = (1, 2)\nend") == "Union{Nothing,Tuple{Int,Int}}"
end

"""
A random body: some variables without a value at the start, and a loop that puts them into each other. Each variable has one kind of value, and an array always gets the same variable, because two kinds of
values or of arrays have no common type.
"""
function write_random_growth(random)
    names = ["a", "b", "c"][1:rand(random, 1:3)]
    forms = Dict(name => rand(random, ["(NAME, i)", "[$(rand(random, names))]", "(NAME, NAME)", "(1, (NAME, 2))", "[($(rand(random, names)), 1)]", "(i, [NAME])"]) for name in names)
    lines = ["$name = nothing" for name in names]
    push!(lines, "for i in 1:$(rand(random, 2:4))")
    for _ in 1:rand(random, 1:4)
        name = rand(random, names)
        step = "$name = $(replace(forms[name], "NAME" => rand(random, names)))"
        push!(lines, rand(random, [step, step, "if i > 1\n$step\nend", "for j in 1:2\n$step\nend"]))
    end
    push!(lines, "end", "return string($(join(names, ", \" \", ")))")
    return join(lines, "\n")
end

@testset "random variables that hold each other have the values of stock Julia" begin
    random = Xoshiro(558)
    @test compare_bodies(CALL_LIBRARY, GROWING_TYPES, [write_random_growth(random) for _ in 1:40]) == []
end
