-- Authoritative Anvil operations. Dialogs retain quotes, never slot numbers.
OnInit.final("SocketServices", function(Require)
    Require('Socketables')
    Require('Currency')
    Require('Profile')
    Require('ShopRegistry')
    Require('ItemHelpers')

    SocketServices = {}
    local S = SocketServices
    local function carried(pid, item)
        local profile = Profile[pid]
        local items = profile and profile.hero and profile.hero.items
        if not items or not item or not item.alive or item.socketed or item.pid ~= pid then return false end
        for slot = 1, MAX_INVENTORY_SLOTS do if items[slot] == item then return true end end
        return false
    end
    function S.getItems(pid, operation)
        local result = {}
        local profile = Profile[pid]
        local items = profile and profile.hero and profile.hero.items or {}
        for slot = 1, MAX_INVENTORY_SLOTS do
            local item = items[slot]
            if carried(pid, item) and (operation == 'unsocket' and #item.sockets > 0
                or operation == 'refine' and Socketables.isRolled(item)) then result[#result + 1] = item end
        end
        return result
    end
    function S.quote(pid, item, operation, choice)
        local quote = {available = false, pid = pid, hero = Hero[pid], item = item, operation = operation, choice = choice}
        local shop = ShopRegistry.get(FourCC('n006'))
        if not quote.hero or not UnitAlive(quote.hero) then quote.reason = 'Choose a living hero.'; return quote end
        if not shop or not shop:isInRange(pid) then quote.reason = 'Return to the Anvil.'; return quote end
        if not carried(pid, item) then quote.reason = 'That item is no longer carried.'; return quote end
        if operation == 'unsocket' then
            local socket = item.sockets[choice]
            if not socket then quote.reason = 'That socket is no longer present.'; return quote end
            local items = Profile[pid].hero.items
            local free, reason = false, nil
            for slot = BACKPACK_INDEX, MAX_INVENTORY_SLOTS do
                if not items[slot] then
                    free, reason = ValidateItemSlot(socket, slot)
                    if free or reason then break end
                end
            end
            if not free then quote.reason = reason or 'Free a backpack slot for the removed gem.'; return quote end
            quote.socket = socket
            quote.price, quote.crystals = Socketables.UNSOCKET_GOLD, Socketables.UNSOCKET_CRYSTALS
        elseif operation == 'refine' then
            if not Socketables.isRolled(item) then quote.reason = 'Fixed gems cannot be refined.'; return quote end
            local allowed = false
            for _, stat in ipairs(Socketables.getProperties(item)) do if stat == choice then allowed = true end end
            if not allowed then quote.reason = 'Choose a rolled property.'; return quote end
            local state = item.persistent_state
            quote.locked, quote.attempts = state[1] or 0, state[2] or 0
            if quote.locked ~= 0 and quote.locked ~= choice then
                quote.reason = 'This gem is already locked to another refinement property.'; return quote
            end
            quote.quality_index = item.data.quality_index[choice]
            quote.quality = item.quality[quote.quality_index]
            local properties = #Socketables.getProperties(item)
            local steps = math.min(Socketables.REFINE_MAX_STEPS, quote.attempts + 1) * properties
            quote.price = Socketables.REFINE_GOLD_STEP * steps
            quote.crystals = Socketables.REFINE_CRYSTAL_STEP * steps
        else quote.reason = 'Unknown socket service.'; return quote end
        if not CanAffordGold(pid, quote.price) then quote.reason = 'Not enough gold.'; return quote end
        if GetCurrency(pid, CRYSTAL) < quote.crystals then quote.reason = 'Not enough crystals.'; return quote end
        quote.available = true
        return quote
    end
    function S.commit(pid, expected)
        if not expected or expected.pid ~= pid or expected.hero ~= Hero[pid] then return false, 'That character has changed.' end
        local quote = S.quote(pid, expected.item, expected.operation, expected.choice)
        if not quote.available then return false, quote.reason end
        for _, key in ipairs({'price', 'crystals', 'socket', 'quality', 'locked', 'attempts'}) do
            if quote[key] ~= expected[key] then return false, 'The item or price changed. Choose the service again.' end
        end
        local gold, platinum = GetCurrency(pid, GOLD), GetCurrency(pid, PLATINUM)
        if not ChargePlayer(pid, quote.price) then return false, 'Not enough gold.' end
        AddCurrency(pid, CRYSTAL, -quote.crystals)
        local item = quote.item
        if quote.operation == 'unsocket' then
            if not item:unsocket(quote.choice) then
                AddCurrency(pid, GOLD, gold - GetCurrency(pid, GOLD))
                AddCurrency(pid, PLATINUM, platinum - GetCurrency(pid, PLATINUM))
                AddCurrency(pid, CRYSTAL, quote.crystals)
                return false, 'The gem could not be removed.'
            end
        else
            item.quality[quote.quality_index] = Socketables.rollQuality()
            item.persistent_state[1], item.persistent_state[2] = quote.choice, math.min(1000000, quote.attempts + 1)
            item:update(true)
        end
        NotifyItemChanged(pid)
        SoundHandler('Sound\\Interface\\HeroDropItem1.flac', false, Player(pid - 1), nil)
        return true
    end
    function S.formatPrice(quote)
        return (quote.price // 1000000) .. ' Platinum + ' .. quote.crystals .. ' Crystals'
    end
end, Debug and Debug.getLine())
