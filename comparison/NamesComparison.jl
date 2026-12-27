# The tables of names of the compiler against those of Julia: the names that no function can have, and the order of the operators.

"The names that no function can have: the types that `Core` and `Base` give to each module, and the two functions of each module."
function find_julia_names()
    types = [string(name) for owner in (Core, Base) for name in names(owner) if isdefined(owner, name) && getglobal(owner, name) isa Type]
    return sort!(unique!([types; "eval"; "include"]))
end

"The names that no macro can have, without their `@`: the macros that `Core` and `Base` give to each module."
find_julia_macros() = sort!(unique!([string(name)[2:end] for owner in (Core, Base) for name in names(owner) if startswith(string(name), "@")]))

"Compare the names that no function and no macro can have, and the order of the operators, with stock Julia."
function compare_names()
    table = Compiler.make_names()
    @test filter(!isempty, split(Compiler.JULIA_NAMES, ' ')) == find_julia_names()
    @test filter(!isempty, split(Compiler.JULIA_MACROS, ' ')) == find_julia_macros()
    # Two operators have the same order as in Julia. `<|` is not in the language, so its rank only has to be close.
    signs = filter(sign -> sign != "<|" && Base.operator_precedence(Symbol(sign)) > 0 && Compiler.get_rank(Compiler.find_number(table, sign)) > 0, table.texts)
    @test length(signs) > 45
    @test all(sign(Compiler.get_rank(Compiler.find_number(table, one)) - Compiler.get_rank(Compiler.find_number(table, other))) ==
              sign(Base.operator_precedence(Symbol(one)) - Base.operator_precedence(Symbol(other))) for one in signs, other in signs)
end
