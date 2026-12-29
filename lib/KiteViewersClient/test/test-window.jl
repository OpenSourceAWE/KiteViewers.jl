# Tests with the real KiteViewers of this repository in the worker process. They need a
# display (or xvfb-run) and an instantiated main project.
using Test
using KiteViewersClient
import KiteViewersClient as KVC
import Malt

@testset verbose=true "window" begin
    stop_worker()
    set_data_path(joinpath(@__DIR__, "..", "..", "..", "data"))
    remote(expr) = Malt.remote_call_fetch(Core.eval, KVC._process().worker, Main, expr)
    text() = remote(:(KiteViewers.textnode[]))
    viewer = Viewer3D(true)
    segments = viewer.set.segments
    mktempdir() do dir
        cd(dir) do
            for (n, state) in enumerate((demo_state(segments + 1), demo_state_4p(segments + 1)))
                state.time = 10n
                state.headings .= -pi / 2
                viewer.mod_text = 1
                update_system(viewer, state; scale=0.08, kite_scale=3, frame=KS)
                save_png(viewer; index=n)
                @test occursin("time:      $(rpad(lpad(10n, 4), 5, '.'))00 s", text())
                @test occursin("heading:  -90.00 °", text())
                @test remote(:(ViewerWorker.VIEWER[].part_positions[] |> length)) ==
                      length(state.Z)
                @test filesize(joinpath("video", "video00000$n.png")) > 10_000
            end
        end
    end
    @testset "buttons and menus" begin
        clicks = Channel{Bool}(10)
        on(_ -> put!(clicks, viewer.stop), viewer.btn_PLAY.clicks)
        remote(:(ViewerWorker.VIEWER[].btn_PLAY.clicks[] += 1; nothing))
        @test take!(clicks) == false
        @test KVC.running[]
        stop(viewer)
        @test viewer.stop && !KVC.running[] && KVC.status[] == "Stopped"
        set_title!(viewer, "KiteViewersClient")
        bring_viewer_to_front()
        reactivate_host_app()

        viewer = Viewer3D(viewer.set, true; menus=true)
        selected = Channel{String}(10)
        on(v -> put!(selected, v), viewer.menu.selection)
        viewer.menu.options[] = ["plot_main", "plot_power"]
        viewer.menu.i_selected[] = 2
        while take!(selected) != "plot_power" end
        @test viewer.menu.selection[] == "plot_power"
        viewer.t_sim.displayed_string[] = "100"
        remote(:(ViewerWorker.VIEWER[].t_sim.stored_string[] = "200"; nothing))
        @test timedwait(() -> viewer.t_sim.stored_string[] == "200", 5) === :ok
    end
    @testset "SystemDefinition" begin
        file = joinpath(pkgdir(KVC.KiteGeometry), "test", "data", "v3_psm_structure.yml")
        definition = load_structure(file; strict=false)
        init_segments(viewer, definition)
        state = SysState(length(definition.points))
        for (i, point) in enumerate(definition.points)
            state.X[i], state.Y[i], state.Z[i] = point.pos_ENU
        end
        update_segments!(viewer, state; scale=0.5)
        update_status_text!(viewer, state; height=12.0)
        viewer.step                              # waits for the update
        @test remote(:(length(ViewerWorker.VIEWER[].points))) == length(definition.points)
        @test remote(:(ViewerWorker.VIEWER[].points[end][3])) ≈ 0.5 * state.Z[end]
        @test occursin("height:      12.00 m", text())
    end
    @testset "closing" begin
        show_table("Statistics", ["max height:" => "  357  m"])
        @test remote(:(length(KiteViewers.TABLES))) == 1
        @test isopen(viewer)
        close(viewer)
        @test remote(:(isempty(KiteViewers.TABLES)))
        wait(viewer.screen)
        @test !isopen(viewer)
    end
    stop_worker()
end
nothing
