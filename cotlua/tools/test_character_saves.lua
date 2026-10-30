-- Execute the current character DTO and its real architecture assertions.
-- Host Lua only: no Warcraft item creation, file saves or multiplayer claim.
local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
local read = env.read
local profile = read('cotlua/src/gameplay/persistence/profile.lua')
local first, last
local architecture = read('cotlua/src/devtools/architecture_tests.lua')
local passed = 0
ArchitectureTests = {register = function(name, test)
    local ok, reason = test()
    assert(ok, name .. ': ' .. tostring(reason))
    passed = passed + 1
end}
local function run(name)
    local marker = architecture:find('"' .. name .. '"', 1, true)
    assert(marker, name)
    local start, cursor = nil, 1
    while true do
        local found = architecture:find('    ArchitectureTests.register(', cursor, true)
        if not found or found > marker then break end
        start, cursor = found, found + 1
    end
    local finish = assert(architecture:find('    ArchitectureTests.register(', marker, true))
    assert(load(architecture:sub(start, finish - 1), name, 't', env))()
end
run('unknown character version is rejected')
run('oversized item state is rejected')
run('character saves round-trip and reject incompatible formats')
run('character inventory DTO preserves sparse slots and sockets')
assert(passed == 4)
-- First release rejects beta and truncated/current-invalid records before applying any fields.
local old = HeroData.create(); old.id, old.level = 1, 1
local values = old:values(); values[2] = 0x40000002
assert(not HeroData.create():propagate(values))
local record = assert(SaveFormat.read(old:values(), SaveFormat.CHARACTER))
record.sections[2].values = {1, 0, 0, 0, 999}
local sections = {}; for id = 1, 6 do sections[id] = record.sections[id] end
local ok, reason = HeroData.create():propagate(SaveFormat.write(SaveFormat.CHARACTER, sections))
assert(not ok and reason:find('Invalid item socket count: 999', 1, true))
print('PASS: real DTO architecture callbacks and incompatible/invalid save rejection.')

-- Tickets must encode as empty slots in both inventory and stash, even though
-- their custom rawcode was registered normally. Exercise the real encoder and
-- ItemToIndex policy, then the actual character serializer and DTO snapshot.
FourCC = function(id) return string.unpack('>I4', id) end
SAVE_TABLE = {KEY_ITEMS = {[FourCC('I008')] = 8, [FourCC('I01V')] = 100}}
local helpers = read('cotlua/src/gameplay/items/helpers.lua')
first = assert(helpers:find('    function ItemIsSaveExcluded', 1, true))
last = assert(helpers:find('    ---@type fun(u: unit', first, true))
assert(load(helpers:sub(first, last - 1), 'real item save policy', 't', env))()
local items = read('cotlua/src/gameplay/items/item.lua')
first = assert(items:find('        function thistype:encode_id()', 1, true))
last = assert(items:find('        function thistype:drop(', first, true))
thistype = {}
assert(load(items:sub(first, last - 1), 'real item id encoder', 't', env))()
local item_class = thistype
local function saved_item(code)
    return setmetatable({id = FourCC(code), level = 0, quality = {0, 0},
        encode_stats = function() return 0 end, encode_extra = function() return 0 end}, {__index = item_class})
end
local admission, equipment = saved_item('I008'), saved_item('I01V')
assert(admission:encode_id() == 0 and equipment:encode_id() == 100)
local character = HeroData.create(); character.id, character.level = 1, 1
character.items[9], character.items[10] = admission, equipment
character.stash[1], character.stash[2] = admission, equipment
character:update_saved_items()
assert(not character.saved_items[9] and not character.saved_stash[1])
assert(character.saved_items[10].id == 100 and character.saved_stash[2].id == 100)
local restored = HeroData.create()
assert(restored:propagate(character:values()))
assert(not restored.saved_items[9] and not restored.saved_stash[1])
assert(restored.saved_items[10].id == 100 and restored.saved_stash[2].id == 100)
print('PASS: Colosseum tickets are omitted from inventory/stash saves and snapshots; adjacent equipment remains intact.')
-- Eclipse equipment must remain inside the existing 13-bit native-ID layout.
for _, code in ipairs({'I0OL', 'I0OM', 'I0ON', 'I0OO', 'I0OP', 'I0OQ', 'I0OR',
    'I0OS', 'I0OT', 'I0OY', 'I0OZ', 'I0NX', 'I0NY', 'I0NZ'}) do
    local raw = FourCC(code)
    local index = raw - FourCC('I000')
    assert(index > 0 and index <= 0x1FFF)
    SAVE_TABLE.KEY_ITEMS[raw] = index
    local item = saved_item(code)
    item.level, item.quality = 5, {6, 7}
    character.items[1], character.stash[3] = item, item
    character:update_saved_items()
    assert(restored:propagate(character:values()))
    assert((restored.saved_items[1].id & 0x1FFF) + FourCC('I000') == raw)
    assert(restored.saved_stash[3].id == restored.saved_items[1].id)
end
print('PASS: all fourteen Eclipse equipment IDs preserve identity, upgrade level and quality in the existing character/stash codec.')

-- The normal save gate must also omit explicitly excluded items, while still
-- rejecting unsupported inventory, stash, and socket encodings.
local live_hero = {id = 123}
Hero, Backpack, Unit = {[1] = live_hero}, {[1] = {}}, {[live_hero] = {str = 10, agi = 10, int = 15}}
SAVE_TABLE.KEY_UNITS = {[123] = 1}
GetUnitTypeId = function(unit) return unit.id end
GetHeroLevel, GetCurrency, GetUnitAbilityLevel = function() return 1 end, function() return 0 end, function() return 1 end
Progression = {getXPIntoLevel = function() return 0 end}
TELEPORT_HOME = {id = 456}
MAX_STATS, MAX_GOLD, MAX_PLAT_CRYS, MAX_HONOR, MAX_FACTION, MAX_TIME_PLAYED = 255000, 10000000, 100000, 10000, 10000, 100000
Player, GetLocalPlayer = function(id) return id end, function() return -1 end
DisplayTimedTextToPlayer = function() end
GetObjectName = tostring
GAME_STATE = 0
TimerQueue = {callDelayed = function() return 1 end, disableCallback = function() end}
DoNothing = function() end
local compiled
Compile = function(_, values) compiled = values; return 'test-code' end
thistype = {}
first = assert(profile:find('        function thistype:save_character()', 1, true))
last = assert(profile:find('        function thistype:skin(', first, true))
assert(load(profile:sub(first, last - 1), 'real normal character save', 't', env))()
character.time = 10
local owner_profile = {pid = 1, hero = character, current_slot = 1, character_code = {},
    slot_status = {}, commit_codes = function(self, slot, code, after)
        self.profile_saved = true; self.character_code[slot] = code; after(); return true
    end}
assert(thistype.save_character(owner_profile), 'Explicit unsaveables blocked normal saving')
assert(compiled and owner_profile.profile_saved and owner_profile.character_code[1] == 'test-code')
restored = HeroData.create(); assert(restored:propagate(compiled))
assert(not restored.saved_items[9] and not restored.saved_stash[1] and restored.saved_items[10].id == 100)
local unsupported = saved_item('I999')
character.items[11] = unsupported
assert(not thistype.save_character(owner_profile), 'Unsupported inventory item was silently omitted')
character.items[11] = nil; character.stash[3] = unsupported
assert(not thistype.save_character(owner_profile), 'Unsupported stash item was silently omitted')
character.stash[3] = nil; equipment.sockets = {unsupported}
assert(not thistype.save_character(owner_profile), 'Unsupported socket was silently omitted')
equipment.sockets = {}
print('PASS: normal save accepts explicit exclusions in inventory/stash and rejects unsupported items/sockets.')
