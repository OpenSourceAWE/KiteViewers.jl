# KiteViewers
[![Build Status](https://github.com/OpenSourceAWE/KiteViewers.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/OpenSourceAWE/KiteViewers.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Coverage](https://codecov.io/gh/OpenSourceAWE/KiteViewers.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/OpenSourceAWE/KiteViewers.jl)
[![Stable Docs](https://img.shields.io/badge/docs-stable-blue.svg)](https://opensourceawe.github.io/KiteViewers.jl/stable)
[![Dev Docs](https://img.shields.io/badge/docs-dev-blue.svg)](https://opensourceawe.github.io/KiteViewers.jl/dev)

This package provides different kind of 2D and 3D viewers for kite power system.

It is part of Julia Kite Power Tools, which consist of the following packages:
<p align="center"><img src="./docs/kite_power_tools.png" width="500" /></p>

## What to install
If you want to run simulations and see the results in 3D, please install the package [KiteControllers](https://github.com/OpenSourceAWE/KiteControllers.jl). If you just want to replay log files
or implement a real-time viewer for a system outside of Julia this package will be sufficient.

## Installation
Download and install [Julia 1.13](https://ufechner7.github.io/2026/10/24/installing-julia-1.13-and-vscode.html) or 1.14 (experimental), if you haven't already.

If you don't have a project yet, create one with:

```bash
mkdir MyProject
cd MyProject
julia --project="."
```

and then add the package `KiteViewers` to your project by executing:

```julia
using Pkg
pkg"add KiteViewers"
``` 

at the Julia prompt.

You can install the examples with:

```julia
using KiteViewers
KiteViewers.install_examples()
```

and get a menu with the examples by typing:

```julia
menu()
```

You can run the unit tests with the command:

```julia
using Pkg
pkg"test KiteViewers"
```

This package should work on Linux, Windows and Mac. If you find a bug, please file an issue.

## Installation from git (for package developers)
First, fork this repository using the "Fork" button on the top of the website. Then, clone
your fork, e.g.:

```bash
git clone https://github.com/USERNAME/KiteViewers.jl
```

where you have to replace USERNAME with your github user name.
Then, run the installation script:

```bash
cd KiteViewers.jl
bin/install -i
```

It lets you install or select a supported Julia version and add the alias `jl` for `bin/run_julia`.
Without the option `-i`, the script asks nothing and uses the active Julia version. It installs the
tested package versions; one manifest is used for the package, the tests, the examples and the docs.
The optimized build of Julia 1.14, the juliaup channel `1.14+opt`, is supported, too.

To launch Julia, type:

```bash
./bin/run_julia
```

If you did not let the install script add the alias, add this line to your `.bashrc` file for more
comfort:

```bash
alias jl='./bin/run_julia'
```

Then you can launch Julia, using the `run_julia` script just by typing `jl`.

## Viewer in a separate process
The package [KiteViewersClient](lib/KiteViewersClient/README.md) in the folder `lib` offers the same viewer, but runs it in
a separate Julia process. Your simulation then does not load Makie and does not wait for the drawing.

## Exported types

```julia
Viewer3D
AbstractKiteViewer
AKV
```

AKV is just the short form of AbstractKiteViewer, Viewer3D the first implementation of it.

Usage:

```julia
show_kite=true
viewer=Viewer3D(show_kite)
```

## Exported functions

```julia
clear_viewer(kv::AKV; stop_=true)
update_system(kv::AKV, state::SysState; scale=1.0, kite_scale=3.5)
save_png(kv::AKV; filename="video", index = 1)
stop(kv::AKV)
set_status(kv::AKV, status_text)
set_title!(kv::Viewer3D, title)
show_table(title, rows)
close(kv::Viewer3D)
```

## Examples

```julia
using KiteViewers
viewer=Viewer3D(true);
```

After some time a window with the 3D view of a kite power system should pop up.
If you keep the window open and execute the following code:

```julia
using KiteUtils
segments=6
state=demo_state(segments+1)
update_system(viewer, state)
```

you should see a kite on a tether.
<p align="center"><img src="./kite_1p.png" width="500" /></p>

The same example, but using the 4 point kite model:

```julia
using KiteViewers, KiteUtils
viewer=Viewer3D(true);
segments=6
state=demo_state_4p(segments+1)
update_system(viewer, state, kite_scale=0.25)
```
<p align="center"><img src="./kite_4p.png" width="500" /></p>

You can find more examples in the folder examples.

## Advanced usage
For more examples see: [KiteControllers](https://github.com/OpenSourceAWE/KiteControllers.jl)

## License
This project is licensed under the MIT License. Please see the below WAIVER in association with the license.

## WAIVER
Technische Universiteit Delft hereby disclaims all copyright interest in the package “KiteViewers.jl” (viewers for airborne wind energy systems) written by the Author(s).

Prof.dr. H.G.C. (Henri) Werij, Dean of Aerospace Engineering

## See also
- [Research Fechner](https://research.tudelft.nl/en/publications/?search=Uwe+Fechner&pageSize=50&ordering=rating&descending=true) for the scientic background of this code
- the packages [KiteModels](https://github.com/OpenSourceAWE/KiteModels.jl) and [WinchModels](https://github.com/aenarete/WinchModels.jl) and [KitePodModels](https://github.com/OpenSourceAWE/KitePodModels.jl) and [AtmosphericModels](https://github.com/OpenSourceAWE/AtmosphericModels.jl)
- The package [RobustKiteControllers](https://github.com/OpenSourceAWE/RobustKiteControllers.jl) which provides path following controllers, but no reel-in control yet.
- the package [KiteUtils](https://github.com/OpenSourceAWE/KiteUtils.jl) and [KiteControllers](https://github.com/OpenSourceAWE/KiteControllers.jl)