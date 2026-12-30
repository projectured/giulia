"""Insert three rows for each of 20,000 definitions into a table like `changes` of a store, and then <count> more rows, as a namespace or a version would.

perf stat -e instructions:u python3 count-row-cost.py <count> <path of a new store>
"""
import sqlite3, sys, os
n=int(sys.argv[1]); p=sys.argv[2]
if os.path.exists(p): os.remove(p)
c=sqlite3.connect(p, isolation_level=None); c.execute("PRAGMA journal_mode=WAL"); c.execute("PRAGMA synchronous=NORMAL")
c.execute("CREATE TABLE changes (thing INTEGER, part INTEGER, program INTEGER, line INTEGER NOT NULL, version INTEGER NOT NULL, PRIMARY KEY (thing, part, program)) WITHOUT ROWID")
q="INSERT INTO changes VALUES (?,?,?,?,?)"
c.execute("BEGIN")
for t in range(20000):
    for part in (1,2,3): c.execute(q,(t+100000,part,2,1,t*3+part))
c.execute("COMMIT"); c.execute("BEGIN")
for t in range(n): c.execute(q,(t%20000+100000,8+t//20000,2,1,77))
c.execute("COMMIT")
