-- Actual faction interaction handler; native selection bursts are mocked.
local env = setmetatable({}, {__index = _G}); env._G = env
local _ENV = env
OnInit = {final = function(_, f) f(function() end) end}
__jarray = function(default) return setmetatable({}, {__index = function() return default end}) end
FourCC, Player = function(s) return s end, function(p) return p end
PLAYER_NEUTRAL_PASSIVE, CHAOS_MODE = 15, false
Hero = {[1] = {}, [2] = {}}
User = {first = {id = 1, next = {id = 2}}}
Profile = {registerHeroLoadedAction = function() end}
RegisterCurrencyChangedAction = function() end
RewardNotifications, ResourceChanges = {registerKillAction = function() end}, {registerHealAction = function() end}
EVENT_ON_CLEANUP = {register_action = function() end}
local selected, delayed, messages, prompts = {}, {}, {}, 0
EVENT_ON_UNIT_SELECT = {register_unit_action = function(_, u, callback) selected[u] = callback end}
TimerQueue = {callDelayed = function(_, delay, f) assert(delay == .25); delayed[#delayed + 1] = f end}
CreateUnit, BlzSetUnitName = function() return {} end, function() end
IsUnitInRange = function() return true end
DisplayTextToPlayer = function(p, _, _, message) messages[#messages + 1] = {p, message} end
local f = assert(io.open('cotlua/src/gameplay/factions/faction.lua', 'rb'))
assert(load(f:read('*a'), 'faction.lua', 't', env))(); f:close()
local a = Faction.create(1, 'A', 0, 0, {ICON = 'test'}, 'test')
local b = Faction.create(2, 'B', 0, 0, {ICON = 'test'}, 'test')
Faction.bindView({onSelected = function() end, promptJoin = function() prompts = prompts + 1; return false end})
for _ = 1, 3 do selected[a.leader](a.leader, 1) end
assert(#messages == 1 and #delayed == 1, 'One click burst must produce one Chaos warning')
selected[a.leader](a.leader, 2); assert(#messages == 2, 'Another player must remain independent')
selected[b.leader](b.leader, 1); assert(#messages == 3, 'A different faction must remain clickable')
delayed[1](); selected[b.leader](b.leader, 1)
assert(#messages == 3, 'A stale guard release must not clear a newer interaction')
delayed[3](); selected[b.leader](b.leader, 1); assert(#messages == 4)
delayed[#delayed](); CHAOS_MODE = true
for _ = 1, 3 do selected[b.leader](b.leader, 1) end
assert(prompts == 1, 'Chaos join prompts must also be deduplicated')
print('PASS: faction selection bursts, per-player/per-faction isolation, stale guard releases and Chaos prompts.')
