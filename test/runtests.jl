# activate the test environment if needed
using Pkg
if dirname(Pkg.project().path) != @__DIR__
    Pkg.activate(@__DIR__)
end
using KiteUtils
set_data_path()
using KiteViewers
set_data_path()
using Test

if realpath(pwd()) == realpath(@__DIR__)
    cd("..")
end
@testset verbose=true "KiteViewers.jl" begin
    include("test_frames.jl")
    include("test_parking.jl")
    include("test_viewer.jl")
end
nothing
