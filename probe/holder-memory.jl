# The memory of the holders for step 4 of plan/done/a-holder-keeps-the-program-of-a-branch.md: of a new holder, after 100 edits, after 1,000 reads, and of a
# second branch; and the time of the first request of a new holder. The program has 10,000 functions. The server must be built first.
#
#   julia --project probe/holder-memory.jl [<folder of the build>]
using Sockets

const PROJECT = dirname(@__DIR__)
const BUILD = isempty(ARGS) ? joinpath(PROJECT, "build") : ARGS[1]
include(joinpath(PROJECT, "test", "Example.jl"))
const COUNT = 10000 - 8
const PROGRAM = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n" for index in 1:COUNT)
make_edit(index) = "function work_9999(x::Int)\n    return x - $index\nend\n"

function start_server(folder)
    server = open(pipeline(`$(joinpath(BUILD, "giulia")) start $folder`; stderr))
    readline(server)
    return server
end

function stop_server(server)
    kill(server, Base.SIGKILL)
    wait(server)
end

"Send a request as an agent does, without the process of the command `giulia`."
function ask(folder, arguments...; input = "")
    text = join(argument * '\0' for argument in (arguments..., pwd())) * input
    connection = Sockets.connect(joinpath(folder, "socket"))
    write(connection, sizeof(text), -(length(arguments) + 1), text)
    return String(read(connection))
end

list_holders(server) = filter(parse.(Int, split(read("/proc/$(getpid(server))/task/$(getpid(server))/children", String)))) do process
    (try strip(read("/proc/$process/comm", String)) catch; "" end) == "holder"
end

"The MB of a process that no file has, and the MB that no other process has."
function read_memory(process)
    text = read("/proc/$process/smaps_rollup", String)
    get_size(name) = parse(Int, match(Regex("$name:\\s+(\\d+)"), text)[1])
    return string(get_size("Anonymous") ÷ 1024, " MB, alone ", (get_size("Private_Clean") + get_size("Private_Dirty")) ÷ 1024, " MB")
end

"Print the memory of each holder after a pause, in which a holder can search for free memory."
function print_memory(name, server)
    sleep(1.5)
    println(rpad(name, 44), join((read_memory(process) for process in sort(list_holders(server))), "; "))
end

folder = mktempdir()
server = start_server(folder)
ask(folder, "set", "main", "--from", "1"; input = PROGRAM)
print_memory("after the edit that made the program", server)
stop_server(server)
rm(joinpath(folder, "socket"); force = true)

server = start_server(folder)
time = @elapsed ask(folder, "show", "main", "wrap")
println(rpad("the first request of a new holder", 44), round(1000time; digits = 1), " ms")
print_memory("a new holder", server)
number = 2
for index in 1:100
    answer = ask(folder, "set", "main", "--from", string(number); input = make_edit(index))
    global number = parse(Int, match(r"\"program\": (\d+)", answer)[1])
end
print_memory("after 100 edits of one function", server)
foreach(index -> ask(folder, "list", "main", isodd(index) ? "position" : "wrap"), 1:1000)
print_memory("after 1,000 searches for a text", server)
ask(folder, "branch", "other", "main")
ask(folder, "show", "other", "wrap")
print_memory("with a second branch, the older one first", server)
stop_server(server)
