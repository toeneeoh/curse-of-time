local env = setmetatable({}, {__index = _G})
env.OnInit = {global = function(_, callback) callback(function() end) end}
local queue, errors = {}, 0
env.Debug = {getLine = function() return 0 end, try = function(callback, ...)
    if not pcall(callback, ...) then errors = errors + 1 end
end}
env.TimerQueue = {callDelayed = function(_, delay, callback, ...)
    assert(delay == .1)
    local task = {callback = callback, args = table.pack(...)}
    queue[#queue + 1] = task; return task
end, disableCallback = function(_, task) task.cancelled = true end}
env.UnitAlive = function(unit) return unit.alive end
env.GetLocalPlayer = function() error('Gameplay threat depends on local UI') end
assert(loadfile('cotlua/src/gameplay/world/boss_threat.lua', 't', env))()
local function run(task) task.callback(table.unpack(task.args, 1, task.args.n)) end
local function next_tick() local task = assert(table.remove(queue, 1)); if not task.cancelled then run(task) end; return task end
local changes, observed = 0, 0
local boss = {unit = {alive = true}, target = {}, time = 0, threat = 100,
    switch_target = function(_, target, delay) assert(target == nil and delay == 1); changes = changes + 1 end}
local function observer(b) assert(b == boss); observed = observed + 1 end
assert(env.BossThreat.onTick(observer) and not env.BossThreat.onTick(observer))
env.BossThreat.onTick(function() error('Broken HUD observer') end)
assert(env.BossThreat.start(boss) and not env.BossThreat.start(boss))
assert(boss.threat == 99 and math.abs(boss.time - .1) < .00001 and #queue == 1)
for _ = 1, 99 do next_tick() end
assert(changes == 1 and boss.threat == 100 and math.abs(boss.time - 10) < .0001)
assert(observed == 100 and errors == 100, 'HUD failure stopped the encounter clock')
local stale = queue[1]
env.BossThreat.stop(boss); local previous = boss.time
run(stale); assert(boss.time == previous)
next_tick(); assert(#queue == 0)
boss.unit, boss.time = {alive = true}, 0
assert(env.BossThreat.start(boss)); run(stale)
assert(math.abs(boss.time - .1) < .00001 and #queue == 1, 'Old encounter tick altered the replacement')
boss.unit.alive = false; next_tick()
assert(#queue == 0 and boss.threat == 100 and not env.BossThreat.start(boss))
boss.unit.alive, boss.target = true, nil
assert(not env.BossThreat.start(boss))
local file = assert(io.open('cotlua/src/ui/hud/multiboard.lua', 'rb'))
local ui = file:read('*a'); file:close()
assert(not ui:find('b.threat =', 1, true) and not ui:find('b.time =', 1, true)
    and not ui:find(':switch_target', 1, true), 'HUD resumed ownership of encounter state')
print('PASS: gameplay-owned threat cadence, one loop per engagement, retarget timing, HUD error isolation, death/no-target stop and stale encounter protection.')
