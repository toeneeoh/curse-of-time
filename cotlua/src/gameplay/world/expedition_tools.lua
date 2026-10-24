-- Synchronized world actions shared by the town and faction utility items.
OnInit.final('ExpeditionTools', function(Require)
    Require('MainMap')
    Require('WorldDestructables')
    Require('Pathing')
    Require('Events')
    Require('Profile')
    Require('Users')
    Require('UnitTable')
    Require('WorldAreas')

    ExpeditionTools = {}
    local E, wards, owners = ExpeditionTools, {}, {}
    local function ready(pid)
        local hero = Hero[pid]
        return hero and UnitAlive(hero) and not IsUnitHidden(hero)
            and not IsUnitPaused(hero) and not Unit[hero].busy
            and RectContainsUnit(MAIN_MAP.rect, hero)
    end
    local function removeWard(pid)
        local ward = wards[pid]
        if ward then
            wards[pid], owners[ward] = nil, nil
            RemoveUnit(ward)
        end
    end
    function E.isWaypoint(unit)
        local pid = unit and owners[unit]
        return pid ~= nil and wards[pid] == unit and UnitAlive(unit)
    end
    function E.clearTrees(pid)
        if not ready(pid) then return false end
        local hero = Hero[pid]
        if IsProtectedArea(GetUnitX(hero), GetUnitY(hero)) then return false end
        local count = DestroyTreesInRange(GetUnitX(hero), GetUnitY(hero), 350.)
        if count == 0 then
            DisplayTextToPlayer(Player(pid - 1), 0., 0., 'There are no trees within 350 range.')
            return false
        end
        DestroyEffect(AddSpecialEffect('Abilities\\Spells\\Other\\Doom\\DoomDeath.mdl', GetUnitX(hero), GetUnitY(hero)))
        return true
    end
    function E.placeWaypoint(pid)
        if not ready(pid) then return false end
        local hero = Hero[pid]
        local x, y = GetUnitX(hero), GetUnitY(hero)
        if IsProtectedArea(x, y) or not IsTerrainWalkable(x, y) then return false end
        -- A native Sentry Ward remains selectable and targetable. No Locust,
        -- inventory, summon AI, or timed life; a replacement costs a new item.
        local ward = CreateUnit(Player(pid - 1), FourCC('oeye'), x, y, 270.)
        if not ward then return false end
        removeWard(pid)
        wards[pid], owners[ward] = ward, pid
        BlzSetUnitName(ward, GetPlayerName(Player(pid - 1)) .. "'s Expedition Waypoint")
        EVENT_ON_UNIT_DEATH:register_unit_action(ward, function()
            if wards[pid] == ward then removeWard(pid) end
        end)
        DestroyEffect(AddSpecialEffect('Abilities\\Spells\\NightElf\\Blink\\BlinkTarget.mdl', x, y))
        DisplayTextToPlayer(Player(pid - 1), 0., 0., 'Expedition Waypoint placed. Allied backpacks can Teleport to it.')
        return true
    end
    Profile.registerHeroLoadedAction(removeWard)
    local user = User.first
    while user do
        EVENT_ON_CLEANUP:register_action(user.id, removeWard)
        user = user.next
    end
end, Debug and Debug.getLine())
