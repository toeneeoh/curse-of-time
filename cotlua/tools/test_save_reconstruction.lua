local env = dofile('cotlua/tools/persistence_test_env.lua')
local _ENV = env
CUSTOM_ITEM_OFFSET = 1000
GetObjectName = function(raw) return raw < 2000 and 'Known item' or '' end
ItemIsSaveExcluded = function() return false end
RuntimeItemDefinitions = {fromSaved = function() return nil end}
local hero = HeroData.create()
local function saved(id, sockets) return {id = id, stats = 0, extra = 0, state = {4}, sockets = sockets or {}} end
hero.saved_items[1], hero.saved_items[2] = saved(1, {saved(2)}), saved(3)
local constructed, destroyed, native_heroes = 0, 0, 0
CreateUnit = function() native_heroes = native_heroes + 1; error('Must not create a hero on failure') end
Item = {decode = function(id)
    constructed = constructed + 1
    if id == 3 then return nil end
    return {destroy = function() destroyed = destroyed + 1 end, update = function() end}
end}
local ok, reason = hero:load_data(1)
assert(not ok and reason:find('reconstructed') and constructed == 3 and destroyed == 2 and native_heroes == 0)
assert(not next(hero.items) and hero.saved_items[2].id == 3)
constructed, destroyed = 0, 0
hero.saved_items[2].id = 2000
ok, reason = hero:load_data(1)
assert(not ok and reason:find('Unknown') and constructed == 0 and native_heroes == 0)
hero.saved_items[2].id, hero.saved_items[2].extra = 3, 1234
ok, reason = hero:load_data(1)
assert(not ok and reason:find('logical item') and constructed == 0 and native_heroes == 0)
print('PASS: invalid native/logical item preflight and failed socket/item reconstruction clean up staging before creating a hero.')
