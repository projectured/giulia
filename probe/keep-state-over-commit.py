# Does one connection of SQLite keep its read state over its own COMMIT, while a SELECT has a row? It checks the first way of decision 230 with the C library of
# SQLite alone: another process writes and makes checkpoints directly after the COMMIT, while a write is open, and at random times. It has no server.
#
#   python3 probe/keep-state-over-commit.py libsqlite3.so.0 10        # 10 seconds of random times
import ctypes, os, shutil, subprocess, sys, tempfile, time

library = ctypes.CDLL(sys.argv[1])
P, I = ctypes.c_void_p, ctypes.c_int
library.sqlite3_libversion.restype = ctypes.c_char_p
library.sqlite3_errmsg.restype = ctypes.c_char_p
library.sqlite3_errmsg.argtypes = [P]
library.sqlite3_exec.argtypes = [P, ctypes.c_char_p, P, P, P]
library.sqlite3_prepare_v2.argtypes = [P, ctypes.c_char_p, I, ctypes.POINTER(P), P]
for name in ("step", "reset", "finalize"): getattr(library, "sqlite3_" + name).argtypes = [P]
library.sqlite3_column_int64.argtypes = [P, I]; library.sqlite3_column_int64.restype = ctypes.c_int64
library.sqlite3_busy_timeout.argtypes = [P, I]
library.sqlite3_extended_errcode.argtypes = [P]
library.sqlite3_close.argtypes = [P]
ROW, DONE, BUSY = 100, 101, 5
EMPTY_WRITE = "UPDATE code_file SET number = number WHERE 0"

class Connection:
    def __init__(self, path):
        self.handle = P()
        assert library.sqlite3_open(path.encode(), ctypes.byref(self.handle)) == 0
        library.sqlite3_busy_timeout(self.handle, 600000)          # as `open_store`
        self.run("PRAGMA synchronous = NORMAL; PRAGMA wal_autocheckpoint = 0; PRAGMA journal_size_limit = 16777216")
    def try_run(self, text): return library.sqlite3_exec(self.handle, text.encode(), None, None, None)
    def run(self, text):
        status = self.try_run(text)
        assert status == 0, (text, status, library.sqlite3_errmsg(self.handle))
    def prepare(self, query):
        statement = P()
        assert library.sqlite3_prepare_v2(self.handle, query.encode(), -1, ctypes.byref(statement), None) == 0, library.sqlite3_errmsg(self.handle)
        return statement
    def number(self, query):
        statement = self.prepare(query)
        assert library.sqlite3_step(statement) == ROW
        found = library.sqlite3_column_int64(statement, 0)
        library.sqlite3_finalize(statement)
        return found
    def state(self): return self.number("SELECT SUM(number * version) FROM programs")
    def close(self): assert library.sqlite3_close(self.handle) == 0

def make_store(path):
    store = Connection(path)
    store.run("PRAGMA journal_mode = WAL; CREATE TABLE programs (number INTEGER PRIMARY KEY, version INTEGER); CREATE TABLE code (answer INTEGER, maker INTEGER);"
              "CREATE TABLE code_file (number INTEGER); INSERT INTO code_file VALUES (1);"
              "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 2000) INSERT INTO programs SELECT i, 1 FROM n")
    store.close()

def start_other(path, *words): return subprocess.Popen([sys.executable, __file__, sys.argv[1], "other", path, *words], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
def call(other, word):
    other.stdin.write(word + "\n"); other.stdin.flush()
    return other.stdout.readline().strip()

def other_process(path):
    """The other agent: `write` changes each program, as `collect` does; `lock` keeps a write open; `checkpoint` is the keeper."""
    store = Connection(path)
    for word in map(str.strip, sys.stdin):
        if word == "write": store.run("BEGIN IMMEDIATE; UPDATE programs SET version = version + 1; INSERT INTO code VALUES (0, 2); COMMIT")
        elif word == "lock": store.run("BEGIN IMMEDIATE; INSERT INTO code VALUES (0, 3)")
        elif word == "unlock": store.run("COMMIT")
        elif word == "checkpoint": store.run("PRAGMA wal_checkpoint(PASSIVE)")
        elif word == "storm":
            end = time.time() + float(sys.stdin.readline())
            count = 0
            while time.time() < end:
                store.run("BEGIN IMMEDIATE; UPDATE programs SET version = version + 1 WHERE number % 50 = " + str(count % 50) + "; COMMIT")
                if count % 7 == 0: store.run("PRAGMA wal_checkpoint(PASSIVE)")
                count += 1
                time.sleep(0.0005 * (count % 5))
            print(count, flush=True); continue
        print("done", flush=True)

def begin(path):
    store = Connection(path); store.run("BEGIN")
    return store, store.state()

def try_first(store):
    start = time.time(); status = store.try_run(EMPTY_WRITE)
    return status, library.sqlite3_extended_errcode(store.handle), time.time() - start

def commit(store, is_kept, between=lambda: None):
    held = store.prepare("SELECT number FROM code_file")
    if is_kept: assert library.sqlite3_step(held) == ROW
    store.run("COMMIT"); between(); store.run("BEGIN")
    library.sqlite3_finalize(held)

def check(name, is_good, detail=""):
    print(("holds   " if is_good else "FAILS   ") + name, detail); return is_good

def main():
    folder = tempfile.mkdtemp(prefix="keep-state-", dir=os.path.dirname(os.path.abspath(__file__)))
    path = os.path.join(folder, "store")
    make_store(path)
    other = start_other(path)
    good = [True]
    def note(*words): good[0] &= check(*words)
    print("SQLite", library.sqlite3_libversion().decode())
    def write_and_checkpoint(): call(other, "write"); call(other, "checkpoint")
    # 1. A write of another process directly after the COMMIT.
    store, state = begin(path)
    note("the first connection can write while its state is the newest", try_first(store)[0] == 0)
    store.run("INSERT INTO code VALUES (1, 1)")
    commit(store, True, write_and_checkpoint)
    note("with the open SELECT, the state stays over the COMMIT", store.state() == state and store.number("SELECT COUNT(*) FROM code WHERE maker = 1") == 1 and store.number("SELECT COUNT(*) FROM code WHERE maker = 2") == 0)
    write_and_checkpoint()
    note("and it stays after more writes and checkpoints", store.state() == state)
    status, extended, seconds = try_first(store)
    note("the next try is refused at once", status & 255 == BUSY and seconds < 0.1, f"status {extended}, {seconds * 1000:.2f} ms")
    note("a refused try changes nothing", store.state() == state)
    second = Connection(path); second.run("BEGIN IMMEDIATE; INSERT INTO code VALUES (2, 1); COMMIT"); second.close()
    store.run("COMMIT"); store.close()
    # 2. The control: without the open SELECT, the gap must show.
    store, state = begin(path)
    assert try_first(store)[0] == 0
    store.run("INSERT INTO code VALUES (3, 1)")
    commit(store, False, write_and_checkpoint)
    note("control: without the open SELECT, the state is lost", store.state() != state)
    store.run("COMMIT"); store.close()
    # 3. Another process writes now.
    store, state = begin(path)
    call(other, "lock")
    status, extended, seconds = try_first(store)
    note("a try beside an open write is refused at once, with a busy timeout of 600 s", status & 255 == BUSY and seconds < 0.1, f"status {extended}, {seconds * 1000:.2f} ms")
    call(other, "unlock")
    note("and the state stays", store.state() == state)
    store.run("COMMIT"); store.close()
    # 4. Three writes one after another, with a full checkpoint before each one.
    store, state = begin(path); statuses = []
    for number in range(3):
        call(other, "checkpoint"); statuses.append(try_first(store)[0])
        store.run(f"INSERT INTO code VALUES ({10 + number}, 4)"); commit(store, True)
    note("three writes on the first connection, with checkpoints between them", statuses == [0, 0, 0] and store.state() == state and store.number("SELECT COUNT(*) FROM code WHERE maker = 4") == 3)
    store.run("COMMIT"); store.close()
    # 5. Random times against a process that writes all the time.
    seconds = float(sys.argv[2]); other.stdin.write(f"storm\n{seconds}\n"); other.stdin.flush()
    end = time.time() + seconds; first = refused = wrong = 0; longest = 0.0
    while time.time() < end - 0.2:
        store, state = begin(path)
        for number in range(3):
            status, _, passed = try_first(store); longest = max(longest, passed)
            if status == 0:
                store.run(f"INSERT INTO code VALUES ({number}, 5)"); commit(store, True); first += 1
            else: refused += 1
            wrong += store.state() != state
        store.run("COMMIT"); store.close()
    writes = other.stdout.readline().strip()
    note("random times against a process that writes all the time", wrong == 0 and first > 20 and refused > 20, f"{first} writes on the first connection, {refused} refused tries, {wrong} lost states, {writes} writes of the other process, longest try {longest * 1000:.1f} ms")
    other.stdin.close(); other.wait(); shutil.rmtree(folder)
    print("RESULT", "holds" if good[0] else "FAILS"); sys.exit(0 if good[0] else 1)

if len(sys.argv) > 3 and sys.argv[2] == "other": other_process(sys.argv[3])
else: main()
