# Included into `Main` of the worker process, which has KiteViewers loaded. The client
# process calls these functions; see `_call` in KiteViewersClient.jl.
module ViewerWorker

import KiteViewers as KV
using KiteViewers: on

const VIEWER = Ref{Union{Nothing, KV.Viewer3D}}(nothing)
# The observables that the client mirrors: those of the module and those of the widgets
const MIRRORED = Dict{Symbol, Any}()
# The attributes of the widgets of a `Viewer3D` that are mirrored; `menu` etc. are `nothing`
# without `menus=true`
const WIDGETS = [
    [name => (:clicks,) for name in (:btn_RESET, :btn_ZOOM_in, :btn_ZOOM_out, :btn_PLAY,
                                     :btn_AUTO, :btn_PARKING, :btn_STOP, :btn_OK)]
    [name => (:options, :selection, :i_selected)
     for name in (:menu, :menu_rel_tol, :menu_time_lapse, :menu_project)]
    :t_sim => (:stored_string, :displayed_string)
    :sw => (:active,)
]
const GLOBALS = (:status, :running, :plot_file)

# ── Changes the client has not seen yet ─────────────────────────────────────
#
# A change is `(number, key, value)`. The client gets the changes with the replies and from
# `next_changes`; the number tells it which of two values of the same key is newer.

const CHANGES = Tuple{Int, Symbol, Any}[]
const CHANGED = Threads.Condition()
const LAST_NUMBER = Ref(0)
const LAST_STOP = Ref(true)

function add_change!(key, value)
    @lock CHANGED begin
        push!(CHANGES, (LAST_NUMBER[] += 1, key, value))
        notify(CHANGED)
    end
end

# `stop` is a plain field, so its changes are only found by looking
function check_stop!()
    kv = VIEWER[]
    kv === nothing && return
    if kv.stop != LAST_STOP[]
        LAST_STOP[] = kv.stop
        add_change!(:stop, kv.stop)
    end
end

function take_changes!()
    check_stop!()
    @lock CHANGED begin
        changes = copy(CHANGES)
        empty!(CHANGES)
        return changes
    end
end

# Wait for changes that the user made in the window
function next_changes()
    @lock CHANGED while isempty(CHANGES)
        wait(CHANGED)
    end
    return take_changes!()
end

plain(x::Union{Number, Nothing, Symbol}) = x
plain(x::AbstractString) = String(x)
plain(x::Union{Tuple, AbstractArray}) = map(plain, x)
plain(x) = string(x)

function mirror!(key, observable, kv=nothing)
    MIRRORED[key] = observable
    on(observable) do value
        # ignore the widgets of an older viewer
        kv === nothing || kv === VIEWER[] || return
        check_stop!()   # the listeners of the client see the new value of `stop`
        add_change!(key, plain(value))
    end
    return nothing
end

# ── Calls of the client ─────────────────────────────────────────────────────

const FIRST_VIEWER = Ref(true)

function create(set, show_kite, autolabel, kwargs)
    kv = KV.Viewer3D(settings(set), show_kite, autolabel; kwargs...)
    if FIRST_VIEWER[]
        FIRST_VIEWER[] = false
        foreach(name -> mirror!(name, getglobal(KV, name)), GLOBALS)
    end
    filter!(((key, _),) -> key in GLOBALS, MIRRORED)
    for (name, attributes) in WIDGETS
        widget = getfield(kv, name)
        widget === nothing && continue
        for attribute in attributes
            mirror!(Symbol(name, '.', attribute), getproperty(widget, attribute), kv)
        end
    end
    mirror!(:window_open, kv.fig.scene.events.window_open, kv)
    VIEWER[] = kv
    LAST_STOP[] = kv.stop
    @lock CHANGED empty!(CHANGES)
    values = Dict{Symbol, Any}(key => plain(obs[]) for (key, obs) in MIRRORED)
    values[:stop] = kv.stop
    values[:window_open] = isopen(kv.screen)
    return values
end

set_observable(key, value) = (MIRRORED[key][] = value; nothing)

function set_field(name, value)
    setproperty!(VIEWER[], name, value)
    return nothing
end

function get_field(name)
    value = getproperty(VIEWER[], name)
    value isa Union{Number, AbstractString, Nothing} && return plain(value)
    error("The field `$name` of a Viewer3D cannot be read by KiteViewersClient.")
end

close_viewer() = (close(VIEWER[]); nothing)

# A function of KiteViewers with the viewer as first argument
function api(name, args, kwargs)
    getglobal(KV, name)(VIEWER[], map(decode, args)...;
                        (name => decode(value) for (name, value) in kwargs)...)
    return nothing
end

# A function of KiteViewers without a viewer
api0(name, args...) = (getglobal(KV, name)(args...); nothing)

# Relative paths refer to the working directory of the client, e.g. the folder `video`
function reply(f, dir, args...)
    cd(dir)
    value = f(args...)
    return (value, take_changes!())
end

# ── Values of the types of KiteUtils and KiteGeometry ───────────────────────
#
# They are not sent directly, because the client may use other versions of the packages.

decode(x) = x
decode(x::Tuple{Symbol, Any}) = decode(Val(x[1]), x[2])
decode(::Val{:frame}, name) = getglobal(KV.KiteUtils, name)
decode(::Val{:definition}, json) = KV.KiteGeometry.from_json(json; strict=false)

# The state that `update` fills, and the names and lengths of the fields that it gets
const STATE = Ref{Any}(nothing)
const LAYOUT = Pair{Symbol, Int}[]

function set_layout(parameters, layout)
    names = [var.name for var in Base.unwrap_unionall(KV.KiteUtils.SysState).parameters]
    STATE[] = KV.KiteUtils.SysState{(parameters[name] for name in names)...}()
    append!(empty!(LAYOUT), layout)
    return nothing
end

# `numbers` are the values of all fields, in the order of the layout
function update(name, numbers, kwargs)
    unpack!(STATE[], numbers)
    api(name, (STATE[],), kwargs)
end

function unpack!(state, numbers)
    i = 0
    for (name, n) in LAYOUT
        if hasfield(typeof(state), name)
            field = getfield(state, name)
            if field isa AbstractArray
                copyto!(field, 1, numbers, i + 1, min(n, length(field)))
            else
                setfield!(state, name, convert(typeof(field), numbers[i + 1]))
            end
        end
        i += n
    end
    return nothing
end

settings(fields) = fill_fields!(KV.KiteUtils.Settings(), fields)

function fill_fields!(x, fields)
    for (name, value) in fields
        # `setfield!`, because `setproperty!` of the settings does not accept derived values
        hasfield(typeof(x), name) &&
            setfield!(x, name, convert(fieldtype(typeof(x), name), value))
    end
    return x
end

end
