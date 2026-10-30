OnInit.final("SocketServiceDialogs", function(Require)
    Require('DialogWindow')
    Require('SocketServices')
    Require('Socketables')
    Require('StatSchema')

    SocketServiceDialogs = {}
    local function failure(pid, reason) DisplayTextToPlayer(Player(pid - 1), 0, 0, reason) end
    local function commit(dialog, index, quote)
        local pid = dialog.pid
        dialog:destroy()
        if index == -1 then return false end
        local ok, reason = SocketServices.commit(pid, quote)
        if not ok then failure(pid, reason)
        elseif quote.operation == 'refine' then
            DisplayTextToPlayer(Player(pid - 1), 0, 0, quote.item:name() .. ': '
                .. quote.item.cached_stats[quote.choice] .. (STAT_TAG[quote.choice].suffix or '') .. ' '
                .. STAT_TAG[quote.choice].tag)
        else DisplayTextToPlayer(Player(pid - 1), 0, 0, 'Gem removed. Both items are intact.') end
        return false
    end
    local function choose_property(dialog, index, data)
        local pid = dialog.pid
        dialog:destroy()
        if index == -1 then return false end
        local quote = SocketServices.quote(pid, data.item, data.operation, data.choice)
        if not quote.available then failure(pid, quote.reason); return false end
        local warning = data.operation == 'refine'
            and '|nOnly this property can be refined on this gem. The new roll may be lower.'
            or '|nThe removed gem is returned intact to your backpack. Chisels are still needed to insert it again.'
        local confirm = DialogWindow.create(pid,
            (data.operation == 'refine' and 'Refine ' .. STAT_TAG[data.choice].tag
                or 'Remove ' .. quote.socket:name()) .. ' for ' .. SocketServices.formatPrice(quote) .. '?' .. warning,
            commit, 'socket-service-confirm')
        confirm:addButton('Confirm', quote)
        return confirm:display()
    end
    local function choose_item(dialog, index, item)
        local pid, operation = dialog.pid, dialog.operation
        dialog:destroy()
        if index == -1 then return false end
        local choices = DialogWindow.create(pid, operation == 'refine' and 'Refine which property?' or 'Remove which gem?',
            choose_property, 'socket-service-property')
        if operation == 'unsocket' then
            for index, socket in ipairs(item.sockets) do
                choices:addButton(socket:name(), {item = item, operation = operation, choice = index})
            end
        else
            for _, stat in ipairs(Socketables.getProperties(item) or {}) do
                if not item.persistent_state[1] or item.persistent_state[1] == 0 or item.persistent_state[1] == stat then
                    choices:addButton(STAT_TAG[stat].tag .. ': ' .. item.cached_stats[stat],
                        {item = item, operation = operation, choice = stat})
                end
            end
        end
        if choices.count == 0 then choices:destroy(); failure(pid, 'That item has no eligible properties.'); return false end
        return choices:display()
    end
    function SocketServiceDialogs.open(pid, operation)
        local items = SocketServices.getItems(pid, operation)
        if #items == 0 then failure(pid, operation == 'refine' and 'Carry a dropped socket gem to refine.' or 'Carry an item with sockets.'); return false end
        local dialog = DialogWindow.create(pid, operation == 'refine' and 'Choose a gem to refine' or 'Choose an item to unsocket',
            choose_item, 'socket-service-item')
        dialog.operation = operation
        for _, item in ipairs(items) do dialog:addButton(item:name(), item) end
        return dialog:display()
    end
end, Debug and Debug.getLine())
