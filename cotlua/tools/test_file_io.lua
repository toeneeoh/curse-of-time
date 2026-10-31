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
        if mode == 'disabled' then return end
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
        if mode == 'negative' and script == false then return end
        if mode == 'none' or not script then
            local source = disk[resolved]
            if not source then
                if mode == 'negative' then cache[key] = false end
                return
            end
            local lua = assert(source:match('//!beginusercode\r?\n(.-)\r?\n//!endusercode'))
            script = assert(load(lua, resolved, 't', env))
            cache[key] = script
        end
        script()
    end
    assert(loadfile('cotlua/src/framework/wc3/file_io.lua', 't', env))()
    return env, disk, writes, failed, function() return tooltip end
end
for _, mode in ipairs({'none', 'literal', 'canonical', 'collapsed_aliases'}) do
    local env, disk, writes, failed, tooltip = environment(mode)
    local _ENV = env
    assert(FileIO.enabled and FileIO.read_mode == 'immutable')
    local path = 'CoT Nevermore BETA\\Tester\\new-record.pld'
    assert(not FileIO.Load(path))
    local data = 'COTN SAVE 1\nCOT1:' .. string.rep('blank_level_one_', 150)
    assert(FileIO.SaveAsserted(path, data) and FileIO.Load(path) == data)
    local count = #writes
    assert(not FileIO.SaveAsserted(path, data .. '_replacement') and #writes == count,
        'An already-read filename was overwritten')
    assert(tooltip() == 'original tooltip', 'Local read changed the loader ability tooltip')
    disk['broken.pld'] = '//!beginusercode\nerror("broken preload")\n//!endusercode'
    assert(not pcall(FileIO.Load, 'broken.pld') and tooltip() == 'original tooltip',
        'A failed preload left the loader tooltip changed')
    local actual = 'unset'
    failed['CoT Nevermore BETA/Tester/failure.pld'] = 1
    assert(not FileIO.SaveAsserted('CoT Nevermore BETA\\Tester\\failure.pld', 'failed write',
        function(_, _, result) actual = result end))
    assert(actual == nil, 'Actual write failure was hidden')

    -- Real FileIO, cryptography, manifest and storage with engine-style caching.
    MAP_NAME, MAX_SLOTS, GAME_STATE, SAVE_CHANNEL = 'CoT Nevermore BETA', 2, 2, 2
    User = {[0] = {name = 'Tester'}}
    Player, GetPlayerId, GetLocalPlayer, GetTriggerPlayer = function(p) return p end, function(p) return p end, function() return 0 end, function() return 0 end
    GetProfilePath = function() return MAP_NAME .. '\\Tester\\profile.pld' end
    GetCharacterPath = function(_, slot) return MAP_NAME .. '\\Tester\\slot' .. slot .. '.pld' end
    GetSaveHistoryRoot = function() return MAP_NAME .. '\\Tester\\history' end
    local sync, packet = {}, nil
    SyncCallback = function(prefix, callback) sync[prefix] = callback end
    BlzSendSyncData = function(prefix, value) packet = {prefix, value} end
    BlzGetTriggerSyncData = function() return packet[2] end
    TimerQueue = {callDelayed = function() end, disableCallback = function() end}
    local function run(name) assert(loadfile('cotlua/src/gameplay/persistence/' .. name .. '.lua', 't', env))() end
    for _, name in ipairs({'integrity', 'format', 'journal', 'storage'}) do run(name) end
    FileIO.Save(GetProfilePath(), 'old beta profile')
    FileIO.Save(GetCharacterPath(nil, 1), 'old beta character')
    assert(SaveStorage.read(1, 0) == 'old beta profile')
    assert(SaveStorage.read(1, 1) == 'old beta character')
    local result, reason
    local changes = {{path = GetCharacterPath(nil, 1), contents = data}, {path = GetProfilePath(), contents = 'fresh profile'}}
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end, true))
    assert(result == nil); sync[packet[1]]()
    assert(result == true and SaveStorage.read(1, 0) == 'fresh profile')
    assert(FileIO.Load(GetProfilePath()) == 'old beta profile', 'Canonical cached original changed')
    changes[1].contents, changes[2].contents = data .. '_next', 'next profile'
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end))
    sync[packet[1]]()
    assert(result and SaveStorage.read(1, 1) == data .. '_next')
    -- Reload modules while retaining the engine's script cache (same-client rematch).
    run('storage')
    assert(SaveStorage.read(1, 0) == 'next profile' and SaveStorage.read(1, 1) == data .. '_next')
    changes[1].contents, changes[2].contents = data .. '_third', 'third profile'
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end))
    sync[packet[1]](); assert(result and SaveStorage.read(1, 0) == 'third profile')
    failed['CoT Nevermore BETA/Tester/history/commit4.pld'] = 1
    changes[2].contents = 'uncommitted profile'
    assert(SaveStorage.write(1, changes, function(ok, why) result, reason = ok, why end))
    sync[packet[1]]()
    assert(not result and SaveStorage.busy(1) and SaveStorage.read(1, 0) == 'third profile')
    run('storage')
    assert(SaveStorage.read(1, 0) == 'third profile', 'A failed commit published orphan records')
end
for _, mode in ipairs({'negative', 'disabled'}) do
    local env, _, writes = environment(mode)
    assert(not env.FileIO.enabled and env.FileIO.read_mode == 'unsupported')
    assert(env.FileIO.write_enabled == (mode == 'negative'))
    local count = #writes
    assert(not env.FileIO.SaveAsserted('never-write.pld', 'data') and #writes == count)
end
print('PASS: actual generated preload scripts, immutable first-read verification, cached original protection, repeated saves, same-client reload, missing writes and failed commit isolation across four cache modes.')
