local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
run('cotlua/src/gameplay/persistence/journal.lua')
local refs = {[0] = {token = 'g1-profile', hash = SaveIntegrity.sha256('profile')},
    [40] = {token = 'g1-slot40', hash = SaveIntegrity.sha256('character')}}
local encoded = SaveJournal.encode('Tester', 1, refs)
local decoded = assert(SaveJournal.decode(encoded, 'Tester', 1))
assert(decoded[0].hash == refs[0].hash and decoded[40].token == refs[40].token and not decoded[1])
assert(not SaveJournal.decode(encoded, 'Other player', 1))
assert(not SaveJournal.decode(encoded, 'Tester', 2))
SAVE_CHANNEL = 2
assert(not SaveJournal.decode(encoded, 'Tester', 1)); SAVE_CHANNEL = 1
for index = 1, #encoded do
    assert(not SaveJournal.decode(encoded:sub(1, index - 1) .. '!' .. encoded:sub(index + 1), 'Tester', 1))
end
local function signed(body) return body .. SaveIntegrity.hmac('CoT Nevermore storage journal v1', body) end
local header = 'COTN JOURNAL 1\n1\n1\n' .. SaveIntegrity.sha256('Tester') .. '\n'
local row = '0:g1-profile:' .. refs[0].hash .. '\n'
for _, body in ipairs({header, header .. row .. row, header .. row .. '41:g1-slot:' .. refs[0].hash .. '\n',
    header .. '0:../outside:' .. refs[0].hash .. '\n', header .. row .. '\n', header .. row .. '1:token:bad\n'}) do
    assert(not SaveJournal.decode(signed(body), 'Tester', 1))
end
assert(not SaveJournal.decode(string.rep('x', 8193), 'Tester', 1))
assert(not pcall(SaveJournal.encode, 'Tester', 0, refs))
print('PASS: journal references, sparse slots, owner/channel/generation binding, authenticated corruption, malformed and oversized manifests.')
