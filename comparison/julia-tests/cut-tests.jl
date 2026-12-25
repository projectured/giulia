# Cuts each check out of a test file of Julia, and runs it alone in stock Julia. `JuliaTestsComparison.jl` starts it for each file in a process of its own, because a
# test file can change the process that runs it:
#
#   julia --startup-file=no comparison/julia-tests/cut-tests.jl <path of the test file> <file for the rows> [<line of a check>]
#
# The file `<file for the rows>.current` has the line of the check that runs now, for a check that does not end.

using Random: Random
using Test

foreach(name -> include("$name.jl"), ("TestRow", "TestLists", "TestFile", "TestCut", "TestChoice"))

const FUNCTION_NAME = "test_check"
write_program(cut::Cut) = string(join(cut.definitions, "\n\n"), isempty(cut.definitions) ? "" : "\n\n", "function ", FUNCTION_NAME, "()\n", cut.body, "\nend\n")

"Choose the random numbers that the code after this call gets. So each run of the tool sees the same ones."
choose_random_numbers() = (Random.seed!(1); Libc.srand(1))
take_random_numbers() = (rand(UInt64), Libc.rand(UInt32))

"Run a cut in Julia. The result is `passed` or what went wrong, and whether the run took random numbers."
function run_in_julia(check::Check, cut::Cut)
    choose_random_numbers(); first_numbers = take_random_numbers()
    choose_random_numbers(); result = run_in_module(check, cut)
    return result, take_random_numbers() != first_numbers
end

"Run a cut in a new module. The result is `passed`, or what went wrong."
function run_in_module(check::Check, cut::Cut)
    julia_module = Module(:Check); Core.eval(julia_module, :(using Test))
    # each check runs one time, so its compilation costs more than its run; and Julia 1.14.0-beta2.37 does not end when it compiles `invoke` of a builtin
    Core.eval(julia_module, :(Base.Experimental.@compiler_options compile=min optimize=0 infer=false))
    for part in check.before
        is_import(part) || continue
        try Base.include_string(julia_module, get_text(part)) catch end            # a helper file of the tests is not there
    end
    return try
        # `include_string` would read the text with the syntax of an older version
        tree = JS.parseall(Expr, write_program(cut); version = v"1.14", filename = "check.jl")
        foreach(part -> Core.eval(julia_module, part), tree.args)
        value = Base.invokelatest(Base.invokelatest(getglobal, julia_module, Symbol(FUNCTION_NAME)))
        value === true ? "passed" : string("gives ", first(repr(value), 80))
    catch exception
        exception isa LoadError && (exception = exception.error)
        first(join_lines(sprint(showerror, exception)), 200)
    end
end

# ── the texts that Julia refuses ────────────────────────────────────────────

"The text that a check says Julia refuses, when the file has it in quotes or behind a `:`. Else `nothing`."
function find_refused_text(check::Check)
    value = get_check_values(check.path[end])[1]
    while get_kind(value) == K"call" && get_text(get_children(value)[1]) == "Meta.parse"
        value = get_children(value)[2]
    end
    get_kind(value) == K"quote" && return get_text(only(get_children(value)))
    get_kind(value) == K"string" || return nothing
    text = JS.parsestmt(Expr, get_text(value))
    return text isa String && isvalid(text) ? text : nothing
end

"A program with a text that Julia refuses: the text alone when it starts with a definition, else in a function."
write_refused_program(text) = occursin(r"^\s*(function|struct|mutable|abstract|primitive|const|macro|module|baremodule|using|import|export|global)\b", text) ?
    string(text, "\n\nfunction ", FUNCTION_NAME, "()\n    return true\nend\n") : string("function ", FUNCTION_NAME, "()\n", text, "\nreturn true\nend\n")

"Whether the parser of Julia refuses a program, or the step behind it, which replaces macros and gives each name its place."
function is_refused(program)
    has_error(part) = part isa Expr && (part.head in (:error, :incomplete) || any(has_error, part.args))
    tree = try JS.parseall(Expr, program; version = v"1.14") catch; return true end
    julia_module = Module(:Refused)
    function is_refused_part(part)
        return try
            has_error(Meta.lower(julia_module, part))
        catch exception
            # a macro can throw at a wrong argument, and a macro of the test file is not in this module
            !((exception isa LoadError ? exception.error : exception) isa UndefVarError)
        end
    end
    return has_error(tree) || any(is_refused_part, tree.args)
end

# ── the rows ────────────────────────────────────────────────────────────────

function make_row(check::Check)
    make(class, reason, level = 0, program = "") = TestRow(check.file, check.line, class, reason, level, join_lines(check.text), program)
    first_cut = cut_check(check, 1)
    imported = find_names_of_base(check)
    class, reason = choose_class(check, first_cut, imported)
    if class == "refused by Julia"
        text = find_refused_text(check)
        text === nothing && return make(class, "the file makes the text")
        program = write_refused_program(text)
        return is_refused(program) ? make(class, reason, 0, program) : make(class, "Julia takes the text in a function")
    end
    class == "counts" || return make(class, reason)
    first_cut === nothing && return make("can not be cut", "it stands in a comprehension")
    results = String[]
    for level in 1:5
        made = level == 1 ? first_cut : cut_check(check, level)
        # a function that turns the garbage collector off fills the memory
        "GC" in made.names && return make("implementation", "GC")
        result, is_random = run_in_julia(check, made)
        if is_random
            made = cut_check(check, level; is_random)
            result, _ = run_in_julia(check, made)
        end
        result == "passed" && first(run_in_julia(check, cut_check(check, level; is_random, is_opposite = true))) == "passed" && (result = "the check does not run")
        if result == "passed"
            # a higher level takes more statements, which can need the implementation
            class, reason = choose_class(check, made, imported)
            return class == "counts" ? make(class, reason, level, write_program(made)) : make(class, reason)
        end
        push!(results, string(level, ": ", first(result, 90)))
    end
    return make("can not be cut", join(results, " / "))
end

function main(path, output_path, line = nothing)
    checks = find_checks(path)
    line === nothing || filter!(check -> check.line == parse(Int, line), checks)
    # the code of the checks prints, and its warnings are no part of the comparison
    rows = redirect_stdio(stdout = devnull, stderr = devnull) do
        map(checks) do check
            write(string(output_path, ".current"), string(check.line))
            make_row(check)
        end
    end
    write_rows(output_path, rows)
end

main(ARGS...)
