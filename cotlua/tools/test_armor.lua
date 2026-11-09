local env = setmetatable({}, {__index = _G})
env.OnInit = {global = function(_, callback) callback(function() end) end,
    final = function(_, callback) callback(function() end) end}
assert(loadfile('cotlua/src/gameplay/combat/armor.lua', 't', env))()
local A = env.Armor
local function close(actual, expected)
    assert(math.abs(actual - expected) <= math.max(0.000001, math.abs(expected) * 0.00001))
end
close(A.multiplier(0), 1); close(A.multiplier(20), .5); close(A.multiplier(100), 1 / 6)
close(A.multiplier(-10), 2 - .94 ^ 10)
for _, armor in ipairs({-1000, -100, -1, 0, 1, 20, 350, 10000}) do
    close(A.penetrationMultiplier(armor, 0), 1)
    close(A.penetrationMultiplier(armor, 100), armor > 0 and 1 / A.multiplier(armor) or 1)
    close(A.penetrationMultiplier(armor, -20), armor > 0 and 1 or A.multiplier(armor * 1.2) / A.multiplier(armor))
end
env.DAMAGE_TYPE_NORMAL, env.DAMAGE_TYPE_MAGIC, env.DAMAGE_TYPE_DIVINE = 'physical', 'magic', 'pure'
env.EnemyAI, env.RegisterPlayerUnitEvent = {evaluate = function() end}, function() end
local calls = 0
local source, target = {attack = 0}, {armor = 20, defense = 0}
env.BlzGetUnitArmor = function(unit) calls = calls + 1; return unit.armor end
env.BlzGetUnitIntegerField = function(unit) calls = calls + 1; return unit.defense end
env.BlzGetUnitWeaponIntegerField = function(unit) calls = calls + 1; return unit.attack end
assert(loadfile('cotlua/src/gameplay/combat/damage.lua', 't', env))()
local function prediction(kind, expected, expected_calls)
    calls = 0; close(env.ApplyArmorMult(source, target, kind), expected)
    assert(calls == expected_calls, 'Damage prediction performed unnecessary native reads')
end
prediction(env.PURE, 1, 0); prediction(env.MAGIC, 1, 1); prediction(env.PHYSICAL, .5, 3)
for _, defense in ipairs({env.ARMOR_CHAOS, env.ARMOR_CHAOS_BOSS}) do
    target.defense = defense
    prediction(env.MAGIC, .03, 1); prediction(env.PURE, 1, 0)
    prediction(env.PHYSICAL, .015, 3)
    source.attack = env.ATTACK_CHAOS
    prediction(env.PHYSICAL, 5.25, 3)
    source.attack = 0
end
print('PASS: positive/negative armor, penetration edge cases, Chaos defense/attack prediction and native-read budgets (pure 0, magic 1, physical 3).')
