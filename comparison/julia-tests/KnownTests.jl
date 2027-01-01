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

# No number of Giulia has more than 64 bits, by a decision, so a call of `BigInt` stops. A call of C depends on the library of the system, so it is no part of the language.
@test big(2) + 1 == 3                                           # refused
@test BigInt(2) + 1 == 3                                        # refused
@test !(2 isa BigInt)                                           # passes
@test ccall(:abs, Cint, (Cint,), -1) == 1                       # implementation

struct Level <: Signed
    size::Int
end

# Julia prints each own number as an integer, and stops for this one. Giulia prints it as a struct (language.md, "The print of a value"). When a new version of Giulia has the answer of
# Julia, this check needs another difference.
@test_throws ErrorException show(IOBuffer(), Level(1))          # differs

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
