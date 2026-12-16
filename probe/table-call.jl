# Measures what a call through the program table costs, with the mark of the function that runs. The same LLVM text, from
# the compiler, is compiled in five ways, and stock Julia runs the same program. Each way must give the same result.
# Run: julia --project probe/table-call.jl
using Giulia
using Giulia: check_program, compile_llvm_text, make_code_block, make_compile_input, make_program, with_target_machine, write_llvm_function

const CHAIN_LENGTH = 10_000

# Each program: its text, its call, and how many calls of a function this makes.
count_calls(n) = n < 2 ? 1 : 1 + count_calls(n - 1) + count_calls(n - 2)
const RECURSION = """
function run(n::Int)::Int
    if n < 2
        return n
    end
    return run(n - 1) + run(n - 2)
end
"""
const SMALL_FUNCTIONS = """
struct Pair
    first::Int
    second::Int
end
function is_small(n::Int)
    return n < 2
end
function make_pair(n::Int)
    return Pair(n - 1, n - 2)
end
function add(pair::Pair)
    return pair.first + pair.second
end
function run(n::Int)::Int
    if is_small(n)
        return n
    end
    pair = make_pair(n)
    return add(Pair(run(pair.first), run(pair.second)))
end
"""
const CHAIN = join("function work_$index(x::Int)\n    return x + $(index == CHAIN_LENGTH ? "$index" : "work_$(index + 1)(x + $index)")\nend\n" for index in 1:CHAIN_LENGTH) *
              "function run(n::Int)::Int\n    if n < 1\n        return 0\n    end\n    return work_1(n) + run(n - 1)\nend\n"
const PROGRAMS = [("one function that calls itself", RECURSION, 32, count_calls(32)),
                  ("the same with three small functions", SMALL_FUNCTIONS, 32, 3count_calls(32) - 1),
                  ("a chain of $CHAIN_LENGTH functions", CHAIN, 200, 200 * (CHAIN_LENGTH + 1) + 1)]

"The text of one module with all functions of a program. The first function, `start`, fills the table and calls `run`."
function write_module(text, has_table, has_marks, can_inline)
    program = make_program(text)
    checks = check_program(program)
    slots = sort!([slot for (slot, check) in checks if check isa Giulia.FunctionCheck])
    numbers = Dict(slot => number for (number, slot) in enumerate(slots))
    functions = map(slots) do slot
        lines = split(write_llvm_function(make_compile_input(program, checks, slot), numbers), '\n')
        # The code file puts each function at a place that 64 divides.
        has_table && (lines[1] = replace(lines[1], r" \{$" => " align 64 {"))
        lines[1] = replace(lines[1], "define " => "define hidden ", "@function" => "@f$(numbers[slot])", "nounwind" => can_inline ? "nounwind" : "nounwind noinline \"disable-tail-calls\"=\"true\"")
        has_marks || deleteat!(lines, 2:3)
        entries, names = Dict{String,String}(), Dict{String,String}()
        for (index, line) in enumerate(lines)
            entry = match(r"^  (%value\d+) = getelementptr ptr, ptr %table, i64 (\d+)$", line)
            entry === nothing || (entries[entry[1]] = entry[2])
            address = match(r"^  (%value\d+) = load ptr, ptr (%value\d+)$", line)
            address === nothing || (names[address[1]] = "@f" * entries[address[2]])
            has_table || (lines[index] = replace(line, r"(?<= )%value\d+(?=\(ptr %table)" => name -> names[name]))
        end
        join(lines, '\n')
    end
    fill = join("  %entry$number = getelementptr ptr, ptr %table, i64 $number\n  store ptr @f$number, ptr %entry$number\n" for number in values(numbers))
    start = "define i64 @start(ptr %table, i64 %n, i64 %is_first) {\n  %must_fill = icmp eq i64 %is_first, 1\n  br i1 %must_fill, label %fill, label %go\nfill:\n" * fill *
            "  ret i64 0\ngo:\n  %result = call i64 @f$(numbers["run(Int)"])(ptr %table, i64 %n)\n  ret i64 %result\n}\n"
    return start * join(functions), length(slots)
end

"Put the code into memory that can run. Return a function that calls `run`."
function load_code(text, function_count)
    block = with_target_machine(machine -> make_code_block(compile_llvm_text(text, machine)))
    path, file = mktemp()
    write(file, block); flush(file)
    code = @ccall mmap(C_NULL::Ptr{Cvoid}, length(block)::Csize_t, 5::Cint, 1::Cint, fd(file)::Cint, 0::Int64)::Ptr{Cvoid}
    memory = zeros(UInt64, 2function_count + 2)                      # the marks, and then the addresses
    table = pointer(memory, function_count + 2)
    call(n, is_first) = GC.@preserve memory @ccall $code(table::Ptr{Cvoid}, n::Int, is_first::Int)::Int
    call(0, 1)
    return n -> call(n, 0)
end

get_best_time(run, n) = minimum(@elapsed(run(n)) for _ in 1:15)

const WAYS = [("through the table, with marks (the prototype)", true, true, false),
              ("through the table, no marks", true, false, false),
              ("direct, with marks", false, true, false),
              ("direct, no marks", false, false, false),
              ("direct, no marks, LLVM can join the functions", false, false, true)]

println("the time for one call in ns, with the work of the function; the best of 15 runs\n")
println(" "^48, join(lpad(name, 38) for (name, _, _, _) in PROGRAMS))
expected = map(PROGRAMS) do (_, text, n, _)
    julia_module = Module()
    Core.eval(julia_module, Meta.parseall(text))
    run = Base.invokelatest(getglobal, julia_module, :run)
    (Base.invokelatest(run, n), Base.invokelatest(get_best_time, run, n))
end
for (way, has_table, has_marks, can_inline) in WAYS
    print(rpad(way, 48))
    for ((name, text, n, call_count), (result, _)) in zip(PROGRAMS, expected)
        run = load_code(write_module(text, has_table, has_marks, can_inline)...)
        run(n) == result || error("$name, $way: $(run(n)) is not $result")
        print(lpad(round(1e9get_best_time(run, n) / call_count; digits = 2), 38))
    end
    println()
end
println(rpad("Julia $VERSION", 48), join(lpad(round(1e9time / call_count; digits = 2), 38) for ((_, _, _, call_count), (_, time)) in zip(PROGRAMS, expected)))
