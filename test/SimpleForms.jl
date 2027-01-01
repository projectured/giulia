# Programs with the simple forms of Julia, for `SimpleFormTest.jl` and `FormMemoryTest.jl`. These forms have the tree of a longer form: an update such as `items[f(x)] += 1`, a chain of comparisons, a loop with more than one variable, a mark before a value, a number
# with another base and a product without `*`. Each program runs in Giulia and in stock Julia, and both give the same text. `note!` writes the order of the steps into it.

load_helpers("CallComparison", "LanguageComparison", "LanguageRun", "LanguageText")

"The functions of the library that the programs call, such as `sum`. Stock Julia has its own ones."
const FORM_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl", "range.gl",
                                                   "power.gl"]), "\n")

const FORM_DEFINITIONS = """
    mutable struct Log
        text::String
    end
    "Write a name into the log, and return the value."
    function note!(log::Log, name::String, value::T) where {T}
        log.text = string(log.text, name)
        return value
    end
    mutable struct Box
        "How many things are in the box."
        count::Int
        name::String
    end
    mutable struct Owner
        box::Box
        open
    end
    struct Shelf
        items::Vector{Int}
        log::Log
    end
    Base.getindex(shelf::Shelf, place::Int) = shelf.items[note!(shelf.log, "get ", place)]
    @inline function Base.setindex!(shelf::Shelf, value::Int, place::Int)
        shelf.items[note!(shelf.log, "set ", place)] = value
        return shelf
    end
    Base.lastindex(shelf::Shelf) = note!(shelf.log, "last ", length(shelf.items))
    mutable struct Own
        total::Int
        log::Log
    end
    function Base.getproperty(own::Own, name::Symbol)
        if name === :sum
            return note!(getfield(own, :log), "read ", getfield(own, :total))
        end
        return getfield(own, name)
    end
    function Base.setproperty!(own::Own, name::Symbol, value::Int)
        setfield!(own, :total, note!(getfield(own, :log), "write ", value))
        return "nobody sees this"
    end
    "A struct with a condition that has a chain."
    mutable struct Small
        size::Int
    end
    maintains(Small, small -> 0 <= small.size < 10)
    double(x::Int) = 2x
    function fail(count::Int)
        if count > 0
            error("stop")
        end
        return count
    end
    check_size(size::Int) = 0 < double(size) < 10
    function get_checked(size::Int)
        requires(0 < double(size) <= 0x14)
        provides(result -> 1 ≤ double(result) < size + size + 2)
        if size == 7
            return 8
        end
        return size
    end
    function add_all(first::Int, others::Int...)
        total = first
        for other in others
            total += other
        end
        return total
    end
    choose(log::Log, low::Int = note!(log, "low ", 2), is_in::Bool = 1 < note!(log, "value ", low) < 3) = (low, is_in)
    choose_named(log::Log; low::Int = note!(log, "low ", 2), is_in::Bool = 1 < note!(log, "value ", low) < 3) = (low, is_in)
    show_pair(pair::Tuple{Int,Bool}) = string(pair[1], pair[2])
    const MASK = 0xff
    const WIDE = 2MASK + 0b1
    const IS_SMALL = 1 < double(2) < 5 ≠ 6
    const LAST_ITEM = [1, 2double(3)][double(0) + end]
    "The function counts the pairs, with an update of its own."
    function count_pairs(size::Int)
        total = 0
        for i in 1:size, j = i:size
            i + j ≥ size || continue
            total += 1
        end
        return total
    end
    const PAIR_COUNT = count_pairs(0x3 + 1)
    """

"A body with a result: the log and the variable `all`, when the body has no `return` at its end."
finish_body(body) = contains(last(split(body, '\n')), "return ") ? body : "$body\nreturn string(log.text, \"| \", all)"

"The program with one function `run_<place>` for each body, in which `count` is the size of the argument, 3."
make_form_program(bodies) =
    FORM_DEFINITIONS * join("""function run_$place(argument::String)
        count = ncodeunits(argument)
        log = Log("")
        all = ""
        items = [count, 5, 7]
        box = Box(count, "box")
        owner = Owner(box, items)
        $(finish_body(body))
        end
        """ for (place, body) in enumerate(bodies))

"The bodies that give another result than in stock Julia, for each kind of code."
function find_wrong_forms(bodies)
    calls = ["run_$place" => "abc" for place in eachindex(bodies)]
    text = make_form_program(bodies)
    return [(bodies[place], is_direct, found) for is_direct in (false, true) for found in find_differences(compile_program("$FORM_LIBRARY\n$text"; is_direct, starts = RUN_FUNCTIONS), text, calls)
            for place in parse(Int, match(r"run_(\d+)", string(found)).captures[1])]
end

const SHOW_ITEMS = "all = string(items[1], \" \", items[2], \" \", items[3], \" \", box.count, box.name)"

# The updates of a variable, of an element and of a field.
const UPDATE_BODIES = [
    ["value = $value\nvalue $sign= $other\nall = string(value)" for (value, other, signs) in
         (("count + 20", "4", ("+", "-", "*", "÷", "%", "|", "&", "<<", ">>", ">>>")), ("count + 1.5", "0.5", ("+", "-", "*", "/", "^")), ("0x1f", "0x03", ("+", "|", "&"))) for sign in signs];
    "items[2] += 4\nitems[count] *= items[2] - 1\nbox.count -= 7\n$SHOW_ITEMS";
    # Each value of the place runs one time. The object of a field runs before the value, and the parts of an element run after it in the long form, but not here.
    "items[note!(log, \"place \", 2)] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "note!(log, \"items \", items)[note!(log, \"place \", 2)] -= note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "note!(log, \"box \", box).count += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "note!(log, \"owner \", owner).box.count *= note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "owner.box.count += items[note!(log, \"place \", 1)]\n$SHOW_ITEMS";
    # An `end` in the place.
    "items[end] += 1\nitems[end - 1] *= items[end]\n$SHOW_ITEMS";
    "note!(log, \"items \", items)[end] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "note!(log, \"items \", items)[note!(log, \"place \", end - 1)] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    # An update in an update.
    "items[note!(log, \"outer \", items)[note!(log, \"inner \", 1)]] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    # The own methods of an index and of a field.
    "shelf = Shelf(items, log)\nshelf[note!(log, \"place \", 2)] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "shelf = Shelf(items, log)\nnote!(log, \"shelf \", shelf)[end] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "own = Own(count, log)\nnote!(log, \"own \", own).sum += note!(log, \"value \", 4)\nall = string(own.total)";
    "own = Own(count, log)\nown.sum *= own.sum + 1\nall = string(own.total)";
    # Values whose type only the run knows.
    "owner.open[note!(log, \"place \", 2)] += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "owner.open = box\nnote!(log, \"owner \", owner).open.count += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "owner.open = Own(count, log)\nnote!(log, \"owner \", owner).open.sum += note!(log, \"value \", 4)\n$SHOW_ITEMS";
    "for value in Any[1, 2.5, 0x01]\nvalue += 1\nall = string(all, value isa Int, value isa Float64, value isa UInt8)\nend";
    # A variable that a closure has.
    "total = 0\nforeach(items) do item\ntotal += 2item\nreturn nothing\nend\nall = string(total)";
    "change = item -> begin\nitems[note!(log, \"place \", 1)] += item\nreturn nothing\nend\nforeach(change, [1, 2])\n$SHOW_ITEMS";
    # An error of a step ends the update there.
    "try\nitems[note!(log, \"place \", 9)] += note!(log, \"value \", 4)\ncatch\nnote!(log, \"caught \", 0)\nend\n$SHOW_ITEMS";
    "try\nitems[note!(log, \"place \", 2)] += note!(log, \"value \", fail(count))\ncatch\nnote!(log, \"caught \", 0)\nend\n$SHOW_ITEMS";
    "items[note!(log, \"place \", 9)] += note!(log, \"value \", 4)";
    # The parts of an index from a list.
    "table = Dict((1, 2) => 5)\nplace = (1, 2)\ntable[note!(log, \"place \", place)] += 4\nall = string(table[(1, 2)])"]

# The chains of comparisons, in each place of a value.
const CHAIN_BODIES = [
    ["all = string(note!(log, \"a \", $a) <= note!(log, \"b \", $b) < note!(log, \"c \", $c))" for (a, b, c) in ((1, 2, 3), (5, 2, 3), (1, 3, 3), (1.5, 2, 2.5), ("\"a\"", "argument", "\"b\""))];
    "all = string(1 < note!(log, \"a \", 2) == note!(log, \"b \", 2) != note!(log, \"c \", 3) >= note!(log, \"d \", 3) > 1)";
    "all = string(1 ≤ count ≤ 3 ≠ note!(log, \"a \", 4) ≥ 4)";
    "all = string(1 < note!(log, \"a \", 0) < note!(log, \"b \", 2) || 0 < note!(log, \"c \", 1) < 2)";
    "all = string(!(1 < note!(log, \"a \", 2) < 3), 1 < 2 < 3 == (2 < note!(log, \"b \", 3) < 4))";
    "all = \"\$(1 < note!(log, \"a \", 2) < 3) \$(3 < note!(log, \"b \", 2) < 5) \$(1 < note!(log, \"c \", 4) < 5)\"";
    "while 0 < note!(log, \"while \", count) <= 3\ncount -= 1\nend\nall = string(count)";
    "if 0 < note!(log, \"if \", count) < 3\nall = \"small\"\nelseif 2 < note!(log, \"elseif \", count) < 4\nall = \"large\"\nend";
    "all = string(length(filter(item -> 3 < note!(log, \"item \", item) < 7, items)))";
    "is_in(item) = 3 < note!(log, \"item \", item) < 7\nall = string(is_in(5), is_in(3), any(is_in, items))";
    "all = string(items[1] < items[note!(log, \"place \", 2)] < items[note!(log, \"place \", end)])";
    "values = Any[1, 2.5, 3]\nall = string(values[1] < note!(log, \"open \", values[2]) < values[3])";
    "all = show_pair(choose(log))\nall = string(all, show_pair(choose(log, 5)))\nall = string(all, show_pair(choose(log, 5, true)))";
    "all = show_pair(choose_named(log))\nall = string(all, show_pair(choose_named(log; low = 5)))\nall = string(all, show_pair(choose_named(log; is_in = 2 < note!(log, \"given \", 3) < 4)))";
    "for item in items\n3 < note!(log, \"item \", item) < 7 && continue\nall = string(all, item)\nend";
    "all = string(check_size(count), check_size(5), check_size(0))";
    # The conditions of a method and of a struct.
    ["all = string(get_checked($size))" for size in ("count", "0", "10", "11", "7")];
    "small = Small(count)\nsmall.size += 6\nall = string(small.size)";
    # A value that is an error, and a type that has no order.
    "all = string(1 < note!(log, \"a \", fail(count)) < 3)";
    "values = Any[1, \"a\"]\nall = string(0 < note!(log, \"a \", values[2]) < 3)"]
