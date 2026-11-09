-- Authoritative synchronized shop purchase commit.

OnInit.final("ShopTransaction", function(Require)
    Require('Currency')
    Require('Profile')
    Require('Items')
    Require('ItemHelpers')
    Require('RuntimeItemDefinitions')
    Require('ShopQuote')
    Require('ShopActions')
    Require('ShopRegistry')
    Require('ItemEventRegistry')
    Require('LootService')

    ShopTransaction = {}
    local committing = false

    ---@param pid integer
    ---@param quote PurchaseQuote
    local function charge(pid, quote)
        for currency = 0, CURRENCY_COUNT - 1 do
            if quote.cost[currency] > 0 then
                AddCurrency(pid, currency, -quote.cost[currency])
            end
        end
    end

    ---@param quote PurchaseQuote
    ---@param reason string
    ---@param message string?
    local function failure(quote, reason, message)
        quote.can_buy, quote.reason, quote.label = false, reason, message
        return quote
    end

    ---Create the output and reserve its final destination before spending any
    ---inputs. Fully consumed components do not occupy the prospective slots or
    ---conflict with unique equipment. Existing components are never re-created.
    ---@param item ShopItem
    ---@param pid integer
    ---@param quote PurchaseQuote
    local function prepare_delivery(item, pid, quote)
        local items = Profile[pid] and Profile[pid].hero and Profile[pid].hero.items
        if not items or not Hero[pid] then return nil end

        local output
        if item.runtime_definition then
            output = RuntimeItemDefinitions.create(item.runtime_definition)
            if output and (item.minimum_level or 0) > 0 then
                output:lvl(item.minimum_level)
            end
        else
            local _, rawcode, level = GetItem(item.id)
            output = ItemRuntime.create(rawcode)
            if output and level > 0 then output:lvl(level) end
        end
        if not output then return nil end
        output.owner, output.pid = Player(pid - 1), pid
        SetItemVisible(output.obj, false)

        local plan = {output = output, merges = {}}
        if GetItemType(output.obj) == ITEM_TYPE_POWERUP then
            -- Like ground-loot acquisition, observe the pickup event: the
            -- native boolean alone is unreliable for paused powerup grants.
            local native, receipt = output.obj, output.pickup_receipt or 0
            UnitAddItem(Hero[pid], native)
            if (output.pickup_receipt or 0) == receipt and output.alive
                and GetItemTypeId(native) ~= 0 then
                output:destroy(true)
                return nil
            end
            return plan
        end

        local final_items, final_charges = {}, {}
        for slot = 1, MAX_INVENTORY_SLOTS do
            local owned, needed = items[slot], quote.consume[slot] or 0
            if owned and needed < math.max(1, owned.charges) then
                final_items[slot] = owned
                final_charges[slot] = owned.charges - needed
            end
        end

        local remaining, limit = output.charges, output.cached_stats[ITEM_STACK]
        if limit > 1 then
            for slot = 1, MAX_INVENTORY_SLOTS do
                local target = final_items[slot]
                if target and target.alive and target.level == output.level
                    and RuntimeItemDefinitions.sameIdentity(output, target)
                    and ValidateItemSlot(output, slot, target, final_items) then
                    local amount = math.min(remaining, limit - final_charges[slot])
                    if amount > 0 then
                        plan.merges[#plan.merges + 1] = {item = target, amount = amount}
                        remaining = remaining - amount
                    end
                end
                if remaining <= 0 then break end
            end
        end

        if remaining > 0 or limit <= 1 then
            for slot = 1, MAX_INVENTORY_SLOTS do
                if not final_items[slot] and ValidateItemSlot(output, slot, nil, final_items) then
                    plan.slot = slot
                    break
                end
            end
            if not plan.slot then
                -- Preserve purchased overflow as owned ground loot. Register
                -- it before spending inputs so a rejected delivery is a failed
                -- purchase, rather than a paid-for but missing item.
                output.charges = remaining
                output.x, output.y = GetUnitX(Hero[pid]), GetUnitY(Hero[pid])
                if not LootService.add(output) then
                    output:destroy(true)
                    return nil
                end
            end
        end
        plan.remaining = remaining
        return plan
    end

    ---All fallible creation/delivery is complete. Slot commit is the same
    ---prevalidated, non-rejecting operation used by InventoryService.
    local function commit_delivery(pid, quote, plan)
        local items = Profile[pid].hero.items
        for slot = 1, MAX_INVENTORY_SLOTS do
            local owned, needed = items[slot], quote.consume[slot] or 0
            if owned and needed > 0 then
                if needed >= math.max(1, owned.charges) then
                    owned:destroy(true)
                else
                    owned.charges = owned.charges - needed
                end
            end
        end
        for _, merge in ipairs(plan.merges) do
            merge.item.charges = merge.item.charges + merge.amount
        end
        if plan.remaining then
            plan.output.charges = plan.remaining
            if plan.slot then
                ItemRuntime.commit_slot(plan.output, plan.slot, true)
            elseif plan.remaining <= 0 then
                plan.output:destroy(true)
            end
        end
    end

    ---Re-evaluates immediately before committing synchronized state changes.
    ---@param shop ShopDefinition
    ---@param item ShopItem|ShopOffer
    ---@param pid integer
    ---@return PurchaseQuote
    local function commit(shop, item, pid)
        local quote = ShopQuote.evaluate(shop, item, pid)
        if not quote.can_buy then return quote end

        if quote.offer then
            if not quote.offer.purchase(pid) then
                quote.can_buy = false
                quote.reason = "action"
                return quote
            end
            charge(pid, quote)
            ShopRegistry.consumeStock(shop, item.id)
            return quote
        end

        if quote.action then
            if not quote.action.open(pid) then
                quote.can_buy = false
                quote.reason = "action"
                return quote
            end
            if not quote.action.handles_price then
                charge(pid, quote)
            end
            return quote
        end

        local plan = prepare_delivery(item, pid, quote)
        if not plan then
            return failure(quote, "delivery", "Unable to deliver this item. Nothing was spent.")
        end
        commit_delivery(pid, quote, plan)
        charge(pid, quote)
        ShopRegistry.consumeStock(shop, item.id)
        NotifyItemChanged(pid)
        return quote
    end

    ---Subscribers can refresh during a commit, but must not nest a purchase
    ---against partially applied currency/stock. No native handles or local UI
    ---state participate in this guard. Rethrow programming errors after cleanup.
    function ShopTransaction.commit(shop, item, pid)
        if committing then return {can_buy = false, reason = "busy"} end
        committing = true
        local ok, quote = pcall(commit, shop, item, pid)
        committing = false
        if not ok then error(quote, 0) end
        return quote
    end
end, Debug and Debug.getLine())
