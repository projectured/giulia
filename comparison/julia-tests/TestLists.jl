# The lists that a person wrote for the tests of Julia: the files, what depends on the implementation of Julia, the known differences, and the plans that bring a feature.

const LANGUAGE_FILES = split("core subtype syntax tuple missing atomics namedtuple operators keywordargs functional typegroup some enums ambiguous exceptions copy goto error scopedvalues
    staged triplequote specificity simdloop euler deprecation_exec vecelement interpreter")

# A check that needs one of these names depends on the implementation of Julia. `Base.ispublic` finds the names that `Base` and `Core` keep for themselves, so they are not here.
const IMPLEMENTATION_NAMES = Dict(String(name) => reason for (reason, names) in (
    "the code that the compiler makes" => "code_typed code_lowered code_llvm code_native Compiler Intrinsics precompile llvmcall typeintersect",
    "the methods and the places of the code" => "methods which @which functionloc InteractiveUtils",
    "the memory, and a call of C" => "ccall cglobal @ccall unsafe_load unsafe_store! unsafe_convert pointer pointer_from_objref fieldoffset Libdl",
    "the garbage collector and its counts" => "GC @allocated @allocations @timed",
    "the calls that waited at an exception" => "stacktrace backtrace catch_backtrace",
    "the system" => "Sys Cmd run") for name in split(names))

# A check that needs one of these names gives code to the compiler while it runs.
const COMPILER_NAMES = Set(split("eval @eval include include_string evalfile Meta invokelatest @invokelatest macroexpand @macroexpand"))

# The fields of a type, of a method table and of a task, which are no part of the language.
const IMPLEMENTATION_FIELDS = r"\.(n_uninitialized|body|types|parameters|super|flags|mt|cache|sticky|instance|wrapper|layout|lb|ub|mem)\b"

# Single checks that depend on the implementation, and that no rule finds. `check` is the text of the check in one line.
const IMPLEMENTATION_CHECKS = @NamedTuple{file::String, check::String, reason::String}[
    (file = "core", check = raw"""@test_throws(ErrorException("setfield!: const field .name of type DataType cannot be changed"), setfield!(Int, :name, Int.name))""",
        reason = "a field of a type or of a task: .name"),
    (file = "subtype", check = "@test fieldnames(UnionAll) === (:var, :body)", reason = "a field of a type or of a task: .var"),
    (file = "functional", check = "@test size(g.iter)==(2,3)", reason = "a field of a generator: .iter"),
    (file = "functional", check = "@test gen.iter == 1:10", reason = "a field of a generator: .iter"),
    (file = "functional", check = "@test gen.f(first(1:10)) == iterate(gen)[1]", reason = "a field of a generator: .f"),
    (file = "atomics", check = "@test sizeof(T1) == 6", reason = "the place of a field in the memory: sizeof"),
    (file = "atomics", check = "@test sizeof(T2) == 8", reason = "the place of a field in the memory: sizeof"),
    (file = "atomics", check = "@test 64 == sizeof(r) < sizeof(ar)", reason = "the place of a field in the memory: sizeof"),
    (file = "atomics", check = "@test sizeof(mr) == length(mr) * (sizeof(r) + 16)", reason = "the place of a field in the memory: sizeof"),
    (file = "enums", check = raw"""@test repr("text/plain", Fruit) == "Enum $(string(Fruit)):\napple = 0\norange = 1\nkiwi = 2\"""", reason = "the print of a type"),
    (file = "enums", check = raw"""@test repr("text/plain", UI8) == "Enum $(string(UI8)):\nten = 0x0a\nthr = 0x03\nsevn = 0x07\nfiftn = 0xf0\"""", reason = "the print of a type"),
    (file = "missing", check = "@test sprint(showerror, MissingException(\"test\")) == \"MissingException: test\"", reason = "the text of an exception"),
    (file = "error", check = "@test str == \"CompositeException()\\n\"", reason = "the text of an exception"),
    (file = "error", check = "@test str == \"something sad has happened even earlier\\n\\n...and 2 more exceptions.\\n\"", reason = "the text of an exception"),
    (file = "ambiguous", check = raw"""@test occursin("Possible fix, define\n ambig(::Integer, ::Integer)", errstr)""", reason = "the text of an exception"),
]

# Each check that Giulia accepts and that gives another result than in Julia. `cause` names the exception in the document of the language, or the open fault.
const KNOWN_DIFFERENCES = @NamedTuple{file::String, check::String, cause::String}[
    (file = "core", check = "@test_throws ErrorException show(io, Sgnd(1))", cause = "a struct below `Integer` has the print of a struct, and the print of Julia stops for it (language.md, \"The print of a value\")"),
    (file = "namedtuple", check = "@test_throws FieldError abstr_nt_22194_2()", cause = "a name that no part of a tuple has ends the run, and no `catch` takes it (language.md, \"Tuples with names\")"),
]

# The plans that the table below names, as files of `plan/`.
const PLAN_FILES = Dict(
    "values" => "the-language-gets-the-values-of-julia", "simple forms" => "a-program-keeps-the-simple-forms-of-julia", "macros" => "the-macros-are-a-program-of-their-own",
    "tasks" => "a-program-has-tasks-files-and-processes", "calls" => "a-call-selects-its-method-when-the-program-runs", "fields" => "a-field-is-found-by-its-name",
    "operations" => "an-operation-is-a-call-of-a-function", "memory" => "the-program-gets-its-memory-back", "the smallest language" => "the-smallest-language-runs-the-whole-cycle")

# The plan that brings what a message of Giulia names, or that decided against it. The first pattern that fits `"<kind>: <name>"` counts, and a reason with an empty text or without a
# pattern has no plan.
const PLANS = [
    r"^form: write `@noinline` right before" => "simple forms, step 1",
    r"@(inline|inbounds|simd|propagate_inbounds|nospecialize|noinline)\b" => "simple forms, step 1",
    r"@(atomic\w*|spawn|threads)\b|an `@atomic`" => "tasks, step 5",
    r"@(isdefined|goto|label|__MODULE__|enum|generated)\b" => "",
    r"^form: (the macro @|a definition of a macro|a `quote`|a default value of a field)|^function: @|`@(lock|sync)`" => "macros, step 4",
    r"^form: (write the function with `function`|write the whole assignment|compare two values at a time|write a loop as|write the text about a definition)" => "simple forms, step 1",
    r"^form: (write a number with decimal digits|a symbol has the form|write `\*` between)" => "simple forms, step 1",
    r"^form: (a path through|nothing uses this value)" => "simple forms, step 2",
    r"^form: (let$|an `if` is a statement|a `try` is a statement|an assignment is a statement|a block with a value|`local`|a value is missing before `local`)" => "simple forms, step 3",
    r"^form: a `const` field" => "simple forms, step 4",
    r"^form: code that runs at the top level" => "the smallest language decided against it",
    r"^form: a type has no `where` of its own" => "",
    r"^form: (`f\(items\.\.\.\)`|`\.\.\.` before the `=`|a variable number of arguments)" => "values, step 3",
    r"^form: (a list from a rule|a matrix|a regular expression|`f\.\(items\)`|the operator `:`|a new line can not be after the `:`)" => "values, step 4",
    r"^form: (a union is no value|Union)" => "calls, step 4",
    r"step 4 of plan/pending/a-call-selects" => "calls, step 4",
    r"^type: (Dict|AbstractDict|Set|AbstractSet|IdDict|Base\.IdSet|WeakRef|WeakKeyDict)$" => "memory, step 4",
    r"^type: (BigInt|BigFloat|Int128|UInt128|Complex|ComplexF\d+|Rational)$" => "values decided against it",
    r"^type: (UnionAll|TypeVar|Union|Core\.TypeofBottom)$" => "calls, step 4",
    r"^type: (Matrix|Array|AbstractArray|AbstractMatrix|AbstractVector|UnitRange|AbstractRange|StepRange|OneTo|Regex|SubString)$" => "values, step 4",
    r"^function: (getproperty|setproperty!|propertynames|hasproperty)$|^form: `(getproperty|setproperty!)` of Julia takes" => "fields, step 4",
    r"^function: (supertype|typejoin|typeintersect|nameof|isabstracttype|isconcretetype|isstructtype|isprimitivetype|ismutabletype|isbitstype|fieldtype|fieldtypes|eltype)$" => "operations, step 6",
    r"^(function|type|value|exception): " => "values, step 5, when the editor needs it",
]
