-- Synchronized encounter timing belongs to gameplay; the HUD only observes ticks.
OnInit.global('BossThreat', function(Require)
    Require('TimerQueue')
    BossThreat = {}
    local active = setmetatable({}, {__mode = 'k'})
    local observers = {}
    local invoke = Debug and Debug.try or function(callback, ...) callback(...) end
    local PERIOD = 0.1

    function BossThreat.onTick(callback)
        for i = 1, #observers do if observers[i] == callback then return false end end
        observers[#observers + 1] = callback
        return true
    end

    function BossThreat.stop(boss)
        local state = active[boss]
        if not state then return end
        active[boss] = nil
        if state.callback then TimerQueue:disableCallback(state.callback) end
    end

    local function tick(boss, state)
        if active[boss] ~= state then return end
        state.callback = nil
        if boss.unit ~= state.unit or not UnitAlive(state.unit) or not boss.target then
            active[boss], boss.threat = nil, 100
            return
        end
        boss.threat = boss.threat - 1
        boss.time = boss.time + PERIOD
        for i = 1, #observers do invoke(observers[i], boss) end
        if active[boss] ~= state then return end
        if boss.threat <= 0 then
            boss:switch_target(nil, 1.)
            boss.threat = 100
        end
        if active[boss] ~= state then return end
        if boss.target and UnitAlive(state.unit) then
            state.callback = TimerQueue:callDelayed(PERIOD, tick, boss, state)
        else
            active[boss], boss.threat = nil, 100
        end
    end

    function BossThreat.start(boss)
        local state = active[boss]
        if state and state.unit == boss.unit then return false end
        if not boss.target or not UnitAlive(boss.unit) then return false end
        BossThreat.stop(boss)
        state = {unit = boss.unit}
        active[boss] = state
        tick(boss, state) -- Retain the immediate first tick of the former HUD loop.
        return true
    end
end)
