local env = setmetatable({}, {__index = _G})
env.OnInit = {global = function(_, callback) callback(function() end) end}
local queue, removed = {}, 0
env.TimerQueue = {callDelayed = function(_, delay, callback, ...)
    local entry = {callback = callback, args = table.pack(...), delay = delay}
    queue[#queue + 1] = entry; return entry
end, disableCallback = function(_, entry) entry.cancelled = true end}
env.DestroyGroup, env.DestroyEffect, env.DestroyLightning = function() removed = removed + 1 end,
    function() removed = removed + 1 end, function() removed = removed + 1 end
assert(loadfile('cotlua/src/framework/scheduling/player_timer.lua', 't', env))()
local function run(entry, even_if_cancelled)
    if even_if_cancelled or not entry.cancelled then entry.callback(table.unpack(entry.args, 1, entry.args.n)) end
end
local function next_tick()
    local entry = assert(table.remove(queue, 1)); run(entry); return entry
end
local list, calls = env.TimerList[1], 0
local timer = list:add('self-destroy')
timer.ug, timer.sfx, timer.lfx = {}, {}, {}
timer.onRemove = function() calls = calls + 1 end
timer:after(1, function(self) self:destroy() end)
next_tick(); assert(timer._destroyed and calls == 1 and removed == 3 and #list.timers == 0)
timer:destroy(); timer:after(1, function() error('Destroyed timer restarted') end)
assert(#queue == 0)
timer = list:add('replace-loop')
timer:startLoop(1, function(self)
    self:after(2, function() calls = calls + 10 end)
    return false -- Must not destroy the replacement schedule.
end)
local old = next_tick()
assert(not timer._destroyed and #queue == 1 and timer.cb == queue[1])
run(old, true); assert(#queue == 1, 'Stale callback replaced a newer schedule')
next_tick(); assert(timer._destroyed and calls == 11 and #list.timers == 0)
timer = list:add('replace-once')
timer:after(1, function(self) self:after(1, function() calls = calls + 100 end) end)
next_tick(); assert(not timer._destroyed and #queue == 1)
next_tick(); assert(timer._destroyed and calls == 111)
timer = list:add('replace-with-loop')
timer:after(1, function(self) self:startLoop(1, function() calls = calls + 1000; return false end) end)
next_tick(); next_tick(); assert(calls == 1111 and timer._destroyed)
timer = list:add('stop-loop')
timer:startLoop(1, function(self) self:destroy() end)
next_tick(); assert(timer._destroyed and #queue == 0, 'Destroyed loop queued a ghost tick')
timer = list:add('reusable'); timer.autoDestroy = false
timer:startLoop(1, function() return false end)
next_tick(); assert(not timer._destroyed and timer.cb == nil)
timer:after(1, function() calls = calls + 1 end); next_tick(); assert(calls == 1112)
timer:destroy()
-- Removal preserves packed-list ordering and updates the swapped timer's slot.
local a, b, c = list:add('a'), list:add('b'), list:add('c')
env.TimerList[2]:removeTimer(a); assert(#list.timers == 3)
b:destroy(); assert(list.timers[1] == a and list.timers[2] == c)
c:destroy(); assert(#list.timers == 1)
local child = list:add('child')
a.onRemove = function() list:stopAllTimers() end
a:destroy(); assert(child._destroyed and #list.timers == 0)
print('PASS: timer replacement/destroy during callbacks, stale tasks, idempotent cleanup, owned handles, reusable timers, packed removal and reentrant player cleanup.')
