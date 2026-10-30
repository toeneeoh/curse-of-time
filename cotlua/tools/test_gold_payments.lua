-- Exact denomination arithmetic under Warcraft's 32-bit number layout too.
local env = setmetatable({}, {__index = _G})
local _ENV = env
local f = assert(io.open('cotlua/src/gameplay/economy/currency.lua', 'rb'))
local source = f:read('*a'):gsub('\r\n', '\n'); f:close()
local a = assert(source:find('    function GetGoldPayment(', 1, true))
local b = assert(source:find('    ---@type fun(p: player, flat:', a, true))
PLAT_VALUE, GOLD, PLATINUM = 1000000, 0, 1
local balances = {}
GetCurrency = function(_, index) return balances[index] end
SetCurrency = function(_, index, value) balances[index] = value end
DisplayTextToPlayer, player_from_pid = function() end, function(pid) return pid end
assert(load(source:sub(a,b-1), 'real gold payments', 't', env))()
local function check(gold, platinum, cost, left_gold, left_platinum)
    balances[0], balances[1] = gold, platinum
    assert(CanAffordGold(1, cost))
    assert(ChargePlayer(1, cost, ''))
    assert(balances[0] == left_gold and balances[1] == left_platinum,
        'Wrong change for ' .. cost .. ': ' .. balances[0] .. '/' .. balances[1])
end
check(12345, 100000, 625000000, 12345, 99375)
check(0, 2, 1000001, 999999, 0)
check(10000000, 100000, 5000003, 4999997, 100000)
check(999999, 3000, 0x7FFFFFFF, 516352, 853)
check(100, 100000, 0, 100, 100000)
check(0, 100000, 10000000000., 0, 90000)
for _, price in ipairs({1000000000000., -1, .5, math.huge, 0/0, 'free'}) do
    balances[0], balances[1] = 50, 100000
    assert(not ChargePlayer(1, price, ''))
    assert(balances[0] == 50 and balances[1] == 100000, 'Rejected charge changed the balance')
end
-- Shop upgrade quotes and commits use the same mixed-denomination policy.
OnInit = {final = function(_, callback) callback(function() end) end}
Hero, Backpack, TELEPORT_HOME, TELEPORT = {[1] = {}}, {[1] = {}}, {id = 'home'}, {id = 'teleport'}
FourCC = function(id) return id end
GetItem = function(id) return id, id end
GetUnitAbilityLevel = function() return 7 end -- upgrade price: 6.25 million
R2I, Pow, ModuloInteger = math.floor, function(a,b) return a^b end, function(a,b) return a%b end
local levels = {}
SetUnitAbilityLevel = function(_, ability, level) levels[ability] = level end
ITEM_FLAT_HEAL, ITEM_PERCENT_HEAL, ITEM_FLAT_MANA, ITEM_PERCENT_MANA, ITEM_CHARGES = 1, 2, 3, 4, 5
assert(loadfile('cotlua/src/gameplay/shops/services.lua', 't', env))()
balances[0], balances[1] = 0, 100000
local quote = BackpackUpgradeService.quote(1, 'I101')
assert(quote.available and quote.price == 6250000)
assert(BackpackUpgradeService.commit(1, 'I101').available)
assert(levels.home == 8 and levels.teleport == 8 and balances[0] == 750000 and balances[1] == 99993)
print('PASS: exact high-balance payments/change, invalid costs, affordability and backpack upgrades using mixed gold/platinum.')
