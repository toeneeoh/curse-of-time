-- Run the real dispatcher through mutation, recursion, cleanup and error cases.
local env = setmetatable({}, {__index = _G})
local errors = 0
env.OnInit = {final = function(_, callback) callback() end}
env.DEV_ENABLED = true
env.RuntimeMetrics = {events = {triggers = 0, callbacks = 0}}
env.Debug = {getLine = function() return 0 end, try = function(callback, ...)
    local ok = pcall(callback, ...)
    if not ok then errors = errors + 1 end
end}
assert(loadfile('cotlua/src/framework/events/events.lua', 't', env))()
for _, player_event in ipairs({false, true}) do
    local event = player_event and env.PLAYER_EVENT.create() or env.EVENT.create()
    local key = player_event and 1 or {}
    local add = player_event and event.register_action or event.register_unit_action
    local remove = player_event and event.unregister_action or event.unregister_unit_action
    local trace = {}
    local first, second, third, added
    added = function() trace[#trace + 1] = 'added' end
    first = function(received, a, b, c)
        assert(received == key and a == 'before' and b == nil and c == 'after')
        trace[#trace + 1] = 'first'
        remove(event, key, first)
        remove(event, key, second)
        assert(add(event, key, added))
    end
    second = function() trace[#trace + 1] = 'second' end
    third = function() trace[#trace + 1] = 'third' end
    assert(add(event, key, first) and add(event, key, second) and add(event, key, third))
    assert(not add(event, key, first), 'Duplicate subscriber registered')
    event:trigger(key, 'before', nil, 'after')
    assert(table.concat(trace, ',') == 'first,second,third', 'Mutation changed an in-flight dispatch')
    trace = {}; event:trigger(key)
    assert(table.concat(trace, ',') == 'third,added', 'Next dispatch lost membership/removal order')
    remove(event, key)
    trace = {}; event:trigger(key); assert(#trace == 0)
end
local event, other, unit, second_unit = env.EVENT.create(), env.EVENT.create(), {}, {}
local calls, nested = 0, 0
event:register_unit_action(unit, function()
    calls = calls + 1
    event:trigger(unit)
    event:trigger(second_unit)
    other:trigger(unit)
end)
event:register_unit_action(second_unit, function() nested = nested + 1 end)
other:register_unit_action(unit, function() nested = nested + 1 end)
event:trigger(unit)
assert(calls == 1 and nested == 2, 'Unit/event-specific recursion guards changed')
env.EVENT:unregister_unit_action(unit)
assert(not event:has_unit_actions(unit) and not other:has_unit_actions(unit))
local broken = env.EVENT.create()
broken:register_unit_action(unit, function() error('subscriber failure') end)
broken:register_unit_action(unit, function() calls = calls + 1 end)
broken:trigger(unit); broken:trigger(unit)
assert(errors == 2 and calls == 3, 'Subscriber failure blocked later callbacks or retained a recursion guard')
local player = env.PLAYER_EVENT.create()
local depth, maximum = 0, 0
player:register_action(1, function()
    depth = depth + 1; maximum = math.max(maximum, depth)
    if depth == 1 then player:trigger(1) end
    depth = depth - 1
end)
player:trigger(1); assert(maximum == 2, 'Player events unexpectedly suppressed nested triggers')
assert(env.RuntimeMetrics.events.callbacks > 0 and env.RuntimeMetrics.events.triggers > 0)
print('PASS: immutable event membership, self/other removal, deferred registration, duplicate rejection, nil arguments, recursion isolation, error recovery, player nesting and global unit cleanup.')
