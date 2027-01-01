# The random comparison `orders` finds a planted difference in the errors of a circle of calls. A server keeps the list of a circle in the answer of one of its functions only, and the
# comparison takes no notice of which one that is. So these tests show that it still sees each difference in what a person reads, and in the methods that a kept answer names.

load_helpers("OrderComparison")

# Each method of `walk` reaches the other ones through a value of an open type, and none of them has a written result type. Each method of `weigh` has an error of its own, so the answer about
# the call in `weigh_inner` names all three.
const ANIMALS = ("Ant", "Bee", "Cow")
const CIRCLE_DEFINITIONS = [["struct $name\n    inner::Any\nend" for name in ANIMALS]; ["function walk(item::$name)\n    return walk(item.inner)\nend" for name in ANIMALS];
                            ["function weigh(item::$name)\n    return missing_name(1)\nend" for name in ANIMALS];
                            "function weigh_inner(item::Ant)\n    return weigh(item.inner)\nend"; "function test_walk()\n    return walk(Ant(1)) == 1\nend"]
const CIRCLE_METHODS = ["walk(Ant)", "walk(Bee)", "walk(Cow)"]

@testset "the comparison of orders finds a planted difference in the errors of a circle" begin
    mktempdir() do folder
        with_new_server(folder) do send
            program = OrderedProgram(read_ordered_definitions(join(CIRCLE_DEFINITIONS, "\n\n"))..., Dict{String,NTuple{3,String}}(), nothing)
            function read_branch(branch, definitions)
                send_edit(send, "branch", branch, "main")
                send_edit(send, "set", branch; input = join(definitions, "\n\n") * "\n")
                return read_order_state(send, folder, branch, CIRCLE_METHODS)
            end
            first_state, second_state = read_branch("first", program.definitions), read_branch("second", reverse(program.definitions))

            # The differences that the comparison finds when `show` says something else about one method of the second branch, and when its store keeps another answer.
            function count_differences(; changed_slot = "", change_shown = identity, change_kept = (key, answer) -> answer)
                function send_changed(arguments...; options...)
                    code, answer = send(arguments...; options...)
                    return code, arguments == ("show", "second", changed_slot) ? change_shown(answer) : answer
                end
                shown = Dict(slot => slot == changed_slot ? change_shown(text) : text for (slot, text) in second_state.shown)
                answers = Dict(key => change_kept(key, answer) for (key, answer) in second_state.answers)
                counts = make_order_counts()
                output = mktemp() do path, file
                    redirect_stdout(() -> compare_order_states(send_changed, counts, "a planted difference", merge(second_state, (; shown, answers)), first_state), file)
                    close(file)
                    read(path, String)
                end
                is_changed = shown != second_state.shown || answers != second_state.answers
                return is_changed, counts[:different], output
            end

            is_changed, difference_count, output = count_differences()
            @test (is_changed, difference_count, output) == (false, 0, "")
            for slot in CIRCLE_METHODS
                # The method names one function of the circle and not the other one.
                is_changed, difference_count, output = count_differences(; changed_slot = slot, change_shown = text -> replace(text, r"(calls itself through walk\(\w+\)).*?(?=, and none of them)" => s"\1"))
                @test is_changed && difference_count > 0 && contains(output, "the shown of $slot")
                # The method has no error of the circle.
                is_changed, difference_count, output = count_differences(; changed_slot = slot, change_shown = text -> replace(text, r"\{[^{}]*calls itself[^{}]*\}" => ""))
                @test is_changed && difference_count > 0 && contains(output, "the shown of $slot")
            end
            # The answer about the call with an open value names one blocking method less.
            remove_method((name, kind), answer) = kind == Compiler.ASK_BODY && startswith(name, "select weigh(") ? replace(answer, "weigh(Cow)" => "") : answer
            @test any((((name, _), answer),) -> startswith(name, "select weigh(") && all(animal -> contains(answer, "weigh($animal)"), ANIMALS), second_state.answers)
            is_changed, difference_count, output = count_differences(; change_kept = remove_method)
            @test is_changed && difference_count > 0 && contains(output, "the answer to the question (\"select weigh(")
        end
    end
end
