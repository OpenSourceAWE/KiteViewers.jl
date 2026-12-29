# Data files

Settings, the 3D models of the kites and the flight log `tmp_parking.arrow` (a parked V3 kite), which
`examples/park_v3.jl` replays.

The log is older than KiteUtils 0.13. Compared with a log of KiteUtils 0.15:

- `azimuth` has the opposite sign.
- `course` is shifted by 180°.
- `heading` is the same: zero towards zenith, positive to the right as seen from the ground station.
- The attitude is given in the KA frame, but the file does not say so. Load it with
  `load_log("tmp_parking"; frame=KA)`.
