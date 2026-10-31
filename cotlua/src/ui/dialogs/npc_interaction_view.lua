-- NPC actions share the native command-card positions and hover presentation.
OnInit.final('NPCInteractionView', function(Require)
    Require('NPCInteractions')
    Require('Frames')
    Require('SimpleButton')
    local N, UI = NPCInteractions, {}
    local current, page, shown = nil, 1, false
    local root = BlzGetOriginFrame(ORIGIN_FRAME_GAME_UI, 0)
    local frame = BlzCreateFrameByType('FRAME', 'NPCCommandCard', root, '', 0)
    BlzFrameSetLevel(frame, 10)
    BlzFrameSetVisible(frame, false)
    -- Reforged has outer CommandButton_N mouse listeners around the origin
    -- buttons. Hiding/reparenting only the inner buttons leaves those listeners
    -- intercepting hover and clicks. Gate the whole named command bar, including
    -- its wrappers, without changing the native buttons' own hierarchy.
    local native = {}
    for index = 0, 11 do native[index] = BlzGetOriginFrame(ORIGIN_FRAME_COMMAND_BUTTON, index) end
    local commandBar = BlzGetFrameByName('CommandBarFrame', 0)
    local gate = BlzCreateFrameByType('SIMPLEFRAME', 'NPCNativeCommandGate', BlzGetFrameByName('ConsoleUI', 0), '', 0)
    BlzFrameSetParent(commandBar, gate)
    local buttons = {}
    local sound = CreateSound('Sound\\Interface\\MouseClick1.wav', false, false, false, 0, 0, '')
    local function click() if not GetSoundIsPlaying(sound) then StartSound(sound) end end
    local function display(visible)
        shown = visible
        BlzFrameSetVisible(frame, visible)
        BlzFrameSetVisible(gate, not visible)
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
                button:setTooltipName(action.name)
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
            previous:setTooltipName('Previous Page')
            following:setTooltipName('Next Page')
            for _, button in ipairs({previous, following}) do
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
    for index = 0, 11 do
        local slot = index
        local button = SimpleButton.create(frame, 'ReplaceableTextures\\CommandButtons\\BTNSelectHeroOn.blp',
            .036, .036, FRAMEPOINT_CENTER, FRAMEPOINT_CENTER, 0., 0., function()
                local pid = GetPlayerId(GetTriggerPlayer()) + 1
                if GetLocalPlayer() ~= Player(pid - 1) or not shown or not current then return false end
                local b = buttons[slot]
                if not b.available then return false end
                click()
                if b.key then
                    BlzSendSyncData('npc_action', current.serial .. ':' .. current.revision .. ':' .. b.key)
                elseif slot == 10 then page = math.max(1, page - 1); UI.refresh(pid)
                elseif slot == 11 then page = page + 1; UI.refresh(pid)
                end
                return false
            end)
        buttons[index] = button
        BlzFrameClearAllPoints(button.frame)
        BlzFrameSetPoint(button.frame, FRAMEPOINT_CENTER, native[index], FRAMEPOINT_CENTER, 0., 0.)
        button.tooltip = FrameAddSimpleTooltip(button.frame, '', '', false)
        button.nameFrame = button.tooltip.nameFrame
    end
    N.registerView(UI)
end, Debug and Debug.getLine())
