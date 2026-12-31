# Random functions that start programs, connect them, talk to them and stop them, and that talk to themselves through a port or a path: Giulia and stock Julia give the same
# results, ends and exceptions. Each action gives one line, so a difference names its action.

include_comparison("LanguageComparison")
load_test_definitions("FileComparison", "read_library_file")

# The groups of the library that the functions need, as the tests of the programs and of the connections have them.
const COMMAND_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "task.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "function.gl", "substring.gl", "some.gl", "range.gl", "search.gl",
                        "eachsplit.gl", "trim.gl", "standard.gl", "environment.gl", "command.gl", "pipe.gl", "process.gl", "write.gl", "pair.gl", "dictionary.gl", "reference.gl", "order.gl", "list.gl", "type.gl",
                        "address.gl", "socket.gl")
const COMMAND_LIBRARY = join(("# group library/$name\n" * read_library_file(name) for name in COMMAND_GROUPS), "\n")

const COMMAND_FUNCTIONS = raw"""
    # The result of an action, or its exception as Julia shows it.
    function describe_result(action::Function)::String
        try
            return repr(action())
        catch exception
            return string("throws ", sprint(showerror, exception))
        end
    end
    # The same for an action that gives no value.
    function describe_action(action::Function)::String
        try
            action()
            return "done"
        catch exception
            return string("throws ", sprint(showerror, exception))
        end
    end
    # The three variables of the comparison in the order of their names, and whether the count and a dictionary of the environment agree with a loop over it. A `withenv` gives the old values back in
    # the order of a dictionary, and stock Julia has another one, so the order of the loop can differ (decision 52).
    function list_own_variables()::Vector{String}
        found = String[]
        dictionary = Dict{String,String}(ENV)
        count = 0
        for (name, value) in ENV
            count = count + 1
            if startswith(name, "GIULIA_") && ncodeunits(name) == 8
                push!(found, string(name, "=", value, dictionary[name] == value))
            end
        end
        push!(found, string(count == length(ENV)))
        return sort(found)
    end
    function read_if_there(path::String)::String
        if isfile(path)
            return repr(read(path, String))
        end
        return "no file"
    end
    # How a program or a chain ended, after a wait for it.
    function describe_end(process::Union{Process,ProcessChain})::String
        wait(process)
        signal = "a chain"
        if process isa Process
            signal = string(process_signaled(process), " ", process.exitcode, " ", process.termsignal)
        end
        return string(process_running(process), " ", process_exited(process), " ", success(process), " ", signal, " ", process)
    end
    function make_bytes(count::Int, first::Int)::Vector{UInt8}
        bytes = UInt8[]
        for index in 1:count
            push!(bytes, UInt8((index * 7 + first) % 251))
        end
        return bytes
    end
    function write_last(stream, text::String)
        write(stream, text)
        return close(stream)
    end
    # A method for each type: in an instance, a function without the type of its argument can not make the lines of a connection, because no text names their type.
    function collect_lines(stream::Process)::Vector{String}
        found = String[]
        for line in eachline(stream)
            push!(found, line)
        end
        return found
    end
    function collect_lines(stream::ProcessChain)::Vector{String}
        found = String[]
        for line in eachline(stream)
            push!(found, line)
        end
        return found
    end
    function collect_lines(stream::TCPSocket)::Vector{String}
        found = String[]
        for line in eachline(stream)
            push!(found, line)
        end
        return found
    end
    function collect_lines(stream::PipeEndpoint)::Vector{String}
        found = String[]
        for line in eachline(stream)
            push!(found, line)
        end
        return found
    end
    # Write bytes in parts of one size, and then end the writes.
    function send_bytes(stream, bytes::Vector{UInt8}, size::Int, finish::Function)::Int
        place = 1
        count = 0
        while place <= length(bytes)
            count = count + write(stream, bytes[place:min(length(bytes), place + size - 1)])
            place = place + size
        end
        finish()
        return count
    end
    # Read all bytes with reads of one kind, and give their count and a number that they make.
    function take_bytes(stream, kind::Int, size::Int)::String
        count = 0
        number = 0
        while !eof(stream)
            part = UInt8[]
            if kind == 1
                part = read(stream, size)
            elseif kind == 2
                part = readavailable(stream)
            elseif kind == 3
                part = read(stream)
            else
                push!(part, read(stream, UInt8))
            end
            count = count + length(part)
            for byte in part
                number = (number * 31 + Int(byte)) % 1000003
            end
        end
        return string(count, " ", number)
    end
    """

# What the text needs in stock Julia, where some names are in a module.
const COMMAND_JULIA_NAMES = """
    using Sockets
    const IOError = Base.IOError
    const process_signaled = Base.process_signaled
    const Process = Base.Process
    const ProcessChain = Base.ProcessChain
    const PipeEndpoint = Base.PipeEndpoint
    """
Core.eval(Main, :(using Sockets))

const WORD_PIECES = ["a", "B", "7", " ", "  ", "'", "\"", "\\", "\$", "`", "é", "😀", "\n", "\t", "*", "~", "{", ";", "|", "&", "-n", "=", "#", "%s", "\$HOME", "x y"]
const LINE_PIECES = ["a", "bc", " ", "é", "\n", "\n", "\r\n", "x\n", "😀", "0"]

make_text(random, pieces, counts) = join(rand(random, pieces, rand(random, counts)))

"The functions of a round. Each one gets the path of an empty folder and gives lines."
function write_function(number, lines)
    return "function case_$number(folder::String)::String\n    lines = String[]\n$(join(("    $line\n" for line in lines)))    return join(lines, \"\\x01\")\nend\n"
end

# A call of these functions gives no value.
const ACTIONS_WITHOUT_VALUE = r"^(print|println|kill)\("
add_line(action) = "push!(lines, $(contains(action, ACTIONS_WITHOUT_VALUE) ? "describe_action" : "describe_result")(() -> $action))"

# --------------------------------------------------------------------------------------------------------------------------------- the words of a command

# The words of a literal have no new line, so only a value can give one.
const LITERAL_PIECES = filter(!=("\n"), WORD_PIECES)

"A text between quotes. Giulia refuses a `\\` right before the sign that ends a command, because Julia reads the two in another way."
make_quoted_text(random, pieces) = replace(make_text(random, pieces, 0:4), r"\\+`" => "`")

"A part of a word as it stands between the signs of a command. The names stand for a text, a list of texts, and a number."
function write_word_part(random)
    kind = rand(random, 1:9)
    kind <= 2 && return make_text(random, ["a", "b", "-", ".", "/", "=", ":", "é", "7", "\\\$", "\\\"", "\\ "], 1:4)
    kind == 3 && return "'" * replace(make_quoted_text(random, filter(!=("'"), LITERAL_PIECES)), "`" => "\\`") * "'"
    kind == 4 && return "\"" * replace(make_quoted_text(random, LITERAL_PIECES), "\\" => "\\\\", "\"" => "\\\"", "\$" => "\\\$", "`" => "\\`") * rand(random, ["", "\$name", "\$(name)z"]) * "\""
    kind == 5 && return "\$name"
    kind == 6 && return "\$(name)"
    kind == 7 && return "\$list"
    kind == 8 && return "\$(number + 1)"
    return "\$(list)"
end

function write_word_case(random)
    lines = ["name = $(repr(make_text(random, WORD_PIECES, 0:3)))", "list = String[$(join((repr(make_text(random, WORD_PIECES, 0:3)) for _ in 1:rand(random, 0:3)), ", "))]", "number = $(rand(random, -5:100))"]
    for index in 1:rand(random, 2:4)
        words = [join(write_word_part(random) for _ in 1:rand(random, [1, 1, 2, 3])) for _ in 1:rand(random, 0:4)]
        # A name that stands before a letter would become a longer name.
        command = replace("printf '[%s]' " * join(words, " "), r"\$(name|list)(?=[\w])" => s"$(\1)")
        push!(lines, "command$index = `$command`", add_line("command$index"), add_line("command$index.exec"), add_line("read(command$index, String)"))
        rand(random, Bool) && push!(lines, add_line("read(`\$command$index x \$command$(rand(random, 1:index))`, String)"))
    end
    return lines
end

# ------------------------------------------------------------------------------------------------------------------------------------ the chains

"""
A program of a chain. A source reads nothing, and a filter reads all. After a program that writes without an end, the next one ends early, so that the first one always gets the signal of a closed pipe.
Each program that writes an error text has a file of its own for it, because the order of two writers of one file is not fixed.
"""
function write_chain(random, folder_files)
    number = rand(random, 0:5)
    code = rand(random, [0, 0, 1, 3, 255])
    count = rand(random, 1:3)
    is_endless = rand(random) < 0.2
    sources = ["`printf 'b\\na\\nc\\n'`", "`seq 1 $(rand(random, 1:30))`", "`true`", "`false`", "`sh -c 'echo out; exit $code'`", "`sh -c 'echo out; echo err >&2; exit $code'`", "`sh -c 'echo x; kill -$(rand(random, [1, 2, 9, 15])) \$\$'`",
               "`cat`", "`cat \$source`", "`no-such-program-here $number`", "`pwd`"]
    filters = ["`cat`", "`sort -r`", "`tr a-z A-Z`", "`wc -c`", "`sh -c 'cat; exit $code'`", "`sh -c 'cat >/dev/null; echo done'`", "`sh -c 'cat; echo err >&2'`", "`sed s/1/x/`", "`sh -c 'cat; kill -$(rand(random, [1, 6, 15])) \$\$'`"]
    commands = is_endless ? Any["`yes $number`", rand(random, ["`head -n $number`", "`head -c $(rand(random, 1:200000))`", "`true`", "`sh -c 'exit $code'`"])] : Any[rand(random, sources)]
    append!(commands, rand(random, filters, rand(random, 0:count)))
    for index in eachindex(commands)
        text = commands[index]
        # An instance and stock Julia run in different folders, so `pwd` always gets one.
        (text == "`pwd`" || rand(random) < 0.2 && !contains(text, "no-such")) && (text = "Cmd($text; dir = folder)")
        rand(random) < 0.35 && (text = "ignorestatus($text)")
        if contains(text, "err >&2") || contains(text, "yes")
            push!(folder_files, "err$(length(folder_files))")
            text = "pipeline($text; stderr = $(rand(random, ["devnull", "joinpath(folder, \"$(last(folder_files))\")"])))"
        end
        commands[index] = text
    end
    # A `cat` at the start needs an input.
    needs_input = contains(first(commands), "`cat`")
    needs_input && (commands[1] = "pipeline($(first(commands)); stdin = $(rand(random, ["source", "devnull", "IOBuffer($(repr(make_text(random, LINE_PIECES, 0:8))))"])))")
    # The library connects at most three programs in one call.
    while length(commands) > 1
        count = min(length(commands), rand(random, 2:3))
        start = rand(random, 1:length(commands) - count + 1)
        splice!(commands, start:start + count - 1, ["pipeline($(join(commands[start:start + count - 1], ", ")))"])
    end
    return only(commands)
end

function write_chain_case(random)
    lines = ["source = joinpath(folder, \"source\")", "write(source, $(repr(make_text(random, LINE_PIECES, 0:8))))"]
    for index in 1:rand(random, 3:6)
        files = ["out$index"]
        chain = write_chain(random, files)
        rand(random) < 0.2 && (chain = "ignorestatus($chain)")
        out = "joinpath(folder, \"out$index\")"
        action = rand(random, ["read($chain, String)", "length(read($chain))", "readlines($chain)", "readchomp($chain)", "success(pipeline($chain; stdout = devnull))", "run(pipeline($chain; stdout = $out))",
                               "run(pipeline($chain, $out))", "run(pipeline($chain; stdout = $out, append = true))", "describe_end(run(pipeline($chain; stdout = $out); wait = false))",
                               "open(stream -> readline(stream), $chain)", "open(stream -> read(stream, String), $chain)", "a buffer"])
        if action == "a buffer"
            push!(lines, "buffer$index = IOBuffer()", add_line("run(pipeline($chain; stdout = buffer$index))"), add_line("String(take!(buffer$index))"))
            # When a program does not start, the task that writes to the buffer had no turn yet, and a request of an instance must end all its tasks.
            contains(chain, "no-such") && push!(lines, "sleep(0.01)")
        else
            push!(lines, add_line(action))
        end
        append!(lines, ("push!(lines, read_if_there(joinpath(folder, \"$file\")))" for file in files))
    end
    return lines
end

# ----------------------------------------------------------------------------------------------------------------- the conversations with a stream

"One way through a connection or a program: the names of both ends, the call that ends the writes, the bytes that no read took yet, and whether the writes ended."
mutable struct Way
    const writer::String
    const reader::String
    const finish::String
    bytes::Vector{UInt8}
    is_ended::Bool
end

"The bytes until the end of a text, or 0 when the text is not there."
function find_text_end(bytes, text)
    found = findfirst(codeunits(text), bytes)
    return found === nothing ? 0 : last(found)
end

"A read that can end now, because its bytes are there or no more come. The bytes that it takes go away."
function write_read!(random, way)
    (; reader, bytes, is_ended) = way
    choices = Tuple{String,Int}[]
    # The count of the bytes that a read needs, or 0 when they are not there.
    offer!(call, needed, is_there) = (is_there || is_ended) && push!(choices, (call, min(needed, length(bytes))))
    size = length(bytes)
    offer!("eof($reader)", 0, size > 0)
    offer!("peek($reader)", 0, size > 0)
    offer!("read($reader, UInt8)", 1, size > 0)
    count = rand(random, 0:12)
    offer!("read($reader, $count)", count, size >= count)
    offer!("read($reader, Int32)", 4, size >= 4)
    line_end = find_text_end(bytes, "\n")
    offer!("readline($reader)", line_end == 0 ? size : line_end, line_end > 0)
    offer!("readline($reader; keep = true)", line_end == 0 ? size : line_end, line_end > 0)
    for text in ("bc", "\r\n", "é")
        text_end = find_text_end(bytes, text)
        offer!("readuntil($reader, $(repr(text)))", text_end == 0 ? size : text_end, text_end > 0)
        offer!("readuntil($reader, $(repr(text)); keep = true)", text_end == 0 ? size : text_end, text_end > 0)
    end
    letter_end = find_text_end(bytes, "a")
    offer!("readuntil($reader, 'a')", letter_end == 0 ? size : letter_end, letter_end > 0)
    if is_ended
        append!(choices, [("read($reader, String)", size), ("read($reader)", size), ("readlines($reader)", size), ("collect_lines($reader)", size)])
    end
    isempty(choices) && return write_write!(random, way)
    call, taken = rand(random, choices)
    deleteat!(bytes, 1:taken)
    return call
end

"A write of a text, of a line, of bytes, or of several values."
function write_write!(random, way)
    texts = [make_text(random, LINE_PIECES, 0:4) for _ in 1:3]
    kind = rand(random, 1:5)
    values = kind <= 2 ? [texts[1]] : kind == 3 ? [texts[1], "\n"] : texts
    if kind == 2
        bytes = [codeunits(texts[1]); rand(random, UInt8[0, 255, 65, 195], rand(random, 0:3))]
        append!(way.bytes, bytes)
        return "write($(way.writer), UInt8[$(join(map(Int, bytes), ", "))])"
    end
    append!(way.bytes, codeunits(join(values)))
    kind == 1 && return "write($(way.writer), $(repr(texts[1])))"
    kind == 3 && return "println($(way.writer), $(repr(texts[1])))"
    kind == 4 && return "print($(way.writer), $(join(repr.(texts), ", ")))"
    return "write($(way.writer), $(join(repr.(texts), ", ")))"
end

"Lines that write and read in a random order, end the writes of each way, and read the rest."
function write_talk!(random, lines, ways)
    for _ in 1:rand(random, 5:25)
        way = rand(random, ways)
        if way.is_ended || rand(random) < 0.5
            push!(lines, add_line(write_read!(random, way)))
        elseif rand(random) < 0.08
            way.is_ended = true
            push!(lines, add_line(way.finish))
        else
            push!(lines, add_line(write_write!(random, way)))
        end
    end
    for way in shuffle(random, ways)
        way.is_ended || push!(lines, add_line(way.finish))
        way.is_ended = true
        rand(random, Bool) && push!(lines, add_line(write_read!(random, way)))
        push!(lines, add_line("read($(way.reader), String)"), add_line("eof($(way.reader))"), add_line("read($(way.reader), UInt8)"))
    end
    return lines
end

"Calls with a stream that is closed."
write_calls_after_close(random, name) =
    [add_line(call) for call in rand(random, ["read($name, UInt8)", "read($name, String)", "readline($name)", "eof($name)", "isopen($name)", "isreadable($name)", "iswritable($name)", "write($name, \"a\")",
                                              "println($name, \"a\")", "close($name)", "peek($name)", "bytesavailable($name)", "flush($name)", "readavailable($name)"], rand(random, 1:6))]

function write_program_talk(random)
    program = rand(random, ["`cat`", "`cat`", "`cat -u`", "pipeline(`cat`, `cat`)", "pipeline(`cat`; stderr = devnull)"])
    lines = ["process = open($program, \"r+\")"]
    write_talk!(random, lines, [Way("process", "process", "close(process.in)", UInt8[], false)])
    push!(lines, "push!(lines, describe_end(process))")
    append!(lines, write_calls_after_close(random, "process"))
    push!(lines, "close(process)")
    return append!(lines, write_calls_after_close(random, "process"))
end

"Lines that make a server and both ends of a connection, through a port or through a path."
write_connection(random; is_port = rand(random, Bool)) =
    is_port ? ["server = listen(IPv4(\"127.0.0.1\"), 0)", "client = connect(getsockname(server)[2])", "other = accept(server)"] :
                         ["server = listen(joinpath(folder, \"connection\"))", "client = connect(joinpath(folder, \"connection\"))", "other = accept(server)"]

function write_connection_talk(random)
    lines = write_connection(random)
    write_talk!(random, lines, [Way("client", "other", "closewrite(client)", UInt8[], false), Way("other", "client", "closewrite(other)", UInt8[], false)])
    for name in ("client", "other")
        append!(lines, [add_line("isopen($name)"), add_line("isreadable($name)"), add_line("iswritable($name)"), add_line("close($name)")])
        append!(lines, write_calls_after_close(random, name))
    end
    return push!(lines, "close(server)")
end

# ------------------------------------------------------------------------------------------------------------- many bytes, signals, waits, the environment

"The lines that send random many bytes from one name to another one in tasks, and the lines that wait for them."
function write_transfer(random, number, writer, reader, finish)
    kind = rand(random, 1:4)
    count = rand(random, kind == 4 ? (0:20000) : [0:10, 60000:70000, 0:600000])
    count isa Int || (count = rand(random, count))
    size = rand(random, [1000, 4096, 65536, 65537, 1000000])
    return ["writing$number = @async describe_result(() -> send_bytes($writer, make_bytes($count, $number), $size, () -> $finish))",
            "reading$number = @async describe_result(() -> take_bytes($reader, $kind, $(rand(random, [100, 5000, 65536, 700000]))))"],
           ["push!(lines, fetch(writing$number))", "push!(lines, fetch(reading$number))"]
end

function write_transfer_case(random)
    starts, ends = write_transfer(random, 1, "process", "process", "close(process.in)")
    lines = ["process = open($(rand(random, ["`cat`", "pipeline(`cat`, `cat`)", "pipeline(`cat`, `cat`, `cat`)"])), \"r+\")"; starts; ends; "push!(lines, describe_end(process))"]
    # A connection through a path closes at the end of the bytes that it reads, so only a port can take many bytes in both directions.
    append!(lines, write_connection(random; is_port = true))
    (first_starts, first_ends) = write_transfer(random, 2, "client", "other", "closewrite(client)")
    (second_starts, second_ends) = write_transfer(random, 3, "other", "client", "closewrite(other)")
    return append!(lines, shuffle(random, [first_starts; second_starts]), first_ends, second_ends, ["close(client)", "close(other)", "close(server)"])
end

function write_signal_case(random)
    lines = String[]
    for index in 1:rand(random, 1:3)
        signals = [1, 2, 9, 10, 12, 15]
        trapped, sent = rand(random, setdiff(signals, 9)), rand(random, signals)
        code = rand(random, [0, 5, 200])
        script = "trap \"echo got; exit $code\" $trapped; echo ready; while :; do sleep 0.01; done"
        push!(lines, "process$index = open(ignorestatus(`sh -c '$script'`), \"r\")", add_line("readline(process$index)"), add_line("process_running(process$index)"), add_line("kill(process$index, $sent)"),
              add_line("read(process$index, String)"), "push!(lines, describe_end(process$index))", add_line("process$index.exitcode"), add_line("process$index.termsignal"), add_line("kill(process$index)"))
        ending = rand(random, ["kill(sleeping$index)", "kill(sleeping$index, 9)", "Timer(timer -> kill(sleeping$index, $sent), 0.02) isa Timer"])
        # No program of the chain ends with its input: a signal goes to one program after the other, so such a program can end before its own signal comes.
        sleeping = rand(random, ["`sleep 50`", "pipeline(`sleep 50`, `sleep 60`)", "pipeline(`sleep 50`; stdout = devnull)"])
        push!(lines, "sleeping$index = run($sleeping; wait = false)", add_line("process_running(sleeping$index)"), add_line(ending), "push!(lines, describe_end(sleeping$index))", add_line("success(sleeping$index)"))
    end
    return lines
end

"Tasks that wait, and the call that ends their wait."
function write_wait_case(random)
    lines = write_connection(random)
    read_calls(name) = ["read($name, String)", "read($name, UInt8)", "read($name, 10)", "readline($name)", "eof($name)", "readuntil($name, \"x\")", "readavailable($name)", "take_bytes($name, 2, 10)"]
    push!(lines, "waiting = @async describe_result(() -> $(rand(random, read_calls("client"))))", "accepting = @async describe_result(() -> accept(server))", "sleep(0.02)")
    push!(lines, add_line("istaskdone(waiting)"), add_line(rand(random, ["close(client)", "close(other)", "closewrite(other)", "write_last(other, \"x\")"])))
    push!(lines, "push!(lines, fetch(waiting))", add_line("istaskdone(accepting)"), add_line("close(server)"), "push!(lines, fetch(accepting))", "close(client)", "close(other)")
    push!(lines, "process = open(`sleep 50`, \"r\")", "waiting = @async describe_result(() -> $(rand(random, read_calls("process"))))", "sleep(0.02)", add_line("istaskdone(waiting)"))
    push!(lines, add_line(rand(random, ["kill(process)", "close(process)", "close(process.out)"])), "push!(lines, fetch(waiting))", "kill(process)", "push!(lines, describe_end(process))")
    return lines
end

function write_environment_case(random)
    lines = String[]
    show_values = "`/bin/sh -c 'printf \"%s|\" \"\$GIULIA_A\" \"\$GIULIA_B\" \"\${GIULIA_C-none}\"'`"
    make_pair() = "\"GIULIA_$(rand(random, "ABC"))\" => $(rand(random) < 0.25 ? "nothing" : repr(make_text(random, WORD_PIECES, 0:3)))"
    make_pairs(counts) = join((make_pair() for _ in 1:rand(random, counts)), ", ")
    make_command() = rand(random, [show_values, "addenv($show_values, $(make_pairs(1:3)))", "setenv($show_values, $(make_pairs(1:3)))", "setenv($show_values, [\"GIULIA_A=1\", \"GIULIA_B=\"])",
                                   "addenv(setenv($show_values, [\"GIULIA_C=x\"]), $(make_pairs(1:2)))", "Cmd($show_values; env = [\"GIULIA_B=y z\"])", "addenv($show_values, [\"GIULIA_A=5\"]; inherit = false)"])
    for _ in 1:rand(random, 3:8)
        call = "read($(make_command()), String)"
        rand(random) < 0.5 && (call = "withenv(() -> $call, $(make_pairs(1:3)))")
        rand(random) < 0.2 && (call = "withenv(() -> $call, $(make_pairs(1:2)))")
        push!(lines, add_line(call))
        name = "\"GIULIA_$(rand(random, "ABC"))\""
        push!(lines, rand(random, ["delete!(ENV, $name)", "ENV[$name] = $(repr(make_text(random, WORD_PIECES, 0:3)))"]), add_line(rand(random, ["list_own_variables()", "withenv(list_own_variables, $(make_pairs(1:3)))"])))
    end
    # The process of stock Julia stays for the next functions.
    append!(lines, ("delete!(ENV, \"GIULIA_$letter\")" for letter in "ABC"))
    return lines
end

# ---------------------------------------------------------------------------------------------------------------------------------------- the comparison

const COMMAND_CASES = [write_word_case => 3, write_chain_case => 5, write_program_talk => 2, write_connection_talk => 3, write_transfer_case => 1, write_signal_case => 1, write_wait_case => 2, write_environment_case => 1]

"Random functions, as many of each kind as `COMMAND_CASES` says for one part."
write_command_functions(random, part_count) = [write_function(number, write_case(random)) for (number, write_case) in enumerate(reduce(vcat, (fill(kind, count * part_count) for (kind, count) in COMMAND_CASES)))]

"The lines that a function gives in a new empty folder, or why its run ended."
function run_command_case(action)
    folder = "/tmp/giulia-command-case-$(getpid())"
    rm(folder; recursive = true, force = true)
    mkdir(folder)
    try
        return split(action(folder), '\x01')
    catch exception
        return ["the call threw " * sprint(showerror, exception)]
    finally
        rm(folder; recursive = true, force = true)
    end
end

"Run random functions in an executable or in an instance and in stock Julia, and print each function with an action whose line differs."
function compare_random_commands(random, part_count)
    functions = write_command_functions(random, part_count)
    text = COMMAND_FUNCTIONS * join(functions, "\n")
    is_direct = rand(random, Bool)
    program, julia_module = compile_program(COMMAND_LIBRARY * "\n" * text; is_direct), define_in_julia(COMMAND_JULIA_NAMES * text)
    different = 0
    for (number, source) in enumerate(functions)
        name = "case_$number"
        found = run_command_case(folder -> only(run_calls(program, [name => folder]; time_limit = 20.0)).text)
        expected = run_command_case(folder -> Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(folder)))
        found == expected && continue
        different += 1
        actions = [line for line in split(source, "\n    ") if startswith(line, "push!(lines, ")]
        println("The function $name $(is_direct ? "in an executable" : "in an instance") gives $(length(found)) lines, and that of stock Julia $(length(expected)).")
        if length(found) == length(expected)
            for index in findall(found .!= expected)
                println("  action $index: $(actions[index])\n    Giulia: $(repr(found[index]))\n    Julia:  $(repr(expected[index]))")
            end
        else
            println("    Giulia: $(repr(last(found)))\n    Julia:  $(repr(last(expected)))")
        end
        println(source)
    end
    return (; functions = length(functions), different)
end
