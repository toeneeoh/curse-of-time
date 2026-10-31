local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
MAP_NAME, GAME_STATE = 'Test', 2
User = {[0] = {name = 'Tester'}}
run('cotlua/src/gameplay/persistence/journal.lua')
local disk, callbacks, timers, sent = {}, {}, {}, {}
local failure, readfail, io_count = nil, nil, 0
local local_player, received = 0, nil
GetLocalPlayer = function() return local_player end
GetPlayerId, GetTriggerPlayer = function(p) return p end, function() return 0 end
BlzGetTriggerSyncData = function() return received end
BlzSendSyncData = function(prefix, payload) sent[#sent+1] = {prefix, payload} end
SyncCallback = function(prefix, callback) callbacks[prefix] = callback end
TimerQueue = {callDelayed = function(_, _, callback) timers[#timers+1] = callback; return #timers end,
    disableCallback = function(_, id) timers[id] = false end}
GetProfilePath = function() return 'profile.pld' end
GetCharacterPath = function(_, slot) return 'slot' .. slot .. '.pld' end
GetSaveHistoryRoot = function() return 'Test\\Tester\\history' end
FileIO = {enabled = true, read_mode = 'immutable', Load = function(path)
        io_count = io_count + 1
        if readfail == path then error('read failure') end
        return disk[path]
    end, SaveAsserted = function(path, contents)
        io_count = io_count + 1
        assert(disk[path] == nil, 'An existing file was overwritten: ' .. path)
        if failure and failure(path) then return false end
        disk[path] = contents; return true
    end}
local function reload() run('cotlua/src/gameplay/persistence/storage.lua') end
reload()
local completed, successful, reason
local function complete(ok, why) completed, successful, reason = true, ok, why end
local function ack()
    local message = assert(table.remove(sent, 1))
    received = message[2]; callbacks[message[1]]()
end
local writes = {{path = 'slot1.pld', contents = 'newchar'}, {path = 'profile.pld', contents = 'newprofile'}}
disk['profile.pld'], disk['slot1.pld'], disk['slot2.pld'] = 'oldprofile', 'oldchar', 'untouched'
assert(SaveStorage.write(1, writes, complete))
assert(not completed and SaveStorage.busy(1), 'Local IO changed synchronized state')
assert(not SaveStorage.write(1, writes, complete), 'Concurrent write was accepted')
local request = sent[1][2]
received = '999:ok'; callbacks.save_result(); assert(not completed, 'Stale ACK accepted')
ack(); assert(completed and successful and not SaveStorage.busy(1))
assert(disk['profile.pld'] == 'oldprofile' and disk['slot1.pld'] == 'oldchar', 'Originals changed')
assert(SaveStorage.read(1, 0) == 'newprofile' and SaveStorage.read(1, 1) == 'newchar')
assert(SaveStorage.read(1, 2) == 'untouched')
local copies = {}
for path, value in pairs(disk) do if path:find('BACKUP', 1, true) then copies[value] = true end end
assert(copies.oldprofile and copies.oldchar and copies.untouched, 'Backup lacks a matching profile generation')
completed = false; received = request; callbacks.save_result(); assert(not completed, 'Duplicate ACK accepted')
failure = function(path) return path:find('BACKUP', 1, true) end
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and reason:find('backup') and SaveStorage.read(1, 0) == 'newprofile')
failure = function(path)
    if not path:find('BACKUP', 1, true) and path:find('records', 1, true) then disk[path] = 'partial'; return true end
end
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and reason:find('previous save is intact') and not SaveStorage.busy(1))
assert(not disk['Test\\Tester\\history\\commit2.pld'])
failure = nil
writes[1].contents, writes[2].contents = 'nextchar', 'nextprofile'
assert(SaveStorage.write(1, writes, complete)); ack(); assert(successful)
local first = assert(SaveJournal.decode(disk['Test\\Tester\\history\\commit1.pld'], 'Tester', 1))
local second = assert(SaveJournal.decode(disk['Test\\Tester\\history\\commit2.pld'], 'Tester', 2))
assert(first[2].token == second[2].token, 'Untouched record was needlessly rewritten')
reload()
assert(SaveStorage.read(1, 0) == 'nextprofile' and SaveStorage.read(1, 2) == 'untouched')
-- Verify that a backup is independently loadable when restored as a whole folder.
local restore
for path in pairs(disk) do
    local prefix = path:match('^(Test\\BACKUP\\.-)\\history\\commit1%.pld$')
    if prefix then restore = prefix end
end
assert(restore)
local live = disk; disk = {}
for path, value in pairs(live) do
    if path:sub(1, #restore + 1) == restore .. '\\' then disk['Test\\Tester\\' .. path:sub(#restore + 2)] = value end
end
reload(); assert(SaveStorage.read(1, 0) == 'newprofile' and SaveStorage.read(1, 2) == 'untouched')
disk = live; reload()
-- Corruption is isolated to a character; valid characters can still be saved.
local bad_path = 'Test\\Tester\\history\\records\\' .. second[2].token .. '.pld'
disk[bad_path] = 'corrupt'
local value, error_code = SaveStorage.read(1, 2)
assert(value == nil and error_code == '!record' and SaveStorage.read(1, 1) == 'nextchar')
assert(SaveStorage.write(1, writes, complete)); ack(); assert(successful)
assert(select(2, SaveStorage.read(1, 2)) == '!record', 'A damaged character was silently repaired')
-- A failed commit does not publish its new records and locks further writes.
failure = function(path)
    if path == 'Test\\Tester\\history\\commit4.pld' then disk[path] = 'partial commit'; return true end
end
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and SaveStorage.busy(1) and SaveStorage.read(1, 0) == 'nextprofile')
failure = nil; reload()
assert(select(2, SaveStorage.read(1, 0)) == '!journal', 'Corrupt newest commit fell back to an old save')
assert(SaveStorage.write(1, writes, complete)); ack(); assert(not successful and reason:find('damaged'))
-- Explicit profile replacement ignores old slots, preserving the old files.
assert(SaveStorage.write(1, writes, complete, true)); ack(); assert(successful)
assert(SaveStorage.read(1, 2) == nil and disk['Test\\Tester\\history\\commit4.pld'] == 'partial commit')
reload(); assert(SaveStorage.read(1, 0) == 'nextprofile')
FileIO.enabled = false
assert(SaveStorage.write(1, writes, complete)); ack(); assert(not successful and reason:find('verify a new file'))
FileIO.enabled = true
-- Remote clients never perform local disk IO. An uncertain result locks saves.
local_player, completed = 9, false
local before = io_count
assert(SaveStorage.write(1, writes, complete))
assert(#sent == 0 and not completed and io_count == before, 'Remote client performed disk IO')
timers[#timers]()
assert(completed and not successful and reason:find('timed out') and SaveStorage.busy(1))
assert(not SaveStorage.write(1, writes, complete))
-- Discovery remains logarithmic for long, dense histories, including the cap.
local_player = 0
local manifest = disk['Test\\Tester\\history\\commit5.pld']
for _, count in ipairs({1, 2, 3, 4, 5, 31, 32, 33, 1023, 65535, SaveJournal.MAX_GENERATION}) do
    disk = setmetatable({}, {__index = function(_, path)
        local generation = tonumber(path:match('^Test\\Tester\\history\\commit(%d+)%.pld$'))
        if generation and generation <= count then
            if generation == count then return SaveJournal.encode('Tester', count, {[0] = second[0]}) end
            return manifest
        end
    end})
    reload(); io_count = 0
    assert(select(2, SaveStorage.read(1, 0)) == '!record')
    assert(io_count < 50, 'History discovery scanned linearly')
end
print('PASS: immutable generations, complete restorable backups, deferred synced commits, stale/duplicate ACKs, partial writes, isolated corruption, explicit replacement, same-client reload, remote isolation, timeout lock and logarithmic discovery.')
