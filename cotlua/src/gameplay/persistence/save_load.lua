-- Startup transfer is bounded and fail-closed. Only synchronized records alter game state.
OnInit.final("SaveLoad", function(Require)
    Require('Variables')
    Require('GameStatus')
    Require('FileIO')
    Require('Profile')
    Require('Items')
    Require('SaveSchema')
    Require('SaveFormat')
    Require('PersistencePaths')
    Require('Perks')
    -- Restore against a complete catalog, regardless of source-file init order.
    Require('RuntimeItemDefinitions')
    Require('PotionService')
    Require('FactionConsumables')
    Require('BossEquipment')
    Require('MiningMaterials')
    Require('Cosmetics')
    Require('TimerQueue')

    SYNC_PROFILE, SYNC_CHARACTER = 'P', 'C'
    local states = {}
    local list = {[-894554765] = true, [-1291321931] = true}
    local function say(pid, text) DisplayTimedTextToPlayer(Player(pid - 1), 0, 0, 60., text) end
    local function on_load()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local profile = Profile[pid]
        if not profile then
            say(pid, PersistenceLoadErrors[pid] or 'No profile file was found. Start a new profile to create your first character.')
        elseif profile.loading then
            say(pid, 'Your save files are still being verified. Please wait.')
        elseif profile:getSlotsUsed() == 0 then
            say(pid, 'Your profile has no saved characters yet.')
        elseif profile.cannot_load and not DEV_ENABLED then
            say(pid, 'You can only load before leaving the church. Repick in town first.')
        elseif profile.playing then
            say(pid, 'Repick before loading another character.')
        else
            profile:open_dialog()
        end
        return false
    end
    local function on_save()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local profile = Profile[pid]
        if not profile then
            say(pid, PersistenceLoadErrors[pid] or 'Start a profile and choose a character before saving.')
        elseif profile.autosave then
            say(pid, 'Disable autosave before saving manually.')
        else
            profile:save()
        end
        return false
    end
    local function read_code(path)
        local ok, contents = pcall(FileIO.Load, path)
        return ok and SaveFormat.code(contents) or '!read'
    end
    local function send_profile(pid)
        local messages = SaveWire.encodeProfile(read_code(GetProfilePath(pid))) or SaveWire.encodeProfile('!oversized')
        for _, message in ipairs(messages) do BlzSendSyncData(SYNC_PROFILE, message) end
    end
    local function send_characters(profile)
        for slot = 1, MAX_SLOTS do
            if profile.checksums[slot] > 0 then
                local messages = SaveWire.encodeCharacter(slot, read_code(GetCharacterPath(profile.pid, slot)))
                    or SaveWire.encodeCharacter(slot, '!oversized')
                for _, message in ipairs(messages) do BlzSendSyncData(SYNC_CHARACTER, message) end
            end
        end
    end
    local function finish(pid)
        local state = states[pid]
        if state.timer then TimerQueue:disableCallback(state.timer) end
        state.done = true
        PersistenceLoading[pid] = nil
        state.profiles, state.characters = {}, {}
        if Profile[pid] then
            Profile[pid].loading = false
            Profile.notifyStorageChanged(pid)
        end
    end
    local function profile_failure(pid, reason, recovery)
        PersistenceLoadErrors[pid] = 'Profile was not loaded: ' .. reason
            .. ' No characters were loaded. ' .. (recovery or 'Restore a complete matching backup folder.')
        say(pid, PersistenceLoadErrors[pid])
        finish(pid)
    end
    local function sync_profile()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local state = states[pid]
        if not state or state.done or state.received_profile then return false end
        local index, total, chunk = SaveWire.decodeProfile(BlzGetTriggerSyncData())
        if not index then profile_failure(pid, 'Invalid profile transfer.'); return false end
        local code, valid = SaveWire.accept(state.profiles, 1, index, total, chunk)
        if not valid then profile_failure(pid, 'Conflicting profile transfer.'); return false end
        if not code then return false end
        state.received_profile = true
        if code == '!missing' then
            PersistenceLoadErrors[pid] = 'No profile file was found. Start a new profile to create your first character.'
            finish(pid)
            return false
        end
        local reason = SaveFormat.fileError(code)
        if reason then
            profile_failure(pid, reason, code == '!legacy' and 'Start a new profile for this version; old beta saves cannot be imported.' or nil)
            return false
        end
        if not Profile.load(code, pid) then finish(pid); return false end
        local profile = Profile[pid]
        profile.loading = true
        state.remaining = profile:getSlotsUsed()
        if state.remaining == 0 then finish(pid)
        elseif GetLocalPlayer() == Player(pid - 1) then send_characters(profile) end
        return false
    end
    local function sync_character()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        local state, profile = states[pid], Profile[pid]
        if not state or state.done or not state.received_profile or not profile then return false end
        local slot, index, total, chunk = SaveWire.decodeCharacter(BlzGetTriggerSyncData())
        if not slot or profile.checksums[slot] == 0 or state.received[slot] then return false end
        local code, valid = SaveWire.accept(state.characters, slot, index, total, chunk)
        if not valid then code = '!format' end
        if not code then return false end
        state.received[slot] = true
        state.remaining = state.remaining - 1
        profile:preload_character(code, slot)
        if state.remaining == 0 then finish(pid) end
        return false
    end
    local load_trigger, save_trigger, profile_trigger, character_trigger = CreateTrigger(), CreateTrigger(), CreateTrigger(), CreateTrigger()
    TriggerAddCondition(load_trigger, Filter(on_load))
    TriggerAddCondition(save_trigger, Filter(on_save))
    TriggerAddCondition(profile_trigger, Filter(sync_profile))
    TriggerAddCondition(character_trigger, Filter(sync_character))
    if GAME_STATE == 0 then
        DisplayTimedTextToForce(FORCE_PLAYING, 600., '|cffff0000Save / Load is disabled in single player.|r')
        return
    end
    local user = User.first
    while user do
        local pid, player = user.id, user.player
        if list[StringHash(user.name)] then
            DisplayTimedTextToForce(FORCE_PLAYING, 120., BlzGetItemDescription(PATH_ITEM) .. user.nameColored .. BlzGetItemExtendedTooltip(PATH_ITEM))
        else
            local state = {profiles = {}, characters = {}, received = {}}
            states[pid] = state
            PersistenceLoading[pid] = true
            TriggerRegisterPlayerChatEvent(load_trigger, player, '-load', true)
            TriggerRegisterPlayerChatEvent(save_trigger, player, '-save', true)
            BlzTriggerRegisterPlayerSyncEvent(profile_trigger, player, SYNC_PROFILE, false)
            BlzTriggerRegisterPlayerSyncEvent(character_trigger, player, SYNC_CHARACTER, false)
            state.timer = TimerQueue:callDelayed(120., function()
                if state.done then return end
                local profile = Profile[pid]
                if not state.received_profile or not profile then
                    profile_failure(pid, 'Save transfer timed out.')
                else
                    for slot = 1, MAX_SLOTS do
                        if profile.checksums[slot] > 0 and not state.received[slot] then
                            profile.slot_status[slot] = {state = 'Unavailable', reason = 'Character transfer timed out. Rejoin to retry.'}
                        end
                    end
                    say(pid, 'Some character files could not be verified. Those slots cannot be loaded or overwritten.')
                    finish(pid)
                end
            end)
            if GetLocalPlayer() == player then send_profile(pid) end
        end
        user = user.next
    end
end, Debug and Debug.getLine())
