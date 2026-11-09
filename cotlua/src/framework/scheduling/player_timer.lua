--[[
    player_timer.lua

    defines more specialized timers for use with spells and other unique situations where stronger
    callback control is required.

    player timers handle trouble when a player leaves or -repicks and will automatically clean up handles.
]]

OnInit.global("PlayerTimer", function(Require)
    Require('TimerQueue')

    local TQ = TimerQueue

    -- A callback may destroy or replace its own timer. The generation binds
    -- each queued task to the schedule that created it, including its epilogue.
    local function is_current(pt, generation)
        return not pt._destroyed and pt._generation == generation
    end

    local function loop_tick(pt, generation)
        if not is_current(pt, generation) then return end
        pt.cb = nil
        local fn = pt.loopFn
        local keep = fn and fn(pt)
        if not is_current(pt, generation) then return end
        if not fn or keep == false then
            if pt.autoDestroy then pt:destroy() end
            return
        end
        pt.cb = TQ:callDelayed(pt.period or 0., loop_tick, pt, generation)
    end

    local function once_tick(pt, generation)
        if not is_current(pt, generation) then return end
        pt.cb = nil
        local fn = pt.onceFn
        if fn then fn(pt) end
        if is_current(pt, generation) and pt.autoDestroy then pt:destroy() end
    end

    ----------------------------------------------------------------
    -- PlayerTimer
    ----------------------------------------------------------------

    ---@class PlayerTimer
    ---@field create fun(): PlayerTimer
    ---@field destroy fun(self: PlayerTimer)
    ---@field after fun(self: PlayerTimer, delay: number, fn: fun(self: PlayerTimer))
    ---@field startLoop fun(self: PlayerTimer, period: number, fn: fun(self: PlayerTimer): boolean|nil)
    ---@field ug group
    ---@field sfx effect
    ---@field curve BezierCurve
    ---@field lfx lightning
    ---@field source unit
    ---@field target unit
    ---@field range number
    ---@field agi number
    ---@field str number
    ---@field int number
    ---@field dur number
    ---@field tag any
    ---@field pid integer
    ---@field uid integer
    ---@field song integer
    ---@field dmg number
    ---@field dot number
    ---@field angle number
    ---@field aoe number
    ---@field x number
    ---@field y number
    ---@field speed number
    ---@field dist number
    ---@field armor number
    ---@field id number
    ---@field infused boolean
    ---@field limitbreak boolean
    ---@field cooldown number
    ---@field time number
    ---@field element number
    ---@field spell number
    ---@field pause boolean
    ---@field index integer
    ---@field flag integer
    ---@field onRemove fun(self: PlayerTimer)|nil
    ---@field cb any            @handle returned by TQ:callDelayed
    ---@field loopFn fun(pt: PlayerTimer)|nil
    ---@field onceFn fun(pt: PlayerTimer)|nil
    ---@field period number|nil
    ---@field _destroyed boolean
    ---@field _generation integer
    ---@field _list TimerList?
    ---@field _list_index integer?
    PlayerTimer = {}
    do
        local thistype = PlayerTimer
        local mt = { __index = thistype }

        ---create a new player timer (not yet in any TimerList)
        ---@return PlayerTimer
        function thistype.create()
            local self = {
                dur = 0.,
                time = 0.,
                dmg = 0.,
                cb = nil,
                loopFn = nil,
                onceFn = nil,
                period = nil,
                autoDestroy = true,
                _destroyed = false,
                _generation = 0,
            }

            setmetatable(self, mt)
            return self
        end

        ---internal: cancel the outstanding callback (if any)
        ---@param self PlayerTimer
        function thistype:_cancelCallback()
            self._generation = self._generation + 1
            if self.cb then
                TQ:disableCallback(self.cb)
                self.cb = nil
            end
        end

        ---destroy this player timer and all resources attached to it
        ---@param self PlayerTimer
        function thistype:destroy()
            if self._destroyed then
                return
            end
            self._destroyed = true

            -- stop any pending timer callback first
            self:_cancelCallback()

            self.loopFn = nil
            self.onceFn = nil
            self.period = nil

            -- Detach first: onRemove may recursively stop the player's other
            -- timers. Leaving this destroyed entry in the list would stall it.
            if self._list then self._list:removeTimer(self) end
            local on_remove = self.onRemove
            self.onRemove = nil
            if on_remove then on_remove(self) end

            if self.ug then
                DestroyGroup(self.ug)
                self.ug = nil
            end

            if self.sfx then
                if type(self.sfx) == "table" then
                    DestroyEffect(self.sfx.effect)
                else
                    DestroyEffect(self.sfx)
                end
                self.sfx = nil
            end

            if self.lfx then
                DestroyLightning(self.lfx)
                self.lfx = nil
            end

            if self.curve then
                self.curve:destroy()
                self.curve = nil
            end

            -- Keep the shared methods available so repeated destroy()/cancel
            -- calls are harmless; the destroyed flag prevents new schedules.
        end

        ---schedule a one-shot callback after `delay` seconds
        ---fn is called as fn(self)
        ---
        ---if a callback is already pending, it is cancelled and replaced
        ---@param self PlayerTimer
        ---@param delay number
        ---@param fn fun(self: PlayerTimer)
        function thistype:after(delay, fn)
            if self._destroyed then
                return
            end

            self:_cancelCallback()

            self.onceFn = fn
            self.loopFn = nil
            self.period = nil

            self.cb = TQ:callDelayed(delay, once_tick, self, self._generation)
        end

        ---start a repeating loop every `period` seconds.
        ---
        ---fn is called as fn(self); if it returns false, the loop stops.
        ---existing pending loop callback (if any) is cancelled.
        ---@param self PlayerTimer
        ---@param period number
        ---@param fn fun(self: PlayerTimer): boolean|nil
        function thistype:startLoop(period, fn)
            if self._destroyed then
                return
            end

            self:_cancelCallback()

            self.loopFn = fn
            self.onceFn = nil
            self.period = period

            self.cb = TQ:callDelayed(period, loop_tick, self, self._generation)
        end
    end

    ----------------------------------------------------------------
    -- TimerList
    ----------------------------------------------------------------

    ---@class TimerList
    ---@field pid integer
    ---@field timers PlayerTimer[]
    ---@field removeTimer fun(self: TimerList, pt: PlayerTimer)
    ---@field get fun(self: TimerList, tag: any, source: unit|nil, target: unit|nil): PlayerTimer|nil
    ---@field has fun(self: TimerList, tag: any, source: unit|nil, target: unit|nil): boolean
    ---@field stopAllTimers fun(self: TimerList, tag: any|nil)
    ---@field add fun(self: TimerList, tag: any|nil): PlayerTimer
    TimerList = {} ---@type TimerList | TimerList[] | PlayerTimer[][]
    do
        local thistype = TimerList
        local mt = { __index = thistype }

        -- lazily create per-player timer lists
        setmetatable(thistype, {
            __index = function(tbl, key)
                local new = {
                    pid = key,
                    timers = {},
                }
                rawset(tbl, key, new)
                setmetatable(new, mt)
                return new
            end
        })

        ---remove a specific PlayerTimer from this list
        ---@param self TimerList
        ---@param pt PlayerTimer
        function thistype:removeTimer(pt)
            if pt._list ~= self then return end
            local timers, index = self.timers, pt._list_index
            local last = timers[#timers]
            timers[index] = last
            timers[#timers] = nil
            if last ~= pt then last._list_index = index end
            pt._list, pt._list_index = nil, nil
        end

        --[[
            returns first timer found.

            `source` and `target` may be omitted if only looking by tag.
        ]]
        ---@param self TimerList
        ---@param tag any
        ---@param source unit|nil
        ---@param target unit|nil
        ---@return PlayerTimer|nil
        function thistype:get(tag, source, target)
            local timers = self.timers
            for i = 1, #timers do
                local pt = timers[i]
                if pt.tag == tag
                    and (not source or pt.source == source)
                    and (not target or pt.target == target)
                then
                    return pt
                end
            end
            return nil
        end

        ---check if any timer with given constraints exists
        ---@param self TimerList
        ---@param tag any
        ---@param source unit|nil
        ---@param target unit|nil
        ---@return boolean
        function thistype:has(tag, source, target)
            return self:get(tag, source, target) ~= nil
        end

        --[[
            stop all timers for this player.

            if `tag` is provided, only timers whose `pt.tag == tag` are destroyed.
        ]]
        ---@param self TimerList
        ---@param tag any|nil
        function thistype:stopAllTimers(tag)
            local timers = self.timers
            local i = 1
            while i <= #timers do
                local pt = timers[i]
                if (not tag) or pt.tag == tag then
                    pt:destroy()
                    -- destroy() swaps from end and shrinks list, so do not inc i
                else
                    i = i + 1
                end
            end
        end

        ---construct and register a new PlayerTimer for this player
        ---@param self TimerList
        ---@param tag any|nil
        ---@return PlayerTimer
        function thistype:add(tag)
            local pt = PlayerTimer.create()
            pt.pid = self.pid
            pt.tag = tag

            local timers = self.timers
            timers[#timers + 1] = pt
            pt._list, pt._list_index = self, #timers

            return pt
        end
    end
end, Debug and Debug.getLine())
