# pairs.jl <file>: each union of two members beside each plain type
include_string(Main, split(read(joinpath(@__DIR__, "gen2.jl"), String), "const NAMES")[1] |> x -> replace(x, r"^using Random"m => ""))
members = ["Nothing", "String", "DataType", "Type{<:Circle}", "Type{<:Round}", "Type{<:Shape}", "Type{Circle}", "Type{Round}", "Type{Shape}", "Type{String}", "Type{<:Union{Circle,Int}}"]
plain = ["Type{<:Round}", "Type{<:Shape}", "Type{<:Union{Round,String}}", "Type{<:Union{Shape,String}}", "Type{<:Union{Circle,String}}", "Type{<:Union{Circle,Square}}", "DataType", "Type"]
out = open(ARGS[1], "w"); print(out, START, "\n%%START\n")
for i in eachindex(members), j in i+1:lastindex(members), other in plain
    union = "Union{$(members[i]),$(members[j])}"
    text = "function pick(x::$union)::Int\n    return 1\nend\n\nfunction pick(x::$other)::Int\n    return 2\nend\n\n"
    space = Module(); include_string(space, START * text)
    expect = String[]; tests = String[]
    for (k, call) in enumerate(["pick($t)" for t in ("Circle", "Round", "Shape", "Square", "String")])
        answer = try string(Base.invokelatest(Core.eval, space, Meta.parse(call))) catch error
            contains(Base.invokelatest(sprint, showerror, error), "is ambiguous") ? "ambiguous" : "none" end
        push!(tests, "function test_$k()::Bool\n    return $call == $(answer in ("ambiguous", "none") ? 99 : answer)\nend\n\n"); push!(expect, "$k $answer $call\n")
    end
    print(out, text, tests..., "%%EXPECT\n", expect..., "%%END\n")
end
close(out)
