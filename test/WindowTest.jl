# A program that opens a window of SDL2, draws into it and reads its pixels. The window needs no screen.

using Libdl: Libdl

load_helpers("NewServerUse", "ExecutableComparison", "LanguageText", "StockJulia")

const WINDOW_PROGRAM = read(joinpath(@__DIR__, "WindowProgram.gl"), String)

"The red, green and blue part of a pixel of the program. The first pixel has the place (0, 0)."
function get_color(picture, x, y)
    start = 4 * (320 * y + x)
    return Int.((picture[start + 3], picture[start + 2], picture[start + 1]))
end

@testset "a window of SDL2 has the pixels and the events of stock Julia, in a test and in an executable" begin
    if Libdl.dlopen("libSDL2-2.0.so.0"; throw_error = false) === nothing
        @test_skip "libSDL2-2.0.so.0 is not on this machine"
    else
        julia_module = add_language_functions!(Module(:Program))
        Core.eval(julia_module, Meta.parseall(WINDOW_PROGRAM))
        call_julia(name, arguments...) = Base.invokelatest(Base.invokelatest(getglobal, julia_module, name), arguments...)
        picture = call_julia(:make_picture)
        @test length(picture) == 4 * 320 * 240
        # The background, the last small rectangle, the orange rectangle with its corners, the triangle, and the pixels beside them.
        @test get_color(picture, 0, 0) == get_color(picture, 319, 239) == (20, 30, 40)
        @test get_color(picture, 10 + rem(200 * 37, 280), 10 + rem(200 * 53, 100)) == (55, 60, 200)
        @test get_color(picture, 40, 150) == get_color(picture, 139, 209) == (255, 140, 0)
        @test get_color(picture, 39, 150) == get_color(picture, 140, 209) == (20, 30, 40)
        @test get_color(picture, 250, 180) == (0, 255, 0)
        @test call_julia(:end_window, 256, 0) == call_julia(:end_window, 768, 27) == 1

        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main", "window.gl"; input = """
                    $(read_library_group("reference.gl"))
                    $WINDOW_PROGRAM
                    function test_picture()
                        declares(outside_effect)
                        return hash_bytes(make_picture()) == $(call_julia(:hash_bytes, picture))
                    end

                    function test_event()
                        declares(outside_effect)
                        return end_window(EVENT_QUIT, 0) == 1 && end_window(EVENT_KEY_DOWN, KEY_ESCAPE) == 1
                    end
                    """)
                @test code == 0 && contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 2, \"outside_count\": 2, \"problems\": []")
                path = joinpath(folder, "write-picture")
                @test first(send("build", "main", "write_picture()", path)) == 0
                @test read(`$path`) == picture
            end
        end
    end
end
