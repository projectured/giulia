"""Count the words of a converted Julia package that meet each other in one namespace.

python3 count-names-that-meet.py <converted text> <folder of the library>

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


def main(text, library):
    words = collections.defaultdict(lambda: collections.defaultdict(set))        # the word, the name in the converted text, and the modules and kinds
    counts = collections.Counter()
    for module, word, kind, name in read_definitions(text):
        counts[kind] += 1
        is_maker = name.startswith("make_") and not word.startswith("make_")     # the converter makes `make_File` from a constructor of `File`
        if "." not in name and not is_maker:                                     # `Base.show` is a method for a function that is not of the package
            words[word][name].add((module, kind))
    own = {name for path in pathlib.Path(library).rglob("*.gl") for name in re.findall(r"^(?:mutable struct|struct|abstract type|const|function) ([\w!]+)", path.read_text(), re.M)}
    own = {re.sub("[₀-₉]+", "", name) for name in own}
    print("definitions:", dict(counts), " words:", len(words), " words of the library:", len(own))
    meeting = {word: names for word, names in words.items() if len(names) > 1}
    print("words with more than one definition:", len(meeting), " names:", sum(map(len, meeting.values())))
    by_kind = collections.Counter("+".join(sorted({kind for places in names.values() for _, kind in places})) for names in meeting.values())
    print("  of the kinds:", dict(by_kind))
    package = lambda module: module.split(".")[0]
    for title, key in (("one namespace for each package", package), ("one namespace for each module", lambda module: module)):
        left = 0
        for names in meeting.values():
            spaces = collections.Counter(space for places in names.values() for space in {key(module) for module, _ in places})
            left += max(spaces.values()) > 1
        print(f"  that still meet with {title}: {left}")
    same = {word for word in words if word in own}
    print("words that a word of the library has too:", len(same), sorted(same)[:60])
    print("the words with the most definitions:", sorted(((len(names), word) for word, names in meeting.items()), reverse=True)[:25])
    alone = [word for word, names in words.items() if len(names) == 1 for name, places in names.items() if any(name == word + "_" + module.split(".")[-1] for module, _ in places)]
    print("words with one definition and a longer name:", len(alone), sorted(alone))
    private = sum(word.startswith("_") for word in meeting)
    print("  that start with `_`:", private)
    for word in list(sorted(meeting, key=lambda word: -len(meeting[word])))[:6]:
        print("  ", word, [(name, sorted(places)[:1]) for name, places in list(meeting[word].items())[:4]])


main(*sys.argv[1:])
