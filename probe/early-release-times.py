# Counts what programs of `probe/early-release.jl` use with different limits for the start of a search: the probe of step 1 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md, part 3. `runtime/Machine.c` needs `probe/early-release.patch`, which reads the limit from
# `GIULIA_SEARCH_SIZE`. The programs are those with `plain:` before the name. Without limits, the machine chooses its own one.
#
#   python3 probe/early-release-times.py <folder> <rounds> <limits in MB, with a comma between, or -> <name of a program> ...
#
# It prints the medians of the instructions, of the processor time and of the largest memory, and the smallest and the largest time.
import os, statistics, subprocess, sys, tempfile

def count_run(counter, folder, name, limit):
    environment = dict(os.environ)
    if limit:
        environment["GIULIA_SEARCH_SIZE"] = str(limit << 20)
    with tempfile.NamedTemporaryFile() as counts, open(f"{folder}/plain:{name}.request") as request:
        runtime = open(f"{folder}/runtime").read()
        answer = subprocess.run([counter, "--fixed-addresses", counts.name, runtime, "run-functions", f"{folder}/plain:{name}.code"],
                                stdin=request, stdout=subprocess.PIPE, env=environment, check=True).stdout
        words = counts.read().decode().split("\n")[-2].split()
    numbers = dict(zip(words[::2], map(int, words[1::2])))
    # The answer starts with the outcome of the call, and 0 says that it came back.
    if numbers["status"] != 0 or int.from_bytes(answer[:8], "little") != 0:
        sys.exit(f"{name} failed: {answer[:400]}")
    return numbers

def main(folder, rounds, limits, names):
    counter = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "process-counts")
    for name in names:
        print(f"{name}: limit MB, instructions in 10^9, processor time in s (median, smallest, largest), largest memory in MB")
        rows = {limit: [] for limit in limits}
        for _ in range(rounds):
            for limit in limits:
                rows[limit].append(count_run(counter, folder, name, limit))
        for limit in limits:
            get = lambda key: [numbers[key] for numbers in rows[limit]]
            times = [time / 1e9 for time in get("processor_ns")]
            print(f"  {limit or 'own':>5}  {statistics.median(get('instructions')) / 1e9:7.3f}  {statistics.median(times):6.3f} {min(times):6.3f} {max(times):6.3f}"
                  f"  {statistics.median(get('largest_kB')) / 1024:6.0f}")

if __name__ == "__main__":
    limits = [0] if sys.argv[3] == "-" else [int(limit) for limit in sys.argv[3].split(",")]
    main(sys.argv[1], int(sys.argv[2]), limits, sys.argv[4:])
