-- Run under both LUA_32BITS (Warcraft) and desktop 64-bit Lua.
local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
local F = SaveFormat
for _, value in ipairs({0, 1, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, -1, -0x7FFFFFFF - 1}) do
    assert(F.word(value), 'Valid 32-bit word was rejected: ' .. tostring(value))
end
for _, value in ipairs({0.5, -0.5, 4294967296.0, -2147483904.0, math.huge, -math.huge, '1', false}) do
    assert(not F.word(value), 'Invalid word was accepted: ' .. tostring(value))
end
assert(not F.word(0/0) and not F.word(nil))
local values = {-0x7FFFFFFF - 1, -1, 0, 127, 128, 0x7FFFFFFF}
local code = Compile(1, values)
-- Independently generated with Python's hashlib/hmac and canonical varuint32.
assert(code == 'COT1:468956bce06485e1488de45c146d157a456e948fad847cbcd4415d7435a2184a:gICAgAj_____DwB_gAH_____Bw:d1674e315d60481fc8b1cfe41bfbc4bd1a87bd3957c444e7ae132f772143ec94')
local restored = assert(Decompile(code, Player(0)))
for i, value in ipairs(values) do assert((restored[i] & 0xFFFFFFFF) == (value & 0xFFFFFFFF)) end
-- Raw item words may be signed. Gameplay counts/scalars must still reject negatives.
local hero = HeroData.create()
hero.items[1] = {encode_id = function() return 0xFC000001 end,
    encode_stats = function() return 0x3FFFFFFF end,
    encode_extra = function() return 0x80030000 end,
    encode_state = function() return {0x7FFFFFFF} end, sockets = {}}
local decoded = HeroData.create()
assert(decoded:propagate(assert(Decompile(Compile(1, hero:values()), Player(0)))))
assert(decoded.saved_items[1].id == 0xFC000001 and decoded.saved_items[1].extra == 0x80030000)
local record = assert(F.read(hero:values(), F.CHARACTER))
local bad_header = hero:values(); bad_header[7] = -1
assert(not F.read(bad_header, F.CHARACTER), 'Negative section count accepted')
local sections = {}; for i = 1, 6 do sections[i] = record.sections[i] end
local function rejects(section, index, value)
    local old = sections[section].values[index]
    sections[section].values[index] = value
    assert(not HeroData.create():propagate(F.write(F.CHARACTER, sections)), 'Negative semantic field accepted')
    sections[section].values[index] = old
end
rejects(1, 3, -1) -- level
rejects(2, 2, -1) -- item quality stats (extra is a bitfield, so allowed to be signed)
rejects(2, 5, -1) -- persistent item state
rejects(3, 2, -1) -- wave
rejects(4, 2, -1) -- faction reputation
print('PASS: 32-bit word ranges/bitfields round-trip without admitting negative gameplay counts; maxinteger=' .. math.maxinteger)
