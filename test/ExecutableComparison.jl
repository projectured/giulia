# The random comparisons of the executables: a file gives the result of the code of the tests, it prints what stock Julia prints, and a build with kept code
# gives the bytes of a build that compiles all again.

load_helpers("CallTableUse", "LanguageComparison", "LanguageRun", "LanguageText", "InstanceUse", "NewServerUse", "RandomLanguageProgram")

# The start function of each random program: it calls `run_<k>` with a text and writes the result.
const START_RUN = """
    function start_run(arguments::Vector{String})::Int
        text = ""
        if arguments[1] == "1"
            text = run_1(arguments[2])
        elseif arguments[1] == "2"
            text = run_2(arguments[2])
        else
            text = run_3(arguments[2])
        end
        print(text)
        return 0
    end
    """

const START_FUNCTION = "start_run(Vector{String})"
const CALL_ARGUMENTS = ["", "héllo"]

"The text of a random program with the text functions that it uses. The first comment of the text functions is that of the group."
add_text_functions(program_text) = "# group main.gl\n" * TEXT_FUNCTIONS * program_text

"A random program: its text with its start function, and its generator."
function make_started_program(random)
    program_text, _, generator = make_language_program(random)
    return (; text = add_text_functions(program_text) * START_RUN, generator)
end

"The number of the program in the answer of an edit."
read_edit_program(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])

"""
What a file gives for a call: the exit code, or the number of its signal as a negative number, the output and the error output. A missing form ends the file as it ends a test.
With `missing_form = nothing`, a `catch` takes it, as in a file that a person runs.
"""
function run_executable(path, arguments...; missing_form = "stop")
    output, errors = IOBuffer(), IOBuffer()
    command = addenv(`$path $arguments`, "GIULIA_MISSING_FORM" => missing_form)
    process = run(pipeline(ignorestatus(command); stdout = output, stderr = errors))
    return (process.termsignal != 0 ? -process.termsignal : process.exitcode, String(take!(output)), String(take!(errors)))
end

"""
The reason of a call that stopped, as a file writes it. When the program threw a value, a run of the tests prints the value, and a file writes the text of its `showerror`,
which comes from stock Julia here.
"""
function find_file_reason(julia_module, name, argument, result::CallResult)
    startswith(result.text, "$(result.exception)(") || return result.text
    try
        Base.invokelatest(getglobal(julia_module, Symbol(name)), argument)
    catch exception
        # The reason names the exception inside of a task that failed.
        while exception isa TaskFailedException
            exception = exception.task.exception
        end
        if exception isa TypeError && exception.func === Symbol("invoke: argument type error")
            # Stock Julia has the values and the types of the whole call, and the language the first value that does not fit.
            place = findfirst(index -> !(exception.got[index] isa exception.expected.parameters[index]), eachindex(exception.got))
            exception = TypeError(exception.func, "", exception.expected.parameters[place], exception.got[place])
        end
        return replace(Base.invokelatest(sprint, showerror, exception), "Main.Program." => "")
    end
    return "stock Julia does not stop"
end

"""
What the file `name` must give for a call that gave `result` with the code of the tests, stopped with `reason` and printed `printed`, or `nothing` for an end that has
no counterpart in a file. A file names itself in each line of a fault, and then the program.
"""
function find_expected_end(result::CallResult, reason, printed, name, program, branch)
    origin = "$name: made from program $program of $branch\n"
    result.outcome == Giulia.passed && return (0, printed * result.text, "")
    result.outcome == Giulia.stopped && return (1, printed, "$name: $reason\n" * origin)
    result.outcome == Giulia.stack_full && return (1, "", "$name: the stack is full\n" * origin)
    return nothing
end

# An end of a call, with the two methods of each selection that stops and the types of each union in the order of their texts. The code of the tests and the file order them by other names.
sort_end_methods(found) = isnothing(found) ? nothing : (found[1], found[2], sort_selection_names(sort_unions(found[3])))

const TWO_METHODS = r"the call ([^\n]+?) fits ([^\n]+?\)) and ([^\n]+?\)) with the types of its values, and none of them accepts fewer types"

"""
The methods of the call that ends a call of stock Julia because no method of it wins: those that fit the values, without each one for which another method that fits
accepts fewer types. The set is empty for each other end, and for a call with keywords.
"""
function find_methods_without_winner(julia_module, name, argument)
    exception = try
        Base.invokelatest(Base.invokelatest(getglobal, julia_module, Symbol(name)), argument)
        return Set{String}()
    catch exception
        exception
    end
    while exception isa TaskFailedException
        exception = exception.task.exception
    end
    exception isa MethodError && exception.f isa Function && exception.f !== Core.kwcall || return Set{String}()
    types = Tuple{typeof(exception.f),typeof.(exception.args)...}
    fitting = [method for method in Base.invokelatest(methods, exception.f) if types <: method.sig]
    # Stock Julia prefers more methods, such as one with `Union{Nothing,Circle}` to one with a type above `Circle`. The language says "accepts fewer types".
    is_beaten(method) = any(other -> other.sig <: method.sig && !(method.sig <: other.sig), fitting)
    return Set(write_julia_signature(nameof(exception.f), method) for method in fitting if !is_beaten(method))
end

"""
Whether a file ended a call as expected. When three methods or more fit the values and none of them wins, the code of the tests and the file can name two different ones,
because they have the methods in another order. The rest of the two texts must be the same then, and each name must be that of such a method.
"""
function is_same_end(found, expected, julia_module, name, argument)
    found, expected = sort_end_methods(found), sort_end_methods(expected)
    (found == expected || expected === nothing) && return found == expected
    pairs = [match(TWO_METHODS, text) for text in (found[3], expected[3])]
    hide_pair(text) = replace(text, TWO_METHODS => s"the call \1 fits two methods")
    any(isnothing, pairs) && return false
    (found[1:2]..., hide_pair(found[3])) == (expected[1:2]..., hide_pair(expected[3])) || return false
    fitting = find_methods_without_winner(julia_module, name, argument)
    return length(fitting) >= 3 && all(pair -> pair[2] != pair[3] && issubset(normalize_signature.((pair[2], pair[3])), fitting), pairs)
end

"""
What stock Julia prints in a call that gave `result` with the code of the tests. When the two results differ, it is what the file printed: the comparison
`language` compares the results, and a full stack has another depth in Julia.
"""
function find_printed(julia_module, name, argument, result::CallResult, output)
    result.outcome in (Giulia.passed, Giulia.stopped) || return output
    take_printed()
    expected = run_in_julia(julia_module, name, argument)
    printed = take_printed()
    return is_same(expected, result) ? printed : result.outcome == Giulia.passed ? chopsuffix(output, result.text) : output
end

"The text of the test that calls `run_<k>` with an argument, and its name."
make_call_test(name, place) = "function test_$(name)_$place()\n    return $name($(repr(CALL_ARGUMENTS[place]))) == \"\"\nend\n"
find_call_test(name, argument) = "test_$(name)_$(findfirst(==(argument), CALL_ARGUMENTS))()"

"""
Whether `giulia explain-fault` gives the calls that the same call has in a test. The outermost call is another function there. Where a `catch` threw the exception again,
the file does not have the calls in the middle. The first call behind them is then the `rethrow()` in the function with the `catch`, and a test has the call that failed there. Of a long list both have only the first and the last calls, but not the same number of them.
A test has no calls when the fault is no exception, as at a selection that needs a method that only Julia has. Then the test must have used the function of each call.
"""
function has_same_fault_calls(answer, problem)
    if haskey(answer, "calls") && !haskey(problem, "calls")
        methods = [call["method"] for call in answer["calls"][1:end-1]]
        return !haskey(problem, "exception") && !isempty(methods) && methods ⊆ problem["used"]
    end
    haskey(answer, "calls") == haskey(problem, "calls") || return false
    haskey(answer, "calls") || return length(get(answer, "tasks", [])) == length(get(problem, "tasks", []))
    list_calls(entry) = [(call["method"], get(call, "expression", "")) for call in entry["calls"][1:end-1]]
    found, expected = list_calls(answer), list_calls(problem)
    is_long = haskey(answer, "more_calls") || haskey(problem, "more_calls")
    known = min(get(answer, "unknown_calls_after", is_long ? 8 : length(found)), length(found))
    haskey(answer, "unknown_calls_after") || is_long || return found == expected
    rest = is_long ? min(4, length(found) - known) : length(found) - known
    length(expected) >= max(known, rest) && found[1:known] == expected[1:known] || return false
    is_same_call(one, other, index) = haskey(answer, "unknown_calls_after") && index == 1 ? first(one) == first(other) : one == other
    return all(is_same_call.(found[end-rest+1:end], expected[end-rest+1:end], 1:rest))
end

"""
Build a file for `count` random programs, and run each `run_<k>` with each argument through it and with the code of the tests. Return how many calls ended
alike, how many differ, how many stopped at the memory, whose limit differs, how many printed, and how many faults had the same names as a test in `giulia explain-fault`. A file whose sizes of the frames are not
those of the tables in the store counts as a difference. What a file prints comes from stock Julia. With the variable `GIULIA_EXECUTABLES`, write each file into this folder,
with a line in `<round>.calls` for each call, and its output and error output in files of their own. Each round has its own list, because a file that
two processes open with `"a"` can lose a line: Julia goes to its end once, and does not use `O_APPEND`.
"""
function compare_executables(random, count)
    calls = different = memory = printing = named = 0
    folder_of_files = get(ENV, "GIULIA_EXECUTABLES", "")
    round = rand(random, UInt32)
    mktempdir() do folder
        with_new_server(folder; seed = draw_server_seed(random)) do send
            for index in 1:count
                program_text = add_text_functions(first(make_language_program(random)))
                text = program_text * START_RUN
                branch = "p$index"
                send("branch", branch, "main")
                code, answer = send("set", branch; input = text)
                name_of_file = "$round-$index"
                path = joinpath(folder, name_of_file)
                # Each second file has the code for each x86-64 processor, and also each file that another machine can run later.
                processor = iseven(index) || !isempty(folder_of_files) ? "x86-64" : "native"
                code == 0 && ((code, answer) = send("build", branch, START_FUNCTION, path, "--processor", processor))
                if code != 0
                    println("The edit or the build of a program failed: $answer\nin the program:\n$text\n")
                    different += 1
                    continue
                end
                program = read_edit_program(answer)
                isempty(folder_of_files) || cp(path, joinpath(folder_of_files, name_of_file); force = true)
                _, frame_faults = compare_frame_sizes(path, folder)
                if !isempty(frame_faults)
                    different += 1
                    println("The sizes of the frames differ from the tables of the store: $(first(frame_faults, 5))\nin the program:\n$text\n")
                end
                compiled = compile_program(text)
                program_calls = [("run_$run", argument) for run in 1:3 for argument in CALL_ARGUMENTS]
                results = run_calls(compiled, program_calls)
                julia_module = define_in_julia(program_text; is_interpreted = true)
                send("set", branch; input = join(make_call_test("run_$run", place) for run in 1:3 for place in eachindex(CALL_ARGUMENTS)))
                problems = Dict(problem["test"] => problem for problem in get(ask_json(send, "test", branch, "--all"), "problems", []))
                for ((name, argument), result) in zip(program_calls, results)
                    calls += 1
                    code, output, errors = run_executable(path, name[end:end], argument)
                    found = (code, output, remove_fault_calls(errors))
                    if result.outcome == Giulia.stopped && startswith(result.text, "the run used ")
                        memory += 1
                        continue
                    end
                    printed = find_printed(julia_module, name, argument, result, found[2])
                    printing += !isempty(printed)
                    reason = result.outcome == Giulia.stopped ? find_file_reason(julia_module, name, argument, result) : ""
                    expected = find_expected_end(result, reason, printed, name_of_file, program, branch)
                    if !is_same_end(found, expected, julia_module, name, argument)
                        different += 1
                        println("The call $name($(repr(argument))) differs.\nthe code of the tests: $(result.outcome) $(repr(result.text))\nstock Julia prints: $(repr(printed))\nthe file must give: $(repr(expected))\nthe file: $(repr(found))\nin the program:\n$text\n")
                    elseif result.outcome == Giulia.stopped
                        problem = get(problems, find_call_test(name, argument), nothing)
                        answer = ask_json(send, "explain-fault", path; input = errors)
                        if isnothing(problem) || answer["code"] != 0 || !has_same_fault_calls(answer, problem)
                            different += 1
                            println("The names of the calls of $name($(repr(argument))) differ.\na test: $problem\nthe file: $answer\nthe line: $errors\nin the program:\n$text\n")
                        else
                            named += 1
                        end
                    end
                    if !isempty(folder_of_files)
                        call = "$name_of_file-$(name[end])-$(findfirst(==(argument), CALL_ARGUMENTS))"
                        write(joinpath(folder_of_files, "$call.output"), found[2])
                        write(joinpath(folder_of_files, "$call.errors"), errors)
                        open(io -> println(io, join((call, name_of_file, name[end], findfirst(==(argument), CALL_ARGUMENTS), found[1]), '\t')),
                             joinpath(folder_of_files, "$round.calls"), "a")
                    end
                end
                rm(compiled.code_path; force = true)
            end
        end
    end
    return (; calls, different, memory, printing, named)
end

"The definitions of a program by their slots, as texts."
read_definition_texts(text) = Dict(get_slot(definition) => definition.text for definition in read_definitions(text) if !(definition isa Giulia.FunctionName))

"Remove the count of the compiled functions from the answer of a build, because a build after the delete compiles all."
forget_compiled(answer) = replace(answer, r"\"compiled\": \d+, " => "")

"""
Whether two builds of one text gave the same file. Each edit gives the program a new number, and the file has it. When the number got one more digit,
the parts after it have other places, and only the counts of the functions are compared.
"""
function is_same_program(build, later)
    read_count(answer) = match(r"\"functions\": \d+", answer).match
    (build.code, later.code) == (0, 0) && read_count(build.answer) == read_count(later.answer) || return false
    old, new = (codeunits("program $(read_edit_program(answer))\n") for answer in (build.answer, later.answer))
    length(old) == length(new) || return true
    place = findfirst(old, build.bytes)
    return place !== nothing && later.bytes == [build.bytes[1:first(place)-1]; new; build.bytes[last(place)+1:end]]
end

"""
Give a branch a random program, and make `edit_count` random edits. Half of them give one or two functions of the program a new body with the same types.
One in five gives the branch another one of 8 random programs, in which the same name has another type. The other ones take one or two definitions of
such a program, which often breaks the start function.

After an edit that the build takes, delete all code of the store and build again: both builds must give the same answer and the same bytes. After an edit
that breaks the start function, the build gives the same error with the kept code and without it, and the program from before the edit gives its
file from before again, with the code of before in half of the cases. So an edit after it can lead to a build. Return how many edits led to a file, how
many of them needed new code, how many led to no file, and how many differ.
"""
function compare_kept_builds(random, edit_count)
    built = compiled = refused = different = 0
    programs = [make_started_program(random) for _ in 1:8]
    definitions = [read_definition_texts(program.text) for program in programs]
    mktempdir() do folder
        with_new_server(folder; seed = draw_server_seed(random)) do send
            path = joinpath(folder, "file")
            set_program(text) = send("set", "main", "--whole"; input = text)
            function build()
                code, answer = send("build", "main", START_FUNCTION, path)
                return (; code, answer = forget_compiled(answer), bytes = code == 0 ? read(path) : UInt8[], compiles_nothing = contains(answer, "\"compiled\": 0, "))
            end
            is_same_build(one, other) = (one.code, one.answer, one.bytes) == (other.code, other.answer, other.bytes)
            show_build(build) = "exit code $(build.code), $(length(build.bytes)) bytes, $(build.answer)"
            function report(message, before, after)
                different += 1
                println("$message\nbefore: $(show_build(before))\nafter:  $(show_build(after))\nthe bytes are equal: $(before.bytes == after.bytes)\n$(last(send("show", "main")))\n")
            end
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            Giulia.run_commands!(database, "PRAGMA busy_timeout = 10000")
            # Without the kept texts too, the next build makes each part of the file.
            delete_code() = foreach(table -> Giulia.run_query!(database, "DELETE FROM $table"), ("code", "kept_builds"))
            try
                current = 1
                send("set", "main"; input = programs[current].text)
                good = (; build = build(), text = last(send("show", "main")), program = current)
                good.build.code == 0 || error("the first program gives no file: $(good.build.answer)\n$(programs[current].text)")
                for _ in 1:edit_count
                    choice = rand(random)
                    if choice < 0.5
                        send("set", "main"; input = join(make_new_texts(programs[current].generator, rand(random, 1:2)), "\n"))
                    elseif choice < 0.7
                        current = rand(random, eachindex(programs))
                        set_program(programs[current].text)
                    else
                        other = rand(random, definitions)
                        slots = rand(random, sort!(collect(keys(other))), rand(random, 1:2))
                        send("set", "main"; input = join((other[slot] for slot in slots), "\n"))
                    end
                    kept = build()
                    if kept.code == 0
                        built += 1
                        compiled += !kept.compiles_nothing
                        delete_code()
                        new = build()
                        is_same_build(kept, new) || report("A build after the delete of the code differs.", kept, new)
                        new.compiles_nothing && report("A build after the delete of the code compiled nothing.", kept, new)
                        good = (; build = new, text = last(send("show", "main")), program = current)
                    else
                        refused += 1
                        if rand(random, Bool)
                            delete_code()
                            new = build()
                            is_same_build(kept, new) || report("The error of a build after the delete of the code differs.", kept, new)
                        end
                        set_program(good.text)
                        current = good.program
                        repaired = build()
                        is_same_program(good.build, repaired) || report("The program from before an edit does not give its file again.", good.build, repaired)
                    end
                end
            finally
                Giulia.close_database!(database)
            end
        end
    end
    return (; built, compiled, refused, different)
end

"""
Make random edits, builds and starts of the server in any order, for a random program with a test for each call. Each answer of the compiler then comes from the memory, from the check of an edit,
from a build or from the plan of the tests. At the end, the file gives for each call what the file of a new store with the same text gives, and before each start, the store has a row in
`readers` for each read of a state: a missing row lets an old answer stay after an edit. An edit that gives an error goes back. Return the counts of `compare_kept_builds`.
"""
function compare_after_starts(random, step_count)
    built = compiled = refused = different = 0
    programs = [make_started_program(random) for _ in 1:4]
    definitions = [read_definition_texts(program.text) for program in programs]
    tests = join(make_call_test("run_$run", place) for run in 1:3 for place in eachindex(CALL_ARGUMENTS))
    # A test that fails is no error of the edit.
    is_good(answer) = contains(last(answer), "\"errors\": []")
    function report(message, folder)
        different += 1
        println("$message\n$(with_new_server(send -> last(send("show", "main")), folder))\n")
    end
    function build(send, folder)
        code, answer = send("build", "main", START_FUNCTION, joinpath(folder, "file"))
        built += code == 0
        compiled += code == 0 && !contains(answer, "\"compiled\": 0, ")
        return code == 0
    end
    mktempdir() do folder
        text = first(programs).text * tests
        with_new_server(send -> is_good(send("set", "main"; input = text)) || error("the first program has an error:\n$text"), folder; seed = draw_server_seed(random))
        # Each start has up to three steps, so an edit can find in the store what the build of an earlier start left there.
        while step_count > 0
            with_new_server(folder; seed = draw_server_seed(random)) do send
                for _ in 1:rand(random, 1:3)
                    step_count -= 1
                    if rand(random) < 0.3
                        build(send, folder)
                        continue
                    end
                    other = rand(random, definitions)
                    input = rand(random) < 0.6 ? join(make_new_texts(first(programs).generator, 1), "\n") : other[rand(random, sort!(collect(keys(other))))]
                    if is_good(send("set", "main"; input))
                        text = last(send("show", "main"))
                    else
                        refused += 1
                        is_good(send("set", "main", "--whole"; input = text)) || error("the program from before an edit has an error:\n$text")
                    end
                end
            end
            missed = list_missing_readers(folder)
            isempty(missed) || report("$(length(missed)) reads of states have no row in `readers`.", folder)
        end
        mktempdir() do new_folder
            is_built = with_new_server(send -> build(send, folder), folder)
            is_new_built = with_new_server(send -> is_good(send("set", "main", "--whole"; input = text)) && build(send, new_folder), new_folder; seed = draw_server_seed(random))
            calls = [(string(run), argument) for run in 1:3 for argument in CALL_ARGUMENTS]
            run_calls_of(path) = [run_executable(joinpath(path, "file"), call...)[1:2] for call in calls]
            is_built == is_new_built && (!is_built || run_calls_of(folder) == run_calls_of(new_folder)) || report("The file differs from that of a new store.", folder)
        end
    end
    return (; built, compiled, refused, different)
end

"""
The pieces of a program whose names and conditions are in its file. Each piece has the slots that a random edit can delete, the use of the piece in the start function,
and the forms of its text, in which `N` is a number from 1 to 3.
"""
const TEXT_PIECES = [
    (; slots = ["get_share(Int, Int)"], use = "get_share(size, 9)", forms = [
        "function get_share(part::Int, whole::Int)\n    requires(0 <= part && part <= whole + N)\n    provides(r -> r <= 100 * N)\n    return part * N\nend\n",
        "function get_share(part::Int, whole::Int)\n    requires(part <= whole * N)\n    return part * N\nend\n",
        "function get_share(part::Int, whole::Int)\n    return split_text(part) * N\nend\n"]),
    (; slots = ["maintains(Point)", "make_point(Int)"], use = "make_point(size).x", forms = [
        """
        struct Point
            x::Int
            y::Int
        end
        maintains(Point, point -> point.x < 9 * N)
        function make_point(x::Int)
            return Point(x, N)
        end
        """,
        """
        struct Point
            y::Int
            x::Int
            z::Int
        end
        maintains(Point, moved -> moved.x < 7 * N)
        function make_point(x::Int)
            later = () -> Point(N, x, 1)
            return later()
        end
        """]),
    # Only the start function can break this condition. The condition is too large for a copy in its callers, so an edit of it changes no code of the start function.
    (; slots = ["maintains(Level)"], use = "Level(size).number", forms = [
        "struct Level\n    number::Int\nend\nmaintains(Level, level -> level.number < 9 * N && level.number + 1 < 20 * N && level.number + 2 < 30 * N && level.number + 3 < 40 * N && level.number + 4 < 50 * N)\n",
        "maintains(Level, held -> held.number + N < 90 && held.number * 2 < 80 && held.number * 3 < 70 && held.number * 4 < 60 && held.number * 5 < 55 + N)\n"]),
    # Two branches with a definition each have two definitions of one name after a merge.
    (; slots = ["add_one(Int)"], use = "count_down(size)", forms = [
        "function add_one(size::Int)\n    requires(size < 40 * N)\n    return size + 1\nend\nfunction count_calls(size::Int)\n    return add_one(size)\nend\n",
        "function add_one(size::Int)\n    requires(size < 30 * N)\n    return size + 1\nend\nfunction get_share(part::Int, whole::Int)\n    return add_one(part)\nend\n"]),
    (; slots = ["area(Shape)", "area(Square)"], use = "area(make_shape(size))", forms = [
        """
        abstract type Shape end
        struct Square <: Shape
            side::Int
        end
        struct Circle <: Shape
            size::Int
        end
        function make_shape(size::Int)::Shape
            if size == N
                return Square(size)
            end
            return Circle(size)
        end
        function area(shape::Square)
            return shape.side * N
        end
        function area(shape::Circle)
            return shape.size * 3
        end
        """,
        "function area(shape::Shape)\n    return N\nend\n",
        "function area(shape::Union{Nothing,Circle})\n    requires(shape !== nothing)\n    return N\nend\n"]),
    (; slots = ["read_size(Any)"], use = "read_size(Any[Sized(N)][1])", forms = [
        "struct Sized\n    size::Int\nend\nfunction read_size(value::Any)\n    return value.size::Int + N\nend\n",
        "struct Sized\n    size::Int\n    other::Int\nend\nfunction Sized(size::Int)\n    return Sized(size, N)\nend\nfunction read_size(value::Any)\n    return value.size::Int\nend\n"]),
    (; slots = ["count_calls(Int)"], use = "count_calls(size)", forms = [
        """
        function count_calls(size::Int)
            try
                return [1, 2][size + N]
            catch
                return ncodeunits(string(catch_backtrace()))
            end
        end
        """,
        "function count_calls(size::Int)\n    return size + N\nend\n"]),
    (; slots = ["LIMIT", "make_limit(Int)"], use = "LIMIT", forms = [
        "const LIMIT = make_limit(N)\nfunction make_limit(size::Int)\n    requires(size > 0)\n    return size + N\nend\n",
        "const LIMIT = N\n"]),
    (; slots = ["split_text(Int)", "cut_text(Int)"], use = "split_text(size) + cut_text(size)", forms = [
        "function split_text(size::Int)\n    requires(size < 10 * N)\n    return size + N\nend\nfunction cut_text(size::Int)\n    requires(size < 20 * N)\n    return size * N\nend\n",
        "function split_text(size::Int)\n    requires(cut_text(size) < 90 * N)\n    return size\nend\n"]),
    (; slots = ["count_down(Int)"], use = "count_down(size)", forms = [
        """
        function count_down(size::Int)
            declares(!outside_effect)
            declares(throws(DivideError))
            while size > 0
                size = size - N
            end
            return size
        end
        """,
        """
        function count_down(size::Int)
            declares(ends(measure = size + N))
            if size <= 0
                return 0
            end
            return count_down(size - N)
        end
        """]),
    (; slots = ["wrap(T)"], use = "wrap(size).value + wrap(\"a\").count", forms = [
        "struct Box{T}\n    value::T\n    count::Int\nend\nfunction wrap(value::T) where {T}\n    requires(N > 0)\n    return Box{T}(value, N)\nend\n",
        "struct Box{T}\n    count::Int\n    value::T\nend\nmaintains(Box, box -> box.count < 5)\nfunction wrap(value::T) where {T}\n    return Box{T}(N, value)\nend\n"])]

const TEXT_NAMES = ["get_share", "Point", "make_point", "Shape", "Square", "area", "Sized", "count_calls", "LIMIT", "split_text", "cut_text", "wrap", "Box", "moved", "helper"]
const TEXT_START = "start_parts(Vector{String})"

"The names and the slots of the definitions in the text of `show`. A name that two definitions have comes with its number."
function read_shown_definitions(text)
    names = [name[1] for name in eachmatch(r"^(?:function|struct|const|abstract type) ([^\s({]+)"m, text)]
    slots = ["$(name[1])($(join((last(split(argument, "::")) for argument in split(name[2], ", ")), ", ")))" for name in eachmatch(r"^function ([^\s({]+)\(([^()]*)\)"m, text)]
    return (; names, slots)
end

"""
Make random edits of a program whose file has many names and conditions, on two branches, and build after each one: a new body or another form of a piece, another set of
the pieces that the start function uses, a new name, also one that another definition has, a definition that goes away, a new one, and a merge of the other branch. After an edit that breaks the start function,
the branch gets its last program with a file again, or it starts again from the first program.
Between two builds, `collect` can run, and the safety level can change. After each build, delete the kept texts and build again: both builds must give the same answer and
the same bytes. Return how many builds gave a file, how many did not, and how many differ.
"""
function compare_build_texts(random, edit_count)
    built = refused = different = 0
    write_piece(piece) = replace(rand(random, piece.forms), r"\bN\b" => _ -> string(rand(random, 1:3)))
    function write_start()
        uses = [replace(piece.use, r"\bN\b" => "2") for piece in TEXT_PIECES if rand(random) < 0.8]
        return "function start_parts(arguments::Vector{String})::Int\n    size = length(arguments)\n    total = 0\n" * join("    total = total + $use\n" for use in uses) * "    return total\nend\n"
    end
    write_program() = "# group main.gl\n" * join(replace(first(piece.forms), r"\bN\b" => "2") for piece in TEXT_PIECES if piece.slots != ["add_one(Int)"]) * write_start()
    mktempdir() do folder
        with_new_server(folder; seed = draw_server_seed(random)) do send
            path = joinpath(folder, "file")
            function build(branch, level)
                code, answer = send("build", branch, TEXT_START, path, "--safety", level)
                return (; code, answer = forget_compiled(answer), bytes = code == 0 ? read(path) : UInt8[])
            end
            # No edit changes the branch `main`.
            send("set", "main"; input = write_program())
            foreach(branch -> send("branch", branch, "main"), ("first", "second"))
            good = Dict{String,String}()     # the text of the last program of each branch that gave a file
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            Giulia.run_commands!(database, "PRAGMA busy_timeout = 10000")
            try
                for _ in 1:edit_count
                    branch = rand(random, ("first", "first", "second"))
                    edits = String[]
                    for _ in 1:rand(random, (1, 1, 1, 2))
                        choice = rand(random)
                        code, answer = if choice < 0.1
                            send("set", branch; input = write_piece(only(piece for piece in TEXT_PIECES if piece.slots == ["add_one(Int)"])))
                        elseif choice < 0.4
                            send("set", branch; input = write_piece(rand(random, TEXT_PIECES)))
                        elseif choice < 0.55
                            send("set", branch; input = write_start())
                        elseif choice < 0.70
                            send("rename", branch, rand(random, read_shown_definitions(last(send("show", branch))).names), rand(random, TEXT_NAMES))
                        elseif choice < 0.74
                            send("delete", branch, rand(random, rand(random, TEXT_PIECES).slots))
                        elseif choice < 0.79
                            send("delete", branch, rand(random, read_shown_definitions(last(send("show", branch))).slots))
                        elseif choice < 0.89
                            # A merge of all edits often has a conflict. One of a single definition can bring a second one of the same name.
                            other = branch == "first" ? "second" : "first"
                            only_one = rand(random) < 0.7 ? ["--only", rand(random, read_shown_definitions(last(send("show", other))).names)] : String[]
                            send("merge", other, branch, only_one...)
                        elseif choice < 0.95
                            send("set", branch; input = "function $(rand(random, TEXT_NAMES))(text::String)\n    return $(rand(random, 1:9))\nend\n")
                        else
                            send("collect")
                        end
                        push!(edits, "$branch, $choice: $code $(first(answer, 200))")
                    end
                    level = rand(random, ("2", "2", "2", "1"))
                    kept = build(branch, level)
                    Giulia.run_query!(database, "DELETE FROM kept_builds")
                    new = build(branch, level)
                    if kept != new
                        different += 1
                        println("A build without the kept texts differs, at the level $level.\n$(join(edits, '\n'))\nkept: $(kept.answer)\nnew:  $(new.answer)\n$(last(send("show", branch)))\n")
                    end
                    if new.code == 0
                        built += 1
                        good[branch] = last(send("show", branch))
                    else
                        refused += 1
                        if !haskey(good, branch) || rand(random, Bool) || first(send("set", branch, "--whole"; input = good[branch])) != 0
                            send("delete-branch", branch)
                            send("branch", branch, "main")
                            delete!(good, branch)
                        end
                    end
                end
            finally
                Giulia.close_database!(database)
            end
        end
    end
    return (; built, refused, different)
end
