-- One pooled NPC menu; local presentation never executes gameplay actions.
OnInit.final('NPCInteractionView', function(Require)
    Require('NPCInteractions')
    Require('Frames')
    Require('SimpleButton')
    Require('Hotkeys')
    local N, UI = NPCInteractions, {}
    local frame = BlzCreateFrame('EscMenuBackdrop', BlzGetOriginFrame(ORIGIN_FRAME_GAME_UI, 0), 0, 0)
    BlzFrameSetAbsPoint(frame, FRAMEPOINT_CENTER, .4, .36)
    BlzFrameSetSize(frame, .32, .34)
    BlzFrameSetLevel(frame, 60)
    BlzFrameSetVisible(frame, false)
    local title = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(title, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .023, -.018)
    BlzFrameSetSize(title, .26, .02)
    local rows, current, page = {}, nil, 1
    local PAGE_SIZE = 6
    local sound = CreateSound('Sound\\Interface\\MouseClick1.wav', false, false, false, 0, 0, '')
    local function click() if not GetSoundIsPlaying(sound) then StartSound(sound) end end
    function UI.close(pid)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        current = nil
        BlzFrameSetVisible(frame, false)
    end
    local function requestClose(pid)
        if GetLocalPlayer() ~= Player(pid - 1) or not current then return end
        BlzSendSyncData('npc_action', current.serial .. ':' .. current.revision .. ':close')
        UI.close(pid)
    end
    function UI.refresh(pid)
        if GetLocalPlayer() ~= Player(pid - 1) or not current then return end
        local session = N.sessions[pid]
        if not session or session.serial ~= current.serial then UI.close(pid); return end
        current.revision = session.revision
        local actions = N.rows(pid)
        local pages = math.max(1, math.ceil(#actions / PAGE_SIZE))
        page = math.min(page, pages)
        BlzFrameSetSize(frame, .32, .065 + math.min(PAGE_SIZE, #actions) * .041 + (pages > 1 and .03 or 0.))
        BlzFrameSetText(title, '|cffffcc00' .. GetUnitName(session.npc) .. '|r')
        for index, row in ipairs(rows) do
            local action = actions[(page - 1) * PAGE_SIZE + index]
            row.key = action and action.key
            BlzFrameSetVisible(row.button, action ~= nil)
            if action then
                row.available = action.available
                BlzFrameSetText(row.name, (action.available and '|cffffffff' or '|cff888888') .. action.name .. '|r')
                BlzFrameSetTexture(row.icon, action.icon or 'ReplaceableTextures\\CommandButtons\\BTNTalkToMe.blp', 0, true)
                BlzFrameSetText(row.status, action.status)
                BlzFrameSetText(row.tooltip.tooltip, action.name .. '\n' .. action.status)
            end
        end
        BlzFrameSetVisible(UI.previous, pages > 1)
        BlzFrameSetVisible(UI.next, pages > 1)
        BlzFrameSetEnable(UI.previous, page > 1)
        BlzFrameSetEnable(UI.next, page < pages)
        BlzFrameSetText(UI.page, pages > 1 and (page .. ' / ' .. pages) or '')
    end
    function UI.open(pid)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        local session = N.sessions[pid]
        current, page = {serial = session.serial, revision = session.revision}, 1
        UI.refresh(pid)
        BlzFrameSetVisible(frame, true)
        click()
    end
    local function button(x, y, width, height, callback)
        local b = BlzCreateFrameByType('GLUETEXTBUTTON', '', frame, 'ScriptDialogButton', 0)
        BlzFrameSetPoint(b, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, x, y)
        BlzFrameSetSize(b, width, height)
        local t = CreateTrigger()
        BlzTriggerRegisterFrameEvent(t, b, FRAMEEVENT_CONTROL_CLICK)
        TriggerAddAction(t, function()
            local pid = GetPlayerId(GetTriggerPlayer()) + 1
            if GetLocalPlayer() ~= Player(pid - 1) then return end
            local f = BlzGetTriggerFrame()
            BlzFrameSetEnable(f, false)
            BlzFrameSetEnable(f, true)
            click()
            callback(pid)
        end)
        return b
    end
    for index = 1, PAGE_SIZE do
        local row = {}
        rows[index] = row
        row.button = button(.023, -.047 - (index - 1) * .041, .274, .036, function()
            if current and row.key and row.available then
                BlzSendSyncData('npc_action', current.serial .. ':' .. current.revision .. ':' .. row.key)
            end
        end)
        row.icon = BlzCreateFrameByType('BACKDROP', '', row.button, '', 0)
        BlzFrameSetPoint(row.icon, FRAMEPOINT_LEFT, row.button, FRAMEPOINT_LEFT, .007, 0)
        BlzFrameSetSize(row.icon, .024, .024)
        -- Text lives to the right of the icon, with a second line for requirements/costs.
        row.name = BlzCreateFrameByType('TEXT', '', row.button, '', 0)
        BlzFrameSetPoint(row.name, FRAMEPOINT_TOPLEFT, row.button, FRAMEPOINT_TOPLEFT, .036, -.004)
        BlzFrameSetSize(row.name, .23, .014)
        BlzFrameSetEnable(row.name, false)
        row.status = BlzCreateFrameByType('TEXT', '', row.button, '', 0)
        BlzFrameSetPoint(row.status, FRAMEPOINT_BOTTOMLEFT, row.button, FRAMEPOINT_BOTTOMLEFT, .036, .003)
        BlzFrameSetSize(row.status, .23, .012)
        BlzFrameSetScale(row.status, .8)
        BlzFrameSetEnable(row.status, false)
        row.tooltip = FrameAddSimpleTooltip(row.button, '', '', true,
            FRAMEPOINT_LEFT, FRAMEPOINT_RIGHT, .015, 0.)
        BlzFrameSetSize(row.tooltip.tooltip, .25, 0.)
    end
    UI.previous = button(.025, -.298, .065, .023, function(pid) page = math.max(1, page - 1); UI.refresh(pid) end)
    UI.next = button(.23, -.298, .065, .023, function(pid) page = page + 1; UI.refresh(pid) end)
    BlzFrameSetText(UI.previous, 'Previous')
    BlzFrameSetText(UI.next, 'Next')
    UI.page = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(UI.page, FRAMEPOINT_CENTER, frame, FRAMEPOINT_TOPLEFT, .16, -.31)
    SimpleButton.create(frame, 'ReplaceableTextures\\CommandButtons\\BTNCancel.blp', .018, .018,
        FRAMEPOINT_TOPRIGHT, FRAMEPOINT_TOPRIGHT, -.007, -.007, function()
            requestClose(GetPlayerId(GetTriggerPlayer()) + 1)
            return false
        end, 'Close', FRAMEPOINT_BOTTOM, FRAMEPOINT_TOP, 0., .01)
    AddToEsc(requestClose)
    N.registerView(UI)
end, Debug and Debug.getLine())
