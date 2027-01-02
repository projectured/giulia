# The search for the libraries of the system: which file it takes, and what it says when there is none.

using Giulia: LLVM_VERSIONS, LibraryException, find_llvm, find_sqlite
using Libdl: Libdl

get_message(action) = try
    action()
    "no error"
catch exception
    exception isa LibraryException ? exception.message : rethrow()
end

"Compile a function in a process of its own with an LLVM library. Return the version of LLVM and the key of the code."
function compile_with(library)
    program = """
        text = "define i64 @function(ptr %table, i64 %x) nounwind {\\n %y = add i64 %x, 1\\n ret i64 %y\\n}"
        block = Giulia.with_target_machine(machine -> Giulia.make_code_block(Giulia.compile_llvm_text(text, machine)))
        print(Giulia.get_llvm_version().major, ' ', isempty(block), ' ', Giulia.compute_key(text))
        """
    return split(read(addenv(`$(make_julia_command()) -e "import Giulia; $program"`, "GIULIA_LLVM" => library), String))
end

@testset "the libraries of the system" begin
    @testset "a library that the system has" begin
        path = find_llvm("")
        @test find_llvm(path) == path && Giulia.read_llvm_version(Libdl.dlopen(path)).major in LLVM_VERSIONS
        # The version that made the seed comes first, and then the newest one. A chosen library is stronger.
        numbers = filter(number -> Libdl.dlopen("libLLVM-$number.so"; throw_error = false) !== nothing, LLVM_VERSIONS)
        find_number(best) = Giulia.read_llvm_version(Libdl.dlopen(find_llvm(""; best))).major
        @test map(find_number, numbers) == numbers && find_number(19) == maximum(numbers)
        @test find_number(Giulia.read_seed_llvm_number()) == Giulia.read_llvm_version(Libdl.dlopen(path)).major
        @test all(number -> find_llvm(path; best = number) == path, numbers)
        @test Libdl.dlopen(find_sqlite()) != C_NULL
    end

    @testset "a library that is missing or does not fit" begin
        @test get_message(() -> find_llvm(""; versions = 90:91)) ==
              "the system has no library of LLVM with a version from 90 to 91; install one, which Ubuntu has in the packages libllvm90 to libllvm91, " *
              "or put the path of the library into the variable GIULIA_LLVM"
        @test endswith(get_message(() -> find_llvm(""; versions = 90:91, best = 90)), " into the variable GIULIA_LLVM. The best one is libllvm90, which made the code of this server")
        @test startswith(get_message(() -> find_llvm("/no/such/file")), "GIULIA_LLVM names no library of LLVM: could not load library \"/no/such/file\"")
        @test startswith(get_message(() -> find_llvm(find_sqlite())), "GIULIA_LLVM names no library of LLVM: could not load symbol \"LLVMGetVersion\"")
        @test contains(get_message(() -> find_llvm(find_llvm(""); versions = 90:91)), r"^GIULIA_LLVM names the version \d+\.\d+\.\d+ of LLVM, and Giulia works with a version from 90 to 91$")
        @test get_message(() -> find_sqlite("libsqlite3.so.90")) == "the system has no library libsqlite3.so.90; install SQLite, such as the package libsqlite3-0 of Ubuntu"
    end

    @testset "a server without its library ends at its start" begin
        mktempdir() do folder
            errors = IOBuffer()
            process = run(pipeline(ignorestatus(addenv(`$(make_julia_command()) -m Giulia $folder`, "GIULIA_LLVM" => "/no/such/file")); stdout = devnull, stderr = errors))
            @test process.exitcode == 1
            @test startswith(String(take!(errors)), "the server can not run: GIULIA_LLVM names no library of LLVM: ")
        end
    end

    # The machine code of one version is not taken for that of another one.
    @testset "each version of LLVM that the system has gives its own key" begin
        numbers = filter(number -> Libdl.dlopen("libLLVM-$number.so"; throw_error = false) !== nothing, LLVM_VERSIONS)
        answers = asyncmap(number -> compile_with("libLLVM-$number.so"), numbers)
        @test [(answer[1], answer[2]) for answer in answers] == [(string(number), "false") for number in numbers]
        @test allunique(last.(answers))
    end
end
