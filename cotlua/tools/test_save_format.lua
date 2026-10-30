local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
local I, F = SaveIntegrity, SaveFormat
assert(I.sha256('') == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
assert(I.sha256('abc') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad')
-- RFC 4231 https://www.rfc-editor.org/rfc/rfc4231
assert(I.hmac(string.rep('\11', 20), 'Hi There') == 'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7')
assert(I.hmac('Jefe', 'what do ya want for nothing?') == '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843')
assert(I.hmac(string.rep('\170', 131), 'Test Using Larger Than Block-Size Key - Hash Key First')
    == '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54')
local numbers = {0, 127, 128, 255, 16384, 0x7FFFFFFF, 0xFFFFFFFF}
for i = 1, 2500 do numbers[#numbers + 1] = i % 2 == 0 and 0 or 0x7FFFFFFF end
local code = Compile(1, numbers)
local decoded = assert(Decompile(code, Player(0)))
assert(#numbers == #decoded)
for i, value in ipairs(numbers) do assert(decoded[i] == value) end
assert(not Decompile(code, Player(1)))
assert(not Decompile('old beta', Player(0)))
for i = 1, #code, 31 do
    local replacement = code:sub(i, i) == 'A' and 'B' or 'A'
    assert(not Decompile(code:sub(1, i-1) .. replacement .. code:sub(i+1), Player(0)), 'Mutation accepted')
end
for i = 0, #code, 71 do assert(not Decompile(code:sub(1, i), Player(0))) end
-- Deterministic malformed-input fuzz; must not throw or advance the gameplay RNG.
local seed = 13
for n = 1, 500 do
    local chars = {}
    for i = 1, n % 173 do seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF; chars[i] = string.char(seed % 256) end
    local ok, value = pcall(Decompile, table.concat(chars), Player(0))
    assert(ok and not value)
end
assert(F.code(F.file(code)) == code and F.code(F.file(code) .. '\n') == code)
assert(F.code(nil) == '!missing' and F.code('') == '!empty')
assert(F.code('\nOldBetaCode') == '!legacy')
assert(F.code('\n' .. code) == '!format' and F.code('COTN SAVE 1\n' .. code .. '\nextra') == '!format')
local hero = HeroData.create(); hero.id, hero.level = 1, 75
local values = hero:values()
assert(HeroData.create():propagate(values))
local before = HeroData.create(); before.level = 33
for i = 0, #values - 1 do
    local truncated = {}; for j = 1, i do truncated[j] = values[j] end
    assert(not before:propagate(truncated), 'Truncation accepted at ' .. i)
    assert(before.level == 33, 'Invalid DTO partly applied')
end
local record = assert(F.read(values, F.CHARACTER))
local sections = {}; for i = 1, 6 do sections[i] = record.sections[i] end
sections[7] = {id = 77, version = 3, required = 0, values = {7, 99}}
local optional = assert(F.read(F.write(F.CHARACTER, sections), F.CHARACTER))
assert(optional.extras[1].values[2] == 99)
sections[7].required = 1; assert(not F.read(F.write(F.CHARACTER, sections), F.CHARACTER))
sections[7] = sections[1]; assert(not F.read(F.write(F.CHARACTER, sections), F.CHARACTER))
sections[7] = nil
local newer = F.write(F.CHARACTER, sections); newer[4] = 2
assert(not F.read(newer, F.CHARACTER))
-- Simulate next public release. No beta migration is registered.
SAVE_RELEASE, CHARACTER_SAVE_VERSION = 2, 2
assert(not F.read(values, F.CHARACTER), 'Missing migration was silently accepted')
F.registerMigration(F.CHARACTER, 1, function(old)
    old.schema = 2
    return old
end)
local migrated = assert(F.read(values, F.CHARACTER))
assert(migrated.outdated and migrated.saved_release == 1 and migrated.created_release == 1)
assert(HeroData.create():propagate(values))
local current = assert(F.read(F.write(F.CHARACTER, sections, migrated), F.CHARACTER))
assert(not current.outdated and current.created_release == 1 and current.saved_release == 2)
local bad = F.write(F.CHARACTER, sections); bad[6] = 2
assert(not F.read(bad, F.CHARACTER))
print('PASS: SHA/HMAC vectors, bounded codec, name/integrity checks, file containers, strict sections, atomic DTO validation, and future migration chain.')
