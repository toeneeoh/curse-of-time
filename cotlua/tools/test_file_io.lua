-- Execute the generated preload Lua with an engine-style per-path script cache.
local function environment(mode)
    local env = setmetatable({}, {__index = _G}); env._G = env
    local disk, cache, writes, failed = {}, {}, {}, {}
    local tooltip, chunks = 'original tooltip', {}
    local function canonical(path)
        local parts = {}
        for part in path:gsub('\\', '/'):gmatch('[^/]+') do
            assert(part ~= '..', 'Read alias escaped its directory')
            if part ~= '.' then parts[#parts + 1] = part end
        end
        return table.concat(parts, '/')
    end
    env.OnInit = {global = function(_, callback) callback(function() end) end,
        final = function(_, callback) callback(function() end) end}
    env.FourCC = function() return 123 end
    env.os = {date = function(format) return format == '%H%M%S' and '123456' or '20261031_123456' end,
        clock = function() return 12.34 end}
    env.BlzGetAbilityTooltip, env.BlzSetAbilityTooltip = function() return tooltip end, function(_, value) tooltip = value end
    env.PreloadGenClear = function() chunks = {} end
    env.Preload = function(value) assert(#value <= 256); chunks[#chunks + 1] = value end
    env.PreloadGenEnd = function(path)
        path = canonical(path)
        writes[#writes + 1] = path
        if failed[path] then
            failed[path] = failed[path] - 1
            if failed[path] == 0 then failed[path] = nil end
            return
        end
        local lines = {}
        for _, chunk in ipairs(chunks) do lines[#lines + 1] = 'call Preload( "' .. chunk .. '" )' end
        disk[path] = table.concat(lines, '\r\n')
    end
    env.Preloader = function(path)
        local resolved = canonical(path)
        local key = mode == 'canonical' and resolved or
            (mode == 'collapsed_aliases' and path:sub(1, 2) == '.\\' and ('alias:' .. resolved) or path)
        local script = cache[key]
        if mode == 'none' or not script then
            local source = disk[resolved]
            if not source then return end
            local lua = assert(source:match('//!beginusercode\r?\n(.-)\r?\n//!endusercode'))
            script = assert(load(lua, resolved, 't', env))
            cache[key] = script
        end
        script()
    end
    assert(loadfile('cotlua/src/framework/wc3/file_io.lua', 't', env))()
    return env, disk, writes, failed, function() return tooltip end
end
for _, mode in ipairs({'none', 'literal'}) do
    local env, disk, writes, failed, tooltip = environment(mode)
    local _ENV = env
    assert(FileIO.enabled and FileIO.read_mode == (mode == 'none' and 'direct' or 'fresh'))
    local path = 'CoT Nevermore BETA\\Tester\\slot1.pld'
    assert(not FileIO.Load(path))
    local data = 'COTN SAVE 1\nCOT1:' .. string.rep('blank_level_one_', 150)
    FileIO.Save(path, 'old beta data')
    assert(FileIO.Load(path) == 'old beta data')
    assert(FileIO.SaveAsserted(path, data) and FileIO.Load(path) == data, 'Fresh character save returned the old file')
    assert(FileIO.SaveAsserted(path, data .. '_second') and FileIO.Load(path) == data .. '_second')
    assert(tooltip() == 'original tooltip', 'Local read changed the loader ability tooltip')
    local actual
    failed['CoT Nevermore BETA/Tester/slot1.pld'] = 1
    assert(not FileIO.SaveAsserted(path, 'failed write', function(_, _, result) actual = result end))
    assert(actual == data .. '_second', 'Actual write failure was hidden')
    assert(FileIO.SaveAsserted(path, data), 'Retry failed after stale-cache-safe readback')

    -- Run the real storage transaction on top of real FileIO, including rollback.
    MAP_NAME, MAX_SLOTS, GAME_STATE = 'CoT Nevermore BETA', 2, 2
    User, SaveFormat = {[0] = {name = 'Tester'}}, {EMPTY_FILE = 'COTN EMPTY 1'}
    Player, GetPlayerId, GetLocalPlayer, GetTriggerPlayer = function(p) return p end, function(p) return p end, function() return 0 end, function() return 0 end
    GetProfilePath = function() return MAP_NAME .. '\\Tester\\profile.pld' end
    GetCharacterPath = function(_, slot) return MAP_NAME .. '\\Tester\\slot' .. slot .. '.pld' end
    local sync, packet = {}, nil
    SyncCallback = function(prefix, callback) sync[prefix] = callback end
    BlzSendSyncData = function(prefix, value) packet = {prefix, value} end
    BlzGetTriggerSyncData = function() return packet[2] end
    TimerQueue = {callDelayed = function() end, disableCallback = function() end}
    assert(loadfile('cotlua/src/gameplay/persistence/storage.lua', 't', env))()
    FileIO.Save(GetProfilePath(), 'old beta profile')
    assert(FileIO.Load(GetProfilePath()) == 'old beta profile')
    local result, reason
    local changes = {{path = path, contents = data}, {path = GetProfilePath(), contents = 'fresh profile'}}
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end))
    assert(result == nil); sync[packet[1]]()
    assert(result == true and FileIO.Load(GetProfilePath()) == 'fresh profile')
    changes[1].contents = data .. '_next'
    changes[2].contents = 'next profile'
    failed['CoT Nevermore BETA/Tester/profile.pld'] = 1
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end))
    sync[packet[1]]()
    assert(result == false and reason:find('restored'))
    assert(FileIO.Load(path) == data and FileIO.Load(GetProfilePath()) == 'fresh profile', 'Rollback did not restore the prior generation')
end
for _, mode in ipairs({'canonical', 'collapsed_aliases'}) do
    local env, disk, writes = environment(mode)
    assert(not env.FileIO.enabled and env.FileIO.read_mode == 'unsupported', 'Unsupported cache bypass was accepted')
    local count = #writes
    assert(not env.FileIO.SaveAsserted('existing.pld', 'do not write') and #writes == count)
end
print('PASS: actual preload generation, direct/cached readers, multi-write capability probe, fresh level-one save over old files, repeat saves, real write failures, verified rollback and unsupported-client fail-closed behavior.')
