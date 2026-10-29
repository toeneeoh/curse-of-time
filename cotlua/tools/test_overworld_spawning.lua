-- Actual bounded point selection and regular-creep factory.
local env = setmetatable({}, {__index = _G})
local _ENV = env
local file = assert(io.open('cotlua/src/gameplay/world/units.lua', 'rb'))
local source = file:read('*a'); file:close()
local function section(first, last)
    local a = assert(source:find(first, 1, true)); local b = assert(source:find(last, a + #first, true))
    return source:sub(a, b - 1)
end
local probes, walkable, scaled = 0, false, 0
UnitData, OverworldCreeps, PLAYER_CREEP = {eclipse = {spawn = 19}}, {}, 12
SelectGroupedRegion = function(group) assert(group == 19); return {-10, -20, 10, 20} end
GetRectMinX, GetRectMinY, GetRectMaxX, GetRectMaxY = function(r) return r[1] end, function(r) return r[2] end, function(r) return r[3] end, function(r) return r[4] end
GetRandomReal, GetRandomInt = function(a, b) return (a + b) / 2 end, function(a) return a end
IsTerrainWalkable = function() probes = probes + 1; return walkable end
local function event() return {actions = {}, register_unit_action = function(self, u, fn) self.actions[u] = fn end} end
EVENT_ON_UNIT_DEATH, EVENT_ON_ENTER_SAFE_AREA = event(), event()
CreateUnit = function(owner, id, x, y) assert(owner == PLAYER_CREEP); return {id = id, x = x, y = y} end
initialize_overworld_creep = function() scaled = scaled + 1 end
on_death, on_enter_safe_zone = function() end, function() end
local point = section('    local function spawn_point(', '    ---@type fun(uid:')
local factory = section('    function OverworldCreeps.spawn(', '    local UNIT_COUNT =')
assert(load(point .. factory, 'regular creep factory', 't', env))()
assert(not OverworldCreeps.spawn('missing'))
assert(not OverworldCreeps.spawn('eclipse') and probes == 256 and scaled == 0, 'Blocked region hung or spawned a creep')
walkable = true
local creep = assert(OverworldCreeps.spawn('eclipse'))
assert(probes == 257 and scaled == 1 and creep.x == 0 and creep.y == 0)
assert(EVENT_ON_UNIT_DEATH.actions[creep] == on_death and EVENT_ON_ENTER_SAFE_AREA.actions[creep] == on_enter_safe_zone)
local respawn = assert(OverworldCreeps.spawn('eclipse', 123, 456))
assert(probes == 257 and scaled == 2 and respawn.x == 123 and respawn.y == 456)
assert(EVENT_ON_UNIT_DEATH.actions[respawn] == on_death and EVENT_ON_ENTER_SAFE_AREA.actions[respawn] == on_enter_safe_zone)
print('PASS: bounded editor-region spawning, missing/blocked regions, exact respawn positions, and shared scaling/reward/safe-zone registration.')
