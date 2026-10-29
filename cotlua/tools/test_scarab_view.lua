-- Actual expedition frame events. Local presentation sends sync requests only.
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {final = function(_, fn) fn(function() end) end}
FRAMEPOINT_TOP, FRAMEPOINT_TOPLEFT, FRAMEPOINT_TOPRIGHT = 1, 2, 3
FRAMEPOINT_BOTTOMLEFT, FRAMEPOINT_BOTTOMRIGHT, FRAMEEVENT_CONTROL_CLICK = 4, 5, 6
local frames, sent, actions, local_player = {}, {}, {}, 0
local clicked, payload, poll, receive, view
Player, GetPlayerId = function(p) return p end, function(p) return p end
GetLocalPlayer, GetTriggerPlayer = function() return local_player end, function() return 0 end
BlzGetTriggerFrame, BlzGetTriggerSyncData = function() return clicked end, function() return payload end
BlzCreateFrameByType = function(kind, _, parent)
    local f = {kind = kind, parent = parent, enables = {}}
    frames[#frames + 1] = f; return f
end
BlzCreateFrame = function(kind, parent) return BlzCreateFrameByType(kind, '', parent) end
BlzGetFrameByName = function() return {} end
BlzFrameSetAbsPoint, BlzFrameSetSize, BlzFrameSetPoint = function() end, function() end, function() end
BlzFrameSetLevel, BlzFrameSetScale = function() end, function() end
BlzFrameSetVisible = function(f, value) f.visible = value end
BlzFrameSetEnable = function(f, value) f.enabled = value; f.enables[#f.enables + 1] = value end
BlzFrameSetText = function(f, value) f.text = value end
NextFrameCreateContext, CreateTrigger, Condition = function() return 1 end, function() return {} end, function(fn) return fn end
BlzTriggerRegisterFrameEvent = function(trigger, f) trigger.frame = f end
TriggerAddCondition = function(trigger, fn) trigger.frame.click = fn end
SimpleButton = {create = function(parent, _, _, _, _, _, _, _, click)
    local f = BlzCreateFrameByType('lamp', '', parent); f.click = click
    return {frame = f, visible = function(_, value) f.visible = value end, iconColor = function(_, value) f.color = value end}
end}
TimerQueue = {callPeriodically = function(_, _, _, fn) poll = fn end}
SyncCallback = function(prefix, fn) assert(prefix == 'scarab_run'); receive = fn end
BlzSendSyncData = function(prefix, value) sent[#sent + 1] = {prefix, value} end
DUNGEON_SCARAB = {view = function() return view end, act = function(_, pid, action, id) actions[#actions + 1] = {pid, action, id} end}
assert(loadfile('cotlua/src/ui/dialogs/scarab.lua', 't', env))()
local window, advance, leave, lamp = frames[1], frames[3], frames[4], frames[5]
poll(); assert(not window.visible)
view = {id = 7, phase = 'crawl', action = 'nest', objective = 'Explore.', enabled = false, lamp = false}
poll(); assert(window.visible and not advance.enabled and lamp.visible)
view.enabled = true; poll(); clicked = advance; advance.click()
assert(#actions == 0 and sent[1][2] == 'nest:7', 'Local click changed gameplay')
assert(advance.enables[#advance.enables - 1] == false and advance.enables[#advance.enables] == true)
payload = sent[1][2]; receive(); assert(actions[1][1] == 1 and actions[1][2] == 'nest' and actions[1][3] == 7)
clicked = lamp; lamp.click(); assert(sent[2][2] == 'lamp:7')
view.phase, view.action = 'arena', 'challenge'; poll(); assert(not lamp.visible and advance.text == 'Challenge Scarab')
clicked = leave; leave.click(); assert(sent[3][2] == 'leave:7')
local_player = 1; leave.click(); assert(#sent == 3, 'Another client sent the click')
view = nil; poll(); assert(not window.visible)
print('PASS: Scarab expedition phase controls, lamp, local-only request emission, synchronized dispatch and frame-focus reset.')
