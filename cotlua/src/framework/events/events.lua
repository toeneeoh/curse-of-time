--[[
    events.lua

    A library that defines custom events that can assign functions to units or players
]]

OnInit.final("Events", function()

    -- Callback arrays are immutable during dispatch. Registration/removal copy
    -- only when membership changes, so combat and mouse events allocate no
    -- snapshots and callbacks may safely unregister themselves or one another.
    local function add_action(registry, key, callback)
        if not key then return false end
        local actions = registry[key]
        if actions then
            for i = 1, #actions do if actions[i] == callback then return false end end
        end
        local replacement = {}
        if actions then for i = 1, #actions do replacement[i] = actions[i] end end
        replacement[#replacement + 1] = callback
        registry[key] = replacement
        return true
    end

    local function remove_action(registry, key, callback)
        if not key then return end
        local actions = registry[key]
        if not actions then return end
        if not callback then registry[key] = nil; return end
        for i = 1, #actions do
            if actions[i] == callback then
                if #actions == 1 then registry[key] = nil; return end
                local replacement = {}
                for j = 1, #actions do replacement[j] = actions[j] end
                -- Preserve the existing unordered removal contract between
                -- triggers, while the active trigger retains its original list.
                replacement[i] = replacement[#replacement]
                replacement[#replacement] = nil
                registry[key] = replacement
                return
            end
        end
    end

    -- DebugUtils owns subscriber error isolation and mapped diagnostics.
    local debug_try = Debug.try
    local function note_trigger()
        local metrics = DEV_ENABLED and RuntimeMetrics and RuntimeMetrics.events
        if metrics then metrics.triggers = metrics.triggers + 1 end
        return metrics
    end
    local function dispatch(actions, key, metrics, ...)
        for i = 1, #actions do
            if metrics then metrics.callbacks = metrics.callbacks + 1 end
            debug_try(actions[i], key, ...)
        end
    end

    ---@class EVENT
    ---@field unit_actions table Read-only callback lists; use registration methods to change them.
    ---@field running table
    ---@field has_unit_actions fun(self: EVENT, u: unit): boolean
    EVENT = {}
    do
        local event_list = {}
        local weak_keys = {__mode = 'k'}
        local event_mt = {__index = EVENT}

        function EVENT.create()
            local self = setmetatable({unit_actions = setmetatable({}, weak_keys),
                running = setmetatable({}, weak_keys)}, event_mt)
            event_list[#event_list + 1] = self
            return self
        end

        function EVENT:trigger(u, ...)
            if not u then return end
            local metrics = note_trigger()
            local actions = self.unit_actions[u]
            if not actions or self.running[u] then return end
            -- Re-entering this event for the same unit is suppressed. Other
            -- units and other event types may still dispatch synchronously.
            self.running[u] = true
            dispatch(actions, u, metrics, ...)
            self.running[u] = nil
        end

        function EVENT:register_unit_action(u, callback)
            return add_action(self.unit_actions, u, callback)
        end

        function EVENT:has_unit_actions(u)
            local actions = u and self.unit_actions[u]
            return actions ~= nil and #actions > 0
        end

        function EVENT:unregister_unit_action(u, callback)
            if self == EVENT then
                for i = 1, #event_list do event_list[i]:unregister_unit_action(u) end
            else
                remove_action(self.unit_actions, u, callback)
            end
        end
    end

    ---Player events allow nested dispatch and keep the same snapshot semantics
    ---as unit events. They are explicitly removed during player cleanup.
    ---@class PLAYER_EVENT
    ---@field actions table Read-only callback lists; use registration methods to change them.
    PLAYER_EVENT = {}
    do
        local event_mt = {__index = PLAYER_EVENT}
        function PLAYER_EVENT.create()
            return setmetatable({actions = {}}, event_mt)
        end

        function PLAYER_EVENT:trigger(pid, ...)
            local metrics = note_trigger()
            local actions = self.actions[pid]
            if actions then dispatch(actions, pid, metrics, ...) end
        end

        function PLAYER_EVENT:register_action(pid, callback)
            return add_action(self.actions, pid, callback)
        end

        function PLAYER_EVENT:unregister_action(pid, callback)
            remove_action(self.actions, pid, callback)
        end
    end

    -- event that is called when a unit's stat is changed (either from leveling, UnitTable, or UnitSetBonus)
    EVENT_STAT_CHANGE = EVENT.create() ---@type EVENT
    -- event that is called after the player's active hero gains a level
    EVENT_HERO_LEVEL_CHANGED = EVENT.create() ---@type EVENT

    -- damage events
    EVENT_DUMMY_ON_HIT               = EVENT.create() ---@type EVENT
    EVENT_ON_HIT_EVADE               = EVENT.create() ---@type EVENT
    EVENT_ON_HIT                     = EVENT.create() ---@type EVENT
    EVENT_ON_HIT_MULTIPLIER          = EVENT.create() ---@type EVENT
    EVENT_ON_HIT_AFTER_REDUCTIONS    = EVENT.create() ---@type EVENT
    EVENT_ON_HIT_FINAL               = EVENT.create() ---@type EVENT
    EVENT_PLAYER_DAMAGE_APPLIED      = PLAYER_EVENT.create() ---@type PLAYER_EVENT
    EVENT_ON_STRUCK                  = EVENT.create() ---@type EVENT
    EVENT_ON_STRUCK_MULTIPLIER       = EVENT.create() ---@type EVENT
    EVENT_ON_STRUCK_AFTER_REDUCTIONS = EVENT.create() ---@type EVENT
    EVENT_ON_STRUCK_FINAL            = EVENT.create() ---@type EVENT
    EVENT_ON_FATAL_DAMAGE            = EVENT.create() ---@type EVENT
    EVENT_ENEMY_AI                   = EVENT.create() ---@type EVENT

    EVENT_ON_ATTACK                  = EVENT.create() ---@type EVENT

    -- death events
    EVENT_ON_UNIT_DEATH = EVENT.create()
    EVENT_GRAVE_DEATH   = EVENT.create()
    EVENT_ON_KILL       = EVENT.create()
    EVENT_ON_REVIVE     = EVENT.create()
    EVENT_ON_DEATH      = PLAYER_EVENT.create()

    -- shields
    EVENT_ON_SHIELD_APPLY = EVENT.create()
    EVENT_ON_SHIELD_EXPIRE = EVENT.create()

    -- unit order events
    EVENT_ON_AGGRO = EVENT.create()
    EVENT_ON_CAST = EVENT.create()
    EVENT_ON_ORDER = EVENT.create()

    -- regions
    EVENT_ON_ENTER_SAFE_AREA = EVENT.create()

    -- specific unit selection (with hotkey as well)
    EVENT_ON_UNIT_SELECT = EVENT.create()
    -- player event version
    EVENT_ON_SELECT = PLAYER_EVENT.create()

    -- mouse events
    EVENT_ON_MOUSE_MOVE = PLAYER_EVENT.create()
    EVENT_ON_M1_DOWN = PLAYER_EVENT.create()
    EVENT_ON_M1_UP = PLAYER_EVENT.create()
    EVENT_ON_M2_DOWN = PLAYER_EVENT.create()
    EVENT_ON_M2_UP = PLAYER_EVENT.create()

    -- on player repick or leave
    EVENT_ON_CLEANUP = PLAYER_EVENT.create()

    -- on player character setup
    EVENT_ON_SETUP = PLAYER_EVENT.create()

end, Debug and Debug.getLine())
