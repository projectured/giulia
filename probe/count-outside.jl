# What do the test files of the projectured editor use from outside of the program, and what does the editor itself use?
#
# Run: julia --startup-file=no probe/count-outside.jl <path to projectured-julia>. It needs about 3 seconds.
#
# The program only reads. It searches the text of the files. So a use inside of the code that a test calls does not count, and a
# word in a text or in a comment of a test does count. A file can have more than one use.
const ROOT = ARGS[1]
list_files(folder) = sort!([joinpath(p, f) for (p, _, names) in walkdir(joinpath(ROOT, folder)) for f in names if endswith(f, ".jl")])

const FILE_FUNCTIONS = ["read", "readlines", "readdir", "isfile", "isdir", "open", "readchomp", "write", "mkpath", "rm", "cp", "mv", "touch"]
const FILES = Regex("mktempdir|mktemp|tempname|\\b(" * join(FILE_FUNCTIONS, "|") * ")\\(")
const ORDER = [
    "a task" => r"@async|@spawn|Threads\.(?!Atomic|ReentrantLock|Condition|atomic)",
    "a wait with a limit, or `sleep`" => r"\b(timedwait|wait_for|sleep)\(",
    "the clock" => r"\b(time|time_ns|now|Timer)\(",
]
const OUTSIDE = [
    "a process" => r"\brun\(`|pipeline\(|ProgramTask",
    "the network" => r"Sockets|HTTP\.",
    "random numbers" => r"\brand\(",
    "an environment variable" => r"\bENV\b",
]
has_any(text, kinds) = any(kind -> occursin(kind.second, text), kinds)

texts = [read(file, String) for file in list_files("test")]
only_files = filter(t -> occursin(FILES, t) && !has_any(t, ORDER) && !has_any(t, OUTSIDE), texts)
println(length(texts), " test files")
println(lpad(count(t -> !occursin(FILES, t) && !has_any(t, ORDER) && !has_any(t, OUTSIDE), texts), 6), "  nothing from outside")
println(lpad(length(only_files), 6), "  files, and nothing else; ", count(t -> occursin(r"mktempdir|mktemp|tempname", t), only_files),
        " of them use a temporary folder")
println(lpad(count(t -> has_any(t, ORDER) && !has_any(t, OUTSIDE), texts), 6),
        "  tasks, waits and the clock, and no process, network, random number or variable")
println(lpad(count(t -> has_any(t, OUTSIDE), texts), 6), "  a process, the network, random numbers or an environment variable")
for kind in [ORDER; OUTSIDE]
    println(lpad(count(t -> occursin(kind.second, t), texts), 12), "  ", kind.first)
end

const USES = [
    "`@spawn`, `@async`" => r"@spawn|@async",
    "a lock" => r"\block\(|@lock|ReentrantLock|\bunlock\(",
    "`Channel`" => r"\bChannel\b",
    "`Timer`, `sleep`, `timedwait`" => r"\b(Timer|sleep|timedwait)\(",
    "atomic values" => r"Threads\.(Atomic|atomic)|@atomic",
    "start a process" => r"\brun\(|\bopen\(.*(cmd|command|`)|pipeline\(",
    "look at a process or stop it" => r"process_running|process_exited|\bkill\(",
    "watch files" => r"FileWatching|watch_folder|FolderMonitor|watch_file",
    "open a socket" => r"Sockets\.|\blisten\(|\bconnect\(",
    "HTTP and web sockets" => r"HTTP\.|WebSocket",
    "`@cfunction`" => r"@cfunction",
]
lines = [line for file in list_files("source") for line in eachline(file) if !startswith(lstrip(line), '#')]
println("\nlines of source/ that are no comment")
for kind in USES
    println(lpad(count(line -> occursin(kind.second, line), lines), 6), "  ", kind.first)
end
