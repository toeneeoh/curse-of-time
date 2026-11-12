-- Actual definitions, parser, item math/tooltips/codec and Anvil transactions.
-- Native handles, shop distance and visual/audio calls are mocked.
local env = setmetatable({}, {__index = _G}); local _ENV = env
local function read(path)
    local f = assert(io.open('cotlua/src/' .. path, 'rb')); local text = f:read('*a'):gsub('\r\n', '\n'); f:close(); return text
end
local function source(path) assert(load(read(path), path, 't', env))() end
local function extract(path, first, last)
    local text = read(path); local a = assert(text:find(first, 1, true), first); local b = assert(text:find(last, a + #first, true), last)
    assert(load(text:sub(a, b - 1), path, 't', env))()
end
OnInit = {global = function(_, cb) cb(function() end) end, final = function(_, cb) cb(function() end) end}
enum = function(...) for i, key in ipairs({...}) do env[key] = i end return select('#', ...) end
__jarray = function(value) return setmetatable({}, {__index = function() return value end}) end
array2d = function(value) return setmetatable({}, {__index = function(t,k) local v = __jarray(value); t[k] = v; return v end}) end
FourCC = function(code) return string.unpack('>I4', code) end
Player = function(pid) return pid end
source('config/item_schema.lua'); source('config/stat_schema.lua')
extract('gameplay/items/helpers.lua', '    function ParseItemDefinition', '    ---@type fun(itm: item')
Item, ItemRuntime = {}, {definitions = {}}
thistype, concat, floor = Item, table.concat, math.floor
item_data = function(item) return item.data end
DISPLAY_STATS = {}
for stat = 1, ITEM_ABILITY - 1 do DISPLAY_STATS[#DISPLAY_STATS + 1] = stat end
for _, stat in ipairs({STATUS_RESISTANCE, ITEM_SPELL_AREA, ITEM_SPELL_DURATION, ITEM_DROP_CHANCE}) do DISPLAY_STATS[#DISPLAY_STATS + 1] = stat end
extract('gameplay/items/item.lua', '        function ItemRuntime.applyData', '        ---@type fun(id: string|integer|item')
extract('gameplay/items/item.lua', '        function ItemRuntime.getRarityIndex', '        ---Chooses the more punitive')
extract('gameplay/items/item.lua', '        function Item:cache_stats()', '        local function remove_item_ability')
extract('gameplay/items/item.lua', '        local function format_item_stat_value', '        function thistype:drop(')
ITEM_EXTRA_INFO = {}
for _, name in ipairs({'BlzSetItemSkin','BlzSetItemName','BlzSetItemIconPath','BlzSetItemTooltip','BlzSetItemDescription','BlzSetItemExtendedTooltip'}) do env[name] = function() end end
NotifyItemChanged = function() end
local quality, double, first, second = 0, false, 1, 2
GetRandomInt = function(a,b)
    if a == 0 and b == 63 then return quality end
    if b == 100 then return double and 1 or 100 end
    if b == 22 then return first end
    if b == 21 then return second >= first and second - 1 or second end
    error('Unexpected roll ' .. a .. ',' .. b)
end
local carrier = FourCC('I02Q')
ItemData[carrier] = ParseItemDefinition('Carrier', 'icon', '[tier 2] [type 12]')
ItemToIndex = function(id) return id - CUSTOM_ITEM_OFFSET end
function ItemRuntime.create(id, x, y)
    local item = setmetatable({id = id, obj = {}, alive = true, level = 0, charges = 0,
        sockets = {}, quality = __jarray(0), extra = __jarray(0), persistent_state = {}, x = x, y = y}, {__index = Item})
    ItemRuntime.applyData(item, ItemData[id], true)
    return item
end
function Item:lvl(level) self.level = level; self:update(true) end
function Item:name() return self.data.name end
source('gameplay/items/runtime_item_definitions.lua')
source('gameplay/items/socketables.lua')
assert(#RuntimeItemDefinitions.getAll() == 275, 'Missing/duplicate single and paired definitions')
assert(#Socketables.getVendorDefinitions() == 22)
for index, entry in ipairs(Socketables.stats) do
    quality = 0
    local item = RuntimeItemDefinitions.create(Socketables.getVendorDefinitions()[index])
    local low = item.cached_stats[entry[3]]
    quality = 63
    local other = RuntimeItemDefinitions.create(item.runtime_definition)
    assert(low == entry[6] and other.cached_stats[entry[3]] == low)
    assert(not Socketables.isRolled(item) and #item.persistent_state == 0)
    assert(not Socketables.getVendorTooltip(index):find('[', 1, true), 'Raw formulas in vendor offer')
end
double, quality, first = false, 0, 22
local low = Socketables.createDrop(10, 20, 600)
assert(Socketables.getProperties(low)[1] == ITEM_DROP_CHANCE and low.cached_stats[ITEM_DROP_CHANCE] == 1)
assert(low.tooltip:find('Drop Chance', 1, true) and low.alt_tooltip:find('1%-6%%'))
quality = 63
local high = Socketables.createDrop(10, 20, 600)
assert(high.cached_stats[ITEM_DROP_CHANCE] == 6 and ItemRuntime.getRarityIndex(high) == 1)
double, first, second = true, 1, 3
local paired = Socketables.createDrop(10, 20, 600)
assert(#Socketables.getProperties(paired) == 2 and ItemRuntime.getRarityIndex(paired) == 2)
assert(paired.cached_stats[ITEM_STRENGTH] == 180 and paired.cached_stats[ITEM_INTELLIGENCE] == 180)
paired.persistent_state = {ITEM_STRENGTH, 7}
paired:update(true)
local saved = {id = paired:encode_id(), stats = paired:encode_stats(), extra = paired:encode_extra(), state = paired:encode_state()}
assert(paired.runtime_definition.validate_saved(saved))
quality = 0
local restored = Item.decode(saved.id, saved.stats, saved.extra, saved.state)
assert(restored.runtime_definition == paired.runtime_definition and restored.quality[1] == 63 and restored.quality[2] == 63)
assert(restored.cached_stats[ITEM_STRENGTH] == 180 and restored.persistent_state[2] == 7)
assert(restored.tooltip:find('Refinement locked', 1, true))
restored.persistent_state[2] = 8; assert(paired.persistent_state[2] == 7, 'Shared decoded state')
for _, state in ipairs({{ITEM_MANA, 1}, {ITEM_STRENGTH, 0}, {ITEM_STRENGTH, 1000001}, {ITEM_STRENGTH}, {ITEM_STRENGTH,1,2}}) do
    saved.state = state; assert(not paired.runtime_definition.validate_saved(saved))
end
saved.state = {}; saved.id = saved.id | (1 << 13); assert(not paired.runtime_definition.validate_saved(saved))
-- Quality weighting: all 4096 equally likely input pairs have a 1/4096 perfect result.
local perfect, previous = 0, GetRandomInt
for a = 0, 63 do for b = 0, 63 do
    local count = 0; GetRandomInt = function() count = count + 1; return count == 1 and a or b end
    if Socketables.rollQuality() == 63 then perfect = perfect + 1 end
end end
assert(perfect == 1); GetRandomInt = previous

-- Actual denomination-safe payment and service quote/commit.
GOLD, PLATINUM, CRYSTAL, PLAT_VALUE, MAX_INVENTORY_SLOTS = 0, 1, 2, 1000000, 26
local balance, in_range, fail_remove = {[0] = 500000, [1] = 5000, [2] = 5000}, true, false
GetCurrency = function(_,currency) return balance[currency] end
AddCurrency = function(_,currency,delta) balance[currency] = balance[currency] + delta end
SetCurrency = function(_,currency,value) balance[currency] = value end
extract('gameplay/economy/currency.lua', '    function GetGoldPayment', '    ---@type fun(p: player, flat: integer')
Hero, Profile = {[1] = {}}, {[1] = {hero = {items = {}}}}
UnitAlive = function() return true end
ShopRegistry = {get = function() return {isInRange = function() return in_range end} end}
VerifySlotForType = function(slot) return slot >= 9 end
ValidateItemSlot = function(item, slot) return VerifySlotForType(slot, item.type) end
SoundHandler = function() end
source('gameplay/shops/socket_services.lua')
local function carry(item, slot) item.pid, item.index = 1, slot; Profile[1].hero.items[slot] = item end
paired.persistent_state = {}; carry(paired, 9)
local quote = SocketServices.quote(1, paired, 'refine', ITEM_STRENGTH)
assert(quote.available and quote.price == 50000000 and quote.crystals == 6)
assert(SocketServices.formatPrice(quote) == '50 Platinum + 6 Crystals')
local before_gold, before_platinum, before_crystals = balance[0], balance[1], balance[2]
balance[2] = 5; assert(not SocketServices.commit(1, quote), 'Refinement ignored insufficient crystals')
assert(balance[0] == before_gold and balance[1] == before_platinum and paired.persistent_state[1] == nil)
balance[2] = before_crystals
quality = 0; assert(SocketServices.commit(1, quote))
assert(balance[0] == before_gold and balance[1] == before_platinum - 50 and balance[2] == before_crystals - 6)
assert(paired.cached_stats[ITEM_STRENGTH] < 180 and paired.cached_stats[ITEM_INTELLIGENCE] == 180)
assert(paired.persistent_state[1] == ITEM_STRENGTH and paired.persistent_state[2] == 1)
assert(not SocketServices.commit(1, quote), 'Replayed old quote')
assert(not SocketServices.quote(1, paired, 'refine', ITEM_INTELLIGENCE).available)
quote = SocketServices.quote(1, paired, 'refine', ITEM_STRENGTH)
assert(quote.price == 100000000 and quote.crystals == 12)
paired.persistent_state[2] = 1000000
local capped = SocketServices.quote(1, paired, 'refine', ITEM_STRENGTH)
assert(capped.price == 500000000 and capped.crystals == 60)
paired.persistent_state[2] = 1
carry(high, 11)
local single = SocketServices.quote(1, high, 'refine', ITEM_DROP_CHANCE)
assert(single.available and single.price == 25000000 and single.crystals == 3)
high.persistent_state = {ITEM_DROP_CHANCE, 99}
single = SocketServices.quote(1, high, 'refine', ITEM_DROP_CHANCE)
assert(single.price == 250000000 and single.crystals == 30)
high.persistent_state = {}; Profile[1].hero.items[11] = nil
in_range = false; assert(not SocketServices.commit(1, quote)); in_range = true
Hero[1] = {}; assert(not SocketServices.commit(1, quote), 'Repick accepted old quote')
local fixed = RuntimeItemDefinitions.create(Socketables.getVendorDefinitions()[1]); carry(fixed, 10)
assert(not SocketServices.quote(1, fixed, 'refine', ITEM_STRENGTH).available)
local parent = {alive = true, pid = 1, sockets = {paired}}
carry(parent, 1); Profile[1].hero.items[9] = nil; paired.socketed = true
parent.unsocket = function(self, index)
    if fail_remove then return nil end
    local socket = table.remove(self.sockets, index); socket.socketed = false; carry(socket, 9); return socket
end
quote = SocketServices.quote(1, parent, 'unsocket', 1); assert(quote.available and quote.socket == paired)
assert(quote.price == 10000000 and quote.crystals == 5)
local gold, plat, crystals = balance[0], balance[1], balance[2]
fail_remove = true; assert(not SocketServices.commit(1, quote)); assert(balance[0] == gold and balance[1] == plat and balance[2] == crystals)
fail_remove = false; assert(SocketServices.commit(1, quote))
assert(balance[0] == gold and balance[1] == plat - 10 and balance[2] == crystals - 5)
assert(parent.alive and paired.alive and #parent.sockets == 0 and Profile[1].hero.items[9] == paired)
assert(not SocketServices.commit(1, quote), 'Repeated removal accepted')
parent.sockets = {paired}
for slot = 9, 26 do Profile[1].hero.items[slot] = fixed end
assert(not SocketServices.quote(1, parent, 'unsocket', 1).available, 'Full bags accepted')

-- Real character DTO preserves loose, socketed and stashed gem state and
-- invokes the new logical-definition validator before reconstruction.
local persistence = dofile('cotlua/tools/persistence_test_env.lua')
persistence.CUSTOM_ITEM_OFFSET, persistence.RuntimeItemDefinitions = CUSTOM_ITEM_OFFSET, RuntimeItemDefinitions
persistence.GetObjectName, persistence.ItemIsSaveExcluded = function() return 'Known item' end, function() return false end
local character = persistence.HeroData.create(); character.id, character.level = 1, 200
character.items[9] = paired
character.items[1] = {encode_id = function() return carrier - CUSTOM_ITEM_OFFSET end,
    encode_stats = function() return 0 end, encode_extra = function() return 0 end,
    sockets = {high}, persistent_state = {}}
character.stash[3] = fixed
character:update_saved_items()
local snapshot = persistence.HeroData.create(); assert(snapshot:propagate(character:values()))
assert(snapshot:validate_catalog())
assert(snapshot.saved_items[9].state[2] == 1 and snapshot.saved_items[1].sockets[1].extra == high:encode_extra())
assert(snapshot.saved_stash[3].extra == fixed:encode_extra())
snapshot.saved_items[9].state = {ITEM_MANA, 1}; assert(not snapshot:validate_catalog())
snapshot.saved_items[9].state = {ITEM_STRENGTH, 1}
snapshot.saved_items[1].sockets[1].state = {ITEM_MANA, 1}; assert(not snapshot:validate_catalog())

-- The shared item applicators include gems nested in equipment, and reverse cleanly.
-- Local applicators are exposed only in this test chunk.
local text = read('gameplay/items/item.lua'); local a = assert(text:find('    local STAT_APPLIERS = {}',1,true)); local b = assert(text:find('    local slot_types =',a,true))
local appliers = assert(load(text:sub(a,b-1) .. '\nreturn STAT_APPLIERS', 'stat applicators', 't', env))()
local unit = {drop_rate = 1., mana_regen_flat = 0}
appliers[ITEM_DROP_CHANCE](unit, 1, 6); appliers[ITEM_MANA_REGENERATION](unit, 1, 12)
assert(unit.drop_rate > 1.059 and unit.drop_rate < 1.061 and unit.mana_regen_flat == 12)
appliers[ITEM_DROP_CHANCE](unit, -1, 6); appliers[ITEM_MANA_REGENERATION](unit, -1, 12)
assert(math.abs(unit.drop_rate - 1) < .00001 and unit.mana_regen_flat == 0)

-- Actual socket/unsocket mutations: recache equipped parent bonuses exactly.
is_item_limited = function() return false end
TYPE_SOCKETABLE = 12
local equipped = {drop_rate = 1., bonus_armor = 0, bonus_str = 0, bonus_int = 0}
apply_item_stats = function(item, mult)
    for stat, applier in pairs(appliers) do
        local value = item.cached_stats[stat]
        if value and value ~= 0 then applier(equipped, mult, value, 1.) end
    end
end
extract('gameplay/items/item.lua', '        function thistype:socket(itm)', '        ---@type fun(itm: Item, pid: integer): boolean')
SetItemVisible = function() end
function Item:drop()
    Profile[self.pid].hero.items[self.index] = nil; self.holder, self.index = nil, nil
end
function Item:equip()
    for slot = 9, 26 do
        if not Profile[self.pid].hero.items[slot] then carry(self, slot); self.holder = Hero[self.pid]; return true end
    end
    return false
end
Profile[1].hero.items = {}
local gear = ItemRuntime.create(carrier)
gear.data = ParseItemDefinition('Gear', 'icon', '[tier 12] [type 1] [upg 3] [armor*5]')
ItemRuntime.applyData(gear, gear.data, true); gear:update(true); carry(gear, 1)
gear.holder, gear.equipped = Hero[1], true
apply_item_stats(gear, 1)
carry(high, 9); high.holder = Hero[1]
assert(gear:socket(high) and high.socketed and high.parent == gear)
assert(equipped.drop_rate > 1.059 and equipped.drop_rate < 1.061 and equipped.bonus_armor == 5)
assert(gear:unsocket(1) == high and not high.socketed and not high.parent)
assert(math.abs(equipped.drop_rate - 1) < .00001 and equipped.bonus_armor == 5)

-- Real catalog registration and three-stage dialogs, including stale confirms.
local latest, granted, upgrade_calls
DialogWindow = {create = function(pid, title, callback)
    local dialog = {pid = pid, title = title, callback = callback, count = 0, choices = {}, data = {}}
    function dialog:addButton(label, data) self.count = self.count + 1; self.choices[self.count] = {label = label, data = data} end
    function dialog:destroy() self.destroyed = true end
    function dialog:display() latest = self; return true end
    return dialog
end}
DisplayTextToPlayer = function() end
source('ui/dialogs/socket_service_dialogs.lua')
GetItem = function(id) return id end
source('gameplay/shops/offers.lua'); source('gameplay/shops/registry.lua')
SetItemPrice = function() end
PotionService = {getChaosDonorPresentation = function() return 'Flask', 'icon', 'Flask description' end}
Town = {openUpgrade = function() upgrade_calls = (upgrade_calls or 0) + 1 end}
local npc_actions = {}
NPCInteractions = {add = function(_, action) npc_actions[action.key] = action end}
GetUnitX, GetUnitY = function() return 1 end, function() return 2 end
PlayerAddItem = function(pid, item) granted = item; carry(item, 9) end
PlayerAddItemById = function(_, id) granted = id; return {} end
CHAOS_MODE = false
source('content/shops/evil_shopkeeper.lua'); source('content/shops/socket_workshop.lua')
local evil, anvil = ShopRegistry.get(FourCC('n01F')), ShopRegistry.get(FourCC('n006'))
assert(#evil.offers == 24 and #anvil.offers == 3 and npc_actions.anvil_upgrade
    and npc_actions.anvil_unsocket and npc_actions.anvil_refine)
assert(not npc_actions.anvil_basic_chisel and not npc_actions.anvil_advanced_chisel)

-- Run the exact in-engine contracts that previously reported false failures.
local architecture = read('devtools/architecture_tests.lua')
local first = assert(architecture:find('        if ITEM_LEVEL ~=', 1, true))
local last = assert(architecture:find('        if SPRITE_RARITY', first, true))
local schema_check = assert(load('return function()\n' .. architecture:sub(first, last - 1)
    .. '\nreturn true end', 'actual architecture schema contract', 't', env))()
assert(schema_check())
local drop_stat = ITEM_DROP_CHANCE; ITEM_DROP_CHANCE = 47
assert(not schema_check(), 'Schema check accepted a shifted serialized index')
ITEM_DROP_CHANCE = drop_stat
local eclipse_limit = table.remove(LIMIT_STRING)
assert(not schema_check(), 'Schema check accepted missing Eclipse metadata')
LIMIT_STRING[#LIMIT_STRING + 1] = eclipse_limit
-- Exercise the rest of the same callback too, so one stale expectation cannot
-- conceal another until the next Warcraft run.
local contract = setmetatable({Unit = {}, gg_rct_Main_Map = {}, CreateForce = function() return {} end,
    CreateRegion = function() return {} end, RegionAddRect = function() end,
    GetRectMinX = function() return -100 end, GetRectMaxX = function() return 200 end,
    GetRectMinY = function() return -50 end, GetRectMaxY = function() return 150 end}, {__index = env})
for _, path in ipairs({'config/rawcodes.lua', 'config/hero_definitions.lua', 'config/boss_schema.lua',
    'config/stat_schema.lua', 'gameplay/world/main_map.lua', 'gameplay/players/help_text.lua',
    'ui/hud/hint_config.lua', 'ui/hud/stat_values.lua'}) do
    assert(load(read(path), path, 't', contract))()
end
local units = read('gameplay/world/unit_table.lua')
local ua = assert(units:find('        thistype.MAX_STATUS_RESISTANCE =', 1, true))
local ub = assert(units:find('        ---Registers a subsystem', ua, true))
contract.thistype = contract.Unit
assert(load(units:sub(ua, ub - 1), 'actual status duration formula', 't', contract))()
first = assert(architecture:find('    ArchitectureTests.register("configuration schemas preserve compatibility",', 1, true))
last = assert(architecture:find('    ArchitectureTests.register("spell power, area and duration are independent",', first, true))
local complete_schema_check
contract.ArchitectureTests = {register = function(_, callback) complete_schema_check = callback end}
assert(load(architecture:sub(first, last - 1), 'complete runtime schema contract', 't', contract))()
local valid_schema, schema_reason = complete_schema_check()
assert(valid_schema, schema_reason)
first = assert(architecture:find("                if values[1] == 'n01F' then", 1, true))
last = assert(architecture:find('            end\n\n            local potion_master', first, true))
local evil_check = assert(load('return function(definition) local values = {"n01F"}\n'
    .. architecture:sub(first, last - 1) .. '\nreturn true end', 'actual architecture Evil Shopkeeper contract', 't', env))()
assert(evil_check(evil), 'Pre-Chaos catalog failed the in-engine contract')
local gem_price = evil.offers[1].price
evil.offers[1].price = {platinum = 0, crystal = 5}
assert(not evil_check(evil), 'Catalog check accepted an incorrect gem price')
evil.offers[1].price = gem_price
for index = 1, 22 do
    local offer = evil.offers[index]
    assert(offer.price.platinum == 50 and offer.price.crystal == 5)
    assert(not offer.catalog_visible() and not offer.availability())
end
CHAOS_MODE = true
RefreshEvilShopkeeperCatalog()
assert(evil_check(evil), 'Chaos catalog failed the in-engine contract')
for index = 1, 22 do
    local offer = evil.offers[index]
    assert(offer.catalog_visible() and offer.availability() and offer.purchase(1))
    assert(granted.cached_stats[Socketables.stats[index][3]] == Socketables.stats[index][6], 'Wrong vendor closure/stat')
end
assert(anvil.offers[1].purchase(1) and upgrade_calls == 1)
local advanced = evil.item_by_id['offer:evil_advanced_chisel']
local advanced_price = advanced.price
advanced.price = {crystal = 1}
assert(not evil_check(evil), 'Catalog check accepted an incorrect Advanced Chisel price')
advanced.price = advanced_price
assert(advanced.purchase(1) and granted == 'I00U:0')
assert(advanced.price.crystal == 100 and advanced.price.platinum == nil)
IsUnitInRange = function() return in_range end
anvil:setCurrent(1, {})
Profile[1].hero.items = {}; paired.persistent_state = {}; paired.socketed = false; carry(paired, 9)
balance[0], balance[1], balance[2] = 500000, 5000, 5000
assert(anvil.item_by_id['offer:anvil_refine'].purchase(1) and latest.title == 'Choose a gem to refine')
local function click(index)
    local dialog = latest; dialog.callback(dialog, index, dialog.choices[index].data)
end
click(1); assert(latest.title == 'Refine which property?'); click(1)
assert(latest.title:find('new roll may be lower', 1, true))
gold, plat = balance[0], balance[1]; in_range = false; click(1)
assert(balance[0] == gold and balance[1] == plat and #paired.persistent_state == 0)
in_range = true
assert(SocketServiceDialogs.open(1, 'refine')); click(1); click(1); click(1)
assert(paired.persistent_state[2] == 1 and balance[0] == gold and balance[1] == plat - 50 and balance[2] == 4994)
-- Boss and ordinary-enemy drop routes use the same data-backed factory, and
-- previews expose the unconditional chance from that provider.
BossEquipment = {getPool = function() return nil end}
PotionService.getChaosBossDropChances = function() return 0,0 end
PotionService.getLegendaryChaosPresentation = function() return 'Flask','icon','tooltip' end
local drop_count = 0
LootService = {create = function() end, from = function(factory)
    if factory == Socketables.createDrop then drop_count = drop_count + 1 end
    return {}
end}
GetRandomReal = function() return 0. end
source('gameplay/world/drop_table.lua')
local function gem_entry(boss, multiplier)
    for _, entry in ipairs(DropTable:getBossDropEntries(boss, multiplier)) do if entry.key == 'socket_gem' then return entry end end
end
local boss = {id = FourCC('TEST'), level = 300, difficulty = 1}
assert(gem_entry(boss, 1).chance == .25)
boss.difficulty = 3; assert(gem_entry(boss, 2).chance == 1)
CHAOS_MODE = false; assert(not gem_entry(boss, 1)); CHAOS_MODE = true
boss.level = 100; assert(not gem_entry(boss, 1)); boss.level = 300
DropTable:rollBossDrops(boss, 0, 0, 1); assert(drop_count == 1)
GetType, GetUnitLevel = function() return FourCC('n0tb') end, function() return 200 end
Rates[FourCC('n0tb')] = 0
IsUnitType = function() return false end
RewardItem({}, nil); assert(drop_count == 2)
CHAOS_MODE = false; RewardItem({}, nil); assert(drop_count == 2)

-- Both chisel handlers use the current item identity, logical target data and
-- socket limit, and refuse a consumed chisel or a replacement hero's prompt.
Spell = {define = function() return {} end}
ItemUse = {handlers = {}, register = function(id, def) ItemUse.handlers[id] = def end}
ItemRuntime.define = function() end
GetHeroLevel = function() return 200 end
GetItemName, BlzGetItemIconPath = function() return 'item' end, function() return 'icon' end
source('content/abilities/items/socketing.lua')
Profile[1].hero.items = {}; gear.sockets = {}; gear.equipped = false; carry(gear, 1)
local function chisel(slot)
    local item = {alive = true, sockets = {}, type = 13, obj = {}, holder = Hero[1], data = __jarray(0)}
    function item:destroy() self.alive = false; Profile[1].hero.items[self.index] = nil end
    carry(item, slot); return item
end
local tool = chisel(10); carry(high, 9); high.holder = Hero[1]
assert(ItemUse.handlers.I00K.use(1, tool)); click(1); click(1)
assert(not tool.alive and #gear.sockets == 1)
tool = chisel(10); carry(paired, 9); paired.holder = Hero[1]
latest = nil; assert(ItemUse.handlers.I00K.use(1, tool) and latest == nil and tool.alive, 'Basic chisel accepted an occupied item')
assert(ItemUse.handlers.I00U.use(1, tool)); click(1)
tool:destroy(); click(1); assert(#gear.sockets == 1, 'Consumed chisel accepted')
tool = chisel(10); assert(ItemUse.handlers.I00U.use(1, tool)); click(1)
Hero[1] = {}; click(1); assert(tool.alive and #gear.sockets == 1, 'Repick accepted socket prompt')
assert(ItemUse.handlers.I00U.use(1, tool)); click(1); click(1)
assert(#gear.sockets == 2 and not tool.alive)
local another = RuntimeItemDefinitions.create(Socketables.getVendorDefinitions()[1]); carry(another, 9); another.holder = Hero[1]
tool = chisel(10); assert(ItemUse.handlers.I00U.use(1, tool)); click(1); click(1)
assert(#gear.sockets == 3 and not tool.alive)
tool = chisel(10); latest = nil; assert(ItemUse.handlers.I00U.use(1, tool) and latest == nil and tool.alive)

-- Preserve the Anvil's original upgrade route, with final-state revalidation.
CRYSTAL, balance[2] = 2, 50
balance[0] = 2000000
ModuloInteger = function(a,b) return a % b end
ItemIsUpgradeable = function(item) return item.data[ITEM_UPGRADE_MAX] > item.level end
Town = {isPlayerInServiceArea = function() return in_range end}
DisplayTimedTextToPlayer = function() end
extract('gameplay/world/town.lua', '    --#region upgrade item anvil', '    --#endregion')
Profile[1].hero.items = {}; carry(gear, 1)
Town.openUpgrade(1); click(1)
balance[2] = 0; click(1); assert(gear.level == 0, 'Upgrade spent stale funds')
balance[2] = 50
Town.openUpgrade(1); click(1); click(1)
assert(gear.level == 1 and balance[2] == 49, 'Original upgrade route lost')
Town.openUpgrade(1); click(1); Hero[1] = {}; click(1)
assert(gear.level == 1 and balance[2] == 49, 'Repick accepted an upgrade prompt')
print('PASS: 275 gem identities, fixed vendors, weighted rolls/pairs, real tooltips/codec, saved refinement state, payment, stale quotes, unsocket capacity/rollback and stat application.')
