# A function can not have the name of a type of Julia, because in Julia such a function changes the type. Each module of Julia
# also has its own `eval` and `include`. The list is that of Julia 1.14. A test compares it.
# Each name has a space before it and after it.
const JULIA_NAMES = " => AbstractArray AbstractChannel AbstractChar AbstractDict AbstractDisplay AbstractFloat AbstractIrrational AbstractLock AbstractMatch AbstractMatrix AbstractOneTo AbstractPattern AbstractPipe AbstractRange AbstractSet AbstractSlices AbstractString AbstractUnitRange AbstractVecOrMat AbstractVector Any ArgumentError Array AssertionError AsyncCondition AtomicMemory AtomicMemoryRef BigFloat BigInt BitArray BitMatrix BitSet BitVector Bool BoundsError BufferStream CanonicalIndexError CapturedException CartesianIndex CartesianIndices Cchar Cdouble Cfloat Channel Char Cint Cintmax_t Clong Clonglong Cmd CodeUnits Colon ColumnSlices Complex ComplexF16 ComplexF32 ComplexF64 ComposedFunction CompositeException ConcurrencyViolationError Condition Cptrdiff_t Cshort Csize_t Cssize_t Cstring Cuchar Cuint Cuintmax_t Culong Culonglong Cushort Cvoid Cwchar_t Cwstring DataType DenseArray DenseMatrix DenseVecOrMat DenseVector Dict DimensionMismatch Dims DirEntry DivideError DomainError EOFError Enum ErrorException Event Exception ExponentialBackOff Expr FieldError Fix Fix1 Fix2 Float16 Float32 Float64 Function Generator GenericMemory GenericMemoryRef GlobalRef HTML IO IOBuffer IOContext IOServer IOStream IdDict IdSet ImmutableDict IndexCartesian IndexLinear IndexStyle InexactError InitError Int Int128 Int16 Int32 Int64 Int8 Integer InterruptException InvalidStateException Irrational IteratorEltype IteratorSize KeyError LazyString LinRange LineNumberNode LinearIndices LoadError Lockable LogRange MIME Matrix Memory MemoryRef Method MethodError Missing MissingException Module NTuple NamedTuple Nothing Number OS_HANDLE OncePerProcess OncePerTask OncePerThread OneTo OrdinalRange OutOfMemoryError OverflowError Pair Pairs PartialQuickSort PermutedDimsArray Pipe PipeEndpoint ProcessFailedException Ptr QuoteNode Rational RawFD ReadOnlyMemoryError Real ReentrantLock Ref Regex RegexMatch Returns RoundingMode RowSlices SegmentationFault Semaphore Set SignalCondition Signed Slices Some StackOverflowError StepRange StepRangeLen StridedArray StridedMatrix StridedVecOrMat StridedVector String StringIndexError StringView SubArray SubString SubstitutionString Symbol SystemError TTY Task TaskFailedException Text TextDisplay Timer Tuple Type TypeEq TypeError TypeVar UInt UInt128 UInt16 UInt32 UInt64 UInt8 UUID UndefInitializer UndefKeywordError UndefRefError UndefVarError Union UnionAll UnitRange Unsigned Val VecElement VecOrMat Vector VersionNumber WeakKeyDict WeakRef eval include "

function is_julia_name(name::String)
    place = 1
    while place < ncodeunits(JULIA_NAMES)
        index = 1
        while index <= ncodeunits(name) && codeunit(JULIA_NAMES, place + index) == codeunit(name, index)
            index = index + 1
        end
        if index > ncodeunits(name) && get_byte(JULIA_NAMES, place + index) == 32
            return true
        end
        place = place + 1
        while get_byte(JULIA_NAMES, place) != 32
            place = place + 1
        end
    end
    return false
end
