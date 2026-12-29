# Changelog

## Unreleased
### Fixed
- the STOP button ends the simulation in the examples `reelout_1p.jl`, `reelout_4p.jl`, `steering_4p.jl` and
  `depower_simple.jl`; the performance plot then shows the simulated part only
- RUN starts the simulation of `depower_simple.jl` again after it has ended
- `park_v3.jl` no longer prints a warning about the efficiency of the pulleys

## KiteViewers v0.8.1 - 2026-12-29
### Added
- the package `KiteViewersClient` in `lib/KiteViewersClient`: the 3D viewer, executed in a separate Julia process.
  Makie is not loaded in the process of the user, and drawing does not slow down the simulation. The buttons and menus
  work as before. `bin/run_client` starts Julia with it and defines `menu()`, which runs the examples with the client.
- `show_table(title, rows)` opens a window with labels and values, e.g. the statistics of a flight
- `close(viewer)` closes the window of the viewer and the tables

## KiteViewers v0.8.0 - 2026-12-29
### Changed
- BREAKING: `init_segments` takes a KiteGeometry `SystemDefinition` in place of a segment matrix;
  a segment is drawn as tether, wing or bridle from the definition's tethers, spanwise stations
  and canopy faces. `load_segments`, `SegmentType`/`TETHER`/`BRIDLE`/`WING` and
  `data/v3_segments.csv` are gone; `examples/park_v3.jl` draws the V3 kite from the structure
  document KiteGeometry ships for it.
- BREAKING: the `Viewer3D` field `seg_topology` is now `definition`.
- `init_segments` draws the canopy faces of a definition as a white surface.
- `KiteGeometry` 0.8.4 is a dependency and is reexported beside `KiteUtils`. `Point` stays
  GeometryBasics' one; KiteGeometry's is `KiteGeometry.Point`. If KiteModels is loaded, too, `Point`
  alone is ambiguous: write `KiteGeometry.Point` or `GeometryBasics.Point`.
- Each axis of the coordinate system ends in one cone instead of a stack of cylinders, which
  needs `GeometryBasics` 0.5.8.
- Every sphere the viewer draws has 242 faces instead of 1058.

## KiteViewers v0.7.3 - 2026-12-29
### Changed
- The status text shows the heading and the course from -180° to 180° instead of from 0° to 360°. The heading of a
  parked kite now moves around 0° and no longer jumps between 0° and 359°. The state itself is not changed.
- The examples and tests need KiteModels 0.15 and KiteUtils 0.15, and the default manifests are updated. The package
  itself still works with KiteUtils 0.13 to 0.15.
- `examples/park_v3.jl` loads the attitude of its log in the KA frame. The new `data/README.md` says which angles of
  this old log differ from the current convention.

### Fixed
- `examples/show_messages.jl` failed, because it created the `SysState` from a list of 35 values in a fixed order. It
  now fills the fields by name, and reports the end of the simulation instead of stopping with an error.

## KiteViewers v0.7.2 - 2026-12-28
### Changed
- KiteUtils 0.15 is allowed next to 0.13 and 0.14. The viewer shows the heading and the course of the state it is
  given: with a state that follows the convention of KiteUtils 0.15 they are positive to the right, seen from the
  ground station.

## KiteViewers v0.7.1 - 2026-12-27
### Added
- experimental support for Julia 1.14 (compat bounds, `Manifest-v1.14.toml.default`, `bin/install`,
  `bin/release` and a CI job that may fail without failing the workflow)
- `bin/update_default_manifests` updates the packages under each supported Julia version, runs the
  tests, and commits the new default manifests if they pass. It replaces
  `examples/update_manifest.jl`, which did not work any more

### Changed
- KiteUtils 0.14 is allowed next to 0.13.
- `bin/install` without parameters asks nothing and uses the active Julia version. The new option
  `-i` lets you install or select a Julia version, also from juliaup channels like `1.14+opt` or
  `release`, add the alias `jl`, install Revise, precompile the tests and the docs, and run the
  tests. Changed manifests are backed up (`*.bak`), and steps that fail stop the script. The option
  `--update` was removed; use `bin/update_default_manifests`

### Removed
- support for Julia 1.12 (compat bounds, default manifest, `bin/install` and `bin/release`); Julia
  1.13 or newer is required

## KiteViewers v0.7.0 - 2026-10-11
### Added
- function `set_title!(kv::Viewer3D, title)`, setting the title of the viewer window; the tests use
  it to show the name of the running test set in the window title
- test `test/test_frames.jl`, checking for five attitudes that a `KS` orientation passed with
  `frame=KS` is drawn the same way round as the equivalent `KA` one
- test `test/test_viewer.jl`, covering the three-line kite, the status text, the buttons,
  `pause`, `clear_viewer`, `save_png`, `install_examples`, the viewer with menus and the
  segment topology API; the code coverage rises from 49% to about 99%

### Changed
- BREAKING: `update_system` takes `frame::FrameConvention=KA` in place of `ned`. It says
  which convention `state.orient` is in: `KA` for a log written by KiteUtils 0.13 or
  later, `KS` for an older one. The kite is drawn the same way round either way.
  `ned=false` meant "already in the viewer convention" and has no successor; the demo
  states it was used with now store `KA`, so those calls just drop the keyword.
- compat bound on KiteUtils raised to `0.13`.
- requires KiteModels 0.12 (for the tests and examples), which writes `KA` orientations to
  `SysState`
- support Julia 1.12 and 1.13 only, as KiteUtils 0.13 and the WinchModels and AtmosphericModels
  releases that accept it do: `julia` compat `"1.12, 1.13"`, `Manifest-v1.11.toml.default`
  is removed and `Manifest-v1.13.toml.default` added, `bin/install` offers Julia 1.12 and 1.13
  (the default is 1.13 if it is the active juliaup channel), `bin/release` checks the manifests
  of Julia 1.12 and 1.13, and the README and the docs no longer mention Julia 1.11
- `bin/install` takes the options `-y`/`--yes` (no Julia version menu, use the `julia` on the
  `PATH`), `-u`/`--update` (update the live manifests, leaving the `.default` files untouched)
  and `-h`/`--help`. It now calls the chosen Julia as `julia +<channel>` instead of running
  `juliaup default`, no longer appends an alias to `~/.bashrc`, and no longer deletes all
  manifests and re-resolves when a resolve fails
- the package diagram in the docs is updated from KiteUtils.jl
- the tests have their own `test/Project.toml` (a workspace project) instead of the
  `[extras]`/`[targets]` test target, and every test script activates it, so
  `include("test/runtests.jl")` works in a plain REPL; `TestEnv` is no longer needed. CI runs
  `julia --project=test test/runtests.jl`

### Fixed
- `examples/park_v3.jl` declares `dt::Float64`, as the other examples do. When run from the
  menu, its untyped global `dt` made every later example fail with
  `cannot set type for global Main.dt`
- `bin/install -y` printed the Julia version menu and exited with status 1
- calling `init_segments` a second time on the same viewer kept the wing and point layers of the
  first call on screen; they are now removed
- `include("test/runtests.jl")` from the repo root changed the working directory to the parent
  folder of the repo

## KiteViewers v0.6.0 - 2026-08-13
### Added
- `bin/release`, posting release notes to GitHub issue #13 to trigger JuliaRegistrator; checks
  that both `Manifest-v1.11.toml` and `Manifest-v1.12.toml` match their `.default` counterparts
  and that the `Project.toml`/`CHANGELOG.md` versions agree before prompting to release
- example `menus_4p.jl`
- example `park_v3.jl`, replaying a V3 kite log against an arbitrary point/segment topology
  (tether/bridle/wing, thick/thin, yellow/black); new functions `init_segments`, `load_segments`,
  `update_segments!`, `update_status_text!`, and the `SegmentType` enum
- `kite_scale` keyword of `update_segments!`, enlarging bridle and wing about the end of the main
  tether so the kite stays visible next to a long tether
- main tether of a segment topology drawn half as thick, with a bead on each sub-segment
  endpoint so its segmentation stays readable
- `data/v3_segments.csv` (the V3 kite's 44-point topology) and `data/tmp_parking.arrow` (the
  sample parking log), the two inputs `park_v3.jl` needs; it requires neither KiteModels nor
  SymbolicAWEModels
- `Viewer3D` fields `seg_topology`, `wing_positions`, `wing_markersizes`, `wing_rotation` and
  `point_positions`, backing the segment-topology rendering; all `nothing` until `init_segments` is called
- `workflow_dispatch` trigger of the CI workflow
- `park_v3` entry in the interactive `menu()`
### Changed
- BREAKING: update KiteUtils to 0.11.13 (needed to read the newer `Qw/Qx/Qy/Qz` log format)
- render at `px_per_unit=2` by default (supersampled), smoothing the thin tether/segment
  cylinders; configurable via the new `Viewer3D(...; px_per_unit)` keyword
- replaced ControlPlots with MakieControlPlots in the examples project and the examples;
  `plt.savefig(name)` becomes `savefig(name)`, which exports the figure last displayed (so it
  must follow `display(p)`) and writes into `output/`. The examples project therefore needs
  Julia 1.11+ and GLMakie 0.12+; `install_examples()` installs MakieControlPlots too
- `bin/run_julia` forwards its arguments to julia, with and without a system image

## KiteViewers v 0.5.2 2026-03-15
### Changes
- fix startup artifact, zoom is now correct from the beginning
- fix examples
- update `install` script

## KiteViewers v0.5.1 - 2026-03-01
### Changes
- now tested on MacOS, adjusted text position and font for MacOS
- fix JETLS warnings

### Added
- function bring_viewer_to_front(); Mac only, does nothing otherwise
- function reactivate_host_app();   Mac only, does nothing otherwise

## KiteViewers v0.5.0 - 2026-02-12
### Changes
- BREAKING: update KiteUtils to 1.11.2
- use a workspace "examples" instead of TestEnv -> min Julia version now 1.11
- update examples
- bump GLMakie to 0.13
- update README.md
- update CI.yml
- update script `update_manifest.jl`
### Added
- add Manifest-v1.11.toml.default
- add Manifest-v1.12.toml.default

## KiteViewers v0.4.24 - 2025-01-06
### Changed
- bump GLMakie to 0.11
- bump GeometryBasic to 0.5

## KiteViewers v0.4.23 - 2025-05-05
### Changed
- bumped KiteUtils to `1.10.5`
- bumped KiteModels to `0.7.3`
- adapted the code to be able to process the new arrays in SysState

## KiteViewers v0.4.22 - 2025-04-20
### Changed
- update KiteUtils to `1.10.2`
- removed example `basic_4p_3lines.jl`

## KiteViewers v0.4.21 - 2024-11-17
### Fixed
- fix display of kite in `KPS_3L` model
- make `menu()` work
### Changed
- reexport `KiteUtils`
- automatically execute `using KiteViewers` when starting Julia with `./bin/run_julia`
- improved the script `bin/install`

## KiteViewers v0.4.20 - 2024-11-09
### Fixed
- fix display of kite in one point model
- fix function `save_png(viewer)`; it uses the folder `video` as output now
### Changed
- now v_wind_200m and v_wind_kite are displayed as default
- update_system has now the optional parameter wind=[:v_wind_gnd, :v_wind_200m, :v_wind_kite]
- the orientation of the one point kite is now converted by default
- rename `reelout.jl` to `reelout_4p.jl`
- improve installation instructions
### Added
- add function `install_examples()`
- add example `reelout_1p.jl`

## KiteViewers v0.4.19 - 2024-10-20
### Changed
- bump KiteUtils to 0.8.2
- add param `ned=true` to function `update_system()`; with this parameter
  the orientation is automatically converted from **NED** to **viewer** reference frame
- fix the example `basic_4p.jl`

## KiteViewers v0.4.18 - 2024-10-16
### Changed
- bump KiteUtils to 0.8

## KiteViewers v0.4.17 - 2024-08-25
### Changed
- replaced Plots with ControlPlots in Project.toml and the examples
- deleted obsolete files, e.g. plots.jl
- fix examples
### Added
- add support for 3-line kite
- add WAIVER from Delft University to README.md
- add menu.jl
### Fixed
- fix tests

## KiteViewers v0.4.16 - 2024-07-28
- bugfix in function clear_viewer(), rename parameter `stop` to `stop_`

## KiteViewers v0.4.15 - 2024-07-28
### Changed
- add optional, boolean parameter `stop` to the function clear_viewer()
- update KiteUtils to 0.7
- add example show_messages.jl that receives html messages
- fix the older examples

## KiteViewers v0.4.14 - 2024-07-15
### Changed
- upgrade to GLMakie 0.10
- improve example reelout.jl

## KiteViewers v0.4.13 - 2024-07-08
### Changed
- fix pre-compilation on Ubuntu 24.04
- replace `test_sterring.jl` with `test_parking.jl`
- fix tests
- smaller font size on Windows

## KiteViewers v0.4.12 - 2024-04-30
### Added
- add menu_project for loading, saving and editing projects

## KiteViewers v0.4.11 - 2024-04-05
### Added
- add menu time_lapse for changing the simulation/ replay speed
- add field `mod_text` to Viewer3D; it defines the quotient of the update rate and the text update rate
- add textbox `t_sim` to enter the simulation time

## KiteViewers v0.4.10 - 2024-03-30
### Fixed
- fixed bug that caused problems with displaying tethers with more than 6 segments

### Added
- the function Viewer3D() has now the optional parameter `menus=true`, if passed it shows the menus, otherwise not



