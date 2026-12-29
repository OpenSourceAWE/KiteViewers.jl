# http example
using HTTP, JSON3, KiteUtils

url = "http://localhost:8080"

function init()
    response = HTTP.get(url*"/init"; status_exception=false)
    if response.status == 200
        return JSON3.read(response.body)
    else
        return nothing
    end
end

function get_sys_state_dict()
    response = HTTP.get(url*"/sys_state"; status_exception=false)
    if response.status == 200
        return JSON3.read(response.body)
    else
        return nothing
    end
end

# Fill the fields of the message by their name. Fields that are missing in the message keep their
# default value, and fields that SysState does not have are ignored.
function sys_state_dict2struct(sys_state_dict)
    state = SysState(length(sys_state_dict.Z))
    for (name, value) in pairs(sys_state_dict)
        if hasproperty(state, name) && !isnothing(value)
            field = getproperty(state, name)
            if field isa AbstractVector
                field .= value
            else
                setproperty!(state, name, value)
            end
        end
    end
    return state
end

function get_sys_state()
    response = HTTP.get(url*"/sys_state"; status_exception=false)
    if response.status == 200
        return sys_state_dict2struct(JSON3.read(response.body))
    else
        return nothing
    end
end

function show_messages()
    started = false
    last_time = 0.0
    while isnothing(get_sys_state())
        println("Waiting for start of simulation!")
        sleep(1)
    end

    while true
        ss = get_sys_state()
        if isnothing(ss)
            println("Simulation ended!")
            break
        end
        if ss.time > 0.0
            if !started
                println("Simulation started!")
                started = true
            end
            if ss.time != last_time
                println("time: ", round(ss.time, digits=2))
                if ss.time - last_time > 0.051
                    println("time step: ", round(ss.time - last_time, digits=2))
                end
                last_time = ss.time
            end
        end
        sleep(0.02)
    end
end

show_messages()

