# How fast are loops over arrays with other notes and other passes for LLVM, against stock Julia? Apply `array-loops/array-loops.patch` first, on commit 565f917e3. The
# compiler then writes all notes, and `GIULIA_PROBE_NOTES` and `GIULIA_PROBE_PASSES` (`src/Llvm.jl`) select what LLVM gets, so one process has all compilers.
#
#   julia --project probe/array-loops.jl texts <folder>                       # the text for LLVM of each function of the loops
#   julia --project probe/array-loops.jl code <folder> [<compiler>...]        # the machine code of each function of the loops
#   julia --project probe/array-loops.jl sample <file>                        # the texts for LLVM of each 8th function of the compiler and the server
#   julia --project probe/array-loops.jl control <file>                       # whether `today` gives the machine code of a text without any note
#   julia --project probe/array-loops.jl cost <file> [<compiler>...]          # the instructions that LLVM needs for these texts, and the size of their code
#   julia --project probe/array-loops.jl loops <turns> [<compiler>...]        # the ten loops of `array-loops/ArrayLoops.gl`: picoseconds for each pass
#   julia --project probe/array-loops.jl programs <turns> [<compiler>...]     # the programs of the measure: the processor time against stock Julia
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("LanguageRun", "CommandCount")
foreach(name -> delete!(ENV, name), ["GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"])

const O2 = "verify,default<O2>"
# The few passes that prepare a loop, then the pass that makes the two forms, and then the passes of today. `instcombine` must not come before `irce`: it writes the end of a
# loop in a form that `irce` does not take.
const TWO_FORMS = "verify,always-inline,function(sroa,early-cse<memssa>,simplifycfg,loop-mssa(licm),irce),default<O2>"
# The same, but a small loop with a known count of passes is unrolled first, as in Julia.
const UNROLLED_FORMS = replace(TWO_FORMS, "irce)" => "loop(indvars,loop-unroll-full),irce)")
const COMPILERS = ["today" => ("", O2), "kinds" => ("kinds", O2), "unaligned" => ("numbers", O2), "numbers" => ("numbers align", O2), "both" => ("kinds numbers align", O2),
                   "zero" => ("kinds numbers align zero", O2), "two-forms" => ("kinds numbers align zero", TWO_FORMS), "unrolled" => ("kinds numbers align zero", UNROLLED_FORMS)]

# The blocks of a loop over a range, as the compiler writes them.
const RANGE_LOOP = r"""block(\d+):
  (%x\d+) = load i64, ptr (%v\d+)
  (%x\d+) = sub i64 (\S+), \2
  (%x\d+) = icmp ugt i64 \4, 1023
  (%x\d+) = add nsw i64 \2, 1023
  (%x\d+) = select i1 \6, i64 \7, i64 \5
  br label %body\1
body\1:
  (%x\d+) = load i64, ptr \3
(.*?)step\1:
  (%x\d+) = load i64, ptr \3
  (%x\d+) = icmp eq i64 \11, \8
  (%x\d+) = add nsw i64 \11, 1
  store i64 \13, ptr \3
  br i1 \12, label %after\1, label %body\1
after\1:
"""s

# The same loop with a counter that starts at 0 in each block. The numbers in the expression are the groups of `RANGE_LOOP`.
const COUNTED_LOOP = s"""block\1:
  \2 = load i64, ptr \3
  \4 = sub i64 \5, \2
  \6 = icmp ult i64 \4, 1023
  %l\1 = select i1 \6, i64 \4, i64 1023
  \8 = add nuw nsw i64 %l\1, 1
  br label %body\1
body\1:
  %k\1 = phi i64 [ 0, %block\1 ], [ %n\1, %step\1 ]
  \9 = add nsw i64 \2, %k\1
\g<10>step\1:
  %n\1 = add nuw nsw i64 %k\1, 1
  \g<12> = icmp ult i64 %n\1, \8
  br i1 \g<12>, label %body\1, label %after\1
after\1:
  \g<11> = add nsw i64 \2, %l\1
  \g<13> = add i64 \g<11>, 1
  store i64 \g<13>, ptr \3
"""

function count_from_zero(text)
    # An outer loop contains the inner one, so its text changes in a later turn.
    while occursin(RANGE_LOOP, text)
        text = replace(text, RANGE_LOOP => COUNTED_LOOP)
    end
    return text
end

@eval Giulia function select_notes(whole::String, notes)
    "kinds" in notes || (whole = replace(whole, r"^!([678]) = !\{!\d, !\d, i64 0\}$"m => s"!\1 = !{!1, !1, i64 0}"))
    if !("numbers" in notes)
        whole = replace(whole, " dereferenceable(24)" => "", ", !dereferenceable_or_null !9" => "")
    elseif "align" in notes
        whole = replace(whole, " dereferenceable(24)" => " align 8 dereferenceable(24)", ", !dereferenceable_or_null !9" => ", !align !10, !dereferenceable_or_null !9") * "!10 = !{i64 8}\n"
    end
    "zero" in notes && (whole = $count_from_zero(whole))
    "zero" in notes || "counter" in notes || (whole = replace(whole, "add nsw i64" => "add i64"))
    return whole
end
const LOOPS_TEXT = read(joinpath(@__DIR__, "array-loops", "ArrayLoops.gl"), String)

with_compiler(action, (notes, passes)) = withenv(action, "GIULIA_PROBE_NOTES" => notes, "GIULIA_PROBE_PASSES" => passes)
select_compilers(names) = isempty(names) ? COMPILERS : [name => Dict(COMPILERS)[name] for name in names]

"Compile a program with each compiler. The compiler of Giulia works one time, and LLVM one time for each compiler."
function compile_with_each(text, compilers)
    return map(compilers) do (name, compiler)
        empty!(CODE_BLOCKS)
        name => with_compiler(() -> compile_program(text), compiler)
    end
end

function run_in_giulia(program, name, argument)
    result = only(run_calls(program, [name => argument]; time_limit = 120.0))
    result.outcome == Giulia.passed || error(result.text)
    return result.text
end

"Run a function of a text in a new process of stock Julia, and return the text that it gives."
function run_in_stock_julia(text, name, argument)
    return mktemp() do path, file
        write(file, text, "\nprint($name(ARGS[1]))\n")
        close(file)
        read(`$(Base.julia_cmd()[1]) --startup-file=no $path $argument`, String)
    end
end

"The rows of a run of the loops: (loop, count of elements) => (picoseconds, result)."
read_rows(text) = Dict((row = split(line, '\t'); (parse(Int, row[1]), parse(Int, row[2])) => (parse(Int, row[3]), row[4])) for line in eachline(IOBuffer(text)))

# Julia puts the elements of a large array at a multiple of 64 bytes, and Giulia at a multiple of 8. An instruction for 64 bytes is faster at a multiple of 64. This text
# moves the numbers of the loops in Julia 8 bytes away from it, so that both systems have the same place.
const MOVED_TEXT = replace(LOOPS_TEXT, "    data = make_loop_data(count)\n" => "    data = move_numbers!(make_loop_data(count))\n") * """

    const MOVED = Any[]

    function move_vector(values::Vector{T}) where {T}
        whole = Vector{T}(undef, length(values) + 16)
        push!(MOVED, whole)
        moved = unsafe_wrap(Array, pointer(whole) + mod(-Int(pointer(whole)), 64) + 8, length(values))
        return copyto!(moved, values)
    end

    function move_numbers!(data)
        for name in (:numbers, :target, :floats, :left, :right)
            setfield!(data, name, move_vector(getfield(data, name)))
        end
        return data
    end
    """

function measure_loops(turns, names)
    compilers = compile_with_each(LOOPS_TEXT, select_compilers(names))
    labels = [first.(compilers); "moved"; "julia"]
    least = Dict{Tuple{String,Int,Int},Int}()
    results = Dict{Tuple{Int,Int},Set{String}}()
    for _ in 1:turns, label in labels
        text = label == "julia" ? run_in_stock_julia(LOOPS_TEXT, "run_array_loops", "") : label == "moved" ? run_in_stock_julia(MOVED_TEXT, "run_array_loops", "") :
               run_in_giulia(Dict(compilers)[label], "run_array_loops", "")
        for ((loop, count), (time, result)) in read_rows(text)
            least[(label, loop, count)] = min(time, get(least, (label, loop, count), typemax(Int)))
            push!(get!(() -> Set{String}(), results, (loop, count)), result)
        end
    end
    all(==(1), length.(values(results))) || println("DIFFERENT RESULTS: ", filter(((_, found),) -> length(found) > 1, results))
    println("ps for each pass, the least of $turns turns: loop, elements, ", join(labels, ", "), "; then against Julia, and the last compiler against `moved`")
    for (loop, count) in sort!(collect(keys(results)))
        times = [least[(label, loop, count)] for label in labels]
        println(join(string.(Any[loop; count; times; round.([times[1:end-1] ./ times[end]; times[end-2] / times[end-1]]; digits = 2)]), '\t'))
    end
end

# A program of the measure as a function that gives its processor time and its number: it returns the number in place of writing it.
const PROGRAM_NAMES = ["Fannkuch", "MatrixProduct", "Quicksort", "Mandelbrot", "Bodies", "GrownArray", "Shapes", "BinaryTree", "TextWork"]
# A run needs about 10 ms, and the number is the least of 80 runs. So a run that another program of the machine interrupts does not count. A search for free memory is in few
# runs, so the number does not show its cost.
const PROGRAM_ROUNDS = Dict("Fannkuch" => 150, "MatrixProduct" => 400, "Quicksort" => 40, "Mandelbrot" => 80, "Bodies" => 450, "GrownArray" => 120,
                            "Shapes" => 1500, "BinaryTree" => 15, "TextWork" => 200)

function make_program_text(name)
    start = "run_" * lowercase(replace(name, r"(?<=[a-z])(?=[A-Z])" => "_"))
    read_file(file) = read(joinpath(dirname(@__DIR__), "measure", "$file.gl"), String)
    body = replace(read_file(name), r"    write_number\((.*)\)\n    return 0\nend" => s"    return \1\nend")
    return read_file("Rounds") * body * """

        function measure_program(argument::String)::String
            least = 1000000000000000000
            result = 0
            for turn in 1:80
                start = time_ns()
                result = $start([argument])
                time = Int(time_ns() - start)
                if time < least
                    least = time
                end
            end
            return string(least, " ", result)
        end
        """
end

function measure_programs(turns, names)
    println("ms, the least of $turns turns: program, ", join(first.(select_compilers(names)), ", "), ", julia; then against Julia")
    for name in PROGRAM_NAMES
        text = make_program_text(name)
        compilers = compile_with_each(text, select_compilers(names))
        labels = [first.(compilers); "julia"]
        least, results = Dict(label => typemax(Int) for label in labels), Set{String}()
        for _ in 1:turns, label in labels
            argument = string(PROGRAM_ROUNDS[name])
            answer = label == "julia" ? run_in_stock_julia(text, "measure_program", argument) : run_in_giulia(Dict(compilers)[label], "measure_program", argument)
            time, result = split(answer)
            least[label] = min(least[label], parse(Int, time))
            push!(results, result)
        end
        length(results) == 1 || println("DIFFERENT RESULTS: ", results)
        times = [least[label] for label in labels]
        println(join(Any[name; round.(times ./ 1e6; digits = 3); round.(times[1:end-1] ./ times[end]; digits = 3)], '\t'))
    end
end

function write_texts(folder)
    mkpath(folder)
    program = ask_about(LOOPS_TEXT)
    foreach(println, find_errors(program))
    for slot in filter(endswith(')'), get_slots(program))
        text = get_answer(program, Compiler.ASK_CODE, slot)
        text == "" && continue
        code = Compiler.read_code(program, text)
        whole = Compiler.fill_slot_numbers(code.text, collect(1:length(code.slots))) * CompilerInJulia.LLVM_TEXT_END
        write(joinpath(folder, replace(first(split(slot, '(')), '!' => "") * ".ll"), whole)
    end
    println(length(readdir(folder)), " texts")
end

"Write the text of the machine code of each function of the loops with each compiler."
function write_machine_code(folder, names)
    for (name, compiler) in select_compilers(names), path in readdir(mkpath(joinpath(folder, "texts")); join = true)
        text = chopsuffix(read(path, String), CompilerInJulia.LLVM_TEXT_END)
        empty!(CODE_BLOCKS)
        mktemp() do code_path, file
            write(file, with_compiler(() -> make_block(String(text)), compiler))
            close(file)
            target = joinpath(mkpath(joinpath(folder, name)), replace(basename(path), ".ll" => ".s"))
            write(target, read(`objdump -D -b binary -mi386:x86-64 -Mintel --no-show-raw-insn $code_path`))
        end
    end
end

# Each compiler works in a process of its own. Another process only changes the texts, and gives the cost of the start and of these changes.
const SAMPLE_STEP = 8

function write_sample(path)
    program = Giulia.check_server(Giulia.read_server_source()...)
    slots = [program.names.texts[slot] for slot in Giulia.list_server_slots(program)]
    numbers = Dict(slot => index for (index, slot) in enumerate(slots))
    texts = [Giulia.compute_llvm_text(Compiler, program, Compiler.get_number!(program.names, slot), numbers) for slot in slots[1:SAMPLE_STEP:end]]
    write(path, join(texts, '\0'))
    println(length(texts), " of ", length(slots), " functions, ", sum(ncodeunits, texts), " bytes")
end

function compile_sample(path, is_compiled)
    size = 0
    texts = String.(split(read(path, String), '\0'))
    with_target_machine() do machine
        if is_compiled
            size = sum(text -> only(reinterpret(Int, compile_stored_block(text, machine)[1:8])), texts)
        else
            compile_stored_block(texts[1], machine)
            size = sum(text -> ncodeunits(Giulia.select_notes(text, split(ENV["GIULIA_PROBE_NOTES"]))), texts)
        end
    end
    println(size)
end

# The compiler of `main` writes no note at all. `today` has the notes, but one kind for all memory, so it must give the same code.
function compare_with_plain_texts(path)
    texts = String.(split(read(path, String), '\0'))
    compile_all(change) = with_compiler(() -> with_target_machine(machine -> [compile_stored_block(change(text), machine) for text in texts]), Dict(COMPILERS)["today"])
    different = count(splat(!=), zip(compile_all(identity), compile_all(text -> replace(text, r", !tbaa !\d" => ""))))
    println(length(texts), " functions, ", different, " with other code")
end

function measure_cost(path, names)
    build_counter()
    run_part(name, is_compiled) = count_command(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(@__DIR__)) $(@__FILE__) part $path $name $is_compiled`)
    println("compiler, G instructions of LLVM, seconds, kB of code, then against the first one")
    base = nothing
    for (name, _) in select_compilers(names)
        start, whole = last(run_part(name, false)), run_part(name, true)
        numbers = [(last(whole)["instructions"] - start["instructions"]) / 1e9, (last(whole)["processor_ns"] - start["processor_ns"]) / 1e9, parse(Int, strip(first(whole))) / 1000]
        base = something(base, numbers)
        println(join(Any[name; round.(numbers; digits = 2); round.(numbers ./ base; digits = 4)], '\t'))
    end
end

if ARGS[1] == "texts"
    write_texts(ARGS[2])
elseif ARGS[1] == "code"
    write_texts(joinpath(ARGS[2], "texts"))
    write_machine_code(ARGS[2], ARGS[3:end])
elseif ARGS[1] == "sample"
    write_sample(ARGS[2])
elseif ARGS[1] == "control"
    compare_with_plain_texts(ARGS[2])
elseif ARGS[1] == "part"
    with_compiler(() -> compile_sample(ARGS[2], parse(Bool, ARGS[4])), Dict(COMPILERS)[ARGS[3]])
elseif ARGS[1] == "cost"
    measure_cost(ARGS[2], ARGS[3:end])
elseif ARGS[1] == "loops"
    measure_loops(parse(Int, ARGS[2]), ARGS[3:end])
elseif ARGS[1] == "programs"
    measure_programs(parse(Int, ARGS[2]), ARGS[3:end])
end
