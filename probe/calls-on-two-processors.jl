# Does a program without a C function give the same results on two kinds of processors? Part 1 of step 1 of
# plan/pending/the-test-results-go-with-a-version.md.
#
# `run` writes what each call gives into a file, and `compare` compares two such files:
#
#   julia --project probe/calls-on-two-processors.jl run <file> [--programs <count, 1000>] [--processes <count>] [--for <processor of LLVM>]
#   julia --project probe/calls-on-two-processors.jl compare <file> <other file>
#
# The two runs need the same version of LLVM, because it is a part of the key of a result. `GIULIA_LLVM` names the library.
#
# The calls have two parts:
#
#   programs     random programs of the whole language, with 6 calls for each one. A result has the bits of each float.
#   operations   one program for each operation with floats, which does it with 1,000,000 values. Half of them are random bits, so they have each
#                size, and the others are near 1. A result has a hash of the bits of all values.
#
# The bits of a `NaN` have a place of their own in a result, so `compare` counts the calls that differ only in them. It also counts the programs
# with other machine code in the two files, so it shows that the two runs did not test the same code. With `--for znver3`, the code is for another
# processor than the one that runs it, so a difference between two processors has a cause: the code, or the processor that runs it.
#
# A line of the file has tabs between its parts. The line of a call has the program, the name of the function, the argument, the outcome, a hash of
# the names of the slots that ran, and the text of the result. The line of a program has the hash of its text and the hash of its machine code.

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("LanguageRun", "LanguageText", "RandomLanguageProgram")

# The run process works as in a normal run, without the many searches of the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

const TIME_LIMIT = 1.0                       # seconds of processor time for a call of a random program, as for a test
const LONG_TIME_LIMIT = 60.0                 # the same for a call of the program of an operation
const FIRST_SEED = 1000
const CALL_ARGUMENTS = ("", "héllo")
const NAN_MARK = "NaN "
const NO_CODE = "LLVM refuses the text"

find_option(name, default) = (place = findfirst(==(name), ARGS); place === nothing ? default : ARGS[place+1])

const PROCESSOR = find_option("--for", "")

"The code of a text for LLVM, for the processor of `--for` or for this one."
function make_block_for_processor(llvm_text)
    processor = isempty(PROCESSOR) ? Giulia.get_processor() : (PROCESSOR, "")
    return make_code_block(with_target_machine(machine -> compile_llvm_text(llvm_text, machine), processor))
end

compute_short_hash(value) = bytes2hex(Giulia.sha256(value))[1:16]

"The same program, where the description of a `NaN` has its bits."
function show_nan_bits(text)
    for (type, bits) in ("Float64" => "UInt64", "Float32" => "UInt32")
        plain = "function describe(value::$type, depth::Int)::String\nif value != value\nreturn \"NaN\"\nend\n"
        text = replace(text, plain => replace(plain, "\"NaN\"" => "combine_texts([\"$NAN_MARK\", describe(reinterpret($bits, value), depth)])"))
    end
    return text
end

# Each operation with the type of its floats, the type of its result, and its expression. `a`, `b` and `c` are floats, `n` is a whole number with
# random bits, and `k` is a small one.
function list_operations()
    operations = []
    for (type, other, literal) in (("Float64", "Float32", ""), ("Float32", "Float64", "f0"))
        for expression in ("a + b", "a - b", "a * b", "a / b", "-a", "a * b + c", "a * b - c * a", "(a + b) * (a - b) / c", "sqrt(a * a)", "sqrt(a * a + b * b)", "round(a)",
                           "round(a * 1000.0$literal)", "a ^ 2", "a ^ 3", "a ^ -1", "a ^ -2", "a ^ k", "$type(n)", "$type(reinterpret(UInt64, n))", "$type(n & 65535) / 7.0$literal",
                           "$type(Int32(n & 2147483647))", "0.0$literal / (a - a)", "a - a", "Inf$(type == "Float32" ? "32" : "") * (a - a)")
            push!(operations, (type, type, expression))
        end
        push!(operations, (type, other, "$other(a)"), (type, "Int", "round(Int, $type(n & 1048575) / 3.0$literal)"))
    end
    return operations
end

"""
A program that does an operation with many values. The loop of the operation goes over arrays, so LLVM can do many operations at the same time. A second loop
adds the products of values near 1, in one order.
"""
function make_operation_program((type, result_type, expression))
    bits = type == "Float64" ? "UInt64" : "UInt32"
    take_bits(state) = type == "Float64" ? state : "UInt32($state >>> 32)"
    # The bits of a float from 1 to 2, and half of them get a sign.
    small = type == "Float64" ? "reinterpret(Float64, (state & UInt64(4503599627370495)) | UInt64(4607182418800017408))" :
            "reinterpret(Float32, (UInt32(state >>> 32) & UInt32(8388607)) | UInt32(1065353216))"
    read_bits(value, value_type) = value_type == "Float64" || value_type == "Int" ? "reinterpret(UInt64, $value)" : "UInt64(reinterpret(UInt32, $value))"
    return """
        function next_state(old::UInt64)
            state = xor(old, old << 13)
            state = xor(state, state >>> 7)
            return xor(state, state << 17)
        end
        function make_small_value(state::UInt64)
            if state & UInt64(2) == UInt64(2)
                return $small
            end
            return -($small)
        end
        function make_value(state::UInt64)
            if state & UInt64(1) == UInt64(1)
                return reinterpret($type, $(take_bits("state")))
            end
            return make_small_value(state)
        end
        function add_bits(hash::UInt64, bits::UInt64)
            return xor(hash, bits) * UInt64(1099511628211) + UInt64(12345)
        end
        function do_operation!(results::Vector{$result_type}, as::Vector{$type}, bs::Vector{$type}, cs::Vector{$type}, ns::Vector{Int}, k::Int)
            for index in 1:length(results)
                a = as[index]
                b = bs[index]
                c = cs[index]
                n = ns[index]
                results[index] = $expression
            end
        end
        function add_products(as::Vector{$type}, bs::Vector{$type})
            sum = $type(0)
            for index in 1:length(as)
                sum = sum + as[index] * bs[index]
            end
            return sum
        end
        function run_operation(text::String)::String
            state = UInt64(8817264546332525 + ncodeunits(text))
            hash = UInt64(1469598103934665603)
            nan_hash = hash
            nans = 0
            for round in 1:1000
                as = $type[]
                bs = $type[]
                cs = $type[]
                small_as = $type[]
                small_bs = $type[]
                ns = Int[]
                results = $result_type[]
                for index in 1:1000
                    state = next_state(state)
                    push!(as, make_value(state))
                    push!(small_as, make_small_value(state))
                    state = next_state(state)
                    push!(bs, make_value(state))
                    push!(small_bs, make_small_value(state))
                    state = next_state(state)
                    push!(cs, make_value(state))
                    state = next_state(state)
                    push!(ns, reinterpret(Int, state))
                    push!(results, $result_type(0))
                end
                do_operation!(results, as, bs, cs, ns, rem(round, 41) - 20)
                for result in results
                    if result != result
                        nans = nans + 1
                        nan_hash = add_bits(nan_hash, $(read_bits("result", result_type)))
                    else
                        hash = add_bits(hash, $(read_bits("result", result_type)))
                    end
                end
                hash = add_bits(hash, $(read_bits("add_products(small_as, small_bs)", type)))
            end
            return combine_texts([make_number_text(Int(hash >>> 1)), " ", make_number_text(nans), " $NAN_MARK", make_number_text(Int(nan_hash >>> 1))])
        end
        """
end

"""
The lines of a program with a name, and of its calls. A program whose text LLVM refuses has a fault of the compiler, so it has a line without calls.
"""
function describe_program(name, text, calls; time_limit)
    program = try
        compile_program(TEXT_FUNCTIONS * text)
    catch exception
        exception isa Giulia.LlvmException || rethrow()
        return [join(("program", name, compute_short_hash(text), NO_CODE), '\t')]
    end
    code_hash = compute_short_hash(read(program.code_path))
    results = run_calls(program, calls; time_limit)
    rm(program.code_path)
    lines = [join(("program", name, compute_short_hash(text), code_hash), '\t')]
    for ((function_name, argument), result) in zip(calls, results)
        used = compute_short_hash(join(sort!(collect(result.used_slots)), '\n'))
        push!(lines, join(("call", name, function_name, argument, result.outcome, used, escape_string(result.text)), '\t'))
    end
    return lines
end

function describe_random_program(seed)
    text, runs = make_language_program(MersenneTwister(seed))
    return describe_program("random $seed", show_nan_bits(text), [run => argument for run in runs for argument in CALL_ARGUMENTS]; time_limit = TIME_LIMIT)
end

function describe_operation(operation)
    return describe_program(join(operation, ", "), make_operation_program(operation), ["run_operation" => argument for argument in CALL_ARGUMENTS]; time_limit = LONG_TIME_LIMIT)
end

"The lines of a part of the programs: each `count`-th one, from the program `index` on."
function write_part(path, program_count, index, count)
    # A test of this project has the blocks of all programs in memory. This many programs need the memory for other things.
    @eval make_block(llvm_text) = (length(CODE_BLOCKS) > 5000 && empty!(CODE_BLOCKS); get!(() -> make_block_for_processor(llvm_text), CODE_BLOCKS, llvm_text))
    open(path, "w") do file
        for seed in FIRST_SEED+index-1:count:FIRST_SEED+program_count-1
            foreach(line -> println(file, line), Base.invokelatest(describe_random_program, seed))
        end
        for operation in list_operations()[index:count:end]
            foreach(line -> println(file, line), Base.invokelatest(describe_operation, operation))
        end
    end
end

read_first_line(command) = first(readlines(command))

function run_all(path)
    program_count = parse(Int, find_option("--programs", "1000"))
    process_count = parse(Int, find_option("--processes", string(Sys.CPU_THREADS)))
    parts = ["$path.part-$index" for index in 1:process_count]
    options = isempty(PROCESSOR) ? String[] : ["--for", PROCESSOR]
    seconds = @elapsed begin
        julia = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) $(@__FILE__)`
        processes = [run(pipeline(`$julia part $part $program_count $index $process_count $options`; stdout, stderr); wait = false) for (index, part) in enumerate(parts)]
        foreach(wait, processes)
        all(success, processes) || error("a process did not end well")
    end
    name, features = Giulia.get_processor()
    open(path, "w") do file
        println(file, "# machine\t", strip(last(split(first(filter(startswith("model name"), readlines("/proc/cpuinfo"))), ':'))), ", ", name)
        println(file, "# code for\t", isempty(PROCESSOR) ? name : PROCESSOR)
        println(file, "# features\t", join(filter(startswith('+'), split(features, ',')), ' '))
        println(file, "# LLVM\t", Giulia.get_llvm_version())
        println(file, "# C library\t", read_first_line(`ldd --version`))
        println(file, "# C compiler\t", read_first_line(`cc --version`))
        println(file, "# Julia\t", VERSION)
        println(file, "# seconds\t", round(Int, seconds), " with ", process_count, " processes")
        foreach(line -> println(file, line), sort!(reduce(vcat, readlines.(parts))))
    end
    foreach(rm, parts)
    foreach(println, filter(startswith("#"), readlines(path)))
end

struct CallLine
    outcome::String
    used::String
    text::String
end

function read_file(path)
    heads, programs, calls = String[], Dict{String,NTuple{2,String}}(), Dict{NTuple{3,String},CallLine}()
    for line in readlines(path)
        parts = split(line, '\t')
        if first(parts) == "program"
            programs[parts[2]] = (parts[3], parts[4])
        elseif first(parts) == "call"
            calls[(parts[2], parts[3], parts[4])] = CallLine(parts[5], parts[6], parts[7])
        else
            push!(heads, join(parts[2:end], " "))
        end
    end
    return heads, programs, calls
end

"The text of a result without the bits of each `NaN`."
hide_nan_bits(text) = replace(text, Regex("$NAN_MARK\\d+(:\\d+)?") => "NaN")

has_limit(call) = call.outcome in ("time_over", "stack_full") || startswith(call.text, "the run used ")

function compare_files(path, other_path)
    (heads, programs, calls), (other_heads, other_programs, other_calls) = read_file(path), read_file(other_path)
    foreach((head, other) -> println(head == other ? head : "$head   |   $other"), heads, other_heads)
    println()
    keys(programs) == keys(other_programs) && keys(calls) == keys(other_calls) || error("the two files have other programs or calls")
    for (part, is_in_part) in ("random programs" => startswith("random "), "operations" => !startswith("random "))
        names = sort!(filter(is_in_part, collect(keys(programs))))
        own_calls = sort!(filter(call -> is_in_part(first(call)), collect(keys(calls))))
        other_text = count(name -> programs[name][1] != other_programs[name][1], names)
        other_code = count(name -> programs[name][2] != other_programs[name][2], names)
        limited = filter(call -> has_limit(calls[call]) || has_limit(other_calls[call]), own_calls)
        compared = setdiff(own_calls, limited)
        get_all(call) = (call.outcome, call.text, call.used)
        get_without_bits(call) = (call.outcome, hide_nan_bits(call.text), call.used)
        different = filter(call -> get_without_bits(calls[call]) != get_without_bits(other_calls[call]), compared)
        with_nan = filter(call -> occursin(NAN_MARK, calls[call].text), compared)
        nan_only = filter(call -> get_all(calls[call]) != get_all(other_calls[call]), setdiff(compared, different))
        println(part, ": ", length(names), " programs, ", other_text, " with another text, ", other_code, " with other machine code, ",
                count(name -> programs[name][2] == NO_CODE, names), " that LLVM refuses")
        println("  ", length(own_calls), " calls: ", length(compared), " compared, ", length(limited), " reached a limit of the run, ",
                count(call -> calls[call].outcome == "passed", compared), " gave a result")
        println("  limits: ", count(call -> calls[call] == other_calls[call], limited), " alike in both files, ", count(call -> calls[call] != other_calls[call], limited), " not")
        println("  ", length(different), " differ")
        println("  ", length(with_nan), " have a NaN in the result, and ", length(nan_only), " differ only in the bits of a NaN")
        for call in Iterators.take([different; nan_only], 60)
            println("    ", join(call, " | "), "\n      ", calls[call].outcome, " ", first(calls[call].text, 160), "\n      ", other_calls[call].outcome, " ", first(other_calls[call].text, 160))
        end
    end
end

mode = first(ARGS)
if mode == "run"
    run_all(abspath(ARGS[2]))
elseif mode == "part"
    write_part(ARGS[2], parse(Int, ARGS[3]), parse(Int, ARGS[4]), parse(Int, ARGS[5]))
elseif mode == "compare"
    compare_files(ARGS[2], ARGS[3])
else
    error("the first argument is `run` or `compare`")
end
