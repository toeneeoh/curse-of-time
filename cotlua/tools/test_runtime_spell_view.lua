-- Offline frame/native mocks, not an in-game tooltip or texture rendering test.
local env = setmetatable({}, {__index = _G})
env.NPCInteractions = {definition = function(u) return u and u.npc end}
env._G = env
local _ENV = env
OnInit = {global = function(_, fn) fn(function() end) end,
    final = function(name, fn) if type(name) == 'string' then fn(function() end) end end}
local function load_source(path)
    local file = assert(io.open(path, 'rb')); local source = file:read('*a'); file:close()
    assert(load(source, path, 't', env))()
end
FourCC = function(id) return id end
DETECT_LEAVE_ABILITY, ORIGIN_FRAME_COMMAND_BUTTON = 'leave', 'command'
FRAMEPOINT_BOTTOMRIGHT, ALLIANCE_SHARED_CONTROL = 0, 0
ABILITY_SLF_ICON_NORMAL, ABILITY_SLF_TOOLTIP_NORMAL, ABILITY_SLF_TOOLTIP_NORMAL_EXTENDED = 'icon', 'name', 'text'
ABILITY_RLF_CAST_RANGE, ABILITY_RLF_AREA_OF_EFFECT = 'range', 'area'
local function frame(parent) return {visible = false, parent = parent} end
local console = {visible = true}
local command_bar = {visible = true, parent = console}
local native_buttons = {}
for index = 0, 11 do native_buttons[index] = {visible = true, parent = command_bar} end
BlzGetFrameByName = function(name) return name == 'CommandBarFrame' and command_bar or console end
-- Native controls can retain a visible flag while their ancestors are hidden.
-- Keep the queried flag separate from what can actually be drawn/hovered.
BlzFrameIsVisible = function(f) return f.visible end
local function rendered(f)
    while f do if not f.visible then return false end; f = f.parent end
    return true
end
BlzFrameSetParent = function(f, parent) f.parent = parent end
BlzCreateFrameByType = function(_, _, parent) return {visible = true, parent = parent} end
BlzFrameSetVisible = function(f, value) f.visible = value end
BlzFrameSetText = function(f, text) f.text = text end
BlzFrameSetTexture = function(f, texture) f.texture = texture end
BlzFrameSetValue = function(f, value) f.value = value end
BlzGetOriginFrame = function(_, index) return native_buttons[index] end
GetUnitTypeId = function(u) return u and u.id or 0 end
IsHeroUnitId = function() return false end
GetLocalPlayer = function() return 0 end
GetOwningPlayer = function(u) return u.owner or 12 end
GetPlayerController, GetHandleId = function() return 2 end, function(id) return type(id) == 'table' and 1 or id end
local shared_control = false
IsUnitOwnedByPlayer, GetPlayerAlliance = function(u) return u.controlled == true end, function() return shared_control end
ShopRegistry = {get = function(id) return id == 300 and {} or nil end}
IsUnitAlly, IsUnitEnemy = function() return false end, function() return true end
local selected, native_calls = nil, 0
GroupEnumUnitsSelected = function(g) g.unit = selected end
FirstOfGroup, GroupClear = function(g) return g.unit end, function(g) g.unit = nil end
local native = {id = 123, cooldown = 5, remaining = 2}
local function native_only(unit, skill)
    assert(skill == native.id, 'Runtime skill reached a native ability API')
    native_calls = native_calls + 1
    return native
end
BlzGetAbilityPosX, BlzGetAbilityPosY = function() return 0 end, function() return 0 end
BlzGetUnitAbility, GetUnitAbilityLevel = native_only, function(u, s)
    if s == 'Asid' or s == 'Asud' then return u.sells and 1 or 0 end
    native_only(u, s); return 1
end
BlzGetUnitAbilityManaCost = function(u, s) native_only(u, s); return 10 end
BlzGetUnitAbilityCooldown = function(u, s) native_only(u, s); return 5 end
BlzGetUnitAbilityCooldownRemaining = function(u, s) native_only(u, s); return 2 end
BlzGetAbilityStringLevelField = function(_, field)
    return ({icon = 'native-icon', name = 'Native Skill', text = 'Native description'})[field]
end
BlzGetAbilityRealLevelField = function() return 100 end
BlzGetUnitAbilityByIndex = function() return nil end
GetPlayerTechCount = function() return 1 end
R2I = math.floor
-- Use the real Spell:create path, including evaluation of function-valued
-- fields. Resurrection's restore formula exposed a definition being formatted
-- directly as if it were a numeric spell instance.
local spell_file = assert(io.open('cotlua/src/gameplay/abilities/spells.lua', 'rb'))
local spell_source = spell_file:read('*a'):gsub('\r\n', '\n'); spell_file:close()
local first = assert(spell_source:find('        function thistype:create(u)', 1, true))
local last = assert(spell_source:find('        local mt = {', first, true))
GetPlayerId = function(player) return player end
local create_spell = assert(load('local thistype, mts = {}, {}\n' .. spell_source:sub(first, last - 1) ..
    '\nreturn thistype.create', 'real spell creation', 't', env))()
local definition = {id = 123, create = create_spell,
    values = {restore = function(_, u) return 40 + 20 * GetUnitAbilityLevel(u, 123) end}}
definition.getTooltip = function(self, u, level)
    assert(self.caster == u and self.pid == GetOwningPlayer(u) + 1 and self.ablev == level,
        'Spell View rendered a definition instead of the selected unit instance')
    assert(type(self.restore) == 'number' and self.restore == 60, 'Restore formula was not evaluated')
    return 'Native parsed tooltip'
end
Spells = {[123] = definition}
load_source('cotlua/src/gameplay/abilities/runtime_spells.lua')
load_source('cotlua/src/framework/ui/native_command_card.lua')
local npc_gate = command_bar.parent
load_source('cotlua/src/ui/hud/spell_view.lua')
local ui = TasSpellView
ui.Group, ui.Parent, ui.ParentSimple = {}, frame(console), frame(ui.ParentFuncSimple())
assert(ui.ParentSimple.parent == console, 'Spell View inherited the native/NPC command-bar visibility')
for index = 0, 11 do
    ui.Data[index] = {}
    ui.Frame[index] = {Icon = frame(), Button = frame(), Cooldown = frame(), OverLayFrame = frame(),
        TextCool = frame(), ChargeBoxText = frame(), SimpleTooltip = frame()}
end
for _, name in ipairs({'Icon', 'Name', 'Text', 'TextMana', 'TextCool', 'TextRange', 'TextArea', 'Frame'}) do
    ui.Frame.Tooltip[name] = frame()
end
local unit, other = {id = 100}, {id = 100}
local context = {remaining = 4, text = 'First description'}
RuntimeSpells.define('test.slam', {name = 'Runtime Slam', icon = 'runtime-icon', cooldown = 8, position = 0,
    description = function(_, state) return state.text end,
    remaining = function(_, state) return state.remaining end})
RuntimeSpells.define('test.passive', {name = 'Runtime Passive', icon = 'passive-icon', description = 'Passive', passive = true, position = 0})
assert(not pcall(RuntimeSpells.define, 'test.slam', {}), 'Duplicate key accepted')
assert(not pcall(RuntimeSpells.bind, unit, {'missing'}), 'Unknown key accepted')
local keys = {'test.slam', 'test.passive'}
RuntimeSpells.bind(unit, keys, context); keys[1] = 'missing'
ui.UnitSkills[100] = {native.id}
selected = unit
ui.Update()
assert(native_calls == 0 and ui.Data[0].RuntimeKey == 'test.slam' and ui.Data[1].RuntimeKey == 'test.passive')
assert(ui.Frame[0].TextCool.text == '4.0' and ui.Frame[0].Cooldown.value == 50)
assert(ui.Frame[1].ChargeBoxText.text == '')
ui.Frame[0].SimpleTooltip.visible = true; ui.Update()
assert(ui.Frame.Tooltip.Name.text == 'Runtime Slam' and ui.Frame.Tooltip.Text.text == 'First description')
context.text, context.remaining = 'Updated description', 0
ui.Update()
assert(ui.Frame.Tooltip.Text.text == 'Updated description' and not ui.Frame[0].Cooldown.visible)
assert(native_calls == 0, 'Runtime cooldown of zero incorrectly fell back to a native API')
-- Rebinding the selected handle must refresh even without selecting another unit.
RuntimeSpells.bind(unit, {'test.passive'}, context); ui.Update()
assert(ui.Data[0].RuntimeKey == 'test.passive' and not ui.Data[1].Used)
selected = other; ui.Update()
assert(not ui.Data[0].RuntimeKey and ui.Data[0].Name == 'Native Skill' and native_calls > 0)
ui.Frame[0].SimpleTooltip.visible = true; ui.Update()
assert(ui.Frame.Tooltip.Text.text == 'Native parsed tooltip', 'Existing Spell tooltip route changed')
selected = unit; ui.Update()
RuntimeSpells.unbind(unit); ui.Update()
assert(not ui.Data[0].RuntimeKey and ui.Data[0].Name == 'Native Skill', 'Unbinding retained stale runtime UI')
selected = nil; ui.Update(); assert(not ui.Parent.visible)

-- Hero setup must move innate icons on observers too. Otherwise a viewer
-- retains the inherited lower-row position and displaces Blade Spin.
local profile_file = assert(io.open('cotlua/src/gameplay/persistence/profile.lua', 'rb'))
local profile_source = profile_file:read('*a'):gsub('\r\n', '\n'); profile_file:close()
local setup_first = assert(profile_source:find('        -- move passive ability icon position', 1, true))
local setup_last = assert(profile_source:find('        local hero = Hero[pid]', setup_first, true))
local place_innate = assert(load('return function(pid, hero_data)\n' ..
    profile_source:sub(setup_first, setup_last - 1) .. '\nend', 'hero icon placement', 't', env))()
local innate_id, spin_id = 456, 789
local viewer, positions = 0, {}
Player = function(id) return id end
GetLocalPlayer = function() return viewer end
HERO_STATS = {[200] = {passive = innate_id}}
BlzSetAbilityPosY = function(id, y) positions[viewer][id] = y end
BlzGetAbilityPosX = function() return 1 end
BlzGetAbilityPosY = function(id) return positions[viewer][id] end
local names = {[innate_id] = 'Innate Power & Resistances', [spin_id] = 'Blade Spin'}
BlzGetUnitAbility = function(_, id) return id end
GetUnitAbilityLevel = function(u, id)
    if id == 'Asid' or id == 'Asud' then return u.sells and 1 or 0 end
    return 1
end
BlzGetUnitAbilityManaCost, BlzGetUnitAbilityCooldown, BlzGetUnitAbilityCooldownRemaining =
    function() return 0 end, function() return 0 end, function() return 0 end
BlzGetAbilityStringLevelField = function(id, field)
    if field == 'icon' then return 'icon-' .. id end
    if field == 'name' then return names[id] end
    return names[id] .. ' description'
end
ui.UnitSkills[200] = {innate_id, spin_id}
for _, observer in ipairs({0, 1}) do
    viewer = observer -- hero owner is player 0; player 1 inspects their ally
    positions[viewer] = {[innate_id] = 1, [spin_id] = 1}
    place_innate(1, {unit_id = 200})
    assert(positions[viewer][innate_id] == 0, 'Innate position was only corrected for its owner')
    selected = {id = 200, owner = 0}
    for i = 0, 11 do ui.Frame[i].SimpleTooltip.visible = false end
    ui.Update()
    assert(ui.Data[1].FourCC == innate_id and ui.Data[5].FourCC == spin_id,
        'Innate collided with the Blade Spin slot on an observer')
    ui.Frame[5].SimpleTooltip.visible = true; ui.Update()
    assert(ui.Frame.Tooltip.Name.text == 'Blade Spin' and
        ui.Frame.Tooltip.Text.text == 'Blade Spin description', 'Blade Spin showed the innate tooltip')
    ui.Frame[5].SimpleTooltip.visible = false
    ui.Frame[1].SimpleTooltip.visible = true; ui.Update()
    assert(ui.Frame.Tooltip.Name.text == names[innate_id], 'Innate tooltip lost its own slot')
end
selected = {id = 200, owner = 12, npc = true}
NativeCommandCard.setHidden('npc', true)
ui.Update()
assert(not ui.Parent.visible and not ui.ParentSimple.visible and not npc_gate.visible, 'Spell View covered NPC commands or released their native-bar claim')
-- The engine may hide the native command bar for an inspected enemy. Selecting
-- an NPC and then that enemy must restore the separate inspection hierarchy.
selected = {id = 200, owner = 12}
for index = 0, 11 do ui.Frame[index].SimpleTooltip.visible = false end
NativeCommandCard.setHidden('npc', false)
command_bar.visible = false
ui.Update()
assert(rendered(ui.Parent) and rendered(ui.ParentSimple),
    'Enemy spells stayed hidden after an NPC card closed')
ui.Frame[5].SimpleTooltip.visible = true; ui.Update()
assert(ui.Frame.Tooltip.Name.text == 'Blade Spin' and rendered(ui.Frame.Tooltip.Frame),
    'Detached enemy spells lost their hover tooltip')
command_bar.visible = true
native_buttons[0].visible = true
ui.Update()
assert(rendered(ui.Parent) and rendered(ui.ParentSimple) and not npc_gate.visible and not rendered(native_buttons[0]),
    'Stale native button flags suppressed enemy inspection or intercepted its input')

-- Owned/shared-control units and merchandise shops keep their real command
-- cards. An NPC refresh releases only its own claim during these transitions.
NativeCommandCard.setHidden('npc', false)
assert(not npc_gate.visible, 'An NPC close uncovered native buttons over enemy inspection')
selected = {id = 200, owner = 0, controlled = true}
ui.Update()
assert(not ui.Parent.visible and npc_gate.visible, 'Owned unit lost its native commands')
selected = {id = 200, owner = 1}; shared_control = true
ui.Update(); assert(not ui.Parent.visible and npc_gate.visible, 'Shared-control unit lost its native commands')
shared_control = false
ui.Update(); assert(ui.Parent.visible and not npc_gate.visible, 'Revoked shared control did not restore inspection')
selected = {id = 300, owner = 12}
ui.Update(); assert(not ui.Parent.visible and npc_gate.visible, 'Merchandise shop lost its native card')
selected = {id = 301, owner = 12, sells = true}
ui.Update(); assert(not ui.Parent.visible and npc_gate.visible, 'An unregistered native shop lost its card')
selected = nil
ui.Update(); assert(not ui.Parent.visible and npc_gate.visible, 'Deselecting retained a hidden native bar')

-- Real native enumeration (not just presaved UnitSkills or runtime bindings)
-- must show an enemy skill even when every native command flag is still true.
ABILITY_BF_ITEM_ABILITY = 'item'
ABILITY_IF_BUTTON_POSITION_NORMAL_X, ABILITY_IF_BUTTON_POSITION_NORMAL_Y = 'x', 'y'
BlzGetUnitAbilityByIndex = function(u, index) return u.id == 400 and index == 0 and native or nil end
BlzGetAbilityId = function(ability) assert(ability == native); return native.id end
BlzGetAbilityBooleanField, BlzGetAbilityIntegerField = function() return false end, function() return 0 end
BlzGetAbilityPosX, BlzGetAbilityPosY = function() return 0 end, function() return 0 end
BlzGetAbilityStringLevelField = function(_, field) return ({icon = 'native-icon', name = 'Native Skill', text = 'Native description'})[field] end
selected = {id = 400, owner = 12}
ui.Update()
assert(ui.Data[0].Used and ui.Data[0].FourCC == native.id and rendered(ui.ParentSimple) and not rendered(native_buttons[0]),
    'An enumerated enemy ability was hidden behind native command flags')
for index = 0, 11 do ui.Frame[index].SimpleTooltip.visible = false end
ui.Frame[0].SimpleTooltip.visible = true; ui.Update()
assert(ui.Frame.Tooltip.Name.text == 'Native Skill' and ui.Frame.Tooltip.Text.text == 'Native parsed tooltip')
print('PASS: native/runtime enemy inspection with stale native flags, hover/cooldowns, NPC transitions and shared visibility claims, owned/shared-control/shop exclusions and native ability enumeration.')
