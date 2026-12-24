# Calls of a program, each in a function of its own, whose results are compared with stock Julia.

load_helpers("LanguageRun")

"The text of a program with a function for each call, which gives the text of the call or says that no method fits, and these functions."
function make_call_program(definitions, calls)
    functions = map(enumerate(calls)) do (index, call)
        "function run_$index(text::String)\n try\n  return $call\n catch exception\n  if exception isa MethodError\n   return \"no method\"\n  end\n  return \"another\"\n end\nend\n"
    end
    return definitions * join(functions), ["run_$index" => "a" for index in eachindex(calls)]
end

"The calls whose result is not that of stock Julia, with the text of Giulia."
function find_call_differences(definitions, calls)
    text, runs = make_call_program(definitions, calls)
    @test find_errors(ask_about(text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => result.text for ((call, _), _, result) in find_differences(text, runs)]
end
