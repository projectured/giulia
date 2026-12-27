# Calculates the seconds of a check with each way of section 10 of the plan plan/pending/a-task-has-a-memory-of-its-own.md. Every input is measured, and every output is calculated.
#
#   python3 probe/calculate-ways.py <seconds of the check> <steps file, marks by age> <steps file, hooks> <arena report, or -> <speed of the marks with 8 threads> <cost of the check at a write, in %>
#
# It takes the process with the most search time, and it assumes that all of its searches lie on the way of the answer. This is so when one process does the check.
import collections, os, sys

seconds, steps_file, hooks_file, arenas_file, speed, check = float(sys.argv[1]), *sys.argv[2:5], float(sys.argv[5]), float(sys.argv[6])
STEPS = ["roots", "shared", "old_marks", "marks", "free", "moves", "corrections", "end"]
DIVIDED = ["old_marks", "marks", "free", "moves", "corrections", "end"]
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

searches = read_searches(steps_file)
# Only a run with the hooks counts the old values with a reference to a new one. Its searches come at the same places, so the number of a search joins the two runs.
hooked = {search["number"]: search["touched_bytes"] / max(search["old_before"], 1) for search in read_searches(hooks_file)}
assert len(hooked) == len(searches), "the two runs have different searches"
def together(name): return sum(search[f"{name}_ns"] for search in searches) / 1e9
total, divided = sum(map(together, STEPS)), sum(map(together, DIVIDED))
work = seconds - total
new_bytes = sum(search["new_bytes"] for search in searches)
walk = together("marks") / new_bytes                                     # seconds for each byte of a walk over new values
live, taken = max(search["old_bytes"] + search["new_bytes"] for search in searches), searches[-1]["taken"]
delay = max(searches[place]["taken"] - (searches[place - 1]["taken"] if place else 0) for place in range(len(searches)))

rows = [("today", total, work, live + delay)]
if arenas_file != "-":
    taken_a, free, kept = 0, 0, 0
    for line in open(arenas_file):
        key, *parts = line.split()
        if key == "Z": taken_a = int(parts[0])
        elif key == "K":
            count, made, by_writes, by_result = map(int, parts[1:5])
            joined = int(parts[-1].split(":")[1])
            free, kept = free + made - by_writes - by_result - joined, kept + by_writes + by_result
    share = free / taken_a
    print(f"A: {100 * share:.1f} % of the new bytes are free at the end of a question, and its walks read {kept / 1e9:.2f} GB")
    late = total * (1 - share) + walk * kept
    rows += [("A, a search after as many bytes as today", late, work, live + delay), ("A, as many searches as today", total + walk * kept, work, live + delay * (1 - share))]
    rows.append(("A and B, 8 threads for a search", (total - divided + divided / speed) * (1 - share) + walk * kept, work, live + delay))
rows.append((f"B, 8 threads, marks {speed} times faster", total - divided + divided / speed, work, live + delay))

# C: a quick search does the steps for the new values, and reads the old values with a reference to a new one. A full search comes when two times as much lives as after the last full one.
quick, full, count, last_full = dict.fromkeys(STEPS, 0.0), dict.fromkeys(STEPS, 0.0), 0, 0
for search in searches:
    lives = search["old_bytes"] + search["new_bytes"]
    is_full = last_full == 0 or lives > 2 * last_full
    if is_full: count, last_full = count + 1, lives
    touched, new = hooked[search["number"]], search["new_bytes"] / lives
    part = {"old_marks": touched, "corrections": new + touched}
    for name in STEPS: (full if is_full else quick)[name] += search[f"{name}_ns"] / 1e9 * (1 if is_full else part.get(name, 1))
def divide(parts): return sum(value / (speed if name in DIVIDED else 1) for name, value in parts.items())
print(f"C: {count} full searches with {sum(full.values()):.2f} s, and {len(searches) - count} quick ones with {sum(quick.values()):.2f} s; the check at each write is {check} % of the work")
checked_work = work * (1 + check / 100)
rows.append(("C, one thread", sum(quick.values()) + sum(full.values()), checked_work, live + delay))
rows.append(("B and C, 8 threads", divide(quick) + divide(full), checked_work, live + delay))
# The five places of the plan the-compiler-makes-less-garbage.md made this share of the new bytes of a `set` of 9,197 functions on 2026-12-24. The work that makes the garbage is not in the row.
GARBAGE = 0.28
rows.append((f"the compiler makes {100 * GARBAGE:.0f} % less garbage", total * (1 - GARBAGE), work, live + delay))

print(f"{len(searches)} searches with {total:.2f} s in a check of {seconds} s; the largest live bytes {live / 1e9:.2f} GB, {taken / 1e9:.1f} GB taken\n")
print(f"{'way':44}{'searches s':>12}{'check s':>10}{'of today':>10}{'8 threads, s':>14}{'memory GB':>11}")
for name, search_time, work_time, memory in rows:
    print(f"{name:44}{search_time:12.1f}{search_time + work_time:10.1f}{100 * (search_time + work_time) / seconds:9.0f} %{search_time + work_time / WORK_SPEED:14.1f}{memory / 1e9:11.2f}")
