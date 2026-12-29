# The programs with tests of their own in the files of `test/program-groups`: stock Julia runs each test of them, and it ends as the test in Giulia says. So a text that an agent
# writes one time is a test of Giulia and a question to stock Julia.

include_comparison("LanguageComparison")

"A call `find_wrong_test(program, endings) == \"\"` of a test in Giulia: the text of the program, and how each test ends that must not pass."
struct ProgramCase
    test::String
    program::String
    endings::Dict{String,String}
end

"Endings that stock Julia does not have, because no limit ends a test there."
const ENDINGS_WITHOUT_JULIA = ("time_over", "crashed", "stopped")

is_call(expression, name) = Meta.isexpr(expression, :call) && first(expression.args) == name

"The program and the endings of an expression that says that `find_wrong_test` finds nothing, or `nothing`."
find_case_arguments(expression) =
    is_call(expression, :(==)) && is_call(expression.args[2], :find_wrong_test) && expression.args[3] == "" ? expression.args[2].args[2:3] : nothing

"Call a function with each expression inside of an expression, and with this one."
function walk_expression(action, expression)
    action(expression)
    expression isa Expr && foreach(part -> walk_expression(action, part), expression.args)
end

"The cases of a file with tests in Giulia. The constants of the file are texts and lists of endings, so stock Julia computes them."
function read_program_cases(path)
    file_module = Module(:TestFile)
    Core.eval(file_module, :(struct Ending; test::String; ending::String; end))
    Core.eval(file_module, :(combine_texts(texts) = join(texts)))
    cases = ProgramCase[]
    for definition in Meta.parseall(read(path, String); filename = path).args
        Meta.isexpr(definition, :const) && Core.eval(file_module, definition)
        Meta.isexpr(definition, :function) || continue
        name = string(definition.args[1])
        walk_expression(definition.args[2]) do expression
            arguments = find_case_arguments(expression)
            arguments === nothing && return
            program, endings = Core.eval(file_module, :(($(arguments...),)))
            push!(cases, ProgramCase(name, program, Dict(ending.test => ending.ending for ending in endings)))
        end
    end
    return cases
end

"How a test of a program ends in stock Julia: `passed`, `failed`, or the type of the exception."
function find_julia_ending(program_module, name)
    try
        return call_in_julia(program_module, Symbol(name)) === true ? "passed" : "failed"
    catch exception
        return write_language_type(string(nameof(typeof(exception))))
    end
end

"The tests of a case that end in another way in stock Julia, each one as its name, its expected ending and the one of stock Julia."
function find_wrong_julia_endings(case::ProgramCase)
    program_module = define_in_julia(case.program)
    names = [String(found[1]) for found in eachmatch(r"^function (test_\w+)\(\)"m, case.program)]
    @test !isempty(names) && issubset(keys(case.endings), ["$name()" for name in names])
    wrong = Tuple{String,String,String}[]
    for name in names
        expected = get(case.endings, "$name()", "passed")
        expected in ENDINGS_WITHOUT_JULIA && continue
        found = find_julia_ending(program_module, name)
        found == expected || push!(wrong, (name, expected, found))
    end
    return wrong
end

function compare_program_tests()
    files = filter(endswith("Test.gl"), readlines(joinpath(ROOT_FOLDER, "test", "program-groups")))
    cases = reduce(vcat, [read_program_cases(joinpath(ROOT_FOLDER, file)) for file in files])
    @test !isempty(cases)
    for case in cases
        @test (case.test, find_wrong_julia_endings(case)) == (case.test, [])
    end
    println("programs: $(length(cases)) programs of $(length(files)) files")
    # The comparison finds an ending that is not the one of stock Julia.
    wrong = ProgramCase("wrong", "function test_no_item()\n    return [1][2] == 1\nend\nfunction test_one()\n    return true\nend\n", Dict("test_one()" => "failed"))
    @test find_wrong_julia_endings(wrong) == [("test_no_item", "passed", "BoundsError"), ("test_one", "failed", "passed")]
end
