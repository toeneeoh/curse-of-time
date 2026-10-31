-- Local disk results become authoritative only through a validated sync reply.
OnInit.final("SaveStorage", function(Require)
    Require('FileIO')
    Require('PlayerSync')
    Require('TimerQueue')
    Require('PersistencePaths')
    Require('SaveFormat')
    Require('SaveJournal')
    Require('SaveIntegrity')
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
    -- This state is strictly local. Only the matching synchronized ACK changes
    -- profile/gameplay state. Every generation reuses immutable record references.
    local heads = {}
    local function marker(root, generation) return root .. '\\commit' .. generation .. '.pld' end
    local function record(root, ref) return root .. '\\records\\' .. ref.token .. '.pld' end
    local function owner(pid) return User[pid - 1].name end
    local function head(pid)
        if heads[pid] then return heads[pid] end
        local root = GetSaveHistoryRoot(pid)
        local function present(n) return FileIO.Load(marker(root, n)) ~= nil end
        local low, high = 0, 1
        while high <= SaveJournal.MAX_GENERATION and present(high) do low, high = high, high * 2 end
        high = math.min(high, SaveJournal.MAX_GENERATION + 1)
        while low + 1 < high do
            local middle = low + (high - low) // 2
            if present(middle) then low = middle else high = middle end
        end
        local state = {generation = low, root = root}
        if low > 0 then
            state.manifest = FileIO.Load(marker(root, low))
            state.refs = SaveJournal.decode(state.manifest, owner(pid), low)
            if not state.refs then state.error = '!journal' end
        end
        heads[pid] = state
        return state
    end
    local function read(pid, slot)
        local state = head(pid)
        if state.error then return nil, state.error end
        if state.refs then
            local ref = state.refs[slot]
            if not ref then return nil end
            local contents = FileIO.Load(record(state.root, ref))
            if type(contents) ~= 'string' or #contents > 51000
                or SaveIntegrity.sha256(contents) ~= ref.hash then return nil, '!record' end
            return contents
        end
        return FileIO.Load(slot == 0 and GetProfilePath(pid) or GetCharacterPath(pid, slot))
    end
    function SaveStorage.read(pid, slot)
        local ok, contents, reason = pcall(read, pid, slot)
        if not ok then return nil, '!read' end
        return contents, reason
    end
    local function perform(pid, id, writes, reset)
        if FileIO.enabled == false then return 'io' end
        local state = head(pid)
        if state.error and not reset then return 'damaged' end
        if state.generation >= SaveJournal.MAX_GENERATION then return 'limit' end
        local generation = state.generation + 1
        local stamp = os.date('%Y%m%d_%H%M%S') .. '-' .. math.floor(os.clock() * 1000.) .. '-' .. id
        local token = 'g' .. generation .. '-' .. stamp
        local base = MAP_NAME .. '\\BACKUP\\' .. owner(pid) .. '\\' .. token
        local refs, changes = {}, {}
        -- Preserve the complete previous generation before preparing new records.
        -- A confirmed new profile can replace damaged data; its originals remain
        -- in history and a raw copy of any known records is retained as evidence.
        local backup_refs = {}
        for slot = 0, MAX_SLOTS do
            local ref = state.refs and state.refs[slot]
            local ok, contents = true, nil
            if ref then ok, contents = pcall(FileIO.Load, record(state.root, ref))
            elseif state.generation == 0 then
                ok, contents = pcall(FileIO.Load, slot == 0 and GetProfilePath(pid) or GetCharacterPath(pid, slot))
            end
            if not ok then return 'backup' end
            if ref then
                -- Preserve damaged/missing slots as damaged; do not repair their
                -- hashes or prevent an otherwise valid character from saving.
                backup_refs[slot] = {token = 'backup-' .. slot, hash = ref.hash}
            end
            if contents ~= nil then
                if ref then
                    if not verified(record(base .. '\\history', backup_refs[slot]), contents) then return 'backup' end
                else
                    local name = slot == 0 and 'profile.pld' or ('slot' .. slot .. '.pld')
                    if not verified(base .. '\\' .. name, contents) then return 'backup' end
                end
            end
            if not reset and state.refs then refs[slot] = state.refs[slot] end
            -- Canonical files are read only: import untouched originals into the
            -- first immutable generation rather than overwriting cached paths.
            if not reset and state.generation == 0 and contents ~= nil then changes[slot] = contents end
        end
        if backup_refs[0] then
            if not verified(marker(base .. '\\history', 1), SaveJournal.encode(owner(pid), 1, backup_refs)) then return 'backup' end
        elseif state.manifest then
            if not verified(base .. '\\damaged-commit.pld', state.manifest) then return 'backup' end
        end
        local seen = {}
        for _, write in ipairs(writes) do
            local slot
            for index = 0, MAX_SLOTS do
                local path = index == 0 and GetProfilePath(pid) or GetCharacterPath(pid, index)
                if write.path == path then slot = index; break end
            end
            if slot == nil or seen[slot] or type(write.contents) ~= 'string' or #write.contents > 51000 then return 'write' end
            seen[slot], changes[slot] = true, write.contents
        end
        if not seen[0] then return 'write' end
        for slot = 0, MAX_SLOTS do
            local contents = changes[slot]
            if contents ~= nil then
                local ref = {token = token .. '-' .. slot, hash = SaveIntegrity.sha256(contents)}
                if not verified(record(state.root, ref), contents) then return 'write' end
                refs[slot] = ref
            end
        end
        -- The commit is the only publication point. Earlier records/manifests
        -- are never overwritten, including after a partial or failed save.
        local manifest = SaveJournal.encode(owner(pid), generation, refs)
        if not verified(marker(state.root, generation), manifest) then return 'recovery' end
        heads[pid] = {generation = generation, root = state.root, refs = refs, manifest = manifest}
        if DevLog and DevLog.write then DevLog.write('SAVE_IO', 'committed generation=' .. generation .. ' player=' .. pid) end
        return 'ok'
    end
    local reasons = {
        io = 'Saving is unavailable: Warcraft could not verify a new file. Existing saves were not changed. Please report the runtime log.',
        backup = 'Save cancelled: the safety backup could not be verified. Existing saves were not changed.',
        write = 'Save failed while verifying new records. Your previous save is intact; your progress was not saved.',
        recovery = 'The new save commit could not be verified. Previous saves are intact. Restart Warcraft and check your files; restore a complete matching BACKUP folder if needed.',
        damaged = 'The current save commit is damaged. Restore a complete matching BACKUP folder or explicitly start a new profile.',
        limit = 'Save history has reached its supported limit. Preserve your files and report the runtime log.',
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
    function SaveStorage.write(pid, writes, complete, reset)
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
            local ok, status = pcall(perform, pid, id, writes, reset)
            if not ok and DevLog and DevLog.write then DevLog.write('SAVE_IO', 'transaction error player=' .. pid .. ' ' .. tostring(status)) end
            BlzSendSyncData('save_result', id .. ':' .. (ok and status or 'recovery'))
        end
        return true
    end
end)
