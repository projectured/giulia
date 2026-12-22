# How many functions reach a C function, and how many reach one with a float in its signature? Part 3 of step 1 of
# plan/pending/the-test-results-go-with-a-version.md.
#
# A result of a test that reaches a C function depends on the file of its library. When the signature has a float, the result also depends on the
# processor. The program counts the functions of each folder of Giulia, and those of the two programs of the tests that call C. A function reaches what
# its code calls, and what this code calls, and so on. The last part is an estimate for the projectured editor, which is no program of the language yet: the
# C functions that its sources name, with the signatures of its packages.
#
#   julia --project probe/count-c-functions.jl [<path of projectured-julia> <path of the package SimpleDirectMediaLayer>]

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("CompilerFaults", "LanguageRun")

const C_CALL = r"ccall\(\(:(\w+), (\w+)\), ([\w{}]+), \(([^)]*)\)"
const FLOAT = r"\bFloat(64|32)\b"

"The types in each call of a C function in a text, by the slot of the function."
function read_signatures(text)
    signatures = Dict{String,Set{String}}()
    for found in eachmatch(C_CALL, text)
        push!(get!(Set{String}, signatures, "ccall((:$(found[1]), $(found[2])))"), "($(found[4])) $(found[3])")
    end
    return signatures
end

"The slots that each function of a program reaches, with itself."
function find_reach(program)
    called = Dict{String,Vector{String}}()
    slots = filter(endswith(')'), get_slots(program))
    for slot in slots
        code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
        called[slot] = [program.names.texts[name] for name in code.slots]
        append!(slots, filter(name -> Giulia.is_made_slot(name) && !haskey(called, name) && !(name in slots), called[slot]))
    end
    function reach(slot)
        found = [slot]
        foreach(name -> append!(found, setdiff(get(called, name, String[]), found)), found)
        return found
    end
    return Dict(slot => reach(slot) for slot in keys(called))
end

is_c_slot(slot) = startswith(slot, "ccall((:")

"Print what the functions of a program reach. `groups` has the name of each part of the program, and its text."
function count_program(name, groups)
    GC.gc()                                  # the program before this one can have 3 GB
    text = join(last.(groups), "\n")
    program = ask_about(text)
    errors = find_errors(program)
    isempty(errors) || println("  $name has ", length(errors), " errors, such as ", first(errors))
    signatures = read_signatures(text)
    has_float(slot) = any(types -> occursin(FLOAT, types), get(signatures, slot, Set{String}()))
    is_pure(slot) = Compiler.is_c_function_pure(program, Compiler.get_number!(program.names, slot))
    reached = find_reach(program)
    c_functions = filter(is_c_slot, reduce(union, values(reached); init = String[]))
    println(name, ": ", length(c_functions), " C functions, ", count(has_float, c_functions), " of them with a float, ", count(is_pure, c_functions), " with the pure declaration")
    for (group, group_text) in groups
        names = Compiler.make_names()
        definitions = Compiler.read_definitions(group_text, names).definitions
        slots = filter(slot -> endswith(slot, ')') && haskey(reached, slot), [names.texts[definition.slot] for definition in definitions])
        c_slots = [filter(is_c_slot, reached[slot]) for slot in slots]
        println("  ", rpad(group, 24), lpad(length(slots), 6), " functions, ", lpad(count(!isempty, c_slots), 5), " reach a C function, ",
                lpad(count(any.(has_float, c_slots)), 4), " one with a float, ", lpad(count(isempty, c_slots), 5), " none")
        tests = filter(startswith("test_"), slots)
        isempty(tests) || println("  ", rpad("", 24), lpad(length(tests), 6), " of them are tests, ", count(slot -> any(is_c_slot, reached[slot]), tests), " reach a C function")
    end
end

read_group(folder, lines) = join((read(joinpath(folder, line), String) for line in lines), "\n")

const ROOT = dirname(@__DIR__)
const SERVER_GROUPS = filter(!isempty, readlines(joinpath(ROOT, "server", "groups")))
count_program("the server in the language", ["compiler/" => read_group(ROOT, filter(startswith("compiler/"), SERVER_GROUPS)),
                                             "server/" => read_group(ROOT, filter(startswith("server/"), SERVER_GROUPS))])
count_program("the compiler with its tests in the language", ["compiler/" => CompilerInJulia.SOURCE, "tests" => write_compiler_tests()])
count_program("the tools of an agent", ["tools/" => read_group(ROOT, filter(!isempty, readlines(joinpath(ROOT, "tools", "groups"))))])
count_program("a program with a window", ["WindowProgram.gl" => read(joinpath(ROOT, "test", "WindowProgram.gl"), String)])
count_program("the language program", ["LanguageProgram.gl" => LANGUAGE_PROGRAM])

"The C functions with a prefix that the sources of the editor name, and those whose signature in a file has a float or a struct of floats."
function count_editor_functions(name, sources, prefix, signature_text, float_types)
    names = sort!(unique(found.match for text in sources for found in eachmatch(Regex("\\b$prefix\\w+(?=\\()"), text)))
    signature(function_name) = match(Regex("ccall\\(\\(:$function_name,[^\\n]*"), signature_text)
    known = filter(function_name -> signature(function_name) !== nothing, names)
    with_float = filter(function_name -> occursin(float_types, signature(function_name).match), known)
    println("  ", name, ": ", length(names), " names, ", length(known), " with a signature, ", length(with_float), " with a float: ", join(with_float, ", "))
end

if length(ARGS) == 2
    editor, sdl = ARGS
    files = [joinpath(path, file) for (path, _, files) in walkdir(joinpath(editor, "source")) for file in files if endswith(file, ".jl")]
    lines_of_code(path) = join(filter(line -> !startswith(lstrip(line), '#'), readlines(path)), "\n")
    sources = map(lines_of_code, files)
    library = join((read(joinpath(path, file), String) for (path, _, files) in walkdir(sdl) for file in files if endswith(file, ".jl")), "\n")
    println("the projectured editor, ", length(files), " files")
    float_types = r"\b(Cfloat|Cdouble|Float32|Float64|SDL_FPoint|SDL_FRect|SDL_Vertex)\b"
    for prefix in ("SDL_", "TTF_", "IMG_", "cairo_", "pango_")
        count_editor_functions(prefix, sources, prefix, library, float_types)
    end
    count_calls(pattern) = count(text -> occursin(pattern, text), sources)
    println("  files that call sin, cos, tan, atan, exp, log or a power with a float: ", count_calls(r"\b(sin|cos|tan|atan|asin|acos|exp|log|log2|log10|hypot|sincos)\("))
end
