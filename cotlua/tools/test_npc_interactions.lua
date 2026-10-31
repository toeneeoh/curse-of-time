-- Exercise the real controller and pooled view, including delayed network clicks.
local env = setmetatable({}, {__index = _G}); env._G = env
local _ENV = env
OnInit = {final = function(_, fn) fn(function() end) end}
FourCC, Player, GetPlayerId = function(id) return id end, function(id) return id end, function(id) return id end
Hero = {[1] = {alive = true, near = true}, [2] = {alive = true, near = true}}
UnitAlive, IsUnitHidden = function(u) return u and u.alive end, function(u) return u.hidden == true end
IsUnitInRange = function(hero) return hero.near end
GetUnitTypeId, GetUnitName = function(u) return u and u.id or 0 end, function(u) return u.name or u.id end
local mutations, events, sync, timers, frames = 0, {}, {}, {}, {}
UnitRemoveAbility = function() mutations = mutations + 1 end
RegisterPlayerUnitEvent = function(event, callback) events[event] = callback end
SyncCallback = function(prefix, callback) sync[prefix] = callback end
EVENT_PLAYER_UNIT_SELECTED, EVENT_PLAYER_UNIT_DESELECTED = 'select', 'deselect'
TimerQueue = {callDelayed = function(_, seconds, callback) timers[seconds] = callback end}
DisplayTextToPlayer = function() end
assert(loadfile('cotlua/src/gameplay/world/npc_interactions.lua', 't', env))()
local N = NPCInteractions
local npc = {id = 'guide', alive = true}
local claimed, unlocked, visible = 0, true, true
N.add('guide', {key = 'claim', name = 'Claim a reward', detail = 'One reward.',
    available = function() return unlocked, 'Locked.' end,
    visible = function() return visible end,
    run = function() claimed = claimed + 1 end})
N.add('guide', {key = 'repeatable', name = 'Repeatable', keep_open = true, run = function() claimed = claimed + 1 end})
local function request(pid, key, serial, revision)
    local s = N.sessions[pid]
    return N.execute(pid, serial or s.serial, revision or s.revision, key)
end
assert(N.select(1, npc)); local old = N.sessions[1]
Hero[1].near = false
assert(not request(1, 'claim') and N.rows(1)[1].status == 'Move closer to interact.' and claimed == 0)
Hero[1].near = true; unlocked = false
assert(not request(1, 'claim') and N.rows(1)[1].status == 'Locked.' and claimed == 0)
unlocked = true; visible = false
assert(not request(1, 'claim') and #N.rows(1) == 1)
visible = true
assert(request(1, 'repeatable') and claimed == 1)
assert(not request(1, 'repeatable', old.serial, 0) and claimed == 1, 'Replayed revision executed')
assert(not N.execute(2, old.serial, 1, 'claim'), 'Another player borrowed a session')
local hero = Hero[1]; Hero[1] = {alive = true, near = true}
assert(not request(1, 'claim'), 'Replacement hero inherited a menu')
Hero[1] = hero; npc.hidden = true
assert(not request(1, 'claim')); npc.hidden = false
assert(request(1, 'claim') and claimed == 2 and not N.sessions[1])
assert(not N.execute(1, old.serial, old.revision, 'claim'))
assert(N.select(1, npc)); assert(not request(1, 'claim', old.serial, 0), 'Previous opening remained valid')
local current = N.sessions[1]; N.close(1, old.serial); assert(N.sessions[1] == current)
N.close(1, current.serial); assert(not N.sessions[1])
local other = {id = 'guide', alive = true}
N.bind(other, {{key = 'instance', name = 'Instance action', run = function() claimed = claimed + 10 end}})
assert(N.select(1, other) and not request(1, 'claim') and request(1, 'instance') and claimed == 12)
assert(not N.select(1, {id = 'ordinary_shop'}), 'Ordinary merchants were intercepted')

-- Frame creation is synchronized and fixed; clicks send data before any mutation.
local localPlayer, triggerPlayer, triggerFrame, selected, packet, esc, close = 0, 0, nil, npc, nil, nil, nil
GetLocalPlayer, GetTriggerPlayer = function() return localPlayer end, function() return triggerPlayer end
GetTriggerUnit = function() return selected end
BlzGetTriggerFrame = function() return triggerFrame end
local function frame(kind, parent)
    local f = {kind = kind, parent = parent, visible = true, enabled = true}; frames[#frames + 1] = f; return f
end
BlzGetOriginFrame = function() return {} end
BlzCreateFrame = function(kind, parent) return frame(kind, parent) end
BlzCreateFrameByType = function(kind, _, parent) return frame(kind, parent) end
BlzFrameSetPoint, BlzFrameSetAbsPoint, BlzFrameSetSize, BlzFrameSetLevel, BlzFrameSetScale = function() end, function() end, function() end, function() end, function() end
BlzFrameSetVisible = function(f, v) f.visible = v end
BlzFrameSetEnable = function(f, v) f.enabled = v; f.toggles = (f.toggles or 0) + 1 end
BlzFrameSetText = function(f, v) f.text = v end
BlzFrameSetTexture = function(f, v) f.texture = v end
CreateSound, GetSoundIsPlaying, StartSound = function() return {} end, function() return false end, function() end
CreateTrigger = function() return {} end
BlzTriggerRegisterFrameEvent = function(t, f) f.trigger = t end
TriggerAddAction = function(t, callback) t.callback = callback end
FrameAddSimpleTooltip = function() return {tooltip = frame('TEXT')} end
SimpleButton = {create = function(_, _, _, _, _, _, _, _, callback) close = callback end}
AddToEsc = function(callback) esc = callback end
BlzSendSyncData = function(prefix, data) packet = data; assert(prefix == 'npc_action') end
BlzGetTriggerSyncData = function() return packet end
assert(loadfile('cotlua/src/ui/dialogs/npc_interaction_view.lua', 't', env))()
events.select(); local count, before, unitMutations = #frames, claimed, mutations
local buttons = {}; for _, f in ipairs(frames) do if f.kind == 'GLUETEXTBUTTON' then buttons[#buttons + 1] = f end end
local function click(button)
    triggerFrame = button; button.trigger.callback()
end
click(buttons[1]); assert(packet and claimed == before and mutations == unitMutations and buttons[1].toggles >= 2)
local savedPacket = packet
sync.npc_action(); assert(claimed == before + 1 and not N.sessions[1])
sync.npc_action(); assert(claimed == before + 1, 'Duplicate packet repeated reward')
for i = 1, 8 do N.add('guide', {key = 'extra_' .. i, name = 'Extra ' .. i, run = function() end}) end
events.select(); click(buttons[8]); click(buttons[1]); assert(packet:match('extra_5$'), 'Second page dispatched wrong action')
assert(#frames == count, 'Reopening/paging allocated new frames')
esc(1); assert(N.sessions[1] and packet:match(':close$'), 'Local Esc changed synchronized state')
sync.npc_action(); assert(not N.sessions[1])
events.select(); close(); sync.npc_action(); assert(not N.sessions[1], 'Close button failed')
events.select(); localPlayer = 1; packet = nil; click(buttons[1]); assert(not packet, 'Foreign client sent a click')
localPlayer = 0; selected = {id = 'ordinary_shop'}; events.select(); assert(not N.sessions[1])
packet = savedPacket; sync.npc_action(); assert(claimed == before + 1, 'Stale menu packet survived reselection')
print('PASS: NPC range/state/identity checks, revision replay rejection, player isolation, instance overrides, pooled local view, pagination, focus reset, X/Esc and synchronized-only rewards.')
