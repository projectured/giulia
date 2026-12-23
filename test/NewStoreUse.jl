# A git repository for a test, and the servers in the language that share their programs through it.

load_helpers("GitUse", "NewServerUse")

"Call a function with the folder of a new git repository and some servers in the language, each with a store of its own. `stores` gets the folders of the stores."
function with_new_stores(action, count; stores = String[])
    mktempdir() do folder
        git(folder, "init", "-q", "-b", "main")
        add_server(servers) = length(servers) == count ? action(folder, servers) : mktempdir() do store
            push!(stores, store)
            with_new_server(send -> add_server([servers; send]), store)
        end
        add_server([])
    end
end
