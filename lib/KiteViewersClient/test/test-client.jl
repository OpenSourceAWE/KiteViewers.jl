# Tests of the communication with the worker process, with the stand-in for KiteViewers in
# test/stub: fast, and no display is needed.
using Test, Logging
using KiteViewersClient
import KiteViewersClient as KVC
import Malt

# Evaluate `expr` in the worker
remote(expr) = Malt.remote_call_fetch(Core.eval, KVC._process().worker, Main, expr)
# The newest call that the stand-in recorded, as text
last_call() = remote(:(repr(last(KiteViewers.CALLS))))
# What a user does in the window
click(button) = remote(:(ViewerWorker.VIEWER[].$button.clicks[] += 1; nothing))
eventually(f) = timedwait(f, 5; pollint=0.01) === :ok

@testset verbose=true "client" begin
    stop_worker()
    bring_viewer_to_front()                 # does not start a worker
    @test KVC._PROCESS[] === nothing
    start_worker(; project=joinpath(@__DIR__, "stub"))
    set = deepcopy(KVC.KiteUtils.Settings())
    set.segments = 7
    KVC.plot_file[] = "log"
    viewer = Viewer3D(set, false, "WinchON"; menus=true)
    # outside of the testsets below: if the worker fails, stop here

    @testset "constructor" begin
        @test viewer isa AKV
        @test isopen(viewer) && isopen(viewer.fig.scene) && isopen(viewer.screen)
        @test viewer.set === set
        @test remote(:(let a = ViewerWorker.VIEWER[].args
            (a.set.segments, a.set.only_here, a.show_kite, a.autolabel, a.px_per_unit)
        end)) == (7, 5, false, "WinchON", 2.0)
        @test KVC.status[] == "Stopped"
        @test remote(:(KiteViewers.plot_file[])) == "log"
    end
    @testset "update" begin
        state = demo_state(7)
        state.time = 1.5
        update_system(viewer, state; scale=0.08, frame=KS, wind=[:v_wind_gnd])
        viewer.mod_text                      # waits for the update
        @test remote(:(last(KiteViewers.CALLS)[2].Z)) == Vector(state.Z)
        @test remote(:(let s = last(KiteViewers.CALLS)[2]
            (s.time, s.only_here, s isa KiteViewers.KiteUtils.SysState{Float32, 7})
        end)) == (1.5, 5, true)
        @test remote(:(let k = last(KiteViewers.CALLS)[3]
            (k.scale, k.frame == KiteViewers.KiteUtils.KS, k.wind)
        end)) == (0.08, true, [:v_wind_gnd])
        larger = demo_state_4p(7)            # another size
        update_system(viewer, larger)
        viewer.mod_text
        @test remote(:(last(KiteViewers.CALLS)[2].Z)) == Vector(larger.Z)
        update_system(viewer, state)
        viewer.mod_text
        @test remote(:(last(KiteViewers.CALLS)[2].X)) == Vector(state.X)
        buffer = getfield(viewer, :buffer)
        allocated(buffer, state) = @allocated KVC._pack!(buffer, state)
        allocated(buffer, state)
        @test allocated(buffer, state) == 0
        state.time = 1001                    # takes 0.5 s in the worker
        @test (@elapsed update_system(viewer, state)) < 0.4
        @test (@elapsed update_system(viewer, state)) > 0.2
        state.time = -1
        update_system(viewer, state)
        @test_throws "negative time" stop(viewer)
        stop(viewer)                         # the error is reported only once
    end
    @testset "functions" begin
        clear_viewer(viewer; stop_=false)
        @test last_call() == "(:clear_viewer, false)"
        set_title!(viewer, SubString("title", 1, 3))
        @test last_call() == "(:set_title!, \"tit\", NamedTuple())"
        save_png(viewer; index=3)
        @test last_call() == "(:save_png, (index = 3,))"
        show_table("stats", ["a" => SubString("1 m", 1)])
        @test last_call() == "(:show_table, \"stats\", [\"a\" => \"1 m\"])"
        mktempdir() do dir
            cd(bring_viewer_to_front, dir)   # calls use the directory of the client
            @test remote(:(last(KiteViewers.CALLS)[2])) == realpath(dir)
        end
        file = joinpath(pkgdir(KVC.KiteGeometry), "test", "data", "v3_psm_structure.yml")
        definition = load_structure(file; strict=false)
        init_segments(viewer, definition)
        @test remote(:(last(KiteViewers.CALLS)[2].json)) == to_json(definition)
    end
    @testset "state" begin
        set_status(viewer, "Running")
        @test KVC.status[] == "Running"
        KVC.status[] = "Test"
        @test remote(:(KiteViewers.status[])) == "Test"
        viewer.stop = false
        @test remote(:(ViewerWorker.VIEWER[].stop)) == false
        pause(viewer)
        @test viewer.stop && KVC.status[] == "Paused"
        viewer.mod_text = 1
        @test viewer.mod_text == 1
        @test_throws "cannot be read" viewer.points
        @test_throws "cannot be changed" viewer.points = []
    end
    @testset "clicks" begin
        stop(viewer)
        clicks = Channel{Tuple{Bool, Bool}}(10)
        on(_ -> put!(clicks, (viewer.stop, KVC.running[])), viewer.btn_PLAY.clicks)
        click(:btn_PLAY)
        @test take!(clicks) == (false, true) # after the listener of KiteViewers itself
        click(:btn_PLAY)
        @test take!(clicks) == (true, false)
        viewer.btn_PLAY.clicks[] += 1        # a click by the program
        @test take!(clicks) == (false, true)
        @test isempty(clicks)
        # a listener that runs for a long time, e.g. a simulation, can be stopped
        done = Channel{Bool}(1)
        on(viewer.btn_AUTO.clicks) do _
            put!(done, eventually(() -> viewer.stop))
        end
        click(:btn_AUTO)
        sleep(0.1)
        click(:btn_STOP)
        @test take!(done)
        on(_ -> error("test"), viewer.btn_PARKING.clicks)
        logger = Test.TestLogger()
        previous = global_logger(logger)     # the listeners run in another task
        click(:btn_PARKING)
        @test eventually(() -> any(log -> occursin("listener", log.message), logger.logs))
        global_logger(previous)
        click(:btn_PLAY)                     # still works after the error
        @test take!(clicks) == (false, true)
    end
    @testset "menus" begin
        selected = Channel{String}(10)
        on(v -> put!(selected, v), viewer.menu.selection)
        viewer.menu.options[] = ["x", "y", "z"]
        @test remote(:(ViewerWorker.VIEWER[].menu.options[])) == ["x", "y", "z"]
        viewer.menu.i_selected[] = 3
        @test take!(selected) == "z"
        remote(:(ViewerWorker.VIEWER[].menu.i_selected[] = 2; nothing))
        @test take!(selected) == "y"
        @test viewer.menu.i_selected[] == 2
        viewer.t_sim.displayed_string[] = "100"
        @test remote(:(ViewerWorker.VIEWER[].t_sim.displayed_string[])) == "100"
        viewer.sw.active[] = true
        @test remote(:(ViewerWorker.VIEWER[].sw.active[]))
        @test_throws "not supported" viewer.menu.width
    end
    @testset "windows" begin
        older = viewer
        viewer = Viewer3D(set, true)
        @test viewer.menu === nothing && viewer.btn_OK === nothing
        @test_throws "replaced" stop(older)
        clicks = Channel{Int}(10)
        on(n -> put!(clicks, n), viewer.btn_PLAY.clicks)
        click(:btn_PLAY)
        @test take!(clicks) == 1
        @test isempty(clicks)
        waiting = @async wait(viewer)
        close(viewer)
        @test eventually(() -> istaskdone(waiting))
        @test !isopen(viewer.fig.scene)
        viewer = Viewer3D(set, true)
        @test isopen(viewer)
        viewer.stop = false
        # the process ends, e.g. because of a crash of the graphics driver
        Malt.remote_do(Core.eval, KVC._process().worker, Main, :(exit()))
        @test eventually(() -> viewer.stop && !isopen(viewer))
        @test_throws "lost" update_system(viewer, demo_state(7))
        KVC.status[] = "still works"
    end
    @testset "errors" begin
        stop_worker()
        mktempdir() do dir                   # a project without KiteViewers
            write(joinpath(dir, "Project.toml"), "")
            start_worker(; project=dir)
            @test_throws ErrorException start_worker(; project=tempdir())
            @test_throws "could not load KiteViewers" Viewer3D(set)
            @test KVC._PROCESS[] === nothing
        end
    end
    @testset "Makie is not loaded" begin
        @test !any(id.name in ("Makie", "FixedPointNumbers")
                   for id in keys(Base.loaded_modules))
    end
    stop_worker()
end
nothing
