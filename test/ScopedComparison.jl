# Random programs with scoped values, exceptions and closures, compared with stock Julia.
#
# Each function writes lines into a log: the place in its text and the values of all scoped values there. So a wrong value shows at the place where it
# starts. Each function calls only functions before it, and each loop has at most 3 passes, so each run ends.

load_helpers("LanguageRun", "LanguageText")

const SCOPE_START = """
    struct Fault <: Exception
        number::Int
    end
    function describe(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Vector{Int}
            texts = String[]
            for number in value
                push!(texts, make_number_text(number))
            end
            return combine_texts(["[", join_texts(texts, ","), "]"])
        elseif value isa Fault
            return combine_texts(["fault ", make_number_text(value.number)])
        elseif value === nothing
            return "nothing"
        end
        return "other"
    end
    function call_action()::Int
        action = ACTION[]
        if action === nothing
            return 0
        end
        return action()::Int
    end
    function count_list()
        list = LIST[]
        if list isa Vector{Int}
            return length(list)
        end
        return -1
    end
    function note!(log::Vector{String}, place::Int)
        push!(log, combine_texts([make_number_text(place), " ", make_number_text(NUMBER[]), " ", NAME[], " ", describe(CHOICE[]), " ", describe(OPEN[]), " ", describe(LIST[])]))
    end
    """

mutable struct ScopeGenerator
    const random::MersenneTwister
    function_count::Int                      # the functions that the text can call: f1 to this number
    call_count::Int                          # the calls that the function can still hold
    place::Int                               # gives each line of the log and each closure a number of its own
end

choose(generator::ScopeGenerator, values) = rand(generator.random, values)
has_chance(generator::ScopeGenerator, part) = rand(generator.random) < part
make_place!(generator) = generator.place += 1

"""
The text of a random program without the functions of `Text.gl`: the scoped values, 1 to 5 functions `f1`, `f2` and so on, and one function `run` that calls the
last one.
"""
function make_scope_program(random)
    generator = ScopeGenerator(random, 0, 0, 0)
    values = ["const NUMBER = ScopedValue($(choose(generator, (string(choose(generator, -2:5)), "length([1, 2])", "1 + 2"))))", "const NAME = ScopedValue{String}($(choose(generator, ("\"\"", "\"start\"", "\"start \$(1 + 2)\""))))",
              "const CHOICE = ScopedValue{Union{Int, String, Nothing}}($(choose(generator, ("nothing", "3", "\"three\"", "2 + 1"))))", "const OPEN = ScopedValue{Any}($(choose(generator, ("nothing", "8", "\"open\"", "Fault(8)", "[8, 9]"))))",
              "const LIST = ScopedValue{Union{Vector{Int}, Nothing}}(nothing)", "const ACTION = ScopedValue{Union{Function, Nothing}}(nothing)"]
    functions = map(1:choose(generator, 1:5)) do index
        generator.call_count = 2
        body = make_scope_statements(generator, ["x"], 1, false, false, false)
        generator.function_count = index
        "function f$index(log::Vector{String}, x::Int)::Int\n    total = x\n$(body)    note!(log, $(make_place!(generator)))\n    return total\nend\n"
    end
    run = """
        function run(text::String)
            log = String[]
            total = 0
            try
                total = f$(length(functions))(log, ncodeunits(text))
            catch exception
                push!(log, describe(exception))
            end
            note!(log, 0)
            push!(log, make_number_text(total))
            return join_texts(log, "; ")
        end
        """
    return join([SCOPE_START; values; functions; run], "\n")
end

"A value of the type `Int`. `names` holds the variables of the text."
function make_scope_number(generator, names)
    return choose(generator, (() -> string(choose(generator, -3:9)), () -> choose(generator, names), () -> "total", () -> "NUMBER[]", () -> "count_list()", () -> "ncodeunits(NAME[])",
                              () -> "($(choose(generator, names)) + NUMBER[])", () -> "(total - $(choose(generator, names)))", () -> "call_action()", () -> "rem(total * 3, 7)"))()
end

make_scope_condition(generator, names) = "$(make_scope_number(generator, names)) $(choose(generator, ("<", ">", "==", "!="))) $(make_scope_number(generator, names))"

"The pairs of a `with`: 1 to 3 scoped values, each one time."
function make_scope_pairs(generator, names)
    number() = make_scope_number(generator, names)
    text() = choose(generator, ("\"a\"", "\"inner\"", "NAME[]", "combine_texts([NAME[], \"b\"])"))
    list() = choose(generator, ("[$(number())]", "[$(number()), $(number())]", "[1, 2, 3]"))
    makers = ["NUMBER" => number, "NUMBER" => number, "NAME" => text, "CHOICE" => () -> choose(generator, (number, text, () -> "nothing"))(), "LIST" => () -> choose(generator, (list, () -> "nothing"))(),
              "OPEN" => () -> choose(generator, (number, text, list, () -> "nothing", () -> "Fault($(number()))"))(), "ACTION" => () -> choose(generator, ("nothing", "(() -> $(choose(generator, names)) + NUMBER[])", "(() -> count_list() * 2)"))]
    chosen = unique(first, shuffle(generator.random, makers)[1:choose(generator, 1:3)])
    return join(("$name => $(make())" for (name, make) in chosen), ", ")
end

"""
The text of some statements of a function or a closure. `can_leave` says whether a `return` can stand here, `is_in_loop` whether a `break` can, and `is_in_catch` whether a
`rethrow()` can.
"""
function make_scope_statements(generator, names, depth, can_leave, is_in_loop, is_in_catch)
    indent = "    "^depth
    lines = String[]
    inside(can_leave = can_leave, is_in_loop = is_in_loop, is_in_catch = is_in_catch; names = names) = make_scope_statements(generator, names, depth + 1, can_leave, is_in_loop, is_in_catch)
    # A closure starts with no loop and no `catch` around it.
    make_block(names = names) = "$(inside(true, false, false; names))$indent    $(choose(generator, ("return $(make_scope_number(generator, names))", "return total + NUMBER[]")))\n"
    for _ in 1:choose(generator, 1:(depth < 3 ? 4 : 2))
        kind = choose(generator, 1:18)
        if kind <= 3
            push!(lines, "note!(log, $(make_place!(generator)))")
        elseif kind <= 5
            push!(lines, "total = total + $(make_scope_number(generator, names))")
        elseif kind <= 8 && depth < 5
            value = choose(generator, ("", "total = ", "total = total + "))
            push!(lines, "$(value)with($(make_scope_pairs(generator, names))) do\n$(make_block())$(indent)end")
        elseif kind == 9 && depth < 5
            # A `with` whose function gives no value.
            push!(lines, "with($(make_scope_pairs(generator, names))) do\n$(inside(false, false, false))$(indent)end")
        elseif kind == 10 && depth < 5
            # Each call gives the closure no value, so its argument has the default value of the call. The argument has a name of its own, because the language refuses a default value that
            # names the variable around the closure with the name of the argument.
            place = make_place!(generator)
            name = "c$place"
            argument, inner = isodd(place) ? ("extra$place = $(make_scope_number(generator, names))", [names; "extra$place"]) : ("", names)
            push!(lines, "$name = ($argument) -> begin\n$(make_block(inner))$(indent)end")
            push!(lines, "total = $(choose(generator, ("$name()", "with($name, $(make_scope_pairs(generator, names)))", "$name() + with(() -> $name(), $(make_scope_pairs(generator, names)))")))")
        elseif kind <= 13 && depth < 5
            # A `return`, `break` or `continue` that leaves the block of a `finally` is an error.
            has_finally = has_chance(generator, 0.4)
            taken = has_chance(generator, 0.8) || !has_finally
            text = "try\n$(inside())"
            name = has_chance(generator, 0.5) ? " exception" : ""
            shown = name == "" ? "" : "$indent    push!(log, describe(exception))\n"
            taken && (text *= "$(indent)catch$name\n$shown$(inside(can_leave, is_in_loop, true))")
            has_finally && (text *= "$(indent)finally\n$(inside(false, false, false))")
            push!(lines, "$text$(indent)end")
        elseif kind == 14
            push!(lines, "if $(make_scope_condition(generator, names))\n$indent    $(choose(generator, ("throw(Fault($(make_scope_number(generator, names))))", "error(NAME[])", is_in_catch ? "rethrow()" : "div(1, 0)")))\n$(indent)end")
        elseif kind == 15 && depth < 4
            name = "i$(make_place!(generator))"
            push!(lines, "for $name in 1:$(choose(generator, 1:3))\n$(inside(can_leave, true, is_in_catch; names = [names; name]))$(indent)end")
        elseif kind == 16 && generator.function_count > 0 && generator.call_count > 0
            generator.call_count -= 1
            push!(lines, "total = $(choose(generator, ("", "total + ")))f$(choose(generator, 1:generator.function_count))(log, $(make_scope_number(generator, names)))")
        elseif kind == 17 && (can_leave || is_in_loop)
            leaves = [can_leave ? ["return total", "return NUMBER[]"] : String[]; is_in_loop ? ["break", "continue"] : String[]]
            push!(lines, "if $(make_scope_condition(generator, names))\n$indent    $(choose(generator, leaves))\n$(indent)end")
        elseif kind == 18
            name = "list$(make_place!(generator))"
            push!(lines, "$name = LIST[]\n$(indent)if $name isa Vector{Int}\n$indent    push!($name, $(make_scope_number(generator, names)))\n$(indent)end")
        end
    end
    return join("$indent$line\n" for line in lines)
end

const SCOPE_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)

"Run `count` random programs with scoped values, exceptions and closures, and compare each call with stock Julia."
function compare_scoped_programs(random, count)
    calls = different = 0
    for _ in 1:count
        text = make_scope_program(random)
        program_calls = ["run" => argument for argument in ("", "a", "héllo")]
        settings = (; copy_limit = rand(random, (Compiler.COPY_LIMIT, 0)), safety_level = rand(random, 1:2))
        # A search for free memory runs after some values, after each value, or at each check of the code too.
        searches = ("GIULIA_SEARCH_EACH" => rand(random, ("1", "100")), "GIULIA_SEARCH_EACH_CHECKS" => rand(random, (nothing, nothing, "1")))
        differences = withenv(searches...) do
            find_differences(text, program_calls; known_text = TEXT_FUNCTIONS, known = SCOPE_TEXT_MODULE, is_interpreted = true, time_limit = 0.5, settings...)
        end
        calls += length(program_calls)
        different += length(differences)
        isempty(differences) || println("These calls differ with $settings: ", join(differences, '\n'), "\nin the program:\n$text\n")
    end
    return (; calls, different)
end
