# Calls of a program with lines `precompile`, beside stock Julia, for `GeneralCodeTest` and `PrecompileLineTest`.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

"The text of the type of a value, as a line `precompile` names it, or `nothing` for a closure, whose type no text names."
function write_line_type(program_module, expression)
    value = Core.eval(program_module, expression)
    value isa Function && return startswith(string(nameof(value)), '#') ? nothing : "typeof($(nameof(value)))"
    return replace(repr(typeof(value); context = :module => program_module), "Int64" => "Int", ", " => ",")
end

read_function(program, slot) = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
is_line_code(slot) = contains(slot, ") where {") && !contains(slot, "*}")

"The lines `precompile` for the types of the values of each call, without those that the compiler refuses."
function make_call_lines(definitions, calls)
    program_module = define_in_julia(definitions)
    lines = Dict{String,String}()
    for call in Meta.parse.(calls)
        types = [write_line_type(program_module, argument) for argument in call.args[2:end] if !Meta.isexpr(argument, (:parameters, :kw))]
        any(isnothing, types) && continue
        name = string(call.args[1])
        lines["precompile($(join([name; types], ", ")))"] = "precompile($name, ($(join(types, ", "))$(length(types) == 1 ? "," : "")))\n"
    end
    program = ask_about(definitions * join(values(lines)))
    return [lines[slot] for slot in sort!(collect(keys(lines))) if Compiler.is_function_valid(read_function(program, slot))]
end

"""
The calls whose result is not that of stock Julia when the program has these lines `precompile`, and the exact codes that run only with the lines. The slot of the entry of such a code
says whether it gives its result in a box, which is no part of the name here.
"""
function compare_calls_with_lines(definitions, lines, calls)
    text, runs = make_call_program(definitions * join(lines), calls)
    program = compile_program(text)
    list_codes(program) = Set(replace(slot, r"^(open|boxed) " => "") for result in run_calls(program, runs) for slot in result.used_slots if is_line_code(slot))
    codes = setdiff(list_codes(program), list_codes(compile_program(first(make_call_program(definitions, calls)))))
    differences = [calls[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in find_differences(program, text, runs)]
    return differences, sort!(collect(codes))
end
