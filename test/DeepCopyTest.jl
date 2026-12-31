# `deepcopy` of the library: a copy of a value with all that it holds. Stock Julia runs the same calls with its own function. A struct needs no method, and a program can write one of `deepcopy_internal`.
# `DeepCopyStructTest.jl` has the copies of structs, because one file with all these programs needs more memory than a test file can have.

load_helpers("DeepCopyPrograms")

const COPY_BODIES = [
    "old = [[1, 2], [3]]\nnew = deepcopy(old)\nold[1][1] = 9\nreturn string(old, new, old[1] === new[1])",
    "part = [1]\nnew = deepcopy([part, part])\npush!(new[1], 2)\nreturn string(new, part, new[1] === new[2])",
    "old = Any[1]\npush!(old, old)\nnew = deepcopy(old)\nreturn string(new[2] === new, new[2] === old, length(new))",
    """
    old = Dict{String,Any}("a" => [1], "b" => Dict{String,Any}("c" => 1.5, "d" => nothing), "e" => (1, [2]), "f" => :x)
    new = deepcopy(old)
    push!(old["a"], 2)
    push!(old["e"][2], 7)
    old["b"]["c"] = 3
    return string(new["a"], new["b"]["c"], new["e"], new["f"], length(new), typeof(new))""",
    "old = Set([1, 2])\nnew = deepcopy(old)\npush!(new, 3)\nreturn string(length(old), length(new))",
    "old = \"a\" => [1]\nnew = deepcopy(old)\npush!(old.second, 2)\nreturn string(new)",
    "old = Thing([1], 2)\nnew = deepcopy([old, old])\npush!(old.items, 2)\nreturn string(new[1].items, new[1] === new[2], new[1].size)",
    "old = Any[Thing([1], 2)]\nnew = deepcopy(old)\npush!(old[1].items, 2)\nreturn string(new[1].items, length(new))",
    "old = (1, [2])\nnew = deepcopy(old)\npush!(old[2], 3)\nreturn string(new, new isa Tuple{Int,Vector{Int}}, deepcopy(open_value(old)), deepcopy([(1, 2)]), deepcopy(Dict(:a => (1, \"b\"))))",
    "old = fill([1], 1, 2)\nnew = deepcopy(old)\npush!(old[1], 2)\nreturn string(old, new, new[1, 1] === new[1, 2], new === old)",
    "part = zeros(Int, 1, 2)\nnew = deepcopy(Any[part, part])\npart[1] = 5\nreturn string(part, new, new[1] === new[2])",
    "old = Matrix{Any}(undef, 1, 2)\nold[1] = 1\nold[2] = old\nnew = deepcopy(old)\nreturn string(new[2] === new, new === old, new[1])",
    "old = falses(1, 2)\nnew = deepcopy(Any[old, old])\nold[1] = true\nreturn string(old, new, new[1] === new[2])",
    ["return string(deepcopy($value), deepcopy(open_value($value)))" for value in ("1", "2.5", "true", "\"a\"", "'c'", ":s", "nothing", "1:3", "UInt8(3)", "SubString(\"abc\", 2)", "[1.5]", "()")]...]

@testset "a copy has all that the value holds" begin
    matrix_groups = read_groups("fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl")
    @test compare_bodies(string(COPY_LIBRARY, "\n", matrix_groups), COPY_TYPES, COPY_BODIES; julia_head = "import Base: deepcopy_internal\n") == []
end

@testset "an `IdSet` finds its keys in the copy" begin
    program = compile_program(string(COPY_LIBRARY, "\n", FIELD_TYPES, write_runs(["""
        key = Ring("a", nothing)
        old = IdSet{Any}()
        push!(old, key)
        new = deepcopy(Any[key, old])
        return string(new[1] in new[2], key in new[2], length(new[2]))"""])))
    @test [result.text for result in run_calls(program, ["run_1" => ""])] == ["truefalse1"]
end

@testset "only the library makes a struct without its constructor" begin
    message = "only the library can call `Base._new_struct`, in its method of `deepcopy_internal` for each value"
    for text in ("function copy_value(value)\n    return Base._new_struct(value, Any[nothing])\nend",
                 "struct Label\n    size::Int\nend\nfunction deepcopy_internal(value::Label, copies::Int)\n    return Base._new_struct(value, Any[1, nothing])\nend")
        @test any(error -> contains(last(error), message), find_errors(ask_about(text)))
    end
end

@testset "an exception keeps another one with its calls" begin
    bodies = ["""
        text = ""
        try
            error("a")
        catch exception
            kept = CapturedException(exception, catch_backtrace())
            text = string(typeof(kept.ex), first(split(sprint(showerror, kept), '\\n')), kept isa Exception)
        end
        return text""", """
        text = ""
        try
            try
                text = string([1][3])
            catch exception
                throw(CapturedException(exception, catch_backtrace()))
            end
        catch exception
            text = string(typeof(exception), exception.ex isa BoundsError)
        end
        return text"""]
    @test compare_bodies(CALL_LIBRARY * read_groups("exception.gl"), "", bodies) == []
end
