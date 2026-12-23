# Reads the reports of `probe/early-release.jl` and of `probe/early-release-objects.jl`, and prints how many of the bytes of a run each form of the
# early release can free, and for how many of them the compiler can show it. `<folders>` are those of runs with different seeds, with a comma between.
#
#   python3 probe/early-release-report.py <folders> <bytes between two samples> <name of a program> ...
#
# "against the run" counts the picked bytes for which the solver shows the end, and which the run still reached there.
import collections, os, sys

RESIDENCES = [("1 MB", 1 << 20), ("16 MB", 16 << 20), ("64 MB", 64 << 20), ("ever", 1 << 62)]
MADE = 1 << 62
ARGUMENT_LIMIT = 31

def read_report(path):
    samples, checks, calls, total, grown = {}, [], {}, None, None
    for line in open(path):
        parts = line.split()
        if parts[0] == "S":
            number, picked, start, size, slot, depth = map(int, parts[1:])
            samples[number] = dict(weight=picked, birth=start, size=size, slot=slot, type=0, checks=[])
        elif parts[0] == "T":
            samples[int(parts[1])]["type"] = int(parts[2])
        elif parts[0] == "E" and (len(parts) > 11):
            check = tuple(map(int, parts[1:11]))
            checks.append(check)
            for item in parts[11:]:
                number, mark = item.split(":")
                samples[int(number)]["checks"].append((check, mark == "1"))
        elif parts[0] == "D":
            check = (0, *map(int, parts[1:5]), 0, 0, 0, 0, 0)
            for number in parts[5:]:
                samples[int(number)]["checks"].append((check, False))
        elif parts[0] == "C":
            calls[int(parts[1])] = (int(parts[2]), int(parts[3]))
        elif parts[0] == "G":
            grown = tuple(map(int, parts[1:]))
        elif parts[0] == "Z":
            total = int(parts[1]), int(parts[2])
    return samples, checks, calls, total, grown

def read_slots(folder, name):
    names, summaries = {}, {}
    for line in open(f"{folder}/{name}.slots"):
        number, slot = line.rstrip("\n").split("\t")
        names[int(number)] = slot
    for line in open(f"{folder}/{name}.summaries"):
        number, known, changed, arrays, given, held, copied, slot = line.rstrip("\n").split("\t")
        summaries[int(number)] = dict(known=known == "1", changed=int(changed), arrays=int(arrays), given=int(given), held=int(held), copied=copied == "1")
    return names, summaries

PASS = 1 << 20                          # a pass of a loop has the number of the loop times this number more than the slot of its function

def read_objects(folder, name):
    makers, calls, sets = collections.defaultdict(set), collections.defaultdict(set), {"L": set(), "T": set(), "B": set()}
    for line in open(f"{folder}/{name}.objects"):
        parts = line.split()
        if parts[0] in "LTB":
            sets[parts[0]].add(int(parts[1]))
        elif parts[0] == "N":
            makers[int(parts[1]), int(parts[2])].add(parts[3])
        else:
            calls[int(parts[1]), int(parts[2]), parts[3]].add(parts[4])
    return makers, calls, sets

# The bytes taken at the end of the call at which the compiler can show the end of a sample, or None. `levels` is 0 for the method that made the value
# alone, 1 for the results of calls too, and 2 for the values that an argument holds too. With 3, a call gets one room for all new values that it leaves
# behind, so one of them that lives longer keeps the others. The second result says whether the run still reached it.
def find_shown_release(sample, makers, calls, levels):
    kinds = makers.get((sample["slot"] % PASS, abs(sample["type"])))
    if not kinds:
        return None, False
    before = None
    for check, is_marked in sample["checks"]:
        if check[1] >= PASS:
            continue
        if before is not None:
            if levels == 3:
                kinds = {kind for (slot, called, _), ends in calls.items() if slot == check[1] and called == before for kind in ends} or {"?"}
            else:
                kinds = set().union(*(calls.get((check[1], before, kind), {"?"}) for kind in kinds))
        kinds = kinds - {"-"}
        if not kinds:
            return check[4], is_marked
        if "?" in kinds or levels == 0 or levels == 1 and any(kind[0] == "H" for kind in kinds):
            return None, False
        before = check[1]
    return None, False

def find_release(sample, is_released):
    for check, is_marked in sample["checks"]:
        if is_released(check, is_marked):
            return check[4]
    return None

def find_peak(samples, releases, interval):
    events = []
    for number, sample in samples.items():
        events.append((sample["birth"], sample["weight"]))
        if releases[number] is not None:
            events.append((releases[number], -sample["weight"]))
    now = peak = 0
    for _, change in sorted(events):
        now += change
        peak = max(peak, now)
    return peak * interval / (1 << 20)

def main(folder, interval, names):
    folders = folder.split(",")
    folder = folders[0]
    for name in names:
        # The samples of each folder are those of one run with another seed.
        reports = [read_report(f"{part}/{name}.report") for part in folders]
        _, _, calls, total, grown = reports[0]
        samples = {(place, number): sample for place, report in enumerate(reports) for number, sample in report[0].items()}
        checks = [check for report in reports for check in report[1]]
        interval = int(sys.argv[2]) // len(folders)
        slots, summaries = read_slots(folder, name)
        weight = sum(sample["weight"] for sample in samples.values())
        print(f"\n== {name}: {len(samples)} samples, {len(checks)} checks", end="")
        if total:
            print(f", {total[0] / 2**20:.1f} MB taken in {total[1]} calls, the largest live size at a check {max([check[9] for check in checks], default=0) / 2**20:.1f} MB")
            print(f"   arrays: {grown[0]} grew in place, {grown[1]} moved, old blocks {grown[2] / 2**20:.1f} MB, of these in own pages {grown[3] / 2**20:.1f} MB")
        else:
            print()
        if not weight:
            continue
        broken_a = {check[1] for check in checks if check[7] > 0}
        broken_b = {check[1] for check in checks if check[5] > 0}
        is_call = lambda check: check[1] < PASS
        forms = [
            ("A, at the end of a call", lambda check, marked: is_call(check) and check[7] == 0 and not marked),
            ("A, the method holds it in each check", lambda check, marked: is_call(check) and check[7] == 0 and not marked and check[1] not in broken_a),
            ("A, also at the end of a loop pass", lambda check, marked: check[7] == 0 and not marked),
            ("A, the same in each check", lambda check, marked: check[7] == 0 and not marked and check[1] not in broken_a),
            ("B, at the end of a call", lambda check, marked: is_call(check) and check[5] == 0 and not marked),
            ("B, the method holds it in each check", lambda check, marked: is_call(check) and check[5] == 0 and not marked and check[1] not in broken_b),
            ("B, also at the end of a loop pass", lambda check, marked: check[5] == 0 and not marked),
            ("B, the same in each check", lambda check, marked: check[5] == 0 and not marked and check[1] not in broken_b),
            ("C, at the end of a call", lambda check, marked: is_call(check) and not marked),
            ("C, also at the end of a loop pass", lambda check, marked: not marked)]
        print(f"   {'share of the bytes that become free within':42}" + "".join(f"{label:>9}" for label, _ in RESIDENCES) + "   largest memory without a search, MB")
        for label, is_released in forms:
            print_form(label, {number: find_release(sample, is_released) for number, sample in samples.items()}, samples, weight, interval)
        if not os.path.exists(f"{folder}/{name}.objects"):
            continue
        makers, called, sets = read_objects(folder, name)
        for label, key in (("A, shown by the summary of today", "T"), ("A, shown with an object for each place", "L")):
            wrong = sum(sample["weight"] for sample in samples.values() for check, is_marked in sample["checks"] if check[1] in sets[key] and check[7] > 0)
            print_form(label, {number: next((check[4] for check, _ in sample["checks"] if check[1] in sets[key]), None) for number, sample in samples.items()},
                       samples, weight, interval, f", {len(sets[key])} methods, against the run {wrong}")
        shown = {number: find_shown_release(sample, makers, called, 2)[0] for number, sample in samples.items()}
        print_form("B, shown with an object for each place",
                   {number: next((check[4] for check, _ in sample["checks"] if shown[number] is not None and check[4] >= shown[number] and check[1] in sets["B"]), None)
                    for number, sample in samples.items()}, samples, weight, interval, f", {len(sets['B'])} methods")
        for label, levels in (("C, shown in the method that makes it", 0), ("C, shown, results too", 1), ("C, shown, values in arguments too", 2),
                              ("C, shown, one room for each call", 3)):
            found = {number: find_shown_release(sample, makers, called, levels) for number, sample in samples.items()}
            wrong = sum(sample["weight"] for number, sample in samples.items() if found[number][1])
            print_form(label, {number: release for number, (release, _) in found.items()}, samples, weight, interval, f", against the run {wrong} of {weight}")

        releasing = {slot for (slot, _), ends in makers.items() if "-" in ends} | {slot for (slot, _, _), ends in called.items() if "-" in ends}
        used = collections.Counter()
        for sample in samples.values():
            for check, _ in sample["checks"]:
                if check[1] in releasing:
                    used[check[1]] += 1
        print(f"   methods with a value whose end the compiler shows: {len(releasing)}, with {sum(calls.get(slot, (0, 0))[0] for slot in releasing) / 1e6:.1f} million calls, "
              f"of which {sum(calls.get(slot, (0, 0))[1] for slot in releasing) / 1e6:.1f} million took memory")

def print_form(label, releases, samples, weight, interval, note=""):
    shares = [sum(sample["weight"] for number, sample in samples.items() if releases[number] is not None and releases[number] - sample["birth"] <= limit) / weight
              for _, limit in RESIDENCES]
    print(f"   {label:42}" + "".join(f"{100 * share:8.1f}%" for share in shares) + f"   {find_peak(samples, releases, interval):8.1f}{note}")

if __name__ == "__main__":
    main(sys.argv[1], int(sys.argv[2]), sys.argv[3:])
