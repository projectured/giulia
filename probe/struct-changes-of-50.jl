# What must an agent write for 50 real changes of structs? Count 2 of step 1 of the plan plan/pending/a-live-program-takes-a-changed-struct.md.
#
# The 50 changes are the sample of `count-struct-changes.jl`: chosen by chance from the 1,119 changes of the projectured editor without its views. The assistant
# read each commit, and wrote below what an update of a live editor needs when a value of the struct is alive. The forms are those of section 3.3 of the plan.
#
# Each change has a class:
#   nothing      the system copies what stayed, and each old value fits
#   expressions  the agent writes only expressions
#   code         the agent also writes ordinary code for `--then` or `--before`
#   two updates  one update can not do it
#
# Run: julia --startup-file=no probe/struct-changes-of-50.jl <folder of projectured-julia>
# It reads both versions of each struct from git, and checks that each new field and each field with another type has exactly one answer: an expression, or the
# reason why each old value fits. It does not run the expressions.
include("count-struct-changes.jl")

struct Answer
    number::Int; name::Symbol; commit::String; class::Symbol
    expressions::Vector{Pair{Symbol,String}}      # the field, and its expression
    fits::Vector{Symbol}                          # the fields with another type that takes each old value
    note::String
end
const MOVED = "The field moved from the text of the struct into the macro `@document`. The field of a macro is a thing of the macro program, so it is another thing."
moved(number, name) = Answer(number, name, "3af7c891f", :expressions, [:selection => "old.selection"], Symbol[], MOVED)
fits(number, name, commit, fields, note) = Answer(number, name, commit, :nothing, Pair{Symbol,String}[], fields, note)
expressions(number, name, commit, list, note = ""; fits = Symbol[]) = Answer(number, name, commit, :expressions, list, fits, note)
code(number, name, commit, list, note; fits = Symbol[]) = Answer(number, name, commit, :code, list, fits, note)

const ANSWERS = [
    expressions(1, :Modifiers, "809344ed2", [:meta => "false"], "The struct lies inside of each event."),
    code(2, :DbCatalogTable, "a893bc724", [:columns => "CellVector()"], "A table named its schema, and now a schema holds its tables. The code reads the catalog from the database again."),
    code(3, :ComposerEvaluateOperation, "bed7c5440", [:draft => "ConversationDraft(old.turn.parts, nothing)"], "The draft of the turn is a value that names the turn, and an expression can not search for it. The code puts the draft of the assistant there. A value lives only during one key."),
    expressions(4, :SqlInsertStatement, "0dcf156e2", [:table => "nothing", :columns => "CellVector()", :values => "CellVector()"]),
    expressions(5, :WidgetRadioGroup, "443ef0dca", [:enabled => "true"], "A view that the rule of the sample did not find."),
    expressions(6, :GraphicsPolyline, "2bcd2aae7", [:color => "StyleColor(old.r / 255, old.g / 255, old.b / 255, old.a / 255)"], "A view that the rule of the sample did not find."),
    moved(7, :ClipboardSlice), moved(8, :ComponentMasterDetail), moved(9, :GraphGraph), moved(10, :JuliaFunction), moved(11, :JuliaIdentifier), moved(12, :JuliaInsertion),
    moved(13, :ListNode), moved(14, :MathVariable), moved(15, :SqlFromClause), moved(16, :SqlTableName), moved(17, :YamlNumber),
    fits(18, :MouseMove, "ef2fd2847", [:modifiers], "`giulia rename` of the struct `Modifiers`"),
    expressions(19, :Keyboard, "18fa5b76d", [:layout => ":qwerty"], "A struct without fields has no value in memory. So each place that holds one gets a new value of its own, or all share one."),
    fits(20, :ReplaceFocusPartOperation, "5fb2b2168", [:part], "`giulia rename` of the struct `ReferencePath`. A value lives only during one key."),
    expressions(21, :LoaderContext, "f3517aa83", [:stubs => "IdDict{Any,Vector{Any}}()", :minting => "nothing", :sink => "nothing"], "The new code walks through a document that is not in `stubs`."),
    expressions(22, :EvaluatorForm, "75249669c", [:input => "Dict{String,Any}()", :form_collapsed => "false", :result_collapsed => "old.is_error"], "An empty input means that the form is an evaluation of its code."),
    code(23, :MessageLogLogger, "16d90c35a", [:store => "get_session_message_log_store()"], "The new store needs a feed in the editor, else no line reaches the log: `push!(editor.feeds, MessageLogFeed())`."),
    code(24, :VideoBackend, "10d9bb4cd", [:schedule_offset => "0.0", :await_started => "-1.0", :editor => "nothing"], "The editor holds the backend, and an expression can not read who holds a value: `editor.backend.editor = editor`."),
    fits(25, :GestureRecognizer, "fea89ffd4", Symbol[], "The times of the clicks were on the same clock."),
    expressions(26, :WindowQuit, "fea89ffd4", [:time => "0.0"], "A struct without fields, as 19."),
    expressions(27, :EditorParts, "03e83ba36", [:settings => "Dict{Symbol,Any}()"], "A value lives only while an editor is built."),
    expressions(28, :Settings, "d1350ddaf", [:is_read_from_targets => "false"]),
    expressions(29, :DataFrameViewRows, "dedcd7218", [:rows => "Dict{Int,Any}()"], "`rows` is a store of rows that the new code fills."; fits = [:view]),
    expressions(30, :ChartTheme, "60598777d", [:strip_contrast_text => "StyleColor(1.0, 1.0, 1.0, 1.0)", :axis_title_gap => "Spacing(2)", :legend_padding => "Spacing(6)", :legend_line_gap => "Spacing(4)",
        :highlight_inset => "Spacing(3)", :title_highlight_margin => "Spacing(2)", :radius => "Radius(3)", :swatch_radius => "Radius(2)", :placeholder_radius => "Radius(4)", :border_width => "LineWidth(1)",
        :selected_width => "LineWidth(2)", :histogram_outline_width => "LineWidth(2)", :grid_dash => "(2, 3)", :crosshair_dash => "(3, 3)", :dotted_line_dash => "(1, 3)", :dashed_line_dash => "(6, 4)",
        :veil_alpha => "0.25", :overflow_alpha => "0.5"], "Each expression is the default value of the field."),
    expressions(31, :FrameStatisticsTheme, "0992eefdb", [:gap => "Spacing(6)"], "the default value"),
    expressions(32, :Assistant, "f0bc0fc70", [:agent_options => "AgentOption[]"], "The menus of an external agent stay empty until its next session."),
    expressions(33, :SqlTheme, "8a3f14465", [:bool_text => "TextRole(:boolean_literal)", :number_text => "TextRole(:number_literal)", :string_text => "TextRole(:string_literal)"], "the default values"),
    fits(34, :GestureLogTheme, "17c6ce5c1", [:panel_background], "`ThemeColor` is a union with the old type."),
    fits(35, :MathFile, "ef78abb37", [:content], "`Document` is above the old type."),
    fits(36, :ConversationTheme, "ce4ae8347", [:user_role_text, :assistant_role_text, :other_role_text, :user_role_icon, :assistant_role_icon, :other_role_icon, :kind_text, :section_text, :error_text, :prompt_text,
        :error_prompt_text], "`ThemeText` is a union with the old type."),
    fits(37, :YamlTheme, "ce4ae8347", [:null_text, :bool_text, :number_text, :string_text, :key_text, :delimiter_text, :separator_text], "`ThemeText` is a union with the old type."),
    fits(38, :RstDefinitionList, "42c586863", [:items], "Each element fits. The list, its cells and its block get new values with another type parameter."),
    fits(39, :RstField, "42c586863", [:elements], "as 38"),
    fits(40, :RstLineBlock, "42c586863", [:lines], "as 38"),
    expressions(41, :EvaluatorToplevel, "d928c5623", [:evaluate_in_background => "false"], "the default value"),
    expressions(42, :TooltipTheme, "409debf6b", [:section_gap => "Spacing(10)", :success_mark => "TextRole(:success_text; family = \"Lucide\")", :info_mark => "TextRole(:info_text; family = \"Lucide\")",
        :accent_mark => "TextRole(:accent_text; family = \"Lucide\")", :quiet_mark => "TextRole(:text_muted; family = \"Lucide\")"], "the default values"),
    expressions(43, :Assistant, "2417fdd36", [:max_rounds => "DEFAULT_ASSISTANT_ROUNDS", :wake => "false"], "the default values of the constructor"),
    expressions(44, :ConversationTurn, "a18228c8d", [:backend => ":none", :model => "\"\""], "The value for a turn whose writer nobody knows. The backend of the assistant can be another one now."),
    expressions(45, :HelpEntry, "3a8cd9451", [:supertypes => "old.type isa DataType ? _format_help_supertypes(old.type) : \"\"", :fields => "old.type isa DataType ? _collect_help_fields(old.type) : Any[]"],
        "The field `type` has the type `Any`, so the expression needs the test. The type that it reads must be the new one, else the page shows the old fields of a struct that changed."),
    fits(46, :InspectorTheme, "fb79e616f", [:font], "The default values of both fonts also changed. A live theme keeps the old ones, and no list shows it."),
    expressions(47, :RstTheme, "0d60dc748", [:title_4_font => "old.title_font", :title_5_font => "FontRole(:heading_5)", :title_6_font => "FontRole(:heading_6)", :minor_title_color => "ColorRole(:text_muted)"],
        "`title_font` was the font of each level from 4."),
    fits(48, :InspectorTheme, "572c16e5f", Symbol[], ""),
    expressions(49, :ChartLineSeries, "e04d3480a", [:links => "nothing"], "the default value"),
    expressions(50, :EditorParts, "a4194d15b", [:editor_parts => "Any[]"], "A value lives only while an editor is built. The struct `Editor` of the same commit needs ordinary code that makes its parts."),
]

function find_version(commit, name, path)                      # the struct in the files of the commit that the change names
    text = try readchomp(pipeline(`git -C $FOLDER show $commit:$path`; stderr = devnull)) catch; return nothing end
    at = findfirst(s -> s.name === name, find_structs!(Struct[], Meta.parseall(text)))
    return at === nothing ? nothing : find_structs!(Struct[], Meta.parseall(text))[at]
end
reads_old(expression) = occursin(r"\bold\b", expression)

function check_answers()
    defaults = 0
    for a in ANSWERS
        paths = [split(line, '\t')[2] for line in eachline(`git -C $FOLDER diff-tree -r --no-commit-id --no-renames --name-status $(a.commit)`) if is_source(line)]
        find_in(commit) = (for path in paths; s = find_version(commit, a.name, path); s === nothing || return s; end; error("no struct $(a.name) in $commit"))
        before, after = find_in(a.commit * "^"), find_in(a.commit); types = Dict(f.name => f.type for f in before.fields)
        open = [f.name for f in after.fields if get(types, f.name, "") != f.type]
        is_moved = a.note === MOVED                            # the new field is in no text
        answers = [is_moved ? Symbol[] : first.(a.expressions); a.fits]
        (sort(open) == sort(answers) && allunique(answers)) || error("$(a.number) $(a.name): open are $open, answered are $answers")
        is_moved && !haskey(types, :selection) && error("$(a.number) $(a.name) had no selection")
        for (field, expression) in a.expressions
            Meta.parse(expression) isa Expr && Meta.parse(expression).head in (:error, :incomplete) && error("$(a.number): $expression")
            f = findfirst(f -> f.name === field, after.fields)
            defaults += f !== nothing && after.fields[f].default !== nothing && replace(after.fields[f].default, r"\s" => "") == replace(expression, r"\s" => "")
        end
    end
    return defaults
end

function report_answers()
    @assert [a.number for a in ANSWERS] == 1:50
    defaults = check_answers()
    println("each open field of the 50 changes has one answer")
    for class in (:nothing, :expressions, :code, Symbol("two updates")); println(rpad(class, 14), count(a -> a.class === class, ANSWERS)); end
    list = [e for a in ANSWERS for (_, e) in a.expressions]; moved_count = count(a -> a.note === MOVED, ANSWERS)
    println(length(list), " expressions; ", count(reads_old, list), " read an old value, ", moved_count, " of them only store the field that moved into a macro; ", defaults, " are the default value that the struct has in Julia")
    foreach(a -> foreach(((field, e),) -> reads_old(e) && a.note !== MOVED && println("    ", a.name, ".", field, " = ", e), a.expressions), ANSWERS)
end
abspath(PROGRAM_FILE) == @__FILE__() && report_answers()
