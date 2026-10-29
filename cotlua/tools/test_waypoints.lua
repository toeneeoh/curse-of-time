-- Run actual waypoint gameplay + UI in two isolated Lua client environments.
-- Native pathing, rendering and selection delivery are mocked, not engine-tested.
local function read(file)
    local f = assert(io.open('cotlua/src/' .. file, 'rb'))
    local s = f:read('*a'); f:close(); return s
end
local function client(local_player, shift)
    local e = setmetatable({}, {__index = _G})
    e._G = e
    local frame_count, triggers, buttons, cleanup, loaded = 0, {}, {}, {}, nil
    local sync, poll, trigger_player, trigger_frame, sync_data
    local sent, moves, probe_count = {}, 0, 0
    local in_local_event = false
    local function frame(kind)
        frame_count = frame_count + 1
        return {kind = kind, visible = false}
    end
    e.OnInit = {global = function(_, f) f(function() end) end, final = function(_, f) f(function() end) end}
    e.GetRectCenterX = function(r) return (r[1] + r[3]) * .5 end
    e.GetRectCenterY = function(r) return (r[2] + r[4]) * .5 end
    e.RectContainsUnit = function(r, u) return u.x >= r[1] and u.y >= r[2] and u.x <= r[3] and u.y <= r[4] end
    for _, s in ipairs({{'Town',1152,800},{'Cave_Voyagers',14272,10216},{'Stormwatch',0,14312},{'Ashen_Vanguard',-9216,-13464}}) do
        local x, y, half = s[2] + (shift and 800 or 0), s[3] + (shift and 256 or 0), shift and 96 or 128
        e['gg_rct_Waypoint_' .. s[1]] = {x-half,y-half,x+half,y+half}
    end
    e.Hero, e.Backpack, e.Unit = {}, {}, setmetatable({}, {__index = function(tbl, key)
        assert(not in_local_event); local data = {}; rawset(tbl, key, data); return data
    end})
    for pid = 1, 2 do
        e.Hero[pid] = {x = 1152, y = 800, alive = true, owner = pid - 1}
        e.Backpack[pid] = {x = 1152, y = 800}
    end
    e.Hero[2].x, e.Hero[2].y = 5000, 5000
    e.User = {first = {id = 1, next = {id = 2}}}
    e.Profile = {registerHeroLoadedAction = function(f) loaded = f end}
    e.EVENT_ON_CLEANUP = {register_action = function(_, pid, f) cleanup[pid] = f end}
    e.EVENT_ON_UNIT_SELECT = {register_unit_action = function() error('Waypoints must not open through selection') end}
    e.PLAYER_NEUTRAL_PASSIVE, e.PATHING_TYPE_WALKABILITY = 15, 2
    e.Player, e.GetPlayerId = function(p) return p end, function(p) return p end
    e.GetLocalPlayer, e.GetTriggerPlayer = function() return local_player end, function() return trigger_player end
    e.FourCC = function(id) return id end
    e.GetUnitX, e.GetUnitY = function(u) return u.x end, function(u) return u.y end
    e.UnitAlive, e.IsUnitHidden, e.IsUnitPaused = function(u) return u.alive end,
        function(u) return u.hidden end, function(u) return u.paused end
    e.nodes = {}
    e.CreateUnit = function(owner, id, x, y)
        assert(not in_local_event); assert(id == 'nWPT')
        local u = {x = x, y = y, owner = owner}; e.nodes[#e.nodes + 1] = u; return u
    end
    e.BlzSetUnitName = function(u, name) u.name = name end
    e.DisplayTimedTextToPlayer = function() end
    e.TimerQueue = {callDelayed = function(_, _, f) assert(not in_local_event); poll = f end}
    e.SyncCallback = function(prefix, f) assert(prefix == 'waypoint'); sync = f end
    e.BlzGetTriggerSyncData = function() return sync_data end
    e.BlzSendSyncData = function(prefix, data) assert(in_local_event); sent[#sent + 1] = {prefix, data, trigger_player} end
    e.IsTerrainWalkable = function(x, y)
        assert(not in_local_event, 'Local UI must never run item pathing probes')
        probe_count = probe_count + 1
        return not e.blockAll and (not e.blockPrimary or x ~= 1152)
    end
    e.IsTerrainPathable = function() assert(not in_local_event); return false end
    e.MoveHero = function(pid, x, y)
        assert(not in_local_event); moves = moves + 1; e.Hero[pid].x, e.Hero[pid].y = x, y
    end
    e.SetUnitPosition = function(u, x, y) assert(not in_local_event); u.x, u.y = x, y end
    e.RecallSummons = function(pid) assert(not in_local_event); e.recalled = pid end
    e.effects = {}
    e.AddSpecialEffect, e.DestroyEffect = function(model, x, y)
        assert(not in_local_event); e.effects[#e.effects + 1] = {model = model, x = x, y = y}; return {}
    end, function() end
    e.PanCameraToTimedForPlayer = function() end
    e.SelectUnitSingle = function(u) assert(u.owner == local_player); e.selected = u end
    e.CreateSound = function() assert(not in_local_event); return {} end
    e.GetSoundIsPlaying, e.StartSound = function() return false end, function() end
    e.ORIGIN_FRAME_GAME_UI = 1
    e.FRAMEPOINT_TOPRIGHT, e.FRAMEPOINT_TOPLEFT, e.FRAMEPOINT_BOTTOM, e.FRAMEPOINT_TOP = 1, 2, 3, 4
    e.FRAMEEVENT_CONTROL_CLICK = 1
    e.BlzGetOriginFrame = function() return {} end
    e.BlzCreateFrame = function(kind)
        assert(not in_local_event); local f = frame(kind)
        if kind == 'EscMenuBackdrop' then e.window = f end
        return f
    end
    e.BlzCreateFrameByType = function(kind)
        assert(not in_local_event); local f = frame(kind); if kind == 'GLUETEXTBUTTON' then buttons[#buttons + 1] = f end; return f
    end
    e.BlzFrameSetAbsPoint, e.BlzFrameSetPoint, e.BlzFrameSetSize, e.BlzFrameSetLevel = function() end, function() end, function() end, function() end
    e.BlzFrameSetVisible = function(f, visible) f.visible = visible end
    e.BlzFrameSetText = function(f, text) f.text = text end
    e.BlzFrameSetEnable = function(f, value) f.enabled = value; f.focusToggles = (f.focusToggles or 0) + 1 end
    e.BlzFrameSetTexture = function(f, texture) f.texture = texture end
    local context, named = 0, {}
    e.NextFrameCreateContext = function() assert(not in_local_event); context = context + 1; return context end
    e.BlzGetFrameByName = function(name, index)
        assert(not in_local_event); local key = name .. index
        named[key] = named[key] or {}; return named[key]
    end
    e.FrameAddSimpleTooltip = function() assert(not in_local_event); return {} end
    e.DestroyTrigger = function() end
    e.Condition = function(f) return f end
    e.CreateTrigger = function() assert(not in_local_event); return {} end
    e.BlzTriggerRegisterFrameEvent = function(t, f) triggers[f] = t end
    e.TriggerAddAction = function(t, f) t.action = f end
    e.TriggerAddCondition = function(t, f) t.action = f end
    e.BlzGetTriggerFrame = function() return trigger_frame end
    e.AddToEsc = function(f) e.escape = f end
    local function module(file) assert(load(read(file), file, 't', e))() end
    module('config/overworld_sites.lua')
    module('gameplay/world/waypoints.lua')
    module('framework/ui/simple_button.lua')
    local create_button = e.SimpleButton.create
    e.SimpleButton.create = function(...)
        local button = create_button(...); e.closeButton = button; return button
    end
    module('ui/dialogs/waypoint_view.lua')
    for pid = 1, 2 do loaded(pid, {marker = 'unchanged save object'}) end
    function e.move(pid, site)
        local s = e.OverworldSites[site]; e.Hero[pid].x, e.Hero[pid].y = s.x, s.y
    end
    function e.tick() poll() end
    function e.click(pid, index)
        local count = frame_count
        trigger_player, trigger_frame, in_local_event = pid - 1, buttons[index], true
        triggers[trigger_frame].action()
        in_local_event = false
        assert(frame_count == count, 'No local handle creation')
    end
    function e.close(pid)
        local count = frame_count
        trigger_player, trigger_frame, in_local_event = pid - 1, e.closeButton.frame, true
        triggers[trigger_frame].action()
        in_local_event = false
        assert(frame_count == count, 'Close must not allocate local handles')
    end
    function e.deliver(data, pid) sync_data, trigger_player = data, pid - 1; return sync() end
    function e.reset(pid) cleanup[pid]() end
    function e.reload(pid) loaded(pid, {}) end
    function e.sent() return sent end
    function e.moves() return moves end
    function e.probes() return probe_count end
    function e.row(index) return buttons[index] end
    return e
end
local a, b = client(0), client(1)
local clients = {a, b}
local function each(f) for _, e in ipairs(clients) do f(e) end end
local function message(e, origin, destination)
    return e.Waypoints.getGeneration(1) .. ':' .. e.Waypoints.getSerial(1) .. ':' .. origin .. ':' .. destination
end
each(function(e)
    assert(e.Waypoints.isUnlocked(1, 1)); assert(not e.Waypoints.isUnlocked(1, 2))
    assert(not e.Waypoints.canTravel(1, 1, 2))
    e.move(1, 2); e.tick()
    assert(e.Waypoints.isUnlocked(1, 2)); assert(not e.Waypoints.isUnlocked(2, 2))
end)
assert(a.window.visible and not b.window.visible, 'Only the walking player sees the destination panel')
assert(a.row(1).enabled and not a.row(2).enabled and not a.row(3).enabled)
a.close(1)
assert(a.closeButton.frame.focusToggles == 2, 'Close button must release keyboard focus')
each(function(e) e.tick() end)
assert(not a.window.visible, 'Manual close must persist while standing on the pad')
each(function(e)
    e.Hero[1].x = e.OverworldSites[2].x + 129; e.tick()
    assert(not e.Waypoints.canTravel(1, 2, 1), 'The editor rectangle replaces the old 450-range circle')
    assert(not e.window.visible)
    e.move(1, 2); e.tick()
end)
assert(a.window.visible and not b.window.visible, 'Reentry opens the menu again')
local probes = a.probes()
a.click(1, 1)
assert(a.moves() == 0 and a.probes() == probes, 'UI sends intent without changing gameplay or querying item pathing')
local request = a.sent()[1][2]
each(function(e)
    e.deliver(request, 1)
    assert(e.moves() == 1 and e.Hero[1].x == 1152 and e.Hero[1].y == 800)
    assert(e.Backpack[1].x == e.Hero[1].x and e.Backpack[1].y == e.Hero[1].y and e.recalled == 1)
    assert(e.effects[1].model == 'Abilities\\Spells\\Human\\MassTeleport\\MassTeleportCaster.mdl'
        and e.effects[1].x == e.OverworldSites[2].x and e.effects[1].y == e.OverworldSites[2].y)
    assert(e.effects[2].model == 'Abilities\\Spells\\Human\\MassTeleport\\MassTeleportTarget.mdl'
        and e.effects[2].x == 1152 and e.effects[2].y == 800)
    e.deliver(request, 1); assert(e.moves() == 1, 'Duplicate travel intent rejected')
    e.tick()
    assert(not e.window.visible and not e.Waypoints.canTravel(1, 1, 2), 'Centered arrival must stay dismissed until physical exit')
end)
assert(not a.window.visible and a.selected == a.Hero[1] and b.selected == nil)
-- A queued click must fail after leaving the origin, even with a valid generation.
each(function(e)
    local payload = message(e, 1, 2)
    e.Hero[1].x = 5000; e.deliver(payload, 1); assert(e.moves() == 1)
    e.tick(); e.move(1, 1); e.tick()
    payload = message(e, 1, 2)
    for _, flag in ipairs({'paused', 'hidden'}) do
        e.Hero[1][flag] = true; e.deliver(payload, 1); assert(e.moves() == 1); e.Hero[1][flag] = nil
    end
    e.Hero[1].alive = false; e.deliver(payload, 1); assert(e.moves() == 1); e.Hero[1].alive = true
    e.Unit[e.Hero[1]].busy = true; e.deliver(payload, 1); assert(e.moves() == 1); e.Unit[e.Hero[1]].busy = false
    e.blockAll = true; e.deliver(payload, 1); assert(e.moves() == 1); e.blockAll = nil
    for _, bad in ipairs({'1:0:1:99', '1:0:-1:2', 'a:b:c:d', string.rep('1', 100), '1:0:1:1'}) do e.deliver(bad, 1); assert(e.moves() == 1) end
    e.move(1, 2); e.blockPrimary = true
    e.deliver(message(e, 2, 1), 1); assert(e.moves() == 1, 'Blocked center must reject travel rather than landing off-center')
    e.blockPrimary = nil
    e.deliver(message(e, 2, 1), 1); assert(e.moves() == 2 and e.Hero[1].x == 1152 and e.Hero[1].y == 800)
    local stale = message(e, 1, 2)
    e.reset(1); assert(not e.Waypoints.isUnlocked(1, 1)); e.deliver(stale, 1); assert(e.moves() == 2)
    e.reload(1); assert(e.Waypoints.isUnlocked(1, 1) and not e.Waypoints.isUnlocked(1, 2))
    e.deliver(stale, 1); assert(e.moves() == 2, 'Old-character messages cannot act on the new character')
end)
assert(a.Waypoints.getGeneration(1) == b.Waypoints.getGeneration(1))
assert(a.Waypoints.getSerial(1) == b.Waypoints.getSerial(1) and a.moves() == b.moves())
-- Moving/resizing an editor region moves its unit, trigger bounds and arrival
-- together; faction NPC locations remain separate.
local moved = client(0, true)
assert(moved.nodes[1].x == 1952 and moved.nodes[1].y == 1056)
assert(moved.OverworldSites[1].arrivalX == 1952 and moved.OverworldSites[1].arrivalY == 1056)
assert(moved.OverworldSites[2].leaderX == 14248)
moved.move(1, 1); moved.tick(); assert(moved.window.visible)
moved.Hero[1].x = moved.OverworldSites[1].x + 97; moved.tick(); assert(not moved.window.visible)
moved.move(1, 2); moved.tick(); assert(moved.window.visible)
local staleVisit = moved.Waypoints.getGeneration(1) .. ':' .. moved.Waypoints.getSerial(1) .. ':2:1'
moved.Hero[1].x = 5000; moved.tick(); moved.move(1, 2); moved.tick()
moved.deliver(staleVisit, 1); assert(moved.moves() == 0, 'An old visit cannot act on a later visit')
-- Arrival always lands on the pad. Control/visibility changes cannot count as
-- walking out; a physical exit/reentry is required to open travel again.
local c = client(0)
c.move(1,2);c.tick()
local r = c.OverworldSites[1].rect;r[2] = 500
c.deliver(message(c,2,1),1);assert(c.moves()==1 and not c.window.visible)
c.tick();assert(not c.window.visible)
for _, flag in ipairs({'paused','hidden'}) do
    c.Hero[1][flag] = true;c.tick();c.Hero[1][flag] = nil;c.tick()
    assert(not c.window.visible and not c.Waypoints.canTravel(1,1,2), 'Temporary hero state released the arrival lock')
end
c.Unit[c.Hero[1]].busy=true;c.tick();c.Unit[c.Hero[1]].busy=false;c.tick()
assert(not c.window.visible and not c.Waypoints.canTravel(1,1,2))
c.Hero[1].x=5000;c.tick();c.move(1,1);c.tick();assert(c.window.visible)
local remote = client(1)
remote.move(2,1);remote.tick();assert(remote.window.visible)
remote.close(1);assert(remote.window.visible, 'Remote close event hid another player\'s panel')
remote.close(2);remote.tick();assert(not remote.window.visible, 'Close icon did not stay closed while on the pad')
remote.Hero[2].x=5000;remote.tick();remote.move(2,1);remote.tick();assert(remote.window.visible)
remote.escape(2);remote.tick();assert(not remote.window.visible, 'Escape stopped dismissing the waypoint panel')
for destination = 1, 4 do
    local relocated = client(0, true)
    for site = 1, 4 do relocated.move(1,site);relocated.tick() end
    local origin = destination == 1 and 2 or 1
    relocated.move(1,origin);relocated.tick()
    relocated.deliver(message(relocated,origin,destination),1)
    local node, hero = relocated.nodes[destination], relocated.Hero[1]
    assert(relocated.moves()==1 and hero.x==node.x and hero.y==node.y, 'Travel did not land at the relocated waypoint center')
    relocated.tick();relocated.tick();assert(not relocated.window.visible)
end
print('Waypoints: two-client walk-in/out and discovery isolation, manual close/reentry, editor relocation/resizing, deferred sync, stale visit/character rejection, life/busy gates, safe arrivals and companion cleanup passed.')
