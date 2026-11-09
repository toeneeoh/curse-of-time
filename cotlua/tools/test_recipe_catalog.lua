-- Frozen full registration fingerprint from 07e47cb; includes call order,
-- category masks, all price currencies and every component multiplicity/level.
local env = setmetatable({}, {__index = _G})
env.OnInit = {global = function(_, callback) callback(function() end) end,
    final = function(_, callback) callback(function() end) end}
env.FourCC = function(id) return id end
assert(loadfile('cotlua/src/gameplay/persistence/integrity.lua', 't', env))()
local trace, categories, counts = {}, {}, {}
local function value(x)
    if type(x) == 'number' then return string.format('%.0f', x) end
    if type(x) ~= 'table' then return tostring(x) end
    local keys, fields = {}, {}
    for key in pairs(x) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do fields[#fields + 1] = key .. '=' .. value(x[key]) end
    return '{' .. table.concat(fields, ',') .. '}'
end
local function record(kind, ...)
    counts[kind] = (counts[kind] or 0) + 1
    local fields = {kind}
    for i = 1, select('#', ...) do fields[#fields + 1] = value(select(i, ...)) end
    trace[#trace + 1] = table.concat(fields, '|')
end
env.CreateShop = function(id, range) categories[id] = 0; record('shop', id, range) end
env.ShopAddCategory = function(id, icon, label)
    local mask = 2 ^ categories[id]; categories[id] = categories[id] + 1
    record('category', id, icon, label, mask); return mask
end
env.ShopAddItem = function(...) record('item', ...) end
env.ItemAddComponents = function(...) record('components', ...) end
env.SetItemPrice = function(...) record('price', ...) end
assert(loadfile(arg[1] or 'cotlua/src/content/shops/recipe.lua', 't', env))()
local fingerprint = env.SaveIntegrity.sha256(table.concat(trace, '\n'))
local expected = 'defc5cdb15f0b0c2d2b5fe0308f200599537bec0182dc2ba8a87b10f1aeea573'
assert(fingerprint == expected, 'Recipe catalog/order changed: ' .. fingerprint)
assert(counts.shop == 2 and counts.category == 23 and counts.item == 279
    and counts.components == 127 and counts.price == 138)
print('PASS: full frozen recipe registration fingerprint (2 shops, 23 categories, 279 offers, 138 prices and 127 component lists).')
