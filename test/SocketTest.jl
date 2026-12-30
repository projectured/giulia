# The connections of the library, compared with stock Julia: the addresses, the servers at a port and at a path, the reads and the writes of both ends, the end of a connection,
# and the exceptions. All of them stay inside the computer.

load_helpers("FileComparison", "InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

# Each group has its name, because the first comment of a text for a server belongs to a group.
const SOCKET_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "task.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "function.gl", "substring.gl", "some.gl", "range.gl", "search.gl", "eachsplit.gl", "trim.gl",
                       "standard.gl", "environment.gl",
                       "write.gl", "pair.gl", "dictionary.gl", "reference.gl", "order.gl", "list.gl", "type.gl", "pipe.gl", "address.gl", "socket.gl")
const SOCKET_LIBRARY = join(("# group library/$name\n" * read_library_file(name) for name in SOCKET_GROUPS), "\n")

const ADDRESS_CASES = """
    # The result of an action, or its exception as Julia shows it.
    function describe_result(action::Function)::String
        try
            return repr(action())
        catch exception
            if exception isa IOError
                return string(sprint(showerror, exception), " ", exception.code)
            end
            return sprint(showerror, exception)
        end
    end

    function read_address_of_four(text::String)::String
        return describe_result(() -> IPv4(text))
    end
    function read_address_of_six(text::String)::String
        return describe_result(() -> IPv6(text))
    end
    # The text has eight numbers of 16 bits.
    function make_addresses(text::String)::String
        parts = Int[]
        for part in split(text, ' ')
            push!(parts, parse(Int, String(part)))
        end
        six = IPv6(parts[1], parts[2], parts[3], parts[4], parts[5], parts[6], parts[7], parts[8])
        four = IPv4(parts[1] & 255, parts[2] & 255, parts[3] & 255, parts[4] & 255)
        other = IPv4(parts[5] & 255, parts[2] & 255, parts[7] & 255, parts[8] & 255)
        return join([string(six), string(four), string(IPv6(string(six)) == six), string(IPv4(string(four)) == four), string(four < other), string(isless(other, four)),
                     string(six < IPv6(0, 0, 0, 0, 0, 0, 0, 1)), string(IPv4(four.host)), string(four.host), repr(InetAddr(four, parts[6])), repr(InetAddr(six, parts[6]))], " ")
    end
    function describe_wrong_numbers(text::String)::String
        return join([describe_result(() -> IPv4(256, 0, 0, 0)), describe_result(() -> IPv4(0, 0, 0, -1)), describe_result(() -> IPv4(-1)), describe_result(() -> IPv4(4294967296)),
                     describe_result(() -> IPv4(4294967295)), describe_result(() -> IPv6(1)), describe_result(() -> InetAddr(text, 80)), string(localhost)], "\\n")
    end
    """

const SOCKET_CASES = ADDRESS_CASES * """
    # The text of a stream or a server without the number of its open file. Stock Julia also says whether it reads ahead now: `active` or `paused`.
    function show_stream(stream)::String
        parts = split(repr(stream), "RawFD("; limit = 2)
        rest = split(parts[2], ")"; limit = 2)
        if rest[1] == "-1"
            return string(parts[1], "no file", rest[2])
        end
        return string(parts[1], "a file", replace(rest[2], " active," => " open,", " paused," => " open,"))
    end
    function show_state(stream)::String
        return string(isopen(stream), " ", isreadable(stream), " ", iswritable(stream), " ", show_stream(stream))
    end
    # Both ends of a new connection.
    function make_connection(server::TCPServer)::Tuple{TCPSocket,TCPSocket}
        client = connect(getsockname(server)[2])
        return (client, accept(server))
    end
    # Wait until the bytes of the other end are there, so that the print of the stream shows them.
    function wait_for_bytes(stream, byte::UInt8)::Bool
        return peek(stream) == byte
    end

    function use_connection(text::String)::String
        server = listen(IPv4("127.0.0.1"), 0)
        lines = [show_stream(server), string(isopen(server)), describe_result(() -> getsockname(server)[1])]
        client, other = make_connection(server)
        append!(lines, [show_state(client), show_state(other)])
        push!(lines, string(getsockname(client) == getpeername(other), " ", getpeername(client) == getsockname(other), " ", typeof(getsockname(client)[2])))
        push!(lines, string(write(client, text, "\\ncd"), " ", readline(other), " ", wait_for_bytes(other, UInt8('c')), " ", show_state(other)))
        append!(lines, [describe_result(() -> flush(client)), describe_result(() -> closewrite(client)), show_state(client), describe_result(() -> write(client, "x")), describe_result(() -> closewrite(client))])
        append!(lines, [describe_result(() -> read(other, String)), show_state(other), string(eof(other), " ", eof(other)), describe_result(() -> read(other, UInt8))])
        append!(lines, [describe_result(() -> write(other, "back")), describe_result(() -> close(other)), show_state(other)])
        append!(lines, [describe_result(() -> readavailable(client)), describe_result(() -> eof(client)), show_state(client), describe_result(() -> readavailable(client))])
        for stream in (client, other)
            append!(lines, [describe_result(() -> read(stream, UInt8)), describe_result(() -> readline(stream)), describe_result(() -> read(stream)), describe_result(() -> eof(stream))])
            append!(lines, [describe_result(() -> write(stream, "x")), describe_result(() -> getsockname(stream)), describe_result(() -> getpeername(stream))])
            append!(lines, [describe_result(() -> closewrite(stream)), describe_result(() -> close(stream)), show_state(stream)])
        end
        client, other = make_connection(server)
        # The end that read everything still writes, and then the connection ends.
        closewrite(client)
        append!(lines, [describe_result(() -> read(other)), show_state(other), describe_result(() -> write(other, "last")), describe_result(() -> closewrite(other)), show_state(other)])
        append!(lines, [describe_result(() -> read(client, String)), show_state(client)])
        # A loop over the lines ends at the end of the connection, and the connection stays open.
        client, other = make_connection(server)
        write(client, text, "\\n\\nlast")
        closewrite(client)
        for line in eachline(other)
            push!(lines, repr(line))
        end
        append!(lines, [show_state(other), string(eof(other))])
        write(other, "a\\nb\\n")
        close(other)
        for line in eachline(client; keep = true)
            push!(lines, repr(line))
        end
        push!(lines, show_state(client))
        close(server)
        return join(lines, "\\n")
    end

    # A task that waits, and what it gives after the other end or `close` ended the wait.
    function end_waits(text::String)::String
        server = listen(IPv4("127.0.0.1"), 0)
        lines = String[]
        for index in 1:4
            client, other = make_connection(server)
            write(other, text)
            actions = [() -> read(client, String), () -> read(client, 100), () -> readuntil(client, "no such text"), () -> (read(client, ncodeunits(text)), read(client, UInt8))]
            waiting = @async describe_result(actions[index])
            sleep(0.05)
            append!(lines, [string(istaskdone(waiting)), describe_result(() -> close(client)), fetch(waiting), show_stream(client)])
            close(other)
        end
        for index in 1:2
            client, other = make_connection(server)
            waiting = @async describe_result(() -> read(client, String))
            sleep(0.05)
            timer = Timer(timer -> close(client), 0.05)
            append!(lines, [fetch(waiting), show_stream(client)])
            wait(close_later(other))
        end
        waiting = @async describe_result(() -> accept(server))
        sleep(0.05)
        append!(lines, [string(istaskdone(waiting)), describe_result(() -> close(server)), fetch(waiting), show_stream(server), string(isopen(server))])
        append!(lines, [describe_result(() -> accept(server)), describe_result(() -> getsockname(server)), describe_result(() -> close(server))])
        return join(lines, "\\n")
    end
    function close_later(stream)::Task
        return @async close(stream)
    end

    # The bytes of a read stay as they are while the next reads of this connection run, and those of another connection in another task.
    function keep_reads(text::String)::String
        server = listen(IPv4("127.0.0.1"), 0)
        client, other = make_connection(server)
        second, far = make_connection(server)
        parts = Vector{UInt8}[]
        others = Vector{UInt8}[]
        reading = @async begin
            for index in 1:20
                push!(others, readavailable(second))
                write(second, "x")
            end
        end
        for index in 1:20
            write(other, string("a", 21 - index, text))
            write(far, string("b", index, text, index))
            push!(parts, readavailable(client))
            read(far, UInt8)
        end
        wait(reading)
        lines = String[]
        for index in 1:20
            append!(lines, [repr(String(parts[index])), repr(String(others[index]))])
        end
        foreach(close, [client, other, second, far])
        close(server)
        return join(lines, "\\n")
    end

    # The writes that the system has no room for wait, and `close` and `closewrite` wait for them.
    function end_writes(text::String)::String
        server = listen(IPv4("127.0.0.1"), 0)
        lines = String[]
        many = fill(UInt8(97), 20000000)
        for index in 1:2
            client, other = make_connection(server)
            writing = @async describe_result(() -> write(client, many))
            sleep(0.05)
            ending = @async describe_result(() -> end_stream(client, index))
            sleep(0.05)
            append!(lines, [string(istaskdone(writing), " ", istaskdone(ending)), show_state(client), describe_result(() -> write(client, "x"))])
            append!(lines, [string(length(read(other))), fetch(writing), fetch(ending), show_state(client)])
            close(other)
            close(client)
        end
        # The other end goes away.
        client, other = make_connection(server)
        writing = @async describe_result(() -> write(client, many))
        sleep(0.05)
        close(other)
        push!(lines, fetch(writing))
        # It goes away and did not read what came.
        client, other = make_connection(server)
        write(client, "unread")
        push!(lines, string(wait_for_bytes(other, UInt8('u'))))
        write(client, "more")
        sleep(0.05)
        close(other)
        sleep(0.05)
        append!(lines, [describe_result(() -> read(client, String)), describe_result(() -> read(client, UInt8)), describe_result(() -> eof(client)), show_state(client), describe_result(() -> write(client, "x"))])
        close(server)
        return join(lines, "\\n")
    end
    function end_stream(stream, index::Int)
        if index == 1
            return close(stream)
        end
        return closewrite(stream)
    end

    function use_servers(text::String)::String
        server = listen(0)
        port = getsockname(server)[2]
        lines = [describe_result(() -> listen(port)), describe_result(() -> listen(IPv4("127.0.0.1"), port; backlog = 1))]
        next, second = listenany(port)
        push!(lines, string(next > port, " ", typeof(next), " ", getsockname(second)[2] == next))
        close(second)
        next, second = listenany(IPv4("127.0.0.1"), 0)
        push!(lines, string(next > 0, " ", getsockname(second)[2] == next))
        close(second)
        third = listen(InetAddr(IPv4("127.0.0.1"), 0))
        append!(lines, [show_stream(third), describe_result(() -> nagle(third, false)), describe_result(() -> quickack(third, true))])
        close(third)
        # The connections before the first `accept` wait in the server.
        clients = TCPSocket[]
        for index in 1:20
            push!(clients, connect(port))
            write(clients[index], string("text ", index, "\\n"))
        end
        for index in 1:20
            other = accept(server)
            push!(lines, readline(other))
            close(other)
        end
        foreach(close, clients)
        answers = accept(server) do stream
            write(stream, uppercase(readline(stream)), "\\n")
            close(stream)
        end
        for index in 1:3
            client = connect(port)
            println(client, text, index)
            push!(lines, read(client, String))
        end
        close(server)
        append!(lines, [describe_result(() -> wait(answers)), string(istaskfailed(answers))])
        append!(lines, [describe_result(() -> connect(port)), describe_result(() -> connect("localhost", port)), describe_result(() -> connect(IPv4("127.0.0.1"), port))])
        # A port of a server can serve again at once.
        again = listen(port)
        push!(lines, string(getsockname(again)[2] == port))
        close(again)
        append!(lines, [describe_result(() -> connect(70000)), describe_result(() -> connect(-1)), describe_result(() -> listen(IPv4("1.2.3.4"), 0)), describe_result(() -> listen(70000))])
        return join(lines, "\\n")
    end

    function use_newer_addresses(text::String)::String
        server = listen(IPv6("::1"), 0)
        host, port = getsockname(server)
        client = connect(IPv6("::1"), port)
        other = accept(server)
        lines = [string(host), string(getpeername(client) == (host, port)), string(getsockname(client) == getpeername(other)), string(write(client, text)), string(close(client)), read(other, String)]
        close(other)
        close(server)
        return join(lines, "\\n")
    end

    function use_paths(folder::String)::String
        path = joinpath(folder, "socket")
        lines = [describe_result(() -> connect(path))]
        server = listen(path)
        append!(lines, [show_stream(server), string(isopen(server), " ", ispath(path), " ", isfile(path)), describe_result(() -> listen(path))])
        client = connect(path)
        other = accept(server)
        append!(lines, [show_state(client), show_state(other), string(write(client, "ab\\ncd")), readline(other), describe_result(() -> closewrite(client)), show_state(client)])
        append!(lines, [describe_result(() -> read(other, String)), show_state(other), describe_result(() -> write(other, "x")), describe_result(() -> read(client, String)), show_state(client)])
        waiting = @async describe_result(() -> accept(server))
        sleep(0.05)
        append!(lines, [string(istaskdone(waiting)), describe_result(() -> close(server)), fetch(waiting), show_stream(server), string(ispath(path))])
        write(joinpath(folder, "file"), "x")
        for name in ("no folder/x", "file", "", repeat("x", 200))
            append!(lines, [describe_result(() -> show_stream(listen(joinpath(folder, name)))), describe_result(() -> connect(joinpath(folder, name)))])
        end
        zero = String(copy(UInt8[97, 0, 98]))
        append!(lines, [describe_result(() -> connect(zero)), describe_result(() -> listen(zero))])
        # The path without the folder, because each run has another one.
        return replace(join(lines, "\\n"), folder => "FOLDER")
    end

    function show_sorted(addresses::Vector{IPAddr})::Vector{String}
        texts = String[]
        for address in addresses
            push!(texts, string(address))
        end
        return sort(texts)
    end
    function find_addresses(text::String)::String
        zero = String(copy(UInt8[97, 0, 98]))
        lines = [describe_result(() -> getaddrinfo("127.0.0.1")), describe_result(() -> getaddrinfo("::1")), describe_result(() -> getaddrinfo("localhost", IPv4)), describe_result(() -> getaddrinfo("127.0.0.1", IPv6))]
        append!(lines, [describe_result(() -> show_sorted(getalladdrinfo("localhost"))), describe_result(() -> getaddrinfo("")), describe_result(() -> getaddrinfo(zero)), describe_result(() -> getaddrinfo("a b"))])
        append!(lines, [describe_result(() -> getaddrinfo(repeat("a", 300))), describe_result(() -> getalladdrinfo("a..b")), describe_result(() -> connect("a b", 80)), describe_result(() -> getaddrinfo("ip6-localhost"))])
        for host in (text, "a b", "1.2.3.4.5", "1.2.3")
            push!(lines, describe_result(() -> getalladdrinfo(host)))
        end
        return join(lines, "\\n")
    end
    """

# What the text of the cases needs in stock Julia, where most of the names are in the package `Sockets`. The print of a type has no `Sockets.` when `Main` knows its name.
const JULIA_NAMES = """
    using Sockets
    using Sockets: InetAddr, TCPServer, localhost, nagle, quickack
    const IOError = Base.IOError
    """

Core.eval(Main, :(using Sockets))

"The name of each function of a text that gets a text or a folder and gives a text."
list_case_names(text) = [found[1] for found in eachmatch(r"^function (\w+)\((?:text|folder)::String\)::String"m, text)]

@testset "an address has the print, the order and the exceptions of stock Julia" begin
    random = MersenneTwister(1)
    program = compile_program(join((SOCKET_LIBRARY, ADDRESS_CASES), "\n"))
    numbers = [join((rand(random) < 0.5 ? 0 : rand(random, Bool) ? rand(random, 0:300) : rand(random, 0:65535) for _ in 1:8), " ") for _ in 1:300]
    # Addresses and texts that are almost addresses.
    pieces = ["1", "0", "00", "255", "256", "010", "0x1f", "-1", " ", "+3", "é", "", "4294967295", "4294967296", "99999999999999999999"]
    fours = [join((rand(random) < 0.7 ? string(rand(random, 0:255)) : rand(random, pieces) for _ in 1:rand(random, [1, 2, 3, 4, 4, 4, 5])), ".") for _ in 1:300]
    parts = ["0", "0", "1", "ffff", "FfFf", "00a", "g", "", "", "1.2.3.4", " "]
    sixes = [join((rand(random) < 0.7 ? string(rand(random, 0:65535); base = 16) : rand(random, parts) for _ in 1:rand(random, [1, 2, 3, 5, 7, 8, 8, 8, 9])), ":") for _ in 1:600]
    append!(sixes, ["::", "::1", "1::", "1::2", ":::", "::1::", "1:2:3:4:5:6:7::", "::2:3:4:5:6:7:8", "1:2:3:4:5:6:7:8::", "::ffff:1.2.3.4", "1:2:3:4:5:6:1.2.3.4", ""])
    calls = [["make_addresses" => text for text in numbers]; ["read_address_of_four" => text for text in fours]; ["read_address_of_six" => text for text in sixes]; ["describe_wrong_numbers" => "x"]]
    @test find_differences(program, JULIA_NAMES * ADDRESS_CASES, calls) == []
    # Stock Julia takes the first one as `1:2345::`, and the second one is an `InexactError` with a type that this language does not have.
    @test [result.text for result in run_calls(program, ["read_address_of_six" => text for text in ("::12345", "::-1")])] ==
          ["ArgumentError: IPv6 field out of range (must be 0-65535)", "ArgumentError: invalid base 16 digit '-' in \"-1\""]
end

@testset "a connection gives the bytes, the states and the exceptions of stock Julia" begin
    program = compile_program(join((SOCKET_LIBRARY, SOCKET_CASES), "\n"))
    julia_module = define_in_julia(JULIA_NAMES * SOCKET_CASES)
    names = setdiff(list_case_names(SOCKET_CASES), list_case_names(ADDRESS_CASES))
    @test length(names) == 8
    @test list_different_cases(program, julia_module, names) == []
end

# The errors of the system that a connection can give, and each other one, have the names and the texts of the C library libuv, which Julia uses.
@testset "each error of the system has the name and the text of stock Julia" begin
    text = """
        function list_all_errors(text::String)::String
            lines = String[]
            for number in 1:133
                push!(lines, describe_error(number))
            end
            return join(lines, "\\n")
        end
        """
    program = compile_program(join((SOCKET_LIBRARY, text), "\n"))
    known = [string(Base.struverror(Int32(-number)), " (", Base.uverrorname(Int32(-number)), ")") for number in 1:133]
    @test setdiff(known, split(only(run_calls(program, ["list_all_errors" => ""])).text, "\n")) == []
end

# Two tasks send each other many bytes at the same time, through a port and then through a path. The output has the count of the bytes that came and a number from all of them.
const EXCHANGE_TEXT = """
    function send_many(stream, count::Int)
        part = UInt8[]
        for index in 1:100003
            push!(part, UInt8(index % 251))
        end
        rest = count
        while rest > length(part)
            write(stream, part)
            rest = rest - length(part)
        end
        write(stream, part[1:rest])
        return nothing
    end
    function exchange(stream, count::Int)::String
        writing = @async send_many(stream, count)
        total = 0
        number = 0
        while total < count
            part = readavailable(stream)
            for byte in part
                number = number * 31 + Int(byte)
            end
            total = total + length(part)
        end
        wait(writing)
        close(stream)
        return string(total, " ", number)
    end
    function exchange_through(server, make_client::Function, count::Int)
        first = @async exchange(make_client(), count)
        second = @async exchange(accept(server), count)
        println(fetch(first), ", ", fetch(second))
        close(server)
        return nothing
    end
    function exchange_all(arguments::Vector{String})::Int
        count = parse(Int, arguments[1])
        server = listen(0)
        port = getsockname(server)[2]
        exchange_through(server, () -> connect(port), count)
        exchange_through(listen(arguments[2]), () -> connect(arguments[2]), count)
        return 0
    end

    function ask(port, question::String)::String
        connection = connect(port)
        println(connection, question)
        answer = read(connection, String)
        close(connection)
        return answer
    end
    # Many connections at the same time. Each one waits in a task of its own.
    function answer_many(arguments::Vector{String})::Int
        count = parse(Int, arguments[1])
        port, server = listenany(9000)
        serving = @async while isopen(server)
            connection = accept(server)
            @async begin
                line = readline(connection)
                sleep(0.01)
                println(connection, uppercase(line))
                close(connection)
            end
        end
        questions = Task[]
        for index in 1:count
            push!(questions, @async ask(port, string("text ", index)))
        end
        right = 0
        for index in 1:count
            if fetch(questions[index]) == string("TEXT ", index, "\\n")
                right = right + 1
            end
        end
        println(right)
        before = length(readdir("/proc/self/fd"))
        close(server)
        println(before - length(readdir("/proc/self/fd")))
        return 0
    end
    """

const CONNECTION_TESTS = """
    function use_connection()::Bool
        server = listen(0)
        client = connect(getsockname(server)[2])
        write(client, "text")
        close(client)
        return read(accept(server), String) == "text"
    end
    function test_connection()
        declares(outside_effect)
        return use_connection()
    end
    function test_search()
        declares(outside_effect)
        return getaddrinfo("localhost", IPv4) == ip_of_this_computer()
    end
    function describe_search(name::String)::String
        try
            return string(getaddrinfo(name))
        catch exception
            return sprint(showerror, exception)
        end
    end
    function list_lines(stream)::Vector{String}
        lines = String[]
        for line in eachline(stream; keep = true)
            push!(lines, line)
        end
        return lines
    end
    function ip_of_this_computer()::IPv4
        return IPv4(127, 0, 0, 1)
    end
    """

@testset "a program that uses connections in a server and as an executable" begin
    mktempdir() do folder
        with_new_server(folder) do send
            answer = send("set", "main"; input = join((SOCKET_LIBRARY, "# group use.gl\n", EXCHANGE_TEXT, CONNECTION_TESTS), "\n"))
            @test first(answer) == 0
            first(answer) == 0 || return
            @test contains(answer[2], "\"passed\": 2, \"problems\": []")
            answer = send("set", "main"; input = "function test_without_statement()\n    close(listen(0))\n    return true\nend\n")
            @test contains(answer[2], "a test keeps `no_outside_effect` of `test` unless it declares `outside_effect`, and this call can have an effect outside of the program")
            run_code(name, code) = (answer = ask_json(send, "evaluate", name, code); (answer["outcome"], get(answer, "value", get(answer, "reason", ""))))
            # A server stays open between the requests of an instance.
            send("start", "main", "first")
            @test run_code("first", "server = listen(0); port = getsockname(server)[2]; use_connection()") == ("passed", "true")
            @test run_code("first", "client = connect(port); other = accept(server); write(client, \"a\\nb\"); readline(other)") == ("passed", "\"a\"")
            # The backup of the instance also holds the connections of the requests before, until the request ends.
            @test run_code("first", "close(client); 0") == ("passed", "0")
            @test run_code("first", "rest = read(other, String); close(server); rest") == ("passed", "\"b\"")
            # `list_lines` does not know the type of its stream. An instance makes no type that no text names, and the library names the type of the lines of each stream.
            lines = ("passed", "[\"a\\n\", \"b\"]")
            @test run_code("first", "server = listen(0); client = connect(getsockname(server)[2]); other = accept(server); write(client, \"a\\nb\"); close(client); close(server); list_lines(other)") == lines
            @test run_code("first", "pipe = link_pipe!(Pipe()); write(pipe, \"a\\nb\"); close(pipe.in); list_lines(pipe.out)") == lines
            @test run_code("first", "pipe = link_pipe!(Pipe()); write(pipe, \"a\\nb\"); close(pipe.in); list_lines(pipe)") == lines
            # The thread of a search ends some time after it, and a copy of the process does not have it.
            no_address = ("passed", repr("DNSError: a b, unknown node or service (EAI_NONAME)"))
            @test run_code("first", "describe_search(\"a b\")") == no_address
            send("copy-instance", "first", "second")
            @test run_code("second", "describe_search(\"a b\")") == no_address
            foreach(name -> send("stop", name), ("first", "second"))
            script = joinpath(folder, "driver.jl")
            write(script, JULIA_NAMES, EXCHANGE_TEXT, "\nexit(getglobal(Main, Symbol(ARGS[1]))(ARGS[2:end]))\n")
            for (name, arguments) in ("exchange_all" => ["1000000"], "answer_many" => ["200"])
                @test first(send("build", "main", "$name(Vector{String})", joinpath(folder, name))) == 0
                results = map((`$(joinpath(folder, name))`, `$(Base.julia_cmd()) --startup-file=no $script $name`)) do command
                    return read(`$command $arguments $(joinpath(folder, "connection"))`, String)
                end
                @test results[1] == results[2]
            end
        end
    end
end
