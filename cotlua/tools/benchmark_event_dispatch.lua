-- Host-only allocation/work benchmark; not a Warcraft frame-time measurement.
-- Usage: lua benchmark_event_dispatch.lua [events-source.lua] [iterations]
local source = arg[1] or 'cotlua/src/framework/events/events.lua'
local iterations = tonumber(arg[2]) or 50000
local env = setmetatable({}, {__index = _G})
env.OnInit = {final = function(_, callback) callback() end}
env.DEV_ENABLED = false
env.Debug = {getLine = function() return 0 end, try = function(callback, ...) return callback(...) end}
env.TableHas = function(t, value)
    for i = 1, #t do if t[i] == value then return i end end
    return false
end
assert(loadfile(source, 't', env))()
local unit, player, empty, key = env.EVENT.create(), env.PLAYER_EVENT.create(), env.EVENT.create(), {}
local count = 0
local function callback() count = count + 1 end
unit:register_unit_action(key, callback)
player:register_action(1, callback)
for _, scenario in ipairs({{'empty_unit', empty, key}, {'unit', unit, key}, {'player', player, 1}}) do
    collectgarbage('collect'); collectgarbage('stop')
    local memory, started = collectgarbage('count'), os.clock()
    for _ = 1, iterations do scenario[2]:trigger(scenario[3]) end
    local elapsed, growth = os.clock() - started, collectgarbage('count') - memory
    collectgarbage('restart')
    print(string.format('%s iterations=%d seconds=%.6f allocated_kib=%.3f', scenario[1], iterations, elapsed, growth))
end
assert(count == iterations * 2)
