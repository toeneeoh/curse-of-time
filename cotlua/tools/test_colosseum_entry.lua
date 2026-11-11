-- Real Director action, NPC authority, entrant initialization and run lifecycle;
-- combat, frames and native presentation are mocked. Run from repository root.
local function read(path)
    local file = assert(io.open('cotlua/src/' .. path, 'rb'))
    local text = file:read('*a'):gsub('\r\n', '\n'); file:close()
    return text
end
local source = read('gameplay/world/colosseum.lua')
local function section(first, last)
    local a = assert(source:find(first, 1, true), first)
    local b = assert(source:find(last, a + #first, true), last)
    return source:sub(a, b - 1)
end
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {global = function(_, init) init() end, final = function(_, init) init(function() end) end}
Debug = nil
__jarray = function(default) return setmetatable({}, {__index = function() return default end}) end
FourCC, Player, GetPlayerId = function(id) return id end, function(id) return id end, function(id) return id end
Hero = {[1] = {id = 'hero1', alive = true}, [2] = {id = 'hero2', alive = true}}
Unit = {}
for _, hero in pairs(Hero) do
    Unit[hero] = {str = 10, agi = 5, int = 5, bonus_str = 0, bonus_agi = 0, bonus_int = 0}
end
UnitAlive, IsUnitHidden, IsUnitInRange = function(u) return u.alive end, function() return false end, function() return true end
GetUnitTypeId, GetUnitLevel = function(u) return u.id end, function() return 50 end
UnitRemoveAbility, RegisterPlayerUnitEvent, SyncCallback = function() end, function() end, function() end
DisplayTextToPlayer, DisplayTextToForce = function() end, function() end
SoundHandler, DisableItems, MoveHero, RemoveUnit = function() end, function() end, function() end, function() end
TOWN_CENTER_X, TOWN_CENTER_Y, colo_x, colo_y = 0, 0, 100, 200
FORCE_PLAYING, ticket_id, elite_skins = {}, 'I008', {1, 2, 3, 4, 5, 6, 7}
User = {AmountPlaying = 2, [0] = {nameColored = 'Player 1'}, [1] = {nameColored = 'Player 2'}}
local timers, tickets, consumed, rewards, entries = {}, {}, 0, 0, 0
TimerQueue = {
    callDelayed = function(_, delay, fn)
        timers[#timers + 1] = {delay = delay, fn = fn}
        return #timers
    end,
    disableCallback = function(_, id) timers[id].cancelled = true end,
}
TimerFrame = {create = function() return {destroy = function() end} end}
GetItemFromPlayer = function(pid, id) assert(id == ticket_id); return tickets[pid] end
local function ticket(pid)
    tickets[pid] = {destroy = function() tickets[pid] = nil; consumed = consumed + 1 end}
end
Honor = {activate = function() end, deactivate = function() end}
Quest = {progress = function(_, key) assert(key == 'colosseum_enter'); entries = entries + 1 end}
IsSuspendedXP = function(hero) return hero.xp_suspended == true end
SuspendHeroXP = function(hero, suspended) hero.xp_suspended = suspended end
EVENT_ON_CLEANUP = {register_action = function() end, unregister_action = function() end}
EVENT_GRAVE_DEATH = {register_unit_action = function() end, unregister_unit_action = function() end}
Augment = {pickAugments = function() end, destroy = function() end}
Encounter = {pickEncounters = function() end, destroy = function() end}
BossAffix = {stop = function() end}
colo_reward = function() rewards = rewards + 1 end
assert(load(read('framework/collections/table_helpers.lua'), 'actual table helpers', 't', env))()
assert(load(read('gameplay/world/npc_interactions.lua'), 'actual NPC authority', 't', env))()
local registration = section("    NPCInteractions.add(FourCC('h059')", '\nend, Debug')
local chunk = section('    local players', '    local coin_effect') ..
    section('    local begin_colosseum = function()', '    -- reward gold') ..
    section('    colo_cleanup = function(pid)', '    ---@class Encounter') .. registration .. [[
return {
    finish = end_colosseum,
    cleanup = colo_cleanup,
    state = function() return #players, is_entry_open, colo_active end,
}
]]
local api = assert(load(chunk, 'actual Director and Colosseum lifecycle', 't', env))()
local director = {id = 'h059', alive = true}
local N = NPCInteractions
local function row(pid)
    assert(N.select(pid, director))
    return assert(N.rows(pid)[1])
end
local function enter(pid)
    local session = assert(N.sessions[pid])
    return N.execute(pid, session.serial, session.revision, 'enter_colosseum')
end
local function state(count, open, active)
    local actual_count, actual_open, actual_active = api.state()
    assert(actual_count == count and actual_open == open and actual_active == active)
end

-- Original log reproduction: initial Director refresh, before any ticket has
-- initialized a run. Keep the real TableHas contract; do not mask nil callers.
assert(not row(1).available and row(1).status == 'Requires a Colosseum Ticket.')
assert(not enter(1) and consumed == 0 and entries == 0)
state(0, false, false)
ticket(1)
assert(row(1).available and enter(1))
state(1, true, false)
assert(consumed == 1 and entries == 1 and Hero[1].xp_suspended)
assert(not row(1).available and row(1).status == 'Already entered.')
assert(not enter(1) and consumed == 1 and entries == 1)

-- A second player joins the open gate without another ticket; filling the
-- party closes entry and starts the encounter immediately.
assert(row(2).available and enter(2))
state(2, false, true)
assert(consumed == 1 and entries == 2 and Hero[2].xp_suspended)
assert(not row(1).available and row(1).status == 'Already in progress.' and not enter(1))
api.finish(true)
state(0, false, false)
assert(rewards == 2 and not Hero[1].xp_suspended and not Hero[2].xp_suspended)
assert(not row(1).available and row(1).status == 'Requires a Colosseum Ticket.')

-- Abandoning the entry window resets the roster too, and a later fresh run
-- remains available. Preserve an entrant's previously suspended XP state.
Hero[1].xp_suspended = true
ticket(1)
assert(row(1).available and enter(1))
state(1, true, false)
api.cleanup(1)
state(0, false, false)
assert(Hero[1].xp_suspended and not row(1).available)
ticket(1)
assert(row(1).available and enter(1))
state(1, true, false)
local pending = timers[#timers]
assert(pending.delay == 60 and not pending.cancelled)
pending.fn()
state(1, false, true)
api.finish(false)
state(0, false, false)
assert(not row(2).available and consumed == 3 and entries == 4)
print('PASS: actual Director menu before first ticket, ticket requirements, open-gate joining, duplicate/active rejection, start timer, completion/abandonment cleanup and re-entry.')
