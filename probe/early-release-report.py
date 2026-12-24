# Reads the reports of `probe/early-release.jl` and of `probe/early-release-objects.jl`, and prints how many of the bytes of a run each form of the
# early release can free, and for how many of them the compiler can show it. `<seeds>` are those of the runs of `early-release.sh`, with a comma between.
#
#   python3 probe/early-release-report.py <folder> <bytes between two samples> <seeds> <name of a program> ...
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
    names = {}
    for line in open(f"{folder}/{name}.slots"):
        number, slot = line.rstrip("\n").split("\t")
        names[int(number)] = slot
    return names

PASS = 1 << 20                          # a pass of a loop has the number of the loop times this number more than the slot of its function

def read_objects(folder, name, way):
    makers, calls, unknown = collections.defaultdict(set), collections.defaultdict(set), set()
    for line in open(f"{folder}/{name}.{way}.objects"):
        parts = line.split()
        if parts[0] == "U":
            unknown.add(int(parts[1]))
        elif parts[0] == "N":
            makers[int(parts[1]), int(parts[2])].add(parts[3])
        else:
            calls[int(parts[1]), int(parts[2]), parts[3]].add(parts[4])
    called = collections.defaultdict(set)
    for slot, target, _ in calls:
        called[slot].add(target)
    return makers, calls, called, unknown

# The name of the function in a slot, without the words before it and the types behind it.
def get_function_name(slot):
    return slot.split("(")[0].split(" ")[-1]

# What the facts say about the end of a sample: the bytes taken at the end of the call that can free it, or None, then whether the run still reached it, and then
# why they do not say it. `forms` has the first letters of the forms that the release can follow out of a call.
def find_shown_release(sample, objects, names, forms):
    makers, calls, called, unknown = objects
    slot = sample["slot"] % PASS
    kinds = makers.get((slot, abs(sample["type"])))
    if not kinds:
        return None, False, ("no place", names.get(slot), names.get(abs(sample["type"])))
    before, reason = None, None
    for check, is_marked in sample["checks"]:
        if check[1] >= PASS:
            continue
        old_kinds = kinds
        if before is not None:
            targets = [before] if before in called[check[1]] else [target for target in called[check[1]] if get_function_name(names[target]) == get_function_name(names[before])]
            found = set()
            for target in targets:
                for kind in kinds:
                    found |= calls.get((check[1], target, kind), set())
                if (check[1], target, "?") in calls:
                    found.add("?")
            if not targets or not found:
                return None, False, ("no call", names.get(check[1]), names.get(before), sorted(kinds))
            kinds = found
        kinds = kinds - {"-"}
        if not kinds:
            return check[4], is_marked, None
        if any(kind[0] in "?X" or kind[0] not in forms for kind in kinds):
            return None, False, ("form " + ",".join(sorted(kind for kind in kinds if kind[0] in "?X" or kind[0] not in forms)), names.get(check[1]), names.get(before))
        if not is_marked and not reason:
            reason = "dead, but it leaves the call", names.get(check[1]), sorted(kinds), "from", names.get(before), sorted(old_kinds), "made by", names.get(slot)
        before = check[1]
    return None, False, reason or ("alive", names.get(slot), sorted(kinds))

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

def main(folder, interval, seeds, names):
    for name in names:
        reports = [read_report(f"{folder}/{name}.{seed}.report") for seed in seeds]
        _, _, calls, total, grown = reports[0]
        samples = {(place, number): sample for place, report in enumerate(reports) for number, sample in report[0].items()}
        checks = [check for report in reports for check in report[1]]
        slots = read_slots(folder, name)
        weight = sum(sample["weight"] for sample in samples.values())
        print(f"\n== {name}: {len(samples)} samples, {len(checks)} checks", end="")
        if total:
            print(f", {total[0] / 2**20:.1f} MB taken in {total[1]} calls, the largest live size at a check {max([check[9] for check in checks], default=0) / 2**20:.1f} MB")
            print(f"   arrays: {grown[0]} grew in place, {grown[1]} moved, old blocks {grown[2] / 2**20:.1f} MB, of these in own pages {grown[3] / 2**20:.1f} MB")
        else:
            print()
        if not weight:
            continue
        is_call = lambda check: check[1] < PASS
        forms = [
            ("C, at the end of a call", lambda check, marked: is_call(check) and not marked),
            ("C, also at the end of a loop pass", lambda check, marked: not marked)]
        print(f"   {'share of the bytes that become free within':42}" + "".join(f"{label:>9}" for label, _ in RESIDENCES) + "   largest memory without a search, MB")
        for label, is_released in forms:
            print_form(label, {number: find_release(sample, is_released) for number, sample in samples.items()}, samples, weight, interval)
        ways = [way for way in ("today", "one", "groups", "sets") if os.path.exists(f"{folder}/{name}.{way}.objects")]
        for way in ways:
            objects = read_objects(folder, name, way)
            for label, forms in (("in the method that makes it", ""), ("results too", "MP"), ("blocks of arrays too", "MPA"), ("all forms", "MPAORK")):
                found = {number: find_shown_release(sample, objects, slots, forms) for number, sample in samples.items()}
                wrong = sum(sample["weight"] for number, sample in samples.items() if found[number][1])
                print_form(f"{way}: {label}", {number: release for number, (release, _, _) in found.items()}, samples, weight, interval, f", against the run {wrong} of {weight}")
        if not ways:
            continue
        reasons = collections.Counter()
        for number, sample in samples.items():
            if found[number][2] and any(is_call(check) and not marked for check, marked in sample["checks"]):
                reasons[found[number][2][0], str(found[number][2][1:])] += sample["weight"]
        print("   not shown, but dead at the end of a call, with all forms, " + ways[-1] + ":")
        for (reason, place), count in reasons.most_common(int(os.environ.get("REASONS", "12"))):
            print(f"      {100 * count / weight:5.1f}%  {reason}: {place}")
        makers, called_ends = objects[0], objects[1]
        releasing = {slot for (slot, _), ends in makers.items() if "-" in ends} | {slot for (slot, _, _), ends in called_ends.items() if "-" in ends}
        print(f"   methods with a value whose end the compiler shows: {len(releasing)}, with {sum(calls.get(slot, (0, 0))[0] for slot in releasing) / 1e6:.1f} million calls, "
              f"of which {sum(calls.get(slot, (0, 0))[1] for slot in releasing) / 1e6:.1f} million took memory; nothing is known about {len(objects[3])} methods")

def print_form(label, releases, samples, weight, interval, note=""):
    shares = [sum(sample["weight"] for number, sample in samples.items() if releases[number] is not None and releases[number] - sample["birth"] <= limit) / weight
              for _, limit in RESIDENCES]
    print(f"   {label:42}" + "".join(f"{100 * share:8.1f}%" for share in shares) + f"   {find_peak(samples, releases, interval):8.1f}{note}")

if __name__ == "__main__":
    seeds = sys.argv[3].split(",")
    main(sys.argv[1], int(sys.argv[2]) // len(seeds), seeds, sys.argv[4:])
