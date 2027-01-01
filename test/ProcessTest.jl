# The commands and the programs of the library, compared with stock Julia: the words and the print of a command, the pipelines, the streams of a program, its end, and
# the exceptions. `ProcessServerTest` has the programs that a server, an instance and an executable start.

load_helpers("LanguageRun", "LanguageText", "ProcessLibrary")

const DESCRIBE_TEXT = """
    # The result of an action, or its exception as Julia shows it.
    function describe_result(action::Function)::String
        try
            return repr(action())
        catch exception
            return sprint(showerror, exception)
        end
    end
    """

const COMMAND_CASES = DESCRIBE_TEXT * """
    struct Label
        name::String
    end
    function Base.show(io::IO, label::Label)
        print(io, "<", label.name, ">")
    end

    function list_commands(text::String)::Vector{Cmd}
        number = ncodeunits(text)
        words = [text, "b c", ""]
        empty = String[]
        inner = `git -C \$text`
        return [`git`, `git log \$text`, `git log \$text/\$number`, `a\$(text)b\$(text)c`, `git \$words`, `x\$words`, `\$(words)y`, `\$words\$words`, `git \$empty`, `git a\$(empty)b`, `\$empty`,
                `git \$inner log`, `\$inner log`, `\$inner/log`, `git \$(1.5) \$('c') \$(:name) \$(true) \$([1, 2])x`, `git \$((1, "a", 'b'))`, `git \$(Label(text))`, `git '\$text' "\$text \\\$" \\\$`,
                `git '' a`, `git \$("")`, `git \$("")\$("")`, `git ' ' '*' '~' '~a' a~ '"' "'" '\\' \\\\ '\\`'`, `é 😀 'é é'`, Cmd([text, "x y"]), Cmd(["it's", "a\\\$b", "a`b", "a'`", "~", "a\\nb", "a\\tb"]), ``]
    end
    function show_commands(text::String)::String
        lines = String[]
        for command in list_commands(text)
            push!(lines, string(repr(command), " | ", length(command.exec), " ", repr(command.exec)))
        end
        return join(lines, "\\n")
    end
    function show_changes(text::String)::String
        command = `git log`
        changed = [ignorestatus(command), detach(command), Cmd(command; dir = text), setenv(command, ["A=1", "B=x y"]), setenv(command, ["A=1"]; dir = text), setenv(command; dir = text),
                   addenv(command, ["A=1", "A=3"]; inherit = false), addenv(setenv(command, ["A=1"]), ["A=5"]), setenv(command, ["GITHUB_TOKEN=x", "PATH=y", "MY_PASSWORD=z", "A", "KEYS=1", ""]),
                   setenv(command, ["A=1"]; dir = "x\\"y"), setenv(setenv(command, ["A=1"]), nothing), Cmd(Cmd([text]); dir = text, ignorestatus = true, detach = true)]
        lines = String[]
        for one in changed
            push!(lines, string(one, " ", one.ignorestatus, " ", one.flags, " ", repr(one.dir)))
        end
        return join(lines, "\\n")
    end
    function show_command_errors(text::String)::String
        zero = String(copy(UInt8[97, 0]))
        inner = setenv(`git`, ["A=1"])
        return join([describe_result(() -> `git \$zero`), describe_result(() -> `git \$nothing`), describe_result(() -> `git \$inner`), describe_result(() -> `\$inner log`),
                     describe_result(() -> addenv(`git`, ["A"]; inherit = false)), describe_result(() -> setenv(`git`, [zero])), describe_result(() -> pipeline(`git`; append = true))], "\\n")
    end
    # The environment of a command in the order of its names, or the exception. The order of a `Dict` is not that of Julia.
    function show_environment(make::Function)::String
        try
            env = make().env
            if env === nothing
                return "no environment"
            end
            return repr(sort(env))
        catch exception
            return sprint(showerror, exception)
        end
    end
    function show_environments(text::String)::String
        command = setenv(`git`, ["A=1", "B=2"])
        part = SubString("C=1 D=2", 1, 3)
        zero = String(copy(UInt8[97, 0]))
        none = Dict{String,String}()
        lines = [show_environment(() -> setenv(command, "C" => text)), show_environment(() -> setenv(command, "C" => 1, "D" => nothing, SubString(text, 1, 1) => 2.5, "é" => 'x')),
                 show_environment(() -> setenv(command, "C" => 1, "C" => 2)), show_environment(() -> setenv(command, Dict("C" => text, "D" => ""))), show_environment(() -> setenv(command, Dict(:C => 1.5))),
                 show_environment(() -> setenv(command, none)), show_environment(() -> setenv(command, ["C" => "1", "D" => text])), show_environment(() -> setenv(command, ("C" => 1, "D" => text))),
                 show_environment(() -> setenv(command, [part])), show_environment(() -> Cmd(command; env = Dict("C" => text))), show_environment(() -> setenv(command, "C" => zero)),
                 show_environment(() -> setenv(command, Dict(zero => "x"))), show_environment(() -> setenv(command, "" => "x", "a=b" => "y")),
                 repr(setenv(command, "C" => text; dir = "/tmp")), repr(setenv(ignorestatus(command), Dict("C" => text); dir = "/"))]
        append!(lines, [show_environment(() -> addenv(command, "B" => 3, "C" => text)), show_environment(() -> addenv(command, "A" => nothing)), show_environment(() -> addenv(command, "A" => nothing, "A" => 5)),
                        show_environment(() -> addenv(command, "A" => 5, "A" => nothing)), show_environment(() -> addenv(command, Dict{String,Union{Nothing,Int}}("A" => nothing, "C" => 2))), show_environment(() -> addenv(command, Dict("A=B" => "c"))),
                        show_environment(() -> addenv(command, Dict(:B => text))), show_environment(() -> addenv(command)), show_environment(() -> addenv(command, none)),
                        show_environment(() -> addenv(`git`, "A" => 1; inherit = false)), show_environment(() -> addenv(`git`; inherit = false)), show_environment(() -> addenv(command, "C" => 1; inherit = false)),
                        show_environment(() -> addenv(command, ["A=", "D=4"])), show_environment(() -> addenv(command, ["=C=1", "B=3=4"])), show_environment(() -> addenv(command, "C" => zero)),
                        show_environment(() -> addenv(setenv(`git`, ["wrong"]), "A" => 1)), show_environment(() -> addenv(command, "Z" => nothing))])
        # The environment of this process belongs to the person, so the text shows only how many variables come and go.
        count = length(addenv(`git`, String[]).env)
        push!(lines, string(count == length(keys(ENV)), " ", length(addenv(`git`, "GIULIA_NEW" => 1).env) - count, " ", length(addenv(`git`, "PATH" => nothing).env) - count, " ", length(addenv(`git`, "PATH" => "x").env) - count))
        return join(lines, "\\n")
    end
    function show_pipelines(text::String)::String
        command = `git log`
        return join([repr(pipeline(command, `wc -l`)), repr(pipeline(command, text)), repr(pipeline(text, command)), repr(pipeline(command; stdout = text, append = true)),
                     repr(pipeline(command, `sort`, text)), repr(pipeline(command; stderr = `wc`)), repr(pipeline(command; stdin = text, stdout = `wc`, stderr = text))], "\\n")
    end
    """

# A text has a `\1` before each word, and a `\2` before the signs that need quotes too.
const ESCAPE_TEXT = """
    function escape_words(text::String)::String
        first, special = split(text, '\\x02')
        words = split(first, '\\x01')
        popfirst!(words)
        return string(shell_escape(words...; special = String(special)), "|", shell_escape(words...))
    end
    """

const PROCESS_CASES = DESCRIBE_TEXT * """
    function read_programs(folder::String)::String
        return join([describe_result(() -> read(`echo hello world`, String)), describe_result(() -> read(`printf 'a\\nb'`)), describe_result(() -> readchomp(`echo hello`)),
                     describe_result(() -> readchomp(`printf 'a\\n\\n'`)), describe_result(() -> readlines(`printf 'a\\nb\\r\\n\\nc'`)), describe_result(() -> read(`true`, String)),
                     describe_result(() -> read(Cmd(`ls`; dir = folder), String)), describe_result(() -> read(Cmd(`pwd`; dir = folder), String)),
                     describe_result(() -> read(setenv(`/usr/bin/env`, ["A=1", "B=x y"]), String)), describe_result(() -> read(addenv(`sh -c 'echo \$A'`, ["A=1"]), String)),
                     describe_result(() -> read(addenv(setenv(`/bin/sh -c 'echo \$A \$B \$C'`, ["A=1", "B=2"]), ["C=3", "B=5"]), String)),
                     describe_result(() -> read(`sh -c 'echo \$0 "\$1"' 'a b' "\$folder x"`, String)), describe_result(() -> read(ignorestatus(`sh -c 'echo a; exit 3'`), String))], "\\n")
    end
    # A program that gets the rest of an `IOBuffer`. One that ends before it reads a large input gives an exception of the task that writes.
    function read_buffers(folder::String)::String
        half = IOBuffer("abcdef")
        read(half, 2)
        written = IOBuffer()
        write(written, "abc")
        lines = [describe_result(() -> (read(pipeline(`cat`; stdin = half), String), position(half), eof(half))), describe_result(() -> read(pipeline(`cat`; stdin = half), String)),
                 describe_result(() -> read(pipeline(`cat`; stdin = written), String))]
        seekstart(written)
        append!(lines, [describe_result(() -> read(pipeline(`cat`; stdin = written), String)), describe_result(() -> read(pipeline(`cat`; stdin = IOBuffer()), String)),
                        describe_result(() -> success(pipeline(`cat`; stdin = IOBuffer("abc"), stdout = devnull))), describe_result(() -> length(read(pipeline(`cat`; stdin = IOBuffer(repeat("abc", 1000000)))))),
                        describe_result(() -> read(pipeline(IOBuffer("b\na\n"), `sort`, `tr a-z A-Z`), String)), describe_result(() -> run(`grep -q b`, IOBuffer("a\nb\n")).exitcode)])
        process = open(`cat`, "r", IOBuffer("the input"))
        push!(lines, describe_result(() -> read(process, String)))
        wait(process)
        broken = write_to_ended_program(repeat("abc", 1000000))
        append!(lines, [broken, string(write_to_ended_program("abc") in ("true", broken))])
        return join(lines, "\n")
    end
    # `true` ends and reads nothing. A write that does not fit into the pipe always fails. A small one fails only when `true` ends before it.
    function write_to_ended_program(input::String)::String
        try
            return string(success(pipeline(`true`; stdin = IOBuffer(input))))
        catch exception
            return string(exception isa TaskFailedException, " ", sprint(showerror, (exception::TaskFailedException).task.exception))
        end
    end
    function check_ends(folder::String)::String
        lines = [describe_result(() -> success(`true`)), describe_result(() -> success(`false`)), describe_result(() -> success(`sh -c 'kill -9 \$\$'`)),
                 describe_result(() -> success(pipeline(`true`, `false`))), describe_result(() -> success(pipeline(`false`, `true`))), describe_result(() -> success(pipeline(`true`, `true`)))]
        for code in [0, 1, 2, 77, 127, 128, 255]
            push!(lines, describe_result(() -> run(ignorestatus(`sh -c "exit \$code"`)).exitcode))
            push!(lines, describe_result(() -> run(`sh -c "exit \$code"`)))
        end
        for signal in [1, 2, 3, 6, 9, 15]
            push!(lines, describe_result(() -> run(ignorestatus(`sh -c "kill -\$signal \\\$\\\$"`)).termsignal))
            push!(lines, describe_result(() -> run(`sh -c "kill -\$signal \\\$\\\$"`)))
        end
        return join(lines, "\\n")
    end
    function fail_to_start(folder::String)::String
        plain = joinpath(folder, "plain")
        write(plain, "echo script \\\$1")
        without_mode = describe_result(() -> run(`\$plain`))
        chmod(plain, 493)
        return join([describe_result(() -> run(`no-such-program-here a`)), describe_result(() -> run(`./no-such-program`)), describe_result(() -> run(Cmd(`true`; dir = joinpath(folder, "missing")))),
                     describe_result(() -> run(``)), describe_result(() -> run(`\$folder`)), without_mode, describe_result(() -> read(`\$plain a`, String)),
                     describe_result(() -> read(Cmd(`./plain b`; dir = folder), String)), describe_result(() -> read(`no-such-program-here`)), describe_result(() -> success(`no-such-program-here`)),
                     describe_result(() -> open(`no-such-program-here`, "r")), describe_result(() -> run(pipeline(`true`, `no-such-program-here`))),
                     describe_result(() -> run(Cmd([String(copy(UInt8[97, 0]))]))), describe_result(() -> run(setenv(`true`, ["PATH=/nowhere"]))),
                     describe_result(() -> run(pipeline(`true`; stdin = joinpath(folder, "missing")))), describe_result(() -> run(pipeline(`true`; stdout = joinpath(folder, "missing", "x")))),
                     describe_result(() -> open(`true`, "x"))], "\\n")
    end
    function write_program(path::String, text::String, mode::Int)
        write(path, text)
        chmod(path, mode)
    end
    function list_search_paths()::Vector{String}
        return ["first:second:third", "third:second", "first", "missing", "missing:first:missing", "", ":second", "second:", "second//:x", "other/x:third"]
    end
    function list_search_names()::Vector{String}
        return ["tool", "other", "first", "./tool", "second/tool", "missing"]
    end
    # The first `tool` has no right to start, and the second one has no `#!`.
    function write_programs(folder::String)
        for name in ["first", "second", "third"]
            mkdir(joinpath(folder, name))
        end
        write_program(joinpath(folder, "first", "tool"), "echo first", 420)
        write_program(joinpath(folder, "second", "tool"), "echo second \\\$0 \\\$1", 493)
        write_program(joinpath(folder, "third", "tool"), "#!/bin/sh\\necho third \\\$0 \\\$1", 493)
        mkdir(joinpath(folder, "first", "other"))
        write_program(joinpath(folder, "other"), "echo other \\\$0", 493)
    end
    function change_for_a_time(folder::String)::String
        name = "GIULIA_TEST_TIME"
        other = "GIULIA_TEST_OTHER"
        look = () -> string(get(ENV, name, "none"), ",", get(ENV, other, "none"))
        steps = String[]
        for value in Union{Nothing,String}[nothing, "first"]
            if value === nothing
                delete!(ENV, name)
            else
                ENV[name] = value
            end
            delete!(ENV, other)
            append!(steps, [look(), describe_result(() -> withenv(look, name => "a", other => 5)), look(), describe_result(() -> withenv(look, name => nothing)), look(),
                            describe_result(() -> withenv(look, name => "x", name => "y")), look(), describe_result(() -> withenv(() -> error("stop"), name => "z", other => 1.5)), look(),
                            describe_result(() -> withenv(look)), describe_result(() -> withenv(() -> withenv(look, other => "inner"), name => "outer")), look(),
                            describe_result(() -> withenv(look, SubString(name, 1, 15) => 'c')), describe_result(() -> withenv(() -> 5, name => "1") + 1), describe_result(() -> withenv(look, "" => "x")),
                            describe_result(() -> withenv(look, "a=b" => "x")), look()])
            # A change of the function itself: the end gives back only the variables of the pairs.
            withenv(name => "a") do
                ENV[name] = "b"
                ENV[other] = "stays"
            end
            push!(steps, look())
            push!(steps, describe_result(() -> withenv(() -> readchomp(`sh -c 'echo \$GIULIA_TEST_TIME'`), name => "for a program")))
        end
        delete!(ENV, name)
        delete!(ENV, other)
        return join(steps, "\\n")
    end
    function find_programs(folder::String)::String
        write_programs(folder)
        closed = joinpath(folder, "closed")
        mkdir(closed)
        write_program(joinpath(closed, "tool"), "echo closed", 493)
        chmod(closed, 0)
        inner = string(folder, "/first:", folder, "/second")
        lines = [repr(path_separator)]
        for path in Union{Nothing,String}[inner, string(folder, "/missing::", folder, "/third/"), string(closed, ":", folder, "/second/../third"), "", folder, nothing]
            withenv("PATH" => path) do
                for name in ["tool", "other", "first", "missing", "", "/", "second/", "./tool", string(folder, "/second/tool"), string(folder, "/first/tool"), string(folder, "//third/./tool"), string(closed, "/tool")]
                    push!(lines, string(name, " ", describe_result(() -> which(name))))
                end
            end
        end
        push!(lines, describe_result(() -> withenv(() -> which(SubString("a tool", 3, 6)), "PATH" => inner)))
        push!(lines, describe_result(() -> withenv(() -> which(String(copy(UInt8[97, 0]))), "PATH" => inner)))
        for name in ["first/tool", "second/tool", "second", "missing", "closed", "closed/tool"]
            push!(lines, string(name, " ", describe_result(() -> isexecutable(joinpath(folder, name)))))
        end
        push!(lines, describe_result(() -> isexecutable(SubString("/bin/sh x", 1, 7))))
        push!(lines, describe_result(() -> isexecutable(String(copy(UInt8[97, 0])))))
        chmod(closed, 493)
        return join(lines, "\\n")
    end
    # A program without a `/` in its name stands in a folder of `PATH`. The search starts at the folder of the command.
    function search_programs(folder::String)::String
        write_programs(folder)
        lines = String[]
        before = ENV["PATH"]
        for path in list_search_paths()
            ENV["PATH"] = path
            for name in list_search_names()
                push!(lines, string(path, " ", describe_result(() -> read(Cmd(`\$name a`; dir = folder), String))))
            end
        end
        ENV["PATH"] = joinpath(folder, "third")
        push!(lines, describe_result(() -> read(`tool a`, String)))
        push!(lines, describe_result(() -> read(Cmd(`tool a`; env = ["PATH=/nowhere"]), String)))
        push!(lines, describe_result(() -> read(Cmd(`echo a`; env = ["A=1"]), String)))
        push!(lines, describe_result(() -> read(Cmd([""]), String)))
        ENV["PATH"] = before
        return join(lines, "\\n")
    end
    # An environment of its own gives a command the same search. Stock Julia then runs no script without `#!`, and it gives the error of the last folder.
    function compare_searches(place::String)::String
        write_programs(place)
        before = ENV["PATH"]
        texts = String[]
        for path in list_search_paths()
            for name in list_search_names()
                ENV["PATH"] = path
                expected = describe_end(Cmd(`\$name a`; dir = place))
                ENV["PATH"] = "/nowhere"
                given = describe_end(Cmd(`\$name a`; dir = place, env = ["A=1", "PATH=\$path"]))
                if given != expected
                    push!(texts, string(path, " ", name, ": ", given, " and ", expected))
                end
            end
        end
        ENV["PATH"] = before
        return join(texts, "\\n")
    end
    function describe_end(command::Cmd)::String
        try
            return read(command, String)
        catch exception
            if exception isa IOError
                return string(exception.code)
            end
            return "another exception"
        end
    end
    function connect_programs(folder::String)::String
        path = joinpath(folder, "out")
        lines = String[]
        run(pipeline(`echo first`; stdout = path))
        push!(lines, read(path, String))
        run(pipeline(`echo second`; stdout = path, append = true))
        push!(lines, read(path, String))
        run(pipeline(`echo third`, path))
        push!(lines, read(path, String))
        run(pipeline(`printf 'b\\na\\nc\\n'`, `sort`, path))
        push!(lines, read(path, String))
        push!(lines, read(pipeline(path, `tr a-c x-z`), String))
        push!(lines, read(pipeline(`printf 'b\\na\\nc\\n'`, `sort`, `tr a-c x-z`), String))
        run(pipeline(`sh -c 'echo out; echo err >&2'`; stdout = path, stderr = joinpath(folder, "err")))
        push!(lines, string(read(path, String), read(joinpath(folder, "err"), String)))
        push!(lines, read(pipeline(`sh -c 'echo out; echo err >&2'`; stderr = devnull), String))
        push!(lines, read(pipeline(pipeline(`sh -c 'echo out; echo err >&2'`; stderr = `tr e E`); stdout = devnull), String))
        push!(lines, describe_result(() -> run(pipeline(`true`, `false`))))
        push!(lines, describe_result(() -> run(pipeline(`false`, `sh -c 'exit 3'`))))
        push!(lines, describe_result(() -> run(ignorestatus(pipeline(`true`, `false`)))))
        push!(lines, describe_result(() -> success(run(pipeline(ignorestatus(`false`), `true`)))))
        return join(lines, "\\n")
    end
    function use_buffers(folder::String)::String
        output = IOBuffer()
        errors = IOBuffer()
        run(pipeline(`sh -c 'echo out; echo err >&2; echo more'`; stdout = output, stderr = errors))
        texts = [String(take!(output)), String(take!(errors))]
        run(pipeline(`head -c 300000 /dev/zero`; stdout = output))
        push!(texts, string(length(take!(output))))
        path = joinpath(folder, "log")
        stream = open(path, "w")
        write(stream, "before\\n")
        flush(stream)
        run(pipeline(`echo during`; stdout = stream))
        write(stream, "after\\n")
        flush(stream)
        run(pipeline(`sh -c 'echo out; echo err >&2'`; stdout = stream, stderr = stream))
        close(stream)
        push!(texts, read(path, String))
        stream = open(path)
        push!(texts, read(pipeline(`cat`; stdin = stream), String))
        push!(texts, string(eof(stream)))
        close(stream)
        stream = open(path, "a")
        write(stream, "last\\n")
        flush(stream)
        run(pipeline(`echo appended`; stdout = stream))
        close(stream)
        push!(texts, read(path, String))
        return join(texts, "|")
    end
    function use_streams(folder::String)::String
        texts = String[]
        process = open(`cat`, "r+")
        for line in ["a", "", "é"]
            println(process, line)
            push!(texts, readline(process))
        end
        push!(texts, string(isopen(process), isreadable(process), iswritable(process), process_running(process)))
        write(process, "rest")
        close(process.in)
        push!(texts, read(process, String))
        wait(process)
        push!(texts, string(process, process.exitcode, success(process), eof(process), process_exited(process), process_signaled(process)))
        push!(texts, describe_result(() -> write(process, "x")))
        push!(texts, describe_result(() -> getpid(process)))
        push!(texts, describe_result(() -> open(`cat`, "w") isa IO))
        path = joinpath(folder, "written")
        process = open(pipeline(`tr a-z A-Z`; stdout = path), "w")
        write(process, "some text")
        close(process)
        wait(process)
        push!(texts, read(path, String))
        push!(texts, open(`cat`, "r+") do stream
            write(stream, "inside")
            close(stream.in)
            return read(stream, String)
        end)
        push!(texts, describe_result(() -> open(stream -> readline(stream), `printf 'a\\nb\\n'`)))
        push!(texts, describe_result(() -> open(stream -> read(stream, String), `sh -c 'echo a; exit 4'`)))
        push!(texts, describe_result(() -> open(stream -> error("wrong"), `cat`, "w")))
        push!(texts, describe_result(() -> open(`cat`, devnull; read = false).exitcode == 0 || true))
        lines = String[]
        for line in eachline(`printf 'a\\nb\\nc'`)
            push!(lines, line)
        end
        push!(texts, join(lines, ","))
        push!(texts, describe_result(() -> count_lines(`sh -c 'echo a; echo b; exit 5'`)))
        pipe = Pipe()
        process = run(pipeline(`sh -c 'echo out; echo err >&2'`; stdout = pipe, stderr = pipe); wait = false)
        close(pipe.in)
        push!(texts, read(pipe, String))
        wait(process)
        # The program reads before the first write, so it waits for the data.
        input = Pipe()
        output = Pipe()
        process = run(pipeline(`cat`; stdin = input, stdout = output); wait = false)
        close(input.out)
        close(output.in)
        sleep(0.1)
        write(input, "late")
        close(input)
        push!(texts, string(read(output, String), success(process)))
        linked = Pipe()
        same = link_pipe!(linked; reader_supports_async = true, writer_supports_async = true) === linked
        write(linked, "linked")
        close(linked.in)
        push!(texts, string(same, read(linked, String)))
        return join(texts, "|")
    end
    function count_lines(command::Cmd)::Int
        count = 0
        for line in eachline(command)
            count = count + 1
        end
        return count
    end
    function stop_programs(folder::String)::String
        texts = String[]
        for signal in [15, 9, 2]
            process = run(`sleep 100`; wait = false)
            push!(texts, string(process, process_running(process), process.exitcode, " ", process.termsignal, getpid(process) > Int32(1)))
            kill(process, signal)
            wait(process)
            push!(texts, string(process, process_running(process), process.exitcode, " ", process.termsignal, success(process)))
            kill(process)
        end
        process = run(`sleep 100`; wait = false)
        kill(process)
        push!(texts, describe_result(() -> success(process)))
        chain = run(pipeline(`sleep 100`, `sleep 100`); wait = false)
        push!(texts, string(process_running(chain)))
        kill(chain)
        wait(chain)
        push!(texts, string(process_running(chain), process_exited(chain), success(chain)))
        process = run(detach(`sh -c 'ps -o sid= -p \$\$ | tr -d " "; echo \$\$'`), devnull, devnull; wait = false)
        wait(process)
        ids = split_lines(read(detach(`sh -c 'ps -o sid= -p \$\$ | tr -d " "; echo \$\$'`), String))
        push!(texts, string(ids[1] == ids[2]))
        return join(texts, "|")
    end
    function split_lines(text::String)::Vector{String}
        lines = String[]
        line = ""
        for letter in text
            if letter == '\\n'
                push!(lines, line)
                line = ""
            else
                line = string(line, letter)
            end
        end
        return lines
    end
    # Many bytes go through a program while it takes them and gives them back. A pipe holds only a part of them.
    function move_many_bytes(folder::String)::String
        bytes = UInt8[]
        for index in 1:400000
            push!(bytes, UInt8(index % 251))
        end
        process = open(`cat`, "r+")
        writer = @async begin
            write(process, bytes)
            close(process.in)
        end
        back = read(process)
        wait(writer)
        return string(length(back), back == bytes, success(process))
    end
    function describe_read(action::Function)::String
        try
            return repr(action())
        catch exception
            return string(typeof(exception))
        end
    end
    # Several values in one write, and the reads of values, which leave the bytes at the end for the next read.
    function move_values(folder::String)::String
        process = open(`cat`, "r+")
        counts = string(write(process, "ab", '\\n', UInt8[1, 0, 0, 0, 65, 66]), write(process, 'é'), write(process.in, "c", 'd'))
        close(process.in)
        texts = [counts, string(read(process, UInt8), read(process.out, UInt8), read(process, UInt8(1)), read(process, Int32)), describe_read(() -> read(process, Int32(2))), describe_read(() -> read(process, UInt8)),
                 describe_read(() -> read(process, Int32)), describe_read(() -> read(process, String)), describe_read(() -> read(process, Int32)), describe_read(() -> read(process, UInt8))]
        return join(texts, "|")
    end
    function break_pipe(folder::String)::String
        process = open(`true`, "w")
        wait(process)
        first = describe_result(() -> write(process, "text"))
        close(process)
        return string(first, "|", describe_result(() -> write(process, "text")))
    end
    # A task goes on while another one waits for a program.
    function run_beside(folder::String)::String
        order = String[]
        other = @async begin
            sleep(0.05)
            push!(order, "task")
        end
        run(`sleep 0.3`)
        push!(order, "program")
        wait(other)
        first = run(`sleep 0.2`; wait = false)
        second = run(`sleep 0.1`; wait = false)
        waiter = @async begin
            wait(first)
            push!(order, "first")
        end
        wait(second)
        push!(order, "second")
        wait(first)
        wait(waiter)
        return join(order, " ")
    end
    """

list_case_names(text) = [found[1] for found in eachmatch(r"^function (\w+)\((?:text|folder)::String\)::String"m, text) if !contains(text, "Vector{String}\nfunction $(found[1])")]

@testset "a command has the words, the print and the changes of stock Julia" begin
    program = compile_program(join((PROCESS_LIBRARY, COMMAND_CASES), "\n"))
    julia_module = define_in_julia("const IOError = Base.IOError\n" * COMMAND_CASES)
    names = list_case_names(COMMAND_CASES)
    @test length(names) == 5
    @test find_differences(program, COMMAND_CASES, [name => text for name in names for text in ("a", "x y", "/tmp")]; known = nothing) == []
end

@testset "the text of a command for a shell is that of stock Julia" begin
    random = MersenneTwister(67)
    draw_text(pieces, limit) = join(rand(random, pieces, rand(random, 0:limit)))
    calls = [[draw_text(["a", "b", "/x", "é", "😀", " ", "\t", "\n", "\u2003", "'", "\"", "\\", "\$", "*", ";", "`", "|", "\xff"], 4) for _ in 1:rand(random, 0:4)] => draw_text(["*", ";", "'", "a", "é"], 2) for _ in 1:1000]
    results = run_calls(compile_program(join((PROCESS_LIBRARY, ESCAPE_TEXT), "\n")), ["escape_words" => string(("\1" * word for word in words)..., "\2", special) for (words, special) in calls])
    @test [(words, special, result) for ((words, special), result) in zip(calls, results) if result.text != string(Base.shell_escape(words...; special), "|", Base.shell_escape(words...))] == []
end
@testset "a program gives the output, the end and the exceptions that it gives in stock Julia" begin
    program = compile_program(join((PROCESS_LIBRARY, PROCESS_CASES), "\n"))
    julia_module = define_in_julia("const IOError = Base.IOError\nconst link_pipe! = Base.link_pipe!\nconst process_signaled = Base.process_signaled\nconst which = Sys.which\nconst path_separator = Base.Filesystem.path_separator\n" * PROCESS_CASES)
    names = list_case_names(PROCESS_CASES)
    @test length(names) == 15
    @test list_different_cases(program, julia_module, names) == []
    @test mktempdir(folder -> only(run_calls(program, ["compare_searches" => folder]; time_limit = 20.0)).text) == ""
end
