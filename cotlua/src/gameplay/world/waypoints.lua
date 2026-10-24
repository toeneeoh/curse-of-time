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
    local states, generations, nodes = {}, {}, {}
    local view
    local RANGE = 450.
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
        local hero = Hero[pid]
        return (GetUnitX(hero) - site.x)^2 + (GetUnitY(hero) - site.y)^2 <= RANGE^2
    end
    function W.getGeneration(pid) return generations[pid] or 0 end
    function W.getSerial(pid) return states[pid] and states[pid].serial or 0 end
    function W.isUnlocked(pid, index) return states[pid] ~= nil and states[pid].unlocked[index] == true end
    function W.isNear(pid, index) return near(pid, index) end
    function W.canTravel(pid, origin, destination)
        return origin ~= destination and OverworldSites[destination] ~= nil and near(pid, origin)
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
    local function selected(unit, pid)
        local index = nodes[unit]
        if not index or not near(pid, index) then return end
        discover(pid, index)
        if view then view.open(pid, index) end
    end
    for index, site in ipairs(OverworldSites) do
        local node = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('nWPT'), site.x, site.y, 270.)
        BlzSetUnitName(node, site.name .. " Waypoint")
        nodes[node] = index
        EVENT_ON_UNIT_SELECT:register_unit_action(node, selected)
    end
    -- Called only from synchronized gameplay. The item-based pathing probe
    -- temporarily moves handles, so it must never run from local frame callbacks.
    local function arrival(site)
        for _, offset in ipairs({{0, 0}, {96, 0}, {-96, 0}, {0, 96}, {0, -96}}) do
            local x, y = site.arrivalX + offset[1], site.arrivalY + offset[2]
            if IsTerrainWalkable(x, y)
                and not IsTerrainPathable(x + 32, y, PATHING_TYPE_WALKABILITY)
                and not IsTerrainPathable(x - 32, y, PATHING_TYPE_WALKABILITY)
                and not IsTerrainPathable(x, y + 32, PATHING_TYPE_WALKABILITY)
                and not IsTerrainPathable(x, y - 32, PATHING_TYPE_WALKABILITY) then
                return x, y
            end
        end
    end
    function W.travel(pid, generation, serial, origin, destination)
        if generation ~= W.getGeneration(pid) or serial ~= W.getSerial(pid)
            or not W.canTravel(pid, origin, destination) then return false end
        local x, y = arrival(OverworldSites[destination])
        if not x then
            DisplayTimedTextToPlayer(Player(pid - 1), 0., 0., 4., "That waypoint's arrival area is blocked.")
            return false
        end
        states[pid].serial = states[pid].serial + 1
        local hero = Hero[pid]
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\NightElf\\Blink\\BlinkCaster.mdl", GetUnitX(hero), GetUnitY(hero)))
        MoveHero(pid, x, y)
        if Backpack[pid] then SetUnitPosition(Backpack[pid], x, y) end
        RecallSummons(pid)
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\NightElf\\Blink\\BlinkTarget.mdl", x, y))
        PanCameraToTimedForPlayer(Player(pid - 1), x, y, .25)
        if GetLocalPlayer() == Player(pid - 1) then SelectUnitSingle(hero) end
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
            if ready(pid) then
                for index = 2, #OverworldSites do
                    if not W.isUnlocked(pid, index) and near(pid, index) then discover(pid, index) end
                end
            end
            notify(pid)
            current = current.next
        end
        TimerQueue:callDelayed(.25, poll)
    end
    TimerQueue:callDelayed(.25, poll)
end, Debug and Debug.getLine())
