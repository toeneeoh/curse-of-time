-- Real item/stat schema, Stat View pagination, drop getter and gem applicator.
local env = setmetatable({}, {__index = _G})
local _ENV = env
OnInit = {global = function(_, f) f(function() end) end}
Debug = nil
FourCC = function(id) return id end
array2d = function() return {} end
enum = function(...)
    for index, name in ipairs({...}) do env[name] = index end
    return select('#', ...)
end
local function read(path)
    local f = assert(io.open('cotlua/src/' .. path, 'rb'))
    local s = f:read('*a'):gsub('\r\n', '\n'); f:close(); return s
end
assert(load(read('config/item_schema.lua'), 'item schema', 't', env))()
assert(load(read('config/stat_schema.lua'), 'stat schema', 't', env))()
assert(ITEM_DROP_CHANCE == 48 and DROP_RATE == 50 and BOSS_DROP_RATE == 51,
    'Hiding a duplicate row must not change saved item-stat identities')
assert(STAT_TAG[ITEM_DROP_CHANCE].syntax == 'dropchance' and STAT_TAG[ITEM_DROP_CHANCE].priority == 4)
local source = read('ui/hud/stat_view.lua')
local function section(first, last)
    local a = assert(source:find(first, 1, true)); local b = assert(source:find(last, a, true))
    return source:sub(a, b - 1)
end
local order, paginate = assert(load(section('    local function build_tab_order', '    -- #region frame setup') ..
    section('    local MAX_ROWS', '    local PROFILE_TAB') .. '\nreturn build_tab_order, stat_page_indices',
    'actual Stat View pages', 't', env))()
local order = order(STAT_TAG)
local _, _, pages = paginate(order, 3, 1)
local seen = {}
for page = 1, pages do
    local rows = paginate(order, 3, page)
    for _, index in ipairs(rows) do seen[index] = (seen[index] or 0) + 1 end
end
assert(not seen[ITEM_DROP_CHANCE] and seen[DROP_RATE] == 1 and seen[BOSS_DROP_RATE] == 1,
    'Hero stats show a duplicate item-only Drop Chance row')
source = read('ui/hud/stat_values.lua')
assert(load('local format = string.format\n' .. section('    STAT_TAG[DROP_RATE].getter', '    STAT_TAG[HERO_TIME].getter'),
    'actual drop getters', 't', env))()
local hero = {}
Unit = {[hero] = {drop_rate = 1.25, boss_drop_rate = 1.4}}
assert(STAT_TAG[DROP_RATE].getter(hero) == '125' and STAT_TAG[BOSS_DROP_RATE].getter(hero) == '140')
source = read('gameplay/items/item.lua')
local apply = assert(load('local STAT_APPLIERS = {}\n' ..
    section('    STAT_APPLIERS[ITEM_DROP_CHANCE]', '    STAT_APPLIERS[ITEM_MANA_REGENERATION]') ..
    '\nreturn STAT_APPLIERS[ITEM_DROP_CHANCE]', 'actual gem drop bonus', 't', env))()
apply(Unit[hero], 1, 2)
assert(STAT_TAG[DROP_RATE].getter(hero) == '127', 'Gem Drop Chance disappeared from the retained total Drop Rate')
apply(Unit[hero], -1, 2)
assert(STAT_TAG[DROP_RATE].getter(hero) == '125')
print('PASS: item Drop Chance stays rolled/serialized while hero stats show one total Drop Rate and one Boss Drop Rate, including applied gem bonuses.')
