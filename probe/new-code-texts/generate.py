#!/usr/bin/env python3 -I
"""generate.py <seed> <count> <folder> [--all-forms]: random texts with types that fit, for a comparison of new code, finished code and stock Julia (`run.sh`).

It writes two files into the folder: `texts` has the texts, each with a byte 4 behind it, and `finished.gl` has a function for each text and `run_finished`, which prints what each one gives.
With `--all-forms`, a text can also have forms that Giulia refuses: a condition as a value and `⊻`."""
import random, sys
seed, count, folder = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
ALL_FORMS = len(sys.argv) > 4
R = random.Random(seed)

GIVEN = [("a", "I", "Int"), ("b", "I", "Int"), ("zero", "I", "Int"), ("rate", "F", "Float64"), ("low", "F", "Float64"), ("flag", "B", "Bool"), ("name", "S", "String"), ("letter", "C", "Char"),
         ("list", "LI", "Vector{Int}"), ("numbers", "LF", "Vector{Float64}"), ("point", "P", "Point{Float64}"), ("pair", "T", "Tuple{Int, String}"), ("kind", "Y", "Symbol")]

class Scope:
    def __init__(self, names, functions=()):
        self.names, self.functions = list(names), list(functions)
    def pick(self, kind):
        found = [n for n, k in self.names if k == kind]
        return R.choice(found) if found else None

counter = 0
def new_name(prefix):
    global counter
    counter += 1
    return f"{prefix}{counter}"

def choose(options):
    total = sum(w for w, _ in options)
    at = R.random() * total
    for w, make in options:
        at -= w
        if at <= 0:
            return make()
    return options[-1][1]()

def wrap(text):
    return f"({text})" if R.random() < 0.6 else text

def value(kind, depth, scope):
    if depth <= 0:
        return leaf(kind, scope)
    v = lambda k, d=depth - 1: value(k, d, scope)
    if ALL_FORMS and R.random() < 0.05:
        return f"({v('B')} ? {v(kind)} : {v(kind)})"
    calls = [f for f in scope.functions if f[2] == kind]
    if calls and R.random() < 0.35:
        f, argument, _ = R.choice(calls)
        return f"{f}({v(argument)})"
    if kind == "I":
        return choose([(2, lambda: leaf(kind, scope)), (6, lambda: wrap(f"{v('I')} {R.choice(['+', '-', '*'])} {v('I')}")), (1, lambda: f"div({v('I')}, {v('I')})"), (1, lambda: f"({v('I')} % {v('I')})"),
            (1, lambda: f"mod({v('I')}, {v('I')})"), (1, lambda: f"abs({v('I')})"), (1, lambda: f"{R.choice(['min', 'max'])}({v('I')}, {v('I')})"), (1, lambda: f"length({v(R.choice(['S', 'LI', 'LF']))})"),
            (1, lambda: f"{scope.pick('LI') or 'list'}[{v('I')}]"), (1, lambda: f"double({v('I')})"), (1, lambda: f"pair[1]"), (0.7, lambda: f"round(Int, {v('F')})"), (0.5, lambda: f"Int({v('F')})"),
            (0.7, lambda: f"(-{leaf('I', scope, False)})"), (0.7, lambda: f"({leaf('I', scope, False)})^{R.randint(0, 3)}"), (0.7, lambda: f"({v('I')} {R.choice(['&', '|', '⊻', '<<', '>>'] if ALL_FORMS else ['&', '|', '<<', '>>'])} {R.randint(0, 9)})"),
            (0.5, lambda: f"Int({leaf('C', scope)})"), (0.3, lambda: f"Int({R.choice(['0x1f', '0x0102', '0xffffffff', 'UInt8(7)'])})"), (0.4, lambda: f"{R.randint(2, 9)}{R.choice(['a', 'b'])}"),
            (0.4, lambda: f"sum({R.randint(-2, 3)}:{R.randint(1, 4)}:{R.randint(-2, 20)})"), (0.7, lambda: f"parse(Int, {v('S')})"), (0.7, lambda: f"sum({v('LI')})"), (0.7, lambda: closure_sum("I", depth, scope)), (0.5, lambda: f"get_count(Node({v('S')}, {v('I')}))"),
            (0.5, lambda: f"count({one_closure('I', 'B', depth, scope)}, {v('LI')})")])
    if kind == "F":
        return choose([(2, lambda: leaf(kind, scope)), (4, lambda: wrap(f"{v('F')} {R.choice(['+', '-', '*'])} {v(R.choice(['F', 'F', 'I']))}")), (2, lambda: f"({v(R.choice(['F', 'I']))} / {v(R.choice(['F', 'I']))})"),
            (1, lambda: f"sqrt({v('F')})"), (1, lambda: f"abs({v('F')})"), (1, lambda: f"{R.choice(['min', 'max'])}({v('F')}, {v('F')})"), (1, lambda: f"{v('P')}.{R.choice(['x', 'y'])}"), (1, lambda: f"numbers[{v('I')}]"),
            (1, lambda: f"double({v('F')})"), (0.7, lambda: f"{R.choice(['floor', 'ceil', 'round'])}({v('F')})"), (0.7, lambda: f"round({v('F')}; digits = {R.randint(0, 4)})"), (0.5, lambda: f"Float64({v('I')})"),
            (0.7, lambda: f"({v('F')})^2"), (0.7, lambda: f"sum({v('LF')})"), (0.7, lambda: closure_sum("F", depth, scope)), (0.5, lambda: f"parse(Float64, {v('S')})")])
    if kind == "B":
        compare = lambda: R.choice(["<", ">", "<=", ">=", "==", "!="])
        return choose([(1, lambda: leaf(kind, scope)), (3, lambda: f"({v('I')} {compare()} {v(R.choice(['I', 'F']))})"), (2, lambda: f"({v('F')} {compare()} {v('F')})"), (1, lambda: f"({v('S')} == {v('S')})"),
            (1, lambda: f"({v('B')} && {v('B')})"), (1, lambda: f"({v('B')} || {v('B')})"), (1, lambda: f"!{leaf('B', scope)}"), (0.7, lambda: f"isempty({v(R.choice(['S', 'LI']))})"), (0.7, lambda: f"({v('I')} in {v('LI')})"),
            (1, lambda: f"({v('I')} {compare()} {v(R.choice(['I', 'F']))} {compare()} {v('I')})"), (0.5, lambda: f"startswith({v('S')}, {v('S')})"), (0.4, lambda: f"(kind === {leaf('Y', scope)})"), (0.5, lambda: f"({v('LI')} == {v('LI')})")])
    if kind == "S":
        any_kind = lambda: R.choice(["I", "F", "B", "S", "C", "P", "T", "LI"])
        return choose([(2, lambda: leaf(kind, scope)), (2, lambda: f"string({', '.join(v(any_kind()) for _ in range(R.randint(1, 3)))})"), (1, lambda: f"({v('S')} * {v('S')})"), (1, lambda: f"\"<$({in_text(v, any_kind())})>\""),
            (0.7, lambda: f"repr({v(any_kind())})"), (0.7, lambda: f"uppercase({v('S')})"), (0.5, lambda: f"join({v('LI')}, \", \")"), (0.5, lambda: f"get_name(Node({v('S')}, {v('I')}))"), (0.5, lambda: "pair[2]"),
            (0.5, lambda: f"replace({v('S')}, \"a\" => \"bc\")"), (0.4, lambda: f"string({leaf('Y', scope)})")])
    if kind == "C":
        return choose([(3, lambda: leaf(kind, scope)), (0.5, lambda: f"Char({R.randint(65, 90)} + {R.randint(0, 5)})"), (0.5, lambda: f"first({v('S')})")])
    if kind == "Y":
        return leaf(kind, scope)
    if kind == "LI":
        u = new_name("u")
        inner = Scope(scope.names + [(u, "I")], scope.functions)
        return choose([(1, lambda: leaf(kind, scope)), (3, lambda: "[" + ", ".join(v("I") for _ in range(R.randint(1, 4))) + "]"), (1, lambda: f"[{value('I', depth - 1, inner)} for {u} in 1:{R.randint(0, 5)}]"),
            (0.7, lambda: f"[{value('I', depth - 1, inner)} for {u} in {v('LI')} if {value('B', depth - 1, inner)}]"), (0.7, lambda: f"sort({v('LI')})"), (0.5, lambda: f"collect({v('I')}:{R.randint(-3, 9)})[1:{R.randint(0, 2)}]"),
            (0.5, lambda: f"filter({one_closure('I', 'B', depth, scope)}, {v('LI')})"), (0.5, lambda: f"vcat({v('LI')}, {v('LI')})")])
    if kind == "LF":
        u = new_name("u")
        inner = Scope(scope.names + [(u, "I")], scope.functions)
        return choose([(1, lambda: leaf(kind, scope)), (2, lambda: "[" + ", ".join(v("F") for _ in range(R.randint(1, 3))) + "]"), (1, lambda: f"[{value('F', depth - 1, inner)} for {u} in 1:{R.randint(1, 4)}]")])
    if kind == "P":
        return choose([(1, lambda: leaf(kind, scope)), (2, lambda: f"Point{{Float64}}({v('F')}, {v('F')})"), (1, lambda: f"add_points({v('P')}, {v('P')})")])
    if kind == "T":
        return choose([(1, lambda: "pair"), (2, lambda: f"({v('I')}, {v('S')})")])
    if kind == "N":
        return f"(; size = {v('I')}, tag = {v('S')})"

def in_text(v, kind):
    return v(kind)

def one_closure(argument, result, depth, scope):
    u = new_name("u")
    return f"{u} -> {value(result, depth - 1, Scope(scope.names + [(u, argument)], scope.functions))}"

def closure_sum(kind, depth, scope):
    return f"sum({one_closure('I', kind, depth, scope)}, 1:{R.randint(1, 6)})"

def leaf(kind, scope, negative=True):
    named = scope.pick(kind)
    if named and R.random() < 0.65:
        return named
    if kind == "I":
        n = R.choice([0, 1, 2, 3, 5, 7, 10, 64, 1000, 4611686018427387904]) if R.random() < 0.9 or not negative else R.randint(-9, -1)
        return str(n) if n >= 0 else f"({n})"
    if kind == "F":
        return R.choice(["0.0", "0.5", "1.5", "2.0", "3.25", "0.1", "1.0e10", "1.0e-7", "100.0", "(-1.5)"])
    if kind == "B":
        return R.choice(["true", "false"])
    if kind == "S":
        return R.choice(['"a"', '"12"', '""', '"pipe"', '"é→"', '"3.5"', '"x y"', '"-4"', '"line\\n"', '"say \\"a\\""'])
    if kind == "C":
        return R.choice(["'a'", "'Z'", "'é'", "'\\n'"])
    if kind == "Y":
        return R.choice([":round", ":square", "kind"])
    if kind == "LI":
        return R.choice(["[1, 2, 3]", "[4]", "[7, -2, 0, 5]", "Int[]"])
    if kind == "LF":
        return R.choice(["[0.5, 1.5]", "[2.0]"])
    if kind == "P":
        return "Point{Float64}(1.0, 2.0)"
    if kind == "T":
        return "pair"
    if kind == "N":
        return "(; size = a, tag = name)"
    raise Exception(kind)

KINDS = ["I", "I", "F", "F", "B", "S", "S", "C", "LI", "LF", "P", "T", "N"]

def statements(depth, scope, level):
    """Lines that change `scope`."""
    lines = []
    for _ in range(R.randint(1, 3)):
        form = R.random()
        if form < 0.35:
            kind = R.choice(["I", "F", "B", "S", "LI"]); text = value(kind, depth, scope); n = new_name("v")
            lines.append(f"{n} = {text}"); scope.names.append((n, kind))
        elif form < 0.5:
            argument, result, n = R.choice(["I", "F"]), R.choice(["I", "F", "S"]), new_name("f")
            lines.append(f"{n} = {one_closure(argument, result, depth, scope)}"); scope.functions.append((n, argument, result))
        elif form < 0.65:
            kind = R.choice(["I", "F"]); n, i = new_name("t"), new_name("i")
            lines.append(f"{n} = {value(kind, 1, scope)}")
            inner = Scope(scope.names + [(n, kind), (i, "I")], scope.functions)
            if level > 0 and R.random() < 0.3:
                body = statements(depth - 1, inner, level - 1)
            else:
                body = []
            others = "" if R.random() < 0.7 else f", {new_name('i')} in {value('LI', 1, scope)}"
            lines.append(f"for {i} in 1:{R.randint(0, 5)}{others}"); lines += ["    " + l for l in body]
            if R.random() < 0.3:
                lines += [f"    if {value('B', depth - 1, inner)}", "        " + R.choice(["continue", "break"]), "    end"]
            lines += [R.choice([f"    {n} = {n} {R.choice(['+', '-'])} {value(kind, depth - 1, inner)}", f"    {n} {R.choice(['+', '-'])}= {value(kind, depth - 1, inner)}"]), "end"]
            scope.names.append((n, kind))
        elif form < 0.75:
            n = new_name("w")
            inner = Scope(scope.names + [(n, "I")], scope.functions)
            lines += [f"{n} = 0", f"while {n} < {R.randint(1, 5)} && {value('B', 1, scope)}", f"    {n} = {n} + 1", "end"]
            scope.names.append((n, "I"))
        elif form < 0.87:
            kind = R.choice(["I", "F", "S"]); n = new_name("v")
            lines += [f"if {value('B', depth, scope)}", f"    {n} = {value(kind, depth - 1, scope)}", "else", f"    {n} = {value(kind, depth - 1, scope)}", "end"]; scope.names.append((n, kind))
        elif form < 0.93:
            kind = R.choice(["I", "F", "S"]); n = new_name("v")
            lines += [f"{n} = {leaf(kind, scope)}", "try", f"    {n} = {value(kind, depth, scope)}", "catch", f"    {n} = {value(kind, 0, scope)}", "end"]; scope.names.append((n, kind))
        else:
            n = new_name("l")
            lines += [f"{n} = [{value('I', 1, scope)}]", f"push!({n}, {value('I', depth - 1, scope)})"]
            lines += [f"{n}[{R.choice(['1', 'end', 'end - 1', 'length(' + n + ')', f'get_count(Node(name, 2))'])}] {R.choice(['+', '-', '*'])}= {value('I', depth - 1, scope)}"]; scope.names.append((n, "LI"))
    return lines

texts, functions = [], []
for index in range(1, count + 1):
    counter = 0
    scope = Scope([(n, k) for n, k, _ in GIVEN], [("closure", "I", "I"), ("half", "F", "F")])
    depth = R.choice([1, 2, 2, 3, 3, 4])
    lines = statements(min(depth, 3), scope, 1) if R.random() < 0.4 else []
    last = value(R.choice(KINDS), depth, scope)
    texts.append("begin\n" + "".join(f"    {l}\n" for l in lines + [last]) + "end" if lines else last)
    functions.append((lines, last))
open(f"{folder}/texts", "w").write("".join(t + "\x04" for t in texts))
parameters = ", ".join(f"{n}::{t}" for n, _, t in GIVEN) + ", closure, half"
names = ", ".join(n for n, _, _ in GIVEN) + ", closure, half"
with open(f"{folder}/finished.gl", "w") as f:
    for i, (lines, last) in enumerate(functions, 1):
        f.write(f"function compute_{i}({parameters})\n" + "".join(f"    {l}\n" for l in lines) + f"    return {last}\nend\n\n")
    blocks = [range(i, min(i + 25, count + 1)) for i in range(1, count + 1, 25)]
    for b, block in enumerate(blocks, 1):
        f.write(f"function run_block_{b}({parameters})\n" + "".join(f"    try\n        print_value(compute_{i}({names}))\n    catch exception\n        print_exception(exception)\n    end\n" for i in block) + "    return\nend\n\n")
    f.write(f"function run_finished({parameters})\n" + "".join(f"    run_block_{b}({names})\n" for b in range(1, len(blocks) + 1)) + "    return\nend\n")
