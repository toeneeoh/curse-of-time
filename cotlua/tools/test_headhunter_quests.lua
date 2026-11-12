-- Execute the actual headhunter definitions, handlers, and turn-in logic.
local file = assert(io.open('cotlua/src/gameplay/world/quests.lua', 'rb'))
local source = file:read('*a'):gsub('\r\n', '\n'); file:close()
local first = assert(source:find('    -- headhunter\n', 1, true))
local last = assert(source:find('    -- kill quests\n', first, true))
local env = setmetatable({}, {__index = _G})
env.FourCC = function(id) return id end
env.Hero, env.Unit = {[1] = {}, [2] = {}}, {}
env.Unit[env.Hero[1]], env.Unit[env.Hero[2]] = {xp_rate = 100}, {xp_rate = 150}
local actions = {}
env.OnInit = {final = function(_, f) f(function() end) end}
env.UnitAlive, env.IsUnitHidden, env.IsUnitInRange = function() return true end, function() return false end, function() return true end
env.GetUnitTypeId = function(unit) return unit.id end
env.UnitRemoveAbility, env.RegisterPlayerUnitEvent, env.SyncCallback = function() end, function() end, function() end
env.TimerQueue = {callDelayed = function() end}
assert(loadfile('cotlua/src/gameplay/world/npc_interactions.lua', 't', env))()
local add = env.NPCInteractions.add
env.NPCInteractions.add = function(id, action)
    assert(id == 'h03A'); actions[action.key] = action
    return add(id, action)
end
local level, heads, rewards, xp, messages = 50, {}, {}, {}, {}
env.Player = function(id) return id end
env.GetHeroLevel = function() return level end
env.GetItemFromPlayer = function(pid, id) return heads[pid] and heads[pid][id] end
env.PlayerAddItemById = function(pid, id) rewards[#rewards + 1] = {pid, id} end
env.AwardXP = function(pid, amount) xp[#xp + 1] = {pid, amount} end
env.DisplayTextToPlayer = function(_, _, _, message) messages[#messages + 1] = message end
env.register_quest_reward = function() end
env.ItemRuntime = {create = function() end}
assert(load(source:sub(first, last - 1), 'headhunter quests', 't', env))()
for _, id in ipairs({'ogre_bounty', 'hydra_bounty', 'yeti_bounty', 'nerubian_bounty', 'polar_bear_bounty'}) do
    assert(type(actions[id].run) == 'function', 'Missing turn-in: ' .. id)
    assert(type(actions[id].icon) == 'string' and actions[id].icon:match('^ReplaceableTextures\\CommandButtons\\BTN.+%.[bt][lg][pa]$'), 'Missing head icon: ' .. id)
end
local function give_head(pid, id)
    heads[pid] = heads[pid] or {}
    local head = {destroy = function(self)
        assert(heads[pid][id] == self, 'Consumed head twice')
        heads[pid][id] = nil
    end}
    heads[pid][id] = head
end
local function turn_in(id, pid)
    local N = env.NPCInteractions
    N.select(pid, {id = 'h03A'})
    return N.execute(pid, N.sessions[pid].serial, N.sessions[pid].revision, id)
end
give_head(1, 'I02M')
level = 49; assert(not turn_in('ogre_bounty', 1))
assert(heads[1].I02M and #rewards == 0 and #xp == 0)
level = 50; turn_in('ogre_bounty', 1)
assert(not heads[1].I02M and rewards[1][1] == 1 and rewards[1][2] == 'I04C')
assert(xp[1][2] == 10000)
local ok, reason = turn_in('ogre_bounty', 1)
assert(not ok and reason == 'Bring King of Ogres Head.' and #rewards == 1 and #xp == 1)
give_head(2, 'I044'); turn_in('hydra_bounty', 2)
assert(rewards[2][1] == 2 and rewards[2][2] == 'I0F8' and xp[2][2] == 11250)
give_head(1, 'I05R'); level = 59; turn_in('yeti_bounty', 1)
assert(heads[1].I05R and #rewards == 2)
level = 60; turn_in('yeti_bounty', 1)
assert(not heads[1].I05R and rewards[3][2] == 'I03O' and xp[3][2] == 10000)
print('PASS: all five headhunter handlers registered; Ogre/Hydra/Yeti correct heads, rewards, XP, level gates, per-player ownership, and repeat rejection.')
