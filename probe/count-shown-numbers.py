"""Count the small numbers that a text of a program shows, and why each one stands there.

python3 count-shown-numbers.py <server> <folder with a store> <branch>...

It starts the server on the store, so give it a copy. A name has its number for one of these reasons:
  - two things: the program has two functions, types or constants with this name;
  - a hidden name: an argument, a variable or a type parameter of the same definition has this name;
  - a field: the number stands behind a dot;
  - a macro: the number stands at the call of a macro that defines something;
  - a comment: the name stands in a comment, for example as an example of a number;
  - other: none of these.
"""
import collections, re, subprocess, sys, time

DIGITS = "₀₁₂₃₄₅₆₇₈₉"
NUMBERED = re.compile(rf"(\.?)(@?[^\W\d][\w!]*?!?)([{DIGITS}]+)")
DEFINED = re.compile(r"^(?:mutable struct|struct|abstract type|const|function|macro) ([\w!.]+)", re.M)


def count(text):
    definitions = re.split(r"\n\n(?=\S)", text)
    owners = collections.defaultdict(set)
    for name, digits in ((m[2], m[3]) for m in NUMBERED.finditer(text)):
        owners[name].add(digits)
    plain = {re.sub(f"[{DIGITS}]", "", name) for name in DEFINED.findall(text)}
    reasons, examples, numbered_definitions = collections.Counter(), collections.defaultdict(list), 0
    for definition in definitions:
        found = list(NUMBERED.finditer(definition))
        comments = [m.span() for m in re.finditer(r"#.*", definition)]
        numbered_definitions += bool(found)
        for match in found:
            dot, name, digits = match.groups()
            is_variable = re.search(rf"(?<![\w.@]){re.escape(name)}(?![\w{DIGITS}!(])", definition)
            if any(first <= match.start() < last for first, last in comments):
                reason = "a comment"
            elif dot:
                reason = "a field"
            elif name.startswith("@"):
                reason = "a macro"
            elif len(owners[name]) > 1:
                reason = "two things"
            elif is_variable:
                reason = "a hidden name"
            else:
                reason = "other"
            reasons[reason] += 1
            if len(examples[reason]) < 6:
                examples[reason].append(name + digits + " in " + definition.strip().split("\n")[0][:70])
    print("  definitions:", len(definitions), " with a number:", numbered_definitions, " names of definitions:", len(plain), " numbers:", dict(reasons))
    for reason, texts in examples.items():
        print("   ", reason, texts)


def main(server, folder, *branches):
    process = subprocess.Popen([server, "start", folder], stdout=subprocess.PIPE, text=True)
    try:
        print(process.stdout.readline().strip())
        for branch in branches:
            start = time.time()
            answer = subprocess.run([folder + "/giulia", "show", branch], capture_output=True, text=True, cwd=folder)
            print(branch, answer.returncode, len(answer.stdout), "characters,", round(time.time() - start, 1), "s", answer.stdout[:200] if answer.returncode else "")
            count(answer.stdout)
    finally:
        process.kill()


main(*sys.argv[1:])
