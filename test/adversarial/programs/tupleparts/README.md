Random programs for a call that selects its method by the types in a tuple.

- `gen.jl <seed> <count> <file>` writes the programs with the results of stock Julia. `KIND=all` takes other ways to call than a name: a struct as a function, an index, an operator, a keyword, a constructor, `convert`, a property, a
  write at an index, a closure, a default value and the state of a loop over an own `iterate`. `KIND=has` asks
  `hasmethod`, and `KIND=invoke` calls with `invoke`.
  `NO_VARIABLE=1` leaves out the variable `crate::Crate = value`, for a server without the repair of fault 334, which refuses the complete text of such a program.
- `run.py <server> <file> [<from> <to>] [-v]` runs them. Each program has a chain of five states, and each state must give the results of Julia. The call `call_all` gives one call place many values in one run.
- `show.py <file> <program> <step> <call>` prints one call with the methods of its state.
- `cut.py <server> <file> <program>...` gives the smallest set of definitions for which the edit ends with a fault in the server.
- `try.py <server> <file.gl>...` prints the complete results of the tests of a file. A line with `====` starts an edit that adds definitions.
- `person.gl` has 30 tests as a person writes them, with functions of the library. `lib.py <server> <folder of the library> person.gl` runs them, also as an executable. Stock Julia passes all of them.
- `kept.py <server> <seed> <programs> <edits> [-v]` adds, changes and removes methods of a program in a chain of edits. Each state must give the same answer as a new store with the same text, so a result that the server keeps too long
  shows.
- `places.jl <seed> <count> <file>` writes functions that put a tuple with an open part into a place with a type: a variable, a field, an element, a result, a keyword, a check with `::`. `joins.jl <seed> <count> <file>` writes functions
  that give one of three tuples, and one of 22 operations uses the result. `places.py <server> <file> [-v]` runs the files of both against the texts of stock Julia. A server with 600 MB holds 400 functions of a file.
