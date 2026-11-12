-- Named NPC actions. Selection and requests are synchronized; frames only render.
OnInit.final('NPCInteractions', function(Require)
    Require('Variables')
    Require('UnitEvent')
    Require('PlayerSync')
    Require('TimerQueue')

    NPCInteractions = {types = {}, instances = {}, sessions = {}, GRID_KEYS = 'QWERASDFZXCV'}
    local N = NPCInteractions
    local serials, view = {}, nil
    local grid_slots = {}
    for index = 1, #N.GRID_KEYS do grid_slots[N.GRID_KEYS:sub(index, index)] = index - 1 end
    local function value(v, pid, npc)
        if type(v) == 'function' then return v(pid, npc) end
        return v
    end
    function N.definition(npc)
        return N.instances[npc] or N.types[GetUnitTypeId(npc)]
    end
    function N.add(id, action)
        assert(type(action.key) == 'string' and action.key ~= 'close' and action.key:match('^[%w_]+$'), 'NPC action needs a named key')
        assert(type(action.run) == 'function', 'NPC action needs a handler')
        local definition = N.types[id]
        if not definition then definition = {actions = {}, range = 1000.}; N.types[id] = definition end
        for _, existing in ipairs(definition.actions) do assert(existing.key ~= action.key, 'Duplicate NPC action') end
        definition.actions[#definition.actions + 1] = action
        return action
    end
    function N.bind(npc, actions, range)
        N.instances[npc] = {actions = actions, range = range or 1000.}
        N.prepare(npc)
    end
    function N.prepare(npc)
        if not N.definition(npc) then return end
        -- Retain the NPC and its art, remove the old native fake-item catalog.
        UnitRemoveAbility(npc, FourCC('Asid'))
        UnitRemoveAbility(npc, FourCC('Asud'))
    end
    function N.registerView(adapter) view = adapter end
    ---Consume grid input from synchronized session state. Only the local view
    ---sends an action packet; other clients must make the same routing decision.
    function N.handleHotkey(pid, key, is_down)
        local slot = grid_slots[key]
        if slot == nil or not N.sessions[pid] then return false end
        if is_down and view and view.activateSlot then view.activateSlot(pid, slot) end
        return true
    end
    function N.close(pid, serial)
        local session = N.sessions[pid]
        if session and (not serial or serial == session.serial) then
            N.sessions[pid] = nil
            if view then view.close(pid) end
        end
    end
    function N.select(pid, npc)
        N.close(pid)
        local definition = N.definition(npc)
        if not definition then return false end
        N.prepare(npc)
        serials[pid] = (serials[pid] or 0) + 1
        N.sessions[pid] = {serial = serials[pid], revision = 0, npc = npc,
            hero = Hero[pid], definition = definition}
        if view then view.open(pid) end
        return true
    end
    local function baseAvailable(pid, session)
        local hero, npc = Hero[pid], session.npc
        if hero ~= session.hero or not hero or not UnitAlive(hero) then return false, 'A living hero is required.' end
        if not UnitAlive(npc) or IsUnitHidden(npc) or N.definition(npc) ~= session.definition then
            return false, 'This NPC is no longer available.'
        end
        if not IsUnitInRange(hero, npc, session.definition.range) then return false, 'Move closer to interact.' end
        return true
    end
    function N.canInteract(pid)
        local session = N.sessions[pid]
        if not session then return false end
        return baseAvailable(pid, session)
    end
    local function level_text(level)
        return '|cffff0000Level Requirement: |r' .. level
    end
    local function action_available(pid, session, action, level)
        level = level or value(action.level_requirement, pid, session.npc)
        if level and GetHeroLevel(Hero[pid]) < level then return false, level_text(level) end
        if action.available then return action.available(pid, session.npc) end
        return true
    end
    function N.rows(pid)
        local session = N.sessions[pid]
        if not session then return {} end
        local rows = {}
        local nearby, reason = baseAvailable(pid, session)
        for _, action in ipairs(session.definition.actions) do
            if value(action.visible, pid, session.npc) ~= false then
                local available, status = nearby, reason
                local level = value(action.level_requirement, pid, session.npc)
                local detail = value(action.detail, pid, session.npc) or ''
                if level then detail = level_text(level) .. (detail ~= '' and '\n' .. detail or '') end
                if available then available, status = action_available(pid, session, action, level) end
                rows[#rows + 1] = {key = action.key, name = value(action.name, pid, session.npc),
                    icon = value(action.icon, pid, session.npc), available = available ~= false,
                    detail = detail,
                    -- Currency-indexed presentation only; action handlers own payment.
                    cost = value(action.cost, pid, session.npc),
                    status = (available == false and status or '') or ''}
            end
        end
        return rows
    end
    function N.execute(pid, serial, revision, key)
        local session = N.sessions[pid]
        if not session or session.serial ~= serial or session.revision ~= revision then return false end
        local ok, reason = baseAvailable(pid, session)
        if not ok then return false, reason end
        for _, action in ipairs(session.definition.actions) do
            if action.key == key and value(action.visible, pid, session.npc) ~= false then
                ok, reason = action_available(pid, session, action)
                if ok == false then return false, reason end
                -- Consume this request before invoking any rewards, dialogs or transitions.
                session.revision = session.revision + 1
                action.run(pid, session.npc)
                if view and N.sessions[pid] then view.refresh(pid) end
                return true
            end
        end
        return false
    end
    SyncCallback('npc_action', function()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local serial, revision, key = BlzGetTriggerSyncData():match('^(%d+):(%d+):([%w_]+)$')
        if not serial then return end
        local ok, reason = N.execute(pid, tonumber(serial), tonumber(revision), key)
        if not ok and reason then DisplayTextToPlayer(Player(pid - 1), 0, 0, reason) end
    end)
    RegisterPlayerUnitEvent(EVENT_PLAYER_UNIT_SELECTED, function()
        N.select(GetPlayerId(GetTriggerPlayer()) + 1, GetTriggerUnit())
    end)
    RegisterPlayerUnitEvent(EVENT_PLAYER_UNIT_DESELECTED, function()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local session = N.sessions[pid]
        if session and session.npc == GetTriggerUnit() then N.close(pid) end
    end)
    local function refresh()
        for pid, session in pairs(N.sessions) do
            if not UnitAlive(session.npc) or IsUnitHidden(session.npc) then N.close(pid)
            elseif Hero[pid] ~= session.hero then N.select(pid, session.npc)
            elseif view then view.refresh(pid) end
        end
        TimerQueue:callDelayed(.25, refresh)
    end
    TimerQueue:callDelayed(.25, refresh)
    -- All content registrations have completed when this zero-delay task runs.
    TimerQueue:callDelayed(0., function()
        local group = CreateGroup()
        GroupEnumUnitsInRect(group, bj_mapInitialPlayableArea, nil)
        local npc = FirstOfGroup(group)
        while npc do
            N.prepare(npc)
            GroupRemoveUnit(group, npc)
            npc = FirstOfGroup(group)
        end
        DestroyGroup(group)
    end)
end, Debug and Debug.getLine())
