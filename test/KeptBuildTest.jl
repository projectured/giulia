# The parts of the last build that the next one takes: the list of the functions, their names and the texts of their conditions. The random comparisons `builds` and `build-texts` of
# `ExecutableComparison.jl` compare the files of such builds with those of complete builds.

load_helpers("NewServerUse")

@testset "the kept parts of a build" begin
    @testset "a build takes the names and the texts of the last build" begin
        program = """
            struct Mark
                number::Int
            end
            function make_mark(number::Int)
                requires(number < 1000)
                return Mark(number)
            end
            function get_half(number::Int)
                requires(number < 2000)
                return div(number, 2)
            end
            function count_marks(arguments::Vector{String})::Int
                return get_half(make_mark(length(arguments)).number) + length(SIZES)
            end
            const SIZES = [1, 2, 3]
            """
        mktempdir() do folder
            with_new_server(folder) do send
                path = joinpath(folder, "marks")
                build(branch = "main") = first(send("build", branch, "count_marks(Vector{String})", path)) == 0
                count_builds() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM kept_builds")))
                # The next build shows which texts it takes: the kept ones have other numbers of the same length.
                mark_texts() = run_store_query(folder, "UPDATE kept_builds SET texts = CAST(replace(replace(replace(CAST(texts AS TEXT), '< 1000', '< 1111'), '< 2000', '< 2222'), '`SIZES`', '`Sizes`') AS BLOB)")
                find_limits() = [limit for limit in ("1000", "1111", "2000", "2222") if findfirst(codeunits("number < $limit"), read(path)) !== nothing]
                has_constant_text() = findfirst(codeunits("the constant `SIZES`"), read(path)) !== nothing
                set(text) = @test first(send("set", "main"; input = text)) == 0
                set(program)
                @test build() && find_limits() == ["1000", "2000"] && has_constant_text() && count_builds() == 1
                mark_texts()
                set("function get_half(number::Int)\n    requires(number < 2000)\n    return div(number, 2) + 1\nend")
                @test build() && find_limits() == ["1111", "2000"] && !has_constant_text() && count_builds() == 1
                # A build after a new definition in a new group, and one of another branch, take the texts too.
                mark_texts()
                set("# group other.gl\nfunction get_third(number::Int)\n    return div(number, 3)\nend")
                @test build() && find_limits() == ["1111", "2222"]
                @test first(send("branch", "other", "main")) == 0 && build("other") && find_limits() == ["1111", "2222"] && count_builds() == 2
                # A new name, another content of a struct or of a constant, and `collect` make all texts again.
                @test first(send("rename", "main", "get_half", "compute_half")) == 0 && build() && find_limits() == ["1000", "2000"]
                mark_texts()
                set("struct Mark\n    number::Int\n    other::Int\nend\nfunction Mark(number::Int)\n    return Mark(number, 1)\nend")
                @test build() && find_limits() == ["1000", "2000"]
                mark_texts()
                @test build() && find_limits() == ["1111", "2222"]
                set("const SIZES = [1, 2]")
                @test build() && find_limits() == ["1000", "2000"] && has_constant_text()
                @test first(send("collect")) == 0 && count_builds() == 0 && build() && find_limits() == ["1000", "2000"]
                # Another definition gets the name of `compute_half`, so its texts have a number, and they lose it when the other one goes away. The last method is not the function.
                has_name(name) = findfirst(codeunits("of `$name(Int)`"), read(path)) !== nothing
                @test has_name("compute_half")
                code, answer = send("rename", "main", "get_third", "compute_half")
                @test code == 0 && build() && !has_name("compute_half")
                other = match(r"\"slot\": \"(compute_half[₀-₉]+)", answer)[1]
                @test first(send("delete", "main", "$other(Int)")) == 0 && build() && !has_name("compute_half")
                @test first(send("delete", "main", other)) == 0 && build() && has_name("compute_half")
                # A merge brings a second definition of a name too.
                quarter(limit) = "function get_quarter(number::Int)\n    requires(number < $limit)\n    return div(number, 4)\nend\n"
                @test first(send("set", "other"; input = quarter(4000))) == 0
                set(quarter(3000) * "function count_marks(arguments::Vector{String})::Int\n    return get_quarter(length(arguments))\nend\n")
                @test build() && has_name("get_quarter")
                @test first(send("merge", "other", "main")) == 0 && build() && !has_name("get_quarter")
            end
        end
    end

    @testset "a build keeps the list of the functions when an edit changes only bodies or adds functions" begin
        # The compiler copies a short function into its callers, so each function has a loop.
        write_function(head, value) = """
            function $head
                total = 0
                count = 0
                while count < 9
                    total = total + rem(count * 3, 7) + rem(count * 5, 11) + rem(count * 7, 13)
                    count = count + 1
                end
                return total + $value
            end
            """
        write_start(value) = write_function("start_areas(arguments::Vector{String})::Int", value)
        areas = write_function("area(shape::Circle)::Int", "shape.size") * write_function("area(shape::Square)::Int", "shape.side")
        program = """
            abstract type Shape end
            struct Circle <: Shape
                size::Int
            end
            struct Square <: Shape
                side::Int
            end
            function make_shape(size::Int)::Shape
                return Circle(size)
            end
            """ * areas * write_function("get_double(number::Int)", "number") * write_function("get_later(number::Int)", "get_double(number)") * write_function("get_other(number::Int)", "number")
        circle_mark(value) = write_function("get_mark(shape::Circle)", value)
        square_mark = replace(write_function("get_mark(shape::Square)", "shape.side"), "return total + shape.side" => "return \"square\"")
        count_marks = """
            function count_marks(size::Int)::Int
                count = 0
                while count < size
                    if get_mark(make_shape(count)) === nothing
                        return 1
                    end
                    count = count + 1
                end
                return count
            end
            """
        # `get_part` gives the value of a field and does not make one. Its call selects the method when the program runs.
        write_sign(field) = """
            function get_part(sign::Sign)
                count = 0
                while count < 9
                    count = count + 1
                    if count > 7
                        return sign.$field
                    end
                end
                return sign.$field
            end
            function get_part(number::Int)
                return number
            end
            function check_sign(sign::Sign)::Int
                parts = Any[sign]
                count = 0
                while count < 9
                    if get_part(parts[1]) === nothing
                        return 1
                    end
                    count = count + 1
                end
                return count
            end
            """
        write_stop(name, check) = """
            struct $name <: Exception
                size::Int
            end
            function $check(size::Int)
                count = 0
                while count < size
                    count = count + 1
                    if count > 5
                        throw($name(count))
                    end
                end
                return count
            end
            """
        write_stop_text(value) = "function Base.showerror(io::IO, exception::Stop)\n    print(io, \"stopped at \", $value)\nend\n"
        size = "length(arguments)"
        all_calls = "area(make_shape($size)) + get_double($size) + get_later($size)"
        last_calls = "$all_calls + count_marks($size) + check_sign(Sign($size, $size)) + check_count($size) + check_size($size)"
        # An edit, whether the build after it keeps the list, and how many functions more the file has.
        edits = [
            "another number in a body" => (write_start("$all_calls + 7"), true, 0),
            "a call less of a function that another one brought" => (write_function("get_later(number::Int)", "number"), true, 0),
            "a new function that calls another one" => (write_function("get_third(number::Int)", "get_last(number)") * write_function("get_last(number::Int)", "get_other(number)") *
                                                        write_start("$all_calls + get_third($size)"), true, 3),
            "one more call of a function of the list" => (write_start("$all_calls + get_third($size) + get_other($size)"), true, 0),
            "no call of a function that this code brought" => (write_start("$all_calls + get_other($size)"), false, -2),
            "a value of another type" => ("function make_shape(size::Int)::Shape\n    if size > 3\n        return Circle(size)\n    end\n    return Square(size)\nend\n", false, nothing),
            "a new open call" => (replace(areas, "area(" => "count_sides(") * write_start("$all_calls + get_other($size) + count_sides(make_shape($size))"), false, nothing),
            # The compiler copies `get_size` into the code of each open call that can select it. The program makes no `Line`, so the file has no `count_line`.
            "small methods behind an open call" => ("struct Line <: Shape\n    count::Int\nend\n" * write_function("count_line(number::Int)", "number") * write_function("count_side(number::Int)", "number") *
                                                    "function get_size(shape::Line)\n    return shape.count\nend\nfunction get_size(shape::Circle)\n    return shape.size\nend\n" *
                                                    "function get_size(shape::Square)\n    return shape.side\nend\n" * write_function("get_sizes(size::Int)::Int", "get_size(make_shape(size))") *
                                                    write_start("$all_calls + get_sizes($size)"), false, nothing),
            "another body of a small method" => ("function get_size(shape::Circle)\n    return shape.size + 1\nend\n", true, 0),
            "a call in a small method" => ("function get_size(shape::Circle)\n    return count_side(shape.size)\nend\n", true, 1),
            "a call in a small method for a type that the program does not make" => ("function get_size(shape::Line)\n    return count_line(shape.count)\nend\n", false, 0),
            "a new method of an old function" => (write_function("get_other(text::String)", "1"), false, 0),
            "a new struct" => ("struct Point <: Shape\n    count::Int\nend\n", false, 0),
            "another field" => ("struct Point <: Shape\n    count::Int\n    other::Int\nend\n", false, 0),
            "an open call whose methods give values of two types" => (circle_mark("shape.size") * square_mark * count_marks *
                                                                       write_start("$all_calls + count_marks($size)"), false, nothing),
            # Only the code of the open call names the type `Float64`: it makes the open value from the result of the method.
            "another type of a result behind an open call" => (circle_mark("shape.size + 0.5"), false, nothing),
            "a body after it" => (circle_mark("shape.size + 1.5"), true, 0),
            "a struct with fields of open types" => ("struct Sign\n    held::Any\n    kind::Union{Int,String}\nend\n" * write_sign("held") *
                                                     write_start("$all_calls + count_marks($size) + check_sign(Sign($size, $size))"), false, nothing),
            "another open type of a result" => (write_sign("kind"), false, 0),
            "two values that end the run, and no valid text for one of them" => (write_stop("Stop", "check_size") * write_stop("Halt", "check_count") * write_stop_text("get_missing(exception.size)") *
                                                                                write_start("$all_calls + count_marks($size) + check_sign(Sign($size, $size)) + check_size($size) + check_count($size)"), false, nothing),
            # The list has no function of the text before this edit.
            "a valid text for the value" => (write_stop_text("exception.size"), false, nothing),
            "a body after the valid text" => (write_stop_text("exception.size + 1"), true, 0),
            # A new search finds the two values in the other order.
            "the calls that can end the run in the other order" => (write_start(last_calls), true, 0),
            # A code that has a type as a value names the constructors of the type. They come into the file only with a call of a value that can be a type.
            "types as values" => (write_function("count_types(size::Int)::Int", "length(Any[Circle, Square]) + size") * write_start("$last_calls + count_types($size)"), false, nothing),
            "a body after the types" => (write_function("count_types(size::Int)::Int", "length(Any[Circle, Square]) + size + 1"), true, 0),
            "one more type as a value" => (write_function("count_types(size::Int)::Int", "length(Any[Circle, Square, Point]) + size"), false, nothing),
            "a call of a value that can be a type" => (write_function("count_types(size::Int)::Int", "length(Any[Circle, Square][size + 1](size))") *
                                                       "function Base.length(shape::Shape)\n    return 1\nend\n", false, nothing),
            "a body after the call of a type" => (write_function("count_types(size::Int)::Int", "length(Any[Circle, Square][size + 1](size)) + 1"), true, 0),
            "a constructor of a type that the run calls" => (replace(write_function("Circle(size::Float64)", "0"), "return total + 0" => "return Circle(total)"), false, nothing),
            "a body of this constructor" => (replace(write_function("Circle(size::Float64)", "0"), "return total + 0" => "return Circle(total + 1)"), true, 0)]
        mktempdir() do folder
            with_new_server(folder) do send
                path = joinpath(folder, "areas")
                build() = ((code, answer) = send("build", "main", "start_areas(Vector{String})", path); @test code == 0; (; bytes = read(path), count = parse(Int, match(r"\"functions\": (\d+)", answer)[1])))
                # The first number of the list says how many slots the table has. The kept build has another number here, so the next file shows whether the list comes from it.
                get_count_place(bytes) = only(reinterpret(Int, bytes[end-15:end-8])) + 1
                read_table_count(bytes) = only(reinterpret(Int, bytes[get_count_place(bytes):get_count_place(bytes)+7]))
                remove_table_count(bytes) = (place = get_count_place(bytes); [bytes[1:place-1]; bytes[place+8:end]])
                # It is the first number of the lists, with 4 bytes: 1000001.
                mark_build() = run_store_query(folder, "UPDATE kept_builds SET lists = CAST(X'41420F00' || substr(lists, 5) AS BLOB)")
                function check_edit(is_kept)
                    kept = build()
                    @test (read_table_count(kept.bytes) > 1000000) == is_kept
                    run_store_query(folder, "DELETE FROM kept_builds")
                    new = build()
                    @test read_table_count(new.bytes) < 1000000 && remove_table_count(kept.bytes) == remove_table_count(new.bytes) && kept.count == new.count
                    mark_build()
                    return new.count
                end
                @test first(send("set", "main"; input = program * write_start(all_calls))) == 0
                count = check_edit(false)
                @testset "$name" for (name, (text, is_kept, added)) in edits
                    @test first(send("set", "main"; input = text)) == 0
                    new_count = check_edit(is_kept)
                    @test added === nothing || new_count == count + added
                    count = new_count
                end
                # Without an edit, on another branch, after a new name, after a delete, and for another server.
                check_edit(true)
                @test first(send("branch", "other", "main")) == 0
                @test read_table_count((send("build", "other", "start_areas(Vector{String})", path); read(path))) > 1000000
                run_store_query(folder, "DELETE FROM kept_builds WHERE branch != (SELECT number FROM branches WHERE name = 'main')")
                @test first(send("rename", "main", "get_later", "get_next")) == 0
                check_edit(false)
                @test first(send("delete", "main", "get_third")) == 0
                check_edit(false)
                run_store_query(folder, "UPDATE kept_builds SET server = server + 1")
                check_edit(false)
            end
        end
    end
end
