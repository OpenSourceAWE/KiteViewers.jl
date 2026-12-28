using Pkg
if ! ("KiteModels" ∈ keys(Pkg.project().dependencies))
    Pkg.activate("examples")
end

using KiteModels, KiteUtils

# Records the log `data/parking_4p.arrow`, which `test/test_parking.jl` replays, so that the tests
# don't depend on KiteModels. Must be run from the repository root.

set = load_settings("system.yaml")
set.rel_tol = 0.0001
set.abs_tol = 0.00006
kcu::KCU = KCU(set)
kps4::KPS4 = KPS4(kcu)

dt::Float64 = 0.05
STEPS = 400

"""
    record(kps4, integrator, steps)

Simulate `steps` steps of a parked kite with a constant depower setting and return the logger.
"""
function record(kps4, integrator, steps)
    logger = Logger(set.segments + 5, steps)
    for _ in 1:steps
        set_depower_steering(kps4.kcu, 0.25, 0.0)
        KiteModels.next_step!(kps4, integrator; set_speed=0, dt=dt)
        log!(logger, SysState(kps4))
    end
    logger
end

set_data_path("data")
integrator = KiteModels.init!(kps4; delta=0, stiffness_factor=0.5, prn=false)
save_log(record(kps4, integrator, STEPS), "parking_4p"; path="data")
nothing
