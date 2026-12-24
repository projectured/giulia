# Checks the numbers of the compiler against those of the run process. The comparison `names` of the folder `comparison` checks the tables of names against those of Julia.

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
