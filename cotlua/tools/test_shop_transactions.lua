-- Actual quote/transaction and item slot/destruction code, with native item
-- allocation and presentation mocked. No live Warcraft multiplayer claim.
local function read(path)
    local file = assert(io.open('cotlua/src/' .. path, 'rb'))
    local text = file:read('*a'):gsub('\r\n', '\n'); file:close()
    return text
end
local item_source = read('gameplay/items/item.lua')
local function section(first, last)
    local a = assert(item_source:find(first, 1, true), first)
    local b = assert(item_source:find(last, a + #first, true), last)
    return item_source:sub(a, b - 1)
end

local function client(native_offset)
    local env = setmetatable({}, {__index = _G})
    local _ENV = env
    OnInit = {final = function(_, init) init(function() end) end}
    Debug = nil
    __jarray = function(default) return setmetatable({}, {__index = function() return default end}) end
    MAX_INVENTORY_SLOTS, BACKPACK_INDEX, POTION_INDEX = 12, 9, 7
    ITEM_STACK, ITEM_TYPE, ITEM_LEVEL_REQUIREMENT, TYPE_POTION_INDEX = 1, 2, 3, 2
    CURRENCY_COUNT, ITEM_TYPE_POWERUP = 3, 'powerup'
    Player = function(pid) return pid end
    Hero, Backpack = {[1] = 'hero'}, {[1] = 'backpack'}
    GetHeroLevel, GetUnitX, GetUnitY = function() return 85 end, function() return 100 end, function() return 200 end
    SAVE_TABLE, User = {KEY_ITEMS = {}}, {}
    Profile = {[1] = {hero = {items = {}}}}
    local prices, catalog, actions = {}, {}, {}
    local currencies, output, next_native, notices = {1000, 100, 10}, nil, native_offset, 0
    local calls, stats, loot = {}, 0, {}
    local fail_create, fail_ground, fail_powerup, throw_create = false, false, false, false
    local callback
    GetCurrency = function(_, currency) return currencies[currency + 1] end
    AddCurrency = function(_, currency, amount)
        currencies[currency + 1] = currencies[currency + 1] + amount
        calls[#calls + 1] = 'currency:' .. currency .. ':' .. amount
        if callback then callback('currency') end
    end
    GetItemPrice = function(id) return prices[id] end
    GetItem = function(id) return id, id, 0 end
    GetItemAvailability = function() return true end
    ShopAction = {get = function(id) return actions[id] end, evaluate = function() return true end}
    ShopItem = {get = function(id) return assert(catalog[id]) end}
    RuntimeItemDefinitions = {
        matchesRecipeIdentity = function(item, id) return item.id == id end,
        sameIdentity = function(a, b) return a.id == b.id and a.runtime_definition == b.runtime_definition end,
    }
    NotifyItemChanged = function()
        notices = notices + 1
        if callback then callback('items') end
    end
    SetItemVisible, SetItemPosition = function() end, function() end
    GetItemType = function(native) return native.powerup and ITEM_TYPE_POWERUP or 'ordinary' end
    GetItemTypeId = function(native) return native.alive and 1 or 0 end
    GetPlayerId = function(pid) return pid end
    UnitAddItem = function(_, native)
        if not fail_powerup then native.item.pickup_receipt = 1 end
        return false -- Receipt, not this unreliable boolean, proves acquisition.
    end
    apply_item_stats = function(item, sign)
        stats = stats + sign * item.bonus
        for _, socket in ipairs(item.sockets) do stats = stats + sign * socket.bonus end
    end
    refresh_item_abilities = function() end
    requires_unique_copy = function(item) return item.unique end
    has_conflict = function(a, b) return a.id == b.id end
    conflict_message = function() return 'Unique equipment conflict.' end
    item_data = function(item) return item.data end
    VerifySlotForType = function(slot, kind)
        return slot >= BACKPACK_INDEX or (kind == TYPE_POTION_INDEX and slot == POTION_INDEX)
            or (kind ~= TYPE_POTION_INDEX and slot <= 6)
    end
    Item, ItemRuntime = {}, {}
    thistype = Item
    local function owned(id, charges, options)
        options = options or {}
        next_native = next_native + 1
        local item = setmetatable({id = id, level = options.level or 0, charges = charges or 0,
            owner = nil, alive = true, equipped = false, sockets = {}, bonus = options.bonus or 5,
            cached_stats = {[ITEM_STACK] = options.stack or 0}, unique = options.unique,
            data = {[ITEM_TYPE] = options.kind or 1, [ITEM_LEVEL_REQUIREMENT] = options.requirement or 0},
            quality = {17, 29}, extra = {3, 4}, persistent_state = {111},
            obj = {id = next_native, alive = true, powerup = options.powerup}}, {__index = Item})
        item.obj.item = item
        return item
    end
    ItemRuntime.create = function(id)
        if throw_create then error('unexpected factory bug') end
        if fail_create then return nil end
        local descriptor = assert(catalog[id])
        output = owned(id, descriptor.charges, descriptor.options)
        calls[#calls + 1] = 'create:' .. id
        return output
    end
    RuntimeItemDefinitions.create = function(definition)
        local item = ItemRuntime.create(definition.carrier)
        if item then item.runtime_definition = definition end
        return item
    end
    function Item:lvl(level) self.level = level end
    ItemRuntime.dematerialize = function(item)
        if item.obj then item.obj.alive = false; item.obj = nil end
    end
    LootService = {
        add = function(item)
            if fail_ground then return nil end
            item.loot_id = #loot + 1; loot[#loot + 1] = item
            ItemRuntime.dematerialize(item)
            calls[#calls + 1] = 'ground'
            if callback then callback('ground') end
            return item
        end,
        detach = function(item) loot[item.loot_id] = nil; item.loot_id = nil end,
    }
    is_item_limited = assert(load(section('        local function is_item_limited(', '        ---Moves an inventory item') ..
        '\nreturn is_item_limited', 'actual uniqueness validation', 't', env))()
    assert(load(section('        local function is_item_bound(', '        local function find_empty_slot'),
        'actual slot validation', 't', env))()
    assert(load(section('        function ItemRuntime.commit_slot(', '        -- Main equip function'),
        'actual slot commit', 't', env))()
    assert(load(section('        function thistype:drop(', '\n    end\n\nend, Debug'),
        'actual drop/destruction', 't', env))()
    assert(loadfile('cotlua/src/gameplay/shops/quote.lua', 't', env))()
    assert(loadfile('cotlua/src/gameplay/shops/transaction.lua', 't', env))()
    local stock, stocked = {}, {}
    local shop = {
        range = true,
        isInRange = function(self) return self.range end,
        getStock = function(_, id) return stock[id] end,
        has = function(_, id) return stocked[id] end,
    }
    ShopRegistry = {consumeStock = function(_, id)
        if stock[id] ~= -1 then stock[id] = stock[id] - 1 end
        calls[#calls + 1] = 'stock:' .. id
    end}
    local function descriptor(id, components, options)
        local item = {id = id, component = {}, options = options or {}, charges = options and options.charges or 0}
        components = components or {}
        for index, component in ipairs(components) do item.component[index - 1] = component end
        item.components = function() return #components end
        catalog[id], stock[id] = item, -1
        prices[id] = __jarray(0); prices[id][0] = 10
        return item
    end
    local function carry(item, slot)
        item.pid, item.owner = 1, 0
        ItemRuntime.commit_slot(item, slot, true)
        return item
    end
    return {env = env, shop = shop, owned = owned, carry = carry, descriptor = descriptor,
        prices = prices, stock = stock, stocked = stocked, actions = actions, currencies = currencies,
        items = Profile[1].hero.items, loot = loot, calls = calls,
        commit = function(item) return ShopTransaction.commit(shop, item, 1) end,
        output = function() return output end,
        stats = function() return stats end, notices = function() return notices end,
        fail = function(kind) fail_create, fail_ground, fail_powerup, throw_create =
            kind == 'create', kind == 'ground', kind == 'powerup', kind == 'throw' end,
        observe = function(fn) callback = fn end}
end

local function fixture(offset)
    local c = client(offset or 1000)
    c.descriptor('component')
    local component = c.carry(c.owned('component', 0, {unique = true}), 1)
    component.sockets[1] = c.owned('gem', 0, {bonus = 7})
    -- Attach before equip in production; match the already-applied bonus here.
    c.env.apply_item_stats(component.sockets[1], 1)
    local recipe = c.descriptor('component', {'component'}, {unique = true})
    c.stock.component = 1
    return c, recipe, component
end

-- Native creation failure must preserve exact source wrappers and every roll,
-- refinement/extra, socket, equipped bonus, charge, currency and stock.
local c, recipe, component = fixture()
c.fail('create')
local response = c.commit(recipe)
assert(not response.can_buy and response.reason == 'delivery' and response.label:find('Nothing was spent', 1, true))
assert(c.items[1] == component and component.alive and component.sockets[1].alive)
assert(component.quality[2] == 29 and component.extra[2] == 4 and component.persistent_state[1] == 111)
assert(c.stats() == 12 and c.currencies[1] == 1000 and c.stock.component == 1 and c.notices() == 0)

-- Full bags still craft into the consumed slot. Unique checks see the final
-- inventory, rather than rejecting a replacement because its input is equipped.
for slot = 2, 12 do c.carry(c.owned('filler'), slot) end
c.fail(nil)
assert(c.commit(recipe).can_buy)
assert(c.items[1] == c.output() and not component.alive and #component.sockets == 0)
assert(c.stats() == 5 * 6 and c.currencies[1] == 990 and c.stock.component == 0)
assert(c.notices() == 1 and not c.commit(recipe).can_buy and c.currencies[1] == 990)

-- Charged ingredients: consume exactly the requested quantity, preserve the
-- original partial stack and use multiple input stacks when needed.
c = client(2000)
c.descriptor('herb')
local a, b = c.carry(c.owned('herb', 2), 9), c.carry(c.owned('herb', 5), 10)
recipe = c.descriptor('result', {'herb', 'herb', 'herb'})
c.prices.result[1], c.prices.result[2] = 3, 1
assert(c.commit(recipe).can_buy and not a.alive and b.charges == 4 and c.items[10] == b)
assert(c.currencies[1] == 990 and c.currencies[2] == 97 and c.currencies[3] == 9)
assert(c.notices() == 1)

-- The result may consume and refill the same charged stack; capacity is based
-- on its post-consumption count. A full bag may accept a complete stack merge.
c = client(3000)
recipe = c.descriptor('potion', {'potion'}, {kind = 2, charges = 3, stack = 10})
a = c.carry(c.owned('potion', 8, {kind = 2, stack = 10}), 7)
for slot = 1, 12 do if slot ~= 7 then c.carry(c.owned('filler'), slot) end end
assert(c.commit(recipe).can_buy and a.charges == 10 and c.items[7] == a and not c.output().alive)

-- Partial merges plus owned overflow remain available on the ground. Failed
-- ground delivery leaves both the component and target stack unchanged.
for _, failed in ipairs({true, false}) do
    c = client(4000)
    c.descriptor('herb')
    recipe = c.descriptor('potion', {'herb'}, {kind = 2, charges = 4, stack = 10})
    a = c.carry(c.owned('potion', 9, {kind = 2, stack = 10}), 7)
    b = c.carry(c.owned('herb', 2), 9)
    for slot = 1, 12 do if not c.items[slot] then c.carry(c.owned('filler'), slot) end end
    c.fail(failed and 'ground' or nil)
    response = c.commit(recipe)
    assert(response.can_buy == not failed)
    assert(a.charges == (failed and 9 or 10) and b.charges == (failed and 2 or 1))
    assert(c.currencies[1] == (failed and 1000 or 990))
    if failed then assert(not c.output().alive and #c.loot == 0 and c.notices() == 0)
    else assert(c.loot[1] == c.output() and c.output().charges == 3 and c.output().owner == 0) end
end

-- Missing components are priced from the catalog, not invented as temporary
-- inputs. Uncraftable, unaffordable, unstocked and out-of-range requests do not
-- allocate output items or spend anything.
c = client(5000)
c.descriptor('herb'); c.stocked.herb = true
recipe = c.descriptor('result', {'herb', 'herb'})
assert(c.commit(recipe).can_buy and c.currencies[1] == 970)
c = client(5001)
c.descriptor('herb'); recipe = c.descriptor('result', {'herb'})
assert(c.commit(recipe).reason == 'components' and not c.output())
c.stocked.herb = true; c.currencies[1] = 0
assert(c.commit(recipe).reason == 'currency' and not c.output())
c.currencies[1] = 1000; c.stock.result = 0
assert(c.commit(recipe).reason == 'stock' and not c.output())
c.stock.result = 1; c.shop.range = false
assert(c.commit(recipe).reason == 'range' and not c.output())

-- Logical output definitions retain their selected level and native carrier.
c = client(6000)
c.descriptor('carrier')
recipe = c.descriptor('@logical')
recipe.runtime_definition, recipe.minimum_level = {carrier = 'carrier'}, 4
assert(c.commit(recipe).can_buy and c.output().runtime_definition == recipe.runtime_definition and c.output().level == 4)

-- Native variation IDs use the same level setter as ordinary grants. A
-- surviving unique item still forces the new copy into the backpack; only
-- components actually consumed in full may be ignored by validation.
c = client(6001)
c.descriptor('base')
recipe = c.descriptor('base:4')
c.env.GetItem = function(id) return id, 'base', 4 end
assert(c.commit(recipe).can_buy and c.output().id == 'base' and c.output().level == 4)
c = client(6002)
recipe = c.descriptor('unique', nil, {unique = true})
a = c.carry(c.owned('unique', 0, {unique = true}), 1)
assert(c.commit(recipe).can_buy and c.items[1] == a and c.items[9] == c.output())

-- Refund-free failure does not destroy the equipped input's sockets or bonuses
-- when no legal destination exists and even the ground delivery is rejected.
c, recipe, component = fixture(6003)
recipe.options.requirement = 120
c.fail('ground')
assert(c.commit(recipe).reason == 'delivery')
assert(c.items[1] == component and component.alive and component.sockets[1].alive and c.stats() == 12)
assert(c.currencies[1] == 1000 and c.stock.component == 1 and c.notices() == 0)

-- Powerup rejection is not a paid purchase. Actual pickup receipt is accepted
-- even when the native boolean is false.
c = client(7000)
recipe = c.descriptor('powerup', nil, {powerup = true})
c.fail('powerup'); assert(c.commit(recipe).reason == 'delivery' and c.currencies[1] == 1000)
c.fail(nil); assert(c.commit(recipe).can_buy and c.currencies[1] == 990)

-- UI/currency notifications must not re-enter a transaction against partially
-- applied costs/stock. The guard is also released when a programming error is
-- rethrown; subsequent purchases still work.
c, recipe = fixture(8000)
local nested = 0
c.observe(function()
    nested = nested + 1
    assert(c.commit(recipe).reason == 'busy')
end)
assert(c.commit(recipe).can_buy and nested == 2 and c.currencies[1] == 990)
c = client(8001); recipe = c.descriptor('result')
c.fail('throw'); assert(not pcall(c.commit, recipe) and c.currencies[1] == 1000)
c.fail(nil); assert(c.commit(recipe).can_buy)

-- Virtual offers/services preserve their existing authority and confirmation
-- behavior, including services that charge only on later confirmation.
c = client(9000)
local offer = {id = 'virtual', virtual = true, isAvailable = function() return true end,
    getPrice = function() return c.prices.result end, purchase = function() return false end}
c.descriptor('result'); c.stock.virtual = 1
assert(c.commit(offer).reason == 'action' and c.currencies[1] == 1000 and c.stock.virtual == 1)
offer.purchase = function() return true end
assert(c.commit(offer).can_buy and c.currencies[1] == 990 and c.stock.virtual == 0)
recipe = c.descriptor('service')
c.actions.service = {open = function() return true end, handles_price = true}
assert(c.commit(recipe).can_buy and c.currencies[1] == 990)
c.actions.service.handles_price = false
assert(c.commit(recipe).can_buy and c.currencies[1] == 980 and not c.output())

-- Identical synchronized requests produce identical gameplay state even with
-- different native handles and unrelated local UI on the two clients.
local function replay(offset)
    local peer, product = fixture(offset)
    peer.env.local_hover, peer.env.local_selected = offset, 'unrelated:' .. offset
    local states = {}
    for _, kind in ipairs({'create', 'success', 'success'}) do
        peer.fail(kind == 'create' and kind or nil)
        local reply = peer.commit(product)
        states[#states + 1] = tostring(reply.can_buy) .. ':' .. tostring(reply.reason) .. ':' ..
            peer.currencies[1] .. ':' .. peer.stock.component .. ':' .. peer.stats()
    end
    return table.concat(states, '|'), table.concat(peer.calls, '|'), peer.output().obj.id
end
local host, host_calls, host_handle = replay(10000)
local guest, guest_calls, guest_handle = replay(90000)
assert(host == guest and host_calls == guest_calls and host_handle ~= guest_handle)
print('PASS: actual shop transactions preserve exact inputs on failed creation/delivery; full-bag crafting, final-state uniqueness, charged components, stacks/overflow, logical output, powerups, currencies, stock, services, reentry and handle-independent replay.')
