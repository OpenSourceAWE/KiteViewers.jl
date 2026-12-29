# Menu of the examples of KiteViewers, run with KiteViewersClient. Start it with
# bin/run_client. The example scripts themselves are not changed: `include` replaces the
# names of the packages while it loads them.
using KiteViewersClient
import MakieControlPlotsClient
using REPL.TerminalMenus

const REPO_DIR = normpath(@__DIR__, "..", "..", "..")
const EXAMPLES_DIR = joinpath(REPO_DIR, "examples")
# show_messages.jl does not use the viewer
const NO_EXAMPLES = ["menu.jl", "show_messages.jl"]
const CLIENTS = Dict(:KiteViewers => :KiteViewersClient,
                     :MakieControlPlots => :MakieControlPlotsClient)

to_client(x) = x
to_client(x::Symbol) = get(CLIENTS, x, x)
to_client(x::Expr) = Expr(x.head, map(to_client, x.args)...)

client_examples() = filter(readdir(EXAMPLES_DIR)) do file
    endswith(file, ".jl") && !(file in NO_EXAMPLES)
end

function run_example(file)
    # the examples project contains MakieControlPlots; without this line the plots would
    # need `MakieControlPlotsClient.install_worker()`
    MakieControlPlotsClient.start_worker(; project=EXAMPLES_DIR)
    return Base.invokelatest(Base.include, to_client, Main, joinpath(EXAMPLES_DIR, file))
end

function client_menu()
    files = client_examples()
    options = [first.(splitext.(files)); "quit"]
    while true
        choice = request("\nType q to quit. Choose example to execute: ",
                         RadioMenu(options; pagesize=8))
        if choice == -1 || choice == length(options)
            println("Left menu. Press <ctrl><d> to quit Julia!")
            return nothing
        end
        result = run_example(files[choice])
        result isa MakieControlPlotsClient.RemotePlot && display(result)
    end
end

isinteractive() && client_menu()
