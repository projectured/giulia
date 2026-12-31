# The check before an update in the run process: how many values can not stay in the newer program, and the ways to the first of them, for each place where a value can be.

load_helpers("InstanceRequest")

# Each place where a value can be: `Label` can change and has an address, `Point` lies in what holds it, and `Mark` has no data, so it is a constant.
const OLD_VALUE_PROGRAM = """
    mutable struct Label
        text::String
    end
    struct Point
        x::Int
    end
    struct Mark
    end
    struct Pair2
        first::Point
        second::Point
    end
    abstract type Shape end
    struct Box <: Shape
        side::Int
    end
    struct Dot <: Shape
        side::Int
    end
    # Places that hold a tuple with its types.
    mutable struct Frame
        one::Union{Nothing,Tuple{Shape}}
        many::Tuple{Vararg{Shape}}
        either::Union{Tuple{Shape,Any},Tuple{Any,Shape}}
    end
    mutable struct Holder
        item::Any
        shape::Union{Nothing,Shape}
        point::Point
        compute::Function
    end
    mutable struct Node
        links::Vector{Node}
        label::Any
        is_seen::Bool
    end
    mutable struct Slot
        text::String
        label::Any
        shape::Shape
        type::DataType
        function Slot(text::String)
            return new(text)
        end
    end
    # The last field of the text stands first in memory.
    mutable struct Sorted{T}
        item::T
        label::Any
    end
    mutable struct Chain
        next::Union{Nothing,Chain}
        label::Any
    end
    const CURRENT = ScopedValue{Any}(nothing)
    function double(value::Int)
        return 2 * value
    end
    function make_holder(item::Any)
        return Holder(item, nothing, Point(0), double)
    end
    function make_frame()
        return Frame(nothing, (), (1, Dot(1)))
    end
    function make_reader(label::Label)
        return () -> label.text
    end
    function make_counter(label::Label)
        function set!(text::String)
            label = Label(text)
            return label.text
        end
        return set!
    end
    function make_labels(count::Int)
        labels = Label[]
        for index in 1:count
            push!(labels, Label("a"))
        end
        return labels
    end
    function make_weak()
        return WeakRef(Label("weak"))
    end
    function make_chain(count::Int)
        chain = Chain(nothing, Label("end"))
        for index in 1:count
            chain = Chain(chain, nothing)
        end
        return chain
    end
    # Nodes with random links. Every third node has a label, and some nodes share one.
    function make_nodes(count::Int, seed::Int)
        nodes = Node[]
        state = seed
        for index in 1:count
            push!(nodes, Node(Node[], nothing, false))
            if rem(index, 3) == 0
                nodes[index].label = Label("n")
            elseif rem(index, 7) == 0 && index > 3
                nodes[index].label = nodes[index - rem(index, 3)].label
            end
        end
        for index in 1:count
            for link in 1:2
                state = rem(state * 1103515245 + 12345, 2147483648)
                push!(nodes[index].links, nodes[rem(div(state, 64), count) + 1])
            end
        end
        return nodes[1]
    end
    function add_labels!(labels::Vector{Label}, node::Node)
        waiting = [node]
        node.is_seen = true
        while length(waiting) > 0
            node = pop!(waiting)
            label = node.label
            if label isa Label
                is_new = true
                for other in labels
                    if other === label
                        is_new = false
                    end
                end
                if is_new
                    push!(labels, label)
                end
            end
            for link in node.links
                if !link.is_seen
                    link.is_seen = true
                    push!(waiting, link)
                end
            end
        end
        return labels
    end
    function count_labels(node::Node)
        return length(add_labels!(Label[], node))
    end
    const RUN_PROCESS = ""
    function send_old_values()
        return ccall((:giulia_send_old_values, RUN_PROCESS), Int, ())
    end
    @noinline function wait_with_label(condition::Base.Condition, text::String)
        label = Label(text)
        wait(condition)
        return label.text
    end
    function check_task()
        condition = Base.Condition()
        task = @async wait_with_label(condition, "on a stack")
        yield()
        size = send_old_values()
        notify(condition)
        wait(task)
        return size
    end
    function check_new_task()
        label = Label("in a function")
        task = @async label.text
        size = send_old_values()
        wait(task)
        return size
    end
    @noinline function check_with(label::Label)
        return with(send_old_values, CURRENT => label)
    end
    # Three `with`s that give a constant: in the function that runs, in the function that waits for a task, and in a task that waits.
    function check_mark()
        return with(send_old_values, CURRENT => Mark())
    end
    function check_mark_beside_task()
        return with(() -> fetch(@async with(send_old_values, CURRENT => 1)), CURRENT => Mark())
    end
    function check_mark_in_task()
        condition = Base.Condition()
        task = @async with(() -> wait(condition), CURRENT => Mark())
        yield()
        size = send_old_values()
        notify(condition)
        wait(task)
        return size
    end
    @noinline function wait_beside_label(condition::Base.Condition, label::Label)
        wait(condition)
        return label.text
    end
    function check_waiting_task()
        condition = Base.Condition()
        label = Label("in a function")
        task = @async wait_beside_label(condition, label)
        yield()
        size = send_old_values()
        notify(condition)
        wait(task)
        return size
    end
    # The address of the elements, which a variable keeps without the array.
    const LIBC = "libc.so.6"
    function get_address(points::Vector{Point})
        return ccall((:memmove, LIBC), Ptr{Point}, (Ptr{Point}, Ptr{Point}, Int), points, points, 0)
    end
    @noinline function check_label(label::Label)
        return send_old_values() + ncodeunits(label.text)
    end
    """

@testset "the check before an update" begin
    compiled = compile_program(OLD_VALUE_PROGRAM)
    find_type(start) = chopprefix(only(slot for slot in keys(compiled.slot_numbers) if startswith(slot, Compiler.TYPE_SLOT_START * start)), Compiler.TYPE_SLOT_START)
    # The old values after some code in a new instance.
    function find_old_values(code; settings...)
        instance = start_instance(compiled; has_backup = false)
        @test evaluate!(instance, code).outcome == Giulia.passed
        outcome, _, reason, values = send_update!(instance, 2; settings...)
        @test (outcome, reason, get_state(instance).program) == (isempty(values) ? 0 : 1, "", isempty(values) ? 2 : 1)
        stop_instance(instance)
        return values
    end

    @testset "a value with an address of its own" begin
        find_labels(code) = find_old_values(code; old = ["Label"])
        @test find_labels("count = 1\nholder = make_holder(2)") == []
        @test find_labels("label = Label(\"a\")") == [("Label", 1, ["label"])]
        @test find_labels("label = Label(\"a\")\nsame = label\nholder = make_holder(label)") == [("Label", 1, ["label", "same", "holder.item"])]
        @test find_labels("holder = make_holder(make_holder(Label(\"a\")))") == [("Label", 1, ["holder.item.item"])]
        # The places that differ only in the index of an array are one place.
        @test find_labels("holder = make_holder(make_labels(214))") == [("Label", 214, ["holder.item[1]"])]
        @test find_labels("holder = make_holder((1, Label(\"a\"), (Label(\"b\"),)))") == [("Label", 2, ["holder.item[2]", "holder.item[3][1]"])]
        @test find_labels("holder = make_holder((size = 1, name = Label(\"a\")))\npair = (left = 1, right = (2, Label(\"b\")))") ==
              [("Label", 2, ["pair.right[2]", "holder.item.name"])]
        @test find_labels("holder = make_holder(1)\nholder.compute = make_reader(Label(\"a\"))") == [("Label", 1, ["holder.compute.label"])]
        # The variable that the closure changes lies in a box, which has no name of its own.
        @test find_labels("set = make_counter(Label(\"a\"))") == [("Label", 1, ["set.label"])]
        # The field `sticky` has no pointer. It stands behind `storage` and before `code`.
        @test find_labels("task = Task(make_reader(Label(\"a\")))") == [("Label", 1, ["task.code.label"])]
        @test find_labels("task = Task(() -> 1)\ntask.storage = Label(\"a\")") == [("Label", 1, ["task.storage"])]
        @test find_labels("sorted = Sorted{Label}(Label(\"a\"), Label(\"b\"))") == [("Label", 2, ["sorted.item", "sorted.label"])]
        @test find_labels("kept = nothing\ntry\n    throw(ArgumentError(\"a\"))\ncatch exception\n    kept = (exception, Label(\"b\"))\nend") == [("Label", 1, ["kept[2]"])]
        @test find_labels("chain = make_chain(100)") == [("Label", 1, ["chain" * ".next" ^ 20 * " ⋯ 61 parts ⋯ " * ".next" ^ 19 * ".label"])]
    end

    @testset "a value that nothing or only a weak reference names does not count" begin
        @test find_old_values("weak = make_weak()"; old = ["Label"]) == []
        @test find_old_values("size = length(make_labels(1000))"; old = ["Label"]) == []
        @test find_old_values("labels = make_labels(9)\nfor index in 1:8\n    pop!(labels)\nend"; old = ["Label"]) == [("Label", 1, ["labels[1]"])]
        # A `with` that a fault ended gives its value to nobody.
        instance = start_instance(compiled; has_backup = false)
        @test evaluate!(instance, "with(() -> error(\"a\"), CURRENT => Label(\"a\"))").outcome != Giulia.passed
        @test send_update!(instance, 2; old = ["Label"])[[1, 4]] == (0, [])
        stop_instance(instance)
        # The machine keeps the last exception until the next run, and no variable has it.
        @test find_old_values("try\n    throw(ErrorException(\"a\"))\ncatch\nend"; old = ["ErrorException"]) == []
    end

    @testset "a value that lies in another one" begin
        holders = ["Vector{Point}", "Pair2", "Vector{Pair2}", "Holder", "Tuple{Int,Point}"]
        find_points(code) = find_old_values(code; old = ["Point"], holders)
        @test find_points("point = Point(1)") == [("Point", 1, ["point"])]
        @test find_points("points = [Point(1), Point(2), Point(3)]") == [("Point", 3, ["points[1]"])]
        @test find_points("pairs = [Pair2(Point(1), Point(2)), Pair2(Point(3), Point(4))]") == [("Point", 4, ["pairs[1].first", "pairs[1].second"])]
        @test find_points("pair = (1, Point(2))\nvalues = Any[]\npush!(values, (1, Point(2)))\npush!(values, Point(3))") == [("Point", 3, ["pair[2]", "values[2]", "values[1][2]"])]
        @test find_points("holder = make_holder(1)") == [("Point", 1, ["holder.point"])]
        # An array without an element has memory in the size of the old struct.
        @test find_points("points = Point[]\nvalues = Any[]\npush!(values, points)") == [("Vector{Point}", 1, ["points", "values[1]"])]
        # The type of the variable names a type that is gone, and its value holds nothing old.
        @test find_old_values("pair = Pair2(Point(1), Point(2))"; holders = ["Pair2"]) == [("Pair2", 1, ["pair"])]
        @test find_points("points = [Point(1)]\nempty = Point[]") == [("Point", 1, ["points[1]"]), ("Vector{Point}", 1, ["empty"])]
    end

    @testset "a value that lives without a variable of its type" begin
        # C keeps the address.
        @test find_old_values("fix_address!(make_holder(Label(\"a\")))\nnothing"; old = ["Label"]) == [("Label", 1, ["C: Holder.item"])]
        # The number in the variable is the address of the elements, so they live without their array.
        @test find_old_values("address = get_address([Point(1), Point(2)])\nnothing"; old = ["Point"], holders = ["Vector{Point}"]) == [("Vector{Point}", 1, ["word of address"])]
    end

    @testset "a constant of the code has no mark" begin
        @test find_old_values("holder = make_holder(Mark())\nvalues = Any[]\npush!(values, Mark())\npush!(values, Mark())"; old = ["Mark"]) == [("Mark", 3, ["holder.item", "values[1]"])]
        @test find_old_values("marks = [Mark(), Mark()]\nmark = Mark()"; old = ["Mark"], holders = ["Vector{Mark}"]) == [("Mark", 3, ["mark", "marks[1]"])]
        instance = start_instance(compiled; has_backup = false)
        evaluate!(instance, "holder = make_holder(1)")
        @test send_update!(instance, 2; old = [find_type("Typeof {double")])[4] == [(find_type("Typeof {double"), 1, ["holder.compute"])]
        stop_instance(instance)
    end

    @testset "a place that can not hold its value any more" begin
        pairs = ["Shape" => "Box", "Union{Nothing,Shape}" => "Box"]
        find_boxes(code) = find_old_values(code; pairs)
        @test find_boxes("box = Box(1)\nholder = make_holder(box)\nboxes = [box]") == []
        @test find_boxes("holder = make_holder(1)\nholder.shape = Box(1)\nshapes = Shape[]\npush!(shapes, Box(2))\npush!(shapes, Box(3))") == [("Box", 3, ["holder.shape", "shapes[1]"])]
        # A tuple fits a place when each of its parts does, and a place of a union when it fits one member.
        @test find_boxes("frame = make_frame()\nframe.one = (Box(1),)") == [("Box", 1, ["frame.one"])]
        @test find_boxes("frame = make_frame()\nframe.many = (Dot(1), Box(2))") == [("Box", 1, ["frame.many"])]
        @test find_boxes("frame = make_frame()\nframe.one = (Dot(1),)\nframe.many = (Dot(1), Dot(2))\nframe.either = (Box(1), Dot(2))") == []
        @test find_boxes("frame = make_frame()\nframe.either = (Box(1), Box(2))") == [("Box", 1, ["frame.either"])]
    end

    @testset "an element without a value has the address 0" begin
        elements = "values = Vector{Any}(undef, 3)\nlabels = Vector{Label}(undef, 2)\ntuples = Vector{Tuple{Any,Int}}(undef, 2)\nshapes = Vector{Shape}(undef, 2)\n"
        pairs = ["Shape" => "Box"]
        @test find_old_values(elements * "nothing"; old = ["Label"], pairs) == []
        @test find_old_values(elements * "values[2] = Label(\"a\")\nlabels[2] = Label(\"b\")\ntuples[2] = (Label(\"c\"), 1)\nnothing"; old = ["Label"], pairs) ==
              [("Label", 3, ["values[2]", "labels[2]", "tuples[2][1]"])]
        @test find_old_values(elements * "shapes[2] = Box(1)\nnothing"; old = ["Label"], pairs) == [("Box", 1, ["shapes[2]"])]
    end

    @testset "a field without a value has the address 0" begin
        pairs = ["Shape" => "Box"]
        @test find_old_values("slot = Slot(\"a\")\nslots = [slot, Slot(\"b\")]\nnothing"; old = ["Label"], pairs) == []
        @test find_old_values("slot = Slot(\"a\")\nslot.label = Label(\"b\")\nnothing"; old = ["Label"], pairs) == [("Label", 1, ["slot.label"])]
        @test find_old_values("slot = Slot(\"a\")\nslot.shape = Box(1)\nnothing"; old = ["Label"], pairs) == [("Box", 1, ["slot.shape"])]
    end

    @testset "the ways through random graphs lead to the values, and the count is that of the program" begin
        for seed in 1:12
            instance = start_instance(compiled; has_backup = false)
            # The last value is `nothing`, because the text of a graph with many ways has no end.
            evaluate!(instance, "node = make_nodes(200, $(97 * seed))\nnode.links[1] = node\nother = node.links[2]\nnothing")
            count = parse(Int, evaluate!(instance, "count_labels(node)").text)
            values = send_update!(instance, 2; old = ["Label"])[4]
            @test only(values)[2] == count
            ways = only(values)[3]
            @test 1 <= length(ways) <= 10 && allunique(ways) && all(way -> evaluate!(instance, "$way isa Label").text == "true", ways)
            stop_instance(instance)
        end
    end

    @testset "a value of `DataType` names the new description of its type" begin
        instance = start_instance(compiled; has_backup = false)
        evaluate!(instance, "type = Point\nvalues = Any[]\npush!(values, Point)\npair = (1, Point)\ntypes = [Point, Int]\nempty = (Vector{Any}(undef, 2), Vector{DataType}(undef, 2))\nslots = [Slot(\"a\"), Slot(\"b\")]\nslots[2].type = Point\npoint = Point(1)")
        check() = evaluate!(instance, "(type === Point, values[1] === Point, pair[2] === Point, types[1] === Point, typeof(point) === Point, types[2] === Int, slots[2].type === Point)").text
        @test check() == "(true, true, true, true, true, true, true)"
        # The same description at another place of the code file.
        slot = Compiler.TYPE_SLOT_START * "Point"
        code = Compiler.read_code(compiled.questions, get_answer(compiled.questions, Compiler.ASK_CODE, slot))
        offset = add_code_block!(compiled, Compiler.fill_slot_numbers(code.text, [number_slot!(compiled, compiled.questions.names.texts[name]) for name in code.slots]))
        @test offset != compiled.offsets[slot]
        @test first(send_update!(instance, 2; entries = [compiled.slot_numbers[slot], offset])) == 0
        @test check() == "(true, true, true, true, true, true, true)"
        stop_instance(instance)
    end

    @testset "with a value that only the server knows, the instance names the others and does not take the program" begin
        instance = start_instance(compiled; has_backup = false)
        evaluate!(instance, "label = Label(\"a\")")
        for (old, values) in (["Point"] => [], ["Label"] => [("Label", 1, ["label"])])
            outcome, _, reason, found = send_update!(instance, 2; old, only_checks = true)
            @test (outcome, reason, found, get_state(instance).program) == (1, "", values, 1)
        end
        stop_instance(instance)
    end

    @testset "in a run, the stack of a task and the value of a `with` count" begin
        function send_from_run(code; type = "Label")
            slot = compiled.slot_numbers["type $type"]
            sent = Ref{Any}(nothing)
            instance = withenv(() -> start_instance(compiled; has_backup = false, runtime = get_test_point_runtime()), "GIULIA_OLD_TYPES" => slot)
            answer = evaluate!(instance, code; answer_question = text -> begin
                sent[] = read_old_values(instance, IOBuffer(text))
                io = IOBuffer()
                write(io, Int64[1, 0, 0])
                return take!(io)
            end)
            @test answer.outcome == Giulia.passed
            stop_instance(instance)
            return sent[]
        end
        starts(values) = [(type, count, Set(first(split(way, ':')) for way in ways)) for (type, count, ways) in values]
        task = find_type("Closure {1, check_task")
        @test starts(send_from_run("check_task()")) == [("Label", 1, Set(["stack $task"]))]
        new_task = find_type("Closure {1, check_new_task")
        @test "task $new_task" in only(starts(send_from_run("check_new_task()")))[3]
        @test "scoped value" in only(starts(send_from_run("check_with(Label(\"a\"))")))[3]
        @test starts(send_from_run("check_label(Label(\"a\"))")) == [("Label", 1, Set(["stack 0"]))]
        waiting_task = find_type("Closure {1, check_waiting_task")
        @test "task $waiting_task" in only(starts(send_from_run("check_waiting_task()")))[3]
        # A new task has its own copy of the values that the `with`s around it give.
        for (code, count) in ("check_mark()" => 1, "check_mark_beside_task()" => 2, "check_mark_in_task()" => 1)
            @test starts(send_from_run(code; type = "Mark")) == [("Mark", count, Set(["scoped value"]))]
        end
    end
end
