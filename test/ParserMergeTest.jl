# What a merge of the parser from the branch `giulia-parser` leaves in a store: the same things in each store, and an executable of the same size when the program does not call the parser.

load_helpers("ParserMerge")

@testset "two stores get the same things" begin
    things = map((1, 2)) do seed
        with_program("const LIMIT = $seed"; seed) do send, folder, _
            @test first(send(MERGE_OF_PARSER...)) == 0
            return read_parser_things(send, folder)
        end
    end
    @test length(things[1]) > 1000 && things[1] == things[2]
end

@testset "an executable that does not call the parser does not get larger" begin
    with_program(replace(PRINT_CODE, r"parse_code\((.*?\])\)" => s"\1")) do send, folder, _
        paths = joinpath.(folder, ("first", "second"))
        @test first(send("build", "main", "print_code(Vector{String})", paths[1])) == 0
        @test first(send(MERGE_OF_PARSER...)) == 0
        @test first(send("build", "main", "print_code(Vector{String})", paths[2])) == 0
        @test filesize(paths[1]) == filesize(paths[2])
    end
end
