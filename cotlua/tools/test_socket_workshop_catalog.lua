-- Execute the real shop registrations, NPC rows, quotes and virtual purchases.
-- Dialog contents and native item grants are mocked; payment authority is real.
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {global = function(_, f) f(function() end) end, final = function(_, f) f(function() end) end}
Debug = nil
local function source(path) assert(loadfile('cotlua/src/' .. path, 't', env))() end
FourCC, Player, GetPlayerId, GetItem = function(id) return id end, function(pid) return pid end,
    function(pid) return pid end, function(id) return id end
__jarray = function(v) return setmetatable({}, {__index = function() return v end}) end
GOLD, PLATINUM, CRYSTAL, HONOR, FACTION, CURRENCY_COUNT = 0, 1, 2, 3, 4, 5
MAX_INVENTORY_SLOTS = 26
Hero, Profile = {[1] = {alive = true}}, {[1] = {hero = {items = {}}}}
UnitAlive, IsUnitHidden, IsUnitInRange = function(u) return u.alive end, function() return false end, function() return true end
GetUnitTypeId = function(u) return u.id end
UnitRemoveAbility, RegisterPlayerUnitEvent, SyncCallback = function() end, function() end, function() end
TimerQueue = {callDelayed = function() end}
local balance, eligible, opened, upgrades, fail_grant, grants = __jarray(0), true, {}, 0, false, 0
balance[PLATINUM], balance[CRYSTAL] = 20, 100
GetCurrency = function(_, currency) return balance[currency] end
AddCurrency = function(_, currency, amount) balance[currency] = balance[currency] + amount end
GetItemAvailability, GetItemPrice = function() return true end, function() return nil end
ShopAction = {get = function() return nil end}
Socketables = {UNSOCKET_GOLD = 10000000, UNSOCKET_CRYSTALS = 5,
    ADVANCED_CHISEL_PRICE = {crystal = 100},
    getVendorDefinitions = function() return {{key = 'test_gem', name = 'Cut Gem', icon = 'gem'}} end,
    getVendorTooltip = function() return 'A fixed gem.' end,
    VENDOR_PRICE = {platinum = 50, crystal = 5},
    createVendor = function() return true end,
}
SocketServices = {getItems = function() return eligible and {{}} or {} end}
SocketServiceDialogs = {open = function(_, operation) opened[#opened + 1] = operation; return true end}
Town = {openUpgrade = function() upgrades = upgrades + 1 end}
PotionService = {getChaosDonorPresentation = function() return 'Mystery Flask', 'flask', 'A flask.' end}
PlayerAddItemById = function(pid, id)
    assert(pid == 1 and id == 'I00U:0')
    if fail_grant then return nil end
    grants = grants + 1
    return {}
end
source('gameplay/shops/offers.lua')
source('gameplay/shops/registry.lua')
source('gameplay/world/npc_interactions.lua')
source('gameplay/shops/quote.lua')
source('gameplay/shops/transaction.lua')
source('content/shops/socket_workshop.lua')
source('content/shops/evil_shopkeeper.lua')

local anvil, evil = assert(ShopRegistry.get('n006')), assert(ShopRegistry.get('n01F'))
local npc = {id = 'n006', alive = true}
anvil:setCurrent(1, npc)
evil:setCurrent(1, {id = 'n01F', alive = true})
assert(NPCInteractions.select(1, npc))
local rows = NPCInteractions.rows(1)
assert(#rows == 3 and #anvil.offers == 3)
assert(rows[1].key == 'anvil_upgrade' and rows[2].key == 'anvil_unsocket' and rows[3].key == 'anvil_refine')
assert(not anvil:has('offer:anvil_basic_chisel') and not anvil:has('offer:anvil_advanced_chisel'))
assert(rows[2].cost[PLATINUM] == 10 and rows[2].cost[CRYSTAL] == 5)
assert(not rows[2].detail:find('Platinum', 1, true) and rows[2].detail:find('intact', 1, true))
assert(not rows[1].cost and not rows[3].cost)

-- The cost row is informational. Opening Unsocket or Refine spends nothing;
-- their final confirmation continues to own the actual quote and payment.
local function run(key)
    local session = NPCInteractions.sessions[1]
    return NPCInteractions.execute(1, session.serial, session.revision, key)
end
assert(run('anvil_upgrade') and upgrades == 1)
assert(run('anvil_unsocket') and opened[1] == 'unsocket')
assert(run('anvil_refine') and opened[2] == 'refine')
assert(balance[PLATINUM] == 20 and balance[CRYSTAL] == 100)
eligible = false
rows = NPCInteractions.rows(1)
assert(not rows[2].available and rows[2].cost[CRYSTAL] == 5 and not run('anvil_unsocket'))
assert(#opened == 2 and balance[CRYSTAL] == 100)

local advanced = assert(evil.item_by_id['offer:evil_advanced_chisel'])
assert(advanced:getPrice(1)[CRYSTAL] == 100 and advanced:getPrice(1)[PLATINUM] == 0)
CHAOS_MODE = false
assert(not advanced.catalog_visible() and not ShopQuote.evaluate(evil, advanced, 1).can_buy)
assert(not ShopTransaction.commit(evil, advanced, 1).can_buy and grants == 0 and balance[CRYSTAL] == 100)
CHAOS_MODE = true
RefreshEvilShopkeeperCatalog()
assert(advanced.catalog_visible() and ShopQuote.evaluate(evil, advanced, 1).can_buy)
fail_grant = true
assert(not ShopTransaction.commit(evil, advanced, 1).can_buy and balance[CRYSTAL] == 100 and grants == 0)
fail_grant = false
assert(ShopTransaction.commit(evil, advanced, 1).can_buy and balance[CRYSTAL] == 0 and grants == 1)
assert(not ShopTransaction.commit(evil, advanced, 1).can_buy and grants == 1)
assert(evil:has('offer:test_gem') and evil:has('offer:evil_mystery_epic_flask'))
print('PASS: three Anvil services, separate Unsocket display price, confirmation-owned payment, unavailable service tooltips, and Chaos-only Advanced Chisel at the Evil Shopkeeper for 100 crystals with failed-grant protection.')
