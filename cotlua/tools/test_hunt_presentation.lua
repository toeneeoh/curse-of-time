-- Register the real hunt definitions without booting the rest of the map.
local file = assert(io.open('cotlua/src/gameplay/world/quests.lua', 'rb'))
local source = file:read('*a'):gsub('\r\n', '\n'); file:close()
local first = assert(source:find('    -- kill quests\n', 1, true))
local last = assert(source:find('        local function on_death', first, true))
local env = setmetatable({}, {__index = _G})
local actions, count = {}, 0
env.FourCC, env.Player = function(id) return id end, function(id) return id end
env.Hero = {[1] = {level = 1, alive = true}}
env.GetHeroLevel = function(hero) return hero.level end
env.GetUnitLevel = env.GetHeroLevel
env.BlzGetAbilityIcon = function(id) return 'icon:' .. id end
env.GetUnitTypeId = function(unit) return unit.id end
env.UnitAlive, env.IsUnitHidden, env.IsUnitInRange = function(unit) return unit.alive end, function() return false end, function() return true end
env.UnitRemoveAbility, env.RegisterPlayerUnitEvent, env.SyncCallback = function() end, function() end, function() end
env.TimerQueue = {callDelayed = function() end}
env.OnInit = {final = function(_, f) f(function() end) end}
assert(loadfile('cotlua/src/gameplay/world/npc_interactions.lua', 't', env))()
local add = env.NPCInteractions.add
env.NPCInteractions.add = function(npc, action)
    count = count + 1; actions[action.key] = {npc = npc, action = action}
    assert(npc == 'h036' or npc == 'h03A' or npc == 'h009')
    return add(npc, action)
end
local function row(key)
    local registration = assert(actions[key])
    local N = env.NPCInteractions
    assert(N.select(1, {id = registration.npc, alive = true}))
    for _, row in ipairs(N.rows(1)) do if row.key == key then return row end end
    error('Missing hunt row: ' .. key)
end
env.RewardNotifications = {quest = function() end}
env.DisplayTimedTextToPlayer, env.PingMinimap = function() end, function() end
env.GetRectCenterX, env.GetRectCenterY = function() return 0 end, function() return 0 end
assert(load(source:sub(first, last - 1) .. '\n    end', 'hunt presentation', 't', env))()
assert(count == 23)
for key in pairs(actions) do
    local text = row(key).detail
    assert(text:find('\nKill ', 1, true) and #text > 100, key .. ': flavor description missing')
    local _, requirements = text:gsub('|cffff0000Level Requirement: |r', '')
    assert(requirements == 1 and not text:find('Requires level', 1, true), key .. ': duplicate old requirement')
    assert(text:find('|cffff0000Level Requirement: |r', 1, true) == 1,
        key .. ': level requirement must precede the flavor description')
end
assert(row('hunt_trolls').detail:find('train yourself for stronger foes', 1, true))
assert(row('hunt_trolls').available and row('hunt_trolls').detail:find('|cffff0000Level Requirement: |r1', 1, true),
    'Met troll requirement lost item-style colors')
assert(row('hunt_demons').detail:find('demons creating mayhem', 1, true))
assert(row('hunt_eclipse').detail:find('Eclipse Reach', 1, true))
assert(row('hunt_unbroken').detail:find('|cffff0000Level Requirement: |r29\n', 1, true) == 1)
assert(row('hunt_centaurs').detail:find('|cffff0000Level Requirement: |r56\n', 1, true) == 1)
assert(not row('hunt_tuskarr').available)
local N = env.NPCInteractions
assert(not N.execute(1, N.sessions[1].serial, N.sessions[1].revision, 'hunt_tuskarr'))
env.Hero[1].level = 3
assert(row('hunt_tuskarr').available)
assert(row('hunt_tuskarr').name == 'Hunt: Tuskarr')
assert(N.execute(1, N.sessions[1].serial, N.sessions[1].revision, 'hunt_tuskarr'))
assert(row('hunt_tuskarr').name == 'Tuskarr (0/20)')
assert(row('hunt_tuskarr').detail:find('Kill 20 Tuskarr.', 1, true))
print('PASS: all 23 original hunt descriptions, one level requirement, prechaos/Chaos destinations, level gating and live quest progress.')
