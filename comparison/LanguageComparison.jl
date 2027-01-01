# Random programs of the whole language: Giulia and stock Julia give the same results, and what the compiler says about each method holds in the run of stock Julia.

module CompilerInJulia
const FOLDER = joinpath(dirname(@__DIR__), "compiler")
end

include("ProgramRun.jl")
load_test_definitions("StockJulia")
foreach(load_test_definitions, ("RandomOperation", "RandomProgram", "RandomTypeParameter", "RandomOpenTuple", "RandomListCall", "RandomConstant", "RandomShortForm", "RandomLanguageProgram"))
load_test_definitions("LanguageText", "TEXT_FUNCTIONS", "DESCRIPTION_FUNCTIONS", "LANGUAGE_PROGRAM", "read_library_group")
load_test_definitions("LanguageTest", "EXCEPTION_FUNCTIONS", "FAULTS", "FAULTS_WITH_MISSING_FIELD", "MADE_EXCEPTIONS", "LANGUAGE_ARGUMENTS", "make_language_calls")
load_test_definitions("LanguageRun", "find_thrown_types", "can_throw", "run_in_julia", "describe_wrong_index", "NUMBER_MESSAGES", "describe_in_julia", "define_struct_prints",
                      "define_in_julia", "sort_unions", "is_same", "has_reached_limit", "NO_WINNER_FACT", "is_no_winner")
load_test_definitions("ExecutableComparison", "find_file_reason")
load_test_definitions("KeptObjects"; except = ("describe_body_slot", "read_definition", "list_result_objects"))
load_test_definitions("CallDepths")
load_test_definitions("PlaceOrder")
load_test_definitions("LanguageComparison", "TEXT_MODULE", "CHECKED_TEXT_MODULE", "compare_language_programs", "divide_differences", "is_type_refusal",
                      "is_missing_operation", "compare_selections", "find_julia_selection", "write_julia_signature", "write_slot_type", "normalize_signature")

"Call a function or a type of a program that stock Julia just loaded."
call_in_julia(program_module, name, arguments...) = Base.invokelatest(Base.invokelatest(getglobal, program_module, name), arguments...)

"""
Run in stock Julia the tests that the language has in its own programs, so that each value that they expect is the one of stock Julia. A full stack has another
rule there, so the test of its case is left out.
"""
function compare_language_tests()
    text = join((read(joinpath(ROOT_FOLDER, file), String) for file in eachline(joinpath(ROOT_FOLDER, "test", "language-groups"))), '\n')
    program = define_in_julia(text)
    names = [String(found[1]) for found in eachmatch(r"^function (test_\w+)\(\)"m, text)]
    @test length(names) > 200
    for name in setdiff(names, ["test_language_fail_deep_calls"])
        @test (name, call_in_julia(program, Symbol(name))) == (name, true)
    end
end

"Each call of the language program gives the result or the reason and the exception of stock Julia, in an executable and in an instance."
function compare_language_calls()
    for is_direct in (true, false)
        @test find_differences(LANGUAGE_PROGRAM, make_language_calls(); is_direct) == []
    end
end

"Stock Julia runs a program without the conditions of its structs, without its restrictions and without its `declares`."
function compare_programs_without_rules()
    text = "mutable struct List\n    items::Vector{Int}\n    count::Int\nend\n\nmaintains(List, list -> 0 <= list.count && list.count <= length(list.items))\n\n" *
           "function run_count(text::String)\n    list = List([1, 2, 3], ncodeunits(text))\n    if list.count == 2\n        return \"two\"\n    end\n    return text\nend\n"
    @test find_differences(text, ["run_count" => "ab", "run_count" => ""]) == []
    text = "const Algorithm = restrictions(!outside_effect, ends)\n\nconst LIMIT = 8\n\nkeeps(run_half, Algorithm)\n\nfunction run_half(text::String)\n    requires(LIMIT > 0)\n" *
           "    keeps(Algorithm, !writes)\n    if div(LIMIT, ncodeunits(text)) == 4\n        return \"half\"\n    end\n    return text\nend\n"
    @test find_differences(text, ["run_half" => "ab", "run_half" => ""]) == []
    text = "function get_half(whole::Int)\n    requires(whole >= 0)\n    declares(terminates(decreases = whole))\n    return div(whole, 2)\nend\n" *
           "function get_third(whole::Int)\n    declares(terminates)\n    return div(whole, 3)\nend"
    program_module = define_in_julia(text)
    @test call_in_julia(program_module, :get_half, 8) == 4 && call_in_julia(program_module, :get_third, 9) == 3
    @test_throws "the caller broke `whole >= 0` of `get_half(Int)`" call_in_julia(program_module, :get_half, -2)
end

"A program that uses each form of a fact, behind the definitions of the section `A program with facts in plain Julia`."
const FACTS_PROGRAM = """
    struct NotFound <: Exception
    end

    mutable struct Shape
        size::Int
    end

    const Query = restrictions(!outside_effect, ends)

    function find_place(items::Vector{Int}, item::Int, first::Int)::Int
        declares(!outside_effect, throws(NotFound, BoundsError), ends(measure = length(items) - first + 1))
        # each fact without a value
        declares(!writes, same_result)
        first > length(items) && throw(NotFound())
        return items[first] == item ? first : find_place(items, item, first + 1)
    end

    function grow(shape::Shape, depth::Int)::Int
        declares(writes(shape), !throws, !makes, ends(depth = 50))
        shape.size += 1
        return depth == 0 ? shape.size : grow(shape, depth - 1)
    end

    function copy_places(items::Vector{Int})::Vector{Int}
        declares(makes(bytes = 8 * length(items) + 48))
        return copy(items)
    end

    keeps(copy_places, Query, !writes)

    function test_facts()
        declares(outside_effect)
        return find_place([5, 6, 7], 7, 1) == 3 && grow(Shape(1), 2) == 4 && copy_places([1, 2]) == [1, 2]
    end
    """

"The definitions that the document gives let plain Julia run a program with facts, and the field of a struct is the one form that stops there."
function compare_facts_in_plain_julia()
    document = read(joinpath(ROOT_FOLDER, "documentation", "package", "compiler", "language.md"), String)
    definitions = match(r"### A program with facts in plain Julia\n.*?```julia\n(.*?)```"s, document)[1]
    plain = Module()
    Base.include_string(plain, definitions * FACTS_PROGRAM)
    @test call_in_julia(plain, :test_facts)
    @test find_errors(ask_about(FACTS_PROGRAM)) == []
    field = "function grow_field(shape::Shape)\n    declares(writes(Shape.size))\n    shape.size += 1\n    return shape.size\nend\n"
    @test find_errors(ask_about(FACTS_PROGRAM * field)) == []
    Base.include_string(plain, field)
    message = try
        call_in_julia(plain, :grow_field, call_in_julia(plain, :Shape, 1))
    catch exception
        sprint(showerror, exception)
    end
    @test startswith(message, "FieldError: type DataType has no field `size`, available fields: ")
end

"""
An instance stops a call that needs a type which the code of its run does not name. The comparison counts this stop as `limited` and runs the call in an executable. A difference
there still counts, which the second function of stock Julia shows, because it gives another number.
"""
function compare_refused_types()
    measure = "function measure(value::T) where {T}\n    return length(T[])\nend\n"
    for (julia_measure, count) in (measure => 0, replace(measure, "length(T[])" => "length(T[]) + 1") => 1)
        @test Base.invokelatest(count_refused_types, measure, define_in_julia(julia_measure)) == (1, count, 1, 0)
    end
end

"The calls that differ in an instance, those that differ in an executable too, and how many calls count as `limited` and as `no_winner`."
function count_refused_types(known_text, known)
    text = "function hide(value)::Any\n    return value\nend\n\nfunction run_type(text::String)\n    return string(measure(hide(Int8(1))))\nend\n"
    refused = find_differences(text, ["run_type" => "a"]; known_text, known, is_interpreted = true)
    (; differences, limited, no_winner) = divide_differences(text, refused, define_in_julia(text; known, is_interpreted = true); known_text, known)
    return length(refused), length(differences), limited, no_winner
end

"The result and the arguments of a call hold only what the summary of its method says, and the calls that wait inside it are never more than its depth."
function compare_summaries()
    counts = compare_kept_objects(MersenneTwister(1), 6)
    @test counts.different == 0
    @test counts.checked >= 200 && counts.results >= 100 && counts.kept >= 20 && counts.fresh >= 20
    counts = compare_kept_objects(MersenneTwister(1), 2; given_forms = OBJECT_FORMS)
    @test counts.different == 0
    @test all(>=(8), (counts.caught, counts.references, counts.scoped, counts.tasks))
    count_faults(change!; options...) = compare_kept_objects(MersenneTwister(1), 2; change!, options...).different
    # The check finds a summary that misses what the result is, what it holds, or what an argument keeps. It also finds a result that is not fresh.
    for change! in ((slot, summary) -> summary.given = 0, (slot, summary) -> summary.held = 0,
                    (slot, summary) -> foreach(empty!, (summary.keepers, summary.kept_objects)),
                    (slot, summary) -> summary.values[Compiler.FACT_FRESH_RESULT] = Compiler.FACT_YES)
        @test count_faults(change!) > 0
    end
    # And it finds a wrong summary of the functions of one form.
    for form in OBJECT_FORMS
        @test count_faults(; given_forms = [form]) do slot, summary
            is_function_of_form(form, slot) || return
            summary.given = summary.held = 0
            foreach(empty!, (summary.keepers, summary.kept_objects))
        end > 0
    end
    # A summary that leaves out what the scoped values have at the start of the call is wrong for the methods that read them, and for a task, which keeps them.
    leave_out(objects) = objects & ~(1 << (Compiler.SCOPED_OBJECT - 1) | 1 << (Compiler.SCOPED_PARTS - 1))
    @test count_faults(; given_forms = filter(form -> form.name in ("with", "Task"), OBJECT_FORMS)) do slot, summary
        summary.given, summary.held = leave_out(summary.given), leave_out(summary.held)
        map!(leave_out, summary.kept_objects, summary.kept_objects)
    end > 0
    counts = compare_call_depths(MersenneTwister(1), 10)
    @test counts.different == 0
    @test counts.exact >= 20 && counts.refused >= 5
    # The check finds a depth that is too small.
    @test compare_call_depths(MersenneTwister(1), 2; change = depth -> max(depth - 1, 0)).different > 0
end

"One round: random programs of the language, and then random assignments, which show the order of their parts."
function compare_language_round(random)
    programs, places = compare_language_programs(random, 20), compare_random_places(random, 60)
    return merge(programs, (; different = programs.different + places.different, assignments = places.calls))
end

function compare_chosen_programs()
    compare_language_tests()
    compare_language_calls()
    compare_programs_without_rules()
    compare_facts_in_plain_julia()
    compare_refused_types()
    compare_summaries()
end
