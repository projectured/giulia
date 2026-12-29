# A test file with known answers, for the tool that measures the tests of Julia. The comment behind each check says what the tool must find for it: a result of
# Giulia, or the class of a check that is not in the number. Stock Julia passes each check that counts.

using Test

struct Point
    x::Int
    y::Int
end

function add_points(first::Point, second::Point)
    return Point(first.x + second.x, first.y + second.y)
end

@test add_points(Point(1, 2), Point(3, 4)) === Point(4, 6)      # passes
@test_throws DivideError div(1, 0)                              # passes

# The language has no `let`. A call of C depends on the library of the system, so it is no part of the language.
@test (let count = 2; count + 1; end) == 3                      # refused
@test ccall(:abs, Cint, (Cint,), -1) == 1                       # implementation

# `NamedTuple` has the type `UnionAll` in Julia, and the type `DataType` in Giulia. When a new version of Giulia has the answer of Julia, this check needs another difference.
@test !(NamedTuple isa DataType)                                # differs

@testset "the checks of a set share its variables" begin
    items = [3, 1]
    push!(items, 2)
    @test length(items) == 3                                    # passes
    @test pop!(items) == 2                                      # passes
    @test length(items) == 2                                    # passes
    @test Meta.parse("1 + 1") == :(1 + 1)                       # asks the compiler
    for item in items
        @test item > 0                                          # passes
    end
end

# Without the calls of `srand`, this check passes only for some random numbers. So its program must have them.
@testset "a check keeps the choice of its random numbers" begin
    Libc.srand(1)
    is_small = Libc.rand() < 0.5
    Libc.srand(1)
    @test (Libc.rand() < 0.5) == is_small                       # refused
end

@test_parseerror "1 +* 2"                                       # refused by Julia
@test_broken 1 == 2                                             # broken in Julia

function check_nothing()
    @test 1 == 2                                                # can not be cut
end
