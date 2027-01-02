# Runs one of the random comparisons with much work, in many processes. A round has random work of its own, which comes from its seed, so it
# can run again alone:
#
#   julia --project test/run-comparisons.jl questions                  the short comparison before a land, at most 30 s with 8 free cores
#   julia --project test/run-comparisons.jl questions 40               40 rounds, with the seeds 1000 to 1039
#   julia --project test/run-comparisons.jl questions 1 --seed 1007    one of these rounds
#   julia --project test/run-comparisons.jl questions --part 2/3       the second of three parts of the rounds, so that three machines can share them
#   julia --project test/run-comparisons.jl questions --night          the rounds of a night on GitHub, where most kinds need more than the time of a job
#   julia test/run-comparisons.jl jobs                                 the jobs of a night as a list in JSON, for the workflow of the night
#
#   kind       one round
#   proof      60 edits: the server, an empty store and stock Julia give the same outcome of each test
#   programs   50 edits: a program that runs has the states of Julia, while another agent deletes old code
#   agents     16 agents at the same time, with 10 edits each: each one gets the answers that it gets alone
#   collect    300 commands: a server that deletes gives the answers of a server that keeps all
#   type-parameters 1,500 pairs of random types, 600 functions with random methods with type parameters and 150 structs with constructors: the subtypes, the selected method
#              with its types, and the methods that accept the same calls are those of stock Julia; and in 30 functions with random methods, the run
#              process selects the method of stock Julia for values of the type `Any`; and a method that surely does not win against another one does not win in Julia
#              and in 50 functions with random methods for `Val`, a call selects the method of stock Julia, and the method gets the same value
#              and in 50 functions with random methods for tuple types, a call with a tuple whose types only the run knows selects the method of stock Julia, with its types
#              and 10 structs with a number as a part of their type have the values, the prints and the methods of stock Julia
#              and 8 calls of each of 50 structs with random constructors, where only the run knows which type it calls, give the value or the exception of stock Julia
#   keyword-lists 600 calls of 60 functions, also of functions and structs that are values, with random keywords and with `options...`, with keywords from lists whose names the compiler knows, also from `map`, and from lists whose names
#              only the run knows, also from `NamedTuple{names}(values)`: each call has the result or the exception of stock Julia
#   closures   900 comparisons of closures from 30 random methods with type parameters, alone and in structs and tuples: `===`, `isequal`, `hash`, `objectid`, the keys of a `Dict` and of a `Set`, and
#              `===` of the two types are those of stock Julia, or the run says that only the values can tell the two types apart
#   list-arguments 600 calls of 60 functions whose methods can take each number of values, with values, with lists whose count the compiler knows and with lists whose count only the
#              run knows: each call selects the method of stock Julia, or the language says that it does not know the winner or that it does not have the call yet
#   list-rules 50 lists from a rule, such as `[f(x) for x in items if test(x)]`, with a type before the bracket, without one, and without brackets as an argument of a function of the
#              library, each one for 4 texts: the values, the type of the list and the exceptions are those of stock Julia
#   numbers    60 operations and places with two types of numbers: each one gives the bits and the type of stock Julia for 10,000 pairs of numbers, with
#              the limits of each type among them
#   prints     200 values of random types, some with own methods of `show` and `print`: `show`, `print`, `repr` and `string` give the texts of stock Julia, also with `:compact`, and
#              `ismutable` and `isbits` its answers; and for 50 pairs of random types, `<:`, `nameof`, `supertype`, the five tests such as `isabstracttype`,
#              `subtypes` and `list_argument_types` too
#   patterns   3,000 random regular expressions with 8 texts each, some with bytes that belong to no character: the matches, their prints and the errors are those of stock Julia
#   scopes     20 programs with scoped values, exceptions and closures give the results of stock Julia
#   arenas     20 programs with open arenas, tasks and exceptions give the results of stock Julia
#   properties 15 programs whose structs have own methods of `getproperty`, `setproperty!`, `hasproperty` and `propertynames`, and 4 programs with the documents, the maps
#              and the references of an editor, give the results of stock Julia; and after 30 random edits of such methods, and after 20 of own methods for abstract types and of the types above them, the compiler gives the answers of a new program
#   structs    40 programs that break the conditions of their structs and make them true again: the run names the value and the method that a model names
#   tasks      10 programs with tasks, locks, conditions, channels and stops give the results and the order of stock Julia; and the report of a random edit of
#              each of 3 other ones names the changed function
#   repeats    10 programs with tasks, timers and files run 10 times each with the clock and the files of a test, half of them while other work takes all
#              processors: each run gives the same values in the same order
#   files      20 series of 40 calls that make, change, read and ask for files and folders with random paths: Giulia, stock Julia with the code of the library, and
#              the functions of stock Julia give the same results, the same exceptions and the same files. And 20 series of 60 actions on files that stay open
#   memory     20 random programs that use the whole language: each call gives the same with no search, with the settings of the tests, with a search after each value
#              and at each check of the code, and with the normal start
#   queues     2,100 series of changes of an array, 100 for each of 21 types of an element, in the settings of `memory`: each array holds what it holds in
#              stock Julia
#   questions  75 edits of a program and of the compiler, of which some make and break cycles of calls, some change a field of an argument and
#              some give a method a declaration, or a method or a function a set of restrictions: each kept answer is equal to a new one, the
#              rule of a set agrees with the facts, the code of a method with exact types selects no method and makes no box, and each summary stays
#              the same when the functions get other names
#   circles    200 programs with a call that selects its method in the run, each after eight histories of edits that make and break circles of calls: the
#              functions have the errors of a new program with the same text, and the same functions have an error when the types have other names
#   lost-types 25 edits that take structs with type parameters away, give them back, change the number of their type parameters, or make them abstract types or
#              constants, while the program still has the questions about the exact codes for them: each kept answer is equal to a new one
#   struct-edits 25 edits of a struct that methods, structs and unions of the program name: a new field at the start, in the middle or at the end, another type or no field, another order, supertype, type
#              parameter or constructor, `mutable` or not, a method that takes it, and two functions with its name in place of it: each kept answer is equal to a new one
#   binder     1,500 edits: each name keeps its thing
#   merges     1,000 edits, requests from older programs and merges: each part has the version that the rules of the merge say. Two branches also each add a struct of one name, and give the types of
#              two methods the same name
#   loads      200 edits: the files for git give the same program again, whatever program was there before
#   queries    100 edits: `uses`, `list` and `compare` give what a plain walk over the texts gives,
#              and the open uses of a field have a method with a type parameter that an open call and an exact call reach
#   texts      60 edits: the whole text of a program changes nothing, and a changed text gives the program of this text
#   servers    300 commands: the server in the language gives the answers of the server in Julia, and each form of a random part of a `compare` that a plain model gives
#   reached    4 programs as `language`: each function that a program runs gives the same result in a program that has only the definitions of `--reached-by`
#   reached-edits  60 edits of a random program with tests: when a test gets another result, the part of `compare --reached-by` with this test has the edit
#   store      300 commands as `servers`: the compiler makes no answer that its search finds in the store, and a new store gives each answer of the kept one,
#              also after small merges in the server in the language alone
#   work-orders 30 commands, also builds of executables: a server that mixes the order in which it finds its answers has the same store and the same machine code as one that does not
#   late-code  30 commands: a server that makes the machine code of a function only when a test calls it gives the answers and the store of one that makes all before the tests, also after signal 9
#              and with a function that LLVM can not compile
#   forms      300 commands as `store`, and the server starts often on computed tables of another version: it makes them again, equal to those before and to a
#              slow reading of all programs
#   field-renames a new name for each field of a program, by `rename` or by a new text of the struct, and the old name again after it, in both servers: each test that a new name
#              breaks used a definition of the lists `open_uses` and `texts`, and a merge lists the open use and the text that its source brings. A method with a type
#              parameter that also has an exact code is in `open_uses`, also when no test runs its use
#   instances  15 requests to an instance, with edits, crashes and kills: the variables and the branch are both from before or both from after the request, the values are those of the Julia REPL, and an edit by code is `set`
#   histories  100 edits of a method and of its struct by a text, a new name or a merge, in the server in the language: the branch gives the errors, the blocked functions and the
#              outcomes of a new branch with the same text, each blocked test has an error that says why, and each other test passes when it passes in stock Julia
#   obstacles  40 edits in the server in the language of functions that call each other, with values of open types and as values: the branch gives the errors, the blocked functions with the
#              error that stops each one, and the outcomes of a new branch with the same text, also a second branch from the same holder, after a merge and after a new start of the server
#   orders     4 programs, each one in four branches of the server in the language: all definitions in one step in two orders, one step for each definition, and groups with wrong texts
#              and deleted definitions. The branches have the same errors, facts, answers of the compiler and outcomes of tests, stock Julia gives these outcomes, and one more edit
#              compiles and runs only what depends on it
#   own-errors 80 errors, one after the other, in the functions of the library, of a random program of the whole language and of methods whose statements have an error for a value of a wrong type:
#              no other function gets an error or a warning of its own, and an own error of a function that the first error blocks stays
#   small-merges 60 steps in the server in the language: edits, merges of single functions with each option and full merges give the program and the report that a plain model says, with a slow
#              search for the start of each merge; small merges and then a full one give the program of one full merge; and a server that collects
#              gives the same answers
#   program-merges 200 steps in the server in the language: random edits of all kinds of definitions, small merges and full merges give each part a version that the
#              rules of `merges` allow; small merges and then a full one give the program of one full merge
#   agent-texts 100 steps in the server in the language: three agents change their texts in one branch, each edit with the number of the answer that gave the text. A plain model that knows no numbers
#              says when an edit is a conflict, so no edit makes the edit of another agent go away without a word
#   git-merges 60 steps in two servers in the language that exchange four branches through git: edits, small merges and full merges give the answers of one
#              server with all branches, each commit gives the same files in both stores, and the file `origins` names only programs of commits
#   kills      about 90 kills of a process of a holder, each before one of its system calls, alone or at the same time as the process that made it or that it made: the agent
#              gets one answer, the store has the whole edit or nothing of it, one process at most did the request, and the server goes on
#   own-edits  200 edits of a program that edits itself with `edit_program`: each version has the definitions and the answers of the check of `giulia set` with the same text, and a refused text
#              has an error there too; and while the program and other agents edit one branch, no edit goes away
#   program-changes 300 changes of a program that runs, to versions that it makes with `edit_program`, and back: the picture is that of stock Julia for the text of the version, a closure whose code
#              changed gives the value of its own version, and the table has the code of the compiler for the version. The edits also add and delete calls of values, delete a struct that comes back
#              with its fields in another order, and give structs, fields and a function new names, as `giulia rename` does
#   exchange   60 steps: two servers edit one program in two copies of a git repository, and have the same program after each exchange
#   git-moves  40 steps in the server in the language: moves of a branch that a git branch follows, commits of other writers, and kills of git, of the clients and of
#              the server: git has one commit for each move, in their order, with the files of the program and its text, and the setting `tests` lets each of these moves
#              pass
#   reports    3 faults in the compiler: the report names the changed function, or one that calls it
#   harmless   a change without an effect in a quarter of the functions of the compiler whose text starts with `function`: the report of a broken test names none of them.
#              The seed says which quarter, so four rounds in a row are all the rounds that this kind has
#   executables 20 programs: the file that the server builds gives for each call the output and the end of the code of the tests
#   executable-types 60 programs as executables that take a type from a value and call it: each file writes what stock Julia gives, and 60 types with parts that only the run knows
#   executable-tasks 8 programs with tasks and 30 lists of calls for files as executables: each file writes what stock Julia gives
#   builds     15 edits: a build with the kept code gives the answer and the bytes of a build after all code went away, and after an edit that breaks the
#              start function the program from before the edit gives its file again; and most edits lead to a file. Then 15 edits and builds with
#              starts of the server between them: the file gives what the file of a new store gives, and `readers` has each read of a state
#   build-texts 30 edits that change names, conditions, structs and the used functions, on two branches: a build that takes texts from an earlier one gives the bytes of a build without them
#   conditions 7 edits of a program with conditions, declarations and sets in the server in the language: at each safety level, each test gives the
#              outcome of an empty store; at level 2 that of stock Julia, and at the levels 1 and 0 that of level 2 when no condition and no
#              declaration ends it; the text of `show` comes back; and a merge of a new body with a new side statement of the same method has both;
#              and a method that keeps its set never breaks it in a run that checks each word
#   again      50 edits as `conditions`, and of the methods of functions that are values or that get tuples: a new run of each test with `test --again` gives the
#              kept outcome, and finds each wrong one in the store
#
# The folder `comparison` has the kinds that compare with stock Julia by the commands of `giulia` alone, such as `language` and `reader`.
#
# `--processes <number>` says how many processes run at the same time, `--limit <number>` how many seconds one round can take, and
# `--memory <number>` how many MB of memory a process can use. `--time <number>` says after how many seconds the comparison ends, also when it did not make
# all its rounds. `--full` prints at the end all that each round with a difference printed. The exit code is 1 when a round found a difference or did not end,
# when this time ended before the rounds of the short comparison, and when the rounds of a kind did too little of what the kind compares.

include("Workers.jl")
include("TestFiles.jl")
include("KnownDifferences.jl")

# Each kind with the helper file that has it, the number of rounds of the short comparison before a land and of the comparison of a night, and one
# round of it. With 8 free cores, a short comparison takes at most 30 s. The one of a night makes at most its number of rounds in the time of the job.
# `night_jobs` says how many jobs of a night the kind has, and it is 1 without a number. The kinds that find the most faults in an hour have two.
# `least` names a count and its least mean for a round: a comparison whose random edits seldom lead to what it compares does not pass.
const COMPARISONS = Dict(
    "proof" => (; helper = "SystemComparison", short = 8, night = 300, compare = random -> compare_three_systems(random, 60)),
    "programs" => (; helper = "SystemComparison", short = 24, night = 1100, compare = random -> compare_runs(random, 1, 50)),
    "agents" => (; helper = "SystemComparison", short = 16, night = 700, compare = random -> compare_agents(random, 16, 10)),
    "collect" => (; helper = "SystemComparison", short = 24, night = 900, compare = random -> compare_with_twin(random, 300)),
    "type-parameters" => (; helper = "TypeParameterComparison", short = 16, night = 600, compare = random -> compare_type_parameters(random, 150)),
    "keyword-lists" => (; helper = "KeywordListComparison", short = 16, night = 600, compare = random -> compare_keyword_lists(random, 60)),
    "closures" => (; helper = "ClosurePlaceComparison", short = 16, night = 600, compare = random -> compare_closure_pairs(random, 30)),
    "list-arguments" => (; helper = "ListArgumentComparison", short = 16, night = 600, compare = random -> compare_list_calls(random, 60)),
    "list-rules" => (; helper = "ListRuleComparison", short = 16, night = 600, compare = random -> compare_list_rules(random, 50)),
    "numbers" => (; helper = "NumberComparison", short = 24, night = 1000, compare = random -> compare_random_numbers(random, 60, 10_000)),
    "operations" => (; helper = "OperationComparison", short = 16, night = 1000, compare = random -> compare_operations(random, 4000)),
    "prints" => (; helper = "PrintComparison", short = 24, night = 900, compare = random -> compare_prints(random, 5, 40)),
    "patterns" => (; helper = "PatternComparison", short = 8, night = 900, compare = random -> compare_pattern_round(random, 3000, 1000)),
    "scopes" => (; helper = "ScopedComparison", short = 24, night = 900, compare = random -> compare_scoped_programs(random, 20)),
    "arenas" => (; helper = "ArenaComparison", short = 24, night = 900, compare = random -> compare_arena_programs(random, 20)),
    "properties" => (; helper = "DocumentComparison", short = 16, night = 600, compare = random -> compare_properties(random, 15, 4, 2, 10)),
    "structs" => (; helper = "StructCheckComparison", short = 16, night = 900, compare = random -> compare_struct_programs(random, 40)),
    "tasks" => (; helper = "TaskComparison", short = 24, night = 600, compare = random -> compare_tasks(random, 10, 3)),
    "repeats" => (; helper = "RepeatComparison", short = 8, night = 300, compare = random -> compare_repeated_runs(random, 10)),
    "files" => (; helper = "StreamComparison", short = 24, night = 1000, compare = random -> map(+, compare_files(random, 20, 40), compare_streams(random, 20, 60))),
    "memory" => (; helper = "LanguageComparison", short = 16, night = 600, compare = random -> compare_memory_settings(random, 20)),
    "queues" => (; helper = "QueueComparison", short = 8, night = 200, compare = random -> compare_queues(random, 100)),
    "questions" => (; helper = "QuestionComparison", short = 16, night = 1000, compare = random -> compare_questions(random, 75)),
    "circles" => (; helper = "CircleComparison", short = 16, night = 600, least = "circles" => 20, compare = random -> compare_circles(random, 200)),
    "lost-types" => (; helper = "QuestionComparison", short = 16, night = 600, least = "lost" => 20, compare = random -> compare_lost_types(random, 25)),
    "struct-edits" => (; helper = "QuestionComparison", short = 16, night = 600, least = "answers" => 1, compare = random -> compare_struct_edits(random, 25)),
    "binder" => (; helper = "BinderComparison", short = 8, night = 500, compare = random -> check_random_edits(random, 1500)),
    "merges" => (; helper = "MergeComparison", short = 16, night = 800, compare = random -> compare_merges(random, 1000)),
    "loads" => (; helper = "LoadComparison", short = 200, night = 3500, compare = random -> compare_loads(random, 200)),
    "queries" => (; helper = "QueryComparison", short = 120, night = 5200, compare = random -> compare_queries(random, 100)),
    "texts" => (; helper = "WholeTextComparison", short = 200, night = 6000, compare = random -> compare_whole_texts(random, 60)),
    "servers" => (; helper = "ServerComparison", short = 8, night = 400, compare = random -> compare_servers(random, 300)),
    "instances" => (; helper = "InstanceComparison", short = 8, night = 300, compare = random -> compare_instances(random, 15)),
    "store" => (; helper = "ServerComparison", short = 8, night = 300, night_jobs = 2, compare = random -> compare_servers(random, 300; check_store = true)),
    "work-orders" => (; helper = "WorkOrderComparison", short = 8, night = 300, least = "built" => 1, compare = random -> compare_work_orders(random, 30)),
    "late-code" => (; helper = "LateCodeComparison", short = 8, night = 300, least = "uncalled" => 1, compare = random -> compare_late_code(random, 30)),
    "forms" => (; helper = "ServerComparison", short = 8, night = 300, night_jobs = 2, compare = random -> compare_servers(random, 300; check_store = true, spoils_tables = true)),
    "field-renames" => (; helper = "FieldRenameComparison", short = 24, night = 1200, least = "counted" => 8, compare = random -> compare_field_renames(random)),
    "histories" => (; helper = "HistoryComparison", short = 8, night = 600, least = "waiting" => 30, compare = random -> compare_histories(random, 100)),
    "orders" => (; helper = "OrderComparison", short = 8, night = 600, least = "ran" => 1, compare = random -> compare_orders(random, 4)),
    "obstacles" => (; helper = "ObstacleComparison", short = 8, night = 600, least = "moved" => 1, compare = random -> compare_obstacles(random, 40)),
    "own-errors" => (; helper = "ErrorComparison", short = 16, night = 1500, least = "blocked" => 50, compare = random -> compare_errors(random, 12, 40)),
    "reached" => (; helper = "ReachComparison", short = 8, night = 300, compare = random -> compare_reached_parts(random, 4)),
    "reached-edits" => (; helper = "ReachComparison", short = 8, night = 300, compare = random -> compare_reached_edits(random, 60)),
    "small-merges" => (; helper = "SmallMergeComparison", short = 40, night = 1100, compare = random -> compare_small_merges(random, 60)),
    "program-merges" => (; helper = "ProgramMergeComparison", short = 16, night = 800, compare = random -> compare_program_merges(random, 200)),
    "agent-texts" => (; helper = "AgentTextComparison", short = 16, night = 700, least = "conflicts" => 5, compare = random -> compare_agent_texts(random, 100)),
    "git-merges" => (; helper = "GitMergeComparison", short = 24, night = 330, compare = random -> compare_git_merges(random, 60)),
    "kills" => (; helper = "HolderKills", short = 8, night = 300, compare = random -> compare_kills(random, 8)),
    "own-edits" => (; helper = "ProgramEditUse", short = 4, night = 100, least = "versions" => 50, compare = random -> compare_own_edits(random, 200, 30)),
    "program-changes" => (; helper = "ProgramChangeUse", short = 4, night = 100, least = "old_closures" => 50, compare = random -> compare_program_changes(random, 300)),
    "exchange" => (; helper = "ExchangeComparison", short = 32, night = 500, compare = random -> compare_exchanges(random, 60)),
    "git-moves" => (; helper = "GitBranchComparison", short = 16, night = 700, compare = random -> compare_followed_moves(random, 40)),
    "reports" => (; helper = "CompilerFaults", short = 4, night = 100, compare = random -> check_random_reports(random, 3)),
    "harmless" => (; helper = "CompilerFaults", short = 4, night = 100, takes_seed = true, compare = seed -> check_harmless_change(seed)),
    "executables" => (; helper = "ExecutableComparison", short = 8, night = 300, compare = random -> compare_executables(random, 20)),
    "executable-types" => (; helper = "ExecutableTypeComparison", short = 4, night = 100, least = "values" => 20, compare = random -> compare_run_types(random, 60)),
    "executable-tasks" => (; helper = "ExecutableTaskComparison", short = 8, night = 300, compare = random -> compare_executable_parts(random, 8, 15)),
    "builds" => (; helper = "ExecutableComparison", short = 20, night = 1000, least = "built" => 10,
                 compare = random -> map(+, compare_kept_builds(random, 15), compare_after_starts(random, 15))),
    "build-texts" => (; helper = "ExecutableComparison", short = 8, night = 600, least = "built" => 10, compare = random -> compare_build_texts(random, 30)),
    "conditions" => (; helper = "ConditionComparison", short = 8, night = 440, compare = random -> compare_conditions(random, 7)),
    "again" => (; helper = "AgainComparison", short = 8, night = 250, compare = random -> compare_again(random, 50)))

# The seeds of the second job of a kind start so many after those of the first one, and no job of a night makes more rounds.
const SEEDS_OF_A_JOB = 5000

"""
The jobs of a night in JSON: the name, the kind, and how many seeds the job leaves out. The second jobs come last, so the two jobs of a kind
do not write its issue at the same time.
"""
function show_night_jobs()
    kinds = sort!(collect(keys(COMPARISONS)))
    jobs = [(kind, number) for number in 1:2 for kind in kinds if number <= get(COMPARISONS[kind], :night_jobs, 1)]
    return "[" * join(("{\"name\": \"$kind$(number == 1 ? "" : " $number")\", \"kind\": \"$kind\", \"skipped\": $((number - 1) * SEEDS_OF_A_JOB)}" for (kind, number) in jobs), ", ") * "]"
end

# A process starts with this argument, the kind and the seeds of its rounds.
const START_OF_PROCESS = "--rounds"
const IS_PROCESS = first(ARGS, 1) == [START_OF_PROCESS]
# Julia never frees the modules that a round makes, so a process ends after at most this many rounds.
const ROUNDS_OF_A_PROCESS = 5
# The most characters of the output of one round that `--full` prints.
const OUTPUT_OF_A_ROUND = 200_000
# The memory of a process of these kinds, in GB, because it is much more than that of the other ones. A round of `reports` and `harmless` has a server with
# the whole compiler, and tests changed compilers. A process of `questions` holds the compiler as a program, 1.7 GB. The program that a round edits keeps all that
# its edits make, 25 to 32 MB for each one, so a round has only 75 edits, and the process needs up to 5.6 GB. A fault that needs a longer chain of edits
# does not show here. A round of `instances` needs up to 4.6 GB. With these numbers, a runner of GitHub, which has 16 GB, has two processes. A process of
# `reports` needs up to 6.3 GB. A process of `harmless` needs up to 7.1 GB, so a runner has only one. The kinds with the number 4 start servers that build programs or many holders, up to 4.3 GB in a process, and a runner has three processes: with four, `builds` left 318 MB.
const MEMORY_OF_KINDS = Dict("reports" => 6.5, "harmless" => 8, "questions" => 6.5, "lost-types" => 4, "struct-edits" => 4, "instances" => 5.5, "builds" => 4, "git-merges" => 4, "kills" => 4, "own-edits" => 3, "program-changes" => 3)
find_process_count(kind::String) = find_process_count(get(MEMORY_OF_KINDS, kind, 1) * MEMORY_OF_A_PROCESS)
# The most memory that a process can use, in MB, and the kinds with a limit of their own. The first check of the whole compiler takes 5.1 GB of a round of `harmless`.
const MEMORY_LIMIT = 7000
const MEMORY_LIMITS_OF_KINDS = Dict("harmless" => 8000)

"Do a round, and say what it counted. A round that throws has a fault. A kind with `takes_seed` gets the seed, and each other one gets random numbers from it."
function run_round(comparison, seed)
    counts = try
        comparison.compare(get(comparison, :takes_seed, false) ? seed : MersenneTwister(seed))
    catch exception
        foreach(println, shorten_frames(sprint(showerror, exception, catch_backtrace())))
        (; faults = 1)
    end
    print_result(seed, join(("$name=$count" for (name, count) in pairs(counts)), ' '))
end

"How many processes ended because the memory was full. The last try of a job ends in another way, or it is the third one."
count_ended_processes(results) = sum(result -> length(result.old_faults) + (result.fault in FAULTS_OF_FULL_MEMORY), results)

"""
Run the rounds with some seeds in many processes. Print the seed of each round with a difference, for the first one also what it printed,
and for each other one the file with what it printed. With `has_all_output`, all that these rounds printed comes at the end. A round whose causes are all in
`known-differences.tsv` is no such round, and it has a line with the causes. Return whether there is none, and whether at least `least_round_count` rounds
ended, with at least the mean count that `least` names. `server` is the path of the server that all processes use, or `nothing` when a process builds it.
"""
function run_comparison(kind, seeds; least_round_count, least, process_count, has_all_output, server, limits...)
    counts, different_seeds, outputs, ended_count, known_count = Dict{String,Int}(), String[], String[], 0, 0
    known_differences = read_known_differences()
    make_command(some_seeds) = addenv(`$(make_julia_command()) $(@__FILE__) $START_OF_PROCESS $kind $some_seeds`, "GIULIA_TEST_SERVER" => server)
    piece_count = min(ROUNDS_OF_A_PROCESS, cld(length(seeds), process_count))
    least_free_memory = Sys.free_memory()
    timer = Timer(_ -> least_free_memory = min(least_free_memory, Sys.free_memory()), 0; interval = 0.1)
    time = @elapsed process_results = run_pieces(make_command, seeds; piece_count, process_count, limits...) do (; name, text, fault, places, output)
        ended_count += 1
        round_counts = Dict(name => parse(Int, count) for (name, count) in split.(split(text), '='))
        mergewith!(+, counts, round_counts)
        difference_count = get(round_counts, "different", 0) + get(round_counts, "faults", 0)
        isempty(fault) && difference_count == 0 && return
        causes = isempty(fault) ? find_known_causes(known_differences, kind, output, difference_count) : String[]
        if !isempty(causes)
            known_count += 1
            show_known_causes(kind, name, causes)
            return
        end
        println("seed $name: ", !isempty(fault) ? fault : get(round_counts, "different", 0) > 0 ? "a difference" : "a fault", isempty(places) ? "" : ", at: " * join(places, ", "))
        if isempty(different_seeds)
            show_output(output)
        elseif !isempty(output)
            path = tempname(; cleanup = false)
            write(path, output)
            println("  what it printed is in $path")
        end
        push!(different_seeds, name)
        push!(outputs, output)
    end
    close(timer)
    println(kind, ": ", ended_count, " rounds, ", isempty(different_seeds) ? "no difference" : "$(length(different_seeds)) with a difference or a fault",
            known_count == 0 ? "" : ", $known_count with only known causes", ", ",
            round(time; digits = 1), " s")
    ended_count < length(seeds) && println("  the time ended before the other ", length(seeds) - ended_count, " of the ", length(seeds), " rounds")
    has_enough = ended_count >= least_round_count
    has_enough || println("  these are fewer than the ", least_round_count, " rounds of the short comparison, so this comparison did not pass")
    println("  ", join(("$name $(counts[name])" for name in sort!(collect(keys(counts)))), ", "))
    if least !== nothing
        name, least_mean = least
        mean = get(counts, name, 0) / max(ended_count, 1)
        println("  $name in a round: ", round(mean; digits = 1), ", and the least mean is ", least_mean, mean < least_mean ? ", so this comparison did not pass" : "")
        has_enough &= mean >= least_mean
    end
    println("  memory: up to ", maximum(result -> result.memory, process_results) ÷ 2^20, " MB in a process, ", min(process_count, cld(length(seeds), piece_count)),
            " processes at the same time, at least ", least_free_memory ÷ 2^20, " MB free, the system ended ", count_ended_processes(process_results), " processes")
    has_all_output && foreach((name, output) -> println("\nall that the round of the seed $name printed:\n", first(output, OUTPUT_OF_A_ROUND)), different_seeds, outputs)
    return isempty(different_seeds) && has_enough
end

if IS_PROCESS
    watch_input()
    include("Setup.jl")
    load_helpers(COMPARISONS[ARGS[2]].helper)
end

if IS_PROCESS
    foreach(seed -> run_round(COMPARISONS[ARGS[2]], parse(Int, seed)), ARGS[3:end])
elseif ARGS == ["jobs"]
    println(show_night_jobs())
else
    # A test that fills the memory has 4 GB before the run process stops it.
    options, arguments = read_options(ARGS, (; seed = 1000, night = false, processes = find_process_count(get(ARGS, 1, "")), limit = 120,
                                               memory = get(MEMORY_LIMITS_OF_KINDS, get(ARGS, 1, ""), MEMORY_LIMIT), time = typemax(Int), full = false, part = "1/1"))
    comparison = get(COMPARISONS, get(arguments, 1, ""), nothing)
    round_count = comparison === nothing || length(arguments) > 2 || length(arguments) == 2 && options.night ? nothing :
                  length(arguments) == 2 ? tryparse(Int, arguments[2]) : options.night ? comparison.night : comparison.short
    if round_count === nothing
        println(stderr, "say a kind, and the number of its rounds or `--night`. Without both, it is the short comparison. The kinds are ",
                join(sort!(collect(keys(COMPARISONS))), ", "))
        exit(2)
    end
    seeds = select_part(range(options.seed; length = round_count), options.part)
    end_time = time() + options.time
    build_package()
    # The processes use one build of the server, because each build checks the whole compiler and needs almost 4 GB, also when no function changed.
    server = loads_helper(joinpath(@__DIR__, "$(comparison.helper).jl"), "NewServerUse") ? build_test_server() : nothing
    has_passed = run_comparison(arguments[1], seeds; least_round_count = min(length(seeds), comparison.short),
                                least = get(comparison, :least, nothing), process_count = options.processes, has_all_output = options.full, server,
                                time_limit = options.limit, memory_limit = options.memory * 2^20, end_time)
    exit(has_passed ? 0 : 1)
end
