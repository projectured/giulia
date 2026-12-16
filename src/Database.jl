# A thin layer over the SQLite library. A value is an `Int`, a `String` or `nothing`.

using SQLite_jll: libsqlite

struct DatabaseException <: Exception
    message::String
end

Base.showerror(io::IO, exception::DatabaseException) = print(io, "DatabaseException: ", exception.message)

mutable struct Database
    handle::Ptr{Cvoid}
    const statements::Dict{String,Ptr{Cvoid}}     # each query is prepared one time
end

const SQLITE_ROW, SQLITE_DONE = 100, 101
const SQLITE_INTEGER, SQLITE_NULL = 1, 5
const SQLITE_TRANSIENT = Ptr{Cvoid}(-1)           # SQLite copies the text

function open_database(path::String)
    handle = Ref{Ptr{Cvoid}}(C_NULL)
    status = @ccall libsqlite.sqlite3_open(path::Cstring, handle::Ptr{Ptr{Cvoid}})::Cint
    database = Database(handle[], Dict())
    status == 0 || throw_database_error(database)
    return database
end

function close_database!(database::Database)
    for statement in values(database.statements)
        @ccall libsqlite.sqlite3_finalize(statement::Ptr{Cvoid})::Cint
    end
    empty!(database.statements)
    status = @ccall libsqlite.sqlite3_close(database.handle::Ptr{Cvoid})::Cint
    status == 0 || throw_database_error(database)
    database.handle = C_NULL
    return nothing
end

function throw_database_error(database::Database)
    message = @ccall libsqlite.sqlite3_errmsg(database.handle::Ptr{Cvoid})::Cstring
    throw(DatabaseException(unsafe_string(message)))
end

"Run one or more commands that have no parameters and give no rows."
function run_commands!(database::Database, commands::String)
    status = @ccall libsqlite.sqlite3_exec(database.handle::Ptr{Cvoid}, commands::Cstring, C_NULL::Ptr{Cvoid}, C_NULL::Ptr{Cvoid}, C_NULL::Ptr{Cvoid})::Cint
    status == 0 || throw_database_error(database)
    return nothing
end

"""
Run one query with its parameters, and return its rows. Each row is a vector of values.
"""
function run_query!(database::Database, query::String, parameters...)
    statement = get!(() -> prepare_statement(database, query), database.statements, query)
    rows = Vector{Union{Int,String,Nothing}}[]
    try
        for (index, parameter) in enumerate(parameters)
            bind_parameter!(statement, index, parameter) == 0 || throw_database_error(database)
        end
        while true
            status = @ccall libsqlite.sqlite3_step(statement::Ptr{Cvoid})::Cint
            status == SQLITE_DONE && return rows
            status == SQLITE_ROW || throw_database_error(database)
            count = @ccall libsqlite.sqlite3_column_count(statement::Ptr{Cvoid})::Cint
            push!(rows, [read_column(statement, column) for column in 0:count-1])
        end
    finally
        @ccall libsqlite.sqlite3_reset(statement::Ptr{Cvoid})::Cint
    end
end

function prepare_statement(database::Database, query::String)
    statement = Ref{Ptr{Cvoid}}(C_NULL)
    status = @ccall libsqlite.sqlite3_prepare_v2(database.handle::Ptr{Cvoid}, query::Cstring, (-1)::Cint, statement::Ptr{Ptr{Cvoid}}, C_NULL::Ptr{Cvoid})::Cint
    status == 0 || throw_database_error(database)
    return statement[]
end

bind_parameter!(statement::Ptr{Cvoid}, index::Int, value::Int) =
    @ccall libsqlite.sqlite3_bind_int64(statement::Ptr{Cvoid}, index::Cint, value::Int64)::Cint
bind_parameter!(statement::Ptr{Cvoid}, index::Int, value::String) =
    @ccall libsqlite.sqlite3_bind_text(statement::Ptr{Cvoid}, index::Cint, value::Ptr{UInt8}, sizeof(value)::Cint, SQLITE_TRANSIENT::Ptr{Cvoid})::Cint
bind_parameter!(statement::Ptr{Cvoid}, index::Int, ::Nothing) =
    @ccall libsqlite.sqlite3_bind_null(statement::Ptr{Cvoid}, index::Cint)::Cint

function read_column(statement::Ptr{Cvoid}, column::Int)
    type = @ccall libsqlite.sqlite3_column_type(statement::Ptr{Cvoid}, column::Cint)::Cint
    type == SQLITE_NULL && return nothing
    type == SQLITE_INTEGER && return Int(@ccall libsqlite.sqlite3_column_int64(statement::Ptr{Cvoid}, column::Cint)::Int64)
    text = @ccall libsqlite.sqlite3_column_text(statement::Ptr{Cvoid}, column::Cint)::Ptr{UInt8}
    size = @ccall libsqlite.sqlite3_column_bytes(statement::Ptr{Cvoid}, column::Cint)::Cint
    return unsafe_string(text, size)
end

"""
Run `action` as one change of the database. When `action` throws, the database stays as it was.
"""
function run_transaction!(action::Function, database::Database)
    run_commands!(database, "BEGIN IMMEDIATE")
    try
        result = action()
        run_commands!(database, "COMMIT")
        return result
    catch
        run_commands!(database, "ROLLBACK")
        rethrow()
    end
end
