# `deepcopy` of the library: a copy of a value with all that it holds. A program writes a method of `deepcopy_internal` for its own struct, and each other struct is an error. Stock Julia runs the same calls
# with its own function. It copies each struct without such a method, and this test says so.

load_helpers("LibraryCalls")

const COPY_LIBRARY = CALL_LIBRARY * read_groups("deepcopy.gl")

const COPY_TYPES = """
    mutable struct Thing
        items::Vector{Int}
        size::Int
    end
    function deepcopy_internal(value::Thing, copies::IdDict)
        if haskey(copies, value)
            return copies[value]::Thing
        end
        result = Thing(deepcopy_internal(value.items, copies), value.size)
        copies[value] = result
        return result
    end
    function open_value(value)::Any
        return value
    end
    """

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
    ["return string(deepcopy($value), deepcopy(open_value($value)))" for value in ("1", "2.5", "true", "\"a\"", "'c'", ":s", "nothing", "1:3", "UInt8(3)", "SubString(\"abc\", 2)", "[1.5]", "()")]...]

@testset "a copy has all that the value holds" begin
    @test compare_bodies(COPY_LIBRARY, COPY_TYPES, COPY_BODIES; julia_head = "import Base: deepcopy_internal\n") == []
end

# A struct that can not change has a list here, so the same value is no copy.
@testset "a struct without a method is an error, and never the same value" begin
    program = compile_program(string(COPY_LIBRARY, "\n", COPY_TYPES, "struct Plain\n    items::Vector{Int}\nend\n",
                                     write_runs(["return string(deepcopy(open_value(Plain([1]))) isa Plain)", "return string(length(deepcopy(Any[Plain([1])])))", "return string(deepcopy(Plain([1])) isa Plain)"])))
    for result in run_calls(program, ["run_1" => "", "run_2" => "", "run_3" => ""])
        @test startswith(result.text, "throws MethodError: no method matching deepcopy_internal(::Plain, ::IdDict{Any, Any})")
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
