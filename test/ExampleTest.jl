# The scripts of the examples that show a feature: the numbers and the texts that they print, and that they leave nothing in the store. `CloneTest` runs the scripts
# that start a store and build a program.

load_helpers("NewServerUse")

mktempdir() do folder
    store = mkdir(joinpath(folder, "store"))
    files = mkdir(joinpath(folder, "files"))
    with_new_server(store) do send
        isfile(joinpath(store, "giulia")) || cp(Giulia.build_runtime(joinpath(dirname(@__DIR__), "build", "giulia")), joinpath(store, "giulia"))
        run_script(name) = read(addenv(`sh $(joinpath(dirname(@__DIR__), "example", name)) $store`, "TMPDIR" => files), String)
        # The table is the last part of the output.
        read_table(output) = split(last(split(output, "\n\n")), "\n"; keepempty = false)[2:end]
        list_branches() = [found[1] for found in eachmatch(r"\"branch\": \"([^\"]*)\"", last(send("branches")))]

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
        @test !success(pipeline(`sh $(joinpath(dirname(@__DIR__), "example", "test-shop.sh")) $files`; stderr = errors))
        @test startswith(String(take!(errors)), "there is no store in $files. To start one: sh ")
    end
end
