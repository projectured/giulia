# The text functions of the library with a part of a text, a `SubString{String}`: `startswith`, `lowercase`, `split`, `first`, `part[2:end]`, `joinpath`, `isfile` and the others. Each function gets random
# calls with parts of random texts, with known and with open types, and stock Julia runs the same program with its own functions.

load_helpers("SmallFunctionUse")

const PART_LIBRARY = join(map(read_library_group, ["path.gl", "file.gl"]), "\n")

const PART_FUNCTION_PROGRAM = """
    function is_mark(character::Char)::Bool
        return character == ',' || character == ' ' || character == 'é'
    end
    # A part of a text shows also its place, because the parts of Julia have the same places.
    function describe_result(value)::String
        if value isa SubString{String}
            return describe_part(value)
        elseif value isa Vector{SubString{String}}
            texts = String[]
            for part in value
                push!(texts, describe_part(part))
            end
            return string(length(value), join_texts(texts, ";"))
        elseif value isa Tuple{String,String}
            return string("two texts ", value)
        end
        return string(typeof(value), " ", value)
    end
    function try_result(call::F)::String where {F}
        return try_call(() -> describe_result(call()))
    end
    # The part of a text between two bytes. A byte in the middle of a character stands for this character.
    function cut_part(text::String, first::Int, last::Int)::SubString{String}
        count = ncodeunits(text)
        if count == 0
            return SubString(text, 1, 0)
        end
        return SubString(text, thisind(text, clamp(first, 1, count)), thisind(text, clamp(last, 1, count)))
    end

    function use_parts(values::Vector{SubString{String}})::Vector{String}
        whole = String(values[1])
        a = read_number(values[3])
        b = read_number(values[4])
        part = cut_part(whole, a, ncodeunits(whole) - b)
        wanted = values[2]
        other = String(wanted)
        character = find_first_character(other)
        same = String(part)
        opened = open_value(part)
        texts = String[]
        for call in [() -> startswith(part, wanted), () -> startswith(part, other), () -> startswith(whole, wanted), () -> startswith(part, first(part, a)), () -> startswith(part, same), () -> startswith(opened, open_value(first(part, 1))),
                     () -> startswith(part, character), () -> startswith(opened, open_value(character)), () -> startswith(whole, part), () -> endswith(part, wanted), () -> endswith(part, other), () -> endswith(whole, wanted),
                     () -> endswith(part, last(part, a)), () -> endswith(opened, open_value(other)), () -> endswith(part, character), () -> endswith(whole, part), () -> endswith(part, same),
                     () -> occursin(wanted, part), () -> occursin(other, part), () -> occursin(part, whole), () -> occursin(wanted, whole), () -> occursin(character, part), () -> occursin(open_value(wanted), opened),
                     () -> first(part), () -> last(part), () -> first(part, a), () -> first(part, b), () -> last(part, a), () -> last(part, b), () -> first(whole, a), () -> last(whole, b), () -> first(opened, 2), () -> last(opened, 2),
                     () -> collect(part), () -> firstindex(part), () -> lastindex(part), () -> lastindex(opened), () -> nextind(part, a), () -> nextind(part, a, b), () -> nextind(opened, b), () -> prevind(part, a), () -> prevind(part, b),
                     () -> prevind(opened, lastindex(part) + 1), () -> thisind(part, a), () -> thisind(part, b), () -> part[a], () -> part[b], () -> part[1], () -> part[end], () -> opened[1], () -> codeunit(part, a), () -> codeunit(part, b),
                     () -> codeunit(opened, 1), () -> part[a:b], () -> part[b:a], () -> part[2:end], () -> part[1:end], () -> opened[1:0], () -> whole[a:end], () -> part[end:-1:1], () -> SubString(part, a), () -> SubString(part, a, b),
                     () -> SubString(part, b, a), () -> SubString(opened, 1), () -> SubString(whole, a, b),
                     () -> split(part, character), () -> split(part, ' '), () -> split(part, ','; keepempty = false), () -> split(part, ' '; limit = 2), () -> split(opened, open_value(' ')),
                     () -> repeat(part, a), () -> repeat(opened, 2), () -> join([part, wanted], ","), () -> join([part, wanted, part], wanted), () -> join([part, wanted], ','), () -> join([part, wanted, wanted], ", ", part),
                     () -> join(split(part, ' '), "+"), () -> join([same, other], part), () -> isless(part, wanted), () -> isless(part, other), () -> isless(other, part), () -> part < wanted, () -> isless(opened, open_value(other)),
                     () -> part == wanted, () -> part == same, () -> other == part, () -> isequal(part, wanted), () -> any(is_mark, part), () -> all(is_mark, part), () -> any(is_mark, whole), () -> all(!is_mark, opened),
                     () -> isempty(part), () -> isempty(opened), () -> isascii(part), () -> uppercasefirst(part), () -> Symbol(part) == Symbol(same), () -> sprint(io -> write(io, part)), () -> sprint(io -> print(io, write(io, part))),
                     () -> isabspath(part), () -> isdirpath(part), () -> splitdir(part), () -> dirname(part), () -> basename(part), () -> splitext(part), () -> splitpath(part), () -> normpath(part), () -> joinpath(part, wanted),
                     () -> joinpath(part, other), () -> relpath(part, other), () -> relpath(part, wanted), () -> joinpath(other, part), () -> joinpath(part, "a", wanted), () -> joinpath("a", part, "b", wanted), () -> joinpath([part, wanted]), () -> basename(opened), () -> joinpath(opened, open_value(wanted))]
            push!(texts, try_result(call))
        end
        return texts
    end
    function run_parts(text::String)
        return join_calls(use_parts, text)
    end

    # The functions that change the characters or count their columns. The library changes no byte that is no character.
    function change_parts(values::Vector{SubString{String}})::Vector{String}
        whole = String(values[1])
        width = read_number(values[2])
        part = cut_part(whole, read_number(values[3]), ncodeunits(whole))
        opened = open_value(part)
        texts = String[]
        for call in [() -> lowercase(part), () -> uppercase(part), () -> lowercase(opened), () -> uppercase(opened), () -> lowercase(whole), () -> textwidth(part), () -> textwidth(opened), () -> lpad(part, width), () -> rpad(part, width),
                     () -> lpad(part, width, '.'), () -> rpad(part, width, '-'), () -> lpad(part, width, "ab"), () -> rpad(part, width, part), () -> lpad(whole, width, part), () -> rpad(whole, width, "é"), () -> lpad(opened, open_value(width))]
            push!(texts, try_result(call))
        end
        return texts
    end
    function run_changes(text::String)
        return join_calls(change_parts, text)
    end

    # A path that is a part of a longer text.
    function run_files(text::String)
        folder = SubString(text, 2, 5)
        file = SubString(text, 2, 12)
        absent = SubString(text, 2, 9)
        lines = readlines(file)
        return string(isdir(folder), isfile(folder), isdir(file), isfile(file), ispath(file), ispath(absent), islink(folder), isfile(open_value(file)), filesize(file) == filesize(String(file)), mtime(file) == mtime(String(file)), stat(file).size == filesize(file),
                      lstat(folder).inode == lstat(String(folder)).inode, abspath(file), abspath(folder, SubString("hosts.d", 1, 5)), realpath(folder), read(file, String) == read(String(file), String), read(file) == read(String(file)), length(lines) == length(readlines(String(file))),
                      length(eachline(file) |> collect) == length(lines), readdir(folder) == readdir(String(folder)), try_call(() -> readlines(absent)))
    end
    """

const PATH_PIECES = [SMALL_PIECES; "/"; "/"; "//"; "."; ".."; "../"; "a.b"; "b.c/"]
function draw_part_call(random)
    text = join(rand(random, rand(random) < 0.5 ? SMALL_PIECES : PATH_PIECES, rand(random, 0:9)))
    return (text, draw_wanted(random, text), rand(random, -1:7), rand(random, -1:5))
end

const LETTER_PIECES = ["a", "B", "ab", "é", "É", "ß", "ǆ", "Σ", "日", " ", "€", "😀", "\u301"]
draw_letter_call(random) = (join(rand(random, LETTER_PIECES, rand(random, 0:8))), rand(random, -1:14), rand(random, 1:6))

@testset "the text functions with a part of a text give the results of stock Julia" begin
    random = MersenneTwister(1)
    calls = ["run_parts" => text for text in make_call_texts(draw_part_call, random)]
    append!(calls, ["run_changes" => text for text in make_call_texts(draw_letter_call, random)])
    push!(calls, "run_files" => "x/etc/passwdx")
    for is_direct in (false, true)
        @test compare_small_program(PART_FUNCTION_PROGRAM, calls; is_direct, more_library = PART_LIBRARY) == Dict()
    end
end
