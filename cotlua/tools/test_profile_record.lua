local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
local F, R = SaveFormat, ProfileRecord
local profile = {total_time = 1234, perk_budget_seen = 36, perk_reset_available = 1,
    perk_ranks = __jarray(0), perk_node_words = __jarray(0)}
profile.perk_node_words[9] = 1
profile.slot_summaries = {[40] = {hardcore = 1, perk_milestones = 3}}
local keys = {[R.hotkeyID('View Inventory')] = 73, [R.hotkeyID('View Stats')] = 66}
local hashes = {[1] = SaveIntegrity.sha256('character1'), [40] = SaveIntegrity.sha256('character40')}
local function valid_key(key) return key == 0 or (key >= 32 and key <= 127) end
local source = R.encode(profile, hashes, keys)
local function decode(values) return R.decode(values, valid_key) end
local restored = assert(decode(assert(Decompile(Compile(1, source), Player(0)))))
assert(restored.total_time == 1234 and restored.perk_node_words[9] == 1)
assert(restored.slot_hashes[1] == hashes[1] and restored.slot_hashes[40] == hashes[40] and not restored.slot_hashes[2])
assert(restored.hotkeys[R.hotkeyID('View Stats')] == 66)
assert(restored.slot_summaries[40].hardcore == 1 and restored.slot_summaries[40].perk_milestones == 3)
for length = 0, #source - 1 do
    local data = {}; for i = 1, length do data[i] = source[i] end
    assert(not decode(data), 'Truncated profile was accepted')
end
local record = assert(F.read(source, F.PROFILE))
local function malformed(id, values)
    local sections = {}
    for i = 1, 3 do sections[i] = record.sections[i] end
    sections[id] = F.section(id, values)
    return decode(F.write(F.PROFILE, sections))
end
assert(not malformed(1, {40, 9}), 'Invalid occupied flag accepted')
assert(not malformed(1, {40, -1}), 'Negative occupied flag accepted')
assert(not malformed(2, {-1}), 'Negative hotkey count accepted')
assert(not malformed(2, {1, 12, 0xFFFFFFFF}), 'Invalid key accepted')
assert(not malformed(2, {2, 12, 66, 12, 73}), 'Duplicate hotkey accepted')
local progress = {}; for i, value in ipairs(record.sections[3].values) do progress[i] = value end
progress[3] = 2; assert(not malformed(3, progress), 'Invalid reset flag accepted')
progress[3], progress[1] = 1, -1
assert(not malformed(3, progress), 'Negative playtime accepted')
progress[1], progress[#progress] = 1234, -1
assert(not malformed(3, progress), 'Negative perk word accepted')
progress[3] = 1; progress[#progress] = 0x40000000
assert(not malformed(3, progress), 'Overflowing perk word accepted')
-- Exercise the actual profile loader, including no mutations on invalid input.
local source_code = read('cotlua/src/gameplay/persistence/profile.lua')
local a = assert(source_code:find('        function thistype.load(', 1, true))
local b = assert(source_code:find('        ---@return integer', a, true))
Profile, PersistenceLoadErrors = {}, {}
local registrations, created = 0, 0
Profile.create = function(pid)
    created = created + 1
    return {pid = pid, checksums = __jarray(0)}
end
DisplayTimedTextToPlayer = function() end
ValidSavedHotkey = valid_key
SetupDefaultHotkeys = function() registrations = registrations + 1 end
GetHotkeyTable = function() return {{name = 'View Stats'}, {name = 'View Inventory'}} end
local loaded = {}
LoadHotkey = function(_, value, index) loaded[index] = value; registrations = registrations + 1 end
assert(load('local thistype = Profile\n' .. source_code:sub(a, b-1), 'Profile.load', 't', env))()
assert(Profile.load(Compile(1, source), 1))
assert(created == 1 and registrations == 3 and loaded[1] == 66 and loaded[2] == 73)
local previous = Profile[1]
assert(not Profile.load(Compile(1, {123, 0}), 1))
assert(Profile[1] == previous and created == 1 and registrations == 3)
assert(PersistenceLoadErrors[1]:find('Profile was not loaded', 1, true))
print('PASS: full profile/manifest/perk round trip, hotkeys survive registry reordering, malformed records fail before any input/profile changes.')
