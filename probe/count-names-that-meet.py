"""Count the words of a converted Julia package that meet each other in one namespace.

python3 count-names-that-meet.py <converted text> <folder of the library> <start of the names of the packages>

Each definition of the converted text has a comment with its module and its name in Julia, such as `# Kernel.CellModule.make_cell(value)`. The converter gives a definition a longer name, such as
`make_cell_CellModule`, when another module defines the same word. So the word in the comment and the word in the text tell which words meet.
"""
import collections, pathlib, re, sys

HEAD = re.compile(r"^# ((?:[A-Za-z_]\w*\.)+)([^\s(.]+|\S+?)(?:\((.*))?$")
FORM = re.compile(r"^(?:@\w+ )?(?:(mutable struct|struct|abstract type|const|function|macro) )?(.*)$")
KINDS = {"mutable struct": "type", "struct": "type", "abstract type": "type", "const": "constant", "function": "function", "macro": "macro"}


def read_definitions(path):
    head = None
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("# ") and (found := HEAD.match(line)):
            head = (found.group(1)[:-1], found.group(2))
        elif head and line and not line.startswith("#"):
            kind, rest = FORM.match(line).groups()
            word = re.match(r"\(?(?:::)?([\w!.]+|[^\w\s(]+)", rest)
            yield head[0], head[1], KINDS.get(kind, "other"), word.group(1) if word else rest[:30]
            head = None


def count_words(title, definitions, library_words):
    words = collections.defaultdict(lambda: collections.defaultdict(set))        # the word, the name in the converted text, and the modules and kinds
    counts = collections.Counter()
    for module, word, kind, name in definitions:
        counts[kind] += 1
        is_maker = name.startswith("make_") and not word.startswith("make_")     # the converter makes `make_File` from a constructor of `File`
        if "." not in name and not is_maker:                                     # `Base.show` is a method for a function that is not of the package
            words[word][name].add((module, kind))
    print(title)
    print("  definitions:", dict(counts), " packages:", len({module.split(".")[0] for module, *_ in definitions}), " modules:", len({module for module, *_ in definitions}))
    meeting = {word: names for word, names in words.items() if len(names) > 1}
    print("  words:", len(words), " with more than one definition:", len(meeting), " that start with `_`:", sum(word.startswith("_") for word in meeting), " names:", sum(map(len, meeting.values())))
    print("  their kinds:", dict(collections.Counter("+".join(sorted({kind for places in names.values() for _, kind in places})) for names in meeting.values())))
    for space, get_space in (("package", lambda module: module.split(".")[0]), ("module", lambda module: module)):
        left = [word for word, names in meeting.items()
                if max(collections.Counter(found for places in names.values() for found in {get_space(module) for module, _ in places}).values()) > 1]
        print(f"  that still meet with one namespace for each {space}:", len(left))
    print("  words that the library has too:", sorted(word for word in words if word in library_words))
    print("  the words with the most definitions:", sorted(((len(names), word) for word, names in meeting.items()), reverse=True)[:12])


def main(text, library, package):
    names = {name for path in pathlib.Path(library).rglob("*.gl") for name in re.findall(r"^(?:mutable struct|struct|abstract type|const|function) ([\w!]+)", path.read_text(), re.M)}
    library_words = {re.sub("[₀-₉]+", "", name) for name in names}
    print("words of the library:", len(library_words))
    definitions = list(read_definitions(text))
    count_words("the whole text", definitions, library_words)
    count_words(f"only the packages whose names start with {package}", [found for found in definitions if found[0].startswith(package)], library_words)
    print("definitions of the other packages:", collections.Counter(found[0].split(".")[0] for found in definitions if not found[0].startswith(package)).most_common(20))


main(*sys.argv[1:])
