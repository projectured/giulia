# Calls of a program, each in a function of its own, whose results are compared with stock Julia.

load_helpers("LanguageRun")

"The text of a program with a function for each call, which gives the text of the call or says that no method fits, and these functions."
function make_call_program(definitions, calls)
    functions = map(enumerate(calls)) do (index, call)
        "function run_$index(text::String)\n try\n  return $call\n catch exception\n  if exception isa MethodError\n   return \"no method\"\n  end\n  return \"another\"\n end\nend\n"
    end
    return definitions * join(functions), ["run_$index" => "a" for index in eachindex(calls)]
end

"The calls whose result is not that of stock Julia, with the text of Giulia. `library` has the groups of the library that the program uses, and stock Julia uses its own functions."
function find_call_differences(definitions, calls; library = "")
    text, runs = make_call_program(definitions, calls)
    program = ask_about(library * text)
    @test find_errors(program) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in find_differences(compile_program(program), text, runs)]
end

"The general codes that the calls of a program reach, without an answer about one of their facts."
function find_missing_facts(definitions, calls)
    text, _ = make_call_program(definitions, calls)
    slots = filter(contains(" where {*"), collect(keys(compile_program(text).slot_numbers)))
    slots = filter(slot -> !startswith(slot, r"(select|methods|open|called|forms) "), slots)
    @test !isempty(slots)
    program = ask_about(text)
    kinds = (Compiler.ASK_LOCAL_FACTS, Compiler.ASK_SUMMARY, Compiler.ASK_CHANGED_READS, Compiler.ASK_TRACED_CODE)
    return [(slot, kind, exception) for slot in slots for kind in kinds for exception in [find_answer_fault(program, kind, slot)] if exception !== nothing]
end

"The exception of a question, or `nothing`."
function find_answer_fault(program, kind, slot)
    try
        get_answer(program, kind, slot)
        return nothing
    catch exception
        return sprint(showerror, exception)
    end
end
