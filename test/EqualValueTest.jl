# `==`, `isequal` and `hash` of a `Some` and of a command, also as keys and in other values. Stock Julia runs the same calls with its own functions.

load_helpers("LibraryCalls")

const VALUE_LIBRARY = CALL_LIBRARY * read_groups("path.gl", "task.gl", "file.gl", "stream.gl", "standard.gl", "environment.gl", "command.gl", "pipe.gl", "process.gl", "write.gl")

"Two values that are equal in Julia, or that differ in one part."
const VALUE_PAIRS = ["Some([1])" => "Some([1])", "Some([0x1])" => "Some([1])", "Some([1])" => "Some([2])", "Some(1)" => "Some(1)", "Some(1)" => "Some(1.0)", "Some(0x1)" => "Some(1)", "Some(1)" => "Some(2)",
                     "Some(nothing)" => "Some(nothing)", "Some(\"a\")" => "Some(\"a\")", "Some(\"a\")" => "Some(:a)", "Some(1)" => "1", "Some(Some([1]))" => "Some(Some([1]))", "Some(NaN)" => "Some(NaN)",
                     "Some(0.0)" => "Some(-0.0)", "Some{Any}([1])" => "Some([1])", "Some(`ls`)" => "Some(`ls`)",
                     "[Some([1])]" => "[Some([1])]", "(Some([1]), 1)" => "(Some([1]), 1)", "(1 => Some([1]))" => "(1 => Some([1]))", "Dict(1 => Some([1]))" => "Dict(1 => Some([1]))",
                     "`ls -l`" => "`ls -l`", "`ls -l`" => "`ls`", "`ls -l`" => "`ls \$(\"-l\")`", "Cmd(`ls`; dir = \"/\")" => "Cmd(`ls`; dir = \"/\")", "Cmd(`ls`; dir = \"/\")" => "`ls`",
                     "ignorestatus(`ls`)" => "`ls`", "ignorestatus(`ls`)" => "ignorestatus(`ls`)", "detach(`ls`)" => "`ls`", "setenv(`ls`, [\"A=1\"])" => "setenv(`ls`, [\"A=1\"])", "setenv(`ls`, [\"A=1\"])" => "setenv(`ls`, [\"A=2\"])",
                     "setenv(`ls`, String[])" => "`ls`", "[`ls`]" => "[`ls`]"]

"A function for two values whose types only the run knows. It compiles one time for all pairs."
const OPEN_FUNCTION = """
function compare_open_values(one, two)::String
    return string(one == two, " ", isequal(one, two), " ", hash(one) == hash(two), " ", length(Set(Any[one, two])), " ", haskey(Dict{Any,Int}(one => 1), two), " ", one in Any[two])
end
"""

"The calls for one pair: with the types of the values, and with open types."
write_pair_calls((one, two)) = ["string($one == $two, $one != $two, isequal($one, $two), hash($one) == hash($two))", "compare_open_values(Any[$one][1], Any[$two][1])"]

const VALUE_CALLS = ["length(unique([Some([1]), Some([1]), Some([2])]))", "findfirst(==(Some([1])), [Some([2]), Some([1])])", "Dict(Some([1]) => 1)[Some([1])]", "Dict(`ls` => 1)[`ls`]", "length(Set([`ls`, `ls`, `ls -l`]))"]

@testset "equal values of a Some and of a command" begin
    calls = [mapreduce(write_pair_calls, vcat, VALUE_PAIRS); VALUE_CALLS]
    @test compare_bodies(VALUE_LIBRARY, OPEN_FUNCTION, write_body.(calls)) == []
end
