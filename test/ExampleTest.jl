# The examples: what their programs print, the script that builds them, and the scripts that show a feature. No script leaves anything in the store. `CloneTest` runs
# the script that starts a store.

load_helpers("NewServerUse")

mktempdir() do folder
    store = mkdir(joinpath(folder, "store"))
    # The files of `mktemp` in the scripts.
    files = mkdir(joinpath(folder, "files"))
    example = joinpath(dirname(@__DIR__), "example")
    with_new_server(store) do send
        isfile(joinpath(store, "giulia")) || cp(Giulia.build_runtime(joinpath(dirname(@__DIR__), "build", "giulia")), joinpath(store, "giulia"))
        run_script(name, arguments...) = read(addenv(`sh $(joinpath(example, name)) $store $arguments`, "TMPDIR" => files), String)
        build_example(name, start...) = run_script("build.sh", joinpath(example, "$name.gl"), joinpath(folder, name), start...)
        # The table is the last part of the output.
        read_table(output) = split(last(split(output, "\n\n")), "\n"; keepempty = false)[2:end]
        list_branches() = [found[1] for found in eachmatch(r"\"branch\": \"([^\"]*)\"", last(send("branches")))]

        @testset "the script builds each example" begin
            # Four examples have a function `main()`, and none of them changes the branch `main`. A build needs no library of a window.
            foreach(build_example, ("hello", "zero", "hello-window", "mandelbrot"))
            # The script prints each command that it runs.
            commands = [match(r"giulia (\S+)", line)[1] for line in eachline(IOBuffer(build_example("hanoi", "solve_hanoi(Vector{String})"))) if startswith(line, "\$ ")]
            @test commands == ["branch", "set", "build", "delete-branch"]
            build_example("cart", "print_sample_total()")
            @test send("show", "main") == (0, "# program 1\n\n")
            # A program with an error gives no file, and leaves no branch.
            write(joinpath(folder, "wrong.gl"), "function main()\n    println(missing_name)\nend\n")
            branches = send("branches")
            wrong = `sh $(joinpath(example, "build.sh")) $store $(joinpath(folder, "wrong.gl")) $(joinpath(folder, "wrong"))`
            @test !success(pipeline(wrong; stdout = devnull, stderr = devnull))
            @test !ispath(joinpath(folder, "wrong"))
            @test send("branches") == branches
        end

        @testset "a build after an edit compiles only what changed, and nothing for a comment or for an older text" begin
            output = run_script("edit-mandelbrot.sh", joinpath(folder, "edited"))
            counts = [parse(Int, line[1]) for line in eachmatch(r"compiled +(\d+) of \d+ functions", output)]
            @test length(counts) == 5 && counts[1] > 10 && counts[2] == 0 && counts[3] in 1:5 && counts[4] == 0 && counts[5] == 1
        end

        @testset "an edit runs only the tests that it reaches" begin
            output = run_script("test-shop.sh")
            @test [match(r"ran (\d) of 8 tests in +\d+ ms: (\d) passed, (\d) failed", line).captures for line in read_table(output)] ==
                  [["8", "8", "0"], ["0", "8", "0"], ["4", "7", "1"], ["0", "8", "0"]]
            @test contains(output, "\"call\": \"get_shipping(5000)\", \"place\": \"result\", \"before\": \"0\", \"now\": \"500\"")
        end

        @testset "a call keeps its function when another branch gives the function a new name" begin
            output = run_script("merge-branches.sh")
            rows = read_table(output)
            @test length(rows) == 4 && all(endswith("compiled  0 functions, ran 0 tests, $count passed")(row) for (row, count) in zip(rows[3:4], (8, 9)))
            @test contains(output, "    return get_shipping(get_total(items)) == 0\n")
            @test contains(output, "    return get_shipping_cost(get_total(items)) == 0\n")
        end

        @testset "a process keeps its values when its program changes" begin
            output = run_script("update-instance.sh")
            @test contains(output, "2 x cup: 6.00\nto pay: 27.00\n") && contains(output, "2 x cup: 6.00\nplease pay: 27.00\n")
            @test contains(output, "length(cart)'\n4\n") && contains(output, "length(cart)'\n3\n")
            @test parse(Float64, match(r"The copy has (\S+) MB of its own", output)[1]) < 40
        end

        # The server makes the branch `tools` for its own use.
        @test issubset(list_branches(), ["main", "server", "tools"])
        @test isempty(readdir(files))
        # A script without a store ends with an error, and says how to start one.
        errors = IOBuffer()
        @test !success(pipeline(`sh $(joinpath(example, "test-shop.sh")) $files`; stderr = errors))
        @test startswith(String(take!(errors)), "there is no store in $files. To start one: sh ")

        # The README has the command that gives the branch `main` the functions of the compiler.
        command = only(filter(startswith("~/store/giulia merge giulia-compiler "), readlines(joinpath(example, "README.md"))))
        @test first(send(split(command)[2:end]...)) == 0
        build_example("change-itself")
    end
    # The executables need no server. This one needs the store that built it.
    @testset "a program changes itself, goes back, and starts with its new version the next time" begin
        run_once() = read(`$(joinpath(folder, "change-itself"))`, String)
        find_numbers(pattern, output) = [parse(Int, found[1]) for found in eachmatch(pattern, output)]
        outputs = [run_once(), run_once()]
        @test find_numbers.(r"^  The number is (\d+)\.$"m, outputs) == [[0, 1, 0, 1], [1, 2, 1, 2]]
        (old, new), (next_old, next_new) = versions = [find_numbers(r" version (\d+)", output) for output in outputs]
        @test versions == [[old, new, old, new, new], [next_old, next_new, next_old, next_new, next_new]]
        @test old < new == next_old < next_new
    end
    @test read(`$(joinpath(folder, "hello"))`, String) == "Hello, world!\n"
    @test read(`$(joinpath(folder, "zero"))`, String) == ""
    @test read(`$(joinpath(folder, "cart"))`, String) == "The cart costs 16.\n"
    @test read(`$(joinpath(folder, "hanoi")) 3`, String) == """
        Move disk 1 from A to C
        Move disk 2 from A to B
        Move disk 1 from C to B
        Move disk 3 from A to C
        Move disk 1 from B to A
        Move disk 2 from B to C
        Move disk 1 from A to C
        """
end
