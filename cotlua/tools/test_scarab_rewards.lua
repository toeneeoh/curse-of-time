-- Actual expedition rewards: identity guards, complete-once and full bags.
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {final = function(_, fn) fn(function() end) end}
Hero = {{owner = 0}, {owner = 1}, {owner = 2}}
Player, GetPlayerId, GetOwningPlayer = function(p) return p end, function(p) return p end, function(u) return u.owner end
GetHeroLevel, GetUnitX, GetUnitY = function() return 450 end, function(u) return u.x end, function(u) return u.y end
GOLD_TABLE, EXPERIENCE_TABLE, CRYSTAL = {[450] = 100}, {[450] = 200}, 'crystal'
Progression = {getLevelDifferenceMultiplier = function() return 1 end}
local gold, xp, crystals, milestones, flasks, ground = {}, {}, {}, {}, {}, {}
AwardGold, AwardXP = function(pid, n) gold[pid] = (gold[pid] or 0) + n end, function(pid, n) xp[pid] = (xp[pid] or 0) + n end
AddCurrency = function(pid, kind, n) assert(kind == CRYSTAL); crystals[pid] = (crystals[pid] or 0) + n end
Perks = {completeMilestone = function(pid, key) assert(key == 'scarab'); milestones[pid] = (milestones[pid] or 0) + 1 end}
DisplayTextToPlayer = function() end
PotionService = {CHAOS_FLASK_KEY = 'chaos_flask', create = function(key, x, y)
    assert(key == 'chaos_flask')
    local item = {alive = true, x = x, y = y, equip = function(self) return self.pid == 1 end}
    flasks[#flasks + 1] = item; return item
end, createChaosDonor = function(x, y) return {alive = true, x = x, y = y} end}
local next_id = 0
LootService = {add = function(item, lifetime)
    next_id = next_id + 1; item.loot_id, item.lifetime = next_id, lifetime; ground[item] = true; return item
end, detach = function(item) ground[item] = nil; item.loot_id = nil end}
LootService.from = function(factory, ...) return LootService.add(factory(...), 600) end
local kills = 0
RewardXPGold = function() kills = kills + 1 end
assert(loadfile('cotlua/src/gameplay/dungeons/scarab/rewards.lua', 't', env))()
local run = {members = {[1] = {hero = Hero[1], data = {xp_rate = 100}}, [2] = {hero = Hero[2], data = {xp_rate = 150}}}}
assert(not ScarabRewards.kill(run, {}, nil) and not ScarabRewards.kill(run, {}, Hero[3]))
assert(ScarabRewards.kill(run, {}, Hero[1]) and kills == 1)
assert(ScarabRewards.complete(run, {x = 10, y = 20}, {1, 2, 3}, 16000, 6311))
assert(not ScarabRewards.complete(run, {}, {1, 2}, 0, 0))
assert(gold[1] == 1000 and gold[2] == 1000 and not gold[3])
assert(xp[1] == 10000 and xp[2] == 15000 and crystals[1] == 100 and crystals[2] == 100)
assert(milestones[1] == 1 and milestones[2] == 1 and #flasks == 2)
assert(not ground[flasks[1]] and ground[flasks[2]], 'Full bag did not preserve reward')
assert(flasks[2].owner == 1 and flasks[2].x == 16000 and flasks[2].y == 6311 and not flasks[2].lifetime)
local claimed, unclaimed = run.loot[1], run.loot[2]
LootService.detach(claimed); claimed.holder = Hero[1]
ScarabRewards.returnLoot(run, 16000, 6311)
assert(claimed.x == 10 and unclaimed.x == 16000 and unclaimed.y == 6311 and ground[unclaimed])
assert(#run.loot == 0 and ground[flasks[2]], 'Returning donors altered a personal full-bag reward')
print('PASS: Scarab enrolled kill rewards, completion exactly once, XP scaling, crystals/milestone, personal flasks/full bags and unclaimed donor recovery.')
