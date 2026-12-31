# julia.jl <folder>: writes what stock Julia gives for each text of the folder into its file `julia.out`.

include("Things.gl")
const GIVEN = (; a = 7, b = -3, zero = 0, rate = 0.8, low = -2.5, flag = true, name = "pipe", letter = 'k', list = [4, 1, 9], numbers = [1.5, 2.25, -0.5], point = Point{Float64}(1.5, 2.0), pair = (5, "two"), kind = :round,
    closure = x -> x + 3, half = x -> x * 0.5)

open(joinpath(ARGS[1], "julia.out"), "w") do file
    for text in split(read(joinpath(ARGS[1], "texts"), String), '\x04'; keepempty = false)
        try
            code = Expr(:let, Expr(:block, (:($name = GIVEN.$name) for name in keys(GIVEN))...), Meta.parse(text))
            print(file, "= ", Base.invokelatest(repr, Core.eval(Main, code)), '\x04')
        catch exception
            print(file, "! ", nameof(typeof(exception)), " ", sprint(showerror, exception), '\x04')
        end
    end
end
