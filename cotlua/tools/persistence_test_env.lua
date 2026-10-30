-- Isolated host environment for the real persistence modules (no native UI).
local env = setmetatable({}, {__index = _G})
env.OnInit = {global = function(_, callback) callback(function() end) end}
env.OnInit.final = env.OnInit.global
env.PROFILE_SAVE_VERSION, env.CHARACTER_SAVE_VERSION = 1, 1
env.SAVE_RELEASE, env.SAVE_RELEASE_NAME, env.SAVE_CHANNEL = 1, '1.36', 1
env.MAX_SLOTS, env.PROFILE_PERK_SLOTS, env.PROFILE_PERK_NODE_WORDS = 40, 8, 9
env.MAX_INVENTORY_SLOTS, env.MAX_STASH_SLOTS, env.STASH_MAX_ROWS = 26, 36, 6
env.MAX_SOCKETS, env.MAX_ITEM_STATE_VALUES, env.MAX_ITEM_STATE_VALUE = 3, 16, 0x7FFFFFFF
env.SAVE_UNIT_TYPE = {123}
env.Player = function(pid) return pid end
env.GetPlayerName = function(pid) return 'Tester#' .. pid end
env.__jarray = function(value) return setmetatable({}, {__index = function() return value end}) end
function env.read(path)
    local file = assert(io.open(path, 'rb'))
    local source = file:read('*a'):gsub('\r\n', '\n'); file:close(); return source
end
function env.run(path) return assert(load(env.read(path), path, 't', env))() end
for _, file in ipairs({'integrity', 'code_gen', 'format', 'profile_record'}) do
    env.run('cotlua/src/gameplay/persistence/' .. file .. '.lua')
end
env.run('cotlua/src/gameplay/players/stat_allocation_model.lua')
local source = env.read('cotlua/src/gameplay/persistence/profile.lua')
local first = assert(source:find('    HeroData = {}', 1, true))
local last = assert(source:find('    ---@type fun(level: integer):integer', first, true))
assert(load(source:sub(first, last - 1), 'HeroData', 't', env))()
return env
