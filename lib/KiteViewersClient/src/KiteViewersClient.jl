"""
The 3D viewer of KiteViewers, executed in a separate Julia process.

This package does not load Makie: it starts a worker process that does, and sends it the
states to show. The clicks on the buttons of the window are sent back.
"""
module KiteViewersClient

import Malt
import Base: close, wait
using Observables: Observable, on
using Reexport: @reexport

@reexport using KiteUtils
@reexport using KiteGeometry
using KiteUtils: calc_heading # KiteGeometry exports another calc_heading

export AKV, AbstractKiteViewer, Viewer3D
export clear_viewer, pause, save_png, set_status, set_title!, show_table, stop
export update_system, update_status_text!
export init_segments, update_segments!
export bring_viewer_to_front, reactivate_host_app
export on
export install_worker, start_worker, stop_worker

const _WORKER_FILE = joinpath(@__DIR__, "worker.jl")
include_dependency(_WORKER_FILE)

mutable struct ViewerProcess
    const worker::Malt.Worker
    const project::String
    const loading::Task               # loads KiteViewers in the worker
    const lock::ReentrantLock         # held during a call, so the calls stay in order
    update::Union{Nothing, Task}      # the update that the worker is still executing
end

const _PROCESS = Ref{Union{Nothing, ViewerProcess}}(nothing)
const _LOCK = ReentrantLock()

abstract type AbstractKiteViewer end
const AKV = AbstractKiteViewer

# A copy of an observable of the worker. `known` is the newest value that both sides have:
# only other values are sent to the worker.
mutable struct Mirror
    const observable::Observable
    known::Any
    number::Int   # of the last change, see `CHANGES` in worker.jl
end

"""
    Viewer3D <: AbstractKiteViewer
    Viewer3D(show_kite=true, autolabel="Autopilot"; px_per_unit=2.0)
    Viewer3D(set::Settings, show_kite=true, autolabel="Autopilot"; menus=false, px_per_unit=2.0)

Open a viewer window in the worker process, with the arguments of the `Viewer3D` of
KiteViewers. The buttons and menus are used as there, e.g.
`on(viewer.btn_PLAY.clicks) do _ ... end`, and `viewer.stop` can be read and set.
`isopen(viewer)` tells if the window is open and `wait(viewer)` waits until it is closed.

There is one window, so a new viewer replaces the one before.
"""
mutable struct Viewer3D <: AbstractKiteViewer
    const process::ViewerProcess
    const set::Settings
    const mirrors::Dict{Symbol, Mirror}
    const clicks::Channel{Any}   # changes of the buttons and menus, for the listeners of the user
    const buffer::Vector{Float64}   # the numbers of the state that is sent, see `_pack!`
    state_type::DataType            # the type of the state for which the worker has the layout
end

const _VIEWER = Ref{Union{Nothing, Viewer3D}}(nothing)

# As in KiteViewers, the texts and the state of the PLAY button belong to the module
const status = Observable("")
const running = Observable(false)
const plot_file = Observable("")
const _GLOBALS = (; status, running, plot_file)

# ── The worker process ──────────────────────────────────────────────────────

_worker_env() = joinpath(first(DEPOT_PATH), "environments",
                         "kiteviewers-client-v$(VERSION.major).$(VERSION.minor)")

# The project of the worker: in a checkout of the KiteViewers repository that checkout,
# else the environment created by `install_worker`.
function _default_project()
    repo = normpath(@__DIR__, "..", "..", "..")
    isfile(joinpath(repo, "src", "KiteViewers.jl")) && return repo
    env = _worker_env()
    isfile(joinpath(env, "Project.toml")) && return env
    error("The environment of the viewer process does not exist yet. " *
          "Create it once with `install_worker()`.")
end

"""
    install_worker()

Create the environment of the worker process, or update it if it exists: a shared
environment of the first depot that contains only KiteViewers. Needed once per Julia
version, but not if this package is used from a checkout of the KiteViewers repository. The
installation precompiles Makie, which takes several minutes.
"""
function install_worker()
    env = _worker_env()
    mkpath(env)
    code = """using Pkg; Pkg.add("KiteViewers"); Pkg.update(); Pkg.precompile()"""
    run(addenv(`$(Base.julia_cmd()[1]) --startup-file=no --project=$env -e $code`,
               "JULIA_LOAD_PATH" => nothing))
    return nothing
end

"""
    start_worker(; project=nothing)

Start the worker process and let it load KiteViewers in the background. Calling this is
optional, because `Viewer3D` starts the worker, too; call it at the beginning of a script to
have the worker ready when the viewer is needed.

`project` is the environment of the worker, which must contain KiteViewers. The default is
the repository if this package is used from a checkout of KiteViewers, else the environment
created by `install_worker`.
"""
function start_worker(; project=nothing)
    @lock _LOCK begin
        p = _PROCESS[]
        if p !== nothing && Malt.isrunning(p.worker)
            isnothing(project) || abspath(project) == p.project ||
                error("The viewer process already runs with the project $(p.project). " *
                      "Call `stop_worker()` first.")
            return nothing
        end
        dir = abspath(isnothing(project) ? _default_project() : project)
        sep = Sys.iswindows() ? ";" : ":"
        # JULIA_LOAD_PATH: do not inherit the restricted one of e.g. `Pkg.test`
        w = Malt.Worker(; exeflags=["--project=$dir"],
                        env=["JULIA_LOAD_PATH=@$(sep)@stdlib"])
        loading = Malt.remote_call(Core.eval, w, Main, quote
            import KiteViewers
            include($_WORKER_FILE)
            nothing
        end)
        _PROCESS[] = ViewerProcess(w, dir, loading, ReentrantLock(), nothing)
    end
    return nothing
end

"""
    stop_worker()

Stop the worker process, which closes the window. The next `Viewer3D` starts a new worker.
"""
function stop_worker()
    @lock _LOCK begin
        p = _PROCESS[]
        p === nothing || Malt.stop(p.worker)
        _PROCESS[] = nothing
    end
    return nothing
end

_is_running(p::ViewerProcess) = p === _PROCESS[] && Malt.isrunning(p.worker)

# The running worker process, with KiteViewers loaded.
function _process()
    p = @lock _LOCK (start_worker(); _PROCESS[]::ViewerProcess)
    try
        wait(p.loading)
    catch err
        err isa TaskFailedException || rethrow()
        @lock _LOCK (_PROCESS[] === p && stop_worker())
        error("The viewer process could not load KiteViewers from the project " *
              "$(p.project):\n" * sprint(showerror, err.task.result))
    end
    return p
end

# ── Calls ───────────────────────────────────────────────────────────────────

# Wait until the last update is finished. Throws the error of the update if it failed.
function _finish_update(p::ViewerProcess)
    task, p.update = p.update, nothing
    task === nothing && return nothing
    try
        wait(task)
    catch err
        err isa TaskFailedException ? throw(err.task.result) : rethrow()
    end
    return nothing
end

# Call the function `f` of src/worker.jl. `args` is a tuple, so symbols in it are data.
function _call(p::ViewerProcess, f::Symbol, args...)
    dir = pwd()
    return @lock p.lock begin
        _finish_update(p)
        Malt.remote_call_fetch(Core.eval, p.worker, Main,
                               :(ViewerWorker.reply(ViewerWorker.$f, $dir, $args...)))
    end
end

function _check(kv::Viewer3D)
    p = getfield(kv, :process)
    _is_running(p) || error("This viewer is lost, because its viewer process was stopped.")
    kv === _VIEWER[] || error("This viewer was replaced by a newer one.")
    return p
end

function _call(kv::Viewer3D, f::Symbol, args...)
    value, changes = _call(_check(kv), f, args...)
    _apply!(kv, changes)
    return value
end

_kwargs(kwargs) = Pair{Symbol, Any}[k => _encode(v) for (k, v) in pairs(kwargs)]

function _api(kv::Viewer3D, name::Symbol, args...; kwargs...)
    return _call(kv, :api, name, map(_encode, args), _kwargs(kwargs))
end

# Show `state` with the function `name` of KiteViewers, but only wait for the update before:
# the simulation can go on while the worker draws.
function _update(kv::Viewer3D, name::Symbol, state::SysState; kwargs...)
    p = _check(kv)
    @lock p.lock begin
        _finish_update(p)
        buffer = getfield(kv, :buffer)
        if getfield(kv, :state_type) !== typeof(state)
            parameters, layout = _layout(state)
            _call(kv, :set_layout, parameters, layout)
            resize!(buffer, sum(last, layout))
            setfield!(kv, :state_type, typeof(state))
        end
        _pack!(buffer, state)
        # the message is written before `remote_call` returns, so the buffer can be reused
        p.update = Malt.remote_call(Core.eval, p.worker, Main,
            :(ViewerWorker.update($(QuoteNode(name)), $buffer, $(_kwargs(kwargs)))))
    end
    return nothing
end

# The type parameters of `state`, and the names and lengths of its fields. The worker gets
# them once and the numbers of `_pack!` with each update. It finds the fields by their
# names, because it may use another version of KiteUtils.
function _layout(state::S) where S <: SysState
    names = [var.name for var in Base.unwrap_unionall(SysState).parameters]
    layout = [name => length(getfield(state, name)) for name in _state_fields(S)]
    return Dict{Symbol, Any}(zip(names, S.parameters)), layout
end

_state_fields(S) = filter(collect(fieldnames(S))) do name
    fieldtype(S, name) <: Union{Real, AbstractArray{<:Real}}
end

# Write the numbers `values` into `buffer` after the index `i`, and return the last index.
# Not inlined: with a hundred of these loops in one function the compiler needs minutes.
@noinline function _write!(buffer, i, values)
    for x in values
        buffer[i += 1] = x
    end
    return i
end

# Write the numbers of all fields of `state` into `buffer`, without allocating memory.
@generated function _pack!(buffer::Vector{Float64}, state::SysState)
    writes = map(_state_fields(state)) do name
        :(i = _write!(buffer, i, getfield(state, $(QuoteNode(name)))))
    end
    return quote
        i = 0
        $(writes...)
        return nothing
    end
end

# The worker may use other versions of KiteUtils and KiteGeometry, so values of their types
# are not sent directly; see `decode` in worker.jl.
_encode(x) = x
_encode(x::AbstractString) = String(x)
_encode(x::AbstractArray) = collect(x)
_encode(frame::KiteUtils.FrameConvention) = (:frame, Symbol(frame))
_encode(definition::SystemDefinition) = (:definition, to_json(definition))

function _fields(x)
    fields = Dict{Symbol, Any}()
    for name in fieldnames(typeof(x))
        isdefined(x, name) && (fields[name] = _encode(getfield(x, name)))
    end
    return fields
end

# ── Changes made in the window ──────────────────────────────────────────────

_is_widget(key) = occursin('.', String(key))

# Take over the changes of the worker. The listeners that the user added to a button or a
# menu run in `_run_listeners`, so they cannot delay a change of `viewer.stop`.
function _apply!(kv::Viewer3D, changes)
    mirrors = getfield(kv, :mirrors)
    for (number, key, value) in changes
        mirror = mirrors[key]
        number > mirror.number || continue
        mirror.number = number
        isequal(mirror.known, value) && continue
        mirror.known = value
        if _is_widget(key)
            put!(getfield(kv, :clicks), (mirror.observable, value))
        else
            mirror.observable[] = value
        end
    end
    return nothing
end

function _run_listeners(kv::Viewer3D)
    for (observable, value) in getfield(kv, :clicks)
        try
            observable[] = value
        catch err
            @error "A listener of the viewer failed." exception=(err, catch_backtrace())
        end
    end
end

# Wait for changes until the worker stops or another viewer is created
function _listen(kv::Viewer3D)
    p = getfield(kv, :process)
    try
        while kv === _VIEWER[] && _is_running(p)
            changes = Malt.remote_call_fetch(Core.eval, p.worker, Main,
                                             :(ViewerWorker.next_changes()))
            # taken for the wrong viewer: it replaced this one during the call
            _apply!(kv === _VIEWER[] ? kv : _VIEWER[], changes)
        end
    catch err
        _is_running(p) &&
            @error "The connection to the viewer failed." exception=(err, catch_backtrace())
    finally
        # a simulation that checks `viewer.stop` or `isopen` ends, too
        mirrors = getfield(kv, :mirrors)
        for (key, value) in (:stop => true, :window_open => false)
            mirrors[key].known = value
            mirrors[key].observable[] = value
        end
        close(getfield(kv, :clicks))
    end
end

# Send a value that the user assigned to a mirrored observable to the worker
function _send(kv::Viewer3D, key::Symbol, value)
    mirror = getfield(kv, :mirrors)[key]
    isequal(mirror.known, value) && return nothing
    _check(kv)
    mirror.known = value isa AbstractArray ? copy(value) : value
    _call(kv, :set_observable, key, _encode(value))
    return nothing
end

function __init__()
    for (key, observable) in pairs(_GLOBALS)
        on(observable; priority=typemax(Int)) do value
            kv = _VIEWER[]
            kv === nothing || !_is_running(getfield(kv, :process)) || _send(kv, key, value)
            return nothing
        end
    end
end

# ── Viewer3D ────────────────────────────────────────────────────────────────

Viewer3D(show_kite::Bool=true, autolabel="Autopilot"; kwargs...) =
    Viewer3D(se(), show_kite, autolabel; kwargs...)

function Viewer3D(set::Settings, show_kite=true, autolabel="Autopilot"; precompile=false,
                  menus=false, px_per_unit=2.0)
    p = _process()
    kwargs = _kwargs((; precompile, menus, px_per_unit))
    file = plot_file[]
    values, _ = _call(p, :create, _fields(set), show_kite, String(autolabel), kwargs)
    mirrors = Dict{Symbol, Mirror}()
    kv = Viewer3D(p, set, mirrors, Channel{Any}(Inf), Float64[], Nothing)
    for (key, value) in values
        observable = haskey(_GLOBALS, key) ? _GLOBALS[key] : Observable{Any}(value)
        mirrors[key] = Mirror(observable, value, 0)
        _is_widget(key) && on(v -> _send(kv, key, v), observable; priority=typemax(Int))
    end
    _VIEWER[] = kv
    foreach(key -> _GLOBALS[key][] = values[key], keys(_GLOBALS))
    plot_file[] = file   # it may have been set before the viewer was created
    errormonitor(Threads.@spawn :samepool _run_listeners(kv))
    errormonitor(Threads.@spawn :samepool _listen(kv))
    return kv
end

Base.show(io::IO, kv::Viewer3D) =
    print(io, "Viewer3D(", isopen(kv) ? "open" : "closed", ")")

"""
    RemoteWidget

A button, menu, text box or toggle of the window. Its fields are the observables of the
widget, e.g. `viewer.btn_PLAY.clicks` or `viewer.menu.selection`.
"""
struct RemoteWidget
    viewer::Viewer3D
    name::Symbol
end

_key(w::RemoteWidget, name) = Symbol(getfield(w, :name), '.', name)

function Base.getproperty(w::RemoteWidget, name::Symbol)
    mirror = get(getfield(getfield(w, :viewer), :mirrors), _key(w, name), nothing)
    mirror === nothing &&
        error("`$(getfield(w, :name)).$name` is not supported by KiteViewersClient.")
    return mirror.observable
end

"""
    RemoteWindow

The window of a viewer, returned for its fields `fig`, `scene3D` and `screen`, and for
`fig.scene`. It supports `isopen`, `close` and `wait`.
"""
struct RemoteWindow
    viewer::Viewer3D
end

function Base.getproperty(w::RemoteWindow, name::Symbol)
    name === :scene && return w
    error("The field `$name` of the window is not supported by KiteViewersClient.")
end

Base.isopen(kv::Viewer3D) = getfield(kv, :mirrors)[:window_open].observable[]
Base.isopen(w::RemoteWindow) = isopen(getfield(w, :viewer))
close(w::RemoteWindow) = close(getfield(w, :viewer))
wait(w::RemoteWindow) = wait(getfield(w, :viewer))

"""
    close(kv::Viewer3D)

Close the window of the viewer and those opened by [`show_table`](@ref).
"""
close(kv::Viewer3D) =
    _is_running(getfield(kv, :process)) ? _call(kv, :close_viewer) : nothing

"""
    wait(kv::Viewer3D)

Block until the window of the viewer is closed. Needed at the end of a script, because the
window closes when the script ends.
"""
function wait(kv::Viewer3D)
    while isopen(kv)
        sleep(0.05)
    end
end

const _WIDGETS = (:btn_RESET, :btn_ZOOM_in, :btn_ZOOM_out, :btn_PLAY, :btn_AUTO,
                  :btn_PARKING, :btn_STOP, :btn_OK, :menu, :menu_rel_tol,
                  :menu_time_lapse, :menu_project, :t_sim, :sw)
const _NUMBERS = (:step, :mod_text, :energy, :show_kite)

Base.propertynames(::Viewer3D) =
    (:set, :stop, :fig, :scene3D, :screen, _WIDGETS..., _NUMBERS...)

function Base.getproperty(kv::Viewer3D, name::Symbol)
    mirrors = getfield(kv, :mirrors)
    name === :stop && return mirrors[:stop].observable[]::Bool
    name === :set && return getfield(kv, :set)
    name in (:fig, :scene3D, :screen) && return RemoteWindow(kv)
    if name in _WIDGETS   # `nothing` for the menus if the viewer was created without them
        prefix = "$name."
        return any(key -> startswith(String(key), prefix), keys(mirrors)) ?
               RemoteWidget(kv, name) : nothing
    end
    return _call(kv, :get_field, name)
end

function Base.setproperty!(kv::Viewer3D, name::Symbol, value)
    if name === :stop
        mirror = getfield(kv, :mirrors)[:stop]
        mirror.known = mirror.observable[] = value
    elseif !(name in _NUMBERS)
        error("The field `$name` of a Viewer3D cannot be changed by KiteViewersClient.")
    end
    _call(kv, :set_field, name, value)
    return value
end

# ── The functions of KiteViewers ────────────────────────────────────────────

for (name, signature) in (
        :clear_viewer => "kv; stop_=true", :stop => "kv", :pause => "kv",
        :set_status => "kv, status_text", :set_title! => "kv, title",
        :save_png => "kv; filename=\"video\", index=1", :init_segments => "kv, definition")
    @eval begin
        @doc """
            $($(string(name)))($($signature))

        The function `$($(string(name)))` of KiteViewers, executed in the worker process.
        """
        $name(kv::AKV, args...; kwargs...) = _api(kv, $(QuoteNode(name)), args...; kwargs...)
    end
end

for (name, signature) in (
        :update_system => "kv, state; scale=1.0, kite_scale=1.0, frame=KA, wind",
        :update_segments! => "kv, state; scale=1.0, kite_scale=1.0",
        :update_status_text! => "kv, state; height=state.Z[end], wind")
    @eval begin
        @doc """
            $($(string(name)))($($signature))

        The function `$($(string(name)))` of KiteViewers, executed in the worker process. It
        only waits for the update before, so an error is thrown by the next call.
        """
        $name(kv::AKV, state::SysState; kwargs...) =
            _update(kv, $(QuoteNode(name)), state; kwargs...)
    end
end

"""
    show_table(title, rows)

The function `show_table` of KiteViewers, executed in the worker process: open a window that
shows `rows`, a vector of pairs of a label and a text.
"""
function show_table(title, rows)
    rows = [String(label) => String(value) for (label, value) in rows]
    _, changes = _call(_process(), :api0, :show_table, String(title), rows)
    kv = _VIEWER[]
    kv === nothing || _apply!(kv, changes)
    return nothing
end

for name in (:bring_viewer_to_front, :reactivate_host_app)
    @eval begin
        @doc """
            $($(string(name)))()

        The function `$($(string(name)))` of KiteViewers, executed in the worker process.
        """
        function $name()
            kv = _VIEWER[]
            kv === nothing || !_is_running(getfield(kv, :process)) ||
                _call(kv, :api0, $(QuoteNode(name)))
            return nothing
        end
    end
end

end
