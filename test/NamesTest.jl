# Checks the tables of names of the compiler against those of Julia, and its numbers against those of the run process.

"The names that no function can have: the types that `Core` and `Base` give to each module, and the two functions of each module."
function find_julia_names()
    types = [string(name) for owner in (Core, Base) for name in names(owner) if isdefined(owner, name) && getglobal(owner, name) isa Type]
    return sort!(unique!([types; "eval"; "include"]))
end

@testset "the names of the compiler" begin
    table = Compiler.make_names()
    @test filter(!isempty, split(Compiler.JULIA_NAMES, ' ')) == find_julia_names()
    # Two operators have the same order as in Julia. `<|` is not in the language, so its rank only has to be close.
    signs = filter(sign -> sign != "<|" && Base.operator_precedence(Symbol(sign)) > 0 && Compiler.get_rank(Compiler.find_number(table, sign)) > 0, table.texts)
    @test length(signs) > 45
    @test all(sign(Compiler.get_rank(Compiler.find_number(table, one)) - Compiler.get_rank(Compiler.find_number(table, other))) ==
              sign(Base.operator_precedence(Symbol(one)) - Base.operator_precedence(Symbol(other))) for one in signs, other in signs)
end

"The constants of the enums of a text in C whose value is a plain number, or the one after the constant before."
function read_enum_numbers(text)
    numbers = Dict{String,Int}()
    for enum in eachmatch(r"\benum\s*\w*\s*\{([^}]*)\}", replace(text, r"//[^\n]*" => ""))
        number = -1
        for item in split(enum[1], ',')
            name, value = match(r"^\s*(\w+)\s*(?:=\s*(.*?))?\s*$"s, item)
            number = value === nothing ? (number === nothing ? nothing : number + 1) : tryparse(Int, value)
            number === nothing || (numbers[name] = number)
        end
    end
    return numbers
end

# The run process has a list of its own for each kind of number that the compiler writes into the code or into a description.
@testset "the run process gives each number the meaning that the compiler gives it" begin
    numbers = read_enum_numbers(read(joinpath(dirname(@__DIR__), "runtime", "Runtime.h"), String))
    shared = filter(name -> isdefined(Compiler, Symbol(name)), sort!(collect(keys(numbers))))
    @test all(start -> any(startswith(start), shared), ("FACT_", "FAULT_", "VALUE_", "DESCRIPTION_", "PART_", "ARGUMENT_"))
    @test [name => numbers[name] for name in shared if numbers[name] != getglobal(Compiler, Symbol(name))] == []
end
