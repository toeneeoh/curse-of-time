-- Real central key dispatcher and NPC routing, with host/guest local views.
local function read(path)
    local f = assert(io.open('cotlua/src/' .. path, 'rb'))
    local source = f:read('*a'):gsub('\r\n', '\n'); f:close(); return source
end
local source = read('gameplay/players/hotkeys.lua')
local function section(first, last)
    local a = assert(source:find(first, 1, true)); local b = assert(source:find(last, a, true))
    return source:sub(a, b - 1)
end
local function replay(local_player)
    local env = setmetatable({}, {__index = _G})
    local _ENV = env
    OnInit = {final = function(_, f) f(function() end) end}
    Debug = nil
    Player, GetPlayerId, GetHandleId = function(p) return p end, function(p) return p end, function(p) return p end
    FourCC = function(id) return id end
    GetLocalPlayer, GetTriggerPlayer = function() return local_player end, function() return 0 end
    Hero = {[1] = {alive = true}}
    GetUnitTypeId, UnitAlive = function(u) return u.id end, function(u) return u.alive end
    IsUnitHidden, IsUnitInRange = function() return false end, function() return true end
    UnitRemoveAbility, RegisterPlayerUnitEvent, SyncCallback = function() end, function() end, function() end
    TimerQueue = {callDelayed = function() end}
    assert(load(read('gameplay/world/npc_interactions.lua'), 'NPC routing', 't', env))()
    local trace, packets = {}, {}
    NPCInteractions.add('guide', {key = 'example', name = 'Example', run = function() error('Key routing bypassed synchronization') end})
    NPCInteractions.registerView({open = function() end, close = function() end,
        activateSlot = function(pid, slot)
            if GetLocalPlayer() == Player(pid - 1) then packets[#packets + 1] = slot end
        end})
    NPCInteractions.select(1, {id = 'guide', alive = true})
    key_mapper, meta_keys, changing_keybinds = {}, {}, {}
    key_state = setmetatable({}, {__index = function(t, pid)
        local row = setmetatable({}, {__index = function() return false end}); rawset(t, pid, row); return row
    end})
    local function bound(_, down) trace[#trace + 1] = 'binding:' .. tostring(down) end
    key_bindings = {[1] = {Q = {bound}, W = {bound}, ['CTRL+W'] = {bound}}}
    meta_shift, meta_ctrl, meta_alt = 1, 2, 4
    alt_recovery_generation = {[1] = 0}
    release_alt_bindings = function() end
    DisplayTextToPlayer = function() end
    unregister_key_binding = function() trace[#trace + 1] = 'unregister' end
    register_key_binding = function(_, key) trace[#trace + 1] = 'rebind:' .. key end
    local code, meta, down
    BlzGetTriggerPlayerKey, BlzGetTriggerPlayerMetaKey, BlzGetTriggerPlayerIsKeyDown =
        function() return code end, function() return meta end, function() return down end
    local input = assert(load(section('    local function update_state', '    local function update_action_tooltip') ..
        section('    local function on_key_input()', '    hotkey_functions =') .. '\nreturn on_key_input',
        'real hotkey dispatcher', 't', env))()
    local function press(key, modifier, is_down)
        code, meta, down = key:byte(), modifier or 0, is_down
        input()
    end
    for index = 1, 12 do
        local key = NPCInteractions.GRID_KEYS:sub(index, index)
        press(key, 0, true)
        press(key, 0, true) -- OS key-repeat must not send another request.
        press(key, 0, false)
    end
    assert(#trace == 0, 'NPC keys also executed a gameplay/custom binding')
    assert(#packets == (local_player == 0 and 12 or 0), 'Grid repeat or foreign-client routing sent extra requests')
    for index, slot in ipairs(packets) do assert(slot == index - 1) end
    press('W', 2, true); press('W', 2, false)
    assert(#trace == 2, 'Modified custom bindings were consumed by the NPC grid')
    changing_keybinds[1] = {key = 'W', func = bound}
    press('Q', 0, true); press('Q', 0, false)
    assert(trace[3] == 'unregister' and trace[4] == 'rebind:Q', 'NPC grid intercepted key rebinding')
    assert(#packets == (local_player == 0 and 12 or 0))
    NPCInteractions.close(1)
    press('W', 0, true); press('W', 0, false)
    assert(#trace == 6 and trace[5] == 'binding:true' and trace[6] == 'binding:false',
        'Normal bindings did not resume after NPC deselection')
    return table.concat(trace, '|')
end
assert(replay(0) == replay(1), 'Local menu state changed shared input-routing behavior')
print('PASS: QWER/ASDF/ZXCV routing, held-key suppression, local-only requests, no duplicate gameplay binding, modified/rebinding precedence and host/guest agreement.')
