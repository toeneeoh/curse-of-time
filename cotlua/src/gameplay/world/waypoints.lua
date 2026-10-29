-- Discovery is character-local for this game. No progression enters save data.
OnInit.final("Waypoints", function(Require)
    Require('OverworldSites')
    Require('Events')
    Require('Profile')
    Require('PlayerLifecycle')
    Require('PlayerSync')
    Require('SummonHelpers')
    Require('Pathing')
    Require('UnitTable')
    Require('Users')
    Require('Variables')
    Require('TimerQueue')

    Waypoints = {}
    local W = Waypoints
    local states, generations = {}, {}
    local view
    local function notify(pid)
        if view then view.refresh(pid) end
    end
    local function ready(pid)
        local s, hero = states[pid], Hero[pid]
        return s and hero == s.hero and UnitAlive(hero) and not IsUnitHidden(hero)
            and not IsUnitPaused(hero) and not s.unit.busy
    end
    local function near(pid, index)
        local site = OverworldSites[index]
        if not site or not ready(pid) then return false end
        return RectContainsUnit(site.rect, Hero[pid])
    end
    function W.getGeneration(pid) return generations[pid] or 0 end
    function W.getSerial(pid) return states[pid] and states[pid].serial or 0 end
    function W.isUnlocked(pid, index) return states[pid] ~= nil and states[pid].unlocked[index] == true end
    function W.isNear(pid, index) return near(pid, index) end
    function W.canTravel(pid, origin, destination)
        return origin ~= destination and OverworldSites[destination] ~= nil and near(pid, origin)
            and not states[pid].arrivalPad
            and W.isUnlocked(pid, origin) and W.isUnlocked(pid, destination)
    end
    function W.registerView(adapter) view = adapter end
    local function reset(pid, loaded)
        generations[pid] = (generations[pid] or 0) + 1
        -- Resolve the lazy Unit wrapper in synchronized setup, never in a local
        -- presentation query that could allocate gameplay state on one client.
        states[pid] = loaded and {hero = Hero[pid], unit = Unit[Hero[pid]], serial = 0, unlocked = {[1] = true}} or nil
        if view then view.close(pid) end
    end
    Profile.registerHeroLoadedAction(function(pid) reset(pid, true) end)
    local function discover(pid, index)
        local s = states[pid]
        if not s or s.unlocked[index] then return end
        s.unlocked[index] = true
        DisplayTimedTextToPlayer(Player(pid - 1), 0., 0., 6.,
            "|cff80d0ffWaypoint discovered: " .. OverworldSites[index].name .. ".|r")
        notify(pid)
    end
    for _, site in ipairs(OverworldSites) do
        local node = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('nWPT'), site.x, site.y, 270.)
        BlzSetUnitName(node, site.name .. " Waypoint")
    end
    -- Called only from synchronized gameplay. The item-based pathing probe
    -- temporarily moves handles, so it must never run from local frame callbacks.
    local function arrival(site)
        local x, y = site.x, site.y
        if IsTerrainWalkable(x, y)
            and not IsTerrainPathable(x + 32, y, PATHING_TYPE_WALKABILITY)
            and not IsTerrainPathable(x - 32, y, PATHING_TYPE_WALKABILITY)
            and not IsTerrainPathable(x, y + 32, PATHING_TYPE_WALKABILITY)
            and not IsTerrainPathable(x, y - 32, PATHING_TYPE_WALKABILITY) then
            return x, y
        end
    end
    function W.travel(pid, generation, serial, origin, destination)
        if generation ~= W.getGeneration(pid) or serial ~= W.getSerial(pid)
            or not W.canTravel(pid, origin, destination) then return false end
        local x, y = arrival(OverworldSites[destination])
        if not x then
            DisplayTimedTextToPlayer(Player(pid - 1), 0., 0., 4., "That waypoint's center is blocked.")
            return false
        end
        states[pid].serial = states[pid].serial + 1
        local hero = Hero[pid]
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\MassTeleport\\MassTeleportCaster.mdl", GetUnitX(hero), GetUnitY(hero)))
        MoveHero(pid, x, y)
        if Backpack[pid] then SetUnitPosition(Backpack[pid], x, y) end
        RecallSummons(pid)
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\MassTeleport\\MassTeleportTarget.mdl", x, y))
        PanCameraToTimedForPlayer(Player(pid - 1), x, y, .25)
        if GetLocalPlayer() == Player(pid - 1) then SelectUnitSingle(hero) end
        -- Only physically leaving the arrival pad releases this suppression.
        -- Temporary busy/hidden/paused states cannot count as walking out.
        states[pid].inside, states[pid].arrivalPad = destination, destination
        if view then view.close(pid) end
        return true
    end
    SyncCallback("waypoint", function()
        local data = BlzGetTriggerSyncData()
        if #data > 60 then return false end
        local generation, serial, origin, destination = data:match("^(%d+):(%d+):(%d+):(%d+)$")
        if generation then
            W.travel(GetPlayerId(GetTriggerPlayer()) + 1, tonumber(generation), tonumber(serial), tonumber(origin), tonumber(destination))
        end
        return false
    end)
    local user = User.first
    while user do
        local pid = user.id
        EVENT_ON_CLEANUP:register_action(pid, function() reset(pid, false) end)
        user = user.next
    end
    local function poll()
        local current = User.first
        while current do
            local pid = current.id
            local s, inside = states[pid], nil
            if s and s.arrivalPad and not RectContainsUnit(OverworldSites[s.arrivalPad].rect, s.hero) then
                s.arrivalPad = nil
            end
            if ready(pid) then
                for index = 1, #OverworldSites do
                    if near(pid, index) then inside = index; break end
                end
            end
            if s and inside ~= s.inside then
                s.inside = inside
                s.serial = s.serial + 1
                if view then view.close(pid) end
                if inside then
                    discover(pid, inside)
                    if view and not s.arrivalPad then view.open(pid, inside) end
                end
            end
            notify(pid)
            current = current.next
        end
        TimerQueue:callDelayed(.125, poll)
    end
    TimerQueue:callDelayed(.125, poll)
end, Debug and Debug.getLine())
