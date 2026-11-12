-- Exercise the real controller and pooled view, including delayed network clicks.
local env = setmetatable({}, {__index = _G}); env._G = env
local _ENV = env
OnInit = {final = function(_, fn) fn(function() end) end}
FourCC, Player, GetPlayerId = function(id) return id end, function(id) return id end, function(id) return id end
Hero = {[1] = {alive = true, near = true}, [2] = {alive = true, near = true}}
GetHeroLevel = function(hero) return hero.level or 1 end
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
assert(N.rows(1)[1].detail == 'One reward.', 'Unavailable action lost its description/cost')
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
local claimed_revision = old.revision
assert(request(1, 'claim') and claimed == 2 and N.sessions[1] == old)
assert(not N.execute(1, old.serial, claimed_revision, 'claim'))
assert(N.select(1, npc)); assert(not request(1, 'claim', old.serial, 0), 'Previous opening remained valid')
local current = N.sessions[1]; N.close(1, old.serial); assert(N.sessions[1] == current)
N.close(1, current.serial); assert(not N.sessions[1])
local other = {id = 'guide', alive = true}
N.bind(other, {{key = 'instance', name = 'Instance action', run = function() claimed = claimed + 10 end}})
assert(N.select(1, other) and not request(1, 'claim') and request(1, 'instance') and claimed == 12)
assert(not N.select(1, {id = 'ordinary_shop'}), 'Ordinary merchants were intercepted')

-- Frame creation is synchronized and fixed; clicks send data before any mutation.
local localPlayer, triggerPlayer, triggerFrame, selected, packet, esc = 0, 0, nil, npc, nil, nil
GetLocalPlayer, GetTriggerPlayer = function() return localPlayer end, function() return triggerPlayer end
GetTriggerUnit = function() return selected end
BlzGetTriggerFrame = function() return triggerFrame end
local function frame(kind, parent, name)
    local f = {kind = kind, parent = parent, name = name, visible = true, enabled = true}; frames[#frames + 1] = f; return f
end
ORIGIN_FRAME_COMMAND_BUTTON = 'command'
local gameUI = frame('GameUI')
local console = frame('ConsoleUI', gameUI)
local commandParent, native, wrappers = frame('NativeCommandParent', console), {}, {}
-- Reforged's outer command buttons retain mouse ownership when only the inner
-- origin buttons are hidden. Model the actual hierarchy rather than flat slots.
for index = 0, 11 do
    wrappers[index] = frame('NativeCommandMouseListener', commandParent)
    native[index] = frame('NativeCommand', wrappers[index])
end
BlzGetOriginFrame = function(kind, index) return kind == ORIGIN_FRAME_COMMAND_BUTTON and native[index] or gameUI end
BlzFrameGetParent, BlzFrameSetParent = function(f) return f.parent end, function(f, p) f.parent = p end
BlzCreateFrame = function(kind, parent, _, context)
    local f = frame(kind, parent); f.context = context; return f
end
BlzCreateFrameByType = function(kind, name, parent) return frame(kind, parent, name) end
BlzFrameSetPoint = function(f, point, anchor, relative, x, y)
    f.anchor, f.point, f.relative, f.x, f.y = anchor, point, relative, x, y
end
BlzFrameSetAbsPoint, BlzFrameSetLevel, BlzFrameSetAllPoints = function() end, function() end, function() end
BlzFrameSetSize = function(f, width, height) f.width, f.height = width, height end
BlzFrameSetScale = function(f, scale) f.scale = scale end
BlzFrameClearAllPoints = function(f) f.anchor = nil end
BlzFrameSetTextAlignment = function(f, vertical, horizontal) f.vertical, f.horizontal = vertical, horizontal end
BlzFrameSetVisible = function(f, v) f.visible = v; f.visibility_writes = (f.visibility_writes or 0) + 1 end
BlzFrameSetEnable = function(f, v) f.enabled = v; f.toggles = (f.toggles or 0) + 1 end
BlzFrameSetText = function(f, v) f.text = v end
BlzFrameSetTexture = function(f, v) f.texture = v end
BlzFrameSetVertexColor = function(f, v) f.color = v end
local names, context = {}, 0
local function iconTexture(button)
    return names['ContextFrameButtonIcon' .. button.context].texture
end
BlzGetFrameByName = function(name, index)
    if name == 'CommandBarFrame' then return commandParent end
    if name == 'ConsoleUI' then return console end
    local key = name .. index
    if not names[key] then names[key] = frame(name) end
    return names[key]
end
NextFrameCreateContext = function() context = context + 1; return context end
CreateSound, GetSoundIsPlaying, StartSound = function() return {} end, function() return false end, function() end
CreateTrigger = function() return {} end
DestroyTrigger = function() end
Condition = function(fn) return fn end
BlzTriggerRegisterFrameEvent = function(t, f) f.trigger = t end
TriggerAddCondition = function(t, callback) t.callback = callback end
FrameAddSimpleTooltip = function(button)
    button.tooltip = {frame = frame('Tooltip'), box = frame('Box'), line = frame('Line'),
        iconFrame = frame('Icon'), tooltip = frame('TEXT'), nameFrame = frame('TEXT')}
    return button.tooltip
end
AddToEsc = function(callback) esc = callback end
BlzSendSyncData = function(prefix, data) packet = data; assert(prefix == 'npc_action') end
BlzGetTriggerSyncData = function() return packet end
OnInit.global = OnInit.final
CURRENCY_COUNT, CURRENCY_ICON = 5, {'gold.dds', 'plat.dds', 'crystal.dds', 'honor.dds', 'faction.dds'}
FRAMEPOINT_TOPLEFT, FRAMEPOINT_TOPRIGHT = 'TOPLEFT', 'TOPRIGHT'
FRAMEPOINT_BOTTOMLEFT, FRAMEPOINT_BOTTOMRIGHT, FRAMEPOINT_CENTER = 'BOTTOMLEFT', 'BOTTOMRIGHT', 'CENTER'
TEXT_JUSTIFY_TOP, TEXT_JUSTIFY_LEFT = 'TOP', 'LEFT'
assert(loadfile('cotlua/src/framework/ui/simple_button.lua', 't', env))()
assert(loadfile('cotlua/src/framework/ui/native_command_card.lua', 't', env))()
assert(loadfile('cotlua/src/ui/dialogs/npc_interaction_view.lua', 't', env))()
events.select(); local count, before, unitMutations = #frames, claimed, mutations
local buttons, card, gate = {}, nil, nil
for _, f in ipairs(frames) do
    if f.kind == 'ContextFrameButton' then buttons[#buttons + 1] = f end
    if f.name == 'NPCCommandCard' then card = f end
    if f.name == 'NativeCommandCardGate' then gate = f end
end
assert(#buttons == 12 and card.visible and not gate.visible)
for index, button in ipairs(buttons) do assert(button.anchor == native[index - 1], 'Button did not use its native command slot') end
for _, button in ipairs(buttons) do
    local tip = button.tooltip
    assert(tip.tooltip.anchor == native[3] and tip.tooltip.point == FRAMEPOINT_BOTTOMRIGHT
        and tip.tooltip.relative == FRAMEPOINT_TOPRIGHT and tip.tooltip.y == .025,
        'Tooltip must grow upward above the command card')
    assert(tip.nameFrame.scale == 1 and tip.nameFrame.width == .275 and tip.nameFrame.horizontal == TEXT_JUSTIFY_LEFT,
        'Quest title retained the template center alignment or scaled-width spacing')
end
local function visible(f)
    while f do
        if not f.visible then return false end
        f = f.parent
    end
    return true
end
local function mouseTarget(slot)
    -- Native SIMPLEBUTTON listeners take mouse priority over regular buttons,
    -- even when the regular button is drawn above them.
    if visible(wrappers[slot - 1]) then return wrappers[slot - 1] end
    if visible(buttons[slot]) then return buttons[slot] end
end
for index, button in ipairs(buttons) do
    assert(native[index - 1].parent == wrappers[index - 1], 'Native button hierarchy was changed')
    assert(not visible(wrappers[index - 1]), 'Native mouse listener still covers the custom card')
    if visible(button) then assert(mouseTarget(index) == button and button.tooltip, 'NPC button cannot be hovered') end
end
-- Selection updates may re-show the native bar and buttons; the gate must keep
-- every outer listener hidden until the custom card releases the area.
commandParent.visible = true
for index = 0, 11 do wrappers[index].visible, native[index].visible = true, true end
local function click(button)
    if visible(button) then
        local index
        for slot, candidate in ipairs(buttons) do if candidate == button then index = slot; break end end
        assert(mouseTarget(index) == button, 'Pointer click was intercepted by the native command bar')
    end
    triggerFrame = button; button.trigger.callback()
end
click(buttons[1]); assert(packet and claimed == before and mutations == unitMutations and buttons[1].toggles >= 2)
local savedPacket = packet
sync.npc_action(); assert(claimed == before + 1 and N.sessions[1] and not gate.visible and card.visible)
assert(not visible(wrappers[0]), 'Completing an action exposed native shop input')
sync.npc_action(); assert(claimed == before + 1, 'Duplicate packet repeated reward')
for i = 1, 9 do N.add('guide', {key = 'extra_' .. i, name = 'Extra ' .. i, run = function() end}) end
events.select()
assert(buttons[11].visible, 'Eleven actions must fit without pagination')
click(buttons[11]); assert(packet:match('extra_9$'), 'Eleventh command slot dispatched the wrong action')
-- All twelve actions fit without a Close button.
N.add('guide', {key = 'extra_10', name = 'Extra 10', run = function() end})
events.select(); click(buttons[12]); assert(packet:match('extra_10$'), 'Twelfth slot was reserved for closing')
for index = 1, 12 do
    local key = N.GRID_KEYS:sub(index, index)
    click(buttons[index]); local mouse_packet = packet
    packet = nil
    assert(N.handleHotkey(1, key, true) and packet == mouse_packet, key .. ': keyboard action differs from its grid button')
    assert(names['ContextFrameText' .. buttons[index].context].text == '|cffffcc00' .. key .. '|r')
    packet = nil
    assert(N.handleHotkey(1, key, false) and not packet, 'Key release activated a grid action')
end
assert(not N.handleHotkey(1, 'B', true) and not N.handleHotkey(1, 'SHIFT+Q', true))
DialogWindow = {[1] = {}}
assert(N.handleHotkey(1, 'Q', true) and not packet, 'Grid hotkey activated an action behind a confirmation dialog')
DialogWindow[1] = nil
localPlayer = 1
assert(N.handleHotkey(1, 'Q', true) and not packet, 'Foreign client sent a grid hotkey packet')
localPlayer = 0
-- Thirteen actions use ten content slots and Previous/Next.
N.add('guide', {key = 'extra_11', name = 'Extra 11', run = function() end})
events.select(); packet = nil
assert(N.handleHotkey(1, 'V', true) and not packet)
N.handleHotkey(1, 'Q', true); assert(packet:match('extra_9$'), 'Second-page Q dispatched the wrong action')
packet = nil; N.handleHotkey(1, 'C', true); assert(not packet)
N.handleHotkey(1, 'Q', true); assert(packet:match(':claim$'), 'Previous-page C did not restore the first grid')
click(buttons[12]); click(buttons[1]); assert(packet:match('extra_9$'), 'Second page dispatched wrong action')
assert(#frames == count, 'Reopening/paging allocated new frames')
Hero[1].near = false; timers[.25]()
assert(not gate.visible and card.visible, 'Leaving range exposed the native shop')
assert(iconTexture(buttons[1]) == 'ReplaceableTextures\\CommandButtonsDisabled\\DISBTNSelectHeroOn.blp' and buttons[1].enabled,
    'Out-of-range button did not use item-style disabled art with hover enabled')
packet = nil; click(buttons[1]); assert(not packet and buttons[1].tooltip.tooltip.text:find('Move closer to interact.', 1, true), 'Out-of-range action remained usable or lost its requirement')
assert(N.handleHotkey(1, 'Q', true) and not packet, 'Out-of-range grid shortcut remained usable')
Hero[1].near = true; timers[.25](); assert(not gate.visible and card.visible)
assert(iconTexture(buttons[1]) == 'ReplaceableTextures\\CommandButtons\\BTNSelectHeroOn.blp', 'Returning to range did not restore the icon')
assert(not esc and N.sessions[1] and not gate.visible and card.visible, 'Escape can dismiss the selected NPC card')
-- Old close packets have no effect. Only selection changes or loss of the NPC
-- release command-card ownership; replacing a hero issues a new request token.
packet = N.sessions[1].serial .. ':' .. N.sessions[1].revision .. ':close'
sync.npc_action(); assert(N.sessions[1] and card.visible and not gate.visible)
Hero[1].alive = false; timers[.25](); assert(card.visible and not gate.visible)
Hero[1].alive = true
local oldSerial = N.sessions[1].serial
Hero[1] = {alive = true, near = true}; timers[.25]()
assert(card.visible and not gate.visible and N.sessions[1].serial ~= oldSerial)
assert(not N.execute(1, oldSerial, 0, 'claim'), 'Rebound hero accepted an old request')
-- A matching requirement in the body is highlighted rather than appended twice.
N.add('requirements', {key = 'locked', name = 'Locked hunt', level_requirement = 25, detail = 'Flavor text.',
    run = function() error('locked action ran') end})
selected = {id = 'requirements', alive = true}; events.select()
local tooltip = buttons[1].tooltip.tooltip.text
local _, mentions = tooltip:gsub('Level Requirement:', '')
assert(mentions == 1 and tooltip == '|cffff0000Level Requirement: |r25\nFlavor text.',
    'Locked requirement changed the item label/value colors')
assert(iconTexture(buttons[1]) == 'ReplaceableTextures\\CommandButtonsDisabled\\DISBTNSelectHeroOn.blp' and buttons[1].enabled)
packet = nil; click(buttons[1]); assert(not packet)
Hero[1].level = 25; timers[.25]()
assert(buttons[1].tooltip.tooltip.text == '|cffff0000Level Requirement: |r25\nFlavor text.',
    'A met requirement moved or disappeared')
-- Display prices are separate from action execution: icon rows must show all
-- currencies, collapse cleanly on another action, and never spend on hover.
N.add('priced', {key = 'unsocket', name = 'Unsocket Gem', detail = 'Remove one gem intact.',
    cost = function(pid) assert(pid == 1); return {[1] = 10, [2] = 5} end,
    run = function() error('Hovering a price must not execute the service') end})
selected = {id = 'priced', alive = true}; events.select()
local tip = buttons[1].tooltip
local priceRow = tip.nameFrame.anchor
assert(priceRow.kind == 'FRAME' and priceRow.visible and priceRow.anchor == tip.line)
local rendered = {}
for _, f in ipairs(frames) do
    if f.parent == priceRow and f.visible then
        if f.kind == 'BACKDROP' then rendered[f.texture] = f
        elseif f.kind == 'TEXT' then rendered[f.text] = f end
    end
end
assert(rendered['plat.dds'] and rendered['crystal.dds'] and not rendered['gold.dds'])
assert(rendered['|cffffcc0010|r'] and rendered['|cffffcc005|r'] and rendered['plat.dds'].x == 0
    and rendered['crystal.dds'].x == .055, 'Currency icons/amounts are not a compact horizontal price row')
assert(tip.tooltip.text == 'Remove one gem intact.')
local price_writes = rendered['crystal.dds'].visibility_writes
timers[.25]()
assert(rendered['crystal.dds'].visibility_writes == price_writes, 'Unchanged NPC prices rewrote currency frames')
selected = npc
events.select()
assert(not priceRow.visible and tip.nameFrame.anchor == tip.line and #frames == count,
    'A free action retained the old price or allocated frames while refreshing')
localPlayer = 1; packet = nil; click(buttons[1]); assert(not packet, 'Foreign client sent a click')
localPlayer = 0; selected = {id = 'ordinary_shop'}; events.select(); assert(not N.sessions[1] and gate.visible and not card.visible)
assert(visible(wrappers[0]) and mouseTarget(1) == wrappers[0], 'Selecting another unit did not restore native input')
packet = savedPacket; sync.npc_action(); assert(claimed == before + 1, 'Stale menu packet survived reselection')
-- Interleaved NPC/Spell View refreshes must not release each other's claim.
NativeCommandCard.setHidden('spell_view', true)
selected = npc; events.select()
selected = {id = 'ordinary_shop'}; events.select()
assert(not card.visible and not gate.visible and not visible(wrappers[0]),
    'NPC close exposed native mouse listeners over Spell View')
NativeCommandCard.setHidden('spell_view', false)
assert(gate.visible and visible(wrappers[0]))
selected = npc; events.select()
NativeCommandCard.setHidden('spell_view', true)
NativeCommandCard.setHidden('spell_view', false)
assert(card.visible and not gate.visible, 'Spell View refresh exposed native input over an NPC card')
print('PASS: NPC range/state/identity checks, replay rejection, player isolation, twelve native command positions, pooled icon buttons, outer native listener hover/click isolation, 12-action/paged layouts, persistent disabled range/death states, duplicate requirement suppression, selection-only native-card restoration, focus reset and synchronized-only rewards.')
