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
    @testset "final state of the parking simulation" begin
        segments = load_settings("system.yaml").segments
        pos_kite = kps4.pos[segments+1] # well, this is the position of the pod...
        elevation = calc_elevation(pos_kite)
        @test isapprox(rad2deg(elevation), 70.87895979022846, rtol=1e-2)
        azimuth = azimuth_east(pos_kite)
        @test isapprox(rad2deg(azimuth), -0.11154443486464477, rtol=2e-2, atol=10)
        force = winch_force(kps4)
        @test isapprox(force, 401.4343020511167, rtol=2e-2)
    end
    @testset "azimuth_east of a kite due north" begin
        # far from the east axis, so that a wrong sign or a wrong zero is noticed
        set_north = deepcopy(set)
        set_north.upwind_dir = 180.0 # wind from the south
        kps_north = KPS4(KCU(set_north))
        KiteModels.init!(kps_north)
        state = SysState(kps_north)
        @test rad2deg(calc_azimuth_east(kps_north)) ≈ 90 atol=1
        @test rad2deg(state.azimuth) ≈ 0 atol=1 # relative to the wind
    end
    include("test_viewer.jl")
end
nothing
