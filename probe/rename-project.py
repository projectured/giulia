#!/usr/bin/env python3
# rename-project.py <old name> <new name> <old ending> <new ending> [--look]: gives the project another name and the files of its language another ending.
#
# Start it in a checkout without changes. It changes the texts and the names of all files in git, and puts the result into the index, so `git commit -am` takes it. `--look`
# changes nothing and prints the same report. The names are words in small letters, and the endings have no dot, as in `rename-project.py old new ol ne`.
#
#   the name      in small letters, with a capital, and in capitals, also as a part of a longer name such as `OLD_SETTINGS`
#   the ending    behind a dot and before a byte that is no part of a name
#   the marks     a text such as `old:1` at the end of an executable keeps its count of bytes: zeros fill the place behind the colon
#   the columns   lines that had their second part in one column still have it in one column
#   the hash      a folder with the files `hash` and `numbers` is a saved program, and `hash` must fit to the other files
#
# A file with a zero byte is no text and stays, so the seed needs a new build. The files of KEPT_FILES stay too, and a sentence such as `had the name Old until`. The script stops
# before it writes when the count of a word of STEADY_WORDS changes, when two files get one name, or when the old hash of a saved program does not fit.
#
# At the end the script reads all files again and prints each place that has the old name or the old ending, with the reason why it stays. The exit code is 1 when a place has no
# reason. The history of git is no file: messages of commits, branches and tags keep the old name.
import sys; sys.excepthook = sys.__excepthook__
import collections, hashlib, os, re, subprocess

STEADY_WORDS = ["Julia", "julia", "JULIA"]
DATA_ENDINGS = (".tsv", ".svg", ".patch")         # a program reads the spaces of these files, so they have no columns
# The files that stay as they are, with the reason.
KEPT_FILES = {
    "the-project-gets-a-new-name.md": "the plan of the rename compares the two names",
    "repairs-after-the-new-name.patch": "the patch brings the sentence about the old name, and the step after the script deletes it",
}
SEED_FOLDER = "seed/"                             # the compiled program that builds the next one
GAP = 2                                           # so many spaces make a column

def stop(text):
    print(text, file=sys.stderr)
    sys.exit(1)

words = [word for word in sys.argv[1:] if not word.startswith("--")]
options = [word for word in sys.argv[1:] if word.startswith("--")]
if len(words) != 4 or not all(re.fullmatch(r"[a-z]+", word) for word in words) or any(option != "--look" for option in options):
    stop("say the old and the new name and the old and the new ending: rename-project.py <old name> <new name> <old ending> <new ending> [--look]")
old, new, old_ending, new_ending = words
if old != new and (old in new or new in old):
    stop("one of the names is a part of the other one, so a second run would find it again")

def run_git(*arguments, text=""):
    done = subprocess.run(["git", *arguments], input=text.encode(), capture_output=True)
    if done.returncode != 0:
        stop(f"git {arguments[0]}: {done.stderr.decode(errors='replace')}")
    return done.stdout.decode()

os.chdir(run_git("rev-parse", "--show-toplevel").strip())
if not options and run_git("status", "--porcelain", "--untracked-files=no"):
    stop("the checkout has changes; commit them first")

# ---------------------------------------------------------------------------------------------------------------- the names in a text

FORMS = {old: new, old.capitalize(): new.capitalize(), old.upper(): new.upper()}
ENDINGS = {old_ending: new_ending, old_ending.capitalize(): new_ending.capitalize(), old_ending.upper(): new_ending.upper()}      # tests have the last two as wrong endings
FORMER_SENTENCE = rf"had the name {old.capitalize()} until"
MARK = re.compile(rf"(?<![A-Za-z0-9_]){old}:([0-9a-z])(?![A-Za-z0-9_])")
PLACE = re.compile("|".join([rf"(?P<sentence>{FORMER_SENTENCE})", rf"(?P<mark>{MARK.pattern})", *FORMS, rf"\.(?P<ending>{'|'.join(ENDINGS)})(?![A-Za-z0-9_])"]))

def give_new_text(found):
    text = found.group()
    if found["sentence"]:
        return text
    if found["mark"]:
        filled = new + ":" + text[-1].rjust(len(text) - len(new) - 1, "0")
        return filled if len(filled) == len(text) else stop(f"the mark {text} has no room for the name {new}")
    return "." + ENDINGS[found["ending"]] if found["ending"] else FORMS[text]

def rename(text):
    return PLACE.sub(give_new_text, text)

# ------------------------------------------------------------------------------------------------------------------------ the columns

# A gap is a row of spaces, or the line of a drawing before its corner. Spaces at the start of a line, behind `\n` and inside of a text of code are no gap.
GAPS = re.compile(rf"(?<=[^ ]) {{{GAP},}}(?=[^ ])|─{{{GAP + 1},}}(?=[┐┘┤])")

# The places in a line where a second part starts behind a gap.
def find_columns(line, is_code):
    columns = []
    for found in GAPS.finditer(line):
        before = line[:found.start()]
        if not before.endswith("\\n") and not (is_code and len(re.findall(r'(?<!\\)"', before)) % 2):
            columns.append((found.start(), found.end()))
    return columns

# The parts of a line and the gaps between them.
def split_line(line, columns):
    edges = [0, *(edge for column in columns for edge in column), len(line)]
    return [line[first:last] for first, last in zip(edges, edges[1:])]        # a part, a gap, a part, ...

# Give the lines new names, and move the second parts that stood in one column into one column again.
def rename_lines(lines, is_code):
    parts = [split_line(line, find_columns(line, is_code)) if PLACE.search(line) else None for line in lines]
    if not any(line_parts and len(line_parts) > 1 for line_parts in parts):
        return [rename(line) for line in lines]
    parts = [line_parts or split_line(line, find_columns(line, is_code)) for line, line_parts in zip(lines, parts)]
    named = [[rename(part) if index % 2 == 0 else part for index, part in enumerate(line_parts)] for line_parts in parts]
    start = lambda line, index: sum(map(len, parts[line][:index]))            # the old column of a part
    taken = set()
    for index in range(2, max(map(len, parts)), 2):
        for line in range(len(lines)):
            if (line, index) in taken or len(parts[line]) <= index:
                continue
            column, last = start(line, index), line
            while last + 1 < len(lines) and len(parts[last + 1]) > index and start(last + 1, index) == column:
                last += 1
            block = range(line, last + 1)
            taken.update((member, index) for member in block)
            widths = [sum(map(len, named[member][:index - 1])) for member in block]
            # The gap of a line alone is a column only when it is wider than a gap must be.
            if len(block) == 1 and len(parts[line][index - 1]) == GAP or all(named[member][:index] == parts[member][:index] for member in block):
                continue
            # The column stays where it was when each first part still fits before it.
            place = max(column, max(widths) + GAP)
            for member, width in zip(block, widths):
                named[member][index - 1] = parts[member][index - 1][0] * (place - width)
    return ["".join(line_parts) for line_parts in named]

# ------------------------------------------------------------------------------------------------------------------------- the files

def is_kept(path):
    return os.path.basename(path) in KEPT_FILES

paths = [path for path in run_git("ls-files", "-z").split("\0") if path and not os.path.islink(path)]
new_paths = {path: path if is_kept(path) else rename(path) for path in paths}
doubled = [path for path, count in collections.Counter(new_paths.values()).items() if count > 1]
doubled and stop("two files would get one name: " + ", ".join(doubled))

# The text of a file, or its bytes when it is no text.
def read_file(path):
    with open(path, "rb") as file:
        data = file.read()
    try:
        return data if b"\0" in data else data.decode()
    except UnicodeDecodeError:
        return data

texts, new_texts, no_texts = {}, {}, {}
for path in paths:
    content = read_file(path)
    if isinstance(content, bytes):
        no_texts[path] = content
        continue
    texts[path] = content
    if is_kept(path):
        new_texts[path] = texts[path]
    elif path.endswith(DATA_ENDINGS):
        new_texts[path] = rename(texts[path])
    else:
        new_texts[path] = "\n".join(rename_lines(texts[path].split("\n"), is_code=not path.endswith((".md", ".txt"))))

# The hash of a saved program: the SHA-256 of a line for each file, in the order of the names, with the SHA-256 of the file and its name.
def compute_folder_hash(files):
    lines = "".join(f"{hashlib.sha256(text.encode()).hexdigest()}  {name}\n" for name, text in sorted(files.items(), key=lambda item: item[0].encode()))
    return hashlib.sha256(lines.encode()).hexdigest() + "\n"

folders = [os.path.dirname(path) for path in paths if os.path.basename(path) == "hash" and os.path.join(os.path.dirname(path), "numbers") in texts]
for folder in folders:
    members = [path for path in texts if path.startswith(folder + "/") and path != folder + "/hash"]
    if compute_folder_hash({os.path.relpath(path, folder): texts[path] for path in members}) != texts[folder + "/hash"]:
        stop(f"the file {folder}/hash does not fit to the other files")
    new_folder = os.path.dirname(new_paths[folder + "/hash"])
    new_texts[folder + "/hash"] = compute_folder_hash({os.path.relpath(new_paths[path], new_folder): new_texts[path] for path in members})

for word in STEADY_WORDS:
    counts = [sum(text.count(word) for text in [*names, *some.values()]) for names, some in ((paths, texts), (new_paths.values(), new_texts))]
    counts[0] == counts[1] or stop(f"the count of the word {word} changes from {counts[0]} to {counts[1]}")

changed = [path for path in texts if texts[path] != new_texts[path]]
moved = [path for path in paths if path != new_paths[path]]

# -------------------------------------------------------------------------------------------------------------- what a person must read

def list_lines(pattern, some, is_wanted=lambda line: True):
    for path in some:
        for number, line in enumerate(some[path].split("\n"), 1):
            for found in re.finditer(pattern, line):
                if is_wanted(line):
                    yield path, number, found.group()

any_form = "|".join(FORMS)
renamed = {path: texts[path] for path in changed if not is_kept(path)}
questions = {
    "the old name in a longer word": list_lines(rf"(?:[A-Za-z0-9]+(?:{any_form})\w*|\w*(?:{any_form})[A-Za-z0-9]+)", renamed),
    "the new name, which was there before": list_lines(rf"(?i:\w*{new}\w*)", renamed),
    "a mark with a fixed count of bytes": list_lines(MARK, renamed),
    "an address on the web": list_lines(rf"https?://[^ )\">`]*(?:{any_form})[^ )\">`]*", renamed),
    "a folder outside of the repository": list_lines(rf"(?:~|/home|/var|/opt|/usr)/[\w./-]*(?:{any_form})[\w./-]*", renamed),
    "a length that is counted near the ending": list_lines(r"^.*$", {path: text for path, text in renamed.items() if not path.endswith(".md")},
                                                            lambda line: re.search(rf"\.{old_ending}\b", line) and re.search(r"(?:size|end|ncodeunits\(\w+\)|length\(\w+\)) ?[-<>]=? ?[2-5]\b|tail ?= ?\d", line)),
}
if old != new or old_ending != new_ending:
    for title, places in questions.items():
        groups = collections.defaultdict(list)
        for path, number, word in places:
            groups[word.strip()[:150]].append(f"{path}:{number}")
        groups and print(f"== {title}")
        for word, where in sorted(groups.items()):
            print(f"  {word}   {', '.join(where[:3])}{f' and {len(where) - 3} more' if len(where) > 3 else ''}")

if not options:
    for path in changed:
        with open(path, "w", newline="") as file:
            file.write(new_texts[path])
    for path in moved:
        os.makedirs(os.path.dirname(new_paths[path]) or ".", exist_ok=True)
        os.rename(path, new_paths[path])
    touched = sorted({*changed, *moved, *(new_paths[path] for path in [*changed, *moved])})
    touched and run_git("add", "--all", "--force", "--pathspec-from-file=-", "--pathspec-file-nul", text="\0".join(touched))

# --------------------------------------------------------------------------------------------------------------------- the last check

# Each place that has the old name or the old ending now, in any letters: a path, a line of a text, or a file that is no text. It reads the files of the checkout again.
def list_former_places():
    name = [rf"(?i:{old})"] if old != new else []
    former = re.compile("|".join([*name, *([rf"(?i:\.{old_ending})(?![A-Za-z0-9_])"] if old_ending != new_ending else [])]) or r"(?!)")
    if options:
        contents = {new_paths[path]: content for path, content in [*new_texts.items(), *no_texts.items()]}
    else:
        contents = {path: os.readlink(path) if os.path.islink(path) else read_file(path) for path in run_git("ls-files", "-z").split("\0") if path}
    for path, content in contents.items():
        if former.search(path):
            yield path, 0, path
        if isinstance(content, bytes):
            if name and re.search(old.encode(), content, re.IGNORECASE):
                yield path, 0, ""
            continue
        for number, line in enumerate(content.split("\n"), 1):
            if former.search(line):
                yield path, number, line

def find_reason(path, line):
    if os.path.basename(path) in KEPT_FILES:
        return KEPT_FILES[os.path.basename(path)]
    elif path.startswith(SEED_FOLDER) and line == "":
        return "the seed is no text, and the new seed replaces it"
    elif re.search(FORMER_SENTENCE, line):
        return "the sentence tells the old name"
    return ""

reasons, unexplained = collections.defaultdict(list), []
for path, number, line in list_former_places():
    reason = find_reason(path, line)
    reasons[f"{path}: {reason}"].append(number) if reason else unexplained.append(f"{path}:{number}: {line.strip()[:150]}")
reasons and print("== the old name stays here, with the reason")
for place, numbers in sorted(reasons.items()):
    print(f"  {place}{f' ({len(numbers)} lines)' if numbers != [0] else ''}")
unexplained and print("== THE OLD NAME STAYS HERE WITHOUT A REASON, so a person must look\n  " + "\n  ".join(unexplained))

lines = sum(before != after for path in changed for before, after in zip(texts[path].split("\n"), new_texts[path].split("\n")))
print(f"{'would change' if options else 'changed'} {lines} lines in {len(changed)} files, and the names of {len(moved)} files; {len({*changed, *moved})} of {len(paths)} files in all")
unexplained and stop(f"{len(unexplained)} places have the old name without a reason")
