local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
local source = read('cotlua/src/gameplay/persistence/profile.lua')
local a = assert(source:find('    PersistenceLoading = {}', 1, true))
local b = assert(source:find('    local function move_expire', a, true))
EVENT_ON_CLEANUP = {register_action = function() end}
local messages = {}
DisplayTimedTextToPlayer = function(_, _, _, _, text) messages[#messages+1] = text end
DisplayTextToPlayer = function(_, _, _, text) messages[#messages+1] = text end
MAX_SLOTS, GAME_STATE, DEV_ENABLED, MAP_NAME = 40, 2, false, 'Test'
GetObjectName = function(id) return 'Object' .. id end
BlzGetAbilityIcon, RealToString = tostring, tostring
ModuloInteger = function(a, b) return a % b end
HideHeroSelect = function() end
CUSTOM_ITEM_OFFSET = 1000
ItemIsSaveExcluded = function() return false end
ValidSavedHotkey = function(value) return value == 0 or value == 66 or value == 73 end
GetHotkeyTable = function() return {{name = 'View Stats'}, {name = 'View Inventory'}} end
SaveHotkey = function(_, index) return index == 1 and 66 or 73 end
LoadHotkey, SetupDefaultHotkeys = function() end, function() end
GetProfilePath = function() return 'profile.pld' end
GetCharacterPath = function(_, slot) return 'slot' .. slot .. '.pld' end
local request
SaveStorage = {busy = function() return request ~= nil end, write = function(pid, writes, complete, reset)
    request = {pid = pid, writes = writes, complete = complete, reset = reset}; return true
end}
local function finish(ok)
    local callback = request.complete; request = nil; callback(ok, 'Disk failed')
end
local menu, dialog, setups = nil, nil, 0
CharacterBrowser = {show = function(_, config) menu = config end, hide = function() menu = nil end}
DialogWindow = {create = function(pid, text, callback)
    dialog = {pid = pid, text = text, callback = callback,
        addButton = function() end, display = function() end, destroy = function() end}
    return dialog
end}
CharacterSetup = function() setups = setups + 1 end
assert(load('local hero_loaded_actions = {}\n' .. source:sub(a, b-1), 'Profile class', 't', env))()
local profile = Profile.create(1); Profile[1] = profile
PersistenceLoading[1] = true
Profile.new(1)
assert(not dialog, 'New profile dialog opened during startup transfer')
PersistenceLoading[1] = nil
local hero = HeroData.create(); hero.level = 45
local function item(id, sockets)
    return {encode_id = function() return id end, encode_stats = function() return 12 end,
        encode_extra = function() return 0x80020000 end, encode_state = function() return {4, 7} end,
        sockets = sockets or {}}
end
hero.items[26] = item(123, {item(124)})
hero.stash_rows, hero.stash[22] = 4, item(125)
local code = Compile(1, hero:values())
profile.slot_hashes[1], profile.checksums[1] = SaveIntegrity.sha256(code), 1
assert(profile:preload_character(code, 1))
assert(profile.slot_status[1].state == 'Current')
profile.slot_hashes[2], profile.checksums[2] = SaveIntegrity.sha256('missing'), 1
assert(not profile:preload_character('!missing', 2))
assert(profile.slot_status[2].state == 'Corrupted' and profile.checksums[2] == 1)
profile:open_dialog()
assert(menu.slots[1].status == 'Current' and menu.slots[2].status == 'Corrupted')
menu.on_select(1, 2, false); assert(setups == 0 and not request)
profile:get_empty_slot(); assert(profile.current_slot == 3, 'Damaged slot could be overwritten')
-- Public release 2: the same schema needs an explicit metadata migration.
SAVE_RELEASE, SAVE_RELEASE_NAME = 2, '1.37'
profile.storage[1] = nil; assert(profile:preload_character(code, 1))
assert(profile.slot_status[1].state == 'Outdated')
profile:open_dialog(); local select = menu.on_select
select(1, 1, false)
assert(dialog.text:find('1.36', 1, true) and not request and setups == 0)
dialog.callback(dialog, -1)
assert(not request and profile.character_code[1] == code and setups == 0, 'Cancel changed saved data')
select(1, 1, false); dialog.callback(dialog, 1)
assert(request and #request.writes == 2 and profile.save_pending)
assert(request.writes[1].path == 'slot1.pld' and request.writes[2].path == 'profile.pld')
assert(setups == 0 and profile.character_code[1] == code, 'Migration committed before verified IO')
finish(false)
assert(not profile.save_pending and setups == 0 and profile.character_code[1] == code)
select(1, 1, false); dialog.callback(dialog, 1)
local next_code = SaveFormat.code(request.writes[1].contents)
local next_profile_code = SaveFormat.code(request.writes[2].contents)
finish(true)
assert(setups == 1 and profile.character_code[1] == next_code and not profile.storage[1].outdated)
local upgraded = HeroData.create(); assert(upgraded:propagate(assert(Decompile(next_code, Player(0)))))
assert(upgraded.created_release == 1 and upgraded.saved_release == 2 and upgraded.level == 45)
assert(upgraded.saved_items[26].id == 123 and upgraded.saved_items[26].extra == 0x80020000
    and upgraded.saved_items[26].sockets[1].state[2] == 7 and upgraded.saved_stash[22].id == 125)
local restored_profile = assert(ProfileRecord.decode(assert(Decompile(next_profile_code, Player(0))), ValidSavedHotkey))
assert(restored_profile.slot_hashes[1] == SaveIntegrity.sha256(next_code))
assert(restored_profile.slot_hashes[2] == profile.slot_hashes[2], 'Unrelated damaged slot was discarded')
-- A failed deletion leaves the occupied slot intact; success clears it only after ACK.
profile.current_slot = 2
assert(profile:delete_character()); finish(false)
assert(profile.checksums[2] == 1)
assert(profile:delete_character()); finish(true)
assert(profile.checksums[2] == 0 and not profile.slot_status[2])
-- Explicit new-profile replacement applies once and survives a failed save.
profile.brand_new, profile.replace_storage = true, true
assert(profile:save_profile() and request.reset); finish(false)
assert(profile.replace_storage and profile.brand_new)
assert(profile:save_profile() and request.reset); finish(true)
assert(not profile.replace_storage and profile.brand_new)
assert(profile:save_profile() and not request.reset); finish(true)
print('PASS: reserved corrupt slots, browser status, migration consent/cancel/failure/success, exact fingerprints/version history, verified deletion.')
