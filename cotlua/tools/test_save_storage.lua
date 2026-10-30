local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
MAP_NAME, GAME_STATE = 'Test', 2
User = {[0] = {name = 'Tester'}}
local disk, callbacks, timers, sent = {}, {}, {}, {}
local fail, readfail = {}, nil
local local_player = 0
GetLocalPlayer = function() return local_player end
GetPlayerId, GetTriggerPlayer = function(p) return p end, function() return 0 end
local received
BlzGetTriggerSyncData = function() return received end
BlzSendSyncData = function(prefix, payload) sent[#sent+1] = {prefix, payload} end
SyncCallback = function(prefix, callback) callbacks[prefix] = callback end
TimerQueue = {callDelayed = function(_, _, callback) timers[#timers+1] = callback; return #timers end,
    disableCallback = function(_, id) timers[id] = false end}
GetProfilePath = function() return 'profile.pld' end
GetCharacterPath = function(_, slot) return 'slot' .. slot .. '.pld' end
FileIO = {Load = function(path) if readfail == path then error('read failure') end; return disk[path] end,
    SaveAsserted = function(path, contents)
        if fail[path] then
            fail[path] = fail[path] - 1
            disk[path] = 'partial write'
            if fail[path] == 0 then fail[path] = nil end
            return false
        end
        if fail.backup and path:find('BACKUP', 1, true) then return false end
        disk[path] = contents; return true
    end}
run('cotlua/src/gameplay/persistence/storage.lua')
local completed, successful, reason
local function complete(ok, why) completed, successful, reason = true, ok, why end
local function ack()
    local message = table.remove(sent, 1)
    assert(message)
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
local copies = {}
for path, value in pairs(disk) do if path:find('BACKUP', 1, true) then copies[value] = true end end
assert(copies.oldprofile and copies.oldchar and copies.untouched, 'Backup lacks a matching profile generation')
completed = false; received = request; callbacks.save_result(); assert(not completed, 'Duplicate ACK accepted')
fail.backup = true
assert(SaveStorage.write(1, writes, complete)); ack()
assert(completed and not successful and reason:find('backup') and disk['slot1.pld'] == 'newchar')
fail.backup, completed = nil, false
disk['slot1.pld'], disk['profile.pld'] = 'oldchar', 'oldprofile'
fail['profile.pld'] = 1
assert(SaveStorage.write(1, writes, complete)); ack()
assert(completed and not successful and disk['profile.pld'] == 'oldprofile' and disk['slot1.pld'] == 'oldchar')
readfail, completed = 'slot2.pld', false
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and disk['profile.pld'] == 'oldprofile')
readfail, completed, local_player = nil, false, 9
assert(SaveStorage.write(1, writes, complete))
assert(#sent == 0 and not completed, 'Remote client performed disk IO')
timers[#timers]()
assert(completed and not successful and reason:find('timed out') and SaveStorage.busy(1))
assert(not SaveStorage.write(1, writes, complete), 'Uncertain disk state permitted another write')
-- A fresh session permits retry. Failed first saves restore explicit absence;
-- failed rollback locks further writes instead of pretending recovery succeeded.
run('cotlua/src/gameplay/persistence/storage.lua')
local_player, completed = 0, false
disk['profile.pld'], disk['slot1.pld'] = nil, nil
fail['profile.pld'] = 1
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and SaveFormat.code(disk['profile.pld']) == '!missing'
    and SaveFormat.code(disk['slot1.pld']) == '!missing')
fail['profile.pld'] = 2
assert(SaveStorage.write(1, writes, complete)); ack()
assert(not successful and reason:find('restoration') and SaveStorage.busy(1))
print('PASS: verified full-profile backups, deferred synced commit, stale/duplicate ACKs, write failure rollback, backup/read failures, remote-client isolation, timeout lock.')
