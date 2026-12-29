# The changes of a folder and of a file, compared with stock Julia: the names and the events of each kind of change, the end of a monitor, and the exceptions.

load_helpers("FileComparison", "InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

# Each group has its name, because the first comment of a text for a server belongs to a group.
const MONITOR_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "task.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "function.gl", "substring.gl", "some.gl", "range.gl", "search.gl", "eachsplit.gl", "trim.gl",
                        "standard.gl", "environment.gl", "write.gl", "pair.gl", "dictionary.gl", "reference.gl", "order.gl", "list.gl", "type.gl", "pipe.gl", "monitor.gl")
const MONITOR_LIBRARY = join(("# group library/$name\n" * read_library_file(name) for name in MONITOR_GROUPS), "\n")

const MONITOR_CASES = """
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
    function describe_event(event::Pair{String,FileEvent})::String
        return string(event.first, " ", event.second.renamed, " ", event.second.changed, " ", event.second.timedout)
    end
    # What the monitor of a folder gives for an action. A new folder after it is the last change.
    function list_events(action::Function, monitor::FolderMonitor, folder::String)::String
        action()
        last = joinpath(folder, "last")
        mkdir(last)
        events = String[]
        event = wait(monitor)
        while event.first != "last"
            push!(events, describe_event(event))
            event = wait(monitor)
        end
        rm(last)
        push!(events, string(describe_event(event), " ", describe_event(wait(monitor))))
        return join(events, ", ")
    end
    function append_text(path::String, text::String)
        file = open(path, "a")
        write(file, text)
        close(file)
        return nothing
    end

    # Write another file and give it the name of the first one, as an editor saves a file.
    function replace_file(file::String, other::String)
        write(file, "new")
        mv(file, other; force = true)
        return nothing
    end

    # The numbers of `chmod` are 0o600, 0o700 and 0o750.
    function change_folder(folder::String)::String
        monitor = FolderMonitor(folder)
        file = joinpath(folder, "file")
        other = joinpath(folder, "a name é")
        inner = joinpath(folder, "inner")
        lines = [string(isopen(monitor))]
        push!(lines, list_events(() -> nothing, monitor, folder))
        push!(lines, list_events(() -> write(file, "text"), monitor, folder))
        push!(lines, list_events(() -> write(file, "other text"), monitor, folder))
        push!(lines, list_events(() -> append_text(file, "more"), monitor, folder))
        push!(lines, list_events(() -> read(file), monitor, folder))
        push!(lines, list_events(() -> touch(file), monitor, folder))
        push!(lines, list_events(() -> chmod(file, 384), monitor, folder))
        push!(lines, list_events(() -> mv(file, other), monitor, folder))
        push!(lines, list_events(() -> replace_file(file, other), monitor, folder))
        push!(lines, list_events(() -> cp(other, file), monitor, folder))
        push!(lines, list_events(() -> mkdir(inner), monitor, folder))
        push!(lines, list_events(() -> chmod(inner, 448), monitor, folder))
        push!(lines, list_events(() -> write(joinpath(inner, "file"), "text"), monitor, folder))
        push!(lines, list_events(() -> mv(joinpath(inner, "file"), joinpath(folder, "from inside")), monitor, folder))
        push!(lines, list_events(() -> symlink("nowhere", joinpath(folder, "link")), monitor, folder))
        push!(lines, list_events(() -> rm(inner), monitor, folder))
        push!(lines, list_events(() -> foreach(rm, [file, other]), monitor, folder))
        push!(lines, list_events(() -> chmod(folder, 488), monitor, folder))
        # More changes than one read has room for.
        push!(lines, list_events(() -> make_files(folder, 300), monitor, folder))
        close(monitor)
        return join(lines, "\\n")
    end
    function make_files(folder::String, count::Int)
        for index in 1:count
            write(joinpath(folder, string("file ", index, repeat("x", index % 40))), "")
        end
        return nothing
    end

    # Several monitors with one task for each: two of one folder, one of another folder and one of a file. Each change reaches the tasks that wait for it, and the end of a monitor
    # ends only its own tasks.
    function use_together(folder::String)::String
        first = joinpath(folder, "first")
        second = joinpath(folder, "second")
        file = joinpath(folder, "file")
        mkdir(first)
        mkdir(second)
        write(file, "text")
        monitors = [FolderMonitor(first), FolderMonitor(first), FolderMonitor(second), FolderMonitor(file)]
        tasks = Task[]
        for monitor in monitors
            push!(tasks, wait_in_task(monitor))
        end
        lines = [describe_tasks(tasks)]
        mkdir(joinpath(first, "a"))
        push!(lines, describe_tasks(tasks))
        tasks[1] = wait_in_task(monitors[1])
        tasks[2] = wait_in_task(monitors[2])
        push!(lines, describe_tasks(tasks))
        close(monitors[1])
        push!(lines, describe_tasks(tasks))
        chmod(file, 384)
        push!(lines, describe_tasks(tasks))
        mkdir(joinpath(second, "b"))
        mkdir(joinpath(first, "c"))
        push!(lines, describe_tasks(tasks))
        # The changes that no task waits for stay until the next one. A closed monitor does not get them.
        monitors[1] = FolderMonitor(first)
        mkdir(joinpath(first, "d"))
        mkdir(joinpath(first, "e"))
        mkdir(joinpath(second, "f"))
        for monitor in [monitors[3], monitors[2], monitors[2], monitors[1]]
            push!(lines, describe_event(wait(monitor)))
        end
        close(monitors[2])
        rm(joinpath(first, "a"))
        rm(joinpath(first, "c"))
        rm(joinpath(first, "d"))
        rm(joinpath(first, "e"))
        rm(first)
        for index in 1:3
            push!(lines, describe_event(wait(monitors[1])))
        end
        tasks[1] = wait_in_task(monitors[3])
        tasks[2] = wait_in_task(monitors[3])
        for monitor in monitors
            close(monitor)
        end
        push!(lines, describe_tasks(tasks))
        # A new monitor after the last one closed.
        monitor = FolderMonitor(second)
        rm(joinpath(second, "b"))
        push!(lines, describe_event(wait(monitor)))
        close(monitor)
        return join(lines, "\\n")
    end
    function wait_in_task(monitor::FolderMonitor)::Task
        return @async describe_result(() -> describe_event(wait(monitor)))
    end
    function describe_tasks(tasks::Vector{Task})::String
        sleep(0.05)
        texts = String[]
        for task in tasks
            if istaskdone(task)
                push!(texts, fetch(task))
            else
                push!(texts, "waits")
            end
        end
        return join(texts, ", ")
    end

    # The same with one place for all monitors.
    function share_place(folder::String)::String
        return with(WATCH_PLACE => make_watch_place()) do
            mkdir(joinpath(folder, "end"))
            return join([use_together(folder), end_monitor(joinpath(folder, "end"))], "\\n")
        end
    end

    # The changes of what the monitor watches itself have the last name of its path.
    function change_itself(folder::String)::String
        file = joinpath(folder, "file")
        inner = joinpath(folder, "inner")
        lines = String[]
        write(file, "text")
        append!(lines, [take_events(() -> write(file, "other"), file, 1), take_events(() -> chmod(file, 384), file, 1)])
        append!(lines, [take_events(() -> mv(file, string(file, 2)), file, 1), take_events(() -> rm(string(file, 2)), string(file, 2), 3)])
        for path in (inner, string(inner, "/"))
            mkdir(inner)
            push!(lines, take_events(() -> rm(inner), path, 2))
        end
        mkdir(inner)
        push!(lines, take_events(() -> mv(inner, string(inner, 2)), inner, 1))
        return join(lines, "\\n")
    end
    function take_events(action::Function, path::String, count::Int)::String
        monitor = FolderMonitor(path)
        action()
        events = String[]
        for index in 1:count
            push!(events, describe_event(take!(monitor)))
        end
        push!(events, string(isopen(monitor)))
        close(monitor)
        return join(events, ", ")
    end

    # The tasks that wait for a change, and the end of the monitor.
    function end_monitor(folder::String)::String
        monitor = FolderMonitor(folder)
        first = @async describe_result(() -> describe_event(wait(monitor)))
        sleep(0.05)
        lines = [string(istaskdone(first))]
        mkdir(joinpath(folder, "inner"))
        push!(lines, fetch(first))
        waiting = Task[]
        for index in 1:3
            push!(waiting, @async describe_result(() -> wait(monitor)))
        end
        sleep(0.05)
        push!(lines, describe_result(() -> close(monitor)))
        for task in waiting
            push!(lines, fetch(task))
        end
        append!(lines, [string(isopen(monitor)), describe_result(() -> wait(monitor)), describe_result(() -> take!(monitor)), describe_result(() -> close(monitor))])
        # Two monitors of one folder both get a change.
        monitor = FolderMonitor(folder)
        other = FolderMonitor(folder)
        mkdir(joinpath(folder, "both"))
        append!(lines, [describe_event(wait(other)), describe_event(wait(monitor))])
        close(other)
        rm(joinpath(folder, "both"))
        push!(lines, describe_event(wait(monitor)))
        close(monitor)
        for name in ("no folder", "no folder/file", repeat("x", 300))
            push!(lines, describe_result(() -> FolderMonitor(joinpath(folder, name))))
        end
        append!(lines, [describe_result(() -> FolderMonitor("")), describe_result(() -> FolderMonitor(String(copy(UInt8[97, 0, 98]))))])
        return join(lines, "\\n")
    end

    function make_events(folder::String)::String
        lines = [repr(FileEvent()), repr(FileEvent(true, false, true))]
        for flags in 0:5
            append!(lines, [repr(FileEvent(flags)), repr(FileEvent(flags) | FileEvent(1)), repr(FileEvent() | FileEvent(flags)), string(FileEvent(flags) == FileEvent(3))])
        end
        return join(lines, "\\n")
    end
    """

# What the text of the cases needs in stock Julia. Its process has one place for all monitors, so the line at the start does nothing there. The print of a type has no `FileWatching.` when `Main` knows its name.
const JULIA_NAMES = """
    using FileWatching: FileEvent, FolderMonitor
    using Base.ScopedValues: ScopedValue, with
    const WATCH_PLACE = ScopedValue(0)
    make_watch_place() = 1
    const IOError = Base.IOError
    """

Core.eval(Main, :(using FileWatching: FileEvent, FolderMonitor))

const MONITOR_TESTS = """
    function use_monitor()::Bool
        return mktempdir() do folder
            monitor = FolderMonitor(folder)
            write(joinpath(folder, "file"), "text")
            event = wait(monitor)
            close(monitor)
            return event == ("file" => FileEvent(true, false, false))
        end
    end
    function test_monitor()
        declares(outside_effect)
        return use_monitor()
    end
    # How many open files of `inotify` this process has.
    function count_watch_files()::Int
        count = 0
        for name in readdir("/proc/self/fd")
            path = joinpath("/proc/self/fd", name)
            if islink(path) && readlink(path) == "anon_inode:inotify"
                count = count + 1
            end
        end
        return count
    end
    # Watch many folders, wait for a change of the last one, and give the counts of the files before, during and after it.
    function watch_many(folder::String, count::Int)::Vector{Int}
        monitors = FolderMonitor[]
        before = count_watch_files()
        for index in 1:count
            path = joinpath(folder, string(index))
            mkdir(path)
            push!(monitors, FolderMonitor(path))
        end
        mkdir(joinpath(folder, string(count), "new"))
        name = wait(monitors[count]).first
        during = count_watch_files()
        for monitor in monitors
            close(monitor)
        end
        return [before, during - before, count_watch_files() - before, ncodeunits(name)]
    end
    function watch_many_in_one_place(folder::String)::Vector{Int}
        return with(() -> watch_many(folder, 200), WATCH_PLACE => make_watch_place())
    end
    function test_many_monitors()
        declares(outside_effect)
        return mktempdir(watch_many_in_one_place) == [0, 1, 0, 3]
    end
    # Write the name of each change of a folder until a file with the name `end` comes.
    function show_changes(arguments::Vector{String})::Int
        monitor = FolderMonitor(arguments[1])
        println("ready")
        flush(stdout)
        name = ""
        while name != "end"
            name, event = wait(monitor)
            println(name, " ", event)
        end
        return 0
    end
    """

@testset "each change of a folder or a file gives the events of stock Julia" begin
    program = compile_program(join((MONITOR_LIBRARY, MONITOR_CASES), "\n"))
    julia_module = define_in_julia(JULIA_NAMES * MONITOR_CASES)
    names = [found[1] for found in eachmatch(r"^function (\w+)\(folder::String\)::String"m, MONITOR_CASES)]
    @test length(names) == 6
    @test list_different_cases(program, julia_module, names) == []
end

@testset "a program that watches a folder in a server and as an executable" begin
    mktempdir() do folder
        with_new_server(folder) do send
            answer = send("set", "main"; input = join((MONITOR_LIBRARY, "# group use.gl\n", MONITOR_TESTS), "\n"))
            @test first(answer) == 0
            first(answer) == 0 || return
            @test contains(answer[2], "\"passed\": 2, \"problems\": []")
            # A monitor stays open between the requests of an instance, and it gets the changes in between.
            watched = mkdir(joinpath(folder, "watched"))
            run_code(code) = (answer = ask_json(send, "evaluate", "first", code); (answer["outcome"], get(answer, "value", get(answer, "reason", ""))))
            send("start", "main", "first")
            @test run_code("monitor = FolderMonitor($(repr(watched))); isopen(monitor)") == ("passed", "true")
            mkdir(joinpath(watched, "inner"))
            @test run_code("name, event = wait(monitor); string(name, \" \", event)") == ("passed", "\"inner FileEvent(true, false, false)\"")
            @test run_code("close(monitor); isopen(monitor)") == ("passed", "false")
            send("stop", "first")
            executable = joinpath(folder, "show_changes")
            @test first(send("build", "main", "show_changes(Vector{String})", executable)) == 0
            open(`$executable $watched`, "r") do process
                @test readline(process) == "ready"
                mkdir(joinpath(watched, "end"))
                @test read(process, String) == "end FileEvent(true, false, false)\n"
            end
        end
    end
end
