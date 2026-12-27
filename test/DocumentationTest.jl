# Checks the documents: the header of each one, each link to a file or a heading of the project, the map, and
# the help of the command line. It runs alone too: julia test/DocumentationTest.jl

using Test

const PROJECT_FOLDER = dirname(@__DIR__)
const DOCUMENT_FOLDER = joinpath(PROJECT_FOLDER, "documentation")
const DOCUMENT_HEADER = r"^> \*\*Kind:\*\* (why|what|decision|rule|design|reference|procedure|study) · \*\*For:\*\* [a-z, ]+ · \*\*Status:\*\* (current|superseded by .+) · \*\*Stands on:\*\* .+$"

find_documents(folder::String) =
    sort!([joinpath(root, file) for (root, _, files) in walkdir(folder) for file in files if endswith(file, ".md")])

# The form that GitHub gives to a heading in a link.
make_heading_link(heading::AbstractString) =
    replace(filter(character -> isletter(character) || isdigit(character) || character in (' ', '-', '_'), lowercase(heading)), ' ' => '-')

remove_code_blocks(text::String) = replace(text, r"^```.*?^```"ms => "")

function find_broken_links(path::String)
    broken = String[]
    for match in eachmatch(r"\]\(([^)\s]+)\)", remove_code_blocks(read(path, String)))
        startswith(match[1], r"https?:") && continue
        file, heading = [split(match[1], '#'; limit = 2); ""][1:2]
        target = isempty(file) ? path : normpath(joinpath(dirname(path), file))
        is_heading_found = isempty(heading) || isfile(target) && any(
            line -> startswith(line, '#') && make_heading_link(strip(lstrip(line, '#'))) == heading, eachline(target))
        ispath(target) && is_heading_found || push!(broken, match[1])
    end
    return broken
end

@testset "documentation" begin
    documents = find_documents(DOCUMENT_FOLDER)
    map_text = read(joinpath(DOCUMENT_FOLDER, "README.md"), String)
    @testset "$(relpath(document, PROJECT_FOLDER))" for document in documents
        lines = readlines(document)
        @test startswith(lines[1], "# ")
        @test occursin(DOCUMENT_HEADER, lines[3])
        @test basename(document) == "README.md" || occursin("]($(relpath(document, DOCUMENT_FOLDER)))", map_text)
    end
    others = [joinpath(PROJECT_FOLDER, "README.md"); joinpath(PROJECT_FOLDER, "CLAUDE.md"); find_documents(joinpath(PROJECT_FOLDER, "plan"))]
    @testset "links of $(relpath(path, PROJECT_FOLDER))" for path in [documents; others]
        @test find_broken_links(path) == []
    end
end

@testset "the help of the command line" begin
    pages = Dict(Pair(split(page, '\n'; limit = 2)...) for page in split(chopprefix(read(joinpath(PROJECT_FOLDER, "runtime", "Help.txt"), String), "== "), "\n== "))
    commands = setdiff(keys(pages), ["giulia"])
    @testset "$name" for (name, page) in pages
        @test startswith(page, name == "giulia" ? "usage: giulia start <store>\n" : "usage: giulia $name")
        @test all(line -> length(line) <= 80 && line == rstrip(line), split(page, '\n'))
    end
    # The page of `giulia` and the command reference have each command.
    @test Set(found[1] for found in eachmatch(r"^  ([a-z-]+)  "m, pages["giulia"])) == commands
    reference = read(joinpath(DOCUMENT_FOLDER, "guide", "command-reference.md"), String)
    @test Set(found[1] for found in eachmatch(r"^\| `giulia ([a-z-]+)"m, reference)) == commands
end
