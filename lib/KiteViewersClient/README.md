# KiteViewersClient

The 3D viewer of KiteViewers, executed in a separate Julia process.

This package does not load Makie: it starts a worker process that loads KiteViewers, and
sends it the states to show. This has two advantages:

- The simulation does not wait for the drawing. `update_system` only waits if the update
  before is not finished yet.
- Loading Makie invalidates precompiled code of some packages, above all ModelingToolkit,
  which SymbolicAWEModels uses; see
  [MakieControlPlotsClient](https://github.com/OpenSourceAWE/MakieControlPlots.jl/tree/main/lib/MakieControlPlotsClient)
  for the numbers. With KiteModels, we did not see this effect.

## Installation

```julia
using Pkg
Pkg.add("KiteViewersClient")
```

Then create the environment of the worker, once per Julia version. This takes several
minutes:

```julia
using KiteViewersClient
install_worker()
```

To use a checkout of the repository instead, run `bin/install` in it and add the package
with `Pkg.develop(path="KiteViewers.jl/lib/KiteViewersClient")`. The worker then uses the
environment of the checkout, and `install_worker()` is not needed.

## Usage

Replace `using KiteViewers` by `using KiteViewersClient`:

```julia
using KiteViewersClient
start_worker()          # optional: load Makie in the background now

viewer = Viewer3D(true)
on(viewer.btn_STOP.clicks) do _
    println("STOP was clicked")
end
state = demo_state_4p(7)
update_system(viewer, state; kite_scale=0.25)
wait(viewer)            # in a script: the window closes when the script ends
```

If your code uses names like `KiteViewers.update_system` or `KiteViewers.running`, add the
line `const KiteViewers = KiteViewersClient`.

- All exported functions of KiteViewers are available with the same arguments, and
  KiteUtils and KiteGeometry are reexported.
- The buttons, the menus, the text box and the toggle `sw` are observables as in
  KiteViewers, e.g. `viewer.btn_PLAY.clicks`, `viewer.menu.selection` or
  `viewer.t_sim.stored_string`. `viewer.stop`, `KiteViewersClient.status`, `running` and
  `plot_file` can be read and set.
- `isopen(viewer)` and `close(viewer)` do what their name says; `viewer.screen` and
  `viewer.fig.scene` can be used instead of `viewer`.
- `start_worker(; project)` uses another environment for the worker. It must contain
  KiteViewers 0.8 or newer.
- `stop_worker()` stops the worker and closes the window.

## Examples

In a checkout of the repository, run `bin/install` once, then

```bash
bin/run_client
```

This starts Julia with the client. Type `menu()` to choose one of the examples in the
folder `examples` of the repository. They are the scripts of KiteViewers, but run with the
client.

## Limitations

- Makie itself is not available: `viewer.fig`, `viewer.scene3D` and `viewer.screen` only
  support `isopen`, `close` and `wait`, and only the attributes of the widgets that
  are mentioned above are supported. The example `autopilot.jl` of KiteControllers uses
  more and does not work yet.
- An error in `update_system`, `update_segments!` or `update_status_text!` is thrown by the
  next call.
- A new viewer replaces the one before, which can no longer be used.
- If the worker process ends, `isopen(viewer)` is `false` and `viewer.stop` is `true`.
- Do not load KiteViewers in the same process: the names clash.

## Tests

```bash
julia --project=lib/KiteViewersClient -e 'using Pkg; Pkg.test()'
```

`test/test-client.jl` uses a stand-in for KiteViewers and needs no display.
`test/test-window.jl` opens a window, so it needs a display or `xvfb-run`.

## Maintainer

Uwe Fechner ([ufechner7](https://github.com/ufechner7))
