# Checks the numbers of the compiler against those of the run process, and that each name that the folder `comparison` takes from the test files is there. The comparison
# `names` of this folder checks the tables of names against those of Julia.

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

module ComparisonDefinitions
include(joinpath(dirname(@__DIR__), "comparison", "Definition.jl"))
end

"The calls of a function in an expression."
function find_calls(name, expression)
    expression isa Expr || return Expr[]
    calls = Expr[call for part in expression.args for call in find_calls(name, part)]
    return Meta.isexpr(expression, :call) && expression.args[1] === name ? [expression; calls] : calls
end

"The texts in an expression."
find_texts(expression) = expression isa String ? [expression] : expression isa Expr ? String[text for part in expression.args for text in find_texts(part)] : String[]

"The names in an expression."
find_symbols(expression) = expression isa Symbol ? [string(expression)] : expression isa Expr ? String[name for part in expression.args for name in find_symbols(part)] : String[]

# The folder `comparison` takes definitions and test sets out of the files of this folder by their names, and no other test runs it.
@testset "each name that a comparison with stock Julia takes from a test file is there" begin
    folder = joinpath(dirname(@__DIR__), "comparison")
    calls = [call for file in filter(endswith(".jl"), readdir(folder)) for call in find_calls(:load_test_definitions, Meta.parseall(read(joinpath(folder, file), String)))]
    filter!(call -> any(part -> part isa String, call.args), calls)
    @test length(calls) > 10
    for call in calls
        file = call.args[findfirst(part -> part isa String, call.args)]
        definitions = ComparisonDefinitions.list_definitions(Meta.parseall(read(joinpath(@__DIR__, "$file.jl"), String)))
        @test (file, setdiff(find_texts(call), [file; ComparisonDefinitions.find_defined_name.(definitions)])) == (file, [])
        # A comparison loads only the names of its list, so a constant that a definition of the list uses must be in the list too.
        names = ComparisonDefinitions.find_defined_name.(definitions)
        constants = names[map(definition -> Meta.isexpr(Meta.isexpr(definition, :macrocall) ? definition.args[end] : definition, :const), definitions)]
        used = union(String[], find_symbols.(definitions[in(find_texts(call)).(names)])...)
        @test (file, setdiff(intersect(constants, used), find_texts(call))) == (file, [])
    end
end
