# Reads the lines of `GIULIA_SEARCH_STEPS`: the steps of each search of each process, and the trial of the marks. It prints them for the processes with the most search time.
#
#   python3 probe/search-steps-report.py <file> [<count of the processes>]
import collections, statistics, sys

STEPS = ["roots", "shared", "old_marks", "marks", "free", "moves", "corrections", "end"]
# The steps that helpers can divide: the marks, and each walk over pages. The words of the stack and the pages that a copy shares are a small part.
DIVIDED = ["old_marks", "marks", "free", "moves", "corrections", "end"]

processes, trials = collections.defaultdict(list), collections.defaultdict(list)
for line in open(sys.argv[1]):
    kind, *parts = line.split()
    fields = dict(part.split("=") for part in parts)
    if kind == "search":
        processes[fields["process"]].append({name: int(value) for name, value in fields.items()})
    elif int(fields["round"]) > 0:
        trials[fields["form"], int(fields["threads"])].append({name: int(value) for name, value in fields.items() if name != "form"})

def time_of(search, names=STEPS): return sum(search[f"{name}_ns"] for name in names) / 1e9

count = int(sys.argv[2]) if len(sys.argv) > 2 else 2
for process, searches in sorted(processes.items(), key=lambda item: -sum(map(time_of, item[1])))[:count]:
    total = sum(map(time_of, searches))
    live = [search["old_bytes"] + search["new_bytes"] for search in searches]
    print(f"\n== process {process}: {len(searches)} searches ({sum(1 for search in searches if not search['done'])} gave up), {total:.2f} s together, the longest {max(map(time_of, searches)):.3f} s; "
          f"{searches[-1]['taken'] / 1e9:.1f} GB taken at the last one")
    for name in STEPS:
        print(f"   {name:12}{sum(search[f'{name}_ns'] for search in searches) / 1e9:9.3f} s {100 * sum(search[f'{name}_ns'] for search in searches) / 1e9 / total:6.1f} %")
    print(f"   steps that can be divided: {100 * sum(time_of(search, DIVIDED) for search in searches) / total:.1f} %")
    old, new, marked = (sum(search[name] for search in searches) for name in ("old_bytes", "new_bytes", "values"))
    print(f"   marked: {(old + new) / 1e9:.2f} GB in {marked / 1e6:.1f} million values; {100 * old / (old + new):.1f} % of the bytes are of old values")
    if any(search["old_marks_ns"] for search in searches):
        first, rest = (sum(search[f"{name}_ns"] for search in searches) for name in ("old_marks", "marks"))
        print(f"   the marks of old values: {100 * first / (first + rest):.1f} % of the time, and {100 * sum(search['old_values'] for search in searches) / marked:.1f} % of the values")
    before = sum(search["old_before"] for search in searches)
    if any(search["touched"] for search in searches):
        print(f"   old values with a reference to a new one: {100 * sum(search['touched_bytes'] for search in searches) / before:.2f} % of the old bytes, "
              f"{100 * 512 * sum(search['touched_cards'] for search in searches) / before:.2f} % as parts of 512 bytes")
    print(f"   live bytes at a search: the largest {max(live) / 1e9:.2f} GB, at the last one {live[-1] / 1e9:.2f} GB; pages before a search at most {max(search['pages'] for search in searches) * 65536 / 1e9:.2f} GB")
    print("   search: s, live GB, new live GB, taken GB before it")
    taken = 0
    for search in searches:
        print(f"      {search['number']:4}{time_of(search):8.3f}{(search['old_bytes'] + search['new_bytes']) / 1e9:8.2f}{search['new_bytes'] / 1e9:8.2f}{(search['taken'] - taken) / 1e9:8.2f}")
        taken = search["taken"]

if trials:
    today = statistics.median(trial["time_ns"] for trial in trials["today", 1])
    size = trials["today", 1][0]
    print(f"\n== the trial of the marks: {size['values'] / 1e6:.2f} million values, {size['bytes'] / 1e9:.2f} GB, medians of {len(trials['today', 1])} rounds, the smallest and the largest")
    for (form, threads), rounds in trials.items():
        times = [trial["time_ns"] for trial in rounds]
        equal = "" if form == "today" else ", the marks are equal" if all(trial["equal"] for trial in rounds) else ", THE MARKS ARE DIFFERENT"
        print(f"   {form:9}{threads:3} threads {statistics.median(times) / 1e6:9.1f} ms ({min(times) / 1e6:.1f} to {max(times) / 1e6:.1f}), {today / statistics.median(times):5.2f} times as fast as today{equal}")
