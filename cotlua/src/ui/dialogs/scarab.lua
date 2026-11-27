-- Persistent expedition controls. Only the sync receiver changes gameplay.
OnInit.final('ScarabExpeditionView', function(Require)
    Require('ScarabDungeon')
    Require('Frames')
    Require('PlayerSync')
    Require('TimerQueue')
    local dungeon = DUNGEON_SCARAB
    local frame = BlzCreateFrame('ListBoxWar3', BlzGetFrameByName('ConsoleUIBackdrop', 0), 0, 0)
    BlzFrameSetAbsPoint(frame, FRAMEPOINT_TOP, .4, .57)
    BlzFrameSetSize(frame, .28, .08)
    BlzFrameSetLevel(frame, 15)
    BlzFrameSetEnable(frame, false); BlzFrameSetVisible(frame, false)
    local hint = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(hint, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .012, -.01)
    BlzFrameSetSize(hint, .256, .026); BlzFrameSetScale(hint, .9); BlzFrameSetEnable(hint, false)
    local lantern_status = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(lantern_status, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .012, -.036)
    BlzFrameSetSize(lantern_status, .256, .017)
    BlzFrameSetTextAlignment(lantern_status, TEXT_JUSTIFY_MIDDLE, TEXT_JUSTIFY_LEFT)
    BlzFrameSetScale(lantern_status, .85)
    BlzFrameSetEnable(lantern_status, false)
    local function send(action)
        local player, clicked = GetTriggerPlayer(), BlzGetTriggerFrame()
        BlzFrameSetEnable(clicked, false); BlzFrameSetEnable(clicked, true)
        if player == GetLocalPlayer() then
            local view = dungeon:view(GetPlayerId(player) + 1)
            if view then BlzSendSyncData('scarab_run', (action or view.action) .. ':' .. view.id) end
        end
        return false
    end
    local function button(point, x, action)
        local control = BlzCreateFrameByType('GLUETEXTBUTTON', '', frame, 'ScriptDialogButton', NextFrameCreateContext())
        BlzFrameSetPoint(control, point, frame, point, x, .01); BlzFrameSetSize(control, .12, .026)
        local trigger = CreateTrigger(); BlzTriggerRegisterFrameEvent(trigger, control, FRAMEEVENT_CONTROL_CLICK)
        TriggerAddCondition(trigger, Condition(function() return send(action) end))
        return control
    end
    local advance = button(FRAMEPOINT_BOTTOMLEFT, .012)
    local leave = button(FRAMEPOINT_BOTTOMRIGHT, -.012, 'leave')
    BlzFrameSetText(leave, 'Leave')
    local showing_lantern = false
    TimerQueue:callPeriodically(.25, nil, function()
        local view = dungeon:view(GetPlayerId(GetLocalPlayer()) + 1)
        BlzFrameSetVisible(frame, view ~= nil)
        if not view then return end
        BlzFrameSetText(hint, view.objective)
        BlzFrameSetText(advance, view.action == 'nest' and 'Enter Nest' or 'Challenge Scarab')
        BlzFrameSetEnable(advance, view.enabled == true)
        local show_lantern = view.phase == 'crawl'
        if show_lantern ~= showing_lantern then
            showing_lantern = show_lantern
            BlzFrameSetSize(frame, .28, show_lantern and .096 or .08)
        end
        BlzFrameSetVisible(lantern_status, show_lantern)
        BlzFrameSetText(lantern_status, view.lantern_status)
    end)
    SyncCallback('scarab_run', function()
        local action, id = BlzGetTriggerSyncData():match('^(%a+):(%d+)$')
        dungeon:act(GetPlayerId(GetTriggerPlayer()) + 1, action, tonumber(id))
        return false
    end)
end, Debug and Debug.getLine())
