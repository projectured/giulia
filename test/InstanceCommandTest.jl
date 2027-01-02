# The commands of the instances in the server in the language: `start`, `evaluate`, `copy-instance`, `exchange-instances`, `update`, `forget`, `stop`
# and `instances`.

load_helpers("InstanceUse", "NewServerUse", "InstanceClosureCases")

const INSTANCE_COMMAND_PROGRAM = """
    mutable struct Table
        rows::Vector{Int}
    end

    function make_table(count::Int)
        rows = Int[]
        for index in 1:count
            push!(rows, index)
        end
        return Table(rows)
    end

    function take_step(index::Int)
        return rem(index, 7)
    end

    function count_forever()
        total = 0
        while total >= 0
            total = rem(total + 1, 1000)
        end
        return total
    end

    const LIBC = "libc.so.6"

    function go_deep(depth::Int)::Int
        if depth == 0
            return 1
        end
        return 0 - go_deep(depth - 1)
    end

    function crash()
        return ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
    end

    # Make the folder `started`, and wait until the test makes the file `go`.
    function wait_for_test(started::String, go::String)
        ccall((:mkdir, LIBC), Int32, (Ptr{UInt8}, UInt32), started, UInt32(448))
        while ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), go, Int32(0)) != Int32(0)
            ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(2000))
        end
        return 0
    end
    """

# The example of section 3 of the plan: a table that takes long to read, and a sum with a fault.
const EXAMPLE_PROGRAM = """
    const LIBC = "libc.so.6"

    struct Row
        values::Vector{Int}
    end

    mutable struct Table
        rows::Vector{Row}
    end

    # The rows of a file of whole numbers, with a comma between two numbers and a line for each row.
    function read_table(path::String)
        file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0))
        if file < Int32(0)
            error("can not open the file")
        end
        bytes = UInt8[]
        while length(bytes) < 4096
            push!(bytes, UInt8(0))
        end
        rows = Row[]
        values = Int[]
        number = 0
        size = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, length(bytes))
        while size > 0
            for index in 1:size
                byte = bytes[index]
                if byte == UInt8(10) || byte == UInt8(44)
                    if number > 0
                        push!(values, number)
                    end
                    number = 0
                    if byte == UInt8(10)
                        push!(rows, Row(values))
                        values = Int[]
                    end
                else
                    number = 10 * number + Int(byte) - 48
                end
            end
            size = ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, length(bytes))
        end
        ccall((:close, LIBC), Int32, (Int32,), file)
        return Table(rows)
    end

    function remove_empty_rows!(table::Table)
        rows = Row[]
        for row in table.rows
            if length(row.values) > 0
                push!(rows, row)
            end
        end
        table.rows = rows
    end

    function sum_column(table::Table, column::Int)
        total = 0
        for index in 2:length(table.rows)
            total = total + table.rows[index].values[column]
        end
        return total
    end

    # The numbers of a table without its structs: the count of the values of each row, and then the values.
    function get_cells(table::Table)
        cells = Int[]
        for row in table.rows
            push!(cells, length(row.values))
            for value in row.values
                push!(cells, value)
            end
        end
        return cells
    end

    function make_table(cells::Vector{Int})
        rows = Row[]
        index = 1
        while index <= length(cells)
            values = Int[]
            for place in 1:cells[index]
                push!(values, cells[index + place])
            end
            push!(rows, Row(values))
            index = index + cells[index] + 1
        end
        return Table(rows)
    end
    """

# A struct in each place where a variable can hold it: in the variable, in a field, in an array and in an array in a field, and a struct that holds
# itself.
const PLACES_PROGRAM = """
    struct Point
        x::Int
    end

    mutable struct Box
        point::Point
    end

    mutable struct Shelf
        points::Vector{Point}
    end

    mutable struct Node
        next::Vector{Node}
    end

    function make_shelf(count::Int)
        shelf = Shelf(Point[])
        for index in 1:count
            push!(shelf.points, Point(index))
        end
        return shelf
    end
    """

"A program whose values have long prints."
const LONG_PRINT_PROGRAM = """
    mutable struct Node
        next::Vector{Node}
    end

    # A text of `count` copies of `part`.
    function repeat_text(part::String, count::Int)
        bytes = UInt8[]
        for copy_number in 1:count
            for index in 1:ncodeunits(part)
                push!(bytes, codeunit(part, index))
            end
        end
        return String(copy(bytes))
    end

    # A node with `levels` levels of nodes under it. The two next nodes of a node are one node, so the print has 2^levels nodes.
    function make_shared_node(levels::Int)
        node = Node(Node[])
        for level in 1:levels
            next = Node[]
            push!(next, node)
            push!(next, node)
            node = Node(next)
        end
        return node
    end
    """

"A program whose variables can hold values of open types: a variable or a field of an open type can hold each struct below its type."
const OPEN_PLACES_PROGRAM = """
    abstract type Shape end

    struct Box <: Shape
        side::Int
    end

    struct Round <: Shape
        radius::Int
    end

    struct Label
        text::String
    end

    mutable struct Holder
        item::Any
    end

    function make_round(radius::Int)::Shape
        return Round(radius)
    end

    function find_label(labels::Vector{Label})::Union{Nothing,Label}
        for label in labels
            return label
        end
        return nothing
    end

    function describe_shape(shape::Shape)
        return 1
    end

    function describe_shape(box::Box)
        return 2
    end
    """

"The program of the second example of section 3 of the plan: 40 functions call `sum_column`, and the code of a request changes each call."
const CALLERS_PROGRAM = """
    mutable struct Table
        rows::Vector{Int}
    end

    function sum_column(table::Table, column::Int)
        total = 0
        for row in table.rows
            total = total + row * column
        end
        return total
    end

    const LIBC = "libc.so.6"

    # Make the folder `started`, and wait until the test makes the file `go`.
    function wait_for_test(started::String, go::String)
        ccall((:mkdir, LIBC), Int32, (Ptr{UInt8}, UInt32), started, UInt32(448))
        while ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), go, Int32(0)) != Int32(0)
            ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(2000))
        end
        return 0
    end

    # Whether a text has a part at a place.
    function is_text_at(text::String, place::Int, part::String)
        if place + ncodeunits(part) - 1 > ncodeunits(text)
            return false
        end
        for index in 1:ncodeunits(part)
            if codeunit(text, place + index - 1) != codeunit(part, index)
                return false
            end
        end
        return true
    end

    function replace_text(text::String, old::String, new::String)
        bytes = UInt8[]
        place = 1
        while place <= ncodeunits(text)
            if is_text_at(text, place, old)
                for index in 1:ncodeunits(new)
                    push!(bytes, codeunit(new, index))
                end
                place = place + ncodeunits(old)
            else
                push!(bytes, codeunit(text, place))
                place = place + 1
            end
        end
        return String(copy(bytes))
    end
    """ * join("function caller_$index(table::Table)\n    return sum_column(table, 1)\nend\n\n" for index in 1:40)

"The code of the example, which changes each call of `sum_column`, and which can stop at a caller, or run the code `last` at its end."
function make_callers_code(; stop = 0, last = "")
    return """
        count = 0
        for caller in find_callers(program, "sum_column")
            count = count + 1
            if count == $stop
                error("the code stops at caller $stop")
            end
            set_text!(program, replace_text(get_text(program, caller), "sum_column(table, 1)", "sum_column(table, 2)"))
        end
        $last
        count"""
end

"The number of definitions of `main` that call `sum_column` with the column 2."
count_changed_callers(send) = length(ask_json(send, "list", "main", "sum_column(table, 2)", "--all")["definitions"])

"""
Call a function with a function that sends a command to a new server with `program` in `main`, the process of the server and the folder of its store.
`settings` are variables of the environment of the server.
"""
function with_instance_server(action; program = INSTANCE_COMMAND_PROGRAM, settings...)
    mktempdir() do folder
        server = withenv(() -> start_new_server(folder; seed = 1), (string(name) => value for (name, value) in settings)...)
        try
            send(arguments...; input = "") = send_command(folder, arguments...; input)
            @test first(send("set", "main"; input = program)) == 0
            action(send, server, folder)
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

"The old values that a refused update names, in the order of their types: the type, how many values it has, and the places of the first ones."
list_old_values(answer) = sort([(value["struct"], value["count"], sort(value["places"])) for value in get(answer, "old_values", [])])

"Give `main` a new program, and return its number."
function set_program!(send, text)
    answer = ask_json(send, "set", "main"; input = text)
    @test answer["code"] == 0
    return answer["program"]
end

"The processes under the server with a command line that starts an instance."
list_instance_processes(server) = [process.id for process in list_process_tree(getpid(server)) if contains(process.command, "run-instance")]

"Whether another process of the user can read a process in `/proc`. It can not when the system writes no report of a crash of the process."
can_read_process(process) = try read("/proc/$process/environ"); true catch exception; exception isa SystemError || rethrow(); false end

"The code of a request that waits for the test. `has_started` says when it waits, and `end_wait` lets it go on. `name` is one of a wait in a folder."
make_wait_code(folder, name = "wait") = "wait_for_test($(repr(joinpath(folder, "$name.started"))), $(repr(joinpath(folder, "$name.go"))))"
has_started(folder, name = "wait") = wait_until(() -> isdir(joinpath(folder, "$name.started")))
end_wait(folder, name = "wait") = touch(joinpath(folder, "$name.go"))

@testset "the commands of the instances" begin
    @testset "the variables stay between requests, and a request that fails changes none" begin
        with_instance_server() do send, server, folder
            answer = ask_json(send, "start", "main", "a")
            @test (answer["code"], answer["instance"], answer["branch"], answer["program"], answer["backup"]) == (0, "a", "main", 2, true)
            answer = ask_json(send, "evaluate", "a", "table = make_table(3)")
            @test (answer["code"], answer["outcome"], answer["value"], answer["type"], answer["changed"]) ==
                  (0, "passed", "Table([1, 2, 3])", "Table", ["table"])
            @test ask_json(send, "evaluate", "a", "push!(table.rows, 4)\nlength(table.rows)")["value"] == "4"
            @test ask_json(send, "evaluate", "a", "length((table::Table).rows)")["value"] == "4"
            answer = ask_json(send, "evaluate", "a", "push!(table.rows, 5)\nx = 1\nerror(\"no\")")
            @test (answer["code"], answer["outcome"], answer["exception"], answer["reason"], answer["changed"]) == (1, "stopped", "ErrorException", "no", [])
            answer = ask_json(send, "evaluate", "a", "x + 1")
            @test (answer["code"], answer["errors"]) == (1, [Dict("line" => 1, "message" => "there is no variable or constant x")])
            @test ask_json(send, "evaluate", "a", "-"; input = "table.rows")["value"] == "[1, 2, 3, 4]"
            newest = set_program!(send, replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 5)"))
            answer = ask_json(send, "evaluate", "a", "take_step(6)")
            @test (answer["value"], answer["program"], answer["newer"]["program"]) == ("6", 2, newest)
            @test "take_step(Int)" in answer["newer"]["changed"]
            answer = ask_json(send, "evaluate", "nobody", "1")
            @test (answer["code"], answer["error"]) == (1, "there is no instance nobody")
        end
    end

    @testset "each instance has the variable program, and a name of the agent and of the tools is refused only where a request uses it" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            answer = ask_json(send, "evaluate", "a", "program")
            @test (answer["value"], answer["type"]) == ("BranchProgram(\"main\")", "BranchProgram")
            @test ask_json(send, "evaluate", "a", "get_program(\"other\").branch")["value"] == "\"other\""
            own = INSTANCE_COMMAND_PROGRAM * "\n# The same name as a tool.\nfunction get_program(count::Int)\n    return count\nend\n"
            set_program!(send, own)
            answer = ask_json(send, "start", "main", "b")
            @test (answer["code"], answer["program"]) == (0, ask_json(send, "evaluate", "a", "1")["newer"]["program"])
            @test ask_json(send, "evaluate", "b", "program.branch")["value"] == "\"main\""
            # The names in a text are those of the program, of the request and of the tools.
            code = "step = 9\n\"\$LIBC: \$step \$(take_step(step) + ncodeunits(\"\$LIBC\")) \$(program.branch)\""
            @test ask_json(send, "evaluate", "b", code)["value"] == "\"libc.so.6: 9 11 main\""
            answer = ask_json(send, "evaluate", "b", "get_program(2)")
            @test answer["code"] == 1 && startswith(answer["error"], "more than one thing has the name get_program")
        end
    end

    @testset "each tool that reads gives in code what its command gives" begin
        with_instance_server(; program = EXAMPLE_PROGRAM) do send, server, folder
            @test first(send("branch", "other", "main")) == 0
            @test first(send("set", "other"; input = replace(EXAMPLE_PROGRAM, "2:length(table.rows)" => "1:length(table.rows)"))) == 0
            ask_json(send, "start", "main", "work")
            value(code) = ask_json(send, "evaluate", "work", code)["value"]
            shown(texts) = repr(String[string(text) for text in texts]; context = :limit => true)
            group = ask_json(send, "list", "main")["groups"][1]["group"]
            # Each value of an answer, as one list of texts in code and from the JSON of the command.
            function list_uses(answer)
                texts = String[]
                for uses in answer["uses"], definition in uses["definitions"]
                    push!(texts, uses["thing"], definition["slot"], definition["lines"]...)
                end
                return texts
            end
            uses_code(call) = "texts = String[]\nfor uses in $call\n    for definition in uses.definitions\n        push!(texts, uses.thing)\n" *
                              "        push!(texts, definition.slot)\n        for line in definition.lines\n            push!(texts, line)\n        end\n    end\nend\ntexts"
            @test value(uses_code("find_uses(program, [\"Row\", \"Table.rows\"])")) == shown(list_uses(ask_json(send, "uses", "main", "Row", "Table.rows", "--all")))
            @test value(uses_code("find_uses(program, [\"Row\"], [\"$group\"])")) == shown(list_uses(ask_json(send, "uses", "main", "Row", "--in", group, "--all")))
            callers = unique(definition["slot"] for uses in ask_json(send, "uses", "main", "Row", "--all")["uses"] for definition in uses["definitions"])
            @test value("find_callers(program, \"Row\")") == shown(callers)
            @test value("get_text(program, \"sum_column\")") == repr(ask_json(send, "show", "main", "sum_column")["text"]; context = :limit => true)
            group_text = last(send("show", "main", group))
            @test value("get_text(program, \"$group\")") == repr(group_text[findfirst("\n\n", group_text).stop + 1:end]; context = :limit => true)
            changes = ask_json(send, "compare", "main", "other", "--all")["changes"]
            @test !isempty(changes)
            @test value("texts = String[]\nfor change in compare_programs(program, get_program(\"other\"))\n    push!(texts, change.slot)\n    push!(texts, change.change)\nend\ntexts") ==
                  shown(vcat(([change["slot"], change["change"]] for change in changes)...))
            groups = ask_json(send, "list", "main", "--all")["groups"]
            @test value("texts = String[]\nfor group in get_groups(program)\n    push!(texts, group.name)\n    push!(texts, group.comment)\nend\ntexts") ==
                  shown(vcat(([group["group"], get(group, "comment", "")] for group in groups)...))
            @test value("counts = Int[]\nfor group in get_groups(program)\n    push!(counts, group.definitions)\nend\ncounts") == repr([group["definitions"] for group in groups])
            definitions_code(call) = "texts = String[]\nfor definition in $call\n    push!(texts, definition.slot)\n    for line in definition.lines\n" *
                                     "        push!(texts, line)\n    end\nend\ntexts"
            list_definitions(answer) = vcat(String[], ([definition["slot"], definition["lines"]...] for definition in answer["definitions"])...)
            @test value(definitions_code("find_definitions(program, \"rows\")")) == shown(list_definitions(ask_json(send, "list", "main", "rows", "--all")))
            @test value(definitions_code("find_definitions(program, \"Row(\", [\"$group\"])")) == shown(list_definitions(ask_json(send, "list", "main", "Row(", "--in", group, "--all")))
            # A command that the server refuses is an error of the code with the reason of the server, and code can not send a command that changes something.
            answer = ask_json(send, "evaluate", "work", "get_text(program, \"nobody\")")
            @test (answer["code"], answer["outcome"], answer["reason"]) == (1, "stopped", ask_json(send, "show", "main", "nobody")["error"])
            answer = ask_json(send, "evaluate", "work", "ask_server([\"start\", \"main\", \"other\"], \"\")")
            @test (answer["code"], answer["reason"]) == (1, "code in an instance can not send the command start")
            @test value("length(find_uses(program, [\"Row\"]))") == "1"
        end
    end

    @testset "the second example of section 3 makes one program, and an error at caller 25 makes none" begin
        with_instance_server(; program = CALLERS_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "work")
            # The newest program of the store, so the edit of the request must have the next number.
            old = set_program!(send, CALLERS_PROGRAM * "\nconst LIMIT = 1\n")
            answer = ask_json(send, "evaluate", "work", make_callers_code(; stop = 25))
            @test (answer["code"], answer["outcome"], answer["reason"], haskey(answer, "edit")) == (1, "stopped", "the code stops at caller 25", false)
            @test (ask_json(send, "show", "main", "caller_1")["program"], count_changed_callers(send)) == (old, 0)
            @test ask_json(send, "evaluate", "work", "count")["code"] == 1
            answer = ask_json(send, "evaluate", "work", make_callers_code())
            @test (answer["code"], answer["outcome"], answer["value"], answer["changed"]) == (0, "passed", "40", ["count"])
            edit = answer["edit"]
            @test (edit["program"], length(edit["changes"]) + edit["left_out"]["changes"], edit["errors"]) == (old + 1, 40, [])
            @test all(change["change"] == "changed" for change in edit["changes"])
            @test (ask_json(send, "show", "main", "caller_1")["program"], count_changed_callers(send)) == (old + 1, 40)
            # The instance keeps its program, so the answer names the newer one of the branch.
            @test answer["newer"]["program"] == old + 1
            @test ask_json(send, "evaluate", "work", "caller_1(Table([1, 2]))")["value"] == "3"
        end
    end

    @testset "the reads of a request see its edits, a request changes only the branch of its instance, and its edit gives a commit" begin
        with_instance_server(; program = CALLERS_PROGRAM) do send, server, folder
            send("branch", "other", "main")
            repository = joinpath(folder, "shop.git")
            run(`git init -q --bare $repository`)
            ask_json(send, "branch-settings", "main", "git=$repository:main:")
            ask_json(send, "start", "main", "work")
            new_text = "function caller_1(table::Table)\n    return sum_column(table, 3)\nend"
            answer = ask_json(send, "evaluate", "work", "set_text!(program, \"$(escape_string(new_text))\")\nget_text(program, \"caller_1\")", "--message", "read the third column")
            @test (answer["code"], answer["value"]) == (0, repr(new_text))
            @test strip(read(`git -C $repository log -1 --format=%H\ %B main`, String)) == answer["edit"]["commit"] * " read the third column\n\nchanged: caller_1(Table)"
            @test ask_json(send, "show", "main", "caller_1")["text"] == new_text
            answer = ask_json(send, "evaluate", "work", "set_text!(get_program(\"other\"), \"const LIMIT = 3\")")
            @test (answer["code"], answer["reason"]) == (1, "a request changes only the branch of its instance")
            # An edit that the program refuses is an error of the code, and no edit of the request takes effect.
            old = ask_json(send, "show", "main", "caller_1")["program"]
            answer = ask_json(send, "evaluate", "work", "delete_thing!(program, \"caller_2\")\nset_text!(program, \"function broken(\")")
            @test (answer["code"], answer["outcome"], haskey(answer, "edit")) == (1, "stopped", false)
            @test contains(answer["reason"], "errors")
            @test (ask_json(send, "show", "main", "caller_2")["program"], ask_json(send, "show", "main", "caller_2")["text"]) ==
                  (old, "function caller_2(table::Table)\n    return sum_column(table, 1)\nend")
        end
    end

    @testset "a fault of the server while it stores the edit of a request changes nothing, and the instance stays" begin
        with_instance_server(; program = CALLERS_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "work")
            ask_json(send, "evaluate", "work", "marker = 1")
            code = "marker = 2\nset_text!(program, \"function caller_1(table::Table)\\n    return 7\\nend\")"
            old = ask_json(send, "show", "main", "caller_1")
            # The server opens this file before the end of its transaction, and a folder in its place does not open for a write.
            news = joinpath(folder, "news")
            rm(news; force = true), mkdir(news)
            answer = ask_json(send, "evaluate", "work", code)
            @test answer["code"] == 1 && startswith(answer["error"], "a fault in the server: can not open the news")
            @test ask_json(send, "show", "main", "caller_1") == old
            @test ask_json(send, "evaluate", "work", "marker")["value"] == "1"
            rm(news)
            @test ask_json(send, "evaluate", "work", code)["code"] == 0
            @test contains(ask_json(send, "show", "main", "caller_1")["text"], "return 7")
            @test ask_json(send, "evaluate", "work", "marker")["value"] == "2"
        end
    end

    @testset "two agents on one branch never lose an edit" begin
        with_instance_server(; program = CALLERS_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "work")
            started = ask_json(send, "show", "main", "caller_1")["program"]
            # The other agent changes another function while the code waits: the edit of the request is merged into its program.
            long = @async ask_json(send, "evaluate", "work", make_callers_code(; last = make_wait_code(folder, "first")))
            @test has_started(folder, "first")
            other = set_program!(send, replace(CALLERS_PROGRAM, "row * column" => "row * column * 10"))
            @test !istaskdone(long)
            end_wait(folder, "first")
            answer = fetch(long)
            @test (answer["code"], answer["value"], answer["edit"]["program"]) == (0, "40", other + 1)
            @test count_changed_callers(send) == 40
            @test contains(ask_json(send, "show", "main", "sum_column")["text"], "row * column * 10")
            # The other agent changes a caller that the code changes too: the merge has a conflict, so the request changes nothing.
            ask_json(send, "evaluate", "work", "marker = 1")
            code = "set_text!(program, replace_text(get_text(program, \"caller_1\"), \"(table, 2)\", \"(table, 4)\"))\n$(make_wait_code(folder, "second"))\nmarker = 2"
            long = @async ask_json(send, "evaluate", "work", code)
            @test has_started(folder, "second")
            newest = ask_json(send, "show", "main", "caller_1")["program"]
            @test first(send("set", "main"; input = "function caller_1(table::Table)\n    return sum_column(table, 5)\nend")) == 0
            @test !istaskdone(long)
            end_wait(folder, "second")
            answer = fetch(long)
            @test (answer["code"], answer["outcome"], answer["reason"], answer["changed"]) == (1, "stopped", "the edit of the request did not take effect", [])
            @test !isempty(answer["edit"]["conflicts"])
            @test ask_json(send, "evaluate", "work", "marker")["value"] == "1"
            @test contains(ask_json(send, "show", "main", "caller_1")["text"], "(table, 5)")
            @test ask_json(send, "show", "main", "caller_1")["program"] == newest + 1
            @test started < other
        end
    end

    @testset "the reads of a request see the program that the branch had at the start of the request" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            old = ask_json(send, "show", "main", "take_step")["text"]
            long = @async ask_json(send, "evaluate", "a", "$(make_wait_code(folder))\nget_text(program, \"take_step\")")
            @test has_started(folder)
            set_program!(send, replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 5)"))
            # The program changed while the code waited, so the read came after the change.
            @test !istaskdone(long)
            end_wait(folder)
            @test fetch(long)["value"] == repr(old)
            newest = ask_json(send, "show", "main", "take_step")["text"]
            @test newest != old
            @test ask_json(send, "evaluate", "a", "get_text(program, \"take_step\")")["value"] == repr(newest)
        end
    end

    @testset "an instance has the number of the threads of a search that its start gives" begin
        with_instance_server() do send, server, folder
            @test ask_json(send, "start", "main", "a", "--search-threads", "3")["search_threads"] == 3
            @test !haskey(ask_json(send, "start", "main", "b"), "search_threads")
            # The process of the instance gives this number.
            @test [get(entry, "search_threads", nothing) for entry in ask_json(send, "instances")["instances"]] == [3, nothing]
            ask_json(send, "copy-instance", "a", "c")
            @test ask_json(send, "instances")["instances"][3]["search_threads"] == 3
            @test ask_json(send, "evaluate", "a", "count = 3\ncount")["value"] == "3"
            for wrong in ("0", "65", "-1", "x", "100", "")
                for command in (("run", "main"), ("start", "main", "d"), ("build", "main", "make_table(Int)", joinpath(folder, "file")))
                    answer = ask_json(send, command..., "--search-threads", wrong)
                    @test (answer["code"], answer["error"]) == (1, "the option --search-threads takes a number from 1 to 64")
                end
            end
            @test contains(last(send("start", "main", "d", "--search-threads")), "the option --search-threads takes a number from 1 to 64")
        end
    end

    @testset "forget, stop and instances" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "main", "b", "--no-backup")
            answer = ask_json(send, "start", "main", "a")
            @test (answer["code"], answer["error"]) == (1, "an instance with the name a exists")
            ask_json(send, "evaluate", "a", "table = make_table(2)\ncount = 3")
            list = ask_json(send, "instances")["instances"]
            @test [entry["name"] for entry in list] == ["a", "b"]
            @test (list[1]["branch"], list[1]["program"], list[1]["variables"]) == ("main", 2, [Dict("name" => "program", "type" => "BranchProgram"),
                  Dict("name" => "table", "type" => "Table"), Dict("name" => "count", "type" => "Int")])
            @test list[1]["memory"] > 0 && list[1]["seconds"] >= 0 && list[1]["process"] in list_instance_processes(server)
            @test ask_json(send, "forget", "a", "count", "other")["forgotten"] == ["count"]
            @test length(ask_json(send, "instances")["instances"][1]["variables"]) == 2
            process = list[1]["process"]
            @test ask_json(send, "stop", "a") == Dict("stopped" => "a", "process" => process, "code" => 0)
            @test wait_until(() -> !isdir("/proc/$process") && !ispath(joinpath(folder, "instances", "a")))
            @test [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["b"]
            @test first(send("start", "main", "a")) == 0
        end
    end

    @testset "update gives an instance the newest program of its branch, and evaluate takes --time" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "table = make_table(2)")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"], answer["changed"]) == (0, 2, [])
            newest = set_program!(send, replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 5)"))
            @test ask_json(send, "evaluate", "a", "take_step(6)")["value"] == "6"
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"], answer["old_program"], answer["changed"]) == (0, newest, 2, ["take_step(Int)"])
            answer = ask_json(send, "evaluate", "a", "take_step(6)")
            @test (answer["value"], haskey(answer, "newer")) == ("1", false)
            @test ask_json(send, "evaluate", "a", "table.rows")["value"] == "[1, 2]"
            @test only(ask_json(send, "instances")["instances"])["program"] == newest
            answer = ask_json(send, "evaluate", "a", "count_forever()", "--time", "1")
            @test (answer["code"], answer["outcome"]) == (1, "time_over")
            @test 900 <= answer["milliseconds"] < 5000
            @test first(send("evaluate", "a", "1", "--time", "0")) != 0
            @test ask_json(send, "evaluate", "a", "-", "--time", "5"; input = "take_step(6)")["value"] == "1"
            answer = ask_json(send, "update", "nobody")
            @test (answer["code"], answer["error"]) == (1, "there is no instance nobody")
        end
    end

    @testset "the answer shows at most 10,000 bytes of a print, and the print counts in the time of the request" begin
        with_instance_server(; program = LONG_PRINT_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            value(code) = ask_json(send, "evaluate", "a", code)["value"]
            @test value("make_shared_node(1)") == "Node(Node[Node(Node[]), Node(Node[])])"
            @test value("repeat_text(\"a\", 9998)") == "\"" * "a"^9998 * "\""
            @test value("repeat_text(\"a\", 9999)") == "\"" * "a"^4999 * " ⋯ 51 bytes ⋯ " * "a"^4949 * "\""
            # The start and the end hold only whole characters.
            @test value("repeat_text(\"é\", 6000)") == "\"" * "é"^2499 * " ⋯ 2054 bytes ⋯ " * "é"^2474 * "\""
            # The instance sends a print of at most 110,044 bytes whole, and a longer one as its start and its end.
            for count in (40000, 100000)
                @test value("repeat_text(\"ab\", $count)") == cut_answer_text(repr("ab"^count))
            end
            variables() = sort([variable["name"] for variable in only(ask_json(send, "instances")["instances"])["variables"]])
            @test ask_json(send, "evaluate", "a", "kept = make_shared_node(60)\n1")["value"] == "1"
            answer = ask_json(send, "evaluate", "a", "node = kept\nnode", "--time", "1")
            @test (answer["code"], answer["outcome"], haskey(answer, "value")) == (1, "time_over", false)
            @test 900 <= answer["milliseconds"] < 5000
            @test variables() == ["kept", "program"]
            @test value("length(kept.next)") == "2"
        end
    end

    @testset "a long print shows the names that the program has now" begin
        with_instance_server(; program = LONG_PRINT_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            value(code) = ask_json(send, "evaluate", "a", code)["value"]
            # The print of `make_shared_node(levels)` in Julia, with `name` as the name of the struct.
            show_node(name, levels) = levels == 0 ? "$name($name[])" : (inner = show_node(name, levels - 1); "$name($name[$inner, $inner])")
            @test value("kept = make_shared_node(13)\nkept") == cut_answer_text(show_node("Node", 13))
            old_name = "Node"
            # The print of the instance has a long number of 11 bytes for each name, so the first name is shorter than it, and the second one longer.
            for name in ("N", "NodeWithALongName")
                @test ask_json(send, "rename", "main", old_name, name)["code"] == 0
                @test ask_json(send, "update", "a")["code"] == 0
                old_name = name
                for levels in (8, 10, 11, 13)
                    @test value("make_shared_node($levels)") == cut_answer_text(show_node(name, levels))
                end
                @test value("kept") == cut_answer_text(show_node(name, 13))
            end
        end
    end

    @testset "a second request waits for the first, and an instance of another branch does not" begin
        with_instance_server() do send, server, folder
            send("branch", "other", "main")
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "other", "b")
            long = @async ask_json(send, "evaluate", "a", make_wait_code(folder))
            @test has_started(folder)
            @test ask_json(send, "instances")["instances"][1]["busy"] == true
            @test ask_json(send, "evaluate", "b", "1 + 1")["value"] == "2"
            @test !istaskdone(long)
            second = @async ask_json(send, "evaluate", "a", "2 + 2")
            sleep(0.1)
            @test !istaskdone(second)
            end_wait(folder)
            @test fetch(long)["outcome"] == "passed"
            @test fetch(second)["value"] == "4"
            answer = ask_json(send, "delete-branch", "other")
            @test (answer["code"], answer["deleted"], answer["stopped"]) == (0, "other", ["b"])
            @test wait_until(() -> [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["a"])
        end
    end

    @testset "an agent that leaves during the code leaves the variables as they were" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            first_process = only(list_instance_processes(server))
            ask_json(send, "evaluate", "a", "table = make_table(2)")
            @test can_read_process(first_process)
            client = run(pipeline(`$(joinpath(folder, "giulia")) evaluate a $("push!(table.rows, 3)\n$(make_wait_code(folder))")`; stdout = devnull); wait = false)
            @test has_started(folder)
            # The system writes no report of a crash of the code, and then other processes can not read the instance.
            @test !can_read_process(first_process)
            kill(client, Base.SIGKILL)
            @test wait_until(() -> !isdir("/proc/$first_process"))
            @test ask_json(send, "evaluate", "a", "table.rows")["value"] == "[1, 2]"
        end
    end

    @testset "each way to end a request leaves the variables as they were, or without a backup says that it can not" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "main", "b", "--no-backup")
            for name in ("a", "b")
                has_backup = name == "a"
                ask_json(send, "evaluate", name, "table = make_table(2)")
                answer = ask_json(send, "evaluate", name, "push!(table.rows, 9)\ngo_deep(100000000)")
                @test (answer["code"], answer["outcome"], answer["changed"], haskey(answer, "note")) == (1, "stack_full", [], !has_backup)
                @test ask_json(send, "evaluate", name, "table.rows")["value"] == (has_backup ? "[1, 2]" : "[1, 2, 9]")
                answer = ask_json(send, "evaluate", name, "push!(table.rows, 9)\ncrash()")
                if has_backup
                    @test (answer["code"], answer["outcome"]) == (1, "crashed")
                    @test ask_json(send, "evaluate", name, "table.rows")["value"] == "[1, 2]"
                else
                    @test (answer["code"], answer["error"]) == (1, "the instance b ended during the request, and its variables are gone")
                end
            end
            @test wait_until(() -> [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["a"])
            @test only(ask_json(send, "instances")["instances"])["backup"] == true
        end
    end

    @testset "five copies of an instance run the programs of five branches, and the instance stays as it was" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "work")
            ask_json(send, "evaluate", "work", "table = make_table(20)")
            question = "total = 0\nfor row in table.rows\n    total = total + take_step(row)\nend\npush!(table.rows, total)\ntotal"
            answer = ask_json(send, "copy-instance", "work", "try-1")
            @test (answer["code"], answer["instance"], answer["copy_of"], answer["branch"], answer["program"]) == (0, "try-1", "work", "main", 2)
            @test answer["process"] in list_instance_processes(server)
            foreach(index -> @test(ask_json(send, "copy-instance", "work", "try-$index")["code"] == 0), 2:5)
            for index in 1:5
                branch, step = "branch-$index", index + 1
                @test first(send("branch", branch, "main")) == 0
                number = ask_json(send, "set", branch; input = replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, $step)"))["program"]
                answer = ask_json(send, "update", "try-$index", "--branch", branch)
                @test (answer["code"], answer["branch"], answer["program"], answer["old_program"], answer["changed"]) ==
                      (0, branch, number, 2, ["take_step(Int)"])
                # The answer is that of a new instance of the branch, and it has no field `newer`.
                answer = ask_json(send, "evaluate", "try-$index", question)
                @test (answer["value"], answer["program"], haskey(answer, "newer")) == (string(sum(row -> rem(row, step), 1:20)), number, false)
            end
            ask_json(send, "start", "branch-3", "new")
            ask_json(send, "evaluate", "new", "table = make_table(20)")
            @test ask_json(send, "evaluate", "new", question)["value"] == string(sum(row -> rem(row, 4), 1:20))
            @test ask_json(send, "evaluate", "new", "table")["value"] == ask_json(send, "evaluate", "try-3", "table")["value"]
            # The variable `program` names the new branch, so the code of a copy reads and changes the program of its own branch.
            @test ask_json(send, "evaluate", "try-3", "program.branch")["value"] == "\"branch-3\""
            changes = "set_text!(program, \"function take_step(index::Int)\\n    return rem(index, 9)\\nend\\n\")\n0"
            @test ask_json(send, "evaluate", "try-3", changes)["outcome"] == "passed"
            @test contains(last(send("show", "branch-3", "take_step")), "index % 9")
            @test contains(last(send("show", "main", "take_step")), "index % 7")
            # The instance did not change.
            answer = ask_json(send, "evaluate", "work", question)
            @test (answer["value"], answer["program"], haskey(answer, "newer")) == (string(sum(row -> rem(row, 7), 1:20)), 2, false)
            list = Dict(entry["name"] => entry for entry in ask_json(send, "instances")["instances"])
            @test sort(collect(keys(list))) == ["new", "try-1", "try-2", "try-3", "try-4", "try-5", "work"]
            @test !haskey(list["work"], "copy_of") && !haskey(list["work"], "own_memory") && !haskey(list["new"], "copy_of")
            @test all(index -> (list["try-$index"]["copy_of"], list["try-$index"]["branch"]) == ("work", "branch-$index"), 1:5)
            @test all(index -> 0 < list["try-$index"]["own_memory"], 1:5)
            # `delete-branch` ends the copy that belongs to the branch now, and no other one.
            @test first(send("delete-branch", "branch-1")) == 0
            @test wait_until(() -> !ispath(joinpath(folder, "instances", "try-1")))
            unused = ask_json(send, "collect")["unused_code"]
            @test unused["bytes"] > 0 && unused["instances"] == ["new", "try-2", "try-3", "try-4", "try-5", "work"]
            @test ask_json(send, "evaluate", "try-2", "1 + 41")["value"] == "42"
            @test length(ask_json(send, "instances")["instances"]) == 6
        end
    end

    @testset "an agent goes back to the copy from before an update, and reads the newer values from the other process" begin
        with_instance_server() do send, server, folder
            send("branch", "other", "main")
            first_process = ask_json(send, "start", "main", "work")["process"]
            ask_json(send, "evaluate", "work", "table = make_table(3)")
            copy_process = ask_json(send, "copy-instance", "work", "before")["process"]
            number = set_program!(send, replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 2)"))
            ask_json(send, "update", "work")
            ask_json(send, "evaluate", "work", "push!(table.rows, take_step(9))")
            # A request that waits during the change goes to the instance that has the name after it.
            code = "push!(table.rows, 40)\n$(make_wait_code(folder))\nlength(table.rows)"
            exchange = @async ask_json(send, "exchange-instances", "work", "before", "--before", "table.rows", "--then", code)
            @test has_started(folder)
            waiting = @async ask_json(send, "evaluate", "work", "table.rows")
            sleep(0.1)
            @test !istaskdone(waiting)
            end_wait(folder)
            answer = fetch(exchange)
            @test (answer["code"], answer["instance"], answer["copy"], answer["branch"], answer["program"], answer["process"]) ==
                  (0, "work", "before", "main", 2, copy_process)
            @test (answer["before"]["value"], answer["then"]["value"]) == ("[1, 2, 3, 1]", "4")
            @test fetch(waiting)["value"] == "[1, 2, 3, 40]"
            # The branch did not change, and the next answer says so.
            answer = ask_json(send, "evaluate", "work", "take_step(9)")
            @test (answer["value"], answer["program"], answer["newer"]) == ("2", 2, Dict("program" => number, "changed" => ["take_step(Int)"]))
            answer = ask_json(send, "evaluate", "before", "table.rows")
            @test (answer["value"], answer["program"]) == ("[1, 2, 3, 1]", number)
            list = Dict(entry["name"] => entry for entry in ask_json(send, "instances")["instances"])
            @test (get(list["work"], "copy_of", ""), list["before"]["copy_of"], list["before"]["process"]) == ("", "work", first_process)
            # The code of a request can change the branch of its instance, so the server knows the branch of each process after a change.
            @test ask_json(send, "update", "before", "--branch", "other")["code"] == 0
            @test ask_json(send, "exchange-instances", "work", "before")["branch"] == "other"
            changes = "set_text!(program, \"function take_step(index::Int)\\n    return rem(index, 5)\\nend\\n\")\n0"
            @test ask_json(send, "evaluate", "work", changes)["outcome"] == "passed"
            @test contains(last(send("show", "other", "take_step")), "index % 5") && contains(last(send("show", "main", "take_step")), "index % 2")
        end
    end

    @testset "a fault in a change of places changes no name, and a copy can take the place of an instance that ended" begin
        with_instance_server() do send, server, folder
            get_ids() = Dict(name => ask_json(send, "evaluate", name, "id")["value"] for name in readdir(joinpath(folder, "instances")))
            # Give each instance a number of its own.
            make_copy!(name, copy, id) = (ask_json(send, "copy-instance", name, copy); ask_json(send, "evaluate", copy, "id = $id"))
            ask_json(send, "start", "main", "a"), ask_json(send, "evaluate", "a", "id = 1"), ask_json(send, "start", "main", "other")
            make_copy!("a", "b", 2), make_copy!("a", "c", 3), make_copy!("b", "d", 4)
            ask_json(send, "evaluate", "other", "id = 5")
            before = get_ids()
            for (arguments, reason) in [("a", "b", "--before", "id = 7\ncrash()") => "the code of --before failed, so the instances did not change places",
                                        ("a", "b", "--then", "id = 7\nerror(\"no\")") => "the code of --then failed, so the instances did not change places",
                                        ("a", "b", "--then", "nothing_there()") => "the code of --then failed, so the instances did not change places",
                                        ("a", "other") => "none of the instances a and other is a copy of the other one",
                                        ("b", "c") => "none of the instances b and c is a copy of the other one",
                                        ("a", "a") => "an instance can not change places with itself", ("a", "nobody") => "there is no instance nobody",
                                        ("nobody", "a") => "one of the instances nobody and a is not there"]
                answer = ask_json(send, "exchange-instances", arguments...)
                @test (arguments, answer["code"], answer["error"]) == (arguments, 1, reason)
            end
            code = "set_text!(program, \"function take_step(index::Int)\\n    return 1\\nend\\n\")\n0"
            @test ask_json(send, "exchange-instances", "a", "b", "--then", code)["then"]["reason"] == "the code of --before and of --then can not change the program"
            @test startswith(last(send("exchange-instances", "a", "b", "--then")), "usage:")
            @test get_ids() == before
            # A copy of a copy changes places with the first instance, also after the copy between them ended, and a copy with a name stays that of its place.
            stop!(name) = (ask_json(send, "stop", name); @test wait_until(() -> !ispath(joinpath(folder, "instances", name))))
            stop!("b")
            @test ask_json(send, "exchange-instances", "d", "a")["code"] == 0
            @test get_ids() == Dict("a" => "4", "c" => "3", "d" => "1", "other" => "5")
            @test ask_json(send, "exchange-instances", "a", "c")["code"] == 0
            @test get_ids() == Dict("a" => "3", "c" => "4", "d" => "1", "other" => "5")
            # The place of an instance that ended goes to a copy of it, and a new instance with its name is another one.
            stop!("a")
            @test startswith(ask_json(send, "exchange-instances", "a", "c", "--before", "1")["error"], "the instance a ended, so the code of --before can not run")
            answer = ask_json(send, "exchange-instances", "a", "c", "--then", "id = 6\nerror(\"no\")")
            @test (answer["code"], answer["error"]) == (1, "the code of --then failed, and c has the place of a, because a ended")
            @test get_ids() == Dict("a" => "4", "d" => "1", "other" => "5")
            stop!("a")
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "exchange-instances", "a", "d")["error"] == "none of the instances a and d is a copy of the other one"
            # Each name has room with each branch, so the row behind it stays as it was.
            short, long, branch = "s", repeat("n", 64), repeat("b", 200)
            @test first(send("branch", branch, "main")) == 0 && first(send("branch", branch * "b", "main")) == 0
            @test ask_json(send, "start", branch * "b", "s")["error"] == "the name of the branch is too long for an instance"
            ask_json(send, "start", branch, short), ask_json(send, "copy-instance", short, long), ask_json(send, "start", "main", "last")
            ask_json(send, "update", long, "--branch", "main")
            @test ask_json(send, "exchange-instances", short, long)["code"] == 0
            list = Dict(entry["name"] => entry["branch"] for entry in ask_json(send, "instances")["instances"])
            @test (list[short], list[long], list["last"], list["d"]) == ("main", branch, "main", "main")
            foreach(stop!, (long, short, "last"))
        end
    end

    @testset "a copy is refused for a name that exists, for a machine with no memory, and without the instance" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            for (arguments, reason) in [("a", "a") => "an instance with the name a exists", ("nobody", "b") => "there is no instance nobody",
                                        ("a", "b/c") => "the name of an instance has 1 to 64 letters, digits, - and _"]
                answer = ask_json(send, "copy-instance", arguments...)
                @test (arguments, answer["code"], answer["error"]) == (arguments, 1, reason)
            end
            answer = ask_json(send, "update", "a", "--branch", "nothing")
            @test (answer["code"], answer["error"]) == (1, "there is no branch nothing")
            @test ask_json(send, "evaluate", "a", "program.branch")["value"] == "\"main\""
            @test [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["a"]
        end
        with_instance_server(; GIULIA_COPY_RESERVE = "100000000") do send, server, folder
            ask_json(send, "start", "main", "a")
            answer = ask_json(send, "copy-instance", "a", "b")
            @test answer["code"] == 1
            @test startswith(answer["error"], "the machine has 0 MB of free memory for a copy, and the instance a uses ")
            @test readdir(joinpath(folder, "instances")) == ["a"]
            @test ask_json(send, "evaluate", "a", "1")["value"] == "1"
        end
    end

    @testset "an agent that leaves during a start or a copy leaves a whole instance or none" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "table = make_table(3)")
            for index in 1:12, arguments in (["copy-instance", "a", "copy-$index"], ["start", "main", "new-$index"])
                client = run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $arguments`); stdout = devnull); wait = false)
                sleep(0.001 * index)
                kill(client, Base.SIGKILL)
                wait(client)
            end
            # Each socket file leads to an instance, also after the server deleted those of the instances that never started. Each copy has the table.
            list_answers(start, code) = [ask_json(send, "evaluate", name, code) for name in readdir(joinpath(folder, "instances")) if startswith(name, start)]
            @test wait_until(() -> all(answer -> get(answer, "value", "") == "Table([1, 2, 3])", list_answers("copy", "table")))
            @test wait_until(() -> all(answer -> get(answer, "value", "") == "2", list_answers("", "1 + 1")))
            @test ask_json(send, "evaluate", "a", "table")["value"] == "Table([1, 2, 3])"
        end
    end

    @testset "a first start that a signal ends leaves no part of the tools, and two first starts at the same moment both hold" begin
        for is_killed in (true, false)
            with_instance_server() do send, server, folder
                first_start = @async send("start", "main", "a")
                @test wait_until(() -> only(only(run_store_query(folder, "SELECT COUNT(*) FROM branches WHERE name = 'tools'"))) == 1)
                if is_killed
                    foreach(process -> process.name == "request" && ccall(:kill, Cint, (Cint, Cint), process.id, Base.SIGKILL), list_process_tree(getpid(server)))
                    fetch(first_start)
                else
                    @test ask_json(send, "start", "main", "b")["code"] == 0
                    @test first(fetch(first_start)) == 0
                end
                @test ask_json(send, "start", "main", "c")["code"] == 0
                @test ask_json(send, "evaluate", "c", "get_text(program, \"take_step\")")["outcome"] == "passed"
            end
        end
    end

    @testset "a start that fails leaves no instance, and names the command that repairs the tools" begin
        with_instance_server() do send, server, folder
            list_names() = [entry["name"] for entry in ask_json(send, "instances")["instances"]]
            # The first program of a store is empty.
            run_store_query(folder, "INSERT INTO branches (name, program) SELECT 'tools', MIN(number) FROM programs")
            answer = ask_json(send, "start", "main", "a")
            @test (answer["code"], answer["error"]) == (1, "the branch tools has not exactly one get_program; `giulia delete-branch tools` deletes the branch, and the next start of an instance gives it the files of this server")
            @test isempty(list_names()) && isempty(list_instance_processes(server))
            @test ask_json(send, "delete-branch", "tools")["code"] == 0
            @test ask_json(send, "start", "main", "a")["code"] == 0
            @test ask_json(send, "stop", "a")["code"] == 0
            # The first request of the instance fails.
            @test ask_json(send, "set", "tools"; input = "function get_program(branch::String)\n    if branch == \"main\"\n        error(\"there is no program\")\n    end\n    return BranchProgram(branch)\nend")["code"] == 0
            for options in ([], ["--no-backup"])
                answer = ask_json(send, "start", "main", "a", options...)
                @test answer["code"] == 1
                @test startswith(answer["error"], "the instance a can not start, because the request that gives it the variable `program` failed: ")
                @test contains(answer["error"], "there is no program")
                @test isempty(list_names()) && wait_until(() -> isempty(list_instance_processes(server)))
            end
        end
    end

    @testset "the examples of the plan: the instance reads the file one time, and update gives it the new code" begin
        with_instance_server(; program = EXAMPLE_PROGRAM) do send, server, folder
            path = joinpath(folder, "rows.csv")
            write(path, "1,10\n2,20\n\n3,30\n")
            @test first(send("uses", "main", "sum_column")) == 0
            ask_json(send, "start", "main", "work")
            answer = ask_json(send, "evaluate", "work", "table = read_table(\"$path\")")
            @test (answer["code"], answer["changed"]) == (0, ["table"])
            rm(path)
            @test ask_json(send, "evaluate", "work", "remove_empty_rows!(table)\nlength(table.rows)")["value"] == "3"
            @test ask_json(send, "evaluate", "work", "sum_column(table, 2)")["value"] == "50"
            fixed = set_program!(send, replace(EXAMPLE_PROGRAM, "2:length(table.rows)" => "1:length(table.rows)"))
            # Without `update`, the instance keeps the program of its start, and the answer names the newer one.
            answer = ask_json(send, "evaluate", "work", "sum_column(table, 2)")
            @test (answer["value"], answer["newer"]["changed"]) == ("50", ["sum_column(Table, Int)"])
            answer = ask_json(send, "update", "work")
            @test (answer["code"], answer["program"], answer["old_program"], answer["changed"]) == (0, fixed, 2, ["sum_column(Table, Int)"])
            @test ask_json(send, "evaluate", "work", "sum_column(table, 2)")["value"] == "60"
            # The example of section 6: a struct changed, so the agent keeps the numbers, forgets the table, and makes it again.
            weighted = replace(EXAMPLE_PROGRAM, "2:length(table.rows)" => "1:length(table.rows)", "values::Vector{Int}\n" => "values::Vector{Int}\n    weight::Int\n",
                               "Row(values)" => "Row(values, 1)")
            newest = set_program!(send, weighted)
            answer = ask_json(send, "update", "work")
            @test (answer["code"], answer["update"], answer["program"], answer["newest"], answer["old_values"]) ==
                  (1, "refused", fixed, newest, [Dict("struct" => "Row", "count" => 3, "places" => ["table.rows[1]"])])
            @test ask_json(send, "evaluate", "work", "saved = get_cells(table)")["value"] == "[2, 1, 10, 2, 2, 20, 2, 3, 30]"
            @test ask_json(send, "forget", "work", "table")["forgotten"] == ["table"]
            answer = ask_json(send, "update", "work")
            @test (answer["code"], answer["program"], answer["old_program"]) == (0, newest, fixed)
            @test ask_json(send, "evaluate", "work", "table = make_table(saved)\nsum_column(table, 2)")["value"] == "60"
            @test ask_json(send, "evaluate", "work", "table.rows[3]")["value"] == "Row([3, 30], 1)"
            @test ask_json(send, "stop", "work")["stopped"] == "work"
        end
    end

    @testset "update is refused for a struct that changed, in each place where a variable can hold it" begin
        with_instance_server(; program = PLACES_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            code = "point = Point(1)\nbox = Box(Point(2))\npoints = Point[]\npush!(points, Point(3))\nshelf = make_shelf(2)\nnode = Node(Node[])\n" *
                   "push!(node.next, node)\ncount = 4\npair = (1, (Point(5), 2))\nnumbers = (1, \"a\")\n" *
                   "size = (width = 1, height = 2)\nplace = (step = 1, at = [(point = Point(5),)])\noptions = NamedTuple[]\npush!(options, (step = 1, point = Point(6), last = 2))\noption = options[1]\n" *
                   "marks = (points..., Point(7))\ntuples = Tuple[]\npush!(tuples, (Point(8), 1))"
            @test ask_json(send, "evaluate", "a", code)["code"] == 0
            newest = set_program!(send, replace(PLACES_PROGRAM, "    x::Int\n" => "    x::Int\n    y::Int\n", "Point(index)" => "Point(index, 0)"))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"], answer["newest"]) == (1, 2, newest)
            @test list_old_values(answer) ==
                  [("Point", 11, ["box.point", "marks[1]", "marks[2]", "option.point", "pair[2][1]", "place.at[1].point", "point", "points[1]", "shelf.points[1]", "tuples[1][1]"])]
            @test ask_json(send, "evaluate", "a", "point.x + box.point.x + points[1].x + length(shelf.points) + marks[2].x")["value"] == "15"
            @test sort(ask_json(send, "forget", "a", "point", "box", "points", "shelf", "pair", "place", "options", "option", "marks", "tuples")["forgotten"]) ==
                  ["box", "marks", "option", "options", "pair", "place", "point", "points", "shelf", "tuples"]
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "length(node.next) + count + Point(1, 2).y")["value"] == "7"
            @test ask_json(send, "evaluate", "a", "numbers")["value"] == "(1, \"a\")"
            @test ask_json(send, "evaluate", "a", "size")["value"] == "(width = 1, height = 2)"
        end
    end

    @testset "update is refused for a struct whose `new` fills one more field, because an old value can have it empty" begin
        program = """
            mutable struct Cell
                size::Int
                text::String
            end

            function Cell(size::Int)
                return new(size)
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "cell = Cell(1)")["value"] == "Cell(1, #undef)"
            newest = set_program!(send, replace(program, "new(size)" => "new(size, \"a\")"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Cell", 1, ["cell"])]
            @test ask_json(send, "forget", "a", "cell")["forgotten"] == ["cell"]
            @test ask_json(send, "update", "a")["program"] == newest
            # The other way is no change for the old values: each one has the field, and the new code asks for it.
            @test ask_json(send, "evaluate", "a", "cell = Cell(2)")["value"] == "Cell(2, \"a\")"
            newest = set_program!(send, program)
            @test ask_json(send, "update", "a")["program"] == newest
            @test ask_json(send, "evaluate", "a", "(cell.text, isdefined(Cell(3), :text))")["value"] == "(\"a\", false)"
        end
    end

    @testset "a task that did not start keeps a value with an empty field, and an update finds it there" begin
        program = """
            mutable struct Cell
                size::Int
                text::String
            end

            function Cell(size::Int)
                return new(size)
            end

            function read_text(cell::Cell)
                if isdefined(cell, :text)
                    return cell.text
                end
                return "empty"
            end

            function make_step(cell::Cell, values::Vector{String})
                return Task(() -> push!(values, read_text(cell)))
            end

            function run_task(task::Task)
                schedule(task)
                wait(task)
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "cell = Cell(1)\nvalues = String[]\ntask = make_step(cell, values)\nlate = make_step(cell, values)\nnothing")["code"] == 0
            newest = set_program!(send, replace(program, "\"empty\"" => "\"no text\""))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "run_task(task)\ncell.text = \"b\"\nrun_task(late)\n(values, cell)")["value"] == "([\"no text\", \"b\"], Cell(1, \"b\"))"
            # The code of the newer program reads the field without a check, and only the function of the task has the value.
            @test ask_json(send, "evaluate", "a", "third = make_step(Cell(2), values)\nnothing")["code"] == 0
            ask_json(send, "forget", "a", "cell", "task", "late")
            newest = set_program!(send, replace(program, "new(size)" => "new(size, \"a\")"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Cell", 1, ["third.code.cell"])]
            ask_json(send, "forget", "a", "third")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
        end
    end

    @testset "an update refuses a value whose fields keep their names and types and get other places in memory" begin
        # The size of `value::T` depends on the type parameter, so the field stands last in memory. The same field of a `Cell{Int}` with the text `value::Int` stands first.
        program = """
            mutable struct Cell{T}
                value::T
                size::Int8
                place::Int
            end

            function read_places(cell::Cell)
                return (cell.value, cell.size, cell.place)
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "cell = Cell{Int}(7, Int8(1), 2)\nread_places(cell)")["value"] == "(7, 1, 2)"
            newest = set_program!(send, replace(program, "value::T" => "value::Int"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Cell{Int}", 1, ["cell"])]
            @test ask_json(send, "evaluate", "a", "read_places(cell)")["value"] == "(7, 1, 2)"
            ask_json(send, "forget", "a", "cell")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "cell = Cell{Int}(8, Int8(3), 4)\nread_places(cell)")["value"] == "(8, 3, 4)"
        end
    end

    @testset "an address of a struct that changed does not stop the update, and its print has the name that the struct has now" begin
        with_instance_server(; program = PLACES_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "place = Ptr{Point}(C_NULL + 16)")["value"] == "Ptr{Point}(0x0000000000000010)"
            newest = set_program!(send, replace(PLACES_PROGRAM, "    x::Int\n" => "    x::Int\n    y::Int\n", "Point(index)" => "Point(index, 0)"))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "rename", "main", "Point", "Dot")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "place + 1")["value"] == "Ptr{Dot}(0x0000000000000011)"
        end
    end

    @testset "after update a call with an open value takes the new method that wins, and update is refused for a struct below an open type" begin
        with_instance_server(; program = OPEN_PLACES_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            code = "shape = make_round(1)\nlabel = find_label(Label[])\nholder = Holder(Box(2))\ncount = 4"
            @test ask_json(send, "evaluate", "a", code)["code"] == 0
            @test [ask_json(send, "evaluate", "a", name)["value"] for name in ("shape", "label", "holder")] == ["Round(1)", "nothing", "Holder(Box(2))"]
            @test ask_json(send, "evaluate", "a", "describe_shape(shape)")["value"] == "1"
            # A new method changes no struct, so the update takes place, and the next call with the value selects it.
            newer = set_program!(send, OPEN_PLACES_PROGRAM * "\nfunction describe_shape(round::Round)\n    return 3\nend\n")
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "describe_shape(shape)")["value"] == "3"
            changed = replace(OPEN_PLACES_PROGRAM, "radius::Int\n" => "radius::Int\n    width::Int\n", "Round(radius)" => "Round(radius, 0)",
                              "text::String\n" => "text::String\n    size::Int\n")
            newest = set_program!(send, changed)
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"], answer["newest"]) == (1, newer, newest)
            # `label` can hold a `Label`, and `holder.item` a `Round`, but their values are other ones.
            @test list_old_values(answer) == [("Round", 1, ["shape"])]
            @test ask_json(send, "forget", "a", "shape")["forgotten"] == ["shape"]
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "count + Round(1, 2).width")["value"] == "6"
            @test [ask_json(send, "evaluate", "a", name)["value"] for name in ("label", "holder")] == ["nothing", "Holder(Box(2))"]
        end
    end

    @testset "after update a value of a struct with another supertype is one of its new supertype" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                side::Int
            end
            function hold(value::Any)
                return value
            end
            function is_shape(value::Any)
                return value isa Shape
            end
            function describe(value::Any)
                return 1
            end
            function describe(shape::Shape)
                return 2
            end
            function describe(shapes::Vector{<:Shape})
                return 3
            end
            function has_shapes(value::Any)
                return value isa Vector{<:Shape}
            end
            function make_things()
                things = Any[]
                push!(things, Box(1))
                return things
            end
            """
        other = replace(program, "struct Box <: Shape" => "struct Box")
        with_instance_server(; program) do send, server, folder
            ask_values(codes...) = [ask_json(send, "evaluate", "a", code)["value"] for code in codes]
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "thing = hold(Box(4))\nthings = make_things()\nbox = Box(3)\nboxes = hold([box])")["code"] == 0
            # The type of `boxes` does not change, and `Box` in its braces does. Each program has its own rows in the table of selections.
            questions = ("is_shape(thing)", "is_shape(things[1])", "describe(thing)", "describe(things[1])", "thing.side", "has_shapes(boxes)", "describe(boxes)")
            @test ask_values(questions...) == ["true", "true", "2", "2", "4", "true", "3"]
            for (text, answers) in (other => ["false", "false", "1", "1", "4", "false", "1"], program => ["true", "true", "2", "2", "4", "true", "3"],
                                    other => ["false", "false", "1", "1", "4", "false", "1"], program => ["true", "true", "2", "2", "4", "true", "3"])
                newest = set_program!(send, text)
                answer = ask_json(send, "update", "a")
                @test (answer["code"], answer["program"], answer["changed"]) == (0, newest, ["Box"])
                @test ask_values(questions...) == answers
            end
            # A place of the type `Shape` can not hold a box any more, so the update is refused. A place of the type `Any` can.
            shelf = "struct Shelf\n    shape::Shape\nend\n"
            set_program!(send, program * shelf)
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "shelf = Shelf(Box(5))\nshapes = Shape[]\npush!(shapes, box)")["code"] == 0
            set_program!(send, other * shelf)
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Box", 2, ["shapes[1]", "shelf.shape"])]
            # The refused update changed nothing.
            @test ask_values(questions..., "is_shape(shelf.shape)") == ["true", "true", "2", "2", "4", "true", "3", "true"]
            ask_json(send, "forget", "a", "shelf", "shapes")
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_values(questions..., "is_shape(box)", "describe(box)") == ["false", "false", "1", "1", "4", "false", "1", "false", "1"]
        end
    end

    @testset "after update a value of a struct with another supertype keeps its fields, and fits an open field of the new supertype" begin
        program = """
            abstract type Shape end
            struct Round <: Shape
                width::Int
            end
            struct Box
                side::Int
                width::Int
            end
            mutable struct Holder
                item::Shape
            end
            mutable struct Basket
                item::Any
            end
            function hold(value::Any)
                return value
            end
            function read_width(value::Any)
                return value.width
            end
            function put_item!(holder::Any, value::Any)
                holder.item = value
                return holder.item
            end
            """
        with_instance_server(; program) do send, server, folder
            describe(answer) = get(answer, "value", get(answer, "reason", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "box = hold(Box(4, 5))\nholder = hold(Holder(Round(1)))")["code"] == 0
            questions = ("read_width(box)", "box isa Shape", "put_item!(holder, box)", "read_width(holder.item)")
            @test evaluate(questions...) == ["5", "false", "no method changes a value of Box into Shape", "1"]
            set_program!(send, replace(program, "struct Box" => "struct Box <: Shape"))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["changed"]) == (0, ["Box"])
            @test evaluate(questions...) == ["5", "true", "Box(4, 5)", "5"]
        end
    end

    @testset "an update is refused when a place can not hold a type any more because of a struct in its braces" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                side::Int
            end
            struct Held{T}
                count::Int
            end
            mutable struct Frame
                held::Held{<:Shape}
            end
            mutable struct Row
                shapes::Vector{<:Shape}
            end
            mutable struct Deep
                held::Held{<:Vector{<:Shape}}
            end
            function hold(value::Any)
                return value
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            # No value of the struct itself lives, and only the braces name it.
            code = "frame = Frame(Held{Box}(1))\nhelds = Held{<:Shape}[]\npush!(helds, Held{Box}(2))\ndeep = Deep(Held{Vector{Box}}(3))\nfree = hold(Held{Box}(4))\nnothing"
            @test ask_json(send, "evaluate", "a", code)["code"] == 0
            newest = set_program!(send, replace(program, "struct Box <: Shape" => "struct Box"))
            @test list_old_values(ask_json(send, "update", "a")) == [("Held{Box}", 2, ["frame.held", "helds[1]"]), ("Held{Vector{Box}}", 1, ["deep.held"])]
            @test ask_json(send, "forget", "a", "frame", "helds", "deep")["code"] == 0
            @test ask_json(send, "evaluate", "a", "row = Row([Box(1)])\nempty = Row(Box[])\nnothing")["code"] == 0
            @test list_old_values(ask_json(send, "update", "a")) == [("Vector{Box}", 2, ["empty.shapes", "row.shapes"])]
            ask_json(send, "forget", "a", "row", "empty")
            # A place of the type `Any` keeps its value.
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "free")["value"] == "Held{Box}(4)"
        end
    end

    @testset "an update takes a struct with another supertype whose call has an error, and the next update repairs it" begin
        make_program(head, body) = """
            abstract type Shape end
            struct $head
                amount::Int
            end
            function (adder::Adder)(value::Int)
                return $body
            end
            function hold(value::Any)
                return value
            end
            function call_with_two(called::Any)
                return called(2)
            end
            """
        with_instance_server(; program = make_program("Adder", "value + adder.amount")) do send, server, folder
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "error", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            @test ask_json(send, "evaluate", "a", "adder = hold(Adder(3))\ncount = 1")["code"] == 0
            @test evaluate("adder isa Shape", "call_with_two(adder)") == ["false", "5"]
            for (body, answers) in ("value + find_amount(adder)" => nothing, "value * adder.amount" => ["true", "6"])
                set_program!(send, make_program("Adder <: Shape", body))
                @test ask_json(send, "update", "a")["code"] == 0
                @test evaluate("count + 1") == ["2"]
                found = evaluate("adder isa Shape", "call_with_two(adder)")
                @test answers === nothing ? all(contains("a variable of the request can hold Adder"), found) : found == answers
            end
        end
    end

    @testset "a request reads and sets the one element of a value with its own methods, as `cell[]`" begin
        program = """
            mutable struct Cell
                value::Int
            end
            function Base.getindex(cell::Cell)
                return cell.value
            end
            function Base.setindex!(cell::Cell, value::Int)
                cell.value = value
                return cell
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_value(code) = (answer = ask_json(send, "evaluate", "a", code); get(answer, "value", get(answer, "error", answer)))
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "cell = Cell(3)")
            @test ask_value("cell[]") == "3"
            @test ask_json(send, "evaluate", "a", "cell[] = 5")["code"] == 0
            @test ask_value("cell.value") == "5"
            @test ask_json(send, "evaluate", "a", "cell[], other = 7, 8")["code"] == 0
            @test ask_value("cell[] + other") == "15"
            @test ask_value("length(Cell[])") == "0"
        end
    end

    @testset "an instance keeps a closure in a variable, and an update is refused when the method of the closure has more closures and none with its text" begin
        text = """
            struct Cell
                compute::Function
            end
            function make_adder(limit::Int)
                return (value::Int) -> value + limit
            end
            function make_cell(limit::Int)
                return Cell(make_adder(limit))
            end
            function double(value::Int)
                return 2 * value
            end
            function make_growing_cell(values::Vector{Int})
                return Cell((value::Int) -> push!(values, value))
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "add = make_adder(2)\ncell = make_cell(3)\ncount = 4\ntwice = double")["code"] == 0
            # A call with the name of a variable calls its value, and the last call gives the value of the request.
            @test [ask_json(send, "evaluate", "a", code)["value"] for code in ("add(1)", "cell.compute(1)", "twice(count)", "make_adder(5)(1)", "add", "twice")] ==
                  ["3", "4", "8", "6", "closure 1 of make_adder(Int)", "typeof(double)"]
            # Only the run finds that this function gives no value. The request then has none, except when the code needs it.
            ask_json(send, "evaluate", "a", "values = Int[]\ngrowing = make_growing_cell(values)")
            answer = ask_json(send, "evaluate", "a", "growing.compute(7)")
            @test answer["outcome"] == "passed" && !haskey(answer, "value")
            @test ask_json(send, "evaluate", "a", "values")["value"] == "[7]"
            @test ask_json(send, "evaluate", "a", "other = growing.compute(8)")["reason"] == "the called function gives no value, and the place of its call needs one"
            ask_json(send, "forget", "a", "growing")
            newest = set_program!(send, replace(text, "    return (value::Int) -> value + limit" => "    show = () -> limit\n    return (value::Int) -> value + show()"))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"], answer["newest"]) == (1, 2, newest)
            @test list_old_values(answer) == [("closure 1 of make_adder(Int)", 2, ["add", "cell.compute"])]
            @test ask_json(send, "evaluate", "a", "add(1)")["value"] == "3"
            @test sort(ask_json(send, "forget", "a", "add", "cell")["forgotten"]) == ["add", "cell"]
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "make_adder(5)(1) + twice(count)")["value"] == "14"
        end
    end

    @testset "an instance keeps a task that did not start, and an update treats its function as each other closure" begin
        text = """
            function make_step(values::Vector{Int}, step::Int)
                return Task(() -> push!(values, step))
            end
            function run_task(task::Task)
                schedule(task)
                wait(task)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "values = Int[]\nfirst = make_step(values, 5)\nsecond = make_step(values, 6)\nlist = [make_step(values, 7)]")
            @test ask_json(send, "evaluate", "a", "run_task(first)\nvalues")["value"] == "[5]"
            # The server gives the code of the function also to a request that names only functions of the language.
            @test ask_json(send, "evaluate", "a", "schedule(list[1])\nwait(list[1])\nvalues")["value"] == "[5, 7]"
            answer = ask_json(send, "evaluate", "a", "push!(values, 0)\nschedule(second)\n1")
            @test (answer["outcome"], answer["reason"]) == ("stopped", "1 task of the request did not end")
            text = replace(text, "push!(values, step)" => "push!(values, 10 * step)")
            newest = set_program!(send, text)
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "run_task(second)\nvalues")["value"] == "[5, 7, 60]"
            ask_json(send, "evaluate", "a", "late = make_step(values, 8)")
            set_program!(send, replace(text, "    return Task(" => "    show = () -> step\n    return Task(", "10 * step" => "show()"))
            answer = ask_json(send, "update", "a")
            # The other tasks ended, and a task that ended holds no function.
            @test answer["code"] == 1 && list_old_values(answer) == [("closure 1 of make_step(Vector{Int}, Int)", 1, ["late.code"])]
        end
    end

    @testset "an update compares the closures of both programs" begin
        text = """
            struct Scale
                factor::Int
            end
            struct Cell
                compute::Function
            end
            function make_cells(scale::Scale, count::Int)
                first = (value::Int) -> value * scale.factor
                second = (value::Int) -> value + count
                return [Cell(first), Cell(second)]
            end
            function make_counter()
                count = 0
                function next(step::Int)::Int
                    count = count + step
                    return count
                end
                return Cell(next)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "cells = make_cells(Scale(3), 10)\ncounter = make_counter()")
            calls = ["cells[1].compute(4)", "cells[2].compute(4)", "counter.compute(1)"]
            ask_values() = [get(ask_json(send, "evaluate", "a", code), "value", "") for code in calls]
            # Give the program another text, and update the instance: `[]`, or what the refused update names.
            function update_program(text)
                newest = set_program!(send, text)
                answer = ask_json(send, "update", "a")
                old_values = list_old_values(answer)
                @test (answer["code"], answer["program"] == newest) == (isempty(old_values) ? 0 : 1, isempty(old_values))
                return old_values
            end
            moved = [("closure $index of make_cells(Scale, Int)", 1, ["cells[$index].compute"]) for index in 1:2]
            @test ask_values() == ["12", "14", "1"]
            # When two closures of a method change together, nothing says which new one is which old one.
            first_change, second_change = "value * scale.factor" => "value * scale.factor + 1", "value + count" => "value - count"
            @test update_program(replace(text, first_change, second_change)) == moved
            # The code of a closure can change, and its variables keep their values, also a shared one.
            text = replace(text, first_change, "count + step" => "count + 10 * step")
            @test update_program(text) == []
            text = replace(text, second_change)
            @test update_program(text) == [] && ask_values() == ["13", "-6", "11"]
            # A comment changes no closure, and a closure behind the others moves none.
            text = replace(text, "        count = count + 10" => "        # The next number.\n        count = count + 10",
                           "    return [Cell(first), Cell(second)]" => "    third = (value::Int) -> value\n    return [Cell(first), Cell(second), Cell(third)]")
            @test update_program(text) == [] && ask_values() == ["13", "-6", "21"]
            # A closure before the others moves them.
            @test update_program(replace(text, "    first = " => "    zero = (value::Int) -> 0\n    first = ")) == moved
            # Two closures that change places.
            first, second = "    first = (value::Int) -> value * scale.factor + 1\n", "    second = (value::Int) -> value - count\n"
            @test contains(text, first * second)
            @test update_program(replace(text, first * second => second * first)) == moved
            # A closure that uses another variable, and a shared variable with another type.
            @test update_program(replace(text, "value - count" => "value - scale.factor")) == moved[2:2]
            @test update_program(replace(text, "count = 0\n" => "count = 0.5\n", "(step::Int)::Int" => "(step::Int)::Float64", "10 * step" => "Float64(step)")) ==
                  [("closure 1 of make_counter()", 1, ["counter.compute"])]
            # A method with an error, or with a call of one, has no closures to compare.
            for (part, wrong, reason) in (("value - count", "value - other", "make_cells(Scale, Int) has an error"),
                                          ("value - count", "value - make_counter().other", "make_cells(Scale, Int) has an error"),
                                          ("value - count", "value - count + length(find_broken())", "make_cells(Scale, Int) can not run, because find_broken() has an error"))
                set_program!(send, replace(text, part => wrong) * "function find_broken()\n    return [other]\nend\n")
                answer = ask_json(send, "update", "a")
                @test (answer["code"], answer["error"]) == (1, "the update can not compare closure 1 of make_cells(Scale, Int), because $reason")
            end
            # A closure that stays holds a struct that changed.
            @test update_program(replace(text, "    factor::Int\n" => "    factor::Int\n    place::Int\n")) ==
                  [("Scale", 1, ["cells[1].compute.scale"])]
            @test ask_values() == ["13", "-6", "31"]
            # The new name of the method is not a new closure.
            set_program!(send, text)
            @test ask_json(send, "rename", "main", "make_cells", "make_pair")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0 && ask_values() == ["13", "-6", "41"]
            @test ask_json(send, "evaluate", "a", "cells[2].compute")["value"] == "closure 2 of make_pair(Scale, Int)"
            # Without a value of a closure, an error in its method does not stop the update.
            wrong = replace(text, "make_cells" => "make_pair", "value - count" => "value - other")
            newest = set_program!(send, wrong)
            @test ask_json(send, "update", "a")["error"] == "the update can not compare closure 1 of make_pair(Scale, Int), because make_pair(Scale, Int) has an error"
            ask_json(send, "forget", "a", "cells")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "counter.compute(1)")["value"] == "51"
        end
    end

    @testset "an update gives a closure only its own new code" begin
        with_instance_server(; program = "function do_nothing()\n    return\nend") do send, server, folder
            for (index, case) in enumerate(CLOSURE_CASES)
                @test (case.title, run_closure_case(send, "case-$index", case)...) == (case.title, case.is_refused, case.answers)
            end
        end
    end

    @testset "a type as a value names the type of now after an update" begin
        text = """
            struct Point
                x::Int
            end
            function make_point()
                return Point(1)
            end
            function hold(value::Any)
                return value
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            check(code) = ask_json(send, "evaluate", "a", code)["value"]
            # The variable `type` is the only place with a type, and then an array and a field below `Any` have one too.
            for (code, question) in ("type = Point\nnothing" => "type === Point", "types = [Point, Int]\nheld = hold((1, Point))\nnothing" => "(type === Point, types[1] === Point, types[2] === Int, held === (1, Point))")
                ask_json(send, "evaluate", "a", code)
                before = check(question)
                @test !contains(before, "false")
                text = replace(text, "struct Point\n" => "struct Point\n    field_$(length(text))::Int\n", "Point(" => "Point(0, ")
                set_program!(send, text)
                @test ask_json(send, "update", "a")["code"] == 0
                @test check(question) == before && check("typeof(make_point()) === type") == "true"
            end
        end
    end

    @testset "a type as a value stays the type of now after each edit of its description, also when an edit before had an error" begin
        text = """
            abstract type Item end
            abstract type Shape <: Item end
            struct Small <: Item
                size::Int
            end
            struct Pair{T} <: Item
                value::T
            end
            function plus(a::Int, b::Int)
                return a + b
            end
            """
        small(type) = "struct Small <: $type\n    size::Int\nend\n"
        make_call(body) = "function (small::Small)(factor::Int)\n    return $body\nend\n"
        make_method(body) = "function plus(a::Int, b::Int, c::Int)\n    return $body\nend\n"
        # The edits of a case, and whether each one but the last has an error.
        cases = [([small("Shape")], false), ([small("Shape"), small("Item")], false), (["struct Pair{T} <: Shape\n    value::T\nend\n"], false),
                 (["abstract type Top end\nabstract type Item <: Top end\n"], false), ([make_call("small.size * factor")], false), ([make_method("a + b + c")], false),
                 ([make_call("small.size * missing_name"), make_call("small.size * factor")], true),
                 ([make_method("a + missing_name"), make_method("a + b + c")], true),
                 ([small("Shape") * make_call("missing_name"), make_call("other_name"), make_call("factor")], true)]
        question = "(small_type === Small, typeof(small) === small_type, types[1] === Small, pair_type === Pair{Int}, plus_type === typeof(plus), item_type === Item)"
        with_instance_server(; program = text) do send, server, folder
            for (number, (edits, has_errors)) in enumerate(cases)
                name = "case-$number"
                @test ask_json(send, "branch", name, "main")["code"] == 0
                ask_json(send, "start", name, name)
                ask_json(send, "evaluate", name, "small = Small(1)\nsmall_type = Small\ntypes = [Small, Int]\npair_type = Pair{Int}\nplus_type = typeof(plus)\nitem_type = Item\nnothing")
                before = ask_json(send, "evaluate", name, question)["value"]
                @test !contains(before, "false")
                for (index, edit) in enumerate(edits)
                    answer = ask_json(send, "set", name; input = edit)
                    @test isempty(answer["errors"]) == (!has_errors || index == length(edits))
                    @test ask_json(send, "update", name)["code"] == 0
                end
                @test ask_json(send, "evaluate", name, question)["value"] == before
                ask_json(send, "stop", name)
            end
        end
    end

    @testset "an update finds what a variable alone can say: a type that is gone, and a function whose code has an error" begin
        text = """
            abstract type Shape end
            struct Box <: Shape
                side::Int
            end
            function find_shape(side::Int)
                if side > 0
                    return Box(side)
                end
                return nothing
            end
            function double(value::Int)
                return 2 * value
            end
            function choose(shape::Union{Nothing,Shape})
                return shape
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "twice = double\nshape = choose(nothing)\nfull = choose(Box(2))\nboxes = Box[]\npairs = Tuple{Int,Box}[]\ncount = 4\nnothing")["code"] == 0
            set_program!(send, replace(text, "2 * value" => "2 * other"))
            @test ask_json(send, "update", "a")["code"] == 0
            for name in ("choose(Union{Nothing,Shape})", "find_shape(Int)", "double(Int)", "Box", "Shape")
                @test ask_json(send, "delete", "main", name)["code"] == 0
            end
            newest = set_program!(send, "function triple(value::Int)\n    return 3 * value\nend\n")
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) ==
                  [("Box", 1, ["full"]), ("Union{Nothing,Shape}", 1, ["shape"]), ("Vector{Box}", 1, ["boxes"]), ("Vector{Tuple{Int,Box}}", 1, ["pairs"]), ("typeof(double)", 1, ["twice"])]
            ask_json(send, "forget", "a", "twice", "full", "boxes", "pairs")
            # Only the server sees that this variable can not stay, and the instance keeps its program.
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Union{Nothing,Shape}", 1, ["shape"])]
            @test ask_json(send, "evaluate", "a", "shape")["value"] == "nothing"
            ask_json(send, "forget", "a", "shape")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "triple(count)")["value"] == "12"
        end
    end

    @testset "an update reads a variable with the struct of the program of now, also when the call of the struct has an error" begin
        make_program(field, body, row_type) = """
            mutable struct Label
                text::String
            end
            mutable struct Row
                size::$row_type
            end
            struct Adder
                $field
            end
            function (adder::Adder)(value::Int)
                return $body
            end
            function hold(value::Any)
                return value
            end
            """
        with_instance_server(; program = make_program("label::Label", "value", "Int")) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "held = hold(Adder(Label(\"a\")))\nnothing")["code"] == 0
            ask_json(send, "forget", "a", "held")
            # The table keeps the entry of the struct with a label, because the call of the new one has an error.
            set_program!(send, make_program("amount::Int", "value + other", "Int"))
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "adder = Adder(12345)\nrow = Row(1)\nnothing")["code"] == 0
            set_program!(send, make_program("amount::Int", "value + other", "Float64"))
            @test list_old_values(ask_json(send, "update", "a")) == [("Row", 1, ["row"])]
            @test ask_json(send, "evaluate", "a", "adder.amount")["value"] == "12345"
        end
    end

    @testset "an instance keeps a closure with a default value, and an update gives it the default value of now" begin
        text = """
            const STEP = 2
            struct Cell
                compute::Function
            end
            function make_cell(limit::Int)
                return Cell((value::Int, step::Int = limit * STEP) -> value + step)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "cell = make_cell(10)")
            ask_values() = [get(ask_json(send, "evaluate", "a", code), "value", "") for code in ("cell.compute(1)", "cell.compute(1, 2)")]
            function update_program(text)
                newest = set_program!(send, text)
                answer = ask_json(send, "update", "a")
                return answer["code"] == 0 && answer["program"] == newest ? "" : list_old_values(answer)
            end
            @test ask_values() == ["21", "3"]
            # The default value is a part of the code of the closure, and not of its value.
            text = replace(text, "limit * STEP" => "limit * STEP + 1")
            @test update_program(text) == "" && ask_values() == ["22", "3"]
            @test update_program(replace(text, "STEP = 2" => "STEP = 3")) == "" && ask_values() == ["32", "3"]
            @test ask_json(send, "rename", "main", "STEP", "WIDTH")["code"] == 0
            @test contains(last(send("show", "main", "make_cell")), "step::Int = limit * WIDTH + 1) -> value + step")
            @test ask_json(send, "update", "a")["code"] == 0 && ask_values() == ["32", "3"]
            text = replace(text, "STEP = 2" => "WIDTH = 3", "* STEP" => "* WIDTH")
            # A default value more, and a closure without one, which takes no call with one value.
            @test update_program(replace(text, "+ 1) -> value + step" => "+ 1, last::Int = 100) -> value + step + last")) == ""
            @test ask_values() == ["132", "103"]
            @test update_program(replace(text, "step::Int = limit * WIDTH + 1) -> value + step" => "step::Int) -> value + step * limit")) == ""
            @test ask_values() == ["", "21"]
        end
    end

    @testset "a variable that a closure shares refuses an update also before it has a value" begin
        text = """
            struct Point
                x::Int
            end
            function make_late(count::Int)
                if count > 0
                    point = Point(count)
                end
                late = function ()
                    point = Point(5)
                    return point.x
                end
                return late
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "late = make_late(0)\nnothing")["code"] == 0
            # The box of the variable has the size of the old struct, and the new code of the closure writes a new struct into it.
            newest = set_program!(send, replace(text, "x::Int" => "x::Int\n    y::Int", "Point(count)" => "Point(count, 0)", "Point(5)" => "Point(5, 0)"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Point", 1, ["late.point"])]
            ask_json(send, "forget", "a", "late")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test ask_json(send, "evaluate", "a", "late = make_late(0)\nlate()")["value"] == "5"
        end
    end

    @testset "the place of an old value behind 100 fields has the first and the last of them" begin
        text = """
            mutable struct Row
                size::Int
            end
            struct Link
                next::Any
            end
            function make_chain(count::Int)
                chain = Link(Row(1))
                for index in 2:count
                    chain = Link(chain)
                end
                return chain
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "chain = make_chain(100)\nnothing")["code"] == 0
            set_program!(send, replace(text, "size::Int" => "size::Float64", "Row(1)" => "Row(1.0)"))
            @test list_old_values(ask_json(send, "update", "a")) == [("Row", 1, ["chain" * ".next" ^ 20 * " ⋯ 60 parts ⋯ " * ".next" ^ 20])]
        end
    end

    @testset "an empty array refuses an update when its elements get another memory" begin
        text = """
            mutable struct Shape
                width::Int
            end
            struct Point
                x::Int
            end
            struct Row
                size::Int
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "shapes = Shape[]\npoints = Point[]\nrows = Row[]\nnothing")["code"] == 0
            # The elements of the first array were addresses and get their fields in the array. Those of the second array change the other way.
            set_program!(send, replace(text, "mutable struct Shape" => "struct Shape", "struct Point" => "mutable struct Point"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Vector{Point}", 1, ["points"]), ("Vector{Shape}", 1, ["shapes"])]
            ask_json(send, "forget", "a", "shapes", "points")
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "push!(rows, Row(3))\nrows[1].size")["value"] == "3"
        end
    end

    @testset "a struct in braces that is gone refuses an update as long as a value has it in its type" begin
        text = """
            struct Card
                size::Int
            end
            struct Box{T}
                count::Int
            end
            struct Holder{T}
                value::T
            end
            function hold(value::Any)
                return value
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "box = Box{Card}(1)\nhidden = hold(Box{Card}(2))\nholder = hold(Holder{Card}(Card(3)))\nother = Box{Int}(4)")["code"] == 0
            @test ask_json(send, "delete", "main", "Card")["code"] == 0
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Box{Card}", 2, ["box", "hidden"]), ("Card", 1, ["holder.value"]), ("Holder{Card}", 1, ["holder"])]
            ask_json(send, "forget", "a", "box", "hidden", "holder")
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_json(send, "evaluate", "a", "hold(other).count")["value"] == "4"
        end
    end

    @testset "an update compares the closures of each kind of method, and the types that a closure has in its name" begin
        text = """
            struct Card
                size::Int
            end
            struct Held{T}
                count::Int
            end
            struct Cell{T}
                compute::Function
                function Cell{T}(value::T) where {T}
                    return new(() -> value)
                end
            end
            function make_reader(value::T) where {T}
                return () -> T
            end
            function make_adder(value::T, count::Int) where {T}
                return (other::Int) -> other + count
            end
            function make_default(count::Int, compute::Function = () -> 40)
                return compute
            end
            function make_keyword(count::Int; step::Int = 2)
                return () -> count + step
            end
            function wrap(value::T) where {T}
                return Held{T}(1)
            end
            function double(value::Int)
                return 2 * value
            end
            function hold(value::Any)
                return value
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_value(code) = (answer = ask_json(send, "evaluate", "a", code); get(answer, "value", answer))
            ask_values() = [ask_value(code) for code in ("reader()", "nested()", "adder(1)", "cell()", "chosen()", "keyword()")]
            old_adder = ("closure 1 of make_adder(Any, Int) where {Card}", 1, ["adder"])
            old_cell = ("closure 1 of Cell{#1}(#1) where {Int}", 1, ["cell"])
            old_keyword = ("closure 1 of make_keyword(Int; step::Int)", 1, ["keyword"])
            ask_json(send, "start", "main", "a")
            ask_value("reader = hold(make_reader(Card(1)))\nnested = hold(make_reader(Held{Card}(1)))\nadder = hold(make_adder(Card(1), 5))\ncell = hold(Cell{Int}(7).compute)")
            ask_value("chosen = hold(make_default(3))\nkeyword = hold(make_keyword(3))\nheld = hold(wrap(double))\nother = hold(make_reader(1))")
            @test ask_values() == ["Card", "Held{Card}", "6", "7", "40", "5"]
            # The closures keep only the type `Card`, so another layout or another name lets them stay. Each one has the code of now.
            newer = replace(text, "size::Int" => "size::Int\n    color::Int", "other + count" => "other + count + 100", "() -> value)" => "() -> [value])", "() -> 40" => "() -> 140",
                "count + step" => "count + step + 100")
            set_program!(send, newer)
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_values() == ["Card", "Held{Card}", "106", "[7]", "140", "105"]
            # Closures with other variables.
            set_program!(send, replace(newer, "other + count + 100" => "other", "() -> [value])" => "() -> 1)", "count + step + 100" => "count"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [old_cell, old_adder, old_keyword]
            # A closure of a method that has one type parameter more now.
            set_program!(send, replace(newer, "count::Int) where {T}" => "count::S) where {T,S<:Int}"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [old_adder]
            set_program!(send, newer)
            @test ask_json(send, "rename", "main", "Card", "Sheet")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_values()[1:2] == ["Sheet", "Held{Sheet}"]
            # A type that is gone.
            for name in ("Sheet", "double(Int)", "make_default", "Cell")
                @test ask_json(send, "delete", "main", name)["code"] == 0
            end
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Held{typeof(double)}", 1, ["held"]), old_cell, ("closure 1 of default make_default(Int)", 1, ["chosen"]),
                  ("closure 1 of make_adder(Any, Int) where {Sheet}", 1, ["adder"]), ("closure 1 of make_reader(Any) where {Held{Sheet}}", 1, ["nested"]),
                  ("closure 1 of make_reader(Any) where {Sheet}", 1, ["reader"])]
            ask_json(send, "forget", "a", "reader", "nested", "adder", "held", "chosen", "cell")
            @test ask_json(send, "update", "a")["code"] == 0
            @test [ask_value("other()"), ask_value("keyword()")] == ["Int64", "105"]
        end
    end

    @testset "an update brings an instance the exact codes of a new line `precompile`, and takes them away with the line" begin
        text = """
            struct Cell{T}
                value::T
            end
            function hide(value::Any)::Any
                return value
            end
            function write_value(cell::Cell{T}) where {T}
                return string("<", cell.value, ">")
            end
            function write_all(cells::Vector{Any})
                text = ""
                for cell in cells
                    text = string(text, write_value(cell))
                end
                return text
            end
            """
        with_instance_server(; program = text) do send, server, folder
            update_and_ask() = (@test ask_json(send, "update", "a")["code"] == 0; ask_json(send, "evaluate", "a", "write_all(cells)")["value"])
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "cells = Any[Cell{Int}(1), Cell{Any}(2), Cell{String}(\"three\")]\nwrite_all(cells)")["value"] == "\"<1><2><three>\""
            line = "precompile(write_value, (Cell{Int},))\n"
            set_program!(send, line * "precompile(write_value, (Cell{Any},))\n")
            @test update_and_ask() == "\"<1><2><three>\""
            # An edit of the method changes the general code and the exact codes.
            set_program!(send, "function write_value(cell::Cell{T}) where {T}\n    return string(\"[\", cell.value, \"]\")\nend\n")
            @test update_and_ask() == "\"[1][2][three]\""
            # A method that wins for some of the types takes the calls away from the exact code.
            set_program!(send, "function write_value(cell::Cell{Int})\n    return \"one number\"\nend\n")
            @test update_and_ask() == "\"one number[2][three]\""
            @test ask_json(send, "delete", "main", "write_value(Cell{Int})")["code"] == 0
            @test ask_json(send, "delete", "main", "precompile(write_value, Cell{Int})")["code"] == 0
            @test update_and_ask() == "\"[1][2][three]\""
        end
    end

    @testset "an address that C keeps refuses an update only when its value can not stay" begin
        text = """
            mutable struct Row
                size::Int
            end
            mutable struct Table
                row::Row
            end
            struct Mark
                place::Int
            end
            function make_table()
                return Table(Row(1))
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "table = make_table()\nfix_address!(table)\nnothing")["code"] == 0
            @test ask_json(send, "forget", "a", "table")["code"] == 0
            text = replace(text, "place::Int" => "place::Float64")
            set_program!(send, text)
            @test ask_json(send, "update", "a")["code"] == 0
            set_program!(send, replace(text, "size::Int" => "size::Int\n    width::Int", "Row(1)" => "Row(1, 2)"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Row", 1, ["an address that C keeps: Table.row"])]
        end
        # An address in a variable keeps the array that has it, and the array has no other name.
        text = text * """
            const LIBC = "libc.so.6"
            function get_address(marks::Vector{Mark})
                return ccall((:memmove, LIBC), Ptr{Mark}, (Ptr{Mark}, Ptr{Mark}, Int), marks, marks, 0)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "address = get_address([Mark(1.0), Mark(2.0)])\nnothing")["code"] == 0
            set_program!(send, replace(text, "place::Float64" => "place::Int"))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("Vector{Mark}", 1, ["a word of address"])]
        end
    end

    @testset "a request can have closures, and a variable keeps one over later requests and updates" begin
        text = """
            const LIMIT = 100
            struct Cell
                compute::Function
            end
            function double(value::Int)
                return 2 * value
            end
            function keep(f::Function, values::Vector{Int})
                kept = Int[]
                for value in values
                    is_kept = f(value)
                    if is_kept isa Bool && is_kept
                        push!(kept, value)
                    end
                end
                return kept
            end
            function visit(f::Function, values::Vector{Int})
                for value in values
                    f(value)
                end
            end
            function add_cell!(cells::Vector{Cell}, f::Function)
                push!(cells, Cell(f))
                return length(cells)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_value(code) = (answer = ask_json(send, "evaluate", "a", code); get(answer, "value", answer))
            ask_errors(code) = [error["message"] for error in ask_json(send, "evaluate", "a", code)["errors"]]
            ask_json(send, "start", "main", "a")
            ask_value("values = [3, 1, 4, 1, 5]\nlimit = 2")
            @test ask_value("keep((x::Int) -> x > limit, values)") == "[3, 4, 5]"
            @test ask_value("keep(values) do x::Int\n    return x < limit\nend") == "[1, 1]"
            # A variable that the request shares with a closure is one that it gives back, also when only the closure assigns it.
            @test ask_value("total = 0\nvisit(values) do value::Int\n    total = total + value\nend\ntotal") == "14"
            answer = ask_json(send, "evaluate", "a", "visit(values) do value::Int\n    total = total + value\nend")
            @test (answer["outcome"], answer["changed"], ask_value("total")) == ("passed", ["total"], "28")
            # A closure keeps the value that a variable has now.
            @test ask_value("add = (x::Int) -> x + limit") == "closure 1 of a request"
            @test ask_value("limit = 10\nadd(1)") == "3"
            @test ask_value("twice = (x::Int) -> add(add(x))\ntwice(1)") == "5" && ask_value("twice(1)") == "5"
            # The box of a shared variable stays with the closure. The variable of the instance has the value of the end of the request.
            @test ask_value("count = 0\nstep = () -> begin\n    count = count + 1\n    return count\nend\nstep()\nstep()\ncount") == "2"
            @test (ask_value("step()"), ask_value("step()"), ask_value("count")) == ("3", "4", "2")
            # A local function is a variable of the instance, and a later request can define it again.
            ask_value("function grow(x::Int)\n    return x + 1\nend")
            @test ask_value("grow(1)") == "2"
            @test ask_value("function grow(x::Int)::Int\n    if x > 100\n        return x\n    end\n    return grow(3 * x)\nend\ngrow(5)") == "135"
            @test ask_value("grow(200)") == "200"
            # A closure that uses a closure of an older request holds the text of both, so a long chain has an end, and the last good one still works.
            ask_value("next_0 = (x::Int) -> x")
            chain = [ask_json(send, "evaluate", "a", "next_$index = (x::Int) -> next_$(index - 1)(x) + 1") for index in 1:16]
            last_good = findlast(answer -> answer["code"] == 0, chain)
            @test 8 <= last_good < 16 && ask_value("next_$last_good(1)") == string(last_good + 1)
            @test chain[last_good+1]["errors"][1]["message"] ==
                  "the text of the request and of the older requests whose closures it uses is too long for a closure; write a function in the program"
            # Closures of many requests in one place of an open type.
            ask_value("cells = Cell[]")
            @test [ask_value("add_cell!(cells, $code)") for code in ("(x::Int) -> double(x)", "(x::Int) -> x + limit", "double", "(x::Int) -> \"{(, x\"")] == ["1", "2", "3", "4"]
            ask_cells() = [ask_value("cells[$index].compute(4)") for index in 1:4]
            @test ask_cells() == ["8", "14", "8", "\"{(, x\""]
            # The errors of a closure, and the fault of one.
            @test ask_errors("keep((x::Int) -> other, values)") == ["there is no variable or constant other"]
            @test ask_errors("keep(values) do x::Int\n    size::Int = 2\n    size = \"a\"\n    return true\nend") == ["size is Int, the value gives String"]
            @test ask_json(send, "evaluate", "a", "visit((x::Int) -> error(\"no\"), values)")["reason"] == "no"
            # An update gives each closure the code of the newer program.
            set_program!(send, replace(text, "2 * value" => "20 * value"))
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_cells() == ["80", "14", "80", "\"{(, x\""] && ask_value("twice(1) + step() + grow(5)") == "145"
            set_program!(send, replace(text, "2 * value" => "2 * other"))
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["error"]) ==
                  (1, "the update can not compare closure 1 of a request, because the request calls double(Int), which can not run")
            @test ask_cells() == ["80", "14", "80", "\"{(, x\""]
            # A closure whose text has an error in the newer program is old.
            @test ask_json(send, "delete", "main", "double(Int)")["code"] == 0
            answer = ask_json(send, "update", "a")
            @test list_old_values(answer) == [("closure 1 of a request", 1, ["cells[1].compute"]), ("typeof(double)", 1, ["cells[3].compute"])]
            ask_json(send, "forget", "a", "cells")
            @test ask_json(send, "update", "a")["code"] == 0 && ask_value("twice(1) + step() + grow(5)") == "146"
            # The default value of an argument and of a keyword reads a variable of the instance, also one with the name of a function or of a constant of the program.
            ask_value("keep = 40\nLIMIT = 7")
            @test [ask_value("((x::Int$sign size = $name) -> x + size)(1)") for sign in (",", ";") for name in ("limit", "keep", "LIMIT")] == ["11", "41", "8", "11", "41", "8"]
            @test ask_value("((x::Int; limit = 2) -> x + limit)(1) + limit") == "13"
        end
    end

    @testset "a function that a value of an instance holds has the code of the program of now" begin
        text = """
            abstract type Holder end
            struct Cell <: Holder
                compute::Function
            end
            struct Link <: Holder
                action::Union{Nothing, Function}
            end
            function double(value::Int)
                return 2 * value
            end
            function triple(value::Int)
                return 3 * value
            end
            function call(f::Function, value::Int)
                return f(value)
            end
            function call_holder(holder::Holder, value::Int)
                if holder isa Cell
                    return holder.compute(value)
                end
                return nothing
            end
            function make_cell()
                return Cell(double)
            end
            function make_holder(value::Int)::Holder
                if value > 1
                    return Cell(double)
                end
                return Link(double)
            end
            function make_link()
                return Link(double)
            end
            function make_any(value::Any)
                return value
            end
            function call_any(value::Any, count::Int)
                if value isa Function
                    return value(count)
                end
                return nothing
            end
            function make_mixed(value::Function)::Tuple{Int,Function}
                return (1, value)
            end
            function make_row(value::Function)::@NamedTuple{name::Int,action::Function}
                return (name = 1, action = value)
            end
            function call_action(value::NamedTuple, count::Int)
                if value isa @NamedTuple{name::Int,action::Function}
                    return value.action(count)
                end
                return nothing
            end
            function call_second(value::Any, count::Int)
                if value isa Tuple{Int,Function}
                    return value[2](count)
                end
                return nothing
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_value(code) = (answer = ask_json(send, "evaluate", "a", code); get(answer, "value", answer))
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "cell = make_cell()\nother = Cell(triple)\nactions = Function[]\npush!(actions, double)\npush!(actions, triple)\nholder = make_holder(2)\n" *
                                            "link = make_link()\nvalue = make_any(double)\ntwice = double\ncount = 4\n" *
                                            "pair = (1, double)\nmixed = make_mixed(double)\npairs = Any[]\npush!(pairs, (1, double))\n" *
                                            "table = (name = 1, action = double)\ntables = NamedTuple[]\npush!(tables, make_row(double))")
            # The request says nothing about the function in a field, in an array, below an abstract type, in a union, in a tuple or in `Any`.
            calls = ["cell.compute(4)", "other.compute(4)", "actions[1](4)", "actions[2](4)", "call(actions[2], 4)", "call_holder(holder, 4)", "call_any(value, 4)",
                     "call_any(link.action, 4)", "twice(4)", "pair[2](4)", "mixed[2](4)", "call_second(pairs[1], 4)", "call_second(mixed, 4)",
                     "table.action(4)", "call_action(tables[1], 4)"]
            @test ask_value.(calls) == ["8", "12", "8", "12", "12", "8", "8", "8", "8", "8", "8", "8", "8", "8", "8"]
            set_program!(send, replace(text, "2 * value" => "20 * value", "3 * value" => "30 * value"))
            @test ask_json(send, "update", "a")["code"] == 0
            @test ask_value.(calls) == ["80", "120", "80", "120", "120", "80", "80", "80", "80", "80", "80", "80", "80", "80", "80"]
            # A function with an error stops each request that can call it, and no other one.
            set_program!(send, replace(text, "3 * value" => "3 * other"))
            @test ask_json(send, "update", "a")["code"] == 0
            answer = ask_json(send, "evaluate", "a", "cell.compute(4)")
            @test (answer["code"], answer["error"]) == (1, "a variable of the request can hold typeof(triple), and triple(Int) has an error")
            @test ask_value("count + 1") == "5" && ask_value("twice(4)") == "8"
            # A function that is gone refuses the update as long as a value holds it.
            @test ask_json(send, "delete", "main", "triple(Int)")["code"] == 0
            newest = set_program!(send, replace(text, "function triple(value::Int)\n    return 3 * value\nend\n" => ""))
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 1 && list_old_values(answer) == [("typeof(triple)", 2, ["actions[2]", "other.compute"])]
            ask_json(send, "forget", "a", "other", "actions")
            answer = ask_json(send, "update", "a")
            @test (answer["code"], answer["program"]) == (0, newest)
            @test all(==("8"), ask_value.(filter(!contains(r"other|actions"), calls)))
        end
    end

    @testset "a struct that is a function has the methods of the program of now, also when its first method is new" begin
        text = """
            abstract type Test end
            struct AtLeast <: Test
                bound::Int
            end
            struct Below <: Test
                bound::Int
            end
            function (below::Below)(value::Int)
                return value < below.bound
            end
            function call(test, value::Int)
                return test(value)
            end
            function make_pair(test::AtLeast)::Tuple{Int,Union{Nothing,AtLeast}}
                return (1, test)
            end
            """
        method = "function (limit::AtLeast)(value::Int)\n    return value >= limit.bound\nend\n"
        with_instance_server(; program = text) do send, server, folder
            ask_value(code) = (answer = ask_json(send, "evaluate", "a", code); get(answer, "value", answer))
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "limit = AtLeast(3)\nbelow = Below(3)\ntests = Any[]\npush!(tests, limit)\npush!(tests, below)\nown = Test[]\npush!(own, limit)\npush!(own, below)\npair = make_pair(limit)")["code"] == 0
            calls = ["below(3)", "tests[2](3)", "own[2](3)", "call(below, 2)"]
            @test ask_value.(calls) == ["false", "false", "false", "true"]
            answer = ask_json(send, "evaluate", "a", "limit(3)")
            @test answer["code"] == 1 && contains(string(answer), "a call needs a function, limit gives AtLeast")
            # The first call after each update goes through a place of an open type. The code of this request does not name the struct.
            limit_calls = ["tests[1](3)", "call(own[1], 3)", "call(pair[2], 3)", "limit(3)", "call(limit, 3)", "own[1](3)"]
            is_refused(call) = ask_json(send, "evaluate", "a", call)["code"] == 1
            @test all(is_refused, limit_calls)
            set_program!(send, text * method)
            answer = ask_json(send, "update", "a")
            @test answer["code"] == 0 && "(::AtLeast)(Int)" in answer["changed"]
            @test ask_value.(limit_calls) == fill("true", 6) && ask_value.(calls) == ["false", "false", "false", "true"]
            for call in limit_calls
                # Each call is the first one of a new version of the method, and then of a program without it.
                set_program!(send, text * replace(method, ">=" => ">"))
                @test ask_json(send, "update", "a")["code"] == 0 && ask_value(call) == "false"
                set_program!(send, text * replace(method, "value >=" => "value + 1 >"))
                @test ask_json(send, "update", "a")["code"] == 0 && ask_value(call) == "true"
                @test ask_json(send, "delete", "main", "(::AtLeast)(Int)")["code"] == 0
                @test ask_json(send, "update", "a")["code"] == 0 && is_refused(call)
                set_program!(send, text * method)
                @test ask_json(send, "update", "a")["code"] == 0 && ask_value(call) == "true"
            end
            # A method with an error stops each request that can call it, and no other one.
            set_program!(send, text * replace(method, "limit.bound" => "other"))
            @test ask_json(send, "update", "a")["code"] == 0
            answer = ask_json(send, "evaluate", "a", "tests[1](3)")
            @test (answer["code"], answer["error"]) == (1, "a variable of the request can hold AtLeast, and (::AtLeast)(Int) has an error")
            @test ask_value("limit.bound") == "3" && ask_value("below(2)") == "true"
        end
    end

    @testset "a request that reaches a function with an error names it, and the instance stays" begin
        text = """
            struct Item
                price::Int
            end
            struct Scale
                factor::Int
            end
            function (scale::Scale)(value::Int)::Int
                return missing_factor(value)
            end
            function compute_total(items::Vector{Item})::Int
                return sum_prices(items)
            end
            function compute_double(items::Vector{Item})::Int
                return 2 * compute_total(items)
            end
            function get_price(item::Any)::Int
                return 1
            end
            function get_price(item::Item)::Int
                return item.cost
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "error", answer))
            evaluate(code) = describe(ask_json(send, "evaluate", "a", code))
            @test evaluate("items = [Item(2)]\nthings = Any[Item(2), 3]") == "Any[Item(2), 3]"
            total = "the request can not run, because compute_total(Vector{Item}) has an error"
            # The function gives its result type, so the call itself has no error. It can also stand in a function or in a closure of the request.
            @test all(==(total), evaluate.(["compute_total(items)", "count = compute_total(items)", "compute_double(items)", "[compute_double(items)]",
                                            "function (value::Int)\n    return value + compute_total(items)\nend"]))
            @test evaluate("get_price(things[1])") == "the request can not run, because get_price(Item) has an error"
            # A closure of a request is no caller of the program. The second request has a variable that can hold a function, so it looks at each error too.
            @test evaluate("actions = Function[]\npush!(actions, function (value::Int)\n    return value + length(items)\nend)\nactions[1](1)") == "2"
            @test evaluate("(actions[1](1), compute_total(items))") == total
            # The description of a struct has the code of its call.
            @test all(==("the request can not run, because (::Scale)(Int) has an error"), evaluate.(["scale = Scale(2)", "Any[Scale(2)]", "Scale(2)(3)"]))
            @test evaluate("length(items)") == "1"
            set_program!(send, replace(text, "sum_prices(items)" => "length(items)", "missing_factor(value)" => "scale.factor * value", "item.cost" => "item.price"))
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate.(["compute_double(items)", "get_price(things[1])", "scale = Scale(2)", "scale(3)"]) == ["2", "2", "Scale(2)", "6"]
        end
    end

    # The program needs the code of `weigh` for `Box{Int}` only. The values of a request can need another code, or the general one.
    @testset "a request that reaches the code of a method with a type parameter names the error of the method, method $head" for head in ("weigh(box::Box)::Int", "weigh(box::Box{T})::Int where {T}")
        text = """
            struct Box{T}
                item::T
            end
            function open_box(item)::Any
                return Box(item)
            end
            function $head
                return missing_call(1)
            end
            function carry(box::Box{Int})::Int
                return weigh(box)
            end
            """
        with_instance_server(; program = text) do send, server, folder
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "error", answer))
            evaluate(code) = describe(ask_json(send, "evaluate", "a", code))
            for code in ("weigh(Box(2))", "weigh(open_box(2))", "weigh(Box(\"a\"))", "weigh(open_box(\"a\"))", "carry(Box(2))", "Any[weigh(Box(\"a\"))]", "weigh(Box(Box(2)))")
                @test (code, startswith(string(evaluate(code)), "the request can not run, because weigh(")) == (code, true)
            end
            @test evaluate("Box(2)") == "Box{Int64}(2)"
            set_program!(send, replace(text, "missing_call(1)" => "1"))
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate.(["weigh(open_box(2))", "weigh(Box(\"a\"))", "carry(Box(2))"]) == ["1", "1", "1"]
        end
    end

    @testset "the print of an instance names each type as the program names it now" begin
        with_instance_server(; program = OPEN_PLACES_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            @test ask_json(send, "evaluate", "a", "shape = make_round(1)")["value"] == "Round(1)"
            @test ask_json(send, "rename", "main", "Round", "Circle")["code"] == 0
            @test ask_json(send, "rename", "main", "Shape", "Form")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0
            answers = [ask_json(send, "evaluate", "a", code) for code in ("shape", "forms = Form[]\npush!(forms, shape)\nforms", "typeof(shape)")]
            @test [get(answer, "value", answer) for answer in answers] == ["Circle(1)", "Form[Circle(1)]", "Circle"]
            # A text that the code of a request makes has the name of now too, also when no request names the type.
            @test ask_json(send, "rename", "main", "Circle", "Disk")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0
            answers = [ask_json(send, "evaluate", "a", code) for code in ("repr(forms)", "forms", "string(typeof(shape))")]
            @test [get(answer, "value", answer) for answer in answers] == [repr("Form[Disk(1)]"), "Form[Disk(1)]", repr("Disk")]
        end
    end

    @testset "a name of a keyword, a field or a symbol in a request is no use of a constant or a function with this name" begin
        program = """
            const width = 3
            struct Size
                width::Int
                compute::Function
            end
            mutable struct Cell
                width::Int
            end
            function compute(number::Int)::Int
                return number * 2
            end
            function apply(action::Function, number::Int)
                return action(number)
            end
            function keep(number::Int)::Int
                return number
            end
            function get_width(; width::Int = 1, compute::Function = keep)::Int
                return compute(width)
            end
            """
        codes = ["get_width(; width = width)", "get_width(; width)", "get_width(; compute = compute, width = 4)", "get_width(; compute, width)", "get_width(; width = width) + width",
                 "get_width(width = width)", "get_width(width = 4) + width", "get_width(width = width, compute = compute) + compute(1)",
                 "(; width = width)", "(; width, height = width)", "(width = 4, height = width)", "(; width).width + width", "(; Cell(5).width).width + width", "Size(width, compute).width + width",
                 "Size(1, compute).compute(width) + compute(1)", "(width, :width, compute(1), :compute)", "getfield(Cell(5), :width) + width", "\"\$(get_width(; width)) \$width \$(Cell(6).width)\"",
                 "apply(width -> width + 1, width)", "apply(number -> get_width(; width = number) + width, 5)", "(width = width,) isa @NamedTuple{width::Int}", "(Size = Size(1, compute),) isa @NamedTuple{Size::Size}", "Tuple{Size,Vector{Size}} == Tuple{Size,Vector{Size}}", "Any[width, (width = width,), :width][3]"]
        with_instance_server() do send, server, folder
            functions = join("function use_$index()\n return $code\nend\n" for (index, code) in enumerate(codes))
            @test ask_json(send, "set", "main"; input = program * functions)["errors"] == []
            send("start", "main", "a")
            for (index, code) in enumerate(codes)
                in_program, in_request = ask_json(send, "evaluate", "a", "use_$index()"), ask_json(send, "evaluate", "a", code)
                @test (code, get(in_request, "value", in_request)) == (code, get(in_program, "value", "no value"))
            end
            @test ask_json(send, "evaluate", "a", "cell = Cell(1)\ncell.width = width\ncell.width")["value"] == "3"
            @test ask_json(send, "evaluate", "a", "get_width(;\n  width = width,\n  height = width)")["errors"] == [Dict("line" => 1, "message" => "get_width() has no keyword height")]
        end
    end

    # The code of these requests names no type, so the instance has the names of the fields from another request or because the store knows the struct.
    @testset "a request finds a field by its name in a value that an earlier request made, with the names of now" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
                weight::Int
            end
            struct Label
                text::String
                size::Float64
            end
            mutable struct Holder
                item::Shape
            end
            mutable struct Basket
                item::Any
            end
            function make_value(kind::Int)::Any
                if kind == 1
                    return Box(2, 3)
                elseif kind == 2
                    return Label("a", 1.5)
                elseif kind == 3
                    return [1, 2]
                elseif kind == 4
                    return Holder(Box(4, 5))
                elseif kind == 5
                    return DomainError(-1, "far")
                end
                return 7
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            describe(answer) = get(answer, "value", get(answer, "reason", answer))
            evaluate(codes...) = [describe(ask_json(send, "evaluate", "a", code)) for code in codes]
            evaluate(("value$kind = make_value($kind)" for kind in 1:6)...)
            # `DomainError` is a struct of the language, and no request before this one looks for a field by its name.
            @test evaluate("value5.msg", "value5.size") == ["\"far\"", "a value of DomainError has no field size"]
            sizes = ["value1.size", "value2.size", "value3.size", "value4.size", "value6.size", "value1.size === 2"]
            @test evaluate(sizes...) == ["2", "1.5", "the language does not have the field size of Vector{Int64}", "a value of Holder has no field size",
                                         "a value of Int64 has no field size", "true"]
            @test evaluate("value4.item = value1\nvalue4.item.weight", "value4.item = value2", "value4") ==
                  ["3", "no method changes a value of Label into Shape", "Holder(Box(2, 3))"]
            # The new name reaches the value that the instance has, and so does a new abstract type above its struct.
            @test ask_json(send, "rename", "main", "Box.size", "width")["code"] == 0
            @test first(send("set", "main"; input = "struct Label <: Shape\n    text::String\n    size::Float64\nend")) == 0
            @test evaluate("value1.size") == ["2"]
            @test ask_json(send, "update", "a")["code"] == 0
            @test evaluate("value1.size", "value2.size", "value1.width", "value4.item.width", "value4.item = value2\nvalue4.item") ==
                  ["a value of Box has no field size", "1.5", "2", "2", "Label(\"a\", 1.5)"]
        end
    end

    @testset "a broken `provides` in a request names the struct of its value as the program names it now" begin
        program = """
            struct Mark
                place::Int
                notes::Vector{String}
            end
            function make_mark(place::Int)
                provides(mark -> mark.place < 3)
                return Mark(place, ["far"])
            end
            """
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            answer = ask_json(send, "evaluate", "a", "make_mark(5)")
            @test (answer["code"], answer["outcome"]) == (1, "stopped") && endswith(answer["reason"], "with mark = Mark(5, [\"far\"])")
            @test answer["exception"] == "ConditionError" && ask_json(send, "evaluate", "a", "throw(Mark(5, String[]))")["exception"] == "Mark"
            @test ask_json(send, "rename", "main", "Mark", "Spot")["code"] == 0
            @test ask_json(send, "update", "a")["code"] == 0
            answer = ask_json(send, "evaluate", "a", "make_mark(5)")
            @test (answer["code"], answer["outcome"]) == (1, "stopped") && endswith(answer["reason"], "with mark = Spot(5, [\"far\"])")
            @test ask_json(send, "evaluate", "a", "throw(Mark(5, String[]))")["code"] == 1 && ask_json(send, "evaluate", "a", "throw(Spot(5, String[]))")["exception"] == "Spot"
        end
    end

    @testset "a request checks the condition of a struct, also for its own steps" begin
        program = """
            mutable struct List
                items::Vector{Int}
                count::Int
            end
            maintains(List, list -> list.count <= length(list.items))
            function make_list()
                return List([1, 2], 2)
            end
            function add_wrong!(list::List)
                list.count = list.count + 1
                return list.count
            end
            """
        reason(breaker, value) = "$breaker broke `list.count <= length(list.items)` of `List`, with list = List($value)"
        with_instance_server(; program) do send, server, folder
            ask_json(send, "start", "main", "a")
            evaluate(text) = (answer = ask_json(send, "evaluate", "a", text); (answer["code"], get(answer, "value", nothing), get(answer, "reason", nothing)))
            @test evaluate("list = make_list()\nlist.count = 1\npush!(list.items, 3)\nlist.count = 3\nlist.count") == (0, "3", nothing)
            @test evaluate("add_wrong!(list)") == (1, nothing, reason("`add_wrong!(List)`", "[1, 2, 3], 4"))
            # A request that ends with a fault changes no variable.
            @test evaluate("list.count") == (0, "3", nothing)
            @test evaluate("list.count = 4") == (1, nothing, reason("the request", "[1, 2, 3], 4"))
            @test evaluate("pop!(list.items)") == (1, nothing, reason("the request", "[1, 2], 3"))
            @test evaluate("drop = () -> pop!(list.items)\ndrop()\n1") == (1, nothing, reason("the request", "[1, 2], 3"))
            @test evaluate("List([1], 2)") == (1, nothing, reason("the request", "[1], 2"))
            @test evaluate("other = make_list()\ntext = \"no\"\ntry\n    add_wrong!(other)\ncatch exception\n    if exception isa ConditionError\n        text = \"caught\"\n    end\nend\ntext") ==
                  (0, "\"caught\"", nothing)
            @test ask_json(send, "delete", "main", "maintains(List)")["code"] == 0 && ask_json(send, "update", "a")["code"] == 0
            @test evaluate("list.count = 4\nlist.count") == (0, "4", nothing)
        end
    end

    @testset "a value of a changed struct that no variable holds stays where no search reads it" begin
        with_instance_server(; program = PLACES_PROGRAM) do send, server, folder
            ask_json(send, "start", "main", "a")
            # Values follow the old box on its page, so a walk with the size of the new box reads a wrong value.
            ask_json(send, "evaluate", "a", "old = Box(Point(1))\nshelf = make_shelf(3)\n1")
            ask_json(send, "forget", "a", "old")
            @test first(send("set", "main"; input = replace(PLACES_PROGRAM, "    point::Point\n" => "    point::Point\n    size::Int\n"))) == 0
            @test ask_json(send, "update", "a")["code"] == 0
            code = "boxes = Box[]\nfor index in 1:2000\n    push!(boxes, Box(Point(index), index))\nend\nlength(boxes) + length(shelf.points)"
            answer = ask_json(send, "evaluate", "a", code)
            @test (answer["code"], answer["value"]) == (0, "2003")
        end
    end

    @testset "collect keeps the program of each instance, and waits for an instance that runs a request" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            ask_json(send, "evaluate", "a", "table = make_table(2)")
            program = only(ask_json(send, "instances")["instances"])["program"]
            @test first(send("set", "main"; input = replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 5)"))) == 0
            @test ask_json(send, "collect")["code"] == 0
            state = only(ask_json(send, "instances")["instances"])
            @test (state["program"], [variable["type"] for variable in state["variables"]]) == (program, ["BranchProgram", "Table"])
            @test ask_json(send, "evaluate", "a", "length(table.rows)")["value"] == "2"
            ask_json(send, "start", "main", "b")
            long = @async ask_json(send, "evaluate", "b", make_wait_code(folder))
            @test has_started(folder)
            answer = ask_json(send, "collect")
            @test (answer["code"], answer["error"]) == (1, "the instance b runs a request, and `collect` must keep its program; try again later")
            end_wait(folder)
            @test fetch(long)["outcome"] == "passed"
            @test ask_json(send, "collect")["code"] == 0
            programs = [entry["program"] for entry in ask_json(send, "instances")["instances"]]
            @test programs[1] == program && programs[2] > program
        end
    end

    @testset "an instance ends after its pause and with the server" begin
        with_instance_server(; GIULIA_INSTANCE_PAUSE = "3") do send, server, folder
            ask_json(send, "start", "main", "a")
            process = only(list_instance_processes(server))
            # A copy has no pause, so it stays, and a copy that ends in another way loses its socket file too.
            copies = [ask_json(send, "copy-instance", "a", name)["process"] for name in ("b", "c")]
            @test wait_until(() -> !isdir("/proc/$process") && !ispath(joinpath(folder, "instances", "a")))
            sleep(1.5)
            @test [(entry["name"], entry["process"]) for entry in ask_json(send, "instances")["instances"]] == [("b", copies[1]), ("c", copies[2])]
            @test ccall(:kill, Cint, (Cint, Cint), copies[2], 9) == 0
            @test wait_until(() -> !ispath(joinpath(folder, "instances", "c")))
            @test ask_json(send, "copy-instance", "b", "c")["copy_of"] == "b"
            @test ask_json(send, "stop", "b")["stopped"] == "b"
            @test wait_until(() -> !ispath(joinpath(folder, "instances", "b")))
            @test ask_json(send, "evaluate", "c", "1 + 1")["value"] == "2"
            # The pause belongs to the place, so the process that was the copy ends now, and the other one stays.
            process = ask_json(send, "start", "main", "d")["process"]
            copy = ask_json(send, "copy-instance", "d", "e")["process"]
            @test ask_json(send, "exchange-instances", "d", "e")["process"] == copy
            @test wait_until(() -> !ispath(joinpath(folder, "instances", "d")))
            @test [(entry["name"], entry["process"]) for entry in ask_json(send, "instances")["instances"]] == [("c", ask_json(send, "stop", "c")["process"]), ("e", process)]
        end
        processes = Int[]
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "main", "b"), ask_json(send, "copy-instance", "a", "c")
            append!(processes, list_instance_processes(server))
        end
        @test length(processes) == 3
        @test wait_until(() -> !any(process -> isdir("/proc/$process"), processes))
    end
end
