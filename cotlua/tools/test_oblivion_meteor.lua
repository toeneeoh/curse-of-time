-- Actual Meteor callbacks and PlayerTimer; animation/native combat are mocked.
local env = setmetatable({}, {__index = _G})
local _ENV = env
local now, queue, effects = 0, {}, {}
TimerQueue = {callDelayed = function(_, delay, fn, ...)
    local event = {time = now + delay, fn = fn, args = {...}}
    queue[#queue + 1] = event; return event
end, disableCallback = function(_, event) event.cancelled = true end}
TQ = TimerQueue
OnInit = {global = function(_, f) f(function() end) end}
assert(loadfile('cotlua/src/framework/scheduling/player_timer.lua', 't', env))()
local function advance(delta)
    local finish = now + delta
    while true do
        local next
        for index, event in ipairs(queue) do
            if event.time <= finish + .000001 and (not next or event.time < queue[next].time) then next = index end
        end
        if not next then break end
        local event = table.remove(queue, next); now = event.time
        if not event.cancelled then event.fn(table.unpack(event.args)) end
    end
    now = finish
end
FourCC = function(id) return id end
Spell = {define = function(id) return setmetatable({id = id}, {__index = function(t, key) return t.values[key] end}) end}
local hero, victim = {x = 0, y = 0}, {}
Hero, ABOOST, BOOST, DBOOST = {[1] = hero}, {[1] = 1}, {[1] = 1}, {[1] = 1}
ANIM_TYPE_BIRTH = 'birth'
local damage, stun, trees, moved = 0, 0, 0, 0
GetUnitAbilityLevel, GetHeroStr = function() return 2 end, function() return 100 end
GetUnitX, GetUnitY = function(u) return u.x end, function(u) return u.y end
BlzPauseUnitEx, SetUnitTimeScale = function(u, paused) u.paused = paused end, function(u, speed) u.speed = speed end
SetUnitAnimation, Fade, reselect = function() end, function() end, function() end
SetUnitPosition = function(u, x, y) u.x, u.y = x, y; moved = moved + 1 end
CreateGroup, DestroyGroup, Condition = function() return {} end, function() end, function(f) return f end
MakeGroupInRange = function(_, _, x, y, radius) assert(x == 300 and y == 400 and radius == 300) end
each = function() local done = false; return function() if not done then done = true; return victim end end end
DestroyTreesInRange = function() trees = trees + 1 end
Stun = {add = function() return {duration = function(_, value) stun = stun + value end} end}
DamageTarget = function(_, target, amount) assert(target == victim); damage = damage + amount end
SquareRoot, Pow = math.sqrt, function(x, n) return x ^ n end
AddSpecialEffect = function(model, x, y)
    local effect = {model = model, x = x, y = y}; effects[#effects + 1] = effect; return effect
end
BlzSetSpecialEffectScale, BlzSetSpecialEffectYaw = function(effect, value) effect.scale = value end, function(effect, value) effect.yaw = value end
BlzPlaySpecialEffectWithTimeScale = function(effect, animation, speed) effect.animation, effect.speed = animation, speed end
DestroyEffect = function(effect) assert(not effect.destroyed); effect.destroyed = true end
local f = assert(io.open('cotlua/src/content/abilities/heroes/oblivion_guard.lua', 'rb'))
local source = f:read('*a'); f:close()
local a = assert(source:find('    ---@class METEOR', 1, true))
local b = assert(source:find('    ---@class MAGNETICSTANCE', a, true))
assert(load(source:sub(a, b - 1), 'actual Meteor', 't', env))()
local cast = setmetatable({caster = hero, pid = 1, targetX = 300, targetY = 400, angle = .5}, {__index = METEOR})
cast:onCast()
local effect = assert(effects[1])
assert(effect.model == 'Units\\Demon\\Infernal\\InfernalBirth.mdl' and effect.animation == ANIM_TYPE_BIRTH)
assert(math.abs(1 / effect.speed - .9) < .00001 and effect.scale == 2.5 and effect.yaw == .5)
assert(hero.paused and damage == 0)
advance(.89); assert(damage == 0)
advance(.02)
assert(damage == 200 and stun == 1 and trees == 1 and moved == 1 and not hero.paused and hero.speed == 1)
advance(1.8); assert(not effect.destroyed, 'Meteor clipped its Birth/tail before the animation finished')
advance(.3); assert(effect.destroyed and damage == 200 and #effects == 1, 'Meteor leaked or replayed its damage')
print('PASS: Meteor explicitly plays Birth, aligns model impact with unchanged 0.9s gameplay, retains combat/movement behavior and cleans up after the complete animation.')
