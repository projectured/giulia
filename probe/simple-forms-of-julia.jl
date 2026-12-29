# Measures the simple forms of Julia that Giulia does not have, such as `f(x) = x + 1`, for the plan a-program-keeps-the-simple-forms-of-julia.md.
#
#   julia --startup-file=no probe/simple-forms-of-julia.jl count <folder>...
#   julia --startup-file=no probe/simple-forms-of-julia.jl gain <record.tsv of the comparison julia-tests> [<every>]
#
# `count` reads each Julia file of a folder, and says how many functions at the top level need each step of the plan. It runs no code of the folder.
# `gain` takes the programs that the comparison `julia-tests` gave to Giulia, writes the forms of each step as forms that Giulia has, and asks Giulia again. So it says
# how many checks pass after each step. Stock Julia runs each text that Giulia accepts, so a wrong rewrite does not count. A check also needs the imports of its file there,
# and `gain` does not have them: it gives such a check the result `a wrong rewrite`. The folder of the record gets the rows in `steps.tsv`.

foreach(name -> include("../comparison/julia-tests/$name.jl"), ("TestFile", "TestRow", "TestLists", "TestReason", "TestReport"))
include("../test/InstanceUse.jl")        # read_json_answer

"Marks that change no result, so that a program can keep them."
const MARKS = ("inline", "inbounds", "simd", "nospecialize", "propagate_inbounds", "constprop", "noinline")
get_macro_name(node) = lstrip(get_text(get_children(node)[1]), '@')
is_mark(node) = get_kind(node) == K"macrocall" && length(get_children(node)) > 1 && get_macro_name(node) in MARKS
is_long_function(node) = startswith(lstrip(get_text(node)), "function")
is_block(node) = get_kind(node) == K"block"

# ── the count ───────────────────────────────────────────────────────────────

"Add what the last statement of a function needs: `:last_value`, or `:last_call`, which Giulia accepts as long as nobody uses the result."
function add_result_form!(forms, node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"block"
        isempty(parts) || add_result_form!(forms, parts[end])
    elseif kind in (K"if", K"elseif")
        foreach(part -> add_result_form!(forms, part), parts[2:end])
    elseif kind == K"try"
        foreach(part -> get_kind(part) == K"catch" ? add_result_form!(forms, get_children(part)[end]) : is_block(part) && add_result_form!(forms, part), parts)
    elseif kind == K"let"
        push!(forms, :value); add_result_form!(forms, parts[2])
    elseif kind == K"call"
        startswith(get_text(node), r"(throw|error|rethrow|println|print|push!)\(") || push!(forms, :last_call)
    elseif !(kind in (K"return", K"for", K"while", K"=", K"op=", K"local", K"global", K"function", K"struct", K"break", K"continue"))
        push!(forms, :last_value)
    end
end

"Add the forms of a function that Giulia does not have."
function add_forms!(forms, node, is_value)
    kind = get_kind(node); parts = get_children(node)
    kind in (K"HexInt", K"BinInt", K"OctInt") && push!(forms, :spelling)
    isempty(parts) && return forms
    are_values = true
    if kind == K"function" && length(parts) == 2
        if is_long_function(node)
            add_result_form!(forms, parts[2])
        else
            push!(forms, :short); get_kind(parts[2]) in (K"if", K"let", K"try") && push!(forms, :value); is_block(parts[2]) && add_result_form!(forms, parts[2])
        end
        add_forms!(forms, parts[1], true); return add_forms!(forms, parts[2], false)
    elseif kind == K"->"
        is_block(parts[2]) && add_result_form!(forms, parts[2])
        add_forms!(forms, parts[1], true); return add_forms!(forms, parts[2], false)
    elseif kind == K"do"
        add_result_form!(forms, parts[2]); are_values = false
    elseif kind == K"block"
        is_value && push!(forms, :value); are_values = false
    elseif kind in (K"if", K"elseif", K"try", K"let", K"while")
        (is_value || kind == K"let") && push!(forms, :value)
        foreach(part -> add_forms!(forms, part, !(get_kind(part) in (K"block", K"elseif", K"catch", K"else", K"finally"))), parts); return forms
    elseif kind in (K"catch", K"else", K"finally")
        are_values = false
    elseif kind == K"?"
        push!(forms, :value)
    elseif kind == K"for"
        length(get_children(parts[1])) > 1 && push!(forms, :spelling)
        add_forms!(forms, parts[1], true); return add_forms!(forms, parts[2], false)
    elseif kind in (K"op=", K"comparison", K"juxtapose", K"local") || is_mark(node)
        push!(forms, :spelling)
    elseif kind == K"quote"
        is_symbol = length(parts) == 1 && isempty(get_children(parts[1]))
        is_symbol && !occursin(r"^:[\p{L}_][\w!]*$", get_text(node)) && push!(forms, :spelling)
        return forms
    end
    foreach(part -> add_forms!(forms, part, are_values), parts)
    return forms
end

function add_functions!(functions, node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"function" && length(parts) == 2
        push!(functions, add_forms!(Set{Symbol}(), node, false))
    elseif is_mark(node)
        count = length(functions); add_functions!(functions, parts[end])
        length(functions) > count && push!(functions[end], :spelling)
    elseif kind == K"doc"
        add_functions!(functions, parts[end])
    elseif kind in (K"module", K"block", K"toplevel")
        foreach(part -> add_functions!(functions, part), kind == K"module" ? get_children(parts[end]) : parts)
    end
end

function count_functions(folder)
    functions = Set{Symbol}[]
    for (root, _, names) in walkdir(folder), name in names
        endswith(name, ".jl") && !occursin("_jll", root) || continue                # a package `_jll` has only made files
        tree = try JS.parseall(Node, read(joinpath(root, name), String); ignore_errors = true) catch; continue end
        add_functions!(functions, tree)
    end
    show_share(count) = string(count, " (", round(100count / length(functions); digits = 1), " %)")
    println(folder, ": ", length(functions), " functions at the top level")
    println("  functions with: ", join((string(form, " ", show_share(count(forms -> form in forms, functions))) for form in (:short, :spelling, :last_value, :last_call, :value)), ", "))
    accepted = [:last_call]
    println("  only forms of today: ", show_share(count(forms -> issubset(forms, accepted), functions)))
    for (step, forms) in ("step 1" => [:short, :spelling], "step 2" => [:last_value], "step 3" => [:value])
        append!(accepted, forms)
        println("  after ", step, ": ", show_share(count(found -> issubset(found, accepted), functions)))
    end
end

# ── the rewrite ─────────────────────────────────────────────────────────────

"The forms that a rewrite writes out: those of the steps up to the one that it measures."
const WRITTEN = Set{Symbol}()
"The new names of the variables of the `let` blocks around a place. The last pair with a name counts."
const LET_NAMES = Pair{String,String}[]
const LET_COUNT = Ref(0)

"The text of a node with the new texts of its children."
function write_children(node, write_child = write_value)
    text = get_text(node); base = first(get_range(node)); bytes = codeunits(text); output = IOBuffer(); place = 1
    for part in get_children(node)
        range = get_range(part); from = first(range) - base + 1; to = last(range) - base + 1
        (from < place || to < from) && continue
        write(output, bytes[place:from-1], write_child(part)); place = to + 1
    end
    write(output, bytes[place:end])
    return String(take!(output))
end

function write_leaf(node)
    text = get_text(node)
    if get_kind(node) == K"Identifier"
        place = findlast(pair -> pair[1] == text, LET_NAMES)
        return place === nothing ? text : LET_NAMES[place][2]
    elseif :spelling in WRITTEN && get_kind(node) in (K"HexInt", K"BinInt", K"OctInt")
        number = Meta.parse(text)
        return number isa Union{UInt8,UInt16,UInt32,UInt64} && number <= typemax(Int) ? string(typeof(number), "(", Int(number), ")") : text
    end
    return text
end

"A block that gives a value, as the call of a closure."
write_called_block(node) = string("(() -> begin\n", write_result(node), "\nend)()")

function write_value(node)
    kind = get_kind(node); parts = get_children(node); isempty(parts) && return write_leaf(node)
    if :value in WRITTEN && kind in (K"?", K"if", K"let", K"try")
        return write_called_block(node)
    elseif :value in WRITTEN && kind == K"block"
        return length(parts) == 1 ? string("(", write_value(parts[1]), ")") : write_called_block(node)
    elseif :spelling in WRITTEN && kind == K"comparison"
        pairs = [string(write_value(parts[place]), " ", get_text(parts[place+1]), " ", write_value(parts[place+2])) for place in 1:2:length(parts)-2]
        return string("(", join(pairs, " && "), ")")
    elseif :spelling in WRITTEN && kind == K"juxtapose"
        return string("(", join(map(write_value, parts), " * "), ")")
    elseif kind == K"quote"
        name = strip(get_text(node)[2:end], ['(', ')'])
        is_symbol = length(parts) == 1 && isempty(get_children(parts[1])) && startswith(get_text(node), ":")
        return :spelling in WRITTEN && is_symbol && !occursin(r"^[A-Za-z_][\w!]*$", name) && !occursin('"', name) ? string("Symbol(\"", name, "\")") : get_text(node)
    elseif kind == K"."
        text = get_text(node)
        return string(write_value(parts[1]), text[nextind(text, 0, length(get_text(parts[1])) + 1):end])
    elseif kind == K"->" && (:last in WRITTEN && get_kind(parts[2]) in (K"block", K"if", K"try", K"let") || :value in WRITTEN && get_kind(parts[2]) == K"?")
        return string(write_value(parts[1]), " -> begin\n", write_result(parts[2]), "\nend")
    elseif kind == K"do" && :last in WRITTEN
        return string("do ", join(map(write_value, get_children(parts[1])), ", "), "\n", write_result(parts[2]), "\nend")
    elseif kind == K"function"
        return write_function(node)
    elseif kind in (K"call", K"parameters", K"tuple", K"dotcall")
        # the name of a keyword is no variable
        return write_children(node, part -> get_kind(part) == K"=" && length(get_children(part)) == 2 ?
            string(get_text(get_children(part)[1]), " = ", write_value(get_children(part)[2])) : write_value(part))
    elseif :spelling in WRITTEN && is_mark(node)
        return write_value(parts[end])
    elseif kind in (K"for", K"while") || :spelling in WRITTEN && kind in (K"local", K"op=")
        return write_statement(node)
    end
    return write_children(node)
end

function write_function(node; mark = "")
    parts = get_children(node); length(parts) < 2 && return get_text(node)
    is_long = is_long_function(node); body = parts[2]
    is_long || :short in WRITTEN || return string(write_value(parts[1]), " = ", write_value(body))
    is_block(body) && !is_long && length(get_children(body)) == 1 && (body = get_children(body)[1])
    has_value = !is_long && !(get_kind(body) in (K"block", K"if", K"let", K"try", K"for", K"while"))
    text = :last in WRITTEN || has_value ? write_result(body) : is_long ? write_statements(body) : string("return ", get_text(body))
    return string(mark, "function ", write_value(parts[1]), "\n", text, "\nend")
end

write_statements(node) = join(map(write_statement, is_block(node) ? get_children(node) : [node]), "\n")

"The statements of a `let`, where each variable of its head has a name of its own."
function write_let(node, gives_value)
    head, body = get_children(node); lines = String[]; count = length(LET_NAMES)
    rename(name) = push!(LET_NAMES, name => string(name, "_let", LET_COUNT[] += 1))
    for part in (is_block(head) ? get_children(head) : [head])
        if get_kind(part) == K"="
            target, value = get_children(part)
            text = write_value(value)                                               # it can read the variables before it
            foreach(rename, find_target_names(target)); push!(lines, string(write_value(target), " = ", text))
        elseif get_kind(part) == K"Identifier"
            rename(get_text(part))
        else
            push!(lines, write_statement(part))
        end
    end
    push!(lines, gives_value ? write_result(body) : write_statements(body)); resize!(LET_NAMES, count)
    return join(lines, "\n")
end

function write_loops(iterations, body)
    isempty(iterations) && return write_statements(body)
    target, items = get_children(iterations[1])
    return string("for ", write_value(target), " in ", write_value(items), "\n", write_loops(iterations[2:end], body), "\nend")
end

function write_try(node, write_body)
    any(part -> get_kind(part) == K"else", get_children(node)) && return get_text(node)
    lines = ["try"]
    for part in get_children(node)
        inner = get_children(part)
        if is_block(part)
            push!(lines, write_body(part))
        elseif get_kind(part) == K"catch"
            push!(lines, length(inner) > 1 && get_kind(inner[1]) == K"Identifier" ? "catch " * get_text(inner[1]) : "catch", write_body(inner[end]))
        else
            push!(lines, "finally", write_statements(inner[1]))
        end
    end
    return join(push!(lines, "end"), "\n")
end

function write_statement(node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"block"
        return write_statements(node)
    elseif kind in (K"if", K"elseif")
        return write_branches(node, write_statement, write_statements)
    elseif :value in WRITTEN && kind == K"?"
        return string("if ", write_value(parts[1]), "\n", write_statement(parts[2]), "\nelse\n", write_statement(parts[3]), "\nend")
    elseif :value in WRITTEN && kind == K"let"
        return string("(() -> begin\n", write_let(node, false), "\nreturn nothing\nend)()")
    elseif kind == K"for"
        iterations = get_kind(parts[1]) == K"iteration" ? get_children(parts[1]) : [parts[1]]
        return :spelling in WRITTEN || length(iterations) == 1 ? write_loops(iterations, parts[2]) : get_text(node)
    elseif kind == K"while"
        return string("while ", write_value(parts[1]), "\n", write_statements(parts[2]), "\nend")
    elseif kind == K"try"
        return write_try(node, write_statements)
    elseif :spelling in WRITTEN && kind == K"op="
        place = write_value(parts[1])
        return string(place, " = ", place, " ", get_text(parts[2]), " (", write_value(parts[3]), ")")
    elseif :spelling in WRITTEN && kind == K"local"
        return join((write_statement(part) for part in parts if get_kind(part) == K"="), "\n")
    elseif kind == K"function"
        return write_function(node)
    elseif kind == K"=" && length(parts) == 2
        chained = :value in WRITTEN && get_kind(parts[2]) == K"="
        return chained ? string(write_statement(parts[2]), "\n", write_value(parts[1]), " = ", write_value(get_children(parts[2])[1])) :
            string(write_value(parts[1]), " = ", write_value(parts[2]))
    elseif :spelling in WRITTEN && kind == K"doc"
        return write_statement(parts[end])
    elseif :spelling in WRITTEN && is_mark(node)
        is_method = get_kind(parts[end]) == K"function" && get_macro_name(node) == "noinline"
        return is_method ? write_function(parts[end]; mark = "@noinline ") : write_statement(parts[end])
    elseif kind in (K"&&", K"||")
        right = get_kind(parts[2]) == K"=" ? string("(", write_statement(parts[2]), ")") : write_value(parts[2])
        return string(write_value(parts[1]), kind == K"&&" ? " && " : " || ", right)
    elseif kind == K"return" && !isempty(parts)
        return string("return ", write_value(parts[1]))
    end
    return write_value(node)
end

"An `if` with its other branches. A result without an `else` gives `nothing`."
function write_branches(node, write_branch, write_body; ending = "")
    parts = get_children(node); is_inner = get_kind(node) == K"elseif"
    text = string(is_inner ? "elseif " : "if ", write_value(parts[1]), "\n", write_body(parts[2]))
    if length(parts) > 2
        text *= get_kind(parts[3]) == K"elseif" ? "\n" * write_branch(parts[3]) : "\nelse\n" * write_body(parts[3])
    else
        text *= ending
    end
    return is_inner ? text : text * "\nend"
end

"A statement whose value is the result of its function."
function write_result(node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"block"
        return isempty(parts) ? "return nothing" : join([map(write_statement, parts[1:end-1]); write_result(parts[end])], "\n")
    elseif kind in (K"if", K"elseif") || :value in WRITTEN && kind == K"?"
        return write_branches(node, write_result, write_result; ending = "\nelse\nreturn nothing")
    elseif :value in WRITTEN && kind == K"let"
        return write_let(node, true)
    elseif kind == K"try"
        return write_try(node, write_result)
    elseif kind in (K"for", K"while", K"local", K"global")
        return write_statement(node) * "\nreturn nothing"
    elseif kind in (K"return", K"break", K"continue")
        return write_statement(node)
    elseif kind == K"=" && length(parts) == 2 || kind == K"op="
        return string(write_statement(node), "\nreturn ", get_kind(parts[1]) == K"Identifier" ? write_value(parts[1]) : "nothing")
    elseif kind == K"function"
        names = setdiff(find_defined_names(node), [""])
        return isempty(names) ? "return " * write_function(node) : string(write_function(node), "\nreturn ", first(names))
    elseif :spelling in WRITTEN && is_mark(node) || kind == K"doc"
        return write_result(parts[end])
    elseif kind == K"call" && get_text(parts[1]) in ("error", "throw", "rethrow")
        return write_value(node)
    elseif kind == K"call" && get_text(parts[1]) in ("print", "println", "foreach", "yield")
        return write_value(node) * "\nreturn nothing"
    end
    return "return " * write_value(node)
end

function write_definition(node)
    kind = get_kind(node); parts = get_children(node)
    if kind == K"function"
        return write_function(node)
    elseif :spelling in WRITTEN && kind == K"doc"
        return write_definition(parts[end])
    elseif :spelling in WRITTEN && is_mark(node)
        is_method = get_kind(parts[end]) == K"function" && get_macro_name(node) == "noinline"
        return is_method ? write_function(parts[end]; mark = "@noinline ") : write_definition(parts[end])
    elseif kind == K"struct"
        fields = String[]; methods = String[]
        for part in get_children(parts[end])
            :spelling in WRITTEN && get_kind(part) == K"doc" && (part = get_children(part)[end])
            is_constant = :spelling in WRITTEN && get_kind(part) == K"const"
            get_kind(part) == K"function" ? push!(methods, write_function(part)) : push!(fields, is_constant ? get_text(get_children(part)[1]) : get_text(part))
        end
        head = string(startswith(get_text(node), "mutable") ? "mutable struct " : "struct ", get_text(parts[1]))
        return join([head; fields; methods; "end"], "\n")
    end
    return get_text(node)
end

function write_forms(text, forms)
    empty!(WRITTEN); union!(WRITTEN, forms); empty!(LET_NAMES); LET_COUNT[] = 0
    tree = JS.parseall(Node, text; version = v"1.14")
    return join(filter(!isempty, map(write_definition, get_children(tree))), "\n\n") * "\n"
end

# ── the gain ────────────────────────────────────────────────────────────────

const STEPS = ["step 1" => [:short, :spelling], "step 2" => [:short, :spelling, :last], "step 3" => [:short, :spelling, :last, :value]]

"""
Start a server, and call `action` with a function that sends a command. The store stays in the folder of the results: the first start compiles the
server from the seed, and each later start needs only a moment. A store of another version of Giulia must be deleted by hand.
"""
function with_server(action, folder)
    root = dirname(@__DIR__); program = joinpath(root, "giulia"); store = joinpath(folder, "store"); is_new = !isdir(store)
    server = open(Cmd(`$program start $store`; dir = root))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        function send(arguments...; input = "")
            output = IOBuffer()
            process = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $(collect(String, arguments))`); stdin = IOBuffer(input), stdout = output))
            text = String(take!(output))
            return try
                read_json_answer((process.exitcode, text))
            catch
                Dict{String,Any}("code" => process.exitcode, "text" => text)
            end
        end
        if is_new
            answer = send("load", joinpath(root, "library"), "library")
            haskey(answer, "program") || error("the library does not load: $answer")
        end
        return action(send)
    finally
        kill(server); wait(server)
    end
end

"What Giulia says about the text of a check: `passes`, `refused` or `differs`, with all messages."
function ask_giulia(send, text::String, number::Int)
    branch = "check-$number"
    program = send("branch", branch, "library")["program"]
    answer = send("set", branch, "--from", string(program), "--all"; input = text)
    send("delete-branch", branch)
    errors = get(answer, "errors", nothing)
    errors === nothing && return "refused", first(string(answer), 300)
    isempty(errors) || return "refused", join(unique(String[entry["message"] for entry in errors]), MESSAGE_END)
    tests = answer["tests"]
    tests["passed"] == 1 && return "passes", ""
    isempty(tests["problems"]) && return "refused", string("blocked: ", first(string(tests), 300))
    problem = tests["problems"][1]
    return "differs", string(problem["outcome"], ": ", get(problem, "exception", ""), " ", get(problem, "reason", ""))
end

"Whether a text gives `true` in stock Julia."
function passes_in_julia(text)
    julia_module = Module(:Check)
    Core.eval(julia_module, :(using Test, Random; Base.Experimental.@compiler_options compile=min optimize=0 infer=false))
    return try
        redirect_stdio(stdout = devnull, stderr = devnull) do
            foreach(part -> Core.eval(julia_module, part), JS.parseall(Expr, text; version = v"1.14").args)
            Base.invokelatest(Base.invokelatest(getglobal, julia_module, Symbol("test_check"))) === true
        end
    catch
        false
    end
end

function measure_gain(record, every)
    folder = dirname(abspath(record))
    rows = filter(row -> row.class == "counts", read_rows(record))[1:every:end]
    texts = [row.program for row in rows]
    answers = Dict(row.program => (row.result, row.message) for row in rows)
    println("today: ", join(("$count $result" for (result, count) in count_values(row.result for row in rows)), ", "))
    number = 100_000
    open(joinpath(folder, "steps.tsv"), "w") do output
        with_server(folder) do send
            for (step, forms) in STEPS
                new_texts = map(text -> write_forms(text, forms), texts)
                asyncmap(unique(filter(text -> !haskey(answers, text), new_texts)); ntasks = 2) do text
                    number += 1
                    answers[text] = ask_giulia(send, text, number)
                end
                results = map(zip(rows, new_texts)) do (row, text)
                    result, message = answers[text]
                    result == "refused" || passes_in_julia(text) || (result = "a wrong rewrite")
                    println(output, join((step, row.file, row.line, result, replace(message, r"\s+" => " ")), '\t'))
                    return result
                end
                println(step, ": ", join(("$count $result" for (result, count) in count_values(results)), ", ")); flush(stdout)
            end
        end
    end
end

ARGS[1] == "count" ? foreach(count_functions, ARGS[2:end]) : measure_gain(ARGS[2], parse(Int, get(ARGS, 3, "1")))
