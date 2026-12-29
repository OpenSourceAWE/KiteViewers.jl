using Test

@testset verbose=true "KiteViewersClient" begin
    include("test-client.jl")
    include("test-window.jl")
end
nothing
