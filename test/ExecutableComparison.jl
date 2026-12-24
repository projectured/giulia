# The random comparisons of the executables: a file gives the result of the code of the tests, it prints what stock Julia prints, and a build with kept code
# gives the bytes of a build that compiles all again.

load_helpers("LanguageRun", "LanguageText", "NewServerUse", "RandomLanguageProgram")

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

"A random program with the text functions that it uses. The first comment of the text functions is that of the group."
make_program_text(random) = "# group main.gl\n" * TEXT_FUNCTIONS * first(make_language_program(random))

"A random program with its start function."
make_started_program(random) = make_program_text(random) * START_RUN

"The number of the program in the answer of an edit."
read_edit_program(answer) = parse(Int, match(r"\"program\": (\d+)", answer)[1])

"What a file gives for a call: the exit code, or the number of its signal as a negative number, the output and the error output."
function run_executable(path, arguments...)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(`$path $arguments`); stdout = output, stderr = errors))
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

"""
Build a file for `count` random programs, and run each `run_<k>` with each argument through it and with the code of the tests. Return how many calls ended
alike, how many differ, how many stopped at the memory, whose limit differs, and how many printed. What a file prints comes from stock Julia. With the variable `GIULIA_EXECUTABLES`, write each file into this folder,
with a line in `<round>.calls` for each call, and its output and error output in files of their own. Each round has its own list, because a file that
two processes open with `"a"` can lose a line: Julia goes to its end once, and does not use `O_APPEND`.
"""
function compare_executables(random, count)
    calls = different = memory = printing = 0
    folder_of_files = get(ENV, "GIULIA_EXECUTABLES", "")
    round = rand(random, UInt32)
    mktempdir() do folder
        with_new_server(folder) do send
            for index in 1:count
                program_text = make_program_text(random)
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
                compiled = compile_program(text)
                program_calls = [("run_$run", argument) for run in 1:3 for argument in CALL_ARGUMENTS]
                results = run_calls(compiled, program_calls)
                julia_module = define_in_julia(program_text; is_interpreted = true)
                for ((name, argument), result) in zip(program_calls, results)
                    calls += 1
                    found = run_executable(path, name[end:end], argument)
                    if result.outcome == Giulia.stopped && startswith(result.text, "the run used ")
                        memory += 1
                        continue
                    end
                    printed = find_printed(julia_module, name, argument, result, found[2])
                    printing += !isempty(printed)
                    reason = result.outcome == Giulia.stopped ? find_file_reason(julia_module, name, argument, result) : ""
                    expected = find_expected_end(result, reason, printed, name_of_file, program, branch)
                    if sort_end_methods(found) != sort_end_methods(expected)
                        different += 1
                        println("The call $name($(repr(argument))) differs.\nthe code of the tests: $(result.outcome) $(repr(result.text))\nstock Julia prints: $(repr(printed))\nthe file must give: $(repr(expected))\nthe file: $(repr(found))\nin the program:\n$text\n")
                    elseif !isempty(folder_of_files)
                        call = "$name_of_file-$(name[end])-$(findfirst(==(argument), CALL_ARGUMENTS))"
                        write(joinpath(folder_of_files, "$call.output"), found[2])
                        write(joinpath(folder_of_files, "$call.errors"), found[3])
                        open(io -> println(io, join((call, name_of_file, name[end], findfirst(==(argument), CALL_ARGUMENTS), found[1]), '\t')),
                             joinpath(folder_of_files, "$round.calls"), "a")
                    end
                end
                rm(compiled.code_path; force = true)
            end
        end
    end
    return (; calls, different, memory, printing)
end

"The definitions of a program by their slots, as texts."
read_definition_texts(text) = Dict(get_slot(definition) => definition.text for definition in read_definitions(text) if !(definition isa Giulia.FunctionName))

"Remove the count of the compiled functions from the answer of a build, because a build after the delete compiles all."
forget_compiled(answer) = replace(answer, r"\"compiled\": \d+, " => "")

"""
Give a branch a random program, and make `edit_count` random edits, each with one or two definitions of 8 random programs in which the same name has another
type. After each edit, build a file, delete all code of the store, and build again. Both builds must give the same answer and the same bytes. Return how
many builds wrote a file, how many refused, and how many differ.
"""
function compare_kept_builds(random, edit_count)
    built = refused = different = 0
    programs = [read_definition_texts(make_started_program(random)) for _ in 1:8]
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = join(values(programs[1]), "\n"))
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            Giulia.run_commands!(database, "PRAGMA busy_timeout = 10000")
            try
                path = joinpath(folder, "file")
                for _ in 1:edit_count
                    other = rand(random, programs)
                    slots = rand(random, sort!(collect(keys(other))), rand(random, 1:2))
                    send("set", "main"; input = join((other[slot] for slot in slots), "\n"))
                    kept = send("build", "main", START_FUNCTION, path)
                    kept_bytes = first(kept) == 0 ? read(path) : UInt8[]
                    Giulia.run_query!(database, "DELETE FROM code")
                    new = send("build", "main", START_FUNCTION, path)
                    new_bytes = first(new) == 0 ? read(path) : UInt8[]
                    if (first(kept), forget_compiled(last(kept)), kept_bytes) != (first(new), forget_compiled(last(new)), new_bytes)
                        different += 1
                        println("A build after the delete of the code differs.\nkept: $kept\nnew:  $new\nthe bytes are equal: $(kept_bytes == new_bytes)\n")
                    elseif first(new) == 0 && contains(last(new), "\"compiled\": 0, ")
                        different += 1
                        println("A build after the delete of the code compiled nothing: $new\n")
                    elseif first(kept) == 0
                        built += 1
                    else
                        refused += 1
                    end
                end
            finally
                Giulia.close_database!(database)
            end
        end
    end
    return (; built, refused, different)
end
