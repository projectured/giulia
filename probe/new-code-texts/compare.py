"""compare.py <folder> [the most texts of a group]: compares what new code, finished code and stock Julia give for each text, and prints the texts with a difference in groups.

The new code of a text comes in two ways: from `parse_code`, and from `convert_julia_code` with the tree of `parse_written_code`. Both must give the same."""
import sys
folder = sys.argv[1]
def read(name):
    try:
        return open(f"{folder}/{name}", encoding="utf8", errors="replace").read().split("\x04")[:-1]
    except OSError:
        return []
texts, new, written, done, julia = read("texts"), read("new.out"), read("written.out"), read("finished.out"), read("julia.out")
print("texts", len(texts), "new", len(new), "finished", len(done), "julia", len(julia), "written", len(written))
get = lambda items, i: items[i] if i < len(items) else "(nothing)"
different = [i for i in range(len(texts)) if get(new, i) != get(written, i)]
print("new code from the written form with another result:", len(different))
for i in sorted(different, key=lambda i: len(texts[i]))[:10]:
    print(f"-- {i + 1}: {texts[i][:700]}\n   new      {get(new, i)[:300]}\n   written  {get(written, i)[:300]}")
same = same_kind = thrown = shown = 0
groups = {}
for i, text in enumerate(texts):
    n, f, j = get(new, i), get(done, i), get(julia, i)
    if n == f == j:
        same += 1; thrown += n.startswith("!")
        continue
    kind = lambda t: t.split(" ")[1] if t.startswith("!") else "="
    key = ("new " + kind(n), "finished " + kind(f), "julia " + kind(j), "new = finished" if n == f else "new != finished", "new = julia" if n == j else "new != julia")
    groups.setdefault(key, []).append((i + 1, text, n, f, j))
print("all three the same:", same, "of them exceptions:", thrown)
for key, items in sorted(groups.items(), key=lambda g: -len(g[1])):
    print("\n==", len(items), key)
    for i, text, n, f, j in sorted(items, key=lambda t: len(t[1]))[:int(sys.argv[2]) if len(sys.argv) > 2 else 4]:
        print(f"-- {i}: {text[:700]}\n   new      {n[:300]}\n   finished {f[:300]}\n   julia    {j[:300]}")
