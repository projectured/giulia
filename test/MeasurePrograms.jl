# The programs of the measure in `measure/`: their list, the build of each one as an executable of Giulia, and the run of each one in stock
# Julia. Both systems read `measure/Rounds.gl` first, and then the file of the program. The compiler reads its own files and `compile_text`
# before them. A program can also have a version in C, and use groups of the library, which stock Julia does not read because it has its own types.

load_helpers("NewServerUse", "CompilerExecutable", "LanguageText")

const MEASURE_FOLDER = joinpath(dirname(@__DIR__), "measure")

"""
A program of the measure: its file, its start function, and the count of rounds R of the measure, which gives about 1 s of work in the slower
system. Then whether it is the compiler, whether it prints lines in each round and not only a number at its end, the file of its version in C or `nothing`, and
the groups of the library that it uses.
"""
struct MeasureProgram
    file::String
    start::String
    round_count::Int
    is_compiler::Bool
    prints_lines::Bool
    c_file::Union{Nothing,String}
    library_groups::Vector{String}
end

MeasureProgram(file, start, round_count; is_compiler = false, prints_lines = false, c_file = nothing, library_groups = String[]) =
    MeasureProgram(file, start, round_count, is_compiler, prints_lines, c_file, library_groups)

const MEASURE_PROGRAMS = [MeasureProgram("Fibonacci.gl", "run_fibonacci", 40000), MeasureProgram("BinaryTree.gl", "run_binary_tree", 2000),
                          MeasureProgram("Quicksort.gl", "run_quicksort", 4000), MeasureProgram("Mandelbrot.gl", "run_mandelbrot", 8000),
                          MeasureProgram("Bodies.gl", "run_bodies", 50000), MeasureProgram("Fannkuch.gl", "run_fannkuch", 12000),
                          MeasureProgram("MatrixProduct.gl", "run_matrix_product", 45000), MeasureProgram("GrownArray.gl", "run_grown_array", 9000),
                          MeasureProgram("TextWork.gl", "run_text_work", 15000), MeasureProgram("Shapes.gl", "run_shapes", 180000),
                          MeasureProgram("SetHits.gl", "run_set_hits", 1500; library_groups = ["set.gl"]),
                          MeasureProgram("SetMisses.gl", "run_set_misses", 3000; library_groups = ["set.gl"]),
                          MeasureProgram("DictionaryCopies.gl", "run_dictionary_copies", 15000; library_groups = ["pair.gl", "set.gl", "dictionary.gl"]),
                          MeasureProgram("Hanoi.gl", "run_hanoi", 2000; prints_lines = true, c_file = "Hanoi.c"),
                          MeasureProgram("CompilerRounds.gl", "run_compiler_rounds", 3; is_compiler = true)]

"The name of a program without `.gl`, which is also the name of its branch in the store, in small letters."
get_program_name(program::MeasureProgram) = splitext(program.file)[1]

"The files that a run of the compiler reads: its source, and the text that stock Julia reads before `Rounds.gl`. Each process writes them once."
const get_compiler_files = OncePerProcess{NamedTuple{(:source, :program),Tuple{String,String}}}() do
    folder = mktempdir()
    source, program = joinpath(folder, "compiler.gl"), joinpath(folder, "compiler-program.gl")
    write(source, CompilerInJulia.SOURCE)
    write(program, CompilerInJulia.SOURCE * "\n" * COMPILE_TEXT * "\n")
    (; source, program)
end

"The arguments of a run of a program: the count of its rounds, and for the compiler the path of its source."
make_run_arguments(program::MeasureProgram, rounds) = program.is_compiler ? [string(rounds), get_compiler_files().source] : [string(rounds)]

"The command that runs the executable of a program with a count of rounds."
make_giulia_command(path, program::MeasureProgram, rounds) = `$path $(make_run_arguments(program, rounds))`

"""
Build the version in C of a program in a folder, with the optimization that Giulia uses and for the processor of this machine, as `giulia build` does. Return the
path of its executable, which takes the count of the rounds.
"""
function build_c_version(folder, program::MeasureProgram)
    path = joinpath(folder, lowercase(get_program_name(program)) * "-c")
    run(`cc -O2 -march=native -Wall -Wextra -o $path $(joinpath(MEASURE_FOLDER, program.c_file))`)
    return path
end

"""
The text of a program of the measure, as the store takes it: for the compiler, each of its files in a group of its own and `compile_text`; then
the groups of the library that the program uses, the shared parts and the file of the program.
"""
function make_measure_text(program::MeasureProgram)
    read_measure_file(file) = read(joinpath(MEASURE_FOLDER, file), String)
    compiler = !program.is_compiler ? "" :
        join(("# group $file.gl\n" * read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String) for file in CompilerInJulia.FILES), "\n") *
        "\n# group compile.gl\n\n" * COMPILE_TEXT * "\n"
    library = join("# group $name\n" * read_library_group(name) * "\n" for name in program.library_groups)
    return compiler * library * "# group Rounds.gl\n" * read_measure_file("Rounds.gl") * "\n# group $(program.file)\n" * read_measure_file(program.file)
end

"""
The most seconds of a request that takes or builds a program of the measure. `CompilerRounds` has the source of the compiler, and its `set` alone needs 27 s when
the processor runs at 2 GHz.
"""
const BUILD_LIMIT = 120

"""
Build each program in a branch of its own, with a server in the folder, and return the path of the executable of each one by its file. The
server stops after the builds. It has a fixed seed, so each build gives the same numbers to the new things, and a program that selects its
methods when it runs has the same tables in each build.
"""
function build_measure_programs(folder, programs = MEASURE_PROGRAMS)
    server = start_new_server(folder; seed = 1)
    try
        paths = Dict{String,String}()
        for program in programs
            branch = lowercase(get_program_name(program))
            check_answer(send_command(folder, "branch", branch, "main"), "the branch $branch")
            check_answer(send_command(folder, "set", branch; input = make_measure_text(program), limit = BUILD_LIMIT), "the set of $(program.file)")
            paths[program.file] = joinpath(folder, branch)
            check_answer(send_command(folder, "build", branch, "$(program.start)(Vector{String})", paths[program.file]; limit = BUILD_LIMIT), "the build of $(program.file)")
        end
        return paths
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

function check_answer((code, answer), work)
    code == 0 && !occursin("\"error\"", answer) || error("$work failed: $(first(answer, 2000))")
    return answer
end

"""
The code that stock Julia runs for programs of the measure. It reads each program into a module of its own, so two programs can have functions
with the same name, with the checks of the conditions of the language, and calls its start function. Its arguments are the path of
`ConditionChecks.jl`, the folder of the measure, and for each call: the file that the program reads first or an empty text, the file of the
program, its start function, the count of the arguments of the start function, and these arguments.
"""
const JULIA_RUN_CODE = """
    include(ARGS[1])
    let folder = ARGS[2], position = 3
        while position <= length(ARGS)
            before, file, start, count = ARGS[position], ARGS[position + 1], ARGS[position + 2], parse(Int, ARGS[position + 3])
            arguments = ARGS[position + 4:position + 3 + count]
            position = position + 4 + count
            # Each step runs in the newest world: an `include` with a `mapexpr` keeps the function in a constant of `Main` that the next one reads.
            program = Module(:MeasureProgram)
            # The functions of the language for the arenas that the compiler calls. In Julia, a block is the call of its function.
            Core.eval(program, :(run_in_arena(f) = f(); place_beside(owner, value) = value))
            for path in (before, joinpath(folder, "Rounds.gl"), joinpath(folder, file))
                isempty(path) || Base.invokelatest(Base.include, add_condition_checks, program, path)
            end
            status = Base.invokelatest(() -> getfield(program, Symbol(start))(arguments))
            status == 0 || exit(status)
        end
    end
    """

"The command that runs calls of programs of the measure in one process of stock Julia. Each call is a program and its count of rounds."
function make_julia_command(calls)
    arguments = String[joinpath(dirname(@__DIR__), "src", "ConditionChecks.jl"), MEASURE_FOLDER]
    for (program, rounds) in calls
        run_arguments = make_run_arguments(program, rounds)
        before = program.is_compiler ? get_compiler_files().program : ""
        append!(arguments, [before, program.file, program.start, string(length(run_arguments)), run_arguments...])
    end
    return `$(Base.julia_cmd()) --startup-file=no -e $JULIA_RUN_CODE $arguments`
end
