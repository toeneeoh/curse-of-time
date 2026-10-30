-- Offline probe of the actual reward functions, with deterministic mean RNG.
-- Used by audit_socket_economy.js; never loaded by the map.
local env = setmetatable({MAX_LEVEL = 500}, {__index = _G}); local _ENV = env
OnInit = {global = function(_, cb) cb(function() end) end, final = function() end}
__jarray = function(value) return setmetatable({}, {__index = function() return value end}) end
local function source(path) assert(loadfile('cotlua/src/' .. path, 't', env))() end
source('gameplay/players/reward_scaling.lua')
source('gameplay/players/progression.lua')
local f = assert(io.open('cotlua/src/gameplay/economy/currency.lua', 'rb'))
local code = f:read('*a'):gsub('\r\n', '\n'); f:close()
local a = assert(code:find('    function AwardGold(', 1, true))
local b = assert(code:find('    ---Quotes a gold-denominated purchase', a, true))
assert(load(code:sub(a,b-1), 'actual AwardGold', 't', env))()
local hero, killed, awarded = {}, {}, 0
Hero, Unit, User = {[1] = hero}, {[hero] = {xp_rate = 100, gold_rate = 0}}, {first = {id = 1}}
GetOwningPlayer, GetPlayerId, player_from_pid = function() return 0 end, function(p) return p end, function() return 0 end
GetUnitLevel, GetHeroLevel = function(unit) return unit.level end, function(unit) return unit.level end
IsBoss = function(unit) return unit.boss end
GetRandomReal = function() return 1. end
GOLD, PLATINUM, PLAT_VALUE = 0, 1, 1000000
AddCurrency = function() end
RuntimeMetrics = {rewards = {currency_writes_saved = 0}}
AwardXP = function() end
RewardNotifications = {kill = function() end, gold = function(_, gold, platinum) awarded = gold + platinum * 1000000. end}
for level = 1, MAX_LEVEL do
    hero.level, killed.level, killed.boss = level, level, nil
    RewardXPGold(killed, {})
    local values = {awarded}
    for difficulty = 1, 3 do
        killed.boss = {difficulty = difficulty}
        RewardXPGold(killed, {})
        values[#values + 1] = awarded
    end
    print(string.format('REWARD,%d,%.9g,%.9g,%.9g,%.9g,%.9g', level, GOLD_TABLE[level], table.unpack(values)))
end
