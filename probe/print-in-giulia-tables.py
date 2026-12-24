# Prints the constants of `print-in-giulia.gl` from the tables of the run process.
#
#   python3 probe/print-in-giulia-tables.py
#
# `CHARACTER_CLASSES` is one table for the start of a name, a part of a name, a suffix of an operator, the characters that a print shows, and the operators
# with one character. Each border has 4 digits with 90 values: the code point times the count of the masks, and the number of its mask. An operator such as
# `.+` is a dot before another operator, so `OPERATORS` has only the other ones, and `PLAIN_OPERATORS` has those that take no dot.
import collections, os, re

folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "runtime")
source = "".join(open(os.path.join(folder, name), encoding="utf-8").read() for name in ["SymbolText.h", "Printable.h"])


def read_table(name):
    return re.search(name + r"\[\](?:\[2\])? = \{(.*?)\n\};", source, re.S).group(1)


def read_ranges(name):
    return [(int(first, 16), int(last, 16)) for first, last in re.findall(r"\{0x([0-9a-f]+), 0x([0-9a-f]+)\}", read_table(name))]


def read_name(text):
    text = re.sub(rb"\\x([0-9a-f]{2})", lambda found: bytes([int(found.group(1), 16)]), text.encode())
    return text.replace(b"\\\\", b"\\").replace(b'\\"', b'"').replace(b"\\?", b"?").decode()


operators = {read_name(text): takes_suffix in ("true", "1")
             for text, takes_suffix in re.findall(r'\{"((?:[^"\\]|\\.)*)", (true|false|1|0)\}', read_table("operators"))}
changes = collections.defaultdict(int)
for bit, name in enumerate(["identifier_start_ranges", "identifier_ranges", "operator_suffix_ranges", "printable_ranges"]):
    for first, last in read_ranges(name):
        changes[first] ^= 1 << bit
        changes[last + 1] ^= 1 << bit
classes = {ord(name): 48 if takes_suffix else 16 for name, takes_suffix in operators.items() if len(name) == 1 and ord(name) > 127}
for code in classes:
    changes[code] ^= classes.get(code - 1, 0) ^ classes[code]
    if code + 1 not in classes:
        changes[code + 1] ^= classes[code]
borders, mask = [], 0
for code in sorted(changes):
    if changes[code]:
        mask ^= changes[code]
        borders.append((code, mask))
masks = sorted({mask for _, mask in borders})
digits = [chr(code) for code in range(35, 127) if chr(code) not in "\\$"]


def write_number(number):
    text = ""
    for _ in range(4):
        text = digits[number % 90] + text
        number //= 90
    return text


def write_constant(name, text):
    for letter, escape in [("\\", "\\\\"), ('"', '\\"'), ("$", "\\$"), ("\n", "\\n")]:
        text = text.replace(letter, escape)
    print(f'const {name} = "{text}"')


def has_dot_form(name):
    return name[0] == "." and len(name) > 1 and name[1] != "." and operators.get(name[1:]) == operators[name]


others = [name for name in operators if not (len(name) == 1 and ord(name) > 127) and not has_dot_form(name)]
write_constant("CHARACTER_CLASSES", "".join(write_number(code * len(masks) + masks.index(mask)) for code, mask in borders))
write_constant("CLASS_MASKS", "".join(chr(48 + mask) for mask in masks))
write_constant("OPERATORS", "\n" + "".join(name + ("+" if operators[name] else "-") + "\n" for name in others))
write_constant("PLAIN_OPERATORS", "\n" + "".join(name + "\n" for name in operators if name[0] != "." and "." + name not in operators))
