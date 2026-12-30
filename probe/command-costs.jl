# What does a program cost that another one starts, and a byte that goes to another task through Linux? It is a measure of part 5 in section 22 of
# plan/pending/a-program-has-tasks-files-and-processes.md.
#
# The functions are in command-costs.gl, and both systems run the same text. Each line has the median and the least of 9 rounds.
#
#   julia --startup-file=no probe/command-costs.jl            stock Julia
#   giulia set main < probe/command-costs.gl                  Giulia, in a store with the library
#   giulia build main 'show_command_costs(Vector{String})' /tmp/command-costs && /tmp/command-costs
using Sockets
link_pipe!(pipe) = Base.link_pipe!(pipe; reader_supports_async = true, writer_supports_async = true)
include("command-costs.gl")
show_command_costs(String[])
