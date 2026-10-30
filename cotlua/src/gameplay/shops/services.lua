-- Domain operations used by non-item shop entries. Every commit recomputes its
-- quote so a dialog can never spend against stale currency or character state.

OnInit.final("ShopServices", function(Require)
    Require('Currency')
    Require('ItemEventRegistry')
    Require('Items')
    Require('PotionService')
    Require('Profile')
    Require('Perks')
    Require('StatAllocation')
    Require('Spells')
    Require('TimerQueue')

    FocusService = {}
    RetrainingService = {}
    RechargeService = {}
    PotionRefillService = {}
    PotionBrewingService = {}
    CurrencyConverterService = {}
    BackpackUpgradeService = {}

    local function result(available, reason)
        return { available = available, reason = reason }
    end

    function FocusService.quote(pid)
        local data = StatAllocation.get(pid)
        if data then
            local allowed, reason = StatAllocation.canReset(pid)
            local quote = result(allowed, reason)
            quote.strength, quote.agility, quote.intelligence = data.flat[1], data.flat[2], data.flat[3]
            quote.refund = 0
            quote.price = StatAllocation.resetCost(pid)
            return quote
        end
        if not Hero[pid] or not Unit[Hero[pid]] then
            return result(false, "NO HERO")
        end

        local unit = Unit[Hero[pid]]
        local quote = result(false, "NO STATS")
        quote.price = 0
        quote.strength = math.max(0, math.min(50, unit.str - 20))
        quote.agility = math.max(0, math.min(50, unit.agi - 20))
        quote.intelligence = math.max(0, math.min(50, unit.int - 20))
        -- Preserve the established refund rule: only a complete 50-point
        -- reduction awards 5,000 gold for that attribute.
        quote.refund = (unit.str - 50 > 20 and 5000 or 0)
            + (unit.agi - 50 > 20 and 5000 or 0)
            + (unit.int - 50 > 20 and 5000 or 0)
        quote.available = quote.strength + quote.agility + quote.intelligence > 0
        quote.reason = quote.available and nil or "NO STATS"
        return quote
    end

    function FocusService.commit(pid, expected_cost)
        local quote = FocusService.quote(pid)
        if not quote.available then return quote end
        if StatAllocation.get(pid) then
            quote.available, quote.reason = StatAllocation.reset(pid, StatAllocation.getGeneration(pid), expected_cost)
            return quote
        end
        local unit = Unit[Hero[pid]]
        unit.str = unit.str - quote.strength
        unit.agi = unit.agi - quote.agility
        unit.int = unit.int - quote.intelligence
        if quote.refund > 0 then
            AddCurrency(pid, GOLD, quote.refund)
        end
        return quote
    end

    function RetrainingService.quote(pid)
        return result(Hero[pid] ~= nil, Hero[pid] and nil or "NO HERO")
    end

    function RetrainingService.commit(pid)
        local quote = RetrainingService.quote(pid)
        if quote.available then
            UnitAddItemById(Hero[pid], FourCC('Iret'))
        end
        return quote
    end

    local function recharge_tick(pid)
        if RECHARGE_COOLDOWN[pid] > 0 then
            RECHARGE_COOLDOWN[pid] = RECHARGE_COOLDOWN[pid] - 1
            if RECHARGE_COOLDOWN[pid] > 0 then
                TimerQueue:callDelayed(1., recharge_tick, pid)
            else
                NotifyShopActionChanged(pid)
            end
        end
    end

    function RechargeService.quote(pid)
        if not Profile[pid] or not Profile[pid].hero then
            return result(false, "NO HERO")
        end
        local item = GetResurrectionItem(pid, true)
        if not item then return result(false, "NO ITEM") end
        local bonuses = Perks.getBonuses(pid)
        local capacity = MAX_REINCARNATION_CHARGES + (bonuses.reincarnation_capacity or 0)
        if item.charges >= capacity then return result(false, "FULL") end
        if RECHARGE_COOLDOWN[pid] >= 1 then return result(false, "COOLDOWN") end

        local rate = Profile[pid].hero.hardcore > 0 and 3 or 1
        local player_gold = GetCurrency(pid, GOLD)
        local platinum = GetCurrency(pid, PLATINUM)
        local fractional_platinum = (platinum % 100) * rate
        local quote = result(true)
        quote.item = item
        quote.gold = math.floor(ItemData[item.id][ITEM_COST] * rate)
            + (player_gold // 100) * rate + ((player_gold % 100) * rate) // 100
            + (fractional_platinum % 100) * 10000
        quote.platinum = (platinum // 100) * rate + fractional_platinum // 100
        local savings = math.min(.50, bonuses.recharge_discount or 0.)
        -- Keep the platinum cost and denomination split intact. The perk
        -- discounts gold only, so taking it cannot raise the gold required.
        local retained = 10000 - math.floor(savings * 10000. + .5)
        quote.gold = (quote.gold // 10000) * retained + ((quote.gold % 10000) * retained) // 10000
        quote.maximum_charges = capacity
        if player_gold < quote.gold or GetCurrency(pid, PLATINUM) < quote.platinum then
            quote.available = false
            quote.reason = "currency"
        end
        return quote
    end

    function RechargeService.commit(pid)
        local quote = RechargeService.quote(pid)
        if not quote.available then return quote end
        quote.item.charges = quote.item.charges + 1
        SetItemCharges(quote.item.abilities[ITEM_ABILITY].obj, quote.item.charges)
        RECHARGE_COOLDOWN[pid] = 180
        AddCurrency(pid, GOLD, -quote.gold)
        AddCurrency(pid, PLATINUM, -quote.platinum)
        NotifyItemChanged(pid)
        TimerQueue:callDelayed(1., recharge_tick, pid)
        return quote
    end

    function PotionRefillService.quote(pid)
        if not Profile[pid] or not Profile[pid].hero then
            return result(false, "NO HERO")
        end
        local quote = result(false, "NO POTIONS")
        quote.price = 0
        quote.potions = {}
        local found_potion = false
        for slot = 1, MAX_INVENTORY_SLOTS do
            local potion = PotionService.getStored(pid, slot)
            if potion then
                local properties = PotionService.getProperties(potion)
                if properties then
                    found_potion = true
                end
                if properties and potion.charges <
                    properties.maximum_charges then
                    quote.potions[#quote.potions + 1] = potion
                    quote.price = quote.price +
                                      PotionService.getRefillCost(potion, pid)
                end
            end
        end
        quote.price = math.floor(quote.price)
        if found_potion and #quote.potions == 0 then
            quote.reason = "FULL"
        elseif quote.price > 0 then
            quote.available = CanAffordGold(pid, quote.price)
            quote.reason = quote.available and nil or "currency"
        end
        return quote
    end

    function PotionRefillService.commit(pid)
        local quote = PotionRefillService.quote(pid)
        if not quote.available then return quote end
        if not ChargePlayer(pid, quote.price, "Your potions have been refilled.") then
            quote.available = false
            quote.reason = "currency"
            return quote
        end
        for index = 1, #quote.potions do
            PotionService.refill(quote.potions[index])
        end
        NotifyItemChanged(pid)
        return quote
    end

    PotionBrewingService.stat_names = {
        [ITEM_FLAT_HEAL] = "Health Restored",
        [ITEM_PERCENT_HEAL] = "% Max Health Restored",
        [ITEM_FLAT_MANA] = "Mana Restored",
        [ITEM_PERCENT_MANA] = "% Max Mana Restored",
        [ITEM_CHARGES] = "Maximum Charges"
    }

    local function brewing_price(item, operation, value)
        local properties = PotionService.getProperties(item)
        local tier = math.max(0, item.data[ITEM_TIER] or 0)
        local base = math.max(1000, properties.level_requirement ^ 2 +
                                  tier ^ 2 * 250)
        if operation == "refine" then return math.floor(base * 0.5) end
        if operation == "reroll" or operation == "prefix" or
            operation == "suffix" then
            -- Repeated work on one base becomes steadily less economical.
            -- Counts are stored as full item-state values rather than a small
            -- packed bit field, so the curve does not stop after seven rolls.
            local attempts = PotionService.getRerollCount(item, operation)
            local multiplier = operation == "reroll" and 0.5 or
                                   operation == "suffix" and 0.75 or 1.
            return math.min(1000000000000000,
                            math.floor(base * multiplier * (1.35 ^ attempts)))
        end
        return math.floor(base)
    end

    ---Returns the current quoted price without requiring player inventory or
    ---currency state. This also gives regression checks one source of truth.
    function PotionBrewingService.getPrice(item, operation, value)
        return brewing_price(item, operation, value)
    end

    ---Quotes a single potion customization operation. Infusions and catalysts
    ---are Chaos brewing; stat refinement remains available to rolled
    ---pre-Chaos flasks.
    ---@param pid integer
    ---@param slot integer Absolute potion or backpack inventory slot.
    ---@param operation string "refine", "reroll", "prefix", or "suffix".
    ---@param value integer Stat index, reroll category, or donor potion slot.
    ---@return table
    function PotionBrewingService.quote(pid, slot, operation, value)
        if not Hero[pid] then return result(false, "NO HERO") end
        local item = PotionService.getStored(pid, slot)
        if not item then return result(false, "NO POTION") end

        local available, reason
        local option
        if operation == "refine" then
            available = PotionService.canRefine(item, value)
            reason = available and nil or "NOT REFINABLE"
        elseif operation == "reroll" then
            available = PotionService.canRerollCategory(item, value)
            reason = available and nil or "NOT REFINABLE"
        elseif operation == "prefix" or operation == "suffix" then
            local donor = PotionService.getStored(pid, value)
            available, reason = PotionService.canTransferAffix(item, donor,
                                                               operation)
            if donor then
                local customization = PotionService.getCustomization(donor)
                option = operation == "prefix" and customization.prefix or
                             customization.suffix
            end
        else
            return result(false, "INVALID BREW")
        end

        if available and operation ~= "refine" and
            GetHeroLevel(Hero[pid]) < 200 then
            available, reason = false, "REQUIRES LEVEL 200"
        end

        local quote = result(available, reason)
        quote.item = item
        quote.slot = slot
        quote.operation = operation
        quote.value = value
        quote.option = option
        quote.donor = (operation == "prefix" or operation == "suffix") and
                          PotionService.getStored(pid, value) or nil
        quote.price = brewing_price(item, operation, value)
        if available and not CanAffordGold(pid, quote.price) then
            quote.available = false
            quote.reason = "currency"
        end
        return quote
    end

    ---@param pid integer
    ---@param slot integer
    ---@param operation string
    ---@param value integer
    ---@return table
    function PotionBrewingService.commit(pid, slot, operation, value)
        local quote = PotionBrewingService.quote(pid, slot, operation, value)
        if not quote.available then return quote end
        local previous_gold = GetCurrency(pid, GOLD)
        local previous_platinum = GetCurrency(pid, PLATINUM)
        if not ChargePlayer(pid, quote.price, "Potion brewing complete.") then
            quote.available = false
            quote.reason = "currency"
            return quote
        end

        local changed, old_value, new_value
        if operation == "refine" then
            changed, old_value, new_value =
                PotionService.refine(quote.item, value)
        elseif operation == "reroll" then
            quote.reroll_options =
                PotionService.beginReroll(quote.item, value)
            changed = quote.reroll_options ~= nil
        else
            changed = PotionService.transferAffix(quote.item, quote.donor,
                                                   operation)
        end
        if not changed then
            -- The quote was recomputed immediately before charging, so this is
            -- only a defensive guard against an invalid subsystem mutation.
            SetCurrency(pid, GOLD, previous_gold)
            SetCurrency(pid, PLATINUM, previous_platinum)
            quote.available = false
            quote.reason = "BREW FAILED"
            return quote
        end

        quote.old_value = old_value
        quote.new_value = new_value
        if quote.donor then
            quote.donor_name = GetItemName(quote.donor.obj)
            quote.donor:destroy()
        end
        return quote
    end

    function PotionBrewingService.acceptReroll(pid, slot, attempt, option)
        local item = PotionService.getStored(pid, slot)
        if not item then return result(false, "NO POTION") end
        local accepted = PotionService.acceptReroll(item, attempt, option)
        local quote = result(accepted, accepted and nil or "STALE REROLL")
        quote.item = item
        if accepted then
            quote.reroll_result = PotionService.getRerollResult(
                                      item,
                                      PotionService.getRerollCategory(item))
        end
        return quote
    end

    function PotionBrewingService.rejectReroll(pid, slot)
        local item = PotionService.getStored(pid, slot)
        if not item then return result(false, "NO POTION") end
        local rejected = PotionService.rejectReroll(item)
        return result(rejected, rejected and nil or "NO PENDING REROLL")
    end

    PotionBrewingService.acceptRestoration =
        PotionBrewingService.acceptReroll
    PotionBrewingService.rejectRestoration =
        PotionBrewingService.rejectReroll

    function CurrencyConverterService.quote(pid)
        if HasCurrencyConverter(pid) then return result(false, "OWNED") end
        return result(true)
    end

    function CurrencyConverterService.commit(pid)
        local quote = CurrencyConverterService.quote(pid)
        if not quote.available then return quote end
        GrantCurrencyConverter(pid)
        return quote
    end

    local function upgrade_rawcode(id)
        local _, raw = GetItem(id)
        return raw
    end

    function BackpackUpgradeService.quote(pid, id)
        local raw = upgrade_rawcode(id)
        local ability
        if raw == FourCC('I101') then
            ability = TELEPORT_HOME.id
        elseif raw == FourCC('I102') then
            ability = FourCC('A0FK')
        else
            return result(false, "INVALID")
        end
        if not Backpack[pid] then return result(false, "NO HERO") end
        local level = GetUnitAbilityLevel(Backpack[pid], ability)
        if level >= 10 then return result(false, "MAXED") end
        local price = R2I(400. * Pow(5., level - 1.))
        local quote = result(true)
        quote.id = raw
        quote.level = level
        quote.price = price
        quote.gold = ModuloInteger(price, 1000000)
        quote.platinum = price // 1000000
        if not CanAffordGold(pid, price) then
            quote.available = false
            quote.reason = "currency"
        end
        return quote
    end

    function BackpackUpgradeService.commit(pid, id)
        local quote = BackpackUpgradeService.quote(pid, id)
        if not quote.available then return quote end
        if not ChargePlayer(pid, quote.price, '') then
            quote.available, quote.reason = false, 'currency'
            return quote
        end
        local new_level = quote.level + 1
        if quote.id == FourCC('I101') then
            SetUnitAbilityLevel(Backpack[pid], TELEPORT_HOME.id, new_level)
            SetUnitAbilityLevel(Backpack[pid], TELEPORT.id, new_level)
            quote.name = "Teleport"
        else
            SetUnitAbilityLevel(Backpack[pid], FourCC('A0FK'), new_level)
            quote.name = "Reveal"
        end
        quote.new_level = new_level
        return quote
    end
end, Debug and Debug.getLine())
