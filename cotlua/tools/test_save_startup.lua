local base = dofile('cotlua/tools/persistence_test_env.lua')
local function scenario(mode)
    local env = setmetatable({}, {__index = base})
    env.OnInit = {final = function(_, callback) callback(function() end) end}
    env.OnInit.global = env.OnInit.final
    local messages, queue, triggers, timers, disk, displays = {}, {}, {}, {}, {}, {}
    local user = {id = 1, player = 0, name = 'Tester', nameColored = 'Tester'}
    env.User = {first = user, [0] = user}
    env.GAME_STATE, env.DEV_ENABLED, env.PersistenceLoadErrors, env.PersistenceLoading = 2, false, {}, {}
    env.CreateTrigger = function() local t = {}; triggers[#triggers+1] = t; return t end
    env.TriggerAddCondition = function(trigger, callback) trigger.callback = callback end
    env.Filter = function(f) return f end
    env.TriggerRegisterPlayerChatEvent = function(trigger, _, command) messages[command] = trigger.callback end
    env.BlzTriggerRegisterPlayerSyncEvent = function(trigger, _, prefix) messages[prefix] = trigger.callback end
    env.GetLocalPlayer, env.GetTriggerPlayer = function() return 0 end, function() return 0 end
    env.GetPlayerId = function(p) return p end
    env.StringHash = function() return 99 end
    env.GetProfilePath = function() return 'profile' end
    env.GetCharacterPath = function(_, slot) return 'slot' .. slot end
    env.TimerQueue = {callDelayed = function(_, _, callback) timers[#timers+1] = callback; return #timers end,
        disableCallback = function() end}
    env.DisplayTimedTextToPlayer = function(_, _, _, _, text) displays[#displays+1] = text end
    env.FileIO = {Load = function(path) return disk[path] end}
    env.SaveStorage = {read = function(_, slot) return disk[slot == 0 and 'profile' or ('slot' .. slot)] end}
    env.BlzSendSyncData = function(prefix, payload) queue[#queue+1] = {prefix, payload} end
    local sync_data
    env.BlzGetTriggerSyncData = function() return sync_data end
    local preloads, notifications, opens, loads = {}, 0, 0, 0
    env.Profile = {load = function(code, pid)
        loads = loads + 1
        if mode == 'badprofile' then return false end
        assert(code == 'profile-code', 'Actual first-line disk bug regressed')
        env.Profile[pid] = {pid = pid, checksums = base.__jarray(0), slot_status = {},
            getSlotsUsed = function() return 2 end,
            preload_character = function(_, code, slot) preloads[slot] = code end,
            open_dialog = function() opens = opens + 1 end}
        env.Profile[pid].checksums[1], env.Profile[pid].checksums[3] = 1, 1
        return true
    end, notifyStorageChanged = function() notifications = notifications + 1 end}
    if mode ~= 'missing' and mode ~= 'timeout' then disk.profile = base.SaveFormat.file('profile-code') end
    disk.slot1, disk.slot3 = base.SaveFormat.file('character-code'), ''
    if mode == 'format' then disk.profile = '\nprofile-code' end
    if mode:sub(1, 7) == 'journal' then
        env.GetSaveHistoryRoot = function() return 'history' end
        env.SyncCallback = function(prefix, callback) messages[prefix] = callback end
        assert(load(base.read('cotlua/src/gameplay/persistence/journal.lua'), 'SaveJournal', 't', env))()
        local refs = {}
        for _, slot in ipairs({0, 1, 3}) do
            local token = 'record-' .. slot
            local contents = disk[slot == 0 and 'profile' or ('slot' .. slot)]
            refs[slot] = {token = token, hash = base.SaveIntegrity.sha256(contents)}
            disk['history\\records\\' .. token .. '.pld'] = contents
        end
        disk['history\\commit1.pld'] = env.SaveJournal.encode('Tester', 1, refs)
        if mode == 'journal-header' then disk['history\\commit1.pld'] = 'corrupt manifest' end
        if mode == 'journal-profile' then disk['history\\records\\record-0.pld'] = 'corrupt profile' end
        if mode == 'journal-character' then disk['history\\records\\record-1.pld'] = 'corrupt character' end
        assert(load(base.read('cotlua/src/gameplay/persistence/storage.lua'), 'SaveStorage', 't', env))()
    end
    local schema = base.read('cotlua/src/config/save_schema.lua')
    local first = assert(schema:find('    local SYNC_CHUNK_DATA_SIZE', 1, true))
    local last = assert(schema:find('    SAVE_TABLE = {', first, true))
    assert(load(schema:sub(first, last-1), 'real SaveWire', 't', env))()
    assert(load(base.read('cotlua/src/gameplay/persistence/save_load.lua'), 'SaveLoad', 't', env))()
    assert(messages['-load'] and messages['-save'], 'Commands unavailable while waiting for IO')
    if mode == 'timeout' then
        queue = {}; timers[1]()
        assert(env.PersistenceLoadErrors[1]:find('timed out') and not env.Profile[1]); return
    end
    while #queue > 0 do
        local message = table.remove(queue, 1)
        if mode == 'slot-timeout' and message[1] == 'C' then break end
        sync_data = message[2]; messages[message[1]]()
    end
    if mode == 'ok' or mode == 'journal' or mode == 'journal-character' then
        assert(loads == 1 and preloads[1] == (mode == 'journal-character' and '!record' or 'character-code') and preloads[3] == '!empty')
        assert(not env.Profile[1].loading and notifications == 1)
        messages['-load'](); assert(opens == 1)
        sync_data = '1:1:late'; messages.P(); assert(loads == 1, 'Replay replaced loaded profile')
    elseif mode == 'slot-timeout' then
        assert(env.Profile[1].loading); timers[1]()
        assert(not env.Profile[1].loading and env.Profile[1].slot_status[1].state == 'Unavailable')
    else
        assert(not env.Profile[1] and not next(preloads), 'Invalid profile started character reconstruction')
        assert(loads == (mode == 'badprofile' and 1 or 0))
        if mode == 'format' then
            assert(#displays == 1 and env.PersistenceLoadErrors[1]:find('old beta', 1, true))
            assert(not env.PersistenceLoadErrors[1]:find('Restore', 1, true), 'Wiped beta profile was given corruption recovery advice')
        end
    end
end
for _, mode in ipairs({'ok', 'missing', 'format', 'badprofile', 'timeout', 'slot-timeout', 'journal', 'journal-header', 'journal-profile', 'journal-character'}) do scenario(mode) end
print('PASS: actual startup disk container/transfer, missing and corrupt profile fail-closed, empty character signaling, late replay and timeout handling.')
