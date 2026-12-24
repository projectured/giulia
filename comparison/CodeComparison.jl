# The machine code of a program gives the values of stock Julia, in an executable and in an instance. The arguments come from a text, so that the compiler can not make
# the calls itself.

include_comparison("TypesComparison")

# A program gets each number of its arguments in 8 bytes, and it writes the numbers of its results as a text.
const VALUE_FUNCTIONS = """
    mutable struct ComparisonReader
        text::String
        place::Int
    end

    function read_comparison_Int!(reader::ComparisonReader)::Int
        bits = UInt64(0)
        for index in 0:7
            bits = bits << 8 | UInt64(codeunit(reader.text, reader.place + index))
        end
        reader.place = reader.place + 8
        return reinterpret(Int, bits)
    end

    function read_comparison_Bool!(reader::ComparisonReader)::Bool
        return read_comparison_Int!(reader) == 1
    end

    function write_comparison_value!(parts::Vector{String}, value::Int)
        push!(parts, string(value))
        return nothing
    end

    function write_comparison_value!(parts::Vector{String}, value::Bool)
        push!(parts, string(value))
        return nothing
    end

    function write_comparison_parts(parts::Vector{String})::String
        bytes = UInt8[]
        for part in parts
            for index in 1:ncodeunits(part)
                push!(bytes, codeunit(part, index))
            end
            push!(bytes, UInt8(32))
        end
        return String(copy(bytes))
    end
    """

"The functions that read and write a value of a struct with the fields of a type of Julia."
write_struct_functions(name, type) = """
    function read_comparison_$(name)!(reader::ComparisonReader)::$name
        return $name($(join(("read_comparison_$(describe_type(field_type))!(reader)" for field_type in fieldtypes(type)), ", ")))
    end

    function write_comparison_value!(parts::Vector{String}, value::$name)
    $(join(("    write_comparison_value!(parts, value.$field)\n" for field in fieldnames(type))))    return nothing
    end
    """

"The function that makes the calls of a slot that its text names. Before the arguments of each call stands its number, and so it does before the result."
function write_call_function(number, slot)
    name, types... = Meta.parse(slot).args
    return """
        function run_calls_$number(text::String)::String
            reader = ComparisonReader(text, 1)
            parts = String[]
            while reader.place <= ncodeunits(text)
                write_comparison_value!(parts, read_comparison_Int!(reader))
                write_comparison_value!(parts, $name($(join(("read_comparison_$(type)!(reader)" for type in types), ", "))))
            end
            return write_comparison_parts(parts)
        end
        """
end

write_value(io, value::Union{Int,Bool}) = write(io, hton(Int(value)))
write_value(io, value) = foreach(field -> write_value(io, getfield(value, field)), fieldnames(typeof(value)))

"""
Call each function of a program with some values for each argument, in an executable and in an instance. Return the calls that differ from stock Julia. `make_value` gets
a function that finds a type of Julia by its name, and the name of the type.
"""
function find_code_differences(program, make_value; call_count = 5)
    julia_module = load_in_julia(program)
    find_type(name) = Core.eval(julia_module, Meta.parse(name))
    functions = list_functions(program)
    structs = setdiff(ask_compiler("slots", [program.text]), functions)
    text, calls = Base.invokelatest() do
        parts = [sort_definitions(program.text); VALUE_FUNCTIONS; [write_struct_functions(name, find_type(name)) for name in structs]
                 [write_call_function(number, slot) for (number, slot) in enumerate(functions)]]
        join(parts, '\n'), ["run_calls_$number" => write_calls(find_type, make_value, slot, call_count) for (number, slot) in enumerate(functions)]
    end
    return [difference for is_direct in (false, true) for difference in find_differences(text, calls; is_interpreted = true, is_direct)]
end

"The numbers of some random calls of a slot, as the function of these calls reads them."
function write_calls(find_type, make_value, slot, call_count)
    io = IOBuffer()
    for call in 1:call_count
        write_value(io, call)
        foreach(type -> write_value(io, make_value(find_type, string(type))), Meta.parse(slot).args[2:end])
    end
    return String(take!(io))
end

function compare_with_julia(_, program, make_value; call_count = 5)
    @test isempty(find_errors(program))
    @test find_code_differences(program, make_value; call_count) == []
end

with_store(action) = action(nothing)

function compare_chosen_code()
    random = MersenneTwister(4)
    make_value(find_type, type) = type == "Int" ? rand(random, (-1, 0, 50, 98, 99, 100, typemax(Int), typemin(Int))) : find_type(type)(rand(random, 0:120), rand(random, -3:3))
    compare_with_julia(nothing, make_program(EXAMPLE), make_value; call_count = 20)
    load_test_definitions("CodeTest", "large structs and long chains of if", "structs without data")
end

"Compare `count` random programs with exact types only: the types of the results, and the values of 5 calls of each function."
function compare_random_code(random, count)
    calls = different = 0
    for _ in 1:count
        program = make_program(make_random_program(random; open_types = false))
        calls += 5length(list_functions(program))
        differences = find_code_differences(program, (find_type, type) -> make_random_value(random, find_type, type))
        has_same_types = find_result_types(program) == find_julia_result_types(program)
        isempty(differences) && has_same_types && continue
        different += 1
        println(has_same_types ? "These calls differ: " : "The types of the results differ. ", join(differences, '\n'), "\nin the program:\n$(program.text)\n")
    end
    return (; calls, different)
end
