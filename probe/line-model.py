# A model of the number of lines of `main` after many merges, without a `collect`, for plan/pending/a-collect-changes-no-program-that-stays.md. A merge writes no program
# when `main` did not move since the branch: `main` then takes the program of the branch, as in the server.
#
#   python3 probe/line-model.py [<merges>]
#
# The rules: `first writer` is the one of today. `oldest branch` lets only the oldest branch of a program go on with its line. `join 2` is `first writer`, and a new line also
# takes the rows of the lines before it, up to the last line that has at most 2 times the rows of the lines after it. `count 2` is the rule of the server: `join 2`, but it counts
# rows and not different functions, and the count of a line stops one row above this limit.
import random, sys

FUNCTIONS = 1000

class Model:
    def __init__(self, rule, seed, functions):
        self.rule, self.random, self.functions = rule, random.Random(seed), functions
        self.line, self.last, self.start = {1: 1}, {1: 1}, {1: None}   # of a program; the last program and the start of a line: a program, or None
        self.rows = {1: [(1, k) for k in range(functions)]}            # of a line: the program and the function of each row, in their order
        self.count, self.copied, self.largest = 1, 0, 0
        self.branches, self.ages, self.age = {"main": 1}, {"main": 0}, 0

    def visible(self, line, program):
        return {k for p, k in self.rows[line] if p <= program}

    def write(self, name, parent, keys):
        self.count += 1
        number, line = self.count, self.line[parent]
        takes = self.last[line] == parent
        if self.rule == "oldest branch" and any(p == parent and self.ages[b] < self.ages[name] for b, p in self.branches.items() if b != name):
            takes = False
        if takes:
            self.rows[line] += [(number, k) for k in keys]
        else:
            line, own, before = number, set(keys), parent
            if self.rule.startswith("count"):
                factor, count, taken, place = int(self.rule.split()[1]), len(own), set(own), parent
                while place is not None:
                    keys_of_line = [k for p, k in self.rows[self.line[place]] if p <= place]
                    counted = min(len(keys_of_line), factor * count + 1)
                    is_small = counted <= factor * count
                    count += counted
                    taken |= set(keys_of_line)
                    place = self.start[self.line[place]]
                    if is_small:
                        own, before = set(taken), place
            elif self.rule.startswith("join"):
                # Take all lines up to the last one whose rows are at most `factor` times those of the new line before it.
                factor, joined, place = int(self.rule.split()[1]), set(own), parent
                while place is not None:
                    seen = self.visible(self.line[place], place)
                    is_small = len(seen) <= factor * len(joined)
                    joined |= seen
                    place = self.start[self.line[place]]
                    if is_small:
                        own, before = set(joined), place
            self.copied += len(own) - len(keys)
            self.largest = max(self.largest, len(own) - len(keys))
            self.rows[line], self.start[line] = [(number, k) for k in own], before
        self.line[number], self.last[line] = line, number
        return number

    def depth(self, program):
        count = 0
        while program is not None:
            count, program = count + 1, self.start[self.line[program]]
        return count

def simulate(rule, agents, merges, seed, edits=5, is_chain=False, functions=FUNCTIONS, new_part=0):
    model = Model(rule, seed, functions)
    rnd, work = model.random, {}
    def fork(name):
        source = "main"
        if is_chain and len(model.branches) > 1:
            source = max(model.branches, key=lambda b: model.ages[b])
        model.age += 1
        model.branches[name], model.ages[name] = model.branches[source], model.age
        work[name] = [rnd.randint(1, 2 * edits - 1), model.branches["main"], set()]
    for agent in range(agents):
        fork(agent)
    done, most = 0, 0
    while done < merges:
        agent = rnd.choice(list(work))
        left, base, keys = work[agent]
        if left > 0:
            new_keys = {rnd.randrange(model.functions)}
            if new_part > 0 and rnd.random() < new_part:
                # A new function has four rows: its name, its place, its content and its short number.
                new_keys = set(range(model.functions, model.functions + 4))
                model.functions += 4
            keys |= new_keys
            work[agent][0] -= 1
            model.branches[agent] = model.write(agent, model.branches[agent], new_keys)
        else:
            main = model.branches["main"]
            model.branches["main"] = model.branches[agent] if main == base else model.write("main", main, keys)
            del model.branches[agent], model.ages[agent]
            done += 1
            fork(agent)
        most = max(most, model.depth(model.branches[agent]))
    return model.depth(model.branches["main"]), most, model.copied / model.count, model.largest

if __name__ == "__main__":
    merges = int(sys.argv[1]) if len(sys.argv) > 1 else 2000
    print("rule           agents  lines of main  most lines of a branch  copied rows for each program, and the most for one")
    for rule in ("first writer", "oldest branch", "join 1", "join 2", "join 4", "count 2"):
        for agents in (1, 4, 16):
            main, most, copied, largest = simulate(rule, agents, merges, 1)
            print(f"{rule:14} {agents:6} {main:14} {most:23} {copied:12.1f} {largest:6}")
    for rule in ("first writer", "join 1", "join 2", "join 4", "count 2"):
        print(f"{rule}, each branch made from the newest branch, 4 agents, {merges // 5} merges:", simulate(rule, 4, merges // 5, 1, is_chain=True))
    print(f"a program that grows from 5 rows, half of its edits make a function, {merges // 2} merges:")
    for rule in ("join 2", "count 2"):
        for agents in (4, 16):
            print(f"{rule:14} {agents:6}", simulate(rule, agents, merges // 2, 1, functions=5, new_part=0.5))
