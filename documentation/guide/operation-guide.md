# Running and maintaining a store

> **Kind:** procedure · **For:** user · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [store.md](../package/server/store.md)

A store is a folder that holds your program, and a single server process gives you and your agents access to it. This guide explains how to
start and stop the server, run it as a service, back up and restore the store, and keep its use of disk and memory under control. To create
your first store, see [setup-guide.md](setup-guide.md).

The examples assume that Giulia is cloned to `~/giulia`, that your project is in `~/shop`, and that its store is `~/shop/store`. Run the
commands in `~/shop`.

## Quick reference

| To | Run |
| --- | --- |
| start the server | `~/giulia/giulia start store &` |
| check that it answers | `store/giulia instances` |
| print its process ID | `fuser store/lock` |
| stop it | `fuser -k -TERM store/lock` |
| remove unused data | `store/giulia collect` |
| show the size of the store | `du -sh store` |
| back up a running store | see [Back up a running store](#back-up-a-running-store) |

`fuser` is in the Ubuntu package `psmisc`.

## Files in the store

| File | Contents |
| --- | --- |
| `store.sqlite` | the database: programs, branches, settings and test results |
| `store.sqlite-wal`, `store.sqlite-shm` | the most recent changes to the database, not yet written to `store.sqlite` |
| `code-1`, `code-2`, … | the compiled machine code of your program; only the newest file is in use |
| `server/` | the compiled server of this store |
| `giulia` | the command for this store, which also runs its server |
| `tools/` | the tools for instances |

Everything else in the folder is run-time state, such as locks and sockets, which the server recreates when it needs it. Do not edit or delete files in the
store. In particular, never delete `store.sqlite-wal`: it can hold most of your program. [store.md](../package/server/store.md) describes every
file and table.

## Starting the server

```sh
~/giulia/giulia start store &
```

The server prints `The server is ready.` once it accepts commands. The first start of a new store compiles the server, which takes up to half a
minute; later starts take about 0.1 seconds. A script can wait for the server like this:

```sh
until store/giulia instances > /dev/null 2>&1; do sleep 0.2; done
```

Do not use `giulia branches` for this check: it counts the tests of every branch, which takes some seconds in a large program. The first call in a store of an older version can take some minutes when a program has errors.

Without a running server, every command prints `no server has this store open` and exits with status 100.

Only one server can open a store at a time. A second one prints `another server has this store open` and exits.

The path of a store can have at most 100 bytes, because the system limits the path of a socket. With a longer path, the server prints `the path of the store is too long` with the path and
exits with status 100.

## Stopping the server

There is no stop command. Send the server a signal:

```sh
fuser -k -TERM store/lock
```

Stopping is safe at any time. An edit is stored either completely or not at all, and an edit that has been answered is kept, even if the server
is killed with `SIGKILL`. Requests that are still running are aborted. Instances end with the server, and their variables are lost.

## Running the server as a service

With systemd, the server starts when you log in and restarts after a failure. Create `~/.config/systemd/user/giulia-shop.service`:

```ini
[Unit]
Description=Giulia server for the shop project

[Service]
ExecStart=%h/giulia/giulia start %h/shop/store
KillMode=process
OOMPolicy=continue
Restart=on-failure

[Install]
WantedBy=default.target
```

Then enable it and look at its status and log:

```sh
systemctl --user daemon-reload
systemctl --user enable --now giulia-shop
systemctl --user status giulia-shop
journalctl --user -u giulia-shop
```

- `KillMode=process` signals only the server, which ends its own processes. A git process that is writing a commit is allowed to finish.
- `OOMPolicy=continue` keeps the server running when the kernel kills one of its processes for lack of memory. By default, systemd stops the whole
  service, so a single test that uses too much memory ends all instances.

A user service stops when you log out. To keep it running, and to start it at boot, run `loginctl enable-linger`.

To set one of the [environment variables](../package/server/server.md#the-variables-of-the-environment) of the server, add a line such as
`Environment=GIULIA_HOLDERS=4` to the section `[Service]`.

## Backing up

There are two kinds of backup, and they complement each other:

| | Git | A copy of the store |
| --- | --- | --- |
| Contains | the program of each branch that git follows, with its history | everything except the variables of instances |
| Up to date | after every edit | when you last made the copy |
| Can move to a newer version of Giulia | yes | no, a copy keeps its own server |

### Let git follow your branches

```sh
store/giulia branch-settings main git=.:program:
git push origin program
```

From now on, every change to `main` becomes a commit on the git branch `program`. Giulia never pushes, so push regularly or from a git hook. Repeat
the setting, with another git branch, for every branch that you cannot afford to lose. To check that git is up to date, run `store/giulia branches`
and look for `waiting_commits`: these are commits that git did not accept, together with the reason.
[git.md](../package/server/git.md#a-git-branch-that-follows) has the details.

### Back up a stopped store

Stop the server and copy the whole folder:

```sh
cp -a store store-backup
```

Do not do this while the server is running. The database and its log change independently, so the copy can be incomplete or corrupt.

### Back up a running store

Use the command `sqlite3`, from the Ubuntu package of the same name, to copy the database, and then copy the machine code:

```sh
backup=backup/$(date +%F)
mkdir -p "$backup"
sqlite3 store/store.sqlite ".backup '$backup/store.sqlite'"
cp -r store/code-* store/server "$backup"
```

Copy the database first, and make sure that nobody runs `collect` in the meantime. A store whose code file is missing or does not match the
database still starts, but tests fail with `an offset is outside the code file`.

## Restoring

> **Warning:** A copy of a store has the same `git` setting as the original. If you use both, each one commits to the same git branch, and the
> commits of the other are held back. Before you change anything in a copy that you use beside the original, run
> `giulia branch-settings <branch> git=` in it for every branch that git follows.

### From a copy

Stop the server, move the damaged store out of the way, put the copy in its place, and start the server again:

```sh
mv store store-damaged
cp -a backup/2026-12-26 store
~/giulia/giulia start store &
```

Then run every test once more to check the result:

```sh
store/giulia test main --again
```

### From git

Create a new store and load the program into it. This example starts from a fresh clone of the project:

```sh
git clone <repository> ~/shop && cd ~/shop
git branch program origin/program
~/giulia/giulia start store &                      # wait until the server is ready
store/giulia load . main program
store/giulia branch-settings main git=.:program:
```

Git does not hold the settings of a branch, so set them again, as in the last line. Test results are not in git either; the first `test` runs every test.

## Disk space

A new store takes about 140 MB, most of which is the server itself. The log can temporarily grow to the size of the database, for example during the
first start, so allow for twice the size of `store.sqlite`. After that, growth depends on the number of edits: 200 small edits of one function added about
2 MB (measured on 2026-12-26 with a program of 5,300 lines).

Old programs, code and test results stay in the store until someone runs `collect`. Nothing runs it automatically. Run it from time to time, best
after deleting the branches that you no longer need:

```sh
store/giulia delete-branch agent-a
store/giulia collect
```

`collect` keeps the program of every branch and every instance, and every program that has been committed to git. Consequences:

- **It is safe while agents work.** A request that overlaps with it can be refused; repeat the request. `collect` itself is refused while an
  instance is executing a request.
- **`explain` can lose its reference.** It compares a failing test with the last program in which the test passed, and that program may have been
  deleted.
- **A branch that git follows keeps growing,** because each of its programs is in git.
- **The database file does not shrink.** Freed space is reused by later edits. The code file does shrink, but only when no instance is alive; until
  then, the answer reports the space under `unused_code`.

### When the disk is full

Edits fail with `database or disk is full` or `No space left on device`, and the branch keeps its previous program. Reading still works, and so do
the kept test results. To recover:

1. Free some space outside the store. `collect` cannot help here, because it needs free space itself.
2. Restart the server. The process that writes the log into the database ends when the disk is full, and only a restart brings it back.
3. Repeat the edits that failed.

## Memory

The server starts a process for each task and for each branch in use:

| Process | Memory | Lifetime |
| --- | --- | --- |
| the server and its helper | about 20 MB together | until you stop the server |
| a branch in use | about 50 MB each | 10 minutes after the last request; at most 8 at a time |
| an instance | about 30 MB, plus its variables; at most 4 GB | one hour after the last request, or until `giulia stop` |
| a test, an edit or a build | depends on the work; at most 4 GB for the code of a test and 8 GB for each other process | until the request ends |
| `collect` | about 300 MB | until the request ends |

These figures were measured on 2026-12-26 with a program of 5,300 lines and grow with the program. In a program of 1.65 MB, a branch in use takes 0.4 to
1 GB, so eight agents that each use a branch can need 8 GB.

A process that checks or compiles a large program can take more than 4 GB. From there on, it stops when the machine, or the job or container in which the
server runs, has less than 512 MB left for it. The answer is then `the run used … bytes of memory, and the system has only … more for it`. Give the server
more memory and send the request again.

To reduce memory use:

- Stop instances that are no longer needed: `store/giulia instances` lists them with their memory, and `store/giulia stop <name>` ends one.
- Start the server with a lower `GIULIA_HOLDERS`, the number of branches kept in memory (default 8), or a shorter `GIULIA_HOLDER_PAUSE`, the time in
  seconds that an idle branch stays there (default 600). The next request to a branch that is not in memory takes longer. Do not set
  `GIULIA_HOLDERS` to 0, because instances then cannot start.
- Start the server with a lower `GIULIA_HOLDER_MEMORY`, in megabytes (default 2048). After `giulia test`, a branch keeps the work that prepared its
  tests, so that the next `test` starts sooner, but only if the branch then fits into this limit. With 0, no branch keeps it.

If the system runs out of memory, the kernel kills one of these processes. The agent receives an error that mentions signal 9 or the outcome
`crashed`; the store is not affected. When the process was an instance with a backup, the field `reason` says that
[the memory was full](../package/runtime/instance.md#the-reason-of-a-crash), and the instance keeps the variables from before the request.

## After a crash or a power failure

Start the server again. The store needs no repair.

After a power failure, the edits of the last 10 seconds or so may be missing, because the server does not wait for the disk on every edit. Older edits are
safe, and so is every edit that is already a commit in git. Run `store/giulia show <branch>` to see what the branch contains.

## Access and security

- The server listens on the Unix socket `store/socket` and not on a network port. Only the user who started the server can connect. Other users get
  `no server has this store open: Permission denied`.
- **The files of the store are readable by other users** if your umask is the usual 022. On a shared machine, run `chmod 700 store`.
- Anyone who can connect can run any code with the rights of the user who started the server. Giulia has no sandbox. To isolate agents, run the
  server and the agents together in a container or a virtual machine.

## Moving to a new version of Giulia

A store keeps the server and the `giulia` that it was created with, even after you update the clone. To move to a new version, create a new store and
load your branches from git: see [setup-guide.md](setup-guide.md#a-store-of-another-version).

## See also

[command-reference.md](command-reference.md) for the commands, [debugging-guide.md](debugging-guide.md) for error messages,
[git.md](../package/server/git.md) for programs in git, and [store.md](../package/server/store.md) for the internals of a store.
