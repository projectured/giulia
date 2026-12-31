# The tests with an arena for each method: with the variable `GIULIA_TEST_ARENAS`, each program that a test compiles and runs has as many arenas as the language allows. Its results must stay the
# same, so each test file is also a test of the arenas:
#
#   GIULIA_TEST_ARENAS=/tmp/arenas.txt julia --project test/runtests.jl TaskTest

# A method whose head stands in one line, with names and types of plain arguments only.
const WRAPPED_METHOD = r"^( *)function (\w+!?)\(([^()\n=;.]*)\)(::[^\s]+)?( where \{[^\n]*\})?\n(?:.*\n)*?\1end$"m

"The names of the arguments in the head of a method, or `nothing` when one has no name."
function find_argument_names(arguments)
    names = [strip(first(split(part, "::"))) for part in split(replace(arguments, r"\{(?:[^{}]|\{[^{}]*\})*\}" => ""), ','; keepempty = false)]
    return any(isempty, names) ? nothing : names
end

"Whether a call of a method can stand where a value must be: it gives one, or it only throws. The text of a method without indentation can end at an inner `end`, and then the answer is yes."
can_give_value(method) = occursin(r"\breturn[ \t]+[^\s]|\bthrow\(", method) || Meta.parse(method; raise = false).head != :function

"""
Give each method of a program an arena of its own: `f(x)` calls `run_in_arena(() -> f_in_arena1(x))`, and `f_in_arena1` has the body. The number of the method in this name
lets the call select no method a second time. The results of the program stay the same. `plain` holds the names that keep their methods, and `silent` those whose methods give no value.
"""
function put_in_arenas(text, plain = Set{String}(), silent = Set{String}())
    wrappers = String[]
    inner = replace(text, WRAPPED_METHOD => function (method)
        space, name, arguments, type, limits = match(WRAPPED_METHOD, method).captures
        names = find_argument_names(arguments)
        (names === nothing || name in plain) && return method
        inner_name = "$(name)_in_arena$(length(wrappers) + 1)"
        call = "$inner_name($(join(names, ", ")))"
        body = name in silent || !can_give_value(method) ? "run_in_arena(() -> $call)\n    return" : "return run_in_arena(() -> $call)"
        push!(wrappers, "function $name($arguments)$(something(type, ""))$(something(limits, ""))\n    $body\nend\n")
        return replace(method, "function $name(" => "function $inner_name("; count = 1)
    end)
    return inner * "\n" * join(wrappers), length(wrappers)
end

"""
The program for a run of the tests with `GIULIA_TEST_ARENAS`: as many methods as the language allows have an arena of their own. The name of the setting is a file that gets
the number of these methods and of all methods.
"""
function put_program_in_arenas(text; settings...)
    note(count, reason) = open(file -> println(file, count, " of ", length(collect(eachmatch(r"^ *function "m, text))), reason), ENV["GIULIA_TEST_ARENAS"], "a")
    # A method inside of a struct has the name of the struct.
    plain = Set{String}(String(found.captures[1]) for found in eachmatch(r"\bstruct (\w+)", text))
    silent = Set{String}()
    for _ in 1:20
        wrapped, count = put_in_arenas(text, plain, silent)
        message = ""
        names = try
            errors = find_errors(ask_about(wrapped; settings...))
            isempty(errors) && (note(count, ""); return wrapped)
            message = join(errors, " ")
            Set(replace(first(split(slot, '(')), r"_in_arena\d+$" => "", r"^.* " => "") for (slot, _, _) in errors)
        catch exception
            exception isa Union{ErrorException,ReadException} || rethrow()
            message = sprint(showerror, exception)
            Set(String(found.captures[1]) for found in eachmatch(r"(\w+?!?)_in_arena\d+\(", message))
        end
        if issubset(names, plain)
            note(0, " " * first(message, 300))
            return text
        end
        foreach(name -> push!(name in silent ? plain : silent, name), names)
    end
    note(0, " too many errors")
    return text
end

"The result of a call with the names and the calls that the program has without its arenas."
function hide_arenas(result::CallResult)
    hide(text) = replace(text, r"_in_arena\d+\(" => "(")
    calls = Tuple{String,Int}[]
    skipped = String[]
    for (slot, node) in result.waiting.calls
        name = hide(slot)
        !isempty(skipped) && name == first(skipped) && (popfirst!(skipped); continue)
        # The body, the closure of the block, and the method that starts the block are one call.
        skipped = occursin(r"_in_arena\d+\(", slot) && !startswith(slot, "Closure") ? ["Closure {1, $name}()", name] : String[]
        push!(calls, (name, node))
    end
    count = result.waiting.count - length(result.waiting.calls) + length(calls)
    return CallResult(result.outcome, hide(result.text), result.exception, Set(hide(slot) for slot in result.used_slots), Giulia.WaitingCalls(count, calls))
end
