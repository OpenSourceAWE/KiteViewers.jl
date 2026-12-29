# Stand-in for KiteViewers without Makie: it records the calls, so the communication with
# the worker process can be tested quickly and without a display.
# Not precompiled, to leave the cache of the real package alone.
__precompile__(false)
module KiteViewers

# The minimum of Observables.jl
mutable struct Observable{T}
    val::T
    const listeners::Vector{Any}
end
Observable(x) = Observable{typeof(x)}(x, [])
Base.getindex(o::Observable) = o.val
Base.setindex!(o::Observable, x) = (o.val = x; foreach(f -> f(x), o.listeners); x)
on(f, o::Observable) = push!(o.listeners, f)

# Other versions of these packages than in the client: the order of the fields differs, one
# is missing and one is new
module KiteUtils
    @enum FrameConvention KA KS
    mutable struct SysState{F, P}
        Z::Vector{F}
        X::Vector{F}
        time::Float64
        only_here::Int
    end
    SysState{F, P}() where {F, P} = SysState{F, P}(zeros(F, P), zeros(F, P), 0, 5)
    mutable struct Settings
        only_here::Int
        segments::Int64
    end
    Settings() = Settings(5, 0)
end
module KiteGeometry
    from_json(json; strict) = (; json, strict)
end

button() = (; clicks=Observable(0))
menu(options) = (; options=Observable{Any}(options, []), selection=Observable{Any}(options[1], []),
                 i_selected=Observable(1))

mutable struct Viewer3D
    args
    fig
    screen
    btn_RESET; btn_ZOOM_in; btn_ZOOM_out; btn_PLAY; btn_AUTO; btn_PARKING; btn_STOP
    menu; menu_rel_tol; menu_time_lapse; menu_project; t_sim; btn_OK; sw
    stop::Bool
    mod_text::Int
    points::Vector{Any}
end

const status = Observable("")
const running = Observable(false)
const plot_file = Observable("")
const CALLS = Any[]
Base.isopen(window::Observable{Bool}) = window[]
Base.close(window::Observable{Bool}) = (window[] = false; nothing)

function Viewer3D(set, show_kite, autolabel; precompile, menus, px_per_unit)
    window = Observable(true)
    fig = (; scene=(; events=(; window_open=window)))
    menus_ = menus ? [menu(["a", "b"]) for _ in 1:4] : fill(nothing, 4)
    kv = Viewer3D((; set, show_kite, autolabel, px_per_unit), fig, window,
                  ntuple(_ -> button(), 7)..., menus_...,
                  menus ? (; stored_string=Observable{Any}("460", []),
                           displayed_string=Observable{Any}("460", [])) : nothing,
                  menus ? button() : nothing, (; active=Observable(false)), true, 4, [])
    menus && on(i -> kv.menu.selection[] = kv.menu.options[][i], kv.menu.i_selected)
    on(kv.btn_PLAY.clicks) do _
        running[] = !running[]
        kv.stop = !running[]
    end
    on(_ -> stop(kv), kv.btn_STOP.clicks)
    status[] = "Stopped"
    return kv
end

stop(kv) = (kv.stop = true; status[] = "Stopped"; running[] = false)
pause(kv) = (kv.stop = true; status[] = "Paused")
set_status(kv, text) = (status[] = text)
function clear_viewer(kv; stop_=true)
    stop_ && stop(kv)
    push!(CALLS, (:clear_viewer, stop_))
end
for name in (:set_title!, :save_png, :init_segments, :update_segments!, :update_status_text!)
    @eval $name(kv, args...; kwargs...) =
        push!(CALLS, ($(QuoteNode(name)), args..., (; kwargs...)))
end
function update_system(kv, state; kwargs...)
    state.time < 0 && error("negative time")
    state.time > 1000 && sleep(0.5)
    push!(CALLS, (:update_system, state, (; kwargs...)))
end
bring_viewer_to_front() = push!(CALLS, (:bring_viewer_to_front, pwd()))
show_table(title, rows) = push!(CALLS, (:show_table, title, rows))
Base.close(kv::Viewer3D) = close(kv.screen)
reactivate_host_app() = push!(CALLS, (:reactivate_host_app,))

end
