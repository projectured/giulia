# Calculates the seconds of a check with each way of section 10 of the plan plan/pending/a-task-has-a-memory-of-its-own.md. Every input is measured, and every output is calculated.
#
#   python3 probe/calculate-ways.py <seconds of the check> <steps files of the quiet runs, with commas> <steps file, marks by age> <steps file, hooks> <arena report>
#                                   <speed of the marks with 8 threads> <the same with a fetch ahead> <speed of the marks with 1 thread and a fetch ahead> <price of the check at a write, in %>
#
# It takes the process with the most search time, and it assumes that all of its searches lie on the way of the answer. This is so when one process does the check.
import collections, statistics, sys

seconds, quiet_files, age_file, hooks_file, arenas_file = float(sys.argv[1]), sys.argv[2].split(","), *sys.argv[3:6]
speed, ahead_speed, ahead_one, check = map(float, sys.argv[6:10])
STEPS = ["roots", "shared", "old_marks", "marks", "free", "moves", "corrections", "end"]
MARKS = ["old_marks", "marks"]
DIVIDED = MARKS + ["free", "moves", "corrections", "end"]
# A program with 8 threads does the work outside of the searches this many times faster: 73 s and 40 s with 33.6 s of searches, from the probe of the processors.
WORK_SPEED = (73 - 33.6) / (40 - 33.6)

def read_searches(path):
    processes = collections.defaultdict(list)
    for line in open(path):
        kind, *parts = line.split()
        if kind == "search":
            fields = dict(part.split("=") for part in parts)
            processes[fields["process"]].append({name: int(value) for name, value in fields.items()})
    return max(processes.values(), key=lambda all: sum(search[f"{name}_ns"] for search in all for name in STEPS))

# The searches of all runs come at the same places, so the number of a search joins the runs. A time is the median of the quiet runs. The run with the marks by age gives the share of the
# marks for old values, and the run with the hooks gives the old values with a reference to a new one.
quiet = [read_searches(path) for path in quiet_files]
by_age, hooked = read_searches(age_file), read_searches(hooks_file)
assert {len(run) for run in quiet + [by_age, hooked]} == {len(by_age)}, "the runs have different searches"
searches = []
for place, (age, hook) in enumerate(zip(by_age, hooked)):
    search = {name: statistics.median(run[place][f"{name}_ns"] for run in quiet) / 1e9 for name in STEPS}
    old_share = age["old_marks_ns"] / (age["old_marks_ns"] + age["marks_ns"])
    search["old_marks"], search["marks"] = search["marks"] * old_share, search["marks"] * (1 - old_share)
    search.update(lives=age["old_bytes"] + age["new_bytes"], new_bytes=age["new_bytes"], taken=age["taken"], touched=hook["touched_bytes"] / max(hook["old_before"], 1))
    searches.append(search)

today = {name: sum(search[name] for search in searches) for name in STEPS}
work = seconds - sum(today.values())
walk = today["marks"] / sum(search["new_bytes"] for search in searches)              # seconds for each byte of a walk over new values
live = max(search["lives"] for search in searches)
delay = max(search["taken"] - (searches[place - 1]["taken"] if place else 0) for place, search in enumerate(searches))

def fetch_ahead(parts): return sum(value / (ahead_one if name in MARKS else 1) for name, value in parts.items())
# The helpers divide the marks as in the trial, and the other steps as marks without a fetch ahead. The trial did not measure those.
def divide(parts, marks_speed): return sum(value / (marks_speed if name in MARKS else speed if name in DIVIDED else 1) for name, value in parts.items())

taken_a = free = kept = 0
for line in open(arenas_file):
    key, *parts = line.split()
    if key == "Z": taken_a = int(parts[0])
    elif key == "K":
        count, made, by_writes, by_result = map(int, parts[1:5])
        free, kept = free + made - by_writes - by_result - int(parts[-1].split(":")[1]), kept + by_writes + by_result
share = free / taken_a

# C: a quick search does the steps for the new values, and reads the old values with a reference to a new one. A full search comes when two times as much lives as after the last full one.
short, full_count, last_full = dict.fromkeys(STEPS, 0.0), 0, 0
for search in searches:
    is_full = last_full == 0 or search["lives"] > 2 * last_full
    if is_full: full_count, last_full = full_count + 1, search["lives"]
    part = {"old_marks": search["touched"], "corrections": search["new_bytes"] / search["lives"] + search["touched"]}
    for name in STEPS: short[name] += search[name] * (1 if is_full else part.get(name, 1))
checked = work * (1 + check / 100)
# The five places of the plan the-compiler-makes-less-garbage.md made this share of the new bytes of a `set` of 9,197 functions on 2026-12-24. The work that makes the garbage is not in the row.
GARBAGE = 0.28

all_today, most = sum(today.values()), live + delay
rows = [
    ("today", all_today, work, most),
    ("the marks fetch ahead (F)", fetch_ahead(today), work, most),
    (f"the compiler makes {100 * GARBAGE:.0f} % less garbage", all_today * (1 - GARBAGE), work, most),
    ("A", all_today * (1 - share) + walk * kept, work, most),
    ("B, 8 threads", divide(today, speed), work, most),
    ("C", sum(short.values()), checked, most),
    ("F and less garbage", fetch_ahead(today) * (1 - GARBAGE), work, most),
    ("F and A", fetch_ahead(today) * (1 - share) + walk * kept, work, most),
    ("F and B, 8 threads", divide(today, ahead_speed), work, most),
    ("F and C", fetch_ahead(short), checked, most),
    ("F, A and B, 8 threads", divide(today, ahead_speed) * (1 - share) + walk * kept, work, most),
    ("F, B and C, 8 threads", divide(short, ahead_speed), checked, most),
    ("A, with as many searches as today", all_today + walk * kept, work, live + delay * (1 - share)),
]
print(f"{len(searches)} searches with {all_today:.2f} s in a check of {seconds} s, {100 * all_today / seconds:.0f} %; the largest live bytes {live / 1e9:.2f} GB, {searches[-1]['taken'] / 1e9:.1f} GB taken")
print(f"A: {100 * share:.1f} % of the new bytes are free at the end of a question, and the ends of the blocks read {kept / 1e9:.2f} GB in {walk * kept:.1f} s")
print(f"C: {full_count} full searches and {len(searches) - full_count} quick ones; the check at each write is {check} % of the work\n")
print(f"{'way':36}{'searches s':>12}{'1 thread, s':>13}{'of today':>10}{'8 threads, s':>14}{'of today':>10}{'memory GB':>11}")
eight_today = all_today + work / WORK_SPEED
for name, search_time, work_time, memory in rows:
    one, eight = search_time + work_time, search_time + work_time / WORK_SPEED
    print(f"{name:36}{search_time:12.1f}{one:13.1f}{100 * one / seconds:8.0f} %{eight:14.1f}{100 * eight / eight_today:8.0f} %{memory / 1e9:11.2f}")
