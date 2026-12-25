# A model of a store whose `collect` only deletes rows, for plan/pending/a-collect-changes-no-program-that-stays.md. It compares each program that stays, and each
# start of a merge, with a store that deletes nothing. It has no server, no text and no check.
#
#   python3 probe/only-delete.py 400        # 400 random histories, 1 minute
import random, sys, collections
KEYS = 6
class Store:
    def __init__(s, rng, factor, guard=True):
        s.rng, s.factor, s.guard = rng, factor, guard
        s.count = 0; s.branch_count = 1; s.deepest = 1; s.whole = 0; s.joined = s.stay = s.gone_origins = s.kept = 0
        s.programs = {}                # number -> line; a deleted program has no row
        s.lines = {}                   # line -> (start program, line of the start program, depth); never changed
        s.changes = {}                 # (key, program) -> (line, value)
        s.origins = collections.defaultdict(set)   # (program) -> {(origin, definition)}
        s.branches = {}                # number -> program
        s.truth = {}; s.all_origins = {}
        s.branches[1] = s.add({k: 0 for k in range(KEYS)}, 0, [], 1)
    def add(s, state, parent, origins, branch):
        s.count += 1; n = s.count; line = None
        if parent:
            l = s.programs[parent]
            last = max(p for p, x in s.programs.items() if x == l)
            if s.guard: last = max([last] + [a for a, b, d in s.lines.values() if b == l])
            if last == parent: line = l
        old = s.truth[parent] if parent else {}
        if line is None:
            # Take the rows of the lines before it, up to the last line that has at most `factor` times the rows of the lines after it.
            line = n; start, start_line = parent, s.programs[parent] if parent else 0; p, l = start, start_line
            joined = {k for k in set(state) | set(old) if state.get(k) != old.get(k)}
            while l:
                seen = {k for (k, q), (x, v) in s.changes.items() if x == l and q <= p}
                is_small = len(seen) <= s.factor * len(joined); joined |= seen
                p, l = s.lines[l][0], s.lines[l][1]
                if is_small: start, start_line = p, l; s.whole += 1
            old = s.state_at(start, start_line)
            s.lines[n] = (start, start_line, s.lines[start_line][2] + 1 if start_line else 1)
            s.deepest = max(s.deepest, s.lines[n][2])
        s.programs[n] = line
        for k in set(state) | set(old):
            if state.get(k) != old.get(k): s.changes[k, n] = (line, state.get(k))
        s.origins[n] = set(origins); s.all_origins[n] = set(origins); s.truth[n] = dict(state)
        return n
    def read(s, n): return s.state_at(n, s.programs[n])
    def state_at(s, m, l):
        state = {}; points = []
        while l: points.append((l, m)); m, l = s.lines[l][0], s.lines[l][1]
        for l, m in reversed(points):
            for (k, p), (x, v) in sorted(s.changes.items(), key=lambda r: r[0][1]):
                if x == l and p <= m: state[k] = v
        return {k: v for k, v in state.items() if v is not None}
def bases(origins, a, b, d):
    def behind(n):
        seen, todo = set(), [n]
        while todo:
            x = todo.pop()
            if x in seen: continue
            seen.add(x); todo += [o for o, e in origins.get(x, ()) if e in (None, d)]
        return seen
    common = behind(a) & behind(b)
    return {c for c in common if not any(c != x and c in behind(x) for x in common)}
def collect(s):
    heads = set(s.branches.values()); keep = set(heads)
    for a in heads:
        for b in heads:
            if a < b:
                for d in range(KEYS): keep |= bases(s.origins, a, b, d)
    points = set()
    for n in keep:
        l, m = s.programs[n], n
        while l and (l, m) not in points: points.add((l, m)); m, l = s.lines[l][0], s.lines[l][1]
    rows = collections.defaultdict(list)
    for (k, p), (l, v) in s.changes.items(): rows[k, l].append(p)
    before = dict(s.changes)
    for (k, l), numbers in rows.items():
        numbers.sort()
        for i, p in enumerate(numbers):
            end = numbers[i + 1] if i + 1 < len(numbers) else 10**9
            if not any(x == l and p <= m < end for x, m in points): del s.changes[k, p]
    used = {l for l, m in points}
    s.programs = {n: l for n, l in s.programs.items() if n in keep}
    s.lines = {l: v for l, v in s.lines.items() if l in used}
    reach, todo = set(), list(keep)
    while todo:
        x = todo.pop()
        if x not in reach: reach.add(x); todo += [o for o, e in s.origins.get(x, ())]
    for n in list(s.origins):
        if n not in reach: del s.origins[n]
    assert all(before[r] == v for r, v in s.changes.items())
    def older(n):
        found, seen, todo = 0, set(), [o for o, e in s.origins.get(n, ()) if e is None]
        while todo:
            x = todo.pop()
            if x in seen: continue
            seen.add(x)
            if x in keep: found = max(found, x)
            else: todo += [o for o, e in s.origins.get(x, ()) if e is None]
        return found
    for n in keep:
        old = s.truth[older(n)] if older(n) else {}
        s.joined += sum(s.truth[n].get(k) != old.get(k) for k in range(KEYS))
    s.stay += len(s.changes); s.gone_origins += len([n for n in s.origins if n not in keep]); s.kept += len(keep)
    return keep
def run(seed, factor, guard=True):
    rng = random.Random(seed); s = Store(rng, factor, guard); checked = merges = 0
    for step in range(60):
        kind = rng.random(); names = list(s.branches); b = rng.choice(names); p = s.branches[b]
        if kind < .45:
            state = dict(s.truth[p]); k = rng.randrange(KEYS)
            if rng.random() < .2: state.pop(k, None)
            else: state[k] = rng.randrange(1, 50)
            s.branches[b] = s.add(state, p, [(p, None)], b)
        elif kind < .6 and len(names) < 6: s.branch_count += 1; s.branches[s.branch_count] = p
        elif kind < .68 and len(names) > 1: del s.branches[b]
        elif kind < .85 and len(names) > 1:
            o = s.branches[rng.choice(names)]
            only = rng.randrange(KEYS) if rng.random() < .4 else None
            if o == p: continue
            state = dict(s.truth[p])
            for k in range(KEYS) if only is None else [only]:
                full, mine = bases(s.all_origins, p, o, k), bases(s.origins, p, o, k)
                assert full == mine, ("start", seed, step); merges += 1
                for c in mine: assert c in s.programs, ("start is gone", seed, step)
                if s.truth[p].get(k) in [s.truth[c].get(k) for c in mine]:
                    state.pop(k, None)
                    if k in s.truth[o]: state[k] = s.truth[o][k]
            s.branches[b] = s.add(state, p, [(p, None), (o, only)], b)
        elif kind >= .85: collect(s)
        for n in s.programs: assert s.read(n) == s.truth[n], ("program", seed, step, n); checked += 1
    return checked, merges, s.deepest, s.whole, s.stay, s.joined, s.gone_origins, s.kept
if __name__ == "__main__":
    count = int(sys.argv[1])
    for factor in (0, 2):
        totals = [run(seed, factor) for seed in range(count)]
        print("factor", factor, "histories", count, "programs read", sum(t[0] for t in totals), "starts compared", sum(t[1] for t in totals), "deepest", max(t[2] for t in totals), "joined lines", sum(t[3] for t in totals), "rows of changes that stay", sum(t[4] for t in totals), "rows that collect of today has", sum(t[5] for t in totals), "programs with only origins", sum(t[6] for t in totals), "programs that stay", sum(t[7] for t in totals))
    bad = 0
    for seed in range(count):
        try: run(seed, 2, False)
        except AssertionError: bad += 1
    print("without the look at the starts of other lines:", bad, "histories with a wrong program")
