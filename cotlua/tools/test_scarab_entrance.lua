-- Actual public lifecycle; crawl/arena natives and shop presentation mocked.
local env = setmetatable({}, {__index = _G}); env._G = env
local _ENV = env
OnInit = {final = function(_, fn) fn(function() end) end}
FourCC, Player = function(id) return id end, function(id) return id end
GetPlayerId, GetOwningPlayer = function(p) return p end, function(u) return u.owner end
PLAYER_CAP, PLAYER_NEUTRAL_PASSIVE, ABIL_AVUL = 3, 15, 'invuln'
CHAOS_MODE, CHAOS_LOADING = false, false
Hero, Unit, Backpack = {}, {}, {}
for pid = 1, 3 do Hero[pid] = {x = pid * 100, y = 200, owner = pid - 1, alive = true}; Unit[Hero[pid]] = {busy = false} end
GetUnitX, GetUnitY = function(u) return u.x end, function(u) return u.y end
UnitAlive = function(u) return u and u.alive end
MoveHero = function(pid, x, y) Hero[pid].x, Hero[pid].y = x, y end
SetUnitXBounded, SetUnitYBounded = function(u, x) u.x = x end, function(u, y) u.y = y end
TableHas = function(t, value) for _, v in ipairs(t) do if v == value then return true end end return false end
TableRemove = function(t, value) for i, v in ipairs(t) do if v == value then table.remove(t, i); return end end end
local function event()
    return {actions = {}, register_unit_action = function(self, u, fn) self.actions[u] = fn end,
        unregister_unit_action = function(self, u) self.actions[u] = nil end,
        register_action = function(self, pid, fn) self.actions[pid] = fn end}
end
EVENT_GRAVE_DEATH, EVENT_ON_REVIVE, EVENT_ON_CLEANUP = event(), event(), event()
local prepared, entered, left, members, stopped, teleports, failure = false, {}, nil, {}, 0, {}, nil
local tasks, now = {}, 0
TimerQueue = {callDelayed = function(_, delay, fn, ...) tasks[#tasks + 1] = {at = now + delay, fn = fn, args = {...}} end}
local function advance(seconds)
    local finish = now + seconds
    while true do
        local index
        for i, task in ipairs(tasks) do if task.at <= finish and (not index or task.at < tasks[index].at) then index = i end end
        if not index then break end
        local task = table.remove(tasks, index); now = task.at; task.fn(table.unpack(task.args))
    end
    now = finish
end
DisableBackpackTeleports = function(pid, disabled) teleports[pid] = disabled end
GetRandomInt = function() return 123456 end
DisplayTextToTable, DisplayTextToPlayer = function() end, function() end
local approach, killed_callback = {}, nil
ScarabCrawl = {
    setPrepared = function(value) prepared = value end,
    canStart = function() return prepared and next(members) == nil end,
    participantCount = function() local n = 0; for _ in pairs(members) do n = n + 1 end; return n end,
    subscribeLeave = function(callback) left = callback end,
    subscribeKill = function(callback) killed_callback = callback end,
    atApproach = function(pid) return approach[pid] == true end,
    objective = function() return 'Explore.' end,
    lampEnabled = function() return false end,
    enter = function(pid, seed, retain_dead)
        if failure == pid then return false, 'Injected entry failure' end
        assert(retain_dead); members[pid] = true; entered[#entered + 1] = {pid, seed}; return true
    end,
    leave = function(pid)
        if not members[pid] then return false end
        members[pid] = nil; left(pid); return true
    end,
    stop = function()
        stopped = stopped + 1
        for pid in pairs(members) do members[pid] = nil; left(pid) end
    end,
}
local nest, boss_left, defeat, boss_failure, active = {}, nil, nil, nil, false
ScarabBoss = {
    canStart = function() return next(nest) == nil end,
    state = function(pid) return nest[pid] and (active and 'fighting' or 'staged') end,
    subscribeLeave = function(fn) boss_left = fn end,
    subscribeDefeat = function(fn) defeat = fn end,
    enter = function(pid, retain_dead)
        if boss_failure == pid then return false, 'Injected arena failure' end
        assert(retain_dead); ScarabCrawl.leave(pid); nest[pid] = true; return true
    end,
    leave = function(pid)
        if not nest[pid] then return false end
        nest[pid] = nil; boss_left(pid); return true
    end,
    fight = function(pid) if active or not nest[pid] then return false end active = true; return true end,
    stop = function() for pid in pairs(nest) do nest[pid] = nil; boss_left(pid) end active = false end,
}
local rewards, loot_returns, kills = 0, 0, 0
ScarabRewards = {complete = function() rewards = rewards + 1 end,
    kill = function() kills = kills + 1 end,
    returnLoot = function() loot_returns = loot_returns + 1 end}
Dungeon = {define = function(id)
    return {id = id, players = {}, destroy = function(self) self.started = false end,
        isEligible = function(_, pid) return pid == 1 end,
        queue = function(self, pid) self.queued = pid; return true end}
end}
local function source(path)
    local f = assert(io.open('cotlua/src/' .. path, 'rb'))
    assert(load(f:read('*a'), path, 't', env))(); f:close()
end
source('content/dungeons/scarab.lua')
local d = DUNGEON_SCARAB
assert(d.managed_entry and d.level == 450 and d.chaos_only and prepared)
assert(not d:canStart())
CHAOS_MODE = true; assert(d:canStart())
CHAOS_LOADING = true; assert(not d:canStart()); CHAOS_LOADING = false
local function start()
    d.players, d.started = {1, 2}, true; d:onStart()
end
start()
assert(#entered == 2 and entered[1][2] == entered[2][2], 'Party must share one seed')
assert(Unit[Hero[1]].busy and Unit[Hero[2]].busy and teleports[1] and teleports[2])
local id = d:view(1).id
assert(not d:view(1).enabled and not d:act(1, 'nest', id) and not d:act(3, 'leave', id))
killed_callback(); assert(kills == 1)
approach[1], approach[2] = true, true
assert(not d:act(1, 'nest', id - 1), 'Stale action accepted')
assert(d:act(1, 'nest', id) and #d.players == 2 and next(members) == nil and nest[1] and nest[2])
assert(Unit[Hero[1]].busy and teleports[1], 'Handoff released expedition restrictions')
assert(not d:act(1, 'nest', id) and d:act(1, 'challenge', id) and not d:act(1, 'challenge', id))
killed_callback(); assert(kills == 1, 'Crawl rewards escaped their phase')
teleports[1] = false; EVENT_ON_REVIVE.actions[Hero[1]](Hero[1]); assert(teleports[1])
defeat({}); defeat({}); assert(rewards == 1 and d:view(1).phase == 'complete')
assert(d:act(1, 'leave', id) and not d:view(1) and not Unit[Hero[1]].busy and not teleports[1])
assert(not EVENT_ON_REVIVE.actions[Hero[1]])
assert(d:leave(2)); advance(0)
assert(not d.started and not next(nest) and not next(members) and stopped == 1 and loot_returns == 1)
start(); local new_id = d:view(1).id
advance(121); assert(d:view(1).id == new_id and d.started, 'Old completion timer closed a newer expedition')
d.playerDeath(Hero[1]); assert(not d:view(1) and d:view(2), 'Expired grave was retained')
EVENT_ON_CLEANUP.actions[2](2); advance(0); assert(not d.started)
failure = 2; start(); assert(not d.started and not next(members) and not Unit[Hero[1]].busy and not teleports[1]); advance(0)
failure, boss_failure = nil, 2; start(); id = d:view(1).id
assert(not d:act(1, 'nest', id)); advance(0)
assert(not d.started and not next(nest) and not next(members) and not Unit[Hero[2]].busy and not teleports[2])
boss_failure = nil
local merchant, catalog, offer
local merchant_count = 0
CreateUnit = function(owner, unit_id, x, y) merchant_count = merchant_count + 1; merchant = {owner = owner, id = unit_id, x = x, y = y, removed_abilities = {}}; return merchant end
BlzSetUnitName, UnitAddAbility = function(u, name) u.name = name end, function(u, ability) u.ability = ability end
UnitRemoveAbility = function(u, ability) u.removed_abilities[ability] = true end
CreateShop, ShopAddOffer = function(unit_id, range) catalog = {unit_id, range} end, function(_, value) offer = value end
CHAOS_MODE = false; source('content/shops/scarab_entrance.lua')
assert(not merchant and not offer.availability(1)); ScarabEntrance.activate(); assert(not merchant)
CHAOS_MODE = true; ScarabEntrance.activate(); ScarabEntrance.activate()
assert(merchant_count == 1 and merchant.id == 'nmrk' and merchant.x == 16000 and merchant.y == 6311)
assert(merchant.removed_abilities.Asid and merchant.removed_abilities.Asud)
assert(catalog[2] == 750 and offer.key == 'scarab_dungeon_entrance' and offer.price == 0)
assert(not offer.availability(2) and offer.purchase(1) and d.queued == 1)
print('PASS: public Scarab access, full party handoff, phase/stale/outsider guards, rewards once, revival lock, grave/leave/disconnect cleanup, partial entry rollback and old timer isolation.')
