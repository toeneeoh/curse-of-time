-- Execute actual difficulty tuning and voting with native unit data mocked.
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {global = function(_, callback) callback(function() end) end}
FourCC = function(id) return id end
Debug = nil
Unit, Spells = {}, {spell = true, A0FI = true, A0BH = true, A04A = true}
ABILITY_IF_LEVELS, ABILITY_RLF_DURATION_NORMAL, ABILITY_RLF_DURATION_HERO = 'levels', 'normal', 'hero'
ABILITY_RLF_COOLDOWN, ABILITY_RLF_AMOUNT_HEALED_DAMAGED_HHB1 = 'cooldown', 'heal'
BlzGetUnitBaseDamage = function(u) return u.damage end
BlzSetUnitBaseDamage = function(u, n) u.damage = n end
SetWidgetLife = function(u, n) u.life = n end
Buff = {dispelAll = function(u) u.dispelled = true end}
BlzGetUnitAbilityByIndex = function(u, i) return u.abilities[i + 1] end
BlzGetAbilityId = function(a) return a.id end
BlzGetAbilityIntegerField = function(a) return a.levels end
GetUnitAbilityLevel = function(u, id) for _, a in ipairs(u.abilities) do if a.id == id then return a.level end end return 0 end
SetUnitAbilityLevel = function(u, id, level)
    for _, a in ipairs(u.abilities) do if a.id == id then assert(level > 0 and level <= a.levels); a.level = level end end
end
BlzGetAbilityRealLevelField = function(a, field, level) return a[field] and a[field][level + 1] or 0 end
BlzSetAbilityRealLevelField = function(a, field, level, value) a[field] = a[field] or {}; a[field][level + 1] = value end
BlzStartUnitAbilityCooldown = function(u, id, duration) u.cooldown = duration end
assert(loadfile('cotlua/src/gameplay/world/boss_difficulty.lua', 't', env))()
local function boss()
    local u = {damage = 100, abilities = {
        {id = 'spell', level = 1, levels = 2, normal = {2, 4}, hero = {1, 2}},
        {id = 'A0FI', level = 1, levels = 1, cooldown = {10}, heal = {100}},
        {id = 'A0BH', level = 1, levels = 1}, {id = 'A04A', level = 1, levels = 1},
        {id = 'Avul', level = 1, levels = 1, normal = {10}}}}
    local proxy = {str = 10, bonus_hp = 800, mm = 1, evasion = 50, mr = .7}
    Unit[u] = setmetatable({}, {__index = function(_, key)
        if key == 'hp' then return proxy.str * 20 + proxy.bonus_hp end
        return proxy[key]
    end, __newindex = function(_, key, value) proxy[key] = value end})
    return u
end
for difficulty = 1, 3 do
    local u = boss(); BossDifficulty.apply(u, difficulty)
    local multiplier = ({1, 2, 4})[difficulty]
    assert(u.life == 1000 * multiplier and Unit[u].str == 10 * multiplier)
    assert(u.damage == 100 * multiplier and Unit[u].mm == multiplier)
    BossDifficulty.startCooldown(u, 'spell', 20)
    assert(u.cooldown == (difficulty == 3 and 15 or 20))
    assert(u.abilities[5].normal[1] == 10, 'Changed utility ability')
    if difficulty == 3 then
        assert(u.abilities[1].level == 2 and u.abilities[1].normal[2] == 6)
        assert(u.abilities[2].heal[1] == 150 and u.abilities[2].cooldown[1] == 7.5)
        assert(Unit[u].evasion == 75 and math.abs(Unit[u].mr - .55) < 1e-9)
    else assert(u.abilities[1].level == 1 and Unit[u].evasion == 50) end
end
assert(BossDifficulty.majority({0, 0, 1}) == 3)
assert(BossDifficulty.majority({1, 1, 1}) == nil)
assert(BossDifficulty.majority({1, 2, 0}) == 2)
local file = assert(io.open('cotlua/src/gameplay/world/boss.lua', 'rb'))
local source = file:read('*a'); file:close()
local first = assert(source:find('        function thistype:vote(', 1, true))
local last = assert(source:find('        local function boss_drop_multiplier', first, true))
local vote = assert(load('local thistype = {}\nlocal NEARBY_BOSS_RANGE = 2500\n' .. source:sub(first, last - 1) .. '\nreturn thistype.vote', 'actual boss vote', 't', env))()
Hero = {{nearby = true}, {nearby = true}, {nearby = false}}
User = {[0] = {id = 1, nameColored = 'One'}, [1] = {id = 2, nameColored = 'Two'}, [2] = {id = 3, nameColored = 'Three'}}
User.first = User[0]; User[0].next = User[1]; User[1].next = User[2]
GetUnitX, GetUnitY = function() return 0 end, function() return 0 end
IsUnitInRangeXY = function(u) return u.nearby end
DisplayTextToForce = function() end
local b = {difficulty = 1, name = 'Boss', difficulty_vote = {}}
vote(b, 3, 3); assert(b.difficulty == 1 and b.difficulty_vote[3] == nil)
vote(b, 1, 3); assert(b.difficulty == 3 and b.respawn_modifier == .75)
vote(b, 2, 1); assert(b.difficulty == 3, 'Tie must retain selected difficulty')
vote(b, 1, 1); assert(b.difficulty == 1 and b.respawn_modifier == 1)
vote(b, 1, 4); assert(b.difficulty == 1)
-- Real damage-pipeline prefix, including native dummy attribution and source
-- scaling guards. No engine damage or mitigation is simulated here.
file = assert(io.open('cotlua/src/gameplay/combat/damage.lua', 'rb'))
source = file:read('*a'); file:close()
first = assert(source:find('    local get_event_damage_source', 1, true))
last = assert(source:find('        -- source and target must be enemies', first, true))
local damage_source, native_attack = boss(), false
local target, dummy_unit = {}, {}
Unit[target], Unit[dummy_unit] = {}, {}
Unit[damage_source].boss_skill_power = 1.5
local native_source = damage_source
GetEventDamageSource = function() return native_source end
BlzGetEventDamageTarget = function() return target end
GetEventDamage = function() return 100 end
BlzGetEventDamageType = function() return 'magic' end
BlzGetEventIsAttack = function() return native_attack end
GetOwningPlayer = function() return 0 end
PHYSICAL, MAGIC, PURE = 'physical', 'magic', 'pure'
Dummy, EnemyAI = {}, {evaluate = function() end}
DEV_ENABLED, DAMAGE_CONTEXT_DEPTH, DAMAGE_CONTEXT = false, 0, {}
local damage_prefix = assert(load(source:sub(first, last - 1) .. '\nreturn amount.value\nend\nreturn OnDamage', 'actual damage prefix', 't', env))()
assert(damage_prefix() == 150)
native_attack = true; assert(damage_prefix() == 100, 'Basic attack scaled as a skill')
native_attack = false; native_source = dummy_unit
Dummy[dummy_unit] = {spell_source = damage_source, spell_tag = 'native spell'}
assert(damage_prefix() == 150, 'Native dummy spell missed the upgrade')
DAMAGE_CONTEXT_DEPTH, DAMAGE_CONTEXT = 1, {{options = {pre_scaled_source = true}}}
assert(damage_prefix() == 100, 'Already scaled damage multiplied twice')
-- Zero-cooldown utility skills still improve through AI and post-cast spacing;
-- their visible warning time must remain unchanged.
local scheduled = {}
TimerQueue = {callDelayed = function(_, delay, fn, ...) scheduled[#scheduled + 1] = {delay, fn, {...}} end}
UnitAlive, PauseUnit, DelayAnimation = function() return true end, function() end, function() end
BlzGetUnitAbilityCooldownRemaining, BlzGetUnitAbilityCooldown = function() return 0 end, function() return 0 end
assert(loadfile('cotlua/src/gameplay/abilities/casting.lua', 't', env))()
local utility = boss(); Unit[utility].boss_skill_cooldown = .75
assert(CastSpell(utility, 'spell', 1.5, -1, 1))
assert(scheduled[1][1] == 1.5)
scheduled[1][2](table.unpack(scheduled[1][3]))
assert(scheduled[2][1] == 2.25 and Unit[utility]._casting)
scheduled[2][2](table.unpack(scheduled[2][3])); assert(not Unit[utility]._casting)
OnInit.final = OnInit.global
local now, decisions = 0, 0
Stopwatch = {create = function() return {getElapsed = function() return now end} end}
EVENT_ENEMY_AI = {has_unit_actions = function() return true end, trigger = function() decisions = decisions + 1 end}
INTERNAL_AI_COOLDOWN, IsUnitVisible = 4, function() return true end
assert(loadfile('cotlua/src/gameplay/abilities/enemy_ai.lua', 't', env))()
assert(EnemyAI.evaluate(utility)); now = 2.99; assert(not EnemyAI.evaluate(utility))
now = 3; assert(EnemyAI.evaluate(utility) and decisions == 2)
print('PASS: all three difficulties, exact health scaling, guaranteed native/scripted skill tuning, utility isolation and nearby three-way voting.')
