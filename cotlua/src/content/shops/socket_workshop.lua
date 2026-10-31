OnInit.final("SocketWorkshopShop", function(Require)
    Require('ShopRegistry')
    Require('SocketServiceDialogs')
    Require('SocketServices')
    Require('Socketables')
    Require('Town')
    Require('ItemHelpers')
    Require('NPCInteractions')
    Require('ShopQuote')
    Require('ShopTransaction')

    local id = FourCC('n006')
    CreateShop(id, 1000.)
    local tools = ShopAddCategory(id, 'ReplaceableTextures\\CommandButtons\\BTNChisel.dds', 'Anvil')
    ShopAddOffer(id, {
        key = 'anvil_upgrade', name = 'Upgrade Item', categories = tools,
        icon = 'ReplaceableTextures\\CommandButtons\\BTNBlacksmith.blp',
        tooltip = 'Choose a carried item to upgrade.',
        purchase = function(pid) Town.openUpgrade(pid); return true end,
    })
    for _, tool in ipairs({{'basic', 'I00K', 'Basic Chisel', Socketables.BASIC_CHISEL_PRICE, 1},
        {'advanced', 'I00U', 'Advanced Chisel', Socketables.ADVANCED_CHISEL_PRICE, 3}}) do
        ShopAddOffer(id, {
            key = 'anvil_' .. tool[1] .. '_chisel', name = tool[3], categories = tools,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNChisel.dds', price = tool[4],
            tooltip = 'Insert one gem into equipment with fewer than ' .. tool[5] .. ' sockets. Consumed on successful insertion.',
            availability = function() return CHAOS_MODE, 'AVAILABLE IN CHAOS' end,
            purchase = function(pid) return PlayerAddItemById(pid, tool[2] .. ':0') ~= nil end,
        })
    end
    for _, operation in ipairs({'unsocket', 'refine'}) do
        ShopAddOffer(id, {
            key = 'anvil_' .. operation, name = operation == 'unsocket' and 'Remove Socket Gem' or 'Refine Socket Gem', categories = tools,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNShardOfPower.blp',
            tooltip = operation == 'unsocket' and 'Remove a gem intact for 10 Platinum and 5 Crystals. Requires a free backpack slot.'
                or 'Reroll one property on a dropped gem. The first refinement locks that choice. Single-stat gems cost 25 Platinum and 3 Crystals per attempt number, capped at 250 Platinum and 30 Crystals. Two-stat jewels cost twice as much. Rolls may improve or worsen.',
            availability = function(pid) return #SocketServices.getItems(pid, operation) > 0, 'NO ELIGIBLE ITEMS' end,
            purchase = function(pid) return SocketServiceDialogs.open(pid, operation) end,
        })
    end

    -- Keep authoritative prices/transactions while presenting services as NPC actions.
    local shop = ShopRegistry.get(id)
    for _, offer in ipairs(shop.offers) do
        NPCInteractions.add(id, {key = offer.key, name = offer.name, icon = offer.icon,
            detail = function(pid)
                local cost = offer:getPrice(pid)
                if cost[CRYSTAL] > 0 then return cost[CRYSTAL] .. ' Crystals' end
                if cost[PLATINUM] > 0 then return cost[PLATINUM] .. ' Platinum' end
                return offer:getTooltip(pid)
            end,
            available = function(pid)
                local quote = ShopQuote.evaluate(shop, offer, pid)
                return quote.can_buy, quote.label or (quote.reason == 'currency' and 'Not enough currency.' or nil)
            end,
            run = function(pid) ShopTransaction.commit(shop, offer, pid) end})
    end
end, Debug and Debug.getLine())
