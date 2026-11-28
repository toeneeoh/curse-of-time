OnInit.final("ItemSocketingAbilities", function(Require)
    Require("Spells")
    Require("ItemUse")
    Require("Items")

    local SOCKET_ITEM_CHISEL = Spell.define('A00D')
    SOCKET_ITEM_CHISEL.ACTIVE = true
    do
        local thistype = SOCKET_ITEM_CHISEL
        local TYPE_SOCKETABLE = 12
        local TARGET_DIALOG_KIND = "socket_item_target"
        local GEM_DIALOG_KIND = "socket_item_gem"

        -- Apply after lazy tooltip parsing, which replaces the ItemData entry.
        -- This also preserves consumable presentation when restoring a chisel.
        for _, id in ipairs({ FourCC('I00K'), FourCC('I00U') }) do
            ItemRuntime.define(id, {
                prepare = function(_, data)
                    data[ITEM_TYPE] = TYPE_CONSUMABLE_INDEX
                    data[ITEM_TYPE .. "fixed"] = 1
                end
            })
        end

        ---@param itm Item?
        ---@return boolean
        local function carried(itm, pid)
            local profile = Profile[pid]
            return itm ~= nil and itm.alive and itm.pid == pid and itm.index ~= nil
                and profile and profile.hero and profile.hero.items[itm.index] == itm
        end
        local function is_socketable(itm, pid)
            return carried(itm, pid) and itm.type == TYPE_SOCKETABLE and not itm.socketed
                and GetHeroLevel(Hero[pid]) >= (itm.data or ItemData[itm.id])[ITEM_LEVEL_REQUIREMENT]
        end

        ---@param itm Item?
        ---@param socket_limit integer
        ---@return boolean
        local function is_socket_target(itm, socket_limit, pid)
            return carried(itm, pid)
                and itm.type ~= TYPE_SOCKETABLE
                -- Boss items remain valid socket targets at their maximum
                -- upgrade level. Upgrade eligibility and socket eligibility
                -- are separate properties of the item definition.
                and (itm.data or ItemData[itm.id])[ITEM_UPGRADE_MAX] > 0
                and #itm.sockets < socket_limit
        end

        ---@param pid integer
        ---@param socket_limit integer
        ---@return boolean, boolean
        local function get_socket_options(pid, socket_limit)
            local has_target = false
            local has_socketable = false
            local items = Profile[pid].hero.items

            for i = 1, MAX_INVENTORY_SLOTS do
                local itm = items[i]
                has_target = has_target or is_socket_target(itm, socket_limit, pid)
                has_socketable = has_socketable or is_socketable(itm, pid)

                if has_target and has_socketable then
                    break
                end
            end

            return has_target, has_socketable
        end

        local function confirm_socket_item(self, index, socketable)
            if index ~= -1 then
                local to_socket = self.data[200]
                local chisel = self.data[100]
                local socket_limit = self.data[300]

                if Hero[self.pid] == self.data[400]
                    and carried(chisel, self.pid)
                    and is_socketable(socketable, self.pid)
                    and is_socket_target(to_socket, socket_limit, self.pid)
                then
                    local attached, reason = to_socket:socket(socketable)
                    if attached then
                        chisel:destroy()
                    else
                        DisplayTextToPlayer(Player(self.pid - 1), 0., 0., reason or "The socketable item could not be transferred.")
                    end
                else
                    DisplayTextToPlayer(Player(self.pid - 1), 0., 0., "The selected items are no longer valid for socketing.")
                end

                self:destroy()
            end

            return false
        end

        local function choose_socketable(self, index, to_socket)
            if index ~= -1 then
                local pid = self.pid
                local chisel = self.data[100]
                local socket_limit = self.data[300]
                local items = Profile[pid].hero.items

                self:destroy()

                if Hero[pid] ~= self.data[400] or not carried(chisel, pid)
                    or not is_socket_target(to_socket, socket_limit, pid) then
                    DisplayTextToPlayer(Player(pid - 1), 0., 0., "That item can no longer be socketed.")
                    return false
                end

                local dw = DialogWindow.create(pid, "Choose a socketable item to use", confirm_socket_item, GEM_DIALOG_KIND)

                for i = 1, MAX_INVENTORY_SLOTS do
                    local itm = items[i]

                    if is_socketable(itm, pid) then
                        dw:addButton(GetItemName(itm.obj), itm, BlzGetItemIconPath(itm.obj))
                    end
                end

                if dw.count > 0 then
                    dw.data[100] = chisel
                    dw.data[200] = to_socket
                    dw.data[300] = socket_limit
                    dw.data[400] = Hero[pid]
                    if not dw:display() then
                        dw:destroy()
                    end
                else
                    DisplayTextToPlayer(Player(pid - 1), 0., 0., "You have no socketable items to use.")
                    dw:destroy()
                end
            end

            return false
        end

        ---Shared entry point for equipped casts and inventory context use.
        ---A limit of 1 only accepts unsocketed targets; 3 accepts 0-2 sockets.
        ---@param pid integer
        ---@param owner player
        ---@param chisel Item
        ---@param socket_limit integer
        local function use_socket_chisel(pid, owner, chisel, socket_limit)
            if not Hero[pid] or not carried(chisel, pid) then return false end
            socket_limit = math.min(socket_limit, MAX_SOCKETS)

            local has_target, has_socketable = get_socket_options(pid, socket_limit)

            if not has_target then
                DisplayTextToPlayer(owner, 0., 0.,
                                    "You have no items that can receive sockets.")
                return true
            elseif not has_socketable then
                DisplayTextToPlayer(owner, 0., 0.,
                                    "You have no socketable items to use.")
                return true
            end

            local dw = DialogWindow.create(pid, "Choose an item to socket", choose_socketable, TARGET_DIALOG_KIND)
            local items = Profile[pid].hero.items

            for i = 1, MAX_INVENTORY_SLOTS do
                local itm = items[i]

                if is_socket_target(itm, socket_limit, pid) then
                    dw:addButton(GetItemName(itm.obj), itm, BlzGetItemIconPath(itm.obj))
                end
            end

            dw.data[100] = chisel
            dw.data[300] = socket_limit
            dw.data[400] = Hero[pid]
            if not dw:display() then
                dw:destroy()
            end
            return true
        end

        function thistype:onCast()
            local chisel = GetItemFromPlayer(self.pid, 'I00K:-1')
            if chisel then
                use_socket_chisel(self.pid, self.owner, chisel, 1)
            end
        end

        local ADVANCED_SOCKET_ITEM_CHISEL = Spell.define('A01G')
        ADVANCED_SOCKET_ITEM_CHISEL.ACTIVE = true
        function ADVANCED_SOCKET_ITEM_CHISEL:onCast()
            local chisel = GetItemFromPlayer(self.pid, 'I00U:-1')
            if chisel then
                use_socket_chisel(self.pid, self.owner, chisel, 3)
            end
        end

        ItemUse.register('I00K', {
            use = function(pid, chisel)
                return use_socket_chisel(pid, Player(pid - 1), chisel, 1)
            end
        })
        ItemUse.register('I00U', {
            use = function(pid, chisel)
                return use_socket_chisel(pid, Player(pid - 1), chisel, 3)
            end
        })
    end
end, Debug and Debug.getLine())
