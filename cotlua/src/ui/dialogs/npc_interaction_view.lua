-- NPC actions share the native command-card positions and hover presentation.
OnInit.final('NPCInteractionView', function(Require)
    Require('NPCInteractions')
    Require('Frames')
    Require('SimpleButton')
    Require('Currency')
    Require('NativeCommandCard')
    local N, UI = NPCInteractions, {}
    local current, page, shown = nil, 1, false
    local root = BlzGetOriginFrame(ORIGIN_FRAME_GAME_UI, 0)
    local frame = BlzCreateFrameByType('FRAME', 'NPCCommandCard', root, '', 0)
    BlzFrameSetLevel(frame, 10)
    BlzFrameSetVisible(frame, false)
    local native = {}
    for index = 0, 11 do native[index] = BlzGetOriginFrame(ORIGIN_FRAME_COMMAND_BUTTON, index) end
    local buttons = {}
    local function show_cost(button, cost)
        local changed = false
        for currency = 0, CURRENCY_COUNT - 1 do
            if button.costs[currency].amount ~= (cost and cost[currency] or 0) then
                changed = true
                break
            end
        end
        if not changed then return end
        local count = 0
        for currency = 0, CURRENCY_COUNT - 1 do
            local cell = button.costs[currency]
            local amount = cost and cost[currency] or 0
            cell.amount = amount
            local visible = amount > 0
            BlzFrameSetVisible(cell.icon, visible)
            BlzFrameSetVisible(cell.text, visible)
            if visible then
                BlzFrameClearAllPoints(cell.icon)
                BlzFrameSetPoint(cell.icon, FRAMEPOINT_TOPLEFT, button.cost_frame,
                    FRAMEPOINT_TOPLEFT, count * .055, 0.)
                BlzFrameSetText(cell.text, '|cffffcc00' .. amount .. '|r')
                count = count + 1
            end
        end
        BlzFrameSetVisible(button.cost_frame, count > 0)
        BlzFrameClearAllPoints(button.nameFrame)
        BlzFrameSetPoint(button.nameFrame, FRAMEPOINT_BOTTOMLEFT,
            count > 0 and button.cost_frame or button.tooltip.line, FRAMEPOINT_TOPLEFT, 0., .004)
    end

    local function prepare_tooltip(button)
        local tip = button.tooltip
        -- Grow upwards from the command card, regardless of description length.
        -- The template's centered body otherwise lets its last lines overlap it.
        BlzFrameClearAllPoints(tip.tooltip)
        BlzFrameSetPoint(tip.tooltip, FRAMEPOINT_BOTTOMRIGHT, native[3], FRAMEPOINT_TOPRIGHT, 0., .025)
        BlzFrameSetVisible(tip.iconFrame, false)
        BlzFrameSetScale(tip.nameFrame, 1.)
        BlzFrameSetSize(tip.nameFrame, .275, 0.)
        BlzFrameSetTextAlignment(tip.nameFrame, TEXT_JUSTIFY_TOP, TEXT_JUSTIFY_LEFT)
        BlzFrameClearAllPoints(tip.box)
        BlzFrameSetPoint(tip.box, FRAMEPOINT_TOPLEFT, tip.nameFrame, FRAMEPOINT_TOPLEFT, -.005, .005)
        BlzFrameSetPoint(tip.box, FRAMEPOINT_BOTTOMRIGHT, tip.tooltip, FRAMEPOINT_BOTTOMRIGHT, .005, -.005)

        button.cost_frame = BlzCreateFrameByType('FRAME', '', tip.frame, '', 0)
        BlzFrameSetSize(button.cost_frame, .275, .011)
        BlzFrameSetPoint(button.cost_frame, FRAMEPOINT_BOTTOMLEFT, tip.line, FRAMEPOINT_TOPLEFT, 0., .004)
        button.costs = {}
        for currency = 0, CURRENCY_COUNT - 1 do
            local icon = BlzCreateFrameByType('BACKDROP', '', button.cost_frame, '', 0)
            local text = BlzCreateFrameByType('TEXT', '', button.cost_frame, 'ShopTextTemplate', 0)
            BlzFrameSetSize(icon, .010, .010)
            BlzFrameSetTexture(icon, CURRENCY_ICON[currency + 1], 0, true)
            BlzFrameSetSize(text, .042, .011)
            BlzFrameSetPoint(text, FRAMEPOINT_TOPLEFT, icon, FRAMEPOINT_TOPRIGHT, .003, 0.)
            button.costs[currency] = {icon = icon, text = text}
        end
        show_cost(button)
    end
    local sound = CreateSound('Sound\\Interface\\MouseClick1.wav', false, false, false, 0, 0, '')
    local function click() if not GetSoundIsPlaying(sound) then StartSound(sound) end end
    local function display(visible)
        shown = visible
        BlzFrameSetVisible(frame, visible)
        NativeCommandCard.setHidden('npc', visible)
    end
    function UI.close(pid)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        current = nil
        display(false)
    end
    function UI.refresh(pid)
        if GetLocalPlayer() ~= Player(pid - 1) or not current then return end
        local session = N.sessions[pid]
        if not session or session.serial ~= current.serial then UI.close(pid); return end
        current.revision = session.revision
        -- Keep ownership of the command-card area until selection changes.
        -- Range/life requirements disable actions without exposing the native shop.
        local actions = N.rows(pid)
        local capacity = #actions <= 12 and 12 or 10
        local pages = math.max(1, math.ceil(#actions / capacity))
        page = math.min(page, pages)
        for index = 0, 11 do
            local button = buttons[index]
            button.key, button.available = nil, false
            button:visible(false)
        end
        for index = 1, capacity do
            local action = actions[(page - 1) * capacity + index]
            if action then
                local button = buttons[index - 1]
                button.key, button.available = action.key, action.available
                button:icon(action.icon or 'ReplaceableTextures\\CommandButtons\\BTNSelectHeroOn.blp')
                -- Match item buttons: disabled art, with the control still
                -- receiving hover so its requirements remain inspectable.
                button:enable(action.available)
                button:setTooltipName((action.name or action.key) .. ' (|cffffcc00' .. N.GRID_KEYS:sub(index, index) .. '|r)')
                show_cost(button, action.cost)
                local text = action.detail
                if not action.available and action.status ~= '' then
                    local first, last = text:find(action.status, 1, true)
                    local reason = action.status:find('|c', 1, true) and action.status
                        or ('|cffff0000' .. action.status .. '|r')
                    if first then text = text:sub(1, first - 1) .. reason .. text:sub(last + 1)
                    else text = text .. (text ~= '' and '\n' or '') .. reason end
                end
                button:setTooltipText(text)
                button:visible(true)
            end
        end
        if pages > 1 then
            local previous, following = buttons[10], buttons[11]
            previous.available, following.available = page > 1, page < pages
            previous:icon('ReplaceableTextures\\CommandButtons\\BTNCycleLeft.blp')
            following:icon('ReplaceableTextures\\CommandButtons\\BTNCycleRight.blp')
            previous:setTooltipName('Previous Page (|cffffcc00C|r)')
            following:setTooltipName('Next Page (|cffffcc00V|r)')
            for _, button in ipairs({previous, following}) do
                show_cost(button)
                button:setTooltipText('Page ' .. page .. ' / ' .. pages)
                button:enable(button.available)
                button:visible(true)
            end
        end
        display(true)
    end
    function UI.open(pid)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        local session = N.sessions[pid]
        current, page = {serial = session.serial, revision = session.revision}, 1
        UI.refresh(pid)
    end
    function UI.activateSlot(pid, slot)
        if GetLocalPlayer() ~= Player(pid - 1) or not shown or not current then return false end
        if DialogWindow and DialogWindow[pid] then return false end
        local button = buttons[slot]
        if not button or not button.available then return false end
        click()
        if button.key then
            BlzSendSyncData('npc_action', current.serial .. ':' .. current.revision .. ':' .. button.key)
        elseif slot == 10 then page = math.max(1, page - 1); UI.refresh(pid)
        elseif slot == 11 then page = page + 1; UI.refresh(pid)
        end
        return false
    end
    for index = 0, 11 do
        local slot = index
        local button = SimpleButton.create(frame, 'ReplaceableTextures\\CommandButtons\\BTNSelectHeroOn.blp',
            .036, .036, FRAMEPOINT_CENTER, FRAMEPOINT_CENTER, 0., 0., function()
                local pid = GetPlayerId(GetTriggerPlayer()) + 1
                return UI.activateSlot(pid, slot)
            end)
        buttons[index] = button
        BlzFrameClearAllPoints(button.frame)
        BlzFrameSetPoint(button.frame, FRAMEPOINT_CENTER, native[index], FRAMEPOINT_CENTER, 0., 0.)
        BlzFrameClearAllPoints(button.text_frame)
        BlzFrameSetPoint(button.text_frame, FRAMEPOINT_TOPLEFT, button.frame, FRAMEPOINT_TOPLEFT, .002, -.001)
        BlzFrameSetSize(button.text_frame, .012, .012)
        BlzFrameSetTextAlignment(button.text_frame, TEXT_JUSTIFY_TOP, TEXT_JUSTIFY_LEFT)
        button:text('|cffffcc00' .. N.GRID_KEYS:sub(index + 1, index + 1) .. '|r')
        button.tooltip = FrameAddSimpleTooltip(button.frame, '', '', false)
        button.nameFrame = button.tooltip.nameFrame
        prepare_tooltip(button)
    end
    N.registerView(UI)
end, Debug and Debug.getLine())
