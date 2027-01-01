# Asks each collection of the library what it says about its items before a loop: `IteratorSize`, `IteratorEltype` and the type of an item. Stock Julia answers the same questions.

load_helpers("LibraryCalls")

const LIBRARY_GROUPS = filter(endswith(".gl"), readdir(joinpath(pkgdir(Giulia), "library", "library")))

"The methods in the group `library/iteratorsize.gl` for some types, because a program with all groups of these types needs more memory than a test file has."
read_size_methods(types) = join(filter(method -> any(type -> occursin(type, method), types), split(read_library_group("iteratorsize.gl"), r"(?<=\nend)\n\n")), "\n\n") * "\n"

# The groups of one program, and the types that it asks about.
const PROGRAMS = [
    (["eachsplit.gl", "codeunits.gl", "missing.gl"], ["SplitIterator", "SkipMissing", "Ref", "Pairs", "EachStringIndex"],
     ["AbstractVector", "AbstractUnitRange", "OrdinalRange", "StoredDict", "KeySet", "ValueIterator", "StoredSet", "Pair", "SubString", "EachStringIndex", "IterableStatePairs", "SplitIterator", "SkipMissing", "Generator", "Filter", "Take", "Drop", "Enumerate",
      "ReverseIterator", "Zip", "ProductIterator", "Flatten", "Count", "PartitionIterator", "Pairs"], ["Ref(1)", "\"ab\"", "5", "'c'", "nothing", "codeunits(\"ab\")", "(1, 2)", "(a = 1,)"]),
    (["pattern.gl", "match.gl", "replacement.gl", "eachsplit.gl", "codeunits.gl", "operator.gl", "encoding.gl", "core.gl"], ["RegexMatchIterator", "SplitIterator"],
     ["RegexMatch", "RegexMatchIterator", "SubstitutionString", "SimpleVector"], []),
    (["fold.gl", "flags.gl", "matrix.gl", "cartesian.gl", "trigonometry.gl", "floatrange.gl"], [], ["AbstractMatrix", "CartesianIndex", "CartesianIndices", "StepRangeLen"], []),
    (["path.gl", "task.gl", "file.gl", "stream.gl", "standard.gl", "environment.gl", "channel.gl", "write.gl"], ["EachLine", "Channel"], ["EnvDict", "EachLine"], ["Channel(1)"])]
const COLLECTION_HEAD = "using Core: svec\nusing Base: IteratorSize, IteratorEltype, SizeUnknown, HasLength, HasShape, IsInfinite, HasEltype\nusing Base.Iterators: Filter, take, drop, flatten, countfrom, product, partition\nconst reverse_iterator = Iterators.reverse\n"

# Collections of each type with a method of `Base.iterate`. A new type needs an entry here, and it can need a method of `IteratorSize`.
const COLLECTIONS = Dict(
    "AbstractVector" => ["[1]", "view([1, 2], 1:1)"], "AbstractMatrix" => ["fill(1, 2, 2)"], "CartesianIndex" => ["CartesianIndex(1, 2)"], "CartesianIndices" => ["CartesianIndices(fill(1, 2, 2))"], "AbstractUnitRange" => ["1:3", "false:true"], "OrdinalRange" => ["1:2:5"], "StepRangeLen" => ["1.0:0.5:2.0"],
    "StoredDict" => ["Dict(1 => 2)"], "KeySet" => ["keys(Dict(1 => 2))"], "ValueIterator" => ["values(Dict(1 => 2))"], "StoredSet" => ["Set([1])"], "EnvDict" => ["ENV"], "Pair" => ["1 => 2"],
    "SubString" => ["SubString(\"ab\", 1, 1)"], "SubstitutionString" => ["s\"a\""], "EachStringIndex" => ["eachindex(\"ab\")"], "IterableStatePairs" => ["pairs(\"ab\")"], "SplitIterator" => ["eachsplit(\"a,b\", ',')"],
    "RegexMatch" => ["match(r\"a(b)\", \"ab\")"], "RegexMatchIterator" => ["eachmatch(r\"a\", \"aa\")"], "SkipMissing" => ["skipmissing([1, missing])"], "EachLine" => ["eachline(stdin)"],
    "SimpleVector" => ["svec(1, \"a\")", "svec(1, 2)", "svec()"],
    "Generator" => ["(x for x in [1])", "(x for x in [1] if x > 1)"], "Filter" => ["Filter(isodd, [1])"], "Take" => ["take([1], 1)", "take(eachsplit(\"a,b\", ','), 1)"], "Drop" => ["drop([1], 1)", "drop(eachsplit(\"a,b\", ','), 1)"],
    "Enumerate" => ["enumerate([1])", "enumerate(skipmissing([1, missing]))"], "ReverseIterator" => ["reverse_iterator([1])"], "Zip" => ["zip([1], [2])", "zip([1], skipmissing([1, missing]))"], "ProductIterator" => ["product([1], [2])"],
    "Flatten" => ["flatten([[1]])"], "Count" => ["countfrom(1)"], "PartitionIterator" => ["partition([1, 2, 3], 2)", "partition(1:5, 2)", "partition(1:2:9, 2)", "partition(view([1, 2, 3], 1:3), 2)"], "Pairs" => ["pairs([1, 2])", "pairs((a = 1, b = 2))"])

# The lines of `stdin` need an input, and `ENV` is another one in each process. Stock Julia throws an exception for a loop over a
# `CartesianIndex`.
const WITHOUT_ITEM_TYPE = ("EachLine", "EnvDict", "CartesianIndex")

"The types of the first arguments of the methods of `Base.iterate` in a text. A type parameter gives the type above it."
function list_iterated_types(text)
    found = Set{String}()
    for method in eachmatch(r"^function Base\.iterate\(\w+::(\w+)[^\n]*(?:\n[ ]{8,}[^\n]*)*"m, text)
        bound = match(Regex("\\b$(method[1])<:(\\w+)"), method.match)
        push!(found, bound === nothing ? method[1] : bound[1])
    end
    return found
end

# These functions make no text of a value: a program that prints with all these groups needs more memory than a test file has.
const COLLECTION_FUNCTIONS = """
    function name_size(items::C)::String where {C}
        size = IteratorSize(items)
        return size isa SizeUnknown ? "unknown" : size isa HasLength ? "length" : size isa IsInfinite ? "endless" : size isa HasShape{1} ? "list" : size isa HasShape{0} ? "value" : "matrix"
    end
    function describe_items(items::C)::String where {C}
        for item in items
            IteratorEltype(items) isa HasEltype || return " open"
            return eltype(items) === typeof(item) ? " of one type" : " of another type"
        end
        return " none"
    end
    function describe_list(items::C)::String where {C}
        list = collect(items)
        for item in list
            return typeof(list) === Vector{typeof(item)} ? string(" list ", length(list)) : " open list"
        end
        return " empty list"
    end
    """

"Compare the answers of the collections in one of the `PROGRAMS` with stock Julia. Return each difference: the question, the answer of stock Julia, and that of Giulia."
function compare_collections((groups, sized, types, others))
    listed = ("SplitIterator", "RegexMatchIterator", "SkipMissing", "IterableStatePairs", "PartitionIterator", "SimpleVector")
    questions = [[("name_size", items) for items in [reduce(vcat, COLLECTIONS[type] for type in types); others]];
                 [("describe_items", items) for items in reduce(vcat, COLLECTIONS[type] for type in types if !(type in WITHOUT_ITEM_TYPE); init = String[])];
                 [("describe_list", items) for type in types if type in listed for items in COLLECTIONS[type]]]
    text = COLLECTION_FUNCTIONS * join("function run_$index(text::String)::String\n    return $question($items)\nend\n" for (index, (question, items)) in enumerate(questions))
    library = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", groups...) * "\n" * read_size_methods(sized)
    differences = find_differences(compile_program(library * text; starts = RUN_FUNCTIONS), COLLECTION_HEAD * text, ["run_$index" => "" for index in eachindex(questions)])
    return [(questions[parse(Int, chopprefix(call.first, "run_"))], expected[2], result.text) for (call, expected, result) in differences]
end
