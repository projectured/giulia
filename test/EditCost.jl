# The cost of an edit in the server in the language: the functions that the compiler checks again, the functions that it compiles, and the tests that
# run, each one with its name. `NewServerTest.jl` compares the names with those of section 10 of the plan
# `plan/pending/a-call-selects-its-method-when-the-program-runs.md`, and `run-selection-measures.jl edits` counts them with many callers.

using Giulia: run_query!

load_helpers("NewServerUse")

"""
A program with an abstract type, two types below it, and functions that select a method by the type. `caller_count` functions of each kind call them, each
one with a test: with a value of the open type, with a value of an exact type, through another function, and with a field of the open type.
"""
make_item_program(caller_count) = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Icon <: Item
        size::Int
        scale::Int
    end
    struct Row
        item::Item
    end
    function width(item::Label)
        return item.size * 8
    end
    function width(item::Icon)
        return item.size * item.scale
    end
    function is_wide(item::Item)
        return 100 < width(item)
    end
    function describe(item::Label)
        return item.size
    end
    function describe(item::Icon)
        return true
    end
    """ * join(make_item_callers(index) for index in 1:caller_count)

make_item_callers(index) = """
    function add_width_$index(item::Item)
        return width(item) + $index
    end
    function test_add_width_$index()
        return add_width_$index(Label(2)) == $(16 + index)
    end
    function get_label_width_$index()
        return width(Label($index)) + 1
    end
    function test_label_width_$index()
        return get_label_width_$index() == $(8index + 1)
    end
    function ask_is_wide_$index(item::Item)
        return is_wide(item)
    end
    function test_is_wide_$index()
        return ask_is_wide_$index(Label($index)) == $(8index > 100)
    end
    function get_row_width_$index(row::Row)
        return width(row.item) + $index
    end
    function test_row_width_$index()
        return get_row_width_$index(Row(Label(2))) == $(16 + index)
    end
    function has_description_$index(item::Item)
        return describe(item) === $index
    end
    function test_description_$index()
        return has_description_$index(Label($index))
    end
    """

const IMAGE = "struct Image <: Item\n    size::Int\nend\n"
const IMAGE_WITHOUT_WIDTH = IMAGE * "function width(item::Image)\n    return nothing\nend\n"

"Each `width` says that it gives an `Int`."
const DECLARED_WIDTHS = """
    function width(item::Label)::Int
        return item.size * 8
    end
    function width(item::Icon)::Int
        return item.size * item.scale
    end
    """

"Each function that calls `width` with a value of the open type tests the type of the result, so it takes a `width` that gives another type."
make_testing_callers(caller_count) = """
    function is_wide(item::Item)
        value = width(item)
        if value isa Int
            return 100 < value
        end
        return false
    end
    """ * join("""
    function add_width_$index(item::Item)
        value = width(item)
        if value isa Int
            return value + $index
        end
        return 0
    end
    function get_row_width_$index(row::Row)
        value = width(row.item)
        if value isa Int
            return value + $index
        end
        return 0
    end
    """ for index in 1:caller_count)

"""
An edit of the program of `make_item_program`. `before` is an edit that the program gets first, or "". `probe` is the row of the probe of step 1 with 100
callers: the functions that the compiler checks again, the functions that compile and the tests that run. The three lists are the names that the server
in the language must give, and `blocked` has the tests that can not run after the edit.
"""
struct SelectionEdit
    name::String
    probe::String
    before::String
    text::String
    checked::Vector{String}
    compiled::Vector{String}
    ran::Vector{String}
    blocked::Vector{String}
end

"The descriptions of the types that a program can need for an operation with a value of an open type, and that no other call of `make_item_program` needs."
const LANGUAGE_TYPE_SLOTS = ["type $name" for name in ("AbstractChar", "AbstractFloat", "AbstractString", "Char", "Float32", "Float64", "Int16", "Int32", "Int8", "String",
                                                       "Symbol", "UInt16", "UInt32", "UInt64", "UInt8", "Unsigned")]

"The edits of section 10 of the plan that need no closure, for the program with `caller_count` callers of each kind. A name with `#` is one for each caller."
function list_selection_edits(caller_count)
    expand(names) = sort!(String[replace(name, '#' => index) for name in names for index in 1:('#' in name ? caller_count : 1)])
    none, open_tests = String[], ["test_add_width_#()", "test_is_wide_#()", "test_row_width_#()"]
    edits = [
        # `width(Label)` is small, so `get_label_width_#`, which knows the type, has a copy of it.
        SelectionEdit("a method gets a new body", "1 / 1 / 400", "", "function width(item::Label)\n    return item.size * 9\nend\n",
                      ["width(Label)"], ["width(Label)", "open width(Label)", "get_label_width_#()"], [open_tests; "test_label_width_#()"], none),
        SelectionEdit("a new type, with its method and a test", "2 / 1 / 1", "",
                      IMAGE * "function width(item::Image)\n    return item.size\nend\nfunction test_image()\n    return add_width_1(Image(5)) == 6\nend\n",
                      ["width(Image)", "test_image()"], ["width(Image)", "test_image()", "open width(Image)", "type Image", "methods width(Item)"],
                      ["test_image()"], none),
        SelectionEdit("a new type without a method", "0 / 0 / 0", "", IMAGE, none, none, none, none),
        SelectionEdit("a second method for a function that had one", "1 / 0 / 0", "", "function is_wide(item::Icon)\n    return true\nend\n",
                      ["is_wide(Icon)"], none, none, none),
        SelectionEdit("a method for a type that a general method served", "1 / 1 / 100", "", "function is_wide(item::Label)\n    return false\nend\n",
                      ["is_wide(Label)"], ["is_wide(Label)", "open is_wide(Label)", "methods is_wide(Item)"], ["test_is_wide_#()"], none),
        # `+` and `<` take a value of two types, so no caller has an error. Their blocks need the descriptions of the types that the language computes with.
        SelectionEdit("a new method gives another type than the others", "402 / 402 / 300", "", IMAGE_WITHOUT_WIDTH,
                      ["width(Image)", "is_wide(Item)", "add_width_#(Item)", "get_row_width_#(Row)"],
                      ["is_wide(Item)"; "open is_wide(Item)"; "add_width_#(Item)"; "test_add_width_#()"; "get_row_width_#(Row)"; "test_row_width_#()"; "width(Image)";
                       "boxed width(Image)"; "boxed width(Label)"; "boxed width(Icon)"; "select width(Item)"; "methods width(Item)"; "type Image"; "type Nothing";
                       "select +(Union{Nothing,Int}, Int)"; "select <(Int, Union{Nothing,Int})"; LANGUAGE_TYPE_SLOTS], open_tests, none),
        # The result has two types now, so the call of `width` gives a box, and each method gets an entry that makes one. The edit before made the entries of the
        # two old methods and the block of the call.
        SelectionEdit("the same, when each caller tests the type", "", make_testing_callers(caller_count), IMAGE_WITHOUT_WIDTH,
                      ["width(Image)", "is_wide(Item)", "add_width_#(Item)", "get_row_width_#(Row)"],
                      ["is_wide(Item)", "add_width_#(Item)", "get_row_width_#(Row)", "width(Image)", "boxed width(Image)", "methods width(Item)", "type Image"],
                      open_tests, none),
        # The error is in the new method alone, and each test that can reach it waits for its repair.
        SelectionEdit("the same, when the function promises its type", "1 / 1 / 0", DECLARED_WIDTHS, replace(IMAGE_WITHOUT_WIDTH, "(item::Image)" => "(item::Image)::Int"),
                      ["width(Image)"], none, none, open_tests)]
    return [SelectionEdit(edit.name, edit.probe, edit.before, edit.text, expand(edit.checked), expand(edit.compiled), expand(edit.ran), expand(edit.blocked)) for edit in edits]
end

"""
What an edit cost: the functions that the compiler checked again, the blocks of code that it compiled, and the tests that ran. A block that is no function has the
name of its slot: `select width(Item)` is the code of a call that selects, `methods width(Item)` is the list of its methods, `open width(Label)` is the
entry of a method for such a call, `boxed width(Label)` is the entry that gives a box, and `type Label` is the description of a type.
"""
struct EditCost
    checked::Vector{String}
    compiled::Vector{String}
    ran::Vector{String}
end

"The rows of a query in the store of the server in the language."
function read_store_rows(folder, query, parameters...)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        run_query!(database, "PRAGMA busy_timeout = 60000")              # the processes of the server can hold a lock of the store
        return run_query!(database, query, parameters...)
    finally
        Giulia.close_database!(database)
    end
end

"""
Call a function that sends an edit, and return its value and the cost of the edit, as the store shows it: a function that was checked has a new record, a
block that was compiled has a new row in `code`, and a test that ran has a new result. A record with an empty answer is about a slot that has no function in the program.
"""
function measure_edit(send_edit, folder)
    last_record = only(only(read_store_rows(folder, "SELECT COALESCE(MAX(number), 0) FROM records")))
    read_rows() = map(query -> Set(Tuple.(read_store_rows(folder, query))), ("SELECT answer, machine FROM code", "SELECT run, codes FROM results"))
    old_codes, old_results = read_rows()
    value = send_edit()
    codes, results = read_rows()
    names = Dict(read_store_rows(folder, """SELECT things.text, names.text FROM changes JOIN texts AS things ON things.number = changes.thing
        JOIN texts AS names ON names.number = changes.version WHERE changes.part = $(CompilerInJulia.PART_NAME)"""))
    show_names(slots) = sort!([replace(slot, r"~[a-z0-9]+" => thing -> names[thing]) for slot in slots])
    checked = first.(read_store_rows(folder, """SELECT DISTINCT texts.text FROM records JOIN texts ON texts.number = records.question / 64
        JOIN texts AS answers ON answers.number = records.answer
        WHERE records.question % 64 = $(CompilerInJulia.ASK_FUNCTION) AND records.number > ? AND answers.text != ''""", last_record))
    # The answer about the code of a slot has the slot first.
    program = CompilerInJulia.make_program()
    find_slot(answer) = program.names.texts[first(CompilerInJulia.read_code(program, only(only(read_store_rows(folder, "SELECT text FROM texts WHERE number = ?", answer)))).slots)]
    compiled = [find_slot(answer) for (answer, _) in setdiff(codes, old_codes)]
    ran = [find_slot(only(only(read_store_rows(folder, "SELECT test FROM runs WHERE number = ?", run)))) for (run, _) in setdiff(results, old_results)]
    return value, EditCost(show_names(checked), show_names(compiled), show_names(ran))
end

"""
Make each edit of `list_selection_edits` in the server of a folder, and call a function with the edit, its exit code, its answer and its cost. Each edit
has a branch of its own, which starts from the same program.
"""
function measure_selection_edits(action, send, folder, caller_count)
    first(send("set", "main"; input = make_item_program(caller_count))) == 0 || error("the server did not take the program")
    for (index, edit) in enumerate(list_selection_edits(caller_count))
        branch = "edit-$index"
        send("branch", branch, "main")
        isempty(edit.before) || first(send("set", branch; input = edit.before)) == 0 || error("the server did not take the edit before `$(edit.name)`")
        (code, answer), cost = measure_edit(() -> send("set", branch; input = edit.text), folder)
        action(edit, code, answer, cost)
    end
end
