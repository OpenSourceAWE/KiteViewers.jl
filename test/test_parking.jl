# activate the test environment if needed
using Pkg
if dirname(Pkg.project().path) != @__DIR__
    Pkg.activate(@__DIR__)
end
using KiteViewers, Test
using KiteViewers: Point3f

set_data_path()

# The viewer state (quat, textnode, ...) is module-global, so all test files share one Viewer3D
if !@isdefined(viewer) || !isopen(viewer.screen)
    viewer::Viewer3D = Viewer3D(false)
end

@testset "replay of a parking simulation" begin
    set_title!(viewer, Test.get_testset().description)
    # recorded with examples/record_parking_log.jl
    states = load_log("parking_4p"; path=joinpath(dirname(@__DIR__), "data")).syslog
    segments = se().segments
    scale = 0.08
    @test length(states) == 400
    @test length(states[1].Z) == segments + 5 # four-point kite
    clear_viewer(viewer; stop_=false)
    for state in states
        update_system(viewer, state; scale, kite_scale=3)
    end
    final = states[end]
    logged(i) = Point3f(final.X[i], final.Y[i], final.Z[i]) * scale
    pod = segments + 1
    # the tether is drawn where it was logged, the kite is enlarged relative to the pod
    @test all(viewer.points[i] ≈ logged(i) for i in 1:pod)
    @test all(viewer.points[i] ≈ logged(pod) + 3 * (logged(i) - logged(pod)) for i in pod+1:segments+5)
    @test rad2deg(calc_elevation(viewer.points[pod])) ≈ 70.879 rtol=1e-3
    @test length(viewer.part_positions[]) == segments + 5
    @test length(viewer.positions[]) == segments + 8 # tether segments and bridle springs
    @test all(p -> all(isfinite, p), viewer.positions[])
    @test occursin("time:", KiteViewers.textnode[])
end
nothing
