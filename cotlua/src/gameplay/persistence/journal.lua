-- Immutable commit manifests. References bind exact record bytes and never contain paths.
OnInit.global("SaveJournal", function(Require)
    Require('Variables')
    Require('SaveFormat')
    Require('SaveIntegrity')
    SaveJournal = {MAX_GENERATION = 1048575}
    local key = 'CoT Nevermore storage journal v1'
    local function token(value)
        return type(value) == 'string' and #value >= 1 and #value <= 80
            and value:match('^[%w_-]+$') ~= nil
    end
    local function hash(value)
        return type(value) == 'string' and #value == 64 and value:match('^[0-9a-f]+$') ~= nil
    end
    function SaveJournal.encode(owner, generation, refs)
        assert(SaveFormat.integer(generation, 1, SaveJournal.MAX_GENERATION))
        local lines = {'COTN JOURNAL 1', tostring(SAVE_CHANNEL), tostring(generation), SaveIntegrity.sha256(owner)}
        for slot = 0, MAX_SLOTS do
            local ref = refs[slot]
            if ref then
                assert(token(ref.token) and hash(ref.hash))
                lines[#lines + 1] = slot .. ':' .. ref.token .. ':' .. ref.hash
            end
        end
        local body = table.concat(lines, '\n') .. '\n'
        return body .. SaveIntegrity.hmac(key, body)
    end
    function SaveJournal.decode(contents, owner, generation)
        if type(contents) ~= 'string' or #contents > 8192 then return nil end
        local body, signature = contents:match('^(.*\n)([0-9a-f]+)$')
        if not body or not hash(signature) or SaveIntegrity.hmac(key, body) ~= signature then return nil end
        local lines = {}
        for line in body:gmatch('([^\n]*)\n') do lines[#lines + 1] = line end
        if lines[1] ~= 'COTN JOURNAL 1' or lines[2] ~= tostring(SAVE_CHANNEL)
            or lines[3] ~= tostring(generation) or lines[4] ~= SaveIntegrity.sha256(owner) then return nil end
        local refs, previous = {}, -1
        for index = 5, #lines do
            local slot, name, digest = lines[index]:match('^(%d+):([%w_-]+):([0-9a-f]+)$')
            slot = tonumber(slot)
            if not SaveFormat.integer(slot, 0, MAX_SLOTS) or slot <= previous
                or not token(name) or not hash(digest) then return nil end
            refs[slot], previous = {token = name, hash = digest}, slot
        end
        if not refs[0] then return nil end
        return refs
    end
end)
