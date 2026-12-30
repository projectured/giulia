# Random actions on a small tree of files, compared with stock Julia. Each action has two paths inside a temporary folder. The log has the result or the
# exception of each action, and then the names, the kinds and the contents of the tree. The same actions also run with the files of a test.

load_helpers("LanguageRun", "LanguageText")

read_library_file(name) = replace(read(joinpath(dirname(@__DIR__), "library", "library", name), String), r"[₀-₉]+" => "")
const FILE_LIBRARY = join(map(read_library_file, ("text.gl", "character.gl", "number.gl", "path.gl", "file.gl")), "\n")

const ACTION_TEXT = """
    function describe_failure(exception)::String
        if exception isa IOError
            return string("IOError ", exception.msg, " ", exception.code)
        elseif exception isa SystemError
            return string("SystemError ", exception.prefix, " ", exception.errnum)
        elseif exception isa ArgumentError
            return string("ArgumentError ", exception.msg)
        elseif exception isa TaskFailedException
            # `walkdir` of stock Julia runs in a task.
            return describe_failure(exception.task.exception)
        end
        return "another exception"
    end

    # The size of a folder depends on the disk.
    function describe_path(path::String)::String
        size = 0
        if !isdir(path)
            size = filesize(path)
        end
        return string(isfile(path), " ", isdir(path), " ", islink(path), " ", ispath(path), " ", size, " ", mtime(path) > 0.0, " ", ctime(path) > 0.0)
    end

    function describe_tree(path::String, topdown::Bool, follow_symlinks::Bool)::String
        lines = String[]
        for found in walkdir(path; topdown = topdown, follow_symlinks = follow_symlinks)
            push!(lines, string(found[1], ": ", join(found[2], ","), "; ", join(found[3], ",")))
        end
        return join(lines, " / ")
    end

    # Each file has its text, and each link the name in it.
    function describe_files(path::String)::String
        lines = String[]
        for name in readdir(path)
            inner = joinpath(path, name)
            if islink(inner)
                push!(lines, string(name, " -> ", readlink(inner)))
            elseif isdir(inner)
                push!(lines, string(name, "{", describe_files(inner), "}"))
            else
                push!(lines, string(name, "=", read(inner, String)))
            end
        end
        return join(lines, ", ")
    end

    function use_temporary_folder(from::String)::String
        made = mktempdir(from; prefix = "made") do folder
            write(joinpath(folder, "inner"), "text")
            return folder
        end
        return string(dirname(made) == from, " ", startswith(basename(made), "made"), " ", ispath(made))
    end

    function use_temporary_name(from::String)::String
        name = tempname(from; suffix = ".txt")
        return string(dirname(name) == from, " ", endswith(name, ".txt"), " ", ispath(name))
    end

    function change_files(name::String, from::String, to::String)::String
        if name == "mkdir"
            return mkdir(from)
        elseif name == "mkpath"
            return mkpath(from)
        elseif name == "mkdir with a mode"
            return mkdir(from; mode = 448)
        elseif name == "mkdir with a wrong mode"
            return mkdir(from; mode = 512)
        elseif name == "rm"
            rm(from)
        elseif name == "rm with force"
            rm(from; force = true)
        elseif name == "rm recursive"
            rm(from; recursive = true)
        elseif name == "rm all"
            rm(from; force = true, recursive = true)
        elseif name == "cp"
            return cp(from, to)
        elseif name == "cp with force"
            return cp(from, to; force = true)
        elseif name == "cp with links"
            return cp(from, to; force = true, follow_symlinks = true)
        elseif name == "mv"
            return mv(from, to)
        elseif name == "mv with force"
            return mv(from, to; force = true)
        elseif name == "touch"
            return touch(from)
        elseif name == "chmod"
            return chmod(from, 320)
        elseif name == "chmod recursive"
            return chmod(from, 448; recursive = true)
        elseif name == "write"
            return string(write(from, basename(to)))
        elseif name == "write lines"
            return string(write(from, "one\\n\\r\\ntwo\\r\\n\\nthree"))
        elseif name == "write bytes"
            return string(write(from, UInt8[1, 0, 255]))
        end
        return "done"
    end

    function ask_files(name::String, from::String, to::String)::String
        if name == "read"
            return read(from, String)
        elseif name == "read bytes"
            return string(length(read(from)))
        elseif name == "readlines"
            return join(readlines(from), "|")
        elseif name == "readlines with ends"
            return join(readlines(from; keep = true), "|")
        elseif name == "eachline"
            count = 0
            for line in eachline(from)
                count = count + ncodeunits(line) + 100
            end
            return string(count)
        elseif name == "readlink"
            return readlink(from)
        elseif name == "realpath"
            return realpath(from)
        elseif name == "abspath"
            return string(abspath(from), " ", abspath(basename(from)), " ", abspath(basename(from), "../x"))
        elseif name == "relpath"
            return string(relpath(from, to), " ", relpath(from))
        elseif name == "filemode"
            return string(Int(filemode(from)))
        elseif name == "samefile"
            return string(samefile(from, to))
        elseif name == "readdir"
            return join(readdir(from), ",")
        elseif name == "readdir with join"
            return join(readdir(from; join = true, sort = false), ",")
        elseif name == "walkdir"
            return describe_tree(from, true, false)
        elseif name == "walkdir from below"
            return describe_tree(from, false, false)
        elseif name == "stat"
            return describe_path(from)
        elseif name == "mktempdir"
            return use_temporary_folder(from)
        elseif name == "tempname"
            return use_temporary_name(from)
        elseif name == "pwd"
            # In a test, `tempdir()` is the folder of these actions, and one of them can delete it.
            return string(pwd() == abspath("."), " ", isabspath(tempdir()))
        end
        return change_files(name, from, to)
    end

    # The parts of a text between the bytes 1.
    function read_fields(text::String)::Vector{String}
        fields = String[]
        bytes = UInt8[]
        for index in 1:ncodeunits(text)
            if codeunit(text, index) == UInt8(1)
                push!(fields, String(copy(bytes)))
                bytes = UInt8[]
            else
                push!(bytes, codeunit(text, index))
            end
        end
        return fields
    end

    # The text has a folder, and then the name and the two paths of each action. The second path of a link is what it names.
    function run_actions(text::String)::String
        fields = read_fields(text)
        lines = String[]
        place = 2
        while place < length(fields)
            name = fields[place]
            from = joinpath(fields[1], fields[place + 1])
            place = place + 3
            try
                if name == "symlink"
                    symlink(fields[place - 1], from)
                    push!(lines, name)
                else
                    push!(lines, string(name, ": ", ask_files(name, from, joinpath(fields[1], fields[place - 1]))))
                end
            catch exception
                push!(lines, string(name, ": ", describe_failure(exception)))
            end
        end
        try
            chmod(fields[1], 448; recursive = true)
            push!(lines, describe_files(fields[1]))
        catch exception
            push!(lines, describe_failure(exception))
        end
        return join(lines, "\\n")
    end
    """

const CHANGES = ["mkdir", "mkpath", "mkdir with a mode", "mkdir with a wrong mode", "rm", "rm with force", "rm recursive", "rm all", "cp", "cp with force", "cp with links",
                 "mv", "mv with force", "touch", "chmod", "chmod recursive", "write", "write lines", "write bytes", "symlink"]
const QUESTIONS = ["read", "read bytes", "readlines", "readlines with ends", "eachline", "readlink", "realpath", "abspath", "relpath", "filemode", "samefile", "readdir",
                   "readdir with join", "walkdir", "walkdir from below", "stat", "mktempdir", "tempname", "pwd"]
# No path and no link leaves the folder, and no link names a folder above it.
const PATHS = ["a", "b", "c", "a/b", "a/c", "b/c", "a/b/c", "a/c/d", "a/", "a//b", "./b", "a/../b", "missing/x", "é \$x", "a\0b"]
const LINK_TARGETS = ["a", "b", "c", "c/d", "missing", ""]

const get_file_program = OncePerProcess{CompiledProgram}(() -> compile_program(FILE_LIBRARY * "\n" * ACTION_TEXT))
# In stock Julia, a method of `Base.write` for two texts takes the place of the one of Julia in the whole process, and then the comparison has no other side.
"The actions in stock Julia, with the code of the library or with the functions of Julia."
const get_file_library_module = OncePerProcess{Module}(() -> define_in_julia(replace(FILE_LIBRARY, "function Base.write(" => "function write(") * "\n" * ACTION_TEXT))
const get_file_base_module = OncePerProcess{Module}(() -> define_in_julia("const IOError = Base.IOError\n" * ACTION_TEXT))

function draw_actions(random, count)
    draw_path() = rand(random) < 0.02 ? "" : rand(random, PATHS)
    return map(1:count) do _
        name = rand(random, rand(random) < 0.7 ? CHANGES : QUESTIONS)
        (name, draw_path(), name == "symlink" ? rand(random, LINK_TARGETS) : draw_path())
    end
end

"Call a function with the text of the actions for a folder, and give the log with one name for this folder and one for that of the process, whose name can hold the other."
function run_in(folder, call, actions)
    text = join(Iterators.flatten(((folder,), actions...)), '\1') * '\1'
    return replace(call(text), pwd() => "HERE", folder => "FOLDER", basename(folder) => "FOLDER")
end
run_in_folder(call, actions) = mktempdir(folder -> run_in(folder, call, actions))

function run_in_giulia(text; options...)
    result = only(run_calls(get_file_program(), ["run_actions" => text]; options...))
    return result.outcome == Giulia.passed ? result.text : "the run ends: $(result.text)"
end
run_in_module(julia_module) = text -> Base.invokelatest(() -> julia_module.run_actions(text))

"The logs of a list of actions: that of the functions of Julia, that of the code of the library in stock Julia, and that of Giulia."
run_three_ways(actions) = map(call -> run_in_folder(call, actions), (run_in_module(get_file_base_module()), run_in_module(get_file_library_module()), run_in_giulia))

"The logs of a list of actions in stock Julia and in a test of Giulia, where the rights of a new file do not depend on the agent."
function run_two_ways(actions)
    old_mask = @ccall umask(0o022::Cuint)::Cuint
    expected = try
        mktempdir() do folder
            chmod(folder, 0o755)                # the rights of `/tmp/giulia-test`
            run_in(folder, run_in_module(get_file_base_module()), actions)
        end
    finally
        @ccall umask(old_mask::Cuint)::Cuint
    end
    return expected, run_in("/tmp/giulia-test", text -> run_in_giulia(text; has_test_clock = true), actions)
end

"Show the first line where the logs of a list of actions differ, and say whether there is one."
function show_difference(actions, names, logs)
    allequal(logs) && return false
    lines = collect(zip((split(log, '\n') for log in logs)...))
    place = findfirst(line -> !allequal(line), lines)
    println("The log differs", place === nothing ? " in its length" : " at the action $place, $(get(actions, place, "the tree")):" *
            join(("\n  $name: $line" for (name, line) in zip(names, lines[place]))))
    return true
end

"Run `count` random lists of actions in each way. Return the number of the actions, of those that throw, and of the lists with a difference."
function compare_files(random, count, action_count)
    actions = different = thrown = 0
    for _ in 1:count
        drawn = draw_actions(random, action_count)
        logs = run_three_ways(drawn)
        actions += action_count
        thrown += Base.count(r"^[^:\n]+: (IOError|SystemError|ArgumentError) "m, first(logs))
        is_different = show_difference(drawn, ("Julia", "Julia with the library", "Giulia"), logs)
        different += show_difference(drawn, ("Julia", "a test of Giulia"), run_two_ways(drawn)) || is_different
    end
    return (; actions, thrown, different)
end

"The cases of a program text whose results differ from those of stock Julia. Each call gets a folder of its own, and each side has the same path."
function list_different_cases(program, julia_module, names)
    different = []
    for name in names
        results = map((true, false)) do is_julia
            folder = "/tmp/giulia-case-test-$(getpid())"
            rm(folder; recursive = true, force = true)
            mkdir(folder)
            try
                is_julia || return only(run_calls(program, [name => folder]; time_limit = 20.0)).text
                return Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(folder))
            catch exception
                return "the call threw " * sprint(showerror, exception)
            finally
                rm(folder; recursive = true, force = true)
            end
        end
        lines = [split(result, r"[\n|]") for result in results]
        lines[1] == lines[2] && continue
        push!(different, (name, map(length, lines), first(filter(pair -> pair[1] != pair[2], collect(zip(lines...))), 6)))
    end
    return different
end
