-- Local disk results become authoritative only through a validated sync reply.
OnInit.final("SaveStorage", function(Require)
    Require('FileIO')
    Require('PlayerSync')
    Require('TimerQueue')
    Require('PersistencePaths')
    Require('SaveFormat')
    SaveStorage = {}
    local pending, sequence, blocked = {}, {}, {}
    local function verified(path, contents)
        local actual
        local ok, success = pcall(FileIO.SaveAsserted, path, contents, function(_, _, readback) actual = readback end)
        if (not ok or success ~= true) and DevLog and DevLog.write then
            DevLog.write('SAVE_IO', 'verification failed file=' .. path .. ' expected_bytes=' .. #contents
                .. ' actual_bytes=' .. (type(actual) == 'string' and #actual or -1)
                .. ' mode=' .. tostring(FileIO.read_mode) .. ' error=' .. (ok and 'mismatch' or tostring(success)))
        end
        return ok and success == true
    end
    local function perform(pid, id, writes)
        if FileIO.enabled == false then return 'io' end
        local base = MAP_NAME .. '\\BACKUP\\' .. User[pid - 1].name .. '\\'
            .. os.date('%Y%m%d_%H%M%S') .. '_' .. id
        local originals = {}
        -- Preserve a matching whole-profile generation, including untouched slots.
        for slot = 0, MAX_SLOTS do
            local path = slot == 0 and GetProfilePath(pid) or GetCharacterPath(pid, slot)
            local ok, contents = pcall(FileIO.Load, path)
            if not ok then return 'backup' end
            originals[path] = contents
            if contents ~= nil then
                local name = slot == 0 and 'profile.pld' or ('slot' .. slot .. '.pld')
                if not verified(base .. '\\' .. name, contents) then return 'backup' end
            end
        end
        for _, write in ipairs(writes) do
            if not verified(write.path, write.contents) then
                local restored = true
                for _, rollback in ipairs(writes) do
                    if not verified(rollback.path, originals[rollback.path] or SaveFormat.EMPTY_FILE) then restored = false end
                end
                return restored and 'write' or 'recovery'
            end
        end
        return 'ok'
    end
    local reasons = {
        io = 'Saving is unavailable: Warcraft could not verify fresh file reads. Files were not changed. Please report the runtime log.',
        backup = 'Save cancelled: the safety backup could not be verified. Existing saves were not changed.',
        write = 'Save failed during write verification. Previous files were restored; your progress was not saved.',
        recovery = 'Save failed and restoration could not be verified. Stop saving and restore a complete matching BACKUP folder.',
        timeout = 'Save confirmation timed out. Disk state is uncertain; restart and check your files before saving again.'
    }
    SyncCallback('save_result', function()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local id, status = BlzGetTriggerSyncData():match('^(%d+):(%a+)$')
        local request = pending[pid]
        if not request or tonumber(id) ~= request.id or (status ~= 'ok' and not reasons[status]) then return false end
        pending[pid] = nil
        TimerQueue:disableCallback(request.timer)
        if status == 'recovery' then blocked[pid] = true end
        request.complete(status == 'ok', reasons[status])
        return false
    end)
    function SaveStorage.busy(pid) return pending[pid] ~= nil or blocked[pid] == true end
    function SaveStorage.write(pid, writes, complete)
        if SaveStorage.busy(pid) or GAME_STATE ~= 2 then return false end
        sequence[pid] = (sequence[pid] or 0) + 1
        local id = sequence[pid]
        local request = {id = id, complete = complete}
        pending[pid] = request
        request.timer = TimerQueue:callDelayed(60., function()
            if pending[pid] ~= request then return end
            pending[pid], blocked[pid] = nil, true
            complete(false, reasons.timeout)
        end)
        if GetLocalPlayer() == Player(pid - 1) then
            local ok, status = pcall(perform, pid, id, writes)
            BlzSendSyncData('save_result', id .. ':' .. (ok and status or 'recovery'))
        end
        return true
    end
end)
