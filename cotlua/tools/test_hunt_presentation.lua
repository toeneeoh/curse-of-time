-- Register the real hunt definitions without booting the rest of the map.
local file = assert(io.open('cotlua/src/gameplay/world/quests.lua', 'rb'))
local source = file:read('*a'):gsub('\r\n', '\n'); file:close()
local first = assert(source:find('    -- kill quests\n', 1, true))
local last = assert(source:find('        local function on_death', first, true))
local env = setmetatable({}, {__index = _G})
local actions, count = {}, 0
env.FourCC, env.Player = function(id) return id end, function(id) return id end
env.Hero = {[1] = {level = 1}}
env.GetHeroLevel = function(hero) return hero.level end
env.GetUnitLevel = env.GetHeroLevel
env.NPCInteractions = {add = function(npc, action)
    count = count + 1; actions[action.key] = action
    assert(npc == 'h036' or npc == 'h03A' or npc == 'h009')
end}
env.RewardNotifications = {quest = function() end}
env.DisplayTimedTextToPlayer, env.PingMinimap = function() end, function() end
env.GetRectCenterX, env.GetRectCenterY = function() return 0 end, function() return 0 end
assert(load(source:sub(first, last - 1) .. '\n    end', 'hunt presentation', 't', env))()
assert(count == 23)
for key, action in pairs(actions) do
    local text = action.detail()
    assert(text:find('\nKill ', 1, true) and #text > 100, key .. ': flavor description missing')
    local _, requirements = text:gsub('|cffff0000Level Requirement: |r', '')
    assert(requirements == 1 and not text:find('Requires level', 1, true), key .. ': duplicate old requirement')
    assert(text:find('|cffff0000Level Requirement: |r', 1, true) == 1,
        key .. ': level requirement must precede the flavor description')
end
assert(actions.hunt_trolls.detail():find('train yourself for stronger foes', 1, true))
assert(actions.hunt_trolls.available(1) and actions.hunt_trolls.detail():find('|cffff0000Level Requirement: |r1', 1, true),
    'Met troll requirement lost item-style colors')
assert(actions.hunt_demons.detail():find('demons creating mayhem', 1, true))
assert(actions.hunt_eclipse.detail():find('Eclipse Reach', 1, true))
assert(actions.hunt_unbroken.detail():find('|cffff0000Level Requirement: |r29\n', 1, true) == 1)
assert(actions.hunt_centaurs.detail():find('|cffff0000Level Requirement: |r56\n', 1, true) == 1)
assert(not actions.hunt_tuskarr.available(1))
env.Hero[1].level = 3
assert(actions.hunt_tuskarr.available(1))
assert(actions.hunt_tuskarr.name() == 'Hunt: Tuskarr')
actions.hunt_tuskarr.run(1)
assert(actions.hunt_tuskarr.name() == 'Tuskarr (0/20)')
assert(actions.hunt_tuskarr.detail():find('Kill 20 Tuskarr.', 1, true))
print('PASS: all 23 original hunt descriptions, one level requirement, prechaos/Chaos destinations, level gating and live quest progress.')
