# Reads the report of `open-arenas.sh`, and prints what the blocks of a run made, what stayed at their ends, and which writes break the rule of an arena: the probe of the
# open arenas, step 7 of the plan plan/pending/a-part-of-a-program-runs-without-a-search.md. A block is the computation of the answer of one question.
#
#   python3 probe/open-arenas-report.py <folder> <name of a program, or the name of a report of open-arenas-server.jl> ...
import re, sys, os

SIZES = ["1 KB", "4 KB", "16 KB", "64 KB", "256 KB", "1 MB", "4 MB", "16 MB", "more"]
ZONES = re.findall(r'"([^"]+)"', open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "open-arenas.patch")).read().split("zones = [", 1)[1].split("]", 1)[0])

def main(folder, name):
    kinds, zones, writes = {}, {}, []
    # A process of the server writes the names of the types into its report, and the build of the server has the names of the functions.
    is_server = not os.path.exists(f"{folder}/{name}.arenas")
    path = f"{folder}/{name}" if is_server else f"{folder}/{name}.arenas"
    names = dict(line.rstrip("\n").split("\t") for line in open(f"{folder}/{name}.slots")) if not is_server else \
        dict(line.rstrip("\n").split(" ", 1) for line in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../build/slots")))
    questions = {int(number): kind for kind, number in re.findall(r"^const (ASK_\w+) = (\d+)", open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../compiler/Question.gl")).read(), re.M)}
    questions.update({65 + index: zone for index, zone in enumerate(ZONES)})
    for line in open(path):
        if line.startswith("S "):
            slot, text = line[2:].rstrip("\n").split("\t")
            names[slot] = text
            continue
        key, *parts = line.split()
        if key == "Z":
            total, freed, inside, most, deepest, searches, search_time, freed_later, lost, given_up, given_up_size = map(int, parts)
        elif key == "K":
            kinds[int(parts[0])] = list(map(int, parts[1:5])) + [[tuple(map(int, part.split(":"))) for part in parts[5:]]]          # the last pair is that of the joined blocks
        elif key == "O":
            zones[int(parts[0])] = int(parts[1])
        else:
            writes.append(list(map(int, parts)))
    blocks = sum(kind[0] for kind in kinds.values())
    if blocks == 0:
        print(f"\n== {name}: {total / 1e6:.1f} MB (10^6 bytes) taken, no block")
        return
    print(f"\n== {name}: {total / 1e6:.1f} MB (10^6 bytes) taken, {100 * inside / total:.1f} % in {blocks} blocks, {100 * freed / total:.1f} % free at the end of a block, "
          f"the largest memory {most / 1e6:.1f} MB with {searches} searches of {search_time / 1e6:.0f} ms together, at most {deepest} blocks in each other")
    joined_count, joined_size = (sum(kind[4][-1][part] for kind in kinds.values()) for part in (0, 1))
    print(f"   {joined_count} blocks join. Without the free bytes of these blocks, {100 * (freed - joined_size) / total:.1f} % of all bytes are free at the end of a block, and {100 * (freed - joined_size + freed_later) / total:.1f} % "
          f"with those that a block around them frees")
    print(f"   a search gave up {given_up} open blocks, with {given_up_size / 1e6:.0f} MB that were not free")
    print(f"   {'question':24}{'blocks':>8}{'made MB':>9}{'free %':>8}{'stay by a write MB':>20}{'the result MB':>15}{'free KB, mean':>15}{'share of all free %':>21}{'joined':>8}{'their free MB':>15}")
    for number, (count, made, by_writes, by_result, sizes) in sorted(kinds.items(), key=lambda item: -item[1][1]):
        free = made - by_writes - by_result
        print(f"   {questions.get(number, str(number)):24}{count:8}{made / 1e6:9.1f}{100 * free / max(made, 1):8.1f}{by_writes / 1e6:20.1f}{by_result / 1e6:15.1f}{free / count / 1e3:15.1f}{100 * free / freed:21.1f}{sizes[-1][0]:8}{sizes[-1][1] / 1e6:15.1f}")
    print("   blocks by what becomes free at their end:")
    passed_count = passed_size = 0
    for place, size in enumerate(SIZES):
        count, bytes_free = (sum(kind[4][place][part] for kind in kinds.values()) for part in (0, 1))
        passed_count, passed_size = passed_count + count, passed_size + bytes_free
        print(f"      below {size:7}{count:8} blocks, together {100 * passed_count / blocks:5.1f} %{bytes_free / 1e6:9.1f} MB, together {100 * passed_size / freed:5.1f} %")
    print("   the bytes outside of the blocks:")
    for zone, size in sorted(zones.items(), key=lambda item: -item[1]):
        print(f"      {size / 1e6:8.1f} MB  {ZONES[zone - 1]}")
    outside, inside_count, same, broken, notes, kept, moved = (sum(write[place] for write in writes) for place in range(3, 10))
    print(f"   writes of references: {outside / 1e6:.2f} million outside of blocks, {inside_count / 1e6:.2f} million in blocks; in {100 * same / inside_count:.1f} % of these the owner lies in the same block, "
          f"and {broken} put a value of the block into an older one, at {sum(1 for write in writes if write[6])} places:")
    for slot, node, kind, _, count, _, broken, notes, kept, moved, joins, copies in sorted((write for write in writes if write[7]), key=lambda write: (write[6] == 0, -write[6])):
        what = f"{broken:7} of {count:7} writes, {moved / 1e6:6.2f} MB" if broken else f"{notes:7} times only a new block for an array"
        print(f"      {what:44}  {names.get(str(slot), 'a write of the machine')} | {names.get(str(kind), kind)} | node {node} | slot {slot} | {joins} joins, {copies} copies")

for name in sys.argv[2:]:
    main(sys.argv[1], name)
