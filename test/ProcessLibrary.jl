# The groups of the library that a program with commands and programs uses, for `ProcessTest` and `ProcessServerTest`.

load_helpers("FileComparison")

# Each group has its name, because the first comment of a text for a server belongs to a group.
const PROCESS_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "task.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "function.gl", "substring.gl", "trim.gl", "standard.gl", "environment.gl",
                        "command.gl", "pipe.gl", "process.gl", "write.gl", "pair.gl", "dictionary.gl", "reference.gl", "order.gl", "list.gl", "type.gl", "range.gl")
const PROCESS_LIBRARY = join(("# group library/$name\n" * read_library_file(name) for name in PROCESS_GROUPS), "\n")
