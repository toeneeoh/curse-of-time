-- Pure profile DTO: validate everything before installing hotkeys or a Profile.
OnInit.global("ProfileRecord", function(Require)
    Require('SaveFormat')
    Require('SaveIntegrity')
    Require('SaveSchema')
    ProfileRecord = {}
    function ProfileRecord.hotkeyID(name) return tonumber(SaveIntegrity.sha256(name):sub(1, 8), 16) end
    function ProfileRecord.encode(profile, hashes, hotkeys, summaries)
        summaries = summaries or profile.slot_summaries or {}
        local slots, keys, progress = {MAX_SLOTS}, {}, {profile.total_time or 0,
            profile.perk_budget_seen or 0, profile.perk_reset_available or 0, PROFILE_PERK_NODE_WORDS}
        for slot = 1, MAX_SLOTS do
            local hash = hashes[slot]
            slots[#slots + 1] = hash and 1 or 0
            if hash then
                local summary = summaries[slot] or {hardcore = 0, perk_milestones = 0}
                slots[#slots + 1] = summary.hardcore
                slots[#slots + 1] = summary.perk_milestones
                assert(#hash == 64 and hash:match('^%x+$'), 'Invalid slot digest')
                for i = 1, 64, 8 do slots[#slots + 1] = tonumber(hash:sub(i, i + 7), 16) end
            end
        end
        local ids = {}
        for id in pairs(hotkeys) do ids[#ids + 1] = id end
        table.sort(ids, function(a, b)
            local ah, bh = (a >> 31) & 1, (b >> 31) & 1
            return ah ~= bh and ah < bh or (ah == bh and (a & 0x7FFFFFFF) < (b & 0x7FFFFFFF))
        end)
        keys[1] = #ids
        for _, id in ipairs(ids) do keys[#keys + 1], keys[#keys + 2] = id, hotkeys[id] end
        for i = 1, PROFILE_PERK_NODE_WORDS do progress[#progress + 1] = profile.perk_node_words[i] or 0 end
        local sections = {SaveFormat.section(1, slots), SaveFormat.section(2, keys), SaveFormat.section(3, progress)}
        for _, extra in ipairs(profile.save_extras or {}) do sections[#sections + 1] = extra end
        return SaveFormat.write(SaveFormat.PROFILE, sections, profile)
    end
    function ProfileRecord.decode(data, validate_key)
        local record, reason = SaveFormat.read(data, SaveFormat.PROFILE)
        if not record then return nil, reason end
        local result = {slot_hashes = {}, slot_summaries = {}, hotkeys = {}, perk_node_words = {},
            created_release = record.created_release, saved_release = record.saved_release,
            outdated = record.outdated, save_extras = record.extras}
        local slots, keys, progress = record.sections[1].values, record.sections[2].values, record.sections[3].values
        if slots[1] ~= MAX_SLOTS then return nil, 'Invalid character slot manifest.' end
        local index = 2
        for slot = 1, MAX_SLOTS do
            local occupied = slots[index]
            index = index + 1
            if occupied ~= 0 and occupied ~= 1 then return nil, 'Invalid character slot record.' end
            if occupied == 1 then
                if not SaveFormat.integer(slots[index], 0, 1) or not SaveFormat.integer(slots[index + 1], 0, 3) then
                    return nil, 'Invalid saved character milestone summary.'
                end
                result.slot_summaries[slot] = {hardcore = slots[index], perk_milestones = slots[index + 1]}
                index = index + 2
                local hash = {}
                for i = 1, 8 do
                    if not slots[index] then return nil, 'Truncated character fingerprint.' end
                    hash[i] = string.format('%08x', slots[index] & 0xFFFFFFFF)
                    index = index + 1
                end
                result.slot_hashes[slot] = table.concat(hash)
            end
        end
        if index ~= #slots + 1 then return nil, 'Unexpected character slot data.' end
        if not SaveFormat.integer(keys[1], 0, 128) or #keys ~= 1 + keys[1] * 2 then return nil, 'Invalid hotkey section.' end
        for i = 2, #keys, 2 do
            if result.hotkeys[keys[i]] or not validate_key(keys[i + 1]) then return nil, 'Invalid saved hotkey.' end
            result.hotkeys[keys[i]] = keys[i + 1]
        end
        if #progress ~= 4 + PROFILE_PERK_NODE_WORDS or progress[4] ~= PROFILE_PERK_NODE_WORDS then
            return nil, 'Invalid profile progression length.'
        end
        if not SaveFormat.integer(progress[1], 0, 10000000) or not SaveFormat.integer(progress[2], 0, 100000)
            or not SaveFormat.integer(progress[3], 0, 1) then return nil, 'Invalid profile progression.' end
        result.total_time, result.perk_budget_seen, result.perk_reset_available = progress[1], progress[2], progress[3]
        for i = 1, PROFILE_PERK_NODE_WORDS do
            local word = progress[4 + i]
            if not SaveFormat.integer(word, 0, 0x3FFFFFFF) then return nil, 'Invalid perk allocation bits.' end
            result.perk_node_words[i] = word
        end
        return result
    end
end)
